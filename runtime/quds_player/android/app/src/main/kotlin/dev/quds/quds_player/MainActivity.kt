package dev.quds.quds_player

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.bluetooth.BluetoothManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.drawable.Icon
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.graphics.Color
import android.graphics.Typeface
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

open class MainActivity : FlutterActivity(), SensorEventListener {
    private val channelName = "quds.runtime/shortcuts"
    private val systemServiceChannelName = "quds.runtime/system_service"
    private val capabilitiesChannelName = "quds.runtime/capabilities"
    private val homeWidgetsChannelName = "quds.runtime/home_widgets"
    private val pickQappRequestCode = 9412
    private val pickMultiQappRequestCode = 9413
    private val osPermRequestCode = 9420
    private val scanQrRequestCode = 9425
    private val scanQrPermRequestCode = 9426
    private var pendingQappPath: String? = null
    private var pendingOpenServicesManager: Boolean = false
    private var pendingOpenStorageManager: Boolean = false
    private var pendingNotificationAction: Map<String, Any?>? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingMultiPickResult: MethodChannel.Result? = null
    private var pendingOsPermResult: MethodChannel.Result? = null
    private var pendingScanQrResult: MethodChannel.Result? = null
    private var pendingScanQrPrompt: String = "Scan QR Code"

    private var methodChannel: MethodChannel? = null
    private var systemServiceChannel: MethodChannel? = null
    private var capabilitiesChannel: MethodChannel? = null
    private var homeWidgetsChannel: MethodChannel? = null
    private var arcadeAudioEngine: QudsArcadeAudioEngine? = null

    // General-purpose lazy hardware orientation / magnetic compass state
    private var compassRequested: Boolean = false
    private var compassRegistered: Boolean = false
    private var hasCompassReading: Boolean = false
    private var smoothedHeadingDeg: Double = 0.0
    private var smoothedSin: Double = 0.0
    private var smoothedCos: Double = 1.0
    private var latestPitchDeg: Double = 0.0
    private var latestRollDeg: Double = 0.0
    private var compassAccuracy: Int = 0
    private var lastAccel: FloatArray? = null
    private var lastMagnet: FloatArray? = null

    private fun startCompassIfAvailable() {
        compassRequested = true
        if (compassRegistered) return
        val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
        val rot = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        if (rot != null) {
            sm.registerListener(this, rot, SensorManager.SENSOR_DELAY_GAME)
            compassRegistered = true
            return
        }
        val acc = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        val mag = sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        if (acc != null && mag != null) {
            sm.registerListener(this, acc, SensorManager.SENSOR_DELAY_GAME)
            sm.registerListener(this, mag, SensorManager.SENSOR_DELAY_GAME)
            compassRegistered = true
        }
    }

    private fun stopCompassListener() {
        if (!compassRegistered) return
        val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        sm?.unregisterListener(this)
        compassRegistered = false
    }

