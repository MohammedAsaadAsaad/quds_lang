package dev.quds.quds_player

import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val channelName = "quds.runtime/shortcuts"
    private var pendingQappPath: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        val extraPath = intent.getStringExtra("qapp_path")
        if (!extraPath.isNullOrBlank()) {
            pendingQappPath = extraPath
            return
        }
        val dataUri: Uri? = intent.data
        if (dataUri != null) {
            try {
                if (dataUri.scheme == "file" && dataUri.path != null) {
                    pendingQappPath = dataUri.path
                } else {
                    val inbox = File(filesDir, "qapp_inbox")
                    if (!inbox.exists()) inbox.mkdirs()
                    val target = File(inbox, "incoming_${System.currentTimeMillis()}.qapp")
                    contentResolver.openInputStream(dataUri)?.use { input ->
                        FileOutputStream(target).use { output ->
                            input.copyTo(output)
                        }
                    }
                    pendingQappPath = target.absolutePath
                }
            } catch (_: Exception) {
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLaunchQappPath" -> {
                        val path = pendingQappPath
                        pendingQappPath = null
                        result.success(path)
                    }
                    "pinShortcut" -> {
                        val id = call.argument<String>("id") ?: "quds_app"
                        val shortLabel = call.argument<String>("shortLabel") ?: "Quds App"
                        val longLabel = call.argument<String>("longLabel") ?: shortLabel
                        val qappPath = call.argument<String>("qappPath") ?: ""
                        val iconBytes = call.argument<ByteArray>("iconPng")

                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val sm = getSystemService(ShortcutManager::class.java)
                        if (sm == null || !sm.isRequestPinShortcutSupported) {
                            result.success(false)
                            return@setMethodCallHandler
                        }

                        val launchIntent = Intent(this, MainActivity::class.java).apply {
                            action = Intent.ACTION_VIEW
                            putExtra("qapp_path", qappPath)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                        }

                        val icon: Icon = if (iconBytes != null && iconBytes.isNotEmpty()) {
                            val bmp = BitmapFactory.decodeByteArray(iconBytes, 0, iconBytes.size)
                            if (bmp != null) Icon.createWithBitmap(bmp)
                            else Icon.createWithResource(this, R.mipmap.ic_launcher)
                        } else {
                            Icon.createWithResource(this, R.mipmap.ic_launcher)
                        }

                        val info = ShortcutInfo.Builder(this, id)
                            .setShortLabel(shortLabel)
                            .setLongLabel(longLabel)
                            .setIcon(icon)
                            .setIntent(launchIntent)
                            .build()

                        val ok = sm.requestPinShortcut(info, null)
                        result.success(ok)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
