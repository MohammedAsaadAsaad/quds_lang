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
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

/**
 * Persistent registry of configured Android Home Screen Widgets backed by
 * Quds `.qapp` packages, plus safe `RemoteViews` bitmap & interactive overlay
 * presentation (generic buttons + seekable progress strip).
 */
object QudsHomeWidgetStore {
    private const val PREFS_NAME = "quds_home_widgets_prefs"
    private const val KEY_PREFIX = "widget_"
    private const val IMAGE_DIR_NAME = "quds_home_widgets"

    private val CTRL_VIEW_IDS = intArrayOf(
        R.id.quds_widget_ctrl_0,
        R.id.quds_widget_ctrl_1,
        R.id.quds_widget_ctrl_2,
        R.id.quds_widget_ctrl_3,
        R.id.quds_widget_ctrl_4,
    )

    private val SEEK_VIEW_IDS = intArrayOf(
        R.id.quds_widget_seek_0,
        R.id.quds_widget_seek_1,
        R.id.quds_widget_seek_2,
        R.id.quds_widget_seek_3,
        R.id.quds_widget_seek_4,
        R.id.quds_widget_seek_5,
    )

    private val SEEK_FRACTIONS = doubleArrayOf(0.02, 0.20, 0.40, 0.60, 0.80, 0.94)