    private fun updateOrientationFromMatrix(rotMat: FloatArray) {
        val orient = FloatArray(3)
        SensorManager.getOrientation(rotMat, orient)
        val rawDeg = ((Math.toDegrees(orient[0].toDouble()) % 360.0) + 360.0) % 360.0
        val rad = Math.toRadians(rawDeg)
        val alpha = 0.28
        if (!hasCompassReading) {
            smoothedSin = sin(rad)
            smoothedCos = cos(rad)
            hasCompassReading = true
        } else {
            smoothedSin = smoothedSin * (1.0 - alpha) + sin(rad) * alpha
            smoothedCos = smoothedCos * (1.0 - alpha) + cos(rad) * alpha
        }
        val filtered = Math.toDegrees(atan2(smoothedSin, smoothedCos))
        smoothedHeadingDeg = ((filtered % 360.0) + 360.0) % 360.0
        latestPitchDeg = Math.toDegrees(orient[1].toDouble())
        latestRollDeg = Math.toDegrees(orient[2].toDouble())
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null) return
        when (event.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR -> {
                val rotMat = FloatArray(9)
                SensorManager.getRotationMatrixFromVector(rotMat, event.values)
                updateOrientationFromMatrix(rotMat)
            }
            Sensor.TYPE_ACCELEROMETER -> {
                lastAccel = event.values.clone()
                val a = lastAccel
                val m = lastMagnet
                if (a != null && m != null) {
                    val rotMat = FloatArray(9)
                    if (SensorManager.getRotationMatrix(rotMat, null, a, m)) {
                        updateOrientationFromMatrix(rotMat)
                    }
                }
            }
            Sensor.TYPE_MAGNETIC_FIELD -> {
                lastMagnet = event.values.clone()
                val a = lastAccel
                val m = lastMagnet
                if (a != null && m != null) {
                    val rotMat = FloatArray(9)
                    if (SensorManager.getRotationMatrix(rotMat, null, a, m)) {
                        updateOrientationFromMatrix(rotMat)
                    }
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        if (sensor?.type == Sensor.TYPE_MAGNETIC_FIELD || sensor?.type == Sensor.TYPE_ROTATION_VECTOR) {
            compassAccuracy = accuracy
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent, notifyFlutter = false)
    }

    override fun onResume() {
        super.onResume()
        if (compassRequested) {
            startCompassIfAvailable()
        }
    }

    override fun onPause() {
        stopCompassListener()
        super.onPause()
    }

    override fun onDestroy() {
        arcadeAudioEngine?.release()
        arcadeAudioEngine = null
        QudsWidgetRenderManager.detachForegroundChannel(homeWidgetsChannel)
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent, notifyFlutter = true)
    }

    private fun decodeRoundedPackageIcon(pngBytes: ByteArray?): Bitmap? {
        if (pngBytes == null || pngBytes.isEmpty()) return null
        return try {
            val raw = BitmapFactory.decodeByteArray(pngBytes, 0, pngBytes.size) ?: return null
            val targetSize = 144
            val scaled = Bitmap.createScaledBitmap(raw, targetSize, targetSize, true)
            val out = Bitmap.createBitmap(targetSize, targetSize, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val rect = Rect(0, 0, targetSize, targetSize)
            val rectF = RectF(rect)
            val radius = targetSize * 0.24f
            canvas.drawRoundRect(rectF, radius, radius, paint)
            paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            canvas.drawBitmap(scaled, rect, rect, paint)
            if (scaled != raw) scaled.recycle()
            raw.recycle()
            out
        } catch (_: Exception) {
            null
        }
    }

    private fun buildAdaptiveIconTriple(
        iconPng: ByteArray?,
        accentColor: Int,
        appName: String,
    ): Triple<ByteArray, ByteArray, ByteArray> {
        val raw = if (iconPng != null && iconPng.isNotEmpty()) {
            try {
                BitmapFactory.decodeByteArray(iconPng, 0, iconPng.size)
            } catch (_: Throwable) {
                null
            }
        } else {
            null
        }

        val bgColor = if (raw != null && raw.width >= 4 && raw.height >= 4) {
            val corners = listOf(
                raw.getPixel(2, 2),
                raw.getPixel(raw.width - 3, 2),
                raw.getPixel(2, raw.height - 3),
                raw.getPixel(raw.width - 3, raw.height - 3),
            )
            val opaque = corners.filter { Color.alpha(it) >= 220 }
            if (opaque.isNotEmpty()) {
                val r = opaque.sumOf { Color.red(it) } / opaque.size
                val g = opaque.sumOf { Color.green(it) } / opaque.size
                val b = opaque.sumOf { Color.blue(it) } / opaque.size
                Color.rgb(r, g, b)
            } else {
                accentColor or 0xFF000000.toInt()
            }
        } else {
            accentColor or 0xFF000000.toInt()
        }

        fun encodePng(bmp: Bitmap): ByteArray {
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            bmp.recycle()
            return out.toByteArray()
        }

        // 1. Adaptive Background (432x432 solid edge-matched color)
        val bgBmp = Bitmap.createBitmap(432, 432, Bitmap.Config.ARGB_8888)
        Canvas(bgBmp).drawColor(bgColor)

        // 2. Adaptive Foreground (432x432 with icon centered inside safe zone)
        val fgBmp = Bitmap.createBitmap(432, 432, Bitmap.Config.ARGB_8888)
        val fgCanvas = Canvas(fgBmp)
        if (raw != null) {
            val pad = 54 // 324x324 centered (75% of 432px canvas, ideal for One UI & Pixel masks)
            val dst = Rect(pad, pad, 432 - pad, 432 - pad)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            fgCanvas.drawBitmap(raw, null, dst, paint)
        } else {
            val glyph = appName.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "Q"
            val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                textSize = 176f
                typeface = Typeface.DEFAULT_BOLD
                textAlign = Paint.Align.CENTER
            }
            val fm = textPaint.fontMetrics
            val cy = 216f - (fm.ascent + fm.descent) / 2f
            fgCanvas.drawText(glyph, 216f, cy, textPaint)
        }

        // 3. Legacy Launcher Icon (192x192 rounded square)
        val legacyBmp = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888)
        val legCanvas = Canvas(legacyBmp)
        val legPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val legRectF = RectF(0f, 0f, 192f, 192f)
        legPaint.color = bgColor
        legCanvas.drawRoundRect(legRectF, 42f, 42f, legPaint)
        if (raw != null) {
            val clipOut = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888)
            val c = Canvas(clipOut)
            val p = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            c.drawRoundRect(legRectF, 42f, 42f, p)
            p.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            c.drawBitmap(raw, null, Rect(0, 0, 192, 192), p)
            legCanvas.drawBitmap(clipOut, 0f, 0f, null)
            clipOut.recycle()
        } else {
            val glyph = appName.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "Q"
            val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                textSize = 96f
                typeface = Typeface.DEFAULT_BOLD
                textAlign = Paint.Align.CENTER
            }
            val fm = textPaint.fontMetrics
            val cy = 96f - (fm.ascent + fm.descent) / 2f
            legCanvas.drawText(glyph, 96f, cy, textPaint)
        }

        raw?.recycle()
        return Triple(encodePng(legacyBmp), encodePng(fgBmp), encodePng(bgBmp))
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
        if (intent.hasExtra("notif_pkg_id") || intent.hasExtra("notif_action")) {
            val cancelId = intent.getIntExtra("notif_cancel_id", -1)
            if (cancelId > 0) {
                try {
                    getSystemService(NotificationManager::class.java)?.cancel(cancelId)
                } catch (_: Exception) {}
            }
            val pkgId = intent.getStringExtra("notif_pkg_id") ?: ""
            val qappPath = intent.getStringExtra("notif_qapp_path") ?: ""
            val action = intent.getStringExtra("notif_action") ?: "_notification_tap"
            val payload = intent.getStringExtra("notif_payload") ?: "{}"
            intent.removeExtra("notif_pkg_id")
            intent.removeExtra("notif_qapp_path")
            intent.removeExtra("notif_action")
            intent.removeExtra("notif_payload")
            intent.removeExtra("notif_cancel_id")
            val event = mapOf(
                "packageId" to pkgId,
                "qappPath" to qappPath,
                "action" to action,
                "payload" to payload
            )
            if (notifyFlutter && capabilitiesChannel != null) {
                capabilitiesChannel?.invokeMethod("onNotificationAction", event)
            } else {
                pendingNotificationAction = event
            }
            return
        }
        if (intent.getBooleanExtra("open_storage_manager", false)) {
            intent.removeExtra("open_storage_manager")
            if (notifyFlutter && systemServiceChannel != null) {
                systemServiceChannel?.invokeMethod("onOpenStorageManager", null)
            } else {
                pendingOpenStorageManager = true
            }
            return
        }
        if (intent.getBooleanExtra("open_services_manager", false)) {
            intent.removeExtra("open_services_manager")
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
        } else if (requestCode == scanQrRequestCode) {
            val cb = pendingScanQrResult
            pendingScanQrResult = null
            if (cb == null) return
            val scanned = data?.getStringExtra("SCAN_RESULT")
            if (resultCode == Activity.RESULT_OK && !scanned.isNullOrEmpty()) {
                cb.success(mapOf("ok" to true, "text" to scanned))
            } else {
                cb.success(mapOf("ok" to false, "cancelled" to true, "text" to ""))
            }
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
                "isStandaloneAppInstalled" -> {
                    val pkgId = call.argument<String>("packageId") ?: ""
                    val androidPkg = QudsWebApkMinter.sanitizeAndroidPackageName(pkgId)
                    try {
                        @Suppress("DEPRECATION")
                        val pInfo = packageManager.getPackageInfo(androidPkg, 0)
                        result.success(
                            mapOf(
                                "installed" to true,
                                "androidPackage" to androidPkg,
                                "versionName" to (pInfo.versionName ?: "")
                            )
                        )
                    } catch (_: Exception) {
                        result.success(
                            mapOf(
                                "installed" to false,
                                "androidPackage" to androidPkg,
                                "versionName" to ""
                            )
                        )
                    }
                }
                "uninstallStandaloneApp" -> {
                    val pkgId = call.argument<String>("packageId") ?: ""
                    val androidPkg = QudsWebApkMinter.sanitizeAndroidPackageName(pkgId)
                    try {
                        @Suppress("DEPRECATION")
                        val delIntent = Intent(Intent.ACTION_DELETE, Uri.parse("package:$androidPkg")).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(delIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "installStandaloneApp" -> {
                    val pkgId = call.argument<String>("packageId") ?: ""
                    val appName = call.argument<String>("appName") ?: pkgId
                    val versionName = call.argument<String>("versionName") ?: "1.0.0"
                    val qappPath = call.argument<String>("qappPath") ?: ""
                    val iconPng = call.argument<ByteArray>("iconPng")
                    val accentColor = call.argument<Number>("accentColor")?.toInt() ?: 0xFF0D9488.toInt()
                    val androidPkg = QudsWebApkMinter.sanitizeAndroidPackageName(pkgId)

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        try {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(permIntent)
                        } catch (_: Exception) {
                        }
                        result.success(
                            mapOf(
                                "ok" to false,
                                "needsPermission" to true,
                                "androidPackage" to androidPkg
                            )
                        )
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val tplBytes = assets.open("flutter_assets/assets/templates/quds_webapk_shell.apk")
                                .use { it.readBytes() }
                            val keyFile = File(filesDir, "quds_webapk_signing_key.bin")
                            val identity = QudsApkSigner.loadOrCreateIdentity(keyFile)
                            val (legacyPng, fgPng, bgPng) = buildAdaptiveIconTriple(iconPng, accentColor, appName)
                            val minted = QudsWebApkMinter.mintSignedApk(
                                templateApkBytes = tplBytes,
                                packageId = pkgId,
                                appLabel = appName,
                                versionName = versionName,
                                qappPath = qappPath,
                                legacyIconPng = legacyPng,
                                adaptiveFgPng = fgPng,
                                adaptiveBgPng = bgPng,
                                identity = identity,
                            )
                            val outDir = File(cacheDir, "standalone_apks")
                            if (!outDir.exists()) outDir.mkdirs()
                            val apkFile = File(outDir, "${minted.androidPackage}.apk")
                            apkFile.writeBytes(minted.apkBytes)

                            val uri = FileProvider.getUriForFile(
                                this,
                                "${packageName}.fileprovider",
                                apkFile
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            runOnUiThread {
                                try {
                                    startActivity(installIntent)
                                    result.success(
                                        mapOf(
                                            "ok" to true,
                                            "androidPackage" to minted.androidPackage,
                                            "versionCode" to minted.versionCode,
                                            "apkSizeBytes" to minted.apkBytes.size
                                        )
                                    )
                                } catch (e: Exception) {
                                    result.success(
                                        mapOf(
                                            "ok" to false,
                                            "error" to (e.message ?: e.toString())
                                        )
                                    )
                                }
                            }
                        } catch (e: Throwable) {
                            runOnUiThread {
                                result.success(
                                    mapOf(
                                        "ok" to false,
                                        "error" to (e.message ?: e.toString())
                                    )
                                )
                            }
                        }
                    }.start()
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
                "consumeOpenStorageRequest" -> {
                    val pending = pendingOpenStorageManager
                    pendingOpenStorageManager = false
                    result.success(pending)
                }
                else -> result.notImplemented()
            }
        }

        val hwCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, homeWidgetsChannelName)
        homeWidgetsChannel = hwCh
        if (this !is WidgetConfigActivity) {
            QudsWidgetRenderManager.attachForegroundChannel(hwCh)
        }
        hwCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "getWidgetConfig" -> {
                    val wid = call.argument<Number>("widgetId")?.toInt() ?: AppWidgetManager.INVALID_APPWIDGET_ID
                    val rec = QudsHomeWidgetStore.get(this, wid)
                    if (rec == null) {
                        result.success(null)
                    } else {
                        result.success(rec.toFlutterRequestMap(this))
                    }
                }
                "saveAndFinishWidgetConfig" -> {
                    try {
                        val wid = call.argument<Number>("widgetId")?.toInt() ?: AppWidgetManager.INVALID_APPWIDGET_ID
                        val pkgId = call.argument<String>("packageId")?.trim().orEmpty()
                        val pkgName = call.argument<String>("packageName")?.trim().orEmpty().ifEmpty { pkgId }
                        val qappPath = call.argument<String>("qappPath")?.trim().orEmpty()
                        val workDirPath = call.argument<String>("workDirPath")?.trim().orEmpty()
                        val configJson = call.argument<String>("configJson") ?: "{}"
                        val widthDp = call.argument<Number>("widthDp")?.toFloat() ?: 320f
                        val heightDp = call.argument<Number>("heightDp")?.toFloat() ?: 160f
                        val refreshMin = call.argument<Number>("refreshMinutes")?.toInt() ?: 15
                        val nextUpdateMs = call.argument<Number>("nextUpdateMs")?.toLong() ?: 0L
                        val pngBytes = call.argument<ByteArray>("pngBytes")
                        val controlsJson = call.argument<String>("controlsJson")?.takeIf { it.isNotBlank() } ?: "[]"
                        val seekEnabled = call.argument<Boolean>("seekEnabled") == true
                        val hideRefreshButton = call.argument<Boolean>("hideRefreshButton") == true

                        if (wid > 0 && pkgId.isNotEmpty()) {
                            val record = QudsHomeWidgetStore.WidgetRecord(
                                widgetId = wid,
                                packageId = pkgId,
                                packageName = pkgName,
                                qappPath = qappPath,
                                workDirPath = workDirPath,
                                configJson = configJson,
                                widthDp = widthDp.coerceIn(80f, 600f),
                                heightDp = heightDp.coerceIn(48f, 600f),
                                refreshMinutes = refreshMin.coerceIn(1, 720),
                                nextUpdateMs = nextUpdateMs,
                                lastUpdatedMs = System.currentTimeMillis(),
                                controlsJson = controlsJson,
                                seekEnabled = seekEnabled,
                                hideRefreshButton = hideRefreshButton,
                            )
                            QudsHomeWidgetStore.save(this, record)
                            if (pngBytes != null && pngBytes.isNotEmpty()) {
                                QudsHomeWidgetStore.saveRenderedPng(this, wid, pngBytes)
                            }
                            QudsHomeWidgetStore.applyToAppWidgetManager(this, wid)
                            QudsWidgetUpdateScheduler.scheduleNext(this, record)
                        }
                        result.success(mapOf("ok" to true, "widgetId" to wid))
                        if (this is WidgetConfigActivity) {
                            this.finishWithWidgetResult(true, wid)
                        }
                    } catch (e: Throwable) {
                        result.success(mapOf("ok" to false, "error" to (e.message ?: e.toString())))
                    }
                }
                "cancelWidgetConfig" -> {
                    val wid = call.argument<Number>("widgetId")?.toInt() ?: AppWidgetManager.INVALID_APPWIDGET_ID
                    result.success(true)
                    if (this is WidgetConfigActivity) {
                        this.finishWithWidgetResult(false, wid)
                    }
                }
                "refreshWidgetsForPackage" -> {
                    val pkgId = call.argument<String>("packageId")?.trim().orEmpty()
                    if (pkgId.isNotEmpty()) {
                        QudsWidgetRenderManager.enqueueRenderForPackage(this, pkgId)
                    } else {
                        QudsWidgetRenderManager.enqueueRenderAll(this)
                    }
                    result.success(mapOf("ok" to true, "refreshed" to true))
                }
                "pinHomeWidget" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val mgr = AppWidgetManager.getInstance(this)
                        val provider = ComponentName(this, QudsHomeWidgetProvider::class.java)
                        if (mgr.isRequestPinAppWidgetSupported) {
                            val requested = mgr.requestPinAppWidget(provider, null, null)
                            result.success(mapOf("ok" to requested, "supported" to true, "requested" to requested))
                        } else {
                            result.success(mapOf("ok" to false, "supported" to false))
                        }
                    } else {
                        result.success(mapOf("ok" to false, "supported" to false))
                    }
                }
                "listActiveWidgets" -> {
                    val list = QudsHomeWidgetStore.getAll(this).map { it.toFlutterRequestMap(this) }
                    result.success(list)
                }
                else -> result.notImplemented()
            }
        }

        val arcadeAudioCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "quds.runtime/arcade_audio")
        arcadeAudioCh.setMethodCallHandler { call, result ->
            val eng = arcadeAudioEngine ?: QudsArcadeAudioEngine(applicationContext).also { arcadeAudioEngine = it }
            when (call.method) {
                "playSfx" -> {
                    val name = call.argument<String>("name") ?: "brick"
                    val vol = (call.argument<Number>("volume")?.toFloat() ?: 0.6f)
                    val pitch = (call.argument<Number>("pitch")?.toFloat() ?: 1.0f)
                    eng.playSfx(name, vol, pitch)
                    result.success(true)
                }
                "setBgm" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    eng.setBgm(enabled)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        val capCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, capabilitiesChannelName)
        capabilitiesChannel = capCh
        capCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "showNotification" -> {
                    val id = call.argument<Int>("id") ?: 7501
                    val title = call.argument<String>("title") ?: "Quds App"
                    val body = call.argument<String>("body") ?: ""
                    val packageId = call.argument<String>("packageId") ?: ""
                    val appName = call.argument<String>("appName") ?: ""
                    val qappPath = call.argument<String>("qappPath") ?: ""
                    val iconPng = call.argument<ByteArray>("iconPng")
                    val accentColor = call.argument<Number>("accentColor")?.toInt()
                    val tapAction = call.argument<String>("tapAction") ?: ""
                    val tapPayload = call.argument<String>("tapPayload") ?: "{}"
                    @Suppress("UNCHECKED_CAST")
                    val rawActions = call.argument<List<Map<String, Any?>>>("actions") ?: emptyList()
                    try {
                        val chId = "quds_qapp_notifications_v2"
                        val nm = getSystemService(NotificationManager::class.java)
                        if (nm != null) {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                nm.getNotificationChannel(chId) == null
                            ) {
                                val ch = NotificationChannel(
                                    chId,
                                    "Quds .qapp Interactive Notifications",
                                    NotificationManager.IMPORTANCE_HIGH
                                ).apply {
                                    description = "Notifications and quick actions from installed Quds packages"
                                }
                                nm.createNotificationChannel(ch)
                            }
                            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Notification.Builder(this, chId)
                            } else {
                                @Suppress("DEPRECATION")
                                Notification.Builder(this)
                            }
                            builder
                                .setSmallIcon(R.mipmap.ic_launcher)
                                .setContentTitle(title)
                                .setContentText(body)
                                .setAutoCancel(true)
                                .setShowWhen(true)
                            if (appName.isNotBlank()) {
                                builder.setSubText(appName)
                            }
                            if (accentColor != null) {
                                builder.setColor(accentColor)
                            }
                            val roundedIcon = decodeRoundedPackageIcon(iconPng)
                            if (roundedIcon != null) {
                                builder.setLargeIcon(roundedIcon)
                            }
                            val style = Notification.BigTextStyle().bigText(body)
                            if (appName.isNotBlank()) {
                                style.setSummaryText(appName)
                            }
                            builder.setStyle(style)

                            val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                            } else {
                                PendingIntent.FLAG_UPDATE_CURRENT
                            }

                            val bodyIntent = Intent(this, MainActivity::class.java).apply {
                                action = "dev.quds.quds_player.NOTIF_TAP_$id"
                                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                                putExtra("notif_pkg_id", packageId)
                                putExtra("notif_qapp_path", qappPath)
                                putExtra("notif_action", if (tapAction.isNotBlank()) tapAction else "_notification_tap")
                                putExtra("notif_payload", tapPayload)
                                putExtra("notif_cancel_id", id)
                            }
                            val bodyPi = PendingIntent.getActivity(
                                this,
                                (id * 37) and 0x7FFFFFFF,
                                bodyIntent,
                                piFlags
                            )
                            builder.setContentIntent(bodyPi)

                            var addedActions = 0
                            for ((idx, act) in rawActions.take(3).withIndex()) {
                                val actId = (act["id"] ?: act["action"] ?: "").toString().trim()
                                val actLabel = (act["label"] ?: act["title"] ?: actId).toString().trim()
                                val actPayload = (act["payload"] ?: "{}").toString()
                                if (actId.isEmpty() || actLabel.isEmpty()) continue
                                val actIntent = Intent(this, MainActivity::class.java).apply {
                                    action = "dev.quds.quds_player.NOTIF_ACT_${id}_$idx"
                                    addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                                    putExtra("notif_pkg_id", packageId)
                                    putExtra("notif_qapp_path", qappPath)
                                    putExtra("notif_action", actId)
                                    putExtra("notif_payload", actPayload)
                                    putExtra("notif_cancel_id", id)
                                }
                                val actPi = PendingIntent.getActivity(
                                    this,
                                    (id * 37 + idx + 1) and 0x7FFFFFFF,
                                    actIntent,
                                    piFlags
                                )
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                    val notifAction = Notification.Action.Builder(null, actLabel, actPi).build()
                                    builder.addAction(notifAction)
                                } else {
                                    @Suppress("DEPRECATION")
                                    builder.addAction(0, actLabel, actPi)
                                }
                                addedActions++
                            }

                            nm.notify(id, builder.build())
                            result.success(
                                mapOf(
                                    "ok" to true,
                                    "id" to id,
                                    "delivered" to true,
                                    "hasPackageIcon" to (roundedIcon != null),
                                    "actionCount" to addedActions
                                )
                            )
                        } else {
                            result.success(mapOf("ok" to false, "error" to "NotificationManager unavailable"))
                        }
                    } catch (e: Exception) {
                        result.success(mapOf("ok" to false, "error" to (e.message ?: "Notify error")))
                    }
                }
                "consumePendingNotificationAction" -> {
                    val pending = pendingNotificationAction
                    pendingNotificationAction = null
                    result.success(pending)
                }
                "setWakeLock" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                "openExternalUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "checkOsPermission" -> {
                    val cap = (call.argument<String>("capability") ?: "").lowercase()
                    val perm = androidPermissionForCapability(cap)
                    val granted = if (perm == null) {
                        true
                    } else {
                        ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED
                    }
                    result.success(
                        mapOf(
                            "ok" to true,
                            "capability" to cap,
                            "platform" to "android",
                            "supported" to (cap != "process.exec"),
                            "requiresOsPermission" to (perm != null),
                            "osGranted" to granted
                        )
                    )
                }
                "requestOsPermission" -> {
                    val cap = (call.argument<String>("capability") ?: "").lowercase()
                    val perm = androidPermissionForCapability(cap)
                    if (perm == null) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    if (ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    pendingOsPermResult?.success(false)
                    pendingOsPermResult = result
                    ActivityCompat.requestPermissions(this, arrayOf(perm), osPermRequestCode)
                }
                "getHardwareStatus" -> {
                    val cap = (call.argument<String>("capability") ?: "").lowercase()
                    result.success(probeAndroidHardware(cap))
                }
                "scheduleOsAlarm" -> {
                    val packageId = call.argument<String>("packageId") ?: ""
                    val alarmId = call.argument<String>("alarmId") ?: "alarm"
                    val triggerAtMs = call.argument<Number>("triggerAtEpochMs")?.toLong()
                        ?: (System.currentTimeMillis() + 5000L)
                    val title = call.argument<String>("title") ?: "تنبيه قدس"
                    val body = call.argument<String>("body") ?: ""
                    val soundPath = call.argument<String>("soundPath") ?: ""
                    val stopLabel = call.argument<String>("stopLabel") ?: "إيقاف"
                    val repeatDaily = call.argument<Boolean>("repeatDaily") ?: false
                    val liveChronometer = call.argument<Boolean>("liveChronometer") ?: false
                    val chronometerCountDown = call.argument<Boolean>("chronometerCountDown") ?: false
                    val chronometerBaseMs = call.argument<Number>("chronometerBaseMs")?.toLong() ?: 0L
                    val timeoutMs = call.argument<Number>("timeoutMs")?.toLong() ?: 0L
                    val subText = call.argument<String>("subText") ?: ""
                    val afterTitle = call.argument<String>("afterTitle") ?: ""
                    val afterBody = call.argument<String>("afterBody") ?: ""
                    val afterSubText = call.argument<String>("afterSubText") ?: ""
                    val afterTimeoutMs = call.argument<Number>("afterTimeoutMs")?.toLong() ?: 0L
                    result.success(
                        QudsAlarmScheduler.schedule(
                            context = applicationContext,
                            packageId = packageId,
                            alarmId = alarmId,
                            triggerAtMs = triggerAtMs,
                            title = title,
                            body = body,
                            soundPath = soundPath,
                            stopLabel = stopLabel,
                            repeatDaily = repeatDaily,
                            liveChronometer = liveChronometer,
                            chronometerCountDown = chronometerCountDown,
                            chronometerBaseMs = chronometerBaseMs,
                            timeoutMs = timeoutMs,
                            subText = subText,
                            afterTitle = afterTitle,
                            afterBody = afterBody,
                            afterSubText = afterSubText,
                            afterTimeoutMs = afterTimeoutMs
                        )
                    )
                }
                "shareFile" -> {
                    val filePath = call.argument<String>("filePath") ?: ""
                    val title = call.argument<String>("title") ?: "مشاركة"
                    val fileName = call.argument<String>("fileName") ?: "share.png"
                    val mimeType = call.argument<String>("mimeType") ?: "image/png"
                    val caption = call.argument<String>("caption") ?: ""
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
                            type = mimeType
                            putExtra(Intent.EXTRA_STREAM, uri)
                            putExtra(Intent.EXTRA_SUBJECT, title)
                            if (caption.isNotBlank()) {
                                putExtra(Intent.EXTRA_TEXT, caption)
                            }
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(shareIntent, title))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "cancelOsAlarm" -> {
                    val packageId = call.argument<String>("packageId") ?: ""
                    val alarmId = call.argument<String>("alarmId") ?: ""
                    result.success(QudsAlarmScheduler.cancel(applicationContext, packageId, alarmId))
                }
                "cancelAllOsAlarms" -> {
                    val packageId = call.argument<String>("packageId") ?: ""
                    result.success(QudsAlarmScheduler.cancelAllForPackage(applicationContext, packageId))
                }
                "listOsAlarms" -> {
                    val packageId = call.argument<String>("packageId") ?: ""
                    result.success(QudsAlarmScheduler.listForPackage(applicationContext, packageId))
                }
                "playAlarmSound" -> {
                    val pkgId = call.argument<String>("packageId") ?: ""
                    val soundPath = call.argument<String>("soundPath") ?: ""
                    val title = call.argument<String>("title") ?: "تشغيل صوت"
                    val body = call.argument<String>("body") ?: ""
                    val stopLabel = call.argument<String>("stopLabel") ?: "إيقاف"
                    val startMs = call.argument<Number>("startMs")?.toInt()?.coerceAtLeast(0) ?: 0
                    try {
                        QudsAlarmAudioService.startAlarm(
                            context = applicationContext,
                            title = title,
                            body = body,
                            soundPath = soundPath,
                            stopLabel = stopLabel,
                            packageId = pkgId,
                            mediaStream = true,
                            startMs = startMs
                        )
                        result.success(mapOf("ok" to true, "played" to true, "startMs" to startMs))
                    } catch (e: Throwable) {
                        result.success(mapOf("ok" to false, "error" to e.toString()))
                    }
                }
                "stopAlarmSound" -> {
                    try {
                        QudsAlarmAudioService.stopAlarm(applicationContext)
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "getAudioStatus" -> {
                    try {
                        result.success(QudsAlarmAudioService.getPlaybackStatus())
                    } catch (e: Throwable) {
                        result.success(mapOf("ok" to false, "playing" to false, "error" to e.toString()))
                    }
                }
                "seekAudio" -> {
                    val posMs = call.argument<Number>("positionMs")?.toInt()?.coerceAtLeast(0) ?: 0
                    result.success(QudsAlarmAudioService.seekTo(posMs))
                }
                "pauseAudio" -> {
                    result.success(QudsAlarmAudioService.pausePlayback(applicationContext))
                }
                "resumeAudio" -> {
                    result.success(QudsAlarmAudioService.resumePlayback(applicationContext))
                }
                "setAudioSpeed" -> {
                    val spd = call.argument<Number>("speed")?.toFloat() ?: 1.0f
                    result.success(QudsAlarmAudioService.setPlaybackSpeed(spd))
                }
                "batteryOptStatus" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
                    val ignoring = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && pm != null) {
                        pm.isIgnoringBatteryOptimizations(packageName)
                    } else {
                        true
                    }
                    result.success(
                        mapOf(
                            "ok" to true,
                            "unrestricted" to ignoring,
                            "platform" to "android"
                        )
                    )
                }
                "requestBatteryOpt" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
                            if (pm != null && !pm.isIgnoringBatteryOptimizations(packageName)) {
                                val intent = Intent(
                                    android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName")
                                ).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                            }
                        }
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "scanQr" -> {
                    val prompt = call.argument<String>("prompt") ?: "Scan QR Code"
                    pendingScanQrResult?.success(mapOf("ok" to false, "cancelled" to true, "text" to ""))
                    pendingScanQrResult = result
                    pendingScanQrPrompt = prompt
                    val granted = ContextCompat.checkSelfPermission(
                        this,
                        Manifest.permission.CAMERA
                    ) == PackageManager.PERMISSION_GRANTED
                    if (granted) {
                        launchOfflineQrScanner(prompt)
                    } else {
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.CAMERA),
                            scanQrPermRequestCode
                        )
                    }
                }
                "openSystemSettings" -> {
                    val target = (call.argument<String>("target") ?: "wifi").lowercase()
                    result.success(openAndroidSystemSettings(target))
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun launchOfflineQrScanner(prompt: String) {
        try {
            val intent = Intent(this, com.journeyapps.barcodescanner.CaptureActivity::class.java).apply {
                action = "com.google.zxing.client.android.SCAN"
                putExtra("SCAN_FORMATS", "QR_CODE")
                putExtra("PROMPT_MESSAGE", prompt)
                putExtra("BEEP_ENABLED", true)
                putExtra("BARCODE_IMAGE_ENABLED", false)
                putExtra("SCAN_ORIENTATION_LOCKED", false)
            }
            startActivityForResult(intent, scanQrRequestCode)
        } catch (e: Throwable) {
            val cb = pendingScanQrResult
            pendingScanQrResult = null
            cb?.success(mapOf("ok" to false, "error" to (e.message ?: "QR scanner failed"), "text" to ""))
        }
    }

    private fun openAndroidSystemSettings(target: String): Boolean {
        val candidates = when (target) {
            "hotspot", "tether" -> listOf(
                Intent().apply {
                    component = ComponentName(
                        "com.android.settings",
                        "com.android.settings.TetherSettings"
                    )
                },
                Intent("android.settings.TETHER_SETTINGS"),
                Intent(Settings.ACTION_WIRELESS_SETTINGS),
                Intent(Settings.ACTION_WIFI_SETTINGS)
            )
            "wifi" -> buildList {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    add(Intent(Settings.Panel.ACTION_WIFI))
                }
                add(Intent(Settings.ACTION_WIFI_SETTINGS))
            }
            else -> listOf(Intent(Settings.ACTION_SETTINGS))
        }
        for (intent in candidates) {
            try {
                if (intent.action != Settings.Panel.ACTION_WIFI) {
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
                return true
            } catch (_: Throwable) {
                // Try next fallback intent
            }
        }
        return false
    }

    private fun androidPermissionForCapability(cap: String): String? {
        return when (cap) {
            "notifications" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) Manifest.permission.POST_NOTIFICATIONS else null
            "camera" -> Manifest.permission.CAMERA
            "microphone" -> Manifest.permission.RECORD_AUDIO
            "location.foreground", "location.background" -> Manifest.permission.ACCESS_FINE_LOCATION
            "bluetooth" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Manifest.permission.BLUETOOTH_CONNECT else null
            else -> null
        }
    }

    private fun probeAndroidHardware(cap: String): Map<String, Any> {
        val pm = packageManager
        val perm = androidPermissionForCapability(cap)
        val osGranted = perm == null || ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED
        return when (cap) {
            "camera" -> mapOf(
                "ok" to true,
                "capability" to cap,
                "platform" to "android",
                "available" to pm.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY),
                "osGranted" to osGranted,
                "detail" to "Android Camera API ready"
            )
            "microphone" -> mapOf(
                "ok" to true,
                "capability" to cap,
                "platform" to "android",
                "available" to pm.hasSystemFeature(PackageManager.FEATURE_MICROPHONE),
                "osGranted" to osGranted,
                "detail" to "Android AudioRecord ready"
            )
            "location.foreground", "location.background" -> {
                val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                val gpsOn = lm?.isProviderEnabled(LocationManager.GPS_PROVIDER) == true
                val netOn = lm?.isProviderEnabled(LocationManager.NETWORK_PROVIDER) == true
                val tz = java.util.TimeZone.getDefault()
                val utcOffsetHours = tz.getOffset(System.currentTimeMillis()) / 3600000.0
                val res = mutableMapOf<String, Any>(
                    "ok" to true,
                    "capability" to cap,
                    "platform" to "android",
                    "available" to pm.hasSystemFeature(PackageManager.FEATURE_LOCATION),
                    "osGranted" to osGranted,
                    "gpsEnabled" to gpsOn,
                    "networkEnabled" to netOn,
                    "utcOffsetHours" to utcOffsetHours,
                    "timeZone" to tz.id,
                    "hasLocation" to false,
                    "detail" to if (gpsOn) "GPS provider enabled" else if (netOn) "Network location enabled" else "GPS provider ready"
                )
                if (osGranted && lm != null) {
                    try {
                        var best: android.location.Location? = null
                        val providers = listOf(
                            LocationManager.GPS_PROVIDER,
                            LocationManager.NETWORK_PROVIDER,
                            LocationManager.PASSIVE_PROVIDER
                        )
                        for (prov in providers) {
                            try {
                                @Suppress("MissingPermission")
                                val loc = lm.getLastKnownLocation(prov)
                                if (loc != null && (best == null || loc.time > best.time)) {
                                    best = loc
                                }
                            } catch (_: Throwable) {}
                        }
                        if (best != null) {
                            res["hasLocation"] = true
                            res["latitude"] = best.latitude
                            res["longitude"] = best.longitude
                            res["altitude"] = best.altitude
                            res["accuracy"] = best.accuracy.toDouble()
                            res["provider"] = best.provider ?: "gps"
                            res["detail"] = "Fix (${String.format(java.util.Locale.US, "%.4f", best.latitude)}, ${String.format(java.util.Locale.US, "%.4f", best.longitude)})"
                            try {
                                val geo = android.location.Geocoder(this, java.util.Locale("ar"))
                                @Suppress("DEPRECATION")
                                val addrs = geo.getFromLocation(best.latitude, best.longitude, 1)
                                val addr = addrs?.firstOrNull()
                                if (addr != null) {
                                    val city = addr.locality ?: addr.subAdminArea ?: addr.adminArea
                                    if (!city.isNullOrBlank()) res["city"] = city
                                    if (!addr.countryName.isNullOrBlank()) res["country"] = addr.countryName
                                }
                            } catch (_: Throwable) {}
                        }
                    } catch (_: Throwable) {}
                }
                res
            }
            "sensors" -> {
                val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                val count = sm?.getSensorList(Sensor.TYPE_ALL)?.size ?: 0
                startCompassIfAvailable()
                val hasMag = sm?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) != null ||
                    (sm?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null &&
                        sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD) != null)
                mapOf(
                    "ok" to true,
                    "capability" to cap,
                    "platform" to "android",
                    "available" to (count > 0),
                    "osGranted" to true,
                    "sensorCount" to count,
                    "hasCompass" to hasMag,
                    "hasCompassReading" to hasCompassReading,
                    "heading" to smoothedHeadingDeg,
                    "pitch" to latestPitchDeg,
                    "roll" to latestRollDeg,
                    "compassAccuracy" to compassAccuracy,
                    "detail" to if (hasCompassReading) {
                        "Compass ${String.format(java.util.Locale.US, "%.1f", smoothedHeadingDeg)}° ($count sensors)"
                    } else {
                        "$count hardware sensors detected"
                    }
                )
            }
            "bluetooth" -> {
                val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                val hasBt = pm.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH) && bm?.adapter != null
                mapOf(
                    "ok" to true,
                    "capability" to cap,
                    "platform" to "android",
                    "available" to hasBt,
                    "osGranted" to osGranted,
                    "detail" to if (bm?.adapter?.isEnabled == true) "Bluetooth enabled" else "Bluetooth adapter detected"
                )
            }
            "usb" -> mapOf(
                "ok" to true,
                "capability" to cap,
                "platform" to "android",
                "available" to pm.hasSystemFeature(PackageManager.FEATURE_USB_HOST),
                "osGranted" to true,
                "detail" to "Android USB Host probe"
            )
            else -> mapOf(
                "ok" to true,
                "capability" to cap,
                "platform" to "android",
                "available" to (cap != "process.exec"),
                "osGranted" to osGranted,
                "detail" to "Android host bridge ready"
            )
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == osPermRequestCode) {
            val cb = pendingOsPermResult
            pendingOsPermResult = null
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            cb?.success(granted)
        } else if (requestCode == scanQrPermRequestCode) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (granted) {
                launchOfflineQrScanner(pendingScanQrPrompt)
            } else {
                val cb = pendingScanQrResult
                pendingScanQrResult = null
                cb?.success(mapOf("ok" to false, "denied" to true, "error" to "Camera permission denied", "text" to ""))
            }
        }
    }
}
