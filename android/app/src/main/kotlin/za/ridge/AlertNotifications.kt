package za.ridge

import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.webkit.CookieManager
import java.util.concurrent.atomic.AtomicBoolean
import org.json.JSONArray
import org.json.JSONException

/**
 * Looks for new UCT notices while Ridge is closed, with the session the student
 * already has. [AlertCheck] holds the rules; this file does what needs Android.
 *
 * Android decides when a check runs. The job survives a restart of the phone,
 * but not "Force stop": then it is planned again when Ridge is next opened.
 */
object AlertNotifications {
    private const val JOB_ID = 4105
    private const val NEW_ID = 4105
    private const val PAUSED_ID = 4107
    private const val CHANNEL = "uct_alerts"
    private const val PREFS = "uct_alerts_jobs"

    /** The same channel and number as DeviceExamAlerts in lib/data/exams. */
    private const val EXAM_CHANNEL = "ridge_exams"
    private const val EXAM_ID = 90102
    private const val EXAM_PREFS = "ridge_exam_check"
    private const val PERIOD = 15 * 60 * 1000L
    private const val FLEX = 5 * 60 * 1000L

    /** After an outage. Doubles every time, and Android stops at five hours. */
    private const val RETRY = 5 * 60 * 1000L

    /** The check and the app change the same state from different threads. */
    private val lock = Any()

