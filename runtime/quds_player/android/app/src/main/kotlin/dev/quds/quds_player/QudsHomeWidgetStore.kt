package dev.quds.quds_player

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.os.Bundle
import android.widget.RemoteViews
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

/**
 * Persistent registry of configured Android Home Screen Widgets backed by
 * Quds `.qapp` packages, plus safe `RemoteViews` bitmap presentation.
 */
object QudsHomeWidgetStore {
    private const val PREFS_NAME = "quds_home_widgets_prefs"
    private const val KEY_PREFIX = "widget_"
    private const val IMAGE_DIR_NAME = "quds_home_widgets"

    data class WidgetRecord(
        val widgetId: Int,
        val packageId: String,
        val packageName: String,
        val qappPath: String,
        val workDirPath: String,
        val configJson: String,
        val widthDp: Float,
        val heightDp: Float,
        val refreshMinutes: Int,
        val nextUpdateMs: Long,
        val lastUpdatedMs: Long,
    ) {
        fun toJson(): JSONObject = JSONObject().apply {
            put("widgetId", widgetId)
            put("packageId", packageId)
            put("packageName", packageName)
            put("qappPath", qappPath)
            put("workDirPath", workDirPath)
            put("configJson", configJson)
            put("widthDp", widthDp.toDouble())
            put("heightDp", heightDp.toDouble())
            put("refreshMinutes", refreshMinutes)
            put("nextUpdateMs", nextUpdateMs)
            put("lastUpdatedMs", lastUpdatedMs)
        }

        fun toFlutterRequestMap(context: Context): Map<String, Any?> = mapOf(
            "widgetId" to widgetId,
            "packageId" to packageId,
            "packageName" to packageName,
            "qappPath" to qappPath,
            "workDirPath" to workDirPath,
            "configJson" to configJson,
            "widthDp" to widthDp.toDouble(),
            "heightDp" to heightDp.toDouble(),
            "refreshMinutes" to refreshMinutes,
            "isDark" to isSystemDarkMode(context),
        )

        companion object {
            fun fromJson(obj: JSONObject): WidgetRecord? {
                val id = obj.optInt("widgetId", -1)
                val pkg = obj.optString("packageId", "").trim()
                if (id <= 0 || pkg.isEmpty()) return null
                return WidgetRecord(
                    widgetId = id,
                    packageId = pkg,
                    packageName = obj.optString("packageName", pkg),
                    qappPath = obj.optString("qappPath", ""),
                    workDirPath = obj.optString("workDirPath", ""),
                    configJson = obj.optString("configJson", "{}"),
                    widthDp = obj.optDouble("widthDp", 320.0).toFloat().coerceIn(80f, 600f),
                    heightDp = obj.optDouble("heightDp", 160.0).toFloat().coerceIn(48f, 600f),
                    refreshMinutes = obj.optInt("refreshMinutes", 15).coerceIn(1, 720),
                    nextUpdateMs = obj.optLong("nextUpdateMs", 0L),
                    lastUpdatedMs = obj.optLong("lastUpdatedMs", 0L),
                )
            }
        }
    }

    fun isSystemDarkMode(context: Context): Boolean {
        val uiMode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return uiMode == Configuration.UI_MODE_NIGHT_YES
    }

