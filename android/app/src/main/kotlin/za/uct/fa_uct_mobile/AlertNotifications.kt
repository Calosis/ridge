package za.uct.fa_uct_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.app.job.JobService
import android.app.job.JobParameters
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.webkit.CookieManager
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean

object AlertNotifications {
    const val JOB_ID = 4105
    const val OPEN_ALERTS = "open_student_alerts"
    private const val CHANNEL = "uct_alerts"
    private const val PREFS = "uct_alerts_jobs"

    fun preferences(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun ownerHash(id: String) = MessageDigest.getInstance("SHA-256")
        .digest(id.toByteArray())
        .joinToString("") { "%02x".format(it) }

    fun enabled(context: Context): Boolean =
        preferences(context).getBoolean("enabled", false) &&
            context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    fun disable(context: Context) {
        preferences(context).edit().clear().apply()
        context.getSystemService(JobScheduler::class.java).cancel(JOB_ID)
        context.getSystemService(NotificationManager::class.java).cancel(JOB_ID)
    }

    fun enable(context: Context, owner: String, codes: Set<String>): Boolean {
        if (owner.toLongOrNull() == null || !context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel(CHANNEL, "UCT alerts", NotificationManager.IMPORTANCE_DEFAULT).apply { description = "New alerts from your UCT inbox" })
        }
        preferences(context).edit().putBoolean("enabled", true).putString("ownerHash", ownerHash(owner)).putStringSet("knownCodes", codes.take(200).toSet()).apply()
        val job = JobInfo.Builder(JOB_ID, ComponentName(context, AlertCheckService::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setPeriodic(15 * 60 * 1000L, 5 * 60 * 1000L)
            .setPersisted(true)
            .build()
        val scheduled = context.getSystemService(JobScheduler::class.java).schedule(job) == JobScheduler.RESULT_SUCCESS
        if (!scheduled) disable(context)
        return scheduled
    }

    fun check(context: Context, sessionCookies: String, alertCookies: String, stopped: AtomicBoolean) {
        val prefs = preferences(context)
        if (!enabled(context) || stopped.get()) return
        val expectedOwner = prefs.getString("ownerHash", null) ?: return
        val session = AlertApiClient.session(sessionCookies)
        val person = session.optString("personID")
        if (session.optString("profileID") != "13307" || person.toLongOrNull() == null || ownerHash(person) != expectedOwner) {
            disable(context)
            return
        }
        val payload = AlertApiClient.alerts(alertCookies)
        if (payload.optBoolean("noSSOSession") || payload.optString("type") == "E") return
        val alerts = payload.optJSONArray("alerts") ?: return
        val known = prefs.getStringSet("knownCodes", emptySet())!!.toMutableSet()
        val newCodes = mutableSetOf<String>()
        var unreadNew = 0
        for (i in 0 until alerts.length()) {
            val alert = alerts.optJSONObject(i) ?: continue
            val code = alert.optString("code")
            if (code.isEmpty()) continue
            newCodes.add(code)
            if (code !in known && alert.optString("read") != "Y" && !alert.optBoolean("isRead")) unreadNew++
        }
        // Sign-out/account switches may happen while the network calls are running.
        if (stopped.get() || !enabled(context) || prefs.getString("ownerHash", null) != expectedOwner) return
        known.addAll(newCodes)
        prefs.edit().putStringSet("knownCodes", known.toList().takeLast(200).toSet()).apply()
        if (unreadNew == 0) return
        val intent = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP).putExtra(OPEN_ALERTS, true)
        val pending = PendingIntent.getActivity(context, JOB_ID, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL) else @Suppress("DEPRECATION") Notification.Builder(context)
        val notification = builder.setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("New UCT alerts")
            .setContentText("Open your UCT inbox to read your new alerts.")
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(pending).setAutoCancel(true).build()
        context.getSystemService(NotificationManager::class.java).notify(JOB_ID, notification)
    }
}

class AlertCheckService : JobService() {
    private var stopped = AtomicBoolean(false)

    override fun onStartJob(params: JobParameters): Boolean {
        if (!AlertNotifications.enabled(this)) return false
        val cookies = CookieManager.getInstance().getCookie(AlertApiClient.SESSION_URL) ?: return false
        val alertCookies = CookieManager.getInstance().getCookie(AlertApiClient.ALERTS_URL) ?: return false
        val stopSignal = AtomicBoolean(false)
        stopped = stopSignal
        Thread {
            var retry = false
            try {
                AlertNotifications.check(this, cookies, alertCookies, stopSignal)
            } catch (_: Exception) {
                retry = true
            }
            Handler(Looper.getMainLooper()).post { if (!stopSignal.get()) jobFinished(params, retry) }
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        stopped.set(true)
        return true
    }
}
