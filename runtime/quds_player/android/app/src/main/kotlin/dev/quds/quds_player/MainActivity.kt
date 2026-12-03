package dev.quds.quds_player

import android.app.Activity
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
    private val pickQappRequestCode = 9412
    private var pendingQappPath: String? = null
    private var pendingPickResult: MethodChannel.Result? = null

    private var methodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent, notifyFlutter = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent, notifyFlutter = true)
    }

    private fun copyUriToInbox(dataUri: Uri, prefix: String): String? {
        return try {
            if (dataUri.scheme == "file" && dataUri.path != null) {
                dataUri.path
            } else {
                val inbox = File(filesDir, "qapp_inbox")
                if (!inbox.exists()) inbox.mkdirs()
                val target = File(inbox, "${prefix}_${System.currentTimeMillis()}.qapp")
                contentResolver.openInputStream(dataUri)?.use { input ->
                    FileOutputStream(target).use { output ->
                        input.copyTo(output)
                    }
                }
                if (target.exists() && target.length() > 0) target.absolutePath else null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun handleIncomingIntent(intent: Intent?, notifyFlutter: Boolean) {
        if (intent == null) return
        var resolvedPath: String? = null
        val extraPath = intent.getStringExtra("qapp_path")
        if (!extraPath.isNullOrBlank()) {
            resolvedPath = "SHORTCUT:$extraPath"
        } else if (intent.action == Intent.ACTION_SEND) {
            @Suppress("DEPRECATION")
            val streamUri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            if (streamUri != null) {
                resolvedPath = copyUriToInbox(streamUri, "shared")
            }
        } else {
            val dataUri: Uri? = intent.data
                ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            if (dataUri != null) {
                resolvedPath = copyUriToInbox(dataUri, "incoming")
            }
        }
        if (!resolvedPath.isNullOrBlank()) {
            if (notifyFlutter && methodChannel != null) {
                methodChannel?.invokeMethod("onIncomingQapp", resolvedPath)
            } else {
                pendingQappPath = resolvedPath
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == pickQappRequestCode) {
            val cb = pendingPickResult
            pendingPickResult = null
            if (cb == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                cb.success(null)
                return
            }
            val copied = copyUriToInbox(data.data!!, "picked")
            cb.success(copied)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel = ch
        ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLaunchQappPath" -> {
                        val path = pendingQappPath
                        pendingQappPath = null
                        result.success(path)
                    }
                    "pickQappFile" -> {
                        pendingPickResult?.success(null)
                        pendingPickResult = result
                        val picker = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(picker, pickQappRequestCode)
                        } catch (e: Exception) {
                            pendingPickResult = null
                            result.error("PICK_ERROR", e.message, null)
                        }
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