    private fun preferences(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun notifications(context: Context) =
        context.getSystemService(NotificationManager::class.java)

    private fun jobs(context: Context) = context.getSystemService(JobScheduler::class.java)

    private fun load(context: Context): AlertState {
        val prefs = preferences(context)
        return AlertState(
            enabled = prefs.getBoolean("enabled", false),
            owner = prefs.getString("ownerHash", null) ?: "",
            known = codes(prefs.getString("known", null))
                // Written by earlier versions of Ridge.
                ?: prefs.getStringSet("knownCodes", null)?.toList()
                ?: emptyList(),
            waiting = codes(prefs.getString("waiting", null)) ?: emptyList(),
            lastSuccess = prefs.getLong("lastSuccess", 0),
            misses = prefs.getInt("misses", 0),
            failing = prefs.getBoolean("failing", false),
            paused = prefs.getBoolean("paused", false),
        )
    }

    private fun codes(json: String?): List<String>? = try {
        json?.let(::JSONArray)?.let { array -> List(array.length()) { array.getString(it) } }
    } catch (_: JSONException) {
        null
    }

    private fun save(context: Context, state: AlertState) {
        val edit = preferences(context).edit().clear()
        if (state.enabled) {
            edit.putBoolean("enabled", true)
                .putString("ownerHash", state.owner)
                .putString("known", JSONArray(state.known).toString())
                .putString("waiting", JSONArray(state.waiting).toString())
                .putLong("lastSuccess", state.lastSuccess)
                .putInt("misses", state.misses)
                .putBoolean("failing", state.failing)
                .putBoolean("paused", state.paused)
        }
        edit.apply()
    }

    private fun allowed(context: Context): Boolean {
        val manager = notifications(context)
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 26 ||
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    /** False when Android will not take the job. */
    private fun schedule(context: Context): Boolean {
        val jobs = jobs(context)
        // Planning it again would start its period from the beginning.
        if (jobs.getPendingJob(JOB_ID) != null) return true
        val job = JobInfo.Builder(JOB_ID, ComponentName(context, AlertCheckService::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setPeriodic(PERIOD, FLEX)
            .setPersisted(true)
            .setBackoffCriteria(RETRY, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
            .build()
        return try {
            jobs.schedule(job) == JobScheduler.RESULT_SUCCESS
        } catch (_: RuntimeException) {
            false
        }
    }

    /** What the settings page shows. Facts only; Dart puts them into words. */
    fun status(context: Context): Map<String, Any> {
        val state = load(context)
        return mapOf(
            "enabled" to state.enabled,
            "allowed" to allowed(context),
            "restricted" to (
                Build.VERSION.SDK_INT >= 28 &&
                    context.getSystemService(ActivityManager::class.java).isBackgroundRestricted
                ),
            "paused" to state.paused,
            "scheduled" to (jobs(context).getPendingJob(JOB_ID) != null),
            "failing" to state.failing,
            "lastSuccess" to state.lastSuccess,
            "examsTold" to (examPreferences(context).getString("told", null) ?: ""),
        )
    }

    fun enable(context: Context, person: String, codes: List<String>): Boolean {
        if (person.toLongOrNull() == null || !allowed(context)) return false
        if (Build.VERSION.SDK_INT >= 26) {
            notifications(context).createNotificationChannel(
                NotificationChannel(CHANNEL, "UCT notices", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "New notices in your UCT inbox" },
            )
        }
        synchronized(lock) {
            save(context, AlertCheck.enable(AlertCheck.ownerHash(person), codes))
            if (schedule(context)) return true
            disable(context)
            return false
        }
    }

    fun disable(context: Context) = synchronized(lock) {
        save(context, AlertState())
        jobs(context).cancel(JOB_ID)
        clear(context)
    }

    /** The app has read the inbox with a live session. See [AlertCheck.afterApp]. */
    fun inboxRead(context: Context, person: String, codes: List<String>) {
        synchronized(lock) {
            val before = load(context)
            if (!before.enabled) return
            val after = AlertCheck.afterApp(before, AlertCheck.ownerHash(person), codes)
            if (after != before) save(context, after)
            clear(context)
            if (after.enabled) schedule(context) else jobs(context).cancel(JOB_ID)
        }
    }

    private fun clear(context: Context) {
        notifications(context).cancel(NEW_ID)
        notifications(context).cancel(PAUSED_ID)
    }

    /** Whether a check would do anything now. */
    internal fun wanted(context: Context): Boolean =
        load(context).let { it.enabled && !it.paused } && allowed(context)

    /** One check. True when it is worth asking again soon. */
    internal fun check(context: Context, cookies: CookieManager, stopped: AtomicBoolean): Boolean {
        val owner = load(context).owner
        val reply = ask(context, owner, cookies, stopped)
        synchronized(lock) {
            val state = load(context)
            // Signing out can happen while UCT is still answering.
            if (stopped.get() || !state.enabled || state.owner != owner) return false
            val step = AlertCheck.after(state, reply, System.currentTimeMillis())
            save(context, step.state)
            // Still under the lock: a sign-out right after this clears it again.
            step.message?.let { show(context, it) }
            // Only the app can end a pause, and it plans the job again.
            if (!step.state.enabled || step.state.paused) jobs(context).cancel(JOB_ID)
            return step.retry
        }
    }

    private fun examPreferences(context: Context) =
        context.getSharedPreferences(EXAM_PREFS, Context.MODE_PRIVATE)

    private fun examDuty(context: Context): ExamDuty? {
        val prefs = examPreferences(context)
        return ExamDuty(
            season = prefs.getString("season", null) ?: return null,
            cycle = prefs.getString("cycle", null) ?: return null,
            year = prefs.getInt("year", 0),
            from = prefs.getLong("from", 0),
            until = prefs.getLong("until", 0),
        )
    }

    /**
     * What to look out for from now on, or nothing. It only ever runs as part
     * of the check for notices, so it is off until the student switches that on.
     */
    internal fun assignExams(context: Context, duty: ExamDuty?) = synchronized(lock) {
        val edit = examPreferences(context).edit()
        if (duty == null) {
            for (key in listOf("season", "cycle", "year", "from", "until")) edit.remove(key)
        } else {
            edit.putString("season", duty.season)
                .putString("cycle", duty.cycle)
                .putInt("year", duty.year)
                .putLong("from", duty.from)
                .putLong("until", duty.until)
        }
        edit.apply()
    }

    fun forgetExams(context: Context) = synchronized(lock) {
        examPreferences(context).edit().clear().apply()
        notifications(context).cancel(EXAM_ID)
    }

    /** Reads UCT's public exam notice, once a day while a timetable is expected. */
    internal fun checkExams(context: Context, stopped: AtomicBoolean) {
        val duty: ExamDuty
        synchronized(lock) {
            val prefs = examPreferences(context)
            val now = System.currentTimeMillis()
            val told = prefs.getString("told", null) ?: ""
            duty = examDuty(context) ?: return
            if (stopped.get() || !wanted(context) ||
                !ExamCheck.isDue(duty, told, prefs.getLong("asked", 0), now)
            ) {
                return
            }
            prefs.edit().putLong("asked", now).apply()
        }
        val page = AlertApiClient.getPublic(ExamCheck.URL) ?: return
        if (!ExamCheck.isOut(page, duty)) return
        synchronized(lock) {
            // Signing out or opening Ridge can happen while UCT is answering.
            if (stopped.get() || !wanted(context) || examDuty(context) != duty) return
            examPreferences(context).edit().putString("told", duty.season).apply()
            if (Build.VERSION.SDK_INT >= 26) {
                notifications(context).createNotificationChannel(
                    NotificationChannel(
                        EXAM_CHANNEL,
                        "Exam timetable",
                        NotificationManager.IMPORTANCE_DEFAULT,
                    ).apply { description = "When your exam timetable is out or changes" },
                )
            }
            post(
                context,
                EXAM_CHANNEL,
                EXAM_ID,
                "UCT’s exam timetable is out",
                "Open Ridge to see your dates and venues.",
                "ridge://open/exams",
            )
        }
    }

    private fun ask(
        context: Context,
        owner: String,
        cookies: CookieManager,
        stopped: AtomicBoolean,
    ): AlertReply {
        val sessionUrl = AlertApiClient.SESSION_URL
        val saved = cookies.getCookie(sessionUrl) ?: return AlertReply.SignedOut
        val session = AlertApiClient.get(sessionUrl, saved)
        val signed = AlertCheck.session(session?.http, owner)
        if (signed != AlertReply.Signed || session == null) return signed
        keep(context, owner, cookies, sessionUrl, session.cookies)
        if (stopped.get()) return AlertReply.Unavailable

        val alertsUrl = AlertApiClient.ALERTS_URL
        val current = cookies.getCookie(alertsUrl) ?: return AlertReply.SignedOut
        val inbox = AlertApiClient.get(alertsUrl, current)
        return AlertCheck.inbox(inbox?.http).also {
            if (it is AlertReply.Inbox && inbox != null) {
                keep(context, owner, cookies, alertsUrl, inbox.cookies)
            }
        }
    }

    /**
     * UCT renews its cookies with every answer. The app keeps them, so this does
     * too; without that the check would go on with ones UCT has replaced.
     */
    private fun keep(
        context: Context,
        owner: String,
        cookies: CookieManager,
        url: String,
        renewed: List<String>,
    ) {
        if (renewed.isEmpty()) return
        synchronized(lock) {
            // Never after a sign-out, which has just emptied the store.
            if (load(context).owner != owner) return
            for (cookie in renewed) cookies.setCookie(url, cookie)
        }
        cookies.flush()
    }

    private fun show(context: Context, message: AlertMessage) {
        val manager = notifications(context)
        val (id, title, text) = when (message) {
            is AlertMessage.New -> Triple(
                NEW_ID,
                if (message.count == 1) "New notice from UCT" else "${message.count} new notices from UCT",
                if (message.count == 1) "Open Ridge to read it." else "Open Ridge to read them.",
            )
            AlertMessage.Paused -> Triple(
                PAUSED_ID,
                "UCT notices are paused",
                "Your UCT sign-in ended. Sign in again to get them.",
            )
            AlertMessage.AllRead -> return manager.cancel(NEW_ID)
        }
        val code = (message as? AlertMessage.New)?.code
        val link = "ridge://open/notices" + if (code == null) "" else "?id=" + Uri.encode(code)
        post(context, CHANNEL, id, title, text, link)
    }

    private fun post(
        context: Context,
        channel: String,
        id: Int,
        title: String,
        text: String,
        link: String,
    ) {
        val open = PendingIntent.getActivity(
            context,
            id,
            RidgeLinks.intent(context, link),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        notifications(context).notify(
            id,
            builder.setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }
}

class AlertCheckService : JobService() {
    private var stopped = AtomicBoolean(false)

    override fun onStartJob(params: JobParameters): Boolean {
        if (!AlertNotifications.wanted(this)) return false
        val cookies = try {
            CookieManager.getInstance()
        } catch (_: RuntimeException) {
            return false // WebView is being updated. The next check will do.
        }
        val stopSignal = AtomicBoolean(false)
        stopped = stopSignal
        Thread {
            val retry = try {
                AlertNotifications.check(this, cookies, stopSignal)
            } catch (_: RuntimeException) {
                true
            }
            try {
                AlertNotifications.checkExams(this, stopSignal)
            } catch (_: RuntimeException) {
                // Tomorrow is soon enough.
            }
            Handler(Looper.getMainLooper()).post {
                if (!stopSignal.get()) jobFinished(params, retry)
            }
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        stopped.set(true)
        return true
    }
}
