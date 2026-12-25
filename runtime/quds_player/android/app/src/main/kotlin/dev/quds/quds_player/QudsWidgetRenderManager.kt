package dev.quds.quds_player

import android.content.BroadcastReceiver
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * Coordinates offscreen Flutter rendering for Android Home Screen Widgets.
 *
 * - If Quds Player's foreground FlutterEngine is active, delegates rendering
 *   immediately over `quds.runtime/home_widgets` (< 200ms, zero cold-start).
 * - If the app is closed in the background, spins up a short-lived headless
 *   FlutterEngine running `qudsHomeWidgetBackgroundMain()`, renders all queued
 *   widgets to PNGs, updates `AppWidgetManager`, schedules next update alarms,
 *   and destroys the headless engine immediately to keep RAM usage at 0.
 */
object QudsWidgetRenderManager {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pendingIds = linkedSetOf<Int>()
    private val pendingReceivers = mutableListOf<BroadcastReceiver.PendingResult>()
    private var busy = false
    private var foregroundChannelRef: WeakReference<MethodChannel>? = null

    fun attachForegroundChannel(channel: MethodChannel?) {
        foregroundChannelRef = if (channel != null) WeakReference(channel) else null
    }

    fun enqueueRender(
        context: Context,
        widgetIds: IntArray,
        pendingResult: BroadcastReceiver.PendingResult? = null,
    ) {
        val appCtx = context.applicationContext
        mainHandler.post {
            if (pendingResult != null) {
                pendingReceivers.add(pendingResult)
            }
            for (id in widgetIds) {
                if (id > 0) pendingIds.add(id)
            }
            if (!busy) {
                drainNextBatch(appCtx)
            }
        }
    }

    fun enqueueRenderForPackage(
        context: Context,
        packageId: String,
        pendingResult: BroadcastReceiver.PendingResult? = null,
    ) {
        val recs = QudsHomeWidgetStore.getRecordsForPackage(context.applicationContext, packageId)
        if (recs.isEmpty()) {
            try { pendingResult?.finish() } catch (_: Throwable) {}
            return
        }
        enqueueRender(
            context,
            recs.map { it.widgetId }.toIntArray(),
            pendingResult,
        )
    }

    fun enqueueRenderAll(
        context: Context,
        pendingResult: BroadcastReceiver.PendingResult? = null,
    ) {
        val activeIds = QudsHomeWidgetStore.getActiveWidgetIds(context.applicationContext)
        val storedIds = QudsHomeWidgetStore.getAll(context.applicationContext).map { it.widgetId }
        val merged = (activeIds.toSet() + storedIds).filter { it > 0 }.toIntArray()
        if (merged.isEmpty()) {
            try { pendingResult?.finish() } catch (_: Throwable) {}
            return
        }
        enqueueRender(context, merged, pendingResult)
    }

    private fun finishPendingReceiversIfIdle() {
        if (busy || pendingIds.isNotEmpty()) return
        val copy = pendingReceivers.toList()
        pendingReceivers.clear()
        for (pr in copy) {
            try {
                pr.finish()
            } catch (_: Throwable) {}
        }
    }

    private fun drainNextBatch(appCtx: Context) {
        if (pendingIds.isEmpty()) {
            busy = false
            finishPendingReceiversIfIdle()
            return
        }

        val ids = pendingIds.toList()
        pendingIds.clear()

        val requests = mutableListOf<Map<String, Any?>>()
        val recordsById = mutableMapOf<Int, QudsHomeWidgetStore.WidgetRecord>()
        for (id in ids) {
            val rec = QudsHomeWidgetStore.get(appCtx, id)
            if (rec != null && rec.qappPath.isNotEmpty()) {
                recordsById[id] = rec
                requests.add(rec.toFlutterRequestMap(appCtx))
            } else {
                QudsHomeWidgetStore.applyToAppWidgetManager(appCtx, id)
            }
        }

        if (requests.isEmpty()) {
            busy = false
            finishPendingReceiversIfIdle()
            return
        }

        busy = true

        // 1. Fast path: reuse live foreground FlutterEngine if attached.
        val fgChannel = foregroundChannelRef?.get()
        if (fgChannel != null) {
            var completed = false
            val watchdog = Runnable {
                if (!completed) {
                    completed = true
                    busy = false
                    drainNextBatch(appCtx)
                }
            }
            mainHandler.postDelayed(watchdog, 15_000L)
            try {
                fgChannel.invokeMethod(
                    "renderWidgetsBatch",
                    requests,
                    object : MethodChannel.Result {
                        override fun success(result: Any?) {
                            if (completed) return
                            completed = true
                            mainHandler.removeCallbacks(watchdog)
                            applyBatchResults(appCtx, result, recordsById)
                            busy = false
                            drainNextBatch(appCtx)
                        }

                        override fun error(code: String, msg: String?, details: Any?) {
                            if (completed) return
                            completed = true
                            mainHandler.removeCallbacks(watchdog)
                            // Fall back to headless engine if foreground channel failed.
                            runHeadlessBatch(appCtx, requests, recordsById)
                        }

                        override fun notImplemented() {
                            if (completed) return
                            completed = true
                            mainHandler.removeCallbacks(watchdog)
                            runHeadlessBatch(appCtx, requests, recordsById)
                        }
                    },
                )
                return
            } catch (_: Throwable) {
                mainHandler.removeCallbacks(watchdog)
                completed = true
            }
        }

        // 2. Background path: spin up a short-lived headless FlutterEngine.
        runHeadlessBatch(appCtx, requests, recordsById)
    }

