package dev.quds.quds_player

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val channelName = "quds.runtime/shortcuts"
    private val systemServiceChannelName = "quds.runtime/system_service"
    private val pickQappRequestCode = 9412
    private val pickMultiQappRequestCode = 9413
    private var pendingQappPath: String? = null
    private var pendingOpenServicesManager: Boolean = false
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingMultiPickResult: MethodChannel.Result? = null

    private var methodChannel: MethodChannel? = null
    private var systemServiceChannel: MethodChannel? = null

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
                val stamp = "${System.currentTimeMillis()}_${(Math.random() * 10000).toInt()}"
                val tmpTarget = File(inbox, "${prefix}_$stamp.tmp")
                contentResolver.openInputStream(dataUri)?.use { input ->
                    FileOutputStream(tmpTarget).use { output ->
                        input.copyTo(output)
                    }
                }
                if (!tmpTarget.exists() || tmpTarget.length() <= 0) return null
                // Detect ZIP archive via PK\x03\x04 magic bytes so batch .zip imports work cleanly
                val head = ByteArray(4)
                val readLen = tmpTarget.inputStream().use { it.read(head) }
                val isZip = readLen == 4 &&
                    head[0] == 0x50.toByte() &&
                    head[1] == 0x4B.toByte() &&
                    head[2] == 0x03.toByte() &&
                    head[3] == 0x04.toByte()
                val ext = if (isZip) "zip" else "qapp"
                val finalTarget = File(inbox, "${prefix}_$stamp.$ext")
                if (tmpTarget.renameTo(finalTarget)) finalTarget.absolutePath else tmpTarget.absolutePath
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun handleIncomingIntent(intent: Intent?, notifyFlutter: Boolean) {
        if (intent == null) return
        if (intent.getBooleanExtra("open_services_manager", false)) {
            if (notifyFlutter && systemServiceChannel != null) {
                systemServiceChannel?.invokeMethod("onOpenServicesManager", null)
            } else {
                pendingOpenServicesManager = true
            }
            return
        }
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
        } else if (requestCode == pickMultiQappRequestCode) {
            val cb = pendingMultiPickResult
            pendingMultiPickResult = null
            if (cb == null) return
            if (resultCode != Activity.RESULT_OK || data == null) {
                cb.success(emptyList<String>())
                return
            }
            val paths = mutableListOf<String>()
            val clip = data.clipData
            if (clip != null && clip.itemCount > 0) {
                for (i in 0 until clip.itemCount) {
                    val uri = clip.getItemAt(i).uri
                    if (uri != null) {
                        copyUriToInbox(uri, "batch_$i")?.let { paths.add(it) }
                    }
                }
            } else if (data.data != null) {
                copyUriToInbox(data.data!!, "batch_0")?.let { paths.add(it) }
            }
            cb.success(paths)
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
                "pickQappFiles" -> {
                    pendingMultiPickResult?.success(emptyList<String>())
                    pendingMultiPickResult = result
                    val picker = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(picker, pickMultiQappRequestCode)
                    } catch (e: Exception) {
                        pendingMultiPickResult = null
                        result.error("PICK_MULTI_ERROR", e.message, null)
                    }
                }
                "shareQappFile" -> {
                    val filePath = call.argument<String>("filePath") ?: ""
                    val title = call.argument<String>("title") ?: "Share .qapp"
                    val fileName = call.argument<String>("fileName") ?: "app.qapp"
                    try {
                        val src = File(filePath)
                        if (!src.exists()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val shareDir = File(cacheDir, "shared_qapp")
                        if (!shareDir.exists()) shareDir.mkdirs()
                        val dst = File(shareDir, fileName)
                        src.copyTo(dst, overwrite = true)
                        val uri = FileProvider.getUriForFile(
                            this,
                            "${packageName}.fileprovider",
                            dst
                        )
                        val shareIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "application/x-quds-app"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            putExtra(Intent.EXTRA_SUBJECT, title)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(shareIntent, title))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_ERROR", e.message, null)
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

        val svcCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, systemServiceChannelName)
        systemServiceChannel = svcCh
        svcCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "setOsBootAutoStart" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val title = call.argument<String>("title") ?: "مشغّل قدس — نشط مع بدء النظام"
                    val subtitle = call.argument<String>("subtitle") ?: "اضغط لفتح واجهة ضبط الخدمات والنسخ"
                    getSharedPreferences(QudsBootReceiver.PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .putBoolean(QudsBootReceiver.KEY_OS_BOOT_AUTOSTART, enabled)
                        .apply()
                    if (enabled) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val granted = ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED
                            if (!granted) {
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    9414
                                )
                            }
                        }
                        QudsPlayerForegroundService.startOrUpdate(this, title, subtitle)
                        result.success("Enabled Android boot service host")
                    } else {
                        QudsPlayerForegroundService.stop(this)
                        result.success("Disabled Android boot service host")
                    }
                }
                "syncForegroundService" -> {
                    val activeCount = call.argument<Int>("activeCount") ?: 0
                    val keepAlive = call.argument<Boolean>("keepAlive") ?: false
                    val title = call.argument<String>("title") ?: "مشغّل قدس — مضيف الخدمات"
                    val subtitle = call.argument<String>("subtitle") ?: "الخدمات النشطة: $activeCount"
                    if (activeCount > 0 || keepAlive) {
                        QudsPlayerForegroundService.startOrUpdate(this, title, subtitle)
                    } else {
                        QudsPlayerForegroundService.stop(this)
                    }
                    result.success(true)
                }
                "consumeOpenServicesRequest" -> {
                    val pending = pendingOpenServicesManager
                    pendingOpenServicesManager = false
                    result.success(pending)
                }
                else -> result.notImplemented()
            }
        }
    }
}
