package dev.quds.quds_ide

import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "quds_control/browser")
            .setMethodCallHandler(::handleBrowserAndServerCall)
        MethodChannel(messenger, "quds_studio/browser")
            .setMethodCallHandler(::handleBrowserAndServerCall)
    }

    private fun handleBrowserAndServerCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openUrl" -> {
                val url = (call.argument<String>("url") ?: "").trim()
                if (url.startsWith("http://") || url.startsWith("https://")) {
                    // Guarantee our local web server stays exempt from Android's
                    // background freezer before handing focus over to Chrome.
                    if (isLoopbackUrl(url)) {
                        startWebForegroundService(url)
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                } else {
                    result.success(false)
                }
            }
            "startForegroundServer" -> {
                val url = (call.argument<String>("url") ?: "http://127.0.0.1").trim()
                result.success(startWebForegroundService(url))
            }
            "stopForegroundServer" -> {
                result.success(stopWebForegroundService())
            }
            else -> result.notImplemented()
        }
    }

    private fun isLoopbackUrl(url: String): Boolean {
        val host = Uri.parse(url).host?.lowercase() ?: return false
        return host == "127.0.0.1" || host == "localhost" || host == "::1"
    }

    private fun startWebForegroundService(url: String): Boolean {
        return try {
            val svc = Intent(this, QudsWebForegroundService::class.java).apply {
                action = QudsWebForegroundService.ACTION_START
                putExtra(QudsWebForegroundService.EXTRA_URL, url)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(svc)
            } else {
                startService(svc)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun stopWebForegroundService(): Boolean {
        return try {
            val svc = Intent(this, QudsWebForegroundService::class.java)
            stopService(svc)
            true
        } catch (_: Exception) {
            false
        }
    }
}
