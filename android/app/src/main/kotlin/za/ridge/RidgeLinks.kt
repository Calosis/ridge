package za.ridge

import android.app.Activity
import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Taps from outside the app, on a widget or a notification, as `ridge://open/…`
 * links. lib/app/ridge_links.dart decides which links exist and what they open.
 */
object RidgeLinks {
    private const val ACTION = "za.ridge.OPEN_LINK"
    private const val LINK = "ridge.link"

    private var channel: MethodChannel? = null
    private var pending: String? = null

    /** Dart has asked for the first link, so later ones go straight to it. */
    private var listening = false

    /**
     * Opens Ridge at [link]. Android ignores extras when it compares pending
     * intents, so the link is part of the action too. It stays out of the data,
     * where Flutter would read it as a route of its own.
     */
    fun intent(context: Context, link: String): Intent =
        Intent(context, MainActivity::class.java)
            .setAction("$ACTION $link")
            .putExtra(LINK, link)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        listening = false
        pending = take(activity.intent)
        channel = MethodChannel(messenger, "ridge/links").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "initialLink") {
                    result.notImplemented()
                } else {
                    listening = true
                    result.success(pending)
                    pending = null
                }
            }
        }
    }

    fun onNewIntent(intent: Intent) {
        val link = take(intent) ?: return
        if (listening) channel?.invokeMethod("openLink", link) else pending = link
    }

    private fun take(intent: Intent?): String? {
        // Opening Ridge from Recents delivers its first intent a second time.
        val again = Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY
        if (intent == null || intent.flags and again != 0) return null

        return try {
            intent.getStringExtra(LINK).also { intent.removeExtra(LINK) }
        } catch (_: RuntimeException) {
            null // Another app can send extras that do not unpack.
        }
    }
}
