package za.ridge

import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.Executors
import za.ridge.WidgetSnapshot.Part

/**
 * The names are shared with HomeWidgetKind in home_widgets.dart. The sky is a
 * part of every widget, because their pictures show the hour.
 */
internal enum class HomeWidget(
    val key: String,
    val provider: Class<out AppWidgetProvider>,
    val parts: Set<Part>,
) {
    TODAY("today", TodayWidget::class.java, setOf(Part.DAY, Part.WORK, Part.JAMMIE, Part.SKY)),
    UP_NEXT("upNext", UpNextWidget::class.java, setOf(Part.DAY, Part.SKY)),
    COURSEWORK("coursework", CourseworkWidget::class.java, setOf(Part.WORK, Part.SKY)),
    JAMMIE("jammie", JammieWidget::class.java, setOf(Part.JAMMIE, Part.SKY)),
}

/**
 * Ridge's home-screen widgets.
 *
 * lib/core/home_widgets writes the coming days to a file, and this draws them.
 * An alarm moves the widgets on when the next frame starts. It never wakes the
 * phone and may run up to ten minutes late, so widgets show times of day and
 * no countdowns.
 */
object HomeWidgets {
    private const val WINDOW = 10 * 60_000L

    private val worker = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        val context = activity.applicationContext
        channel = MethodChannel(messenger, "ridge/widgets").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "read" -> inBackground(activity, result) {
                        val saved = store(context).read()
                        mapOf("epoch" to saved.epoch, "document" to saved.document)
                    }
                    "publish" -> {
                        val epoch = call.argument<Int>("epoch") ?: -1
                        val document = call.argument<String>("document").orEmpty()
                        inBackground(activity, result) {
                            store(context).publish(epoch, document).also { if (it) draw(context) }
                        }
                    }
                    "canAdd" -> result.success(canAdd(context))
                    "add" -> result.success(add(context, call.arguments as? String))
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun inBackground(activity: Activity, result: MethodChannel.Result, work: () -> Any) =
        worker.execute {
            val answer = try {
                work()
            } catch (error: IOException) {
                activity.runOnUiThread { result.error("storage", error.message, null) }
                return@execute
            }
            activity.runOnUiThread { result.success(answer) }
        }

    /**
     * The account signed out. What the widgets know is gone when this returns.
     * Call it on the main thread. It never throws, because the rest of the
     * sign-out comes after it.
     */
    fun clear(context: Context) {
        val epoch = store(context).clear()
        refresh(context)
        channel?.invokeMethod("cleared", epoch)
    }

    fun refresh(context: Context, done: () -> Unit = {}) {
        val app = context.applicationContext
        worker.execute {
            try {
                draw(app)
            } finally {
                done()
            }
        }
    }

    private fun store(context: Context) = WidgetStore(context.noBackupFilesDir)

    /** Draws every widget on the home screen, after arranging the next time. */
    private fun draw(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        val placed = HomeWidget.entries
            .associateWith { manager.getAppWidgetIds(ComponentName(context, it.provider)) }
            .filterValues { it.isNotEmpty() }
        val snapshot = WidgetSnapshot.parse(store(context).read().document)
        val now = System.currentTimeMillis()
        schedule(context, snapshot.nextChange(placed.keys.flatMap { it.parts }.toSet(), now))

        val views = WidgetViews(context, snapshot, now) { open(context, it) }
        for ((kind, ids) in placed) {
            for (id in ids) manager.updateAppWidget(id, draw(views, kind, manager.getAppWidgetOptions(id)))
        }
    }

    private fun draw(views: WidgetViews, kind: HomeWidget, options: Bundle): RemoteViews {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            @Suppress("DEPRECATION")
            val sizes = options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
            // One for each way the phone can be held or folded.
            if (!sizes.isNullOrEmpty()) {
                return RemoteViews(sizes.distinct().take(4).associateWith { views.build(kind, it.width, it.height) })
            }
        }
        fun size(key: String, fallback: Int) = options.getInt(key).let { if (it > 0) it else fallback }.toFloat()
        val narrow = size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
        val low = size(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
        val wide = size(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, narrow.toInt())
        val high = size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, low.toInt())
        val portrait = views.build(kind, narrow, high)
        return if (wide == narrow && high == low) portrait else RemoteViews(views.build(kind, wide, low), portrait)
    }

    /** Taps go through the same door as notifications, and through the lock. */
    private fun open(context: Context, link: String): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        RidgeLinks.intent(context, link),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun schedule(context: Context, at: Long?) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val tick = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetTick::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (at == null) alarms.cancel(tick) else alarms.setWindow(AlarmManager.RTC, at, WINDOW, tick)
    }

    private fun canAdd(context: Context) = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        AppWidgetManager.getInstance(context)?.isRequestPinAppWidgetSupported == true

    private fun add(context: Context, key: String?): Boolean {
        val kind = HomeWidget.entries.firstOrNull { it.key == key } ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !canAdd(context)) return false
        return AppWidgetManager.getInstance(context)
            .requestPinAppWidget(ComponentName(context, kind.provider), null, null)
    }
}

/** The next frame has started, or the clock was changed. */
class WidgetTick : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        HomeWidgets.refresh(context, pending::finish)
    }
}

/** Android names each widget by its receiver, so these names cannot change. */
abstract class RidgeWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = redraw(context)

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = redraw(context)

    override fun onDisabled(context: Context) = redraw(context)

    private fun redraw(context: Context) {
        val pending = goAsync()
        HomeWidgets.refresh(context, pending::finish)
    }
}

class TodayWidget : RidgeWidget()

class UpNextWidget : RidgeWidget()

class CourseworkWidget : RidgeWidget()

class JammieWidget : RidgeWidget()
