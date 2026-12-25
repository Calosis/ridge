package za.ridge

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.Manifest
import android.os.Build
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.content.ActivityNotFoundException
import android.net.ConnectivityManager
import android.net.Uri
import android.provider.Settings
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private var downloadResult: MethodChannel.Result? = null
    private var downloadBytes: ByteArray? = null
    private var downloadEpoch = 0
    private var sessionChannel: MethodChannel? = null
    private var screenPrivacy: ScreenPrivacy? = null
    private var notificationResult: MethodChannel.Result? = null
    private var notificationOwner = ""
    private var notificationCodes = emptyList<String>()

    /**
     * Answers with the cookies for [url]. The first question of a start loads the whole web view
     * library, and Home would stand still for as long as that takes on the thread that draws it.
     */
    private fun readCookies(url: String, result: MethodChannel.Result) = cookieReader.execute {
        val cookies = try {
            CookieManager.getInstance().getCookie(url) ?: ""
        } catch (error: RuntimeException) {
            // This phone has no web view, or is updating it.
            runOnUiThread { result.error("cookies", error.message, null) }
            return@execute
        }
        runOnUiThread { result.success(cookies) }
    }

    /**
     * Removes the cookies of one host and says whether a sign-in may be left. Cookies that a whole
     * domain shares stay, and with them the UCT sign-in: at a UCT host only Amathuba's own count.
     */
    private fun sessionLeft(cookies: CookieManager, host: String, page: String): Boolean {
        val site = "https://$host"
        fun names() = (cookies.getCookie(site + page) ?: "").split(";")
            .map { it.substringBefore("=").trim() }.filter { it.isNotEmpty() }
        val paths = page.split("/").drop(1).runningFold("") { path, part -> "$path/$part" }
        WebStorage.getInstance().deleteOrigin(site)
        for (name in names()) for (path in paths) {
            cookies.setCookie(site, "$name=; Max-Age=0; Path=${path.ifEmpty { "/" }}; Secure")
        }
        return names().any { !host.endsWith(".uct.ac.za") || it.startsWith("d2l", ignoreCase = true) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        screenPrivacy = ScreenPrivacy(this, flutterEngine.dartExecutor.binaryMessenger)
        RidgeLinks.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        HomeWidgets.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        PaperReader.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        PageLoads.register(flutterEngine)
        sessionChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ridge/session")
        sessionChannel!!.setMethodCallHandler { call, result ->
            val cookies by lazy { CookieManager.getInstance() }
            when (call.method) {
                "shareRidge" -> {
                    val message = call.arguments as? String ?: "Ridge is an app for UCT students."
                    startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, message)
                    }, "Share Ridge"))
                    result.success(null)
                }
                "examCookies" -> readCookies("https://examtimetable.uct.ac.za/StudentTimeTable_List.aspx", result)
                "portalCookies" -> {
                    val path = call.argument<String>("path") ?: "/"
                    if (!path.startsWith("/") || path.startsWith("//") || path.contains("://")) result.error("path", "Invalid portal path", null)
                    else readCookies("https://uct.ombiel.co.uk" + path, result)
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
                    HomeWidgets.clear(this)
                    downloadEpoch++
                    if (downloadResult != null) finishActivity(4106)
                    downloadBytes = null
                    downloadResult?.success(false)
                    downloadResult = null
                    AlertNotifications.disable(this)
                    AlertNotifications.forgetExams(this)
                    notificationResult?.success(false)
                    notificationResult = null
                    notificationOwner = ""
                    notificationCodes = emptyList()
                    WebStorage.getInstance().deleteAllData()
                    cookies.removeAllCookies {
                        cookies.flush()
                        result.success(null)
                    }
                }
                "clearAmathubaSession" -> {
                    // Amathuba, and the service Ridge gets its sign-in from. Each with a page there,
                    // because a cookie can be meant for only a part of a site.
                    val left = listOf(
                        "amathuba.uct.ac.za" to "/d2l/auth/api/token",
                        "auth.brightspace.com" to "/oauth2/auth",
                    ).filter { (host, page) -> sessionLeft(cookies, host, page) }.map { it.first }
                    cookies.flush()
                    result.success(left)
                }
                "alertNotificationStatus" -> result.success(AlertNotifications.status(this))
                "assignExamCheck" -> {
                    val season = call.argument<String>("season")
                    val cycle = call.argument<String>("cycle")
                    val from = call.argument<Number>("from")
                    val until = call.argument<Number>("until")
                    AlertNotifications.assignExams(
                        this,
                        if (season == null || cycle == null || from == null || until == null) null
                        else ExamDuty(
                            season,
                            cycle,
                            call.argument<Number>("year")?.toInt() ?: 0,
                            from.toLong(),
                            until.toLong(),
                        ),
                    )
                    result.success(null)
                }
                "isMetered" -> result.success(
                    try {
                        getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered
                    } catch (_: SecurityException) {
                        true // Then Ridge downloads less.
                    },
                )
                "alertInboxRead" -> {
                    val owner = call.argument<String>("owner")
                    if (owner != null) {
                        AlertNotifications.inboxRead(this, owner, call.argument("codes") ?: emptyList())
                    }
                    result.success(null)
                }
                "openAlertSettings" -> {
                    openSettings(battery = call.argument<Boolean>("battery") == true)
                    result.success(null)
                }
                "setAlertNotifications" -> {
                    if (call.argument<Boolean>("enabled") != true) {
                        AlertNotifications.disable(this)
                        result.success(false)
                    } else if (notificationResult != null) {
                        result.error("busy", "A permission request is already open", null)
                    } else {
                        notificationOwner = call.argument<String>("owner") ?: ""
                        notificationCodes = call.argument("codes") ?: emptyList()
                        if (notificationOwner.toLongOrNull() == null) result.error("session", "Sign in first", null)
                        else if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            notificationResult = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4105)
                        } else result.success(AlertNotifications.enable(this, notificationOwner, notificationCodes))
                    }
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

    // File pickers, the share sheet and the browser all open through here.
    @Deprecated("Legacy activity result required by FlutterActivity")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        super.startActivityForResult(intent, requestCode, options)
        screenPrivacy?.openedOutside()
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
            notificationCodes = emptyList()
        }
    }

    /** Android's page for Ridge: its notifications, or the app with its battery use. */
    private fun openSettings(battery: Boolean) {
        val page = if (battery || Build.VERSION.SDK_INT < 26) {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        } else {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        }
        try {
            startActivity(page)
        } catch (_: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        RidgeLinks.onNewIntent(intent)
    }

    private companion object {
        /** One thread for as long as the app runs, also when Android makes this activity anew. */
        val cookieReader = Executors.newSingleThreadExecutor()
    }
}