    private fun runHeadlessBatch(
        appCtx: Context,
        requests: List<Map<String, Any?>>,
        recordsById: Map<Int, QudsHomeWidgetStore.WidgetRecord>,
    ) {
        val pm = appCtx.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wake = try {
            pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "QudsPlayer:HomeWidgetRender")
                ?.apply { acquire(25_000L) }
        } catch (_: Throwable) {
            null
        }

        var engine: FlutterEngine? = null
        var settled = false

        fun cleanupAndContinue() {
            if (settled) return
            settled = true
            try {
                engine?.destroy()
            } catch (_: Throwable) {}
            engine = null
            try {
                if (wake?.isHeld == true) wake.release()
            } catch (_: Throwable) {}
            busy = false
            drainNextBatch(appCtx)
        }

        val watchdog = Runnable { cleanupAndContinue() }
        mainHandler.postDelayed(watchdog, 22_000L)

        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(appCtx)
            loader.ensureInitializationComplete(appCtx, null)

            val headless = FlutterEngine(appCtx)
            engine = headless

            val bgChannel = MethodChannel(
                headless.dartExecutor.binaryMessenger,
                "quds.runtime/home_widgets_bg",
            )
            bgChannel.setMethodCallHandler { call, result ->
                if (call.method == "backgroundEngineReady") {
                    result.success(true)
                    bgChannel.invokeMethod(
                        "renderWidgetsBatch",
                        requests,
                        object : MethodChannel.Result {
                            override fun success(batchRes: Any?) {
                                mainHandler.removeCallbacks(watchdog)
                                applyBatchResults(appCtx, batchRes, recordsById)
                                cleanupAndContinue()
                            }

                            override fun error(code: String, msg: String?, details: Any?) {
                                mainHandler.removeCallbacks(watchdog)
                                cleanupAndContinue()
                            }

                            override fun notImplemented() {
                                mainHandler.removeCallbacks(watchdog)
                                cleanupAndContinue()
                            }
                        },
                    )
                } else {
                    result.notImplemented()
                }
            }

            val entrypoint = DartExecutor.DartEntrypoint(
                loader.findAppBundlePath(),
                "package:quds_codepush_flutter/src/quds_home_widget_engine.dart",
                "qudsHomeWidgetBackgroundMain",
            )
            headless.dartExecutor.executeDartEntrypoint(entrypoint)
        } catch (_: Throwable) {
            mainHandler.removeCallbacks(watchdog)
            cleanupAndContinue()
        }
    }

    private fun applyBatchResults(
        appCtx: Context,
        rawResult: Any?,
        recordsById: Map<Int, QudsHomeWidgetStore.WidgetRecord>,
    ) {
        val list = rawResult as? List<*> ?: return
        val now = System.currentTimeMillis()
        for (item in list) {
            val map = item as? Map<*, *> ?: continue
            val widgetId = (map["widgetId"] as? Number)?.toInt() ?: continue
            val ok = map["ok"] == true
            val pngBytes = map["pngBytes"] as? ByteArray
            val nextUpdateMs = (map["nextUpdateMs"] as? Number)?.toLong() ?: 0L
            val refreshMinutes = (map["refreshMinutes"] as? Number)?.toInt() ?: 15

            val existing = recordsById[widgetId] ?: QudsHomeWidgetStore.get(appCtx, widgetId)
            if (ok && pngBytes != null && pngBytes.isNotEmpty()) {
                try {
                    QudsHomeWidgetStore.saveRenderedPng(appCtx, widgetId, pngBytes)
                } catch (_: Throwable) {}
                if (existing != null) {
                    val updated = existing.copy(
                        refreshMinutes = refreshMinutes.coerceIn(1, 720),
                        nextUpdateMs = nextUpdateMs,
                        lastUpdatedMs = now,
                    )
                    QudsHomeWidgetStore.save(appCtx, updated)
                    QudsWidgetUpdateScheduler.scheduleNext(appCtx, updated)
                }
                QudsHomeWidgetStore.applyToAppWidgetManager(appCtx, widgetId)
            } else if (existing != null) {
                QudsWidgetUpdateScheduler.scheduleNext(appCtx, existing)
            }
        }
    }
}
