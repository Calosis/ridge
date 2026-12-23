package za.ridge

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

/** Stops the page that a web view of Ridge is loading. The plugin has no call for it. */
internal object PageLoads {
    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "ridge/page").setMethodCallHandler { call, result ->
            if (call.method != "stop") {
                result.notImplemented()
            } else {
                @Suppress("DEPRECATION")
                (call.arguments as? Number)?.let { WebViewFlutterAndroidExternalApi.getWebView(engine, it.toLong()) }?.stopLoading()
                result.success(null)
            }
        }
    }
}