    fun resolveDimensionsDp(context: Context, options: Bundle?, fallbackW: Float = 320f, fallbackH: Float = 160f): Pair<Float, Float> {
        if (options == null) return Pair(fallbackW, fallbackH)
        val isLandscape = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val maxW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0)
        val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        val maxH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        val w = (if (isLandscape) (if (maxW > 0) maxW else minW) else (if (minW > 0) minW else maxW)).toFloat()
        val h = (if (isLandscape) (if (minH > 0) minH else maxH) else (if (maxH > 0) maxH else minH)).toFloat()
        val effW = if (w >= 60f) w.coerceIn(80f, 600f) else fallbackW
        val effH = if (h >= 40f) h.coerceIn(48f, 600f) else fallbackH
        return Pair(effW, effH)
    }

    fun save(context: Context, record: WidgetRecord) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString("$KEY_PREFIX${record.widgetId}", record.toJson().toString()).apply()
    }

    fun get(context: Context, widgetId: Int): WidgetRecord? {
        if (widgetId <= 0) return null
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString("$KEY_PREFIX$widgetId", null) ?: return null
        return try {
            WidgetRecord.fromJson(JSONObject(raw))
        } catch (_: Throwable) {
            null
        }
    }

    fun getAll(context: Context): List<WidgetRecord> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val out = mutableListOf<WidgetRecord>()
        for ((k, v) in prefs.all) {
            if (!k.startsWith(KEY_PREFIX) || v !is String) continue
            try {
                WidgetRecord.fromJson(JSONObject(v))?.let { out.add(it) }
            } catch (_: Throwable) {}
        }
        return out
    }

    fun getActiveWidgetIds(context: Context): IntArray {
        return try {
            val mgr = AppWidgetManager.getInstance(context)
            val comp = ComponentName(context, QudsHomeWidgetProvider::class.java)
            mgr.getAppWidgetIds(comp)
        } catch (_: Throwable) {
            IntArray(0)
        }
    }

    fun getRecordsForPackage(context: Context, packageId: String): List<WidgetRecord> {
        if (packageId.isBlank()) return emptyList()
        val activeIds = getActiveWidgetIds(context).toSet()
        return getAll(context).filter { it.packageId == packageId && (activeIds.isEmpty() || activeIds.contains(it.widgetId)) }
    }

    fun delete(context: Context, widgetId: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().remove("$KEY_PREFIX$widgetId").apply()
        try {
            imageFileFor(context, widgetId).delete()
        } catch (_: Throwable) {}
    }

    fun imageFileFor(context: Context, widgetId: Int): File {
        val dir = File(context.filesDir, IMAGE_DIR_NAME)
        if (!dir.exists()) dir.mkdirs()
        return File(dir, "widget_$widgetId.png")
    }

    fun saveRenderedPng(context: Context, widgetId: Int, pngBytes: ByteArray): File {
        val file = imageFileFor(context, widgetId)
        val tmp = File(file.parentFile, "widget_${widgetId}.tmp.png")
        FileOutputStream(tmp).use { it.write(pngBytes) }
        if (!tmp.renameTo(file)) {
            FileOutputStream(file).use { it.write(pngBytes) }
            tmp.delete()
        }
        return file
    }

    private fun decodeSafeBitmap(file: File): Bitmap? {
        if (!file.exists() || file.length() <= 0L) return null
        return try {
            val raw = BitmapFactory.decodeFile(file.absolutePath) ?: return null
            val maxPixels = 360_000.0
            val curPixels = raw.width.toDouble() * raw.height.toDouble()
            if (curPixels <= maxPixels && raw.width <= 800 && raw.height <= 800) {
                raw
            } else {
                val scale = Math.sqrt(maxPixels / curPixels).coerceAtMost(800.0 / Math.max(raw.width, raw.height))
                val tw = (raw.width * scale).toInt().coerceAtLeast(1)
                val th = (raw.height * scale).toInt().coerceAtLeast(1)
                val scaled = Bitmap.createScaledBitmap(raw, tw, th, true)
                if (scaled != raw) raw.recycle()
                scaled
            }
        } catch (_: Throwable) {
            null
        }
    }

    /**
     * Pushes the rendered PNG (or initial placeholder if not yet rendered)
     * directly to Android's [AppWidgetManager] with open-app & manual-refresh actions.
     */
    fun applyToAppWidgetManager(context: Context, widgetId: Int) {
        val mgr = AppWidgetManager.getInstance(context)
        val rec = get(context, widgetId)
        val imgFile = imageFileFor(context, widgetId)
        val bmp = decodeSafeBitmap(imgFile)

        if (bmp != null) {
            val views = RemoteViews(context.packageName, R.layout.quds_home_widget_rendered)
            views.setImageViewBitmap(R.id.quds_widget_image, bmp)

            // Body tap -> open the bound .qapp directly in Quds Player!
            if (rec != null) {
                val openIntent = Intent(context, QudsHomeWidgetProvider::class.java).apply {
                    action = QudsHomeWidgetProvider.ACTION_OPEN_WIDGET_APP
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                    putExtra("packageId", rec.packageId)
                    putExtra("qappPath", rec.qappPath)
                    putExtra("packageName", rec.packageName)
                }
                val openFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
                val openPi = PendingIntent.getBroadcast(
                    context,
                    700_000 + widgetId,
                    openIntent,
                    openFlags,
                )
                views.setOnClickPendingIntent(R.id.quds_widget_image, openPi)
            }

            // Corner subtle refresh icon -> immediate background re-render!
            val refreshIntent = Intent(context, QudsHomeWidgetProvider::class.java).apply {
                action = QudsHomeWidgetProvider.ACTION_REFRESH_WIDGET
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            }
            val refFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
            val refreshPi = PendingIntent.getBroadcast(
                context,
                710_000 + widgetId,
                refreshIntent,
                refFlags,
            )
            views.setOnClickPendingIntent(R.id.quds_widget_refresh_btn, refreshPi)

            try {
                mgr.updateAppWidget(widgetId, views)
            } finally {
                // RemoteViews clones/parcels the bitmap; recycle safely if needed only after GC.
            }
        } else {
            val views = RemoteViews(context.packageName, R.layout.quds_home_widget_initial)
            if (rec != null) {
                views.setTextViewText(R.id.quds_widget_placeholder_title, rec.packageName)
            }
            // Tapping unconfigured/loading widget opens WidgetConfigActivity!
            val cfgIntent = Intent(context, WidgetConfigActivity::class.java).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_CONFIGURE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
            val cfgPi = PendingIntent.getActivity(context, 720_000 + widgetId, cfgIntent, flags)
            views.setOnClickPendingIntent(R.id.quds_widget_root, cfgPi)
            mgr.updateAppWidget(widgetId, views)
        }
    }
}