    data class ControlSlot(
        val id: String,
        val label: String,
        val payloadJson: String,
    )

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
        val controlsJson: String = "[]",
        val seekEnabled: Boolean = false,
        val hideRefreshButton: Boolean = false,
    ) {
        fun parsedControls(): List<ControlSlot> {
            val out = mutableListOf<ControlSlot>()
            try {
                val arr = JSONArray(controlsJson)
                for (i in 0 until arr.length().coerceAtMost(CTRL_VIEW_IDS.size)) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val cid = obj.optString("id", "").trim()
                    if (cid.isEmpty()) continue
                    val lbl = obj.optString("label", cid).trim()
                    val payObj = obj.optJSONObject("payload")
                    out.add(ControlSlot(cid, lbl, payObj?.toString() ?: "{}"))
                }
            } catch (_: Throwable) {}
            return out
        }

        fun hasInteractiveOverlay(): Boolean = seekEnabled || parsedControls().isNotEmpty()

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
            put("controlsJson", controlsJson)
            put("seekEnabled", seekEnabled)
            put("hideRefreshButton", hideRefreshButton)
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
                    controlsJson = obj.optString("controlsJson", "[]"),
                    seekEnabled = obj.optBoolean("seekEnabled", false),
                    hideRefreshButton = obj.optBoolean("hideRefreshButton", false),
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

    private fun pendingBroadcastFlags(): Int =
        PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0

    private fun buildWidgetActionPendingIntent(
        context: Context,
        requestCode: Int,
        widgetId: Int,
        actionId: String,
        payloadJson: String,
    ): PendingIntent {
        val intent = Intent(context, QudsHomeWidgetProvider::class.java).apply {
            action = QudsHomeWidgetProvider.ACTION_WIDGET_ACTION
            data = android.net.Uri.parse("quds-widget://action/$widgetId/$requestCode/$actionId")
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            putExtra("widgetAction", actionId)
            putExtra("widgetPayloadJson", payloadJson)
        }
        return PendingIntent.getBroadcast(context, requestCode, intent, pendingBroadcastFlags())
    }

    /**
     * Pushes the rendered PNG (or initial placeholder if not yet rendered)
     * directly to Android's [AppWidgetManager] with open-app, manual-refresh,
     * and optional generic interactive controls & seek bar overlay actions.
     */
    fun applyToAppWidgetManager(context: Context, widgetId: Int) {
        val mgr = AppWidgetManager.getInstance(context)
        val rec = get(context, widgetId)
        val imgFile = imageFileFor(context, widgetId)
        val bmp = decodeSafeBitmap(imgFile)

        if (bmp != null) {
            val views = RemoteViews(context.packageName, R.layout.quds_home_widget_rendered)
            views.setImageViewBitmap(R.id.quds_widget_image, bmp)

            val openPi: PendingIntent? = if (rec != null) {
                val openIntent = Intent(context, QudsHomeWidgetProvider::class.java).apply {
                    action = QudsHomeWidgetProvider.ACTION_OPEN_WIDGET_APP
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                    putExtra("packageId", rec.packageId)
                    putExtra("qappPath", rec.qappPath)
                    putExtra("packageName", rec.packageName)
                }
                PendingIntent.getBroadcast(
                    context,
                    700_000 + widgetId,
                    openIntent,
                    pendingBroadcastFlags(),
                )
            } else {
                null
            }

            if (openPi != null) {
                views.setOnClickPendingIntent(R.id.quds_widget_image, openPi)
            }

            // Generic interactive overlay: transparent clickable slots aligned over Flutter UI
            val controls = rec?.parsedControls().orEmpty()
            val seekEnabled = rec?.seekEnabled == true
            if (controls.isNotEmpty() || seekEnabled) {
                views.setViewVisibility(R.id.quds_widget_interactive_overlay, View.VISIBLE)
                if (openPi != null) {
                    views.setOnClickPendingIntent(R.id.quds_widget_header_tap, openPi)
                }

                if (seekEnabled) {
                    views.setViewVisibility(R.id.quds_widget_seek_row, View.VISIBLE)
                    for (i in SEEK_VIEW_IDS.indices) {
                        val frac = SEEK_FRACTIONS[i]
                        val pay = JSONObject().put("fraction", frac).toString()
                        val pi = buildWidgetActionPendingIntent(
                            context = context,
                            requestCode = 760_000 + (widgetId % 2000) * 16 + i,
                            widgetId = widgetId,
                            actionId = "widget_seek",
                            payloadJson = pay,
                        )
                        views.setOnClickPendingIntent(SEEK_VIEW_IDS[i], pi)
                        views.setContentDescription(SEEK_VIEW_IDS[i], "${(frac * 100).toInt()}%")
                    }
                } else {
                    views.setViewVisibility(R.id.quds_widget_seek_row, View.GONE)
                }

                if (controls.isNotEmpty()) {
                    views.setViewVisibility(R.id.quds_widget_controls_row, View.VISIBLE)
                    for (i in CTRL_VIEW_IDS.indices) {
                        val viewId = CTRL_VIEW_IDS[i]
                        if (i < controls.size) {
                            val slot = controls[i]
                            views.setViewVisibility(viewId, View.VISIBLE)
                            views.setContentDescription(viewId, slot.label)
                            val pi = buildWidgetActionPendingIntent(
                                context = context,
                                requestCode = 730_000 + (widgetId % 2000) * 16 + i,
                                widgetId = widgetId,
                                actionId = slot.id,
                                payloadJson = slot.payloadJson,
                            )
                            views.setOnClickPendingIntent(viewId, pi)
                        } else {
                            views.setViewVisibility(viewId, View.GONE)
                        }
                    }
                } else {
                    views.setViewVisibility(R.id.quds_widget_controls_row, View.GONE)
                }
            } else {
                views.setViewVisibility(R.id.quds_widget_interactive_overlay, View.GONE)
                views.setViewVisibility(R.id.quds_widget_seek_row, View.GONE)
                views.setViewVisibility(R.id.quds_widget_controls_row, View.GONE)
            }

            // Corner subtle refresh icon (can be hidden by media widgets that have own controls)
            if (rec?.hideRefreshButton == true) {
                views.setViewVisibility(R.id.quds_widget_refresh_btn, View.GONE)
            } else {
                views.setViewVisibility(R.id.quds_widget_refresh_btn, View.VISIBLE)
                val refreshIntent = Intent(context, QudsHomeWidgetProvider::class.java).apply {
                    action = QudsHomeWidgetProvider.ACTION_REFRESH_WIDGET
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                }
                val refreshPi = PendingIntent.getBroadcast(
                    context,
                    710_000 + widgetId,
                    refreshIntent,
                    pendingBroadcastFlags(),
                )
                views.setOnClickPendingIntent(R.id.quds_widget_refresh_btn, refreshPi)
            }

            mgr.updateAppWidget(widgetId, views)
        } else {
            val views = RemoteViews(context.packageName, R.layout.quds_home_widget_initial)
            if (rec != null) {
                views.setTextViewText(R.id.quds_widget_placeholder_title, rec.packageName)
            }
            val cfgIntent = Intent(context, WidgetConfigActivity::class.java).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_CONFIGURE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val cfgPi = PendingIntent.getActivity(
                context,
                720_000 + widgetId,
                cfgIntent,
                pendingBroadcastFlags(),
            )
            views.setOnClickPendingIntent(R.id.quds_widget_root, cfgPi)
            mgr.updateAppWidget(widgetId, views)
        }
    }
}
