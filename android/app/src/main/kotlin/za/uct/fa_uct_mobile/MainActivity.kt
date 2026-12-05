package za.uct.fa_uct_mobile

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.Manifest
import android.os.Build
import android.content.Intent
import android.content.pm.PackageManager

class MainActivity : FlutterFragmentActivity() {
    private var downloadResult: MethodChannel.Result? = null
    private var downloadBytes: ByteArray? = null
    private var downloadEpoch = 0
    private var sessionChannel: MethodChannel? = null
    private var notificationResult: MethodChannel.Result? = null
    private var notificationOwner = ""
    private var notificationCodes = emptySet<String>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        sessionChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ridge/session")
        sessionChannel!!.setMethodCallHandler { call, result ->
            val cookies = CookieManager.getInstance()
            when (call.method) {
                "shareRidge" -> {
                    val message = call.arguments as? String ?: "Ridge — your UCT campus companion."
                    startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, message)
                    }, "Share Ridge"))
                    result.success(null)
                }
                "examCookies" -> {
                    result.success(cookies.getCookie("https://examtimetable.uct.ac.za/StudentTimeTable_List.aspx") ?: "")
                }
                "portalCookies" -> {
                    val path = call.argument<String>("path") ?: "/"
                    if (!path.startsWith("/") || path.startsWith("//") || path.contains("://")) result.error("path", "Invalid portal path", null)
                    else result.success(cookies.getCookie("https://uct.ombiel.co.uk" + path) ?: "")
                }
                "storePortalCookies" -> {
                    val path = call.argument<String>("path") ?: "/"
                    val values = call.argument<List<String>>("cookies") ?: emptyList()
                    if (!path.startsWith("/") || path.startsWith("//") || path.contains("://")) result.error("path", "Invalid portal path", null)
                    else {
                        fun store(index: Int) {
                            if (index >= values.size) {
                                cookies.flush()
                                result.success(null)
                            } else {
                                cookies.setCookie("https://uct.ombiel.co.uk" + path, values[index]) {
                                    store(index + 1)
                                }
                            }
                        }
                        store(0)
                    }
                }
                "saveMailAttachment" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name") ?: "attachment"
                    val mime = call.argument<String>("contentType") ?: "application/octet-stream"
                    if (downloadResult != null) result.error("busy", "Another save is already open", null)
                    else if (bytes == null || bytes.size > 50 * 1024 * 1024) result.error("file", "The attachment could not be saved", null)
                    else {
                        downloadBytes = bytes
                        downloadResult = result
                        try {
                            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = mime
                                putExtra(Intent.EXTRA_TITLE, name)
                            }, 4106)
                        } catch (_: Exception) {
                            downloadBytes = null
                            downloadResult = null
                            result.error("save", "No file picker is available", null)
                        }
                    }
                }
                "clearPortalSession" -> {
                    downloadEpoch++
                    if (downloadResult != null) finishActivity(4106)
                    downloadBytes = null
                    downloadResult?.success(false)
                    downloadResult = null
                    AlertNotifications.disable(this)
                    notificationResult?.success(false)
                    notificationResult = null
                    notificationOwner = ""
                    notificationCodes = emptySet()
                    WebStorage.getInstance().deleteAllData()
                    cookies.removeAllCookies {
                        cookies.flush()
                        result.success(null)
                    }
                }
                "alertNotificationsEnabled" -> result.success(AlertNotifications.enabled(this))
                "setAlertNotifications" -> {
                    if (call.argument<Boolean>("enabled") != true) {
                        AlertNotifications.disable(this)
                        result.success(false)
                    } else if (notificationResult != null) {
                        result.error("busy", "A permission request is already open", null)
                    } else {
                        notificationOwner = call.argument<String>("owner") ?: ""
                        notificationCodes = (call.argument<List<String>>("codes") ?: emptyList()).toSet()
                        if (notificationOwner.toLongOrNull() == null) result.error("session", "Sign in first", null)
                        else if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            notificationResult = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4105)
                        } else result.success(AlertNotifications.enable(this, notificationOwner, notificationCodes))
                    }
                }
                "initialStudentArea" -> {
                    val open = intent?.getBooleanExtra(AlertNotifications.OPEN_ALERTS, false) == true
                    intent?.removeExtra(AlertNotifications.OPEN_ALERTS)
                    result.success(if (open) "alerts" else null)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Legacy activity result required by FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4106) return
        val result = downloadResult ?: return
        val bytes = downloadBytes
        val uri = data?.data
        val epoch = downloadEpoch
        downloadBytes = null
        if (resultCode != android.app.Activity.RESULT_OK || uri == null || bytes == null) {
            downloadResult = null
            result.success(false)
            return
        }
        Thread {
            var success = false
            try {
                if (epoch == downloadEpoch) {
                    contentResolver.openOutputStream(uri, "w")?.use { stream ->
                        stream.write(bytes)
                        success = true
                    }
                }
            } catch (_: Exception) {
                // Keep attachment bytes and paths out of logs.
            }
            runOnUiThread {
                if (downloadResult === result) {
                    downloadResult = null
                    if (success) result.success(true)
                    else result.error("save", "The attachment could not be saved", null)
                }
            }
        }.start()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4105) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            notificationResult?.success(granted && AlertNotifications.enable(this, notificationOwner, notificationCodes))
            notificationResult = null
            notificationOwner = ""
            notificationCodes = emptySet()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(AlertNotifications.OPEN_ALERTS, false)) {
            intent.removeExtra(AlertNotifications.OPEN_ALERTS)
            sessionChannel?.invokeMethod("openStudentAlerts", null)
        }
    }
}
