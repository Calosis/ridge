package za.ridge

import android.app.Activity
import android.app.admin.DevicePolicyManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Hides the window from screenshots and the recent apps list while Dart says a
 * password can be typed, and tells Dart when Ridge itself opens another screen.
 * For the app lock it names what the phone can recognise its owner by, and opens
 * the page where a screen lock is set.
 */
class ScreenPrivacy(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "ridge/privacy")

    init {
        val window = activity.window
        // A page from before a restart is no longer there to clear it.
        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setPrivate" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "unlockWays" -> result.success(
                    listOf(
                        "fingerprint" to PackageManager.FEATURE_FINGERPRINT,
                        "face" to PackageManager.FEATURE_FACE,
                    ).filter { (_, feature) -> activity.packageManager.hasSystemFeature(feature) }
                        .map { (name, _) -> name },
                )
                "setScreenLock" -> result.success(setScreenLock())
                else -> result.notImplemented()
            }
        }
    }

    /** The phone's own page for a new screen lock, or the nearest one it has. */
    private fun setScreenLock(): Boolean {
        for (page in listOf(
            DevicePolicyManager.ACTION_SET_NEW_PASSWORD,
            Settings.ACTION_SECURITY_SETTINGS,
            Settings.ACTION_SETTINGS,
        )) {
            try {
                activity.startActivity(Intent(page))
                return true
            } catch (_: ActivityNotFoundException) {
                // The next one is more general.
            } catch (_: SecurityException) {
                // Some phones keep the first one to themselves.
            }
        }
        return false
    }

    fun openedOutside() = channel.invokeMethod("openedOutside", null)
}
