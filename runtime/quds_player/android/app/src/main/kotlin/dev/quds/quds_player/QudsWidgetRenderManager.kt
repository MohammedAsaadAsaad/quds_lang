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
 * Coordinates offscreen Flutter rendering AND headless interactive button/seek
 * actions for Android Home Screen Widgets.
 *
 * - Fast path: if Quds Player's foreground FlutterEngine is active, delegates
 *   immediately over `quds.runtime/home_widgets` (< 150ms).
 * - Background path: spins up a headless FlutterEngine running
 *   `qudsHomeWidgetBackgroundMain()` with `quds.runtime/alarms` (full native
 *   foreground media playback, seek, pause, resume, speed, stop) attached!
 * - Smart warm pool: keeps the headless engine warm for 18 seconds after an
 *   interactive button tap (or while media is actively playing) so rapid taps
 *   like Play -> Seek -> Next respond almost instantaneously, then destroys
 *   the engine cleanly once idle to keep background RAM at 0 MB.
 */
object QudsWidgetRenderManager {
    private data class ActionTask(
        val widgetId: Int,
        val action: String,
        val payloadJson: String,
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private val pendingIds = linkedSetOf<Int>()
    private val pendingActions = ArrayDeque<ActionTask>()
    private val pendingReceivers = mutableListOf<BroadcastReceiver.PendingResult>()
    private var busy = false
    private var foregroundChannelRef: WeakReference<MethodChannel>? = null

    private var warmHeadlessEngine: FlutterEngine? = null
    private var warmBgChannel: MethodChannel? = null
    private var warmEngineReady = false
    private val pendingEngineReadyCallbacks = mutableListOf<(MethodChannel?) -> Unit>()
    private var idleDestroyRunnable: Runnable? = null

    private const val WARM_IDLE_TIMEOUT_MS = 18_000L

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
                drainNext(appCtx)
            }
        }
    }

    fun enqueueAction(
        context: Context,
        widgetId: Int,
        action: String,
        payloadJson: String = "{}",
        pendingResult: BroadcastReceiver.PendingResult? = null,
    ) {
        val appCtx = context.applicationContext
        mainHandler.post {
            if (pendingResult != null) {
                pendingReceivers.add(pendingResult)
            }
            if (widgetId > 0 && action.isNotBlank()) {
                pendingActions.addLast(ActionTask(widgetId, action, payloadJson))
            }
            if (!busy) {
                drainNext(appCtx)
            }
        }
    }

    fun enqueueActionForPackage(
        context: Context,
        packageId: String,
        action: String,
        payloadJson: String = "{}",
        pendingResult: BroadcastReceiver.PendingResult? = null,
    ) {
        val recs = QudsHomeWidgetStore.getRecordsForPackage(context.applicationContext, packageId)
            .filter { it.hasInteractiveOverlay() }
        if (recs.isEmpty()) {
            try { pendingResult?.finish() } catch (_: Throwable) {}
            return
        }
        val appCtx = context.applicationContext
        mainHandler.post {
            if (pendingResult != null) {
                pendingReceivers.add(pendingResult)
            }
            // Dispatch action once to the primary interactive widget, then refresh any sibling widgets.
            val primary = recs.first()
            pendingActions.addLast(ActionTask(primary.widgetId, action, payloadJson))
            for (i in 1 until recs.size) {
                pendingIds.add(recs[i].widgetId)
            }
            if (!busy) {
                drainNext(appCtx)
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
        if (busy || pendingIds.isNotEmpty() || pendingActions.isNotEmpty()) return
        val copy = pendingReceivers.toList()
        pendingReceivers.clear()
        for (pr in copy) {
            try {
                pr.finish()
            } catch (_: Throwable) {}
        }
    }

    private fun scheduleIdleEngineDestroy() {
        idleDestroyRunnable?.let { mainHandler.removeCallbacks(it) }
        val task = Runnable {
            if (busy || pendingIds.isNotEmpty() || pendingActions.isNotEmpty()) {
                scheduleIdleEngineDestroy()
                return@Runnable
            }
            if (QudsAlarmAudioService.isActivelyPlayingMedia()) {
                // Keep engine warm while audio is actively playing for 3s progress bar smoothness.
                scheduleIdleEngineDestroy()
                return@Runnable
            }
            destroyWarmHeadlessEngine()
        }
        idleDestroyRunnable = task
        mainHandler.postDelayed(task, WARM_IDLE_TIMEOUT_MS)
    }

    private fun destroyWarmHeadlessEngine() {
        idleDestroyRunnable?.let { mainHandler.removeCallbacks(it) }
        idleDestroyRunnable = null
        warmEngineReady = false
        warmBgChannel = null
        try {
            warmHeadlessEngine?.destroy()
        } catch (_: Throwable) {}
        warmHeadlessEngine = null
    }

    private fun drainNext(appCtx: Context) {
        // Prioritize user interactive button/seek taps ahead of periodic renders!
        if (pendingActions.isNotEmpty()) {
            val task = pendingActions.removeFirst()
            runActionTask(appCtx, task)
            return
        }
        if (pendingIds.isEmpty()) {
            busy = false
            finishPendingReceiversIfIdle()
            if (warmHeadlessEngine != null) {
                scheduleIdleEngineDestroy()
            }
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
            drainNext(appCtx)
            return
        }

        busy = true
        invokeChannelMethod(
            appCtx = appCtx,
            method = "renderWidgetsBatch",
            args = requests,
            onDone = { rawResult ->
                applyBatchResults(appCtx, rawResult, recordsById)
                busy = false
                drainNext(appCtx)
            },
        )
    }

    private fun runActionTask(appCtx: Context, task: ActionTask) {
        val rec = QudsHomeWidgetStore.get(appCtx, task.widgetId)
        if (rec == null || rec.qappPath.isEmpty()) {
            busy = false
            drainNext(appCtx)
            return
        }
        busy = true
        val reqMap = rec.toFlutterRequestMap(appCtx).toMutableMap()
        reqMap["action"] = task.action
        reqMap["payloadJson"] = task.payloadJson
        invokeChannelMethod(
            appCtx = appCtx,
            method = "dispatchWidgetAction",
            args = reqMap,
            onDone = { rawResult ->
                if (rawResult is Map<*, *>) {
                    applySingleResult(appCtx, rawResult, rec)
                }
                busy = false
                drainNext(appCtx)
            },
        )
    }

    private fun invokeChannelMethod(
        appCtx: Context,
        method: String,
        args: Any,
        onDone: (Any?) -> Unit,
    ) {
        val fgChannel = foregroundChannelRef?.get()
        if (fgChannel != null) {
            var completed = false
            val watchdog = Runnable {
                if (!completed) {
                    completed = true
                    onDone(null)
                }
            }
            mainHandler.postDelayed(watchdog, 15_000L)
            try {
                fgChannel.invokeMethod(
                    method,
                    args,
                    object : MethodChannel.Result {
                        override fun success(result: Any?) {
                            if (completed) return
                            completed = true
                            mainHandler.removeCallbacks(watchdog)
                            onDone(result)
                        }

                        override fun error(code: String, msg: String?, details: Any?) {
                            if (completed) return
                            completed = true
                            mainHandler.removeCallbacks(watchdog)
                            invokeViaWarmHeadless(appCtx, method, args, onDone)
                        }

                        override fun notImplemented() {
                            if (completed) return
                            completed = true
                            mainHandler.removeCallbacks(watchdog)
                            invokeViaWarmHeadless(appCtx, method, args, onDone)
                        }
                    },
                )
                return
            } catch (_: Throwable) {
                mainHandler.removeCallbacks(watchdog)
                completed = true
            }
        }
        invokeViaWarmHeadless(appCtx, method, args, onDone)
    }

    private fun invokeViaWarmHeadless(
        appCtx: Context,
        method: String,
        args: Any,
        onDone: (Any?) -> Unit,
    ) {
        val pm = appCtx.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wake = try {
            pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "QudsPlayer:HomeWidgetAction")
                ?.apply { acquire(25_000L) }
        } catch (_: Throwable) {
            null
        }

        var settled = false
        fun finish(res: Any?) {
            if (settled) return
            settled = true
            try {
                if (wake?.isHeld == true) wake.release()
            } catch (_: Throwable) {}
            scheduleIdleEngineDestroy()
            onDone(res)
        }

        val watchdog = Runnable { finish(null) }
        mainHandler.postDelayed(watchdog, 22_000L)

        ensureWarmHeadlessChannel(appCtx) { bgChannel ->
            if (bgChannel == null) {
                mainHandler.removeCallbacks(watchdog)
                finish(null)
                return@ensureWarmHeadlessChannel
            }
            try {
                bgChannel.invokeMethod(
                    method,
                    args,
                    object : MethodChannel.Result {
                        override fun success(res: Any?) {
                            mainHandler.removeCallbacks(watchdog)
                            finish(res)
                        }

                        override fun error(code: String, msg: String?, details: Any?) {
                            mainHandler.removeCallbacks(watchdog)
                            finish(null)
                        }

                        override fun notImplemented() {
                            mainHandler.removeCallbacks(watchdog)
                            finish(null)
                        }
                    },
                )
            } catch (_: Throwable) {
                mainHandler.removeCallbacks(watchdog)
                destroyWarmHeadlessEngine()
                finish(null)
            }
        }
    }

    private fun ensureWarmHeadlessChannel(
        appCtx: Context,
        callback: (MethodChannel?) -> Unit,
    ) {
        idleDestroyRunnable?.let { mainHandler.removeCallbacks(it) }
        if (warmEngineReady && warmBgChannel != null && warmHeadlessEngine != null) {
            callback(warmBgChannel)
            return
        }
        pendingEngineReadyCallbacks.add(callback)
        if (warmHeadlessEngine != null) {
            return
        }

        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(appCtx)
            loader.ensureInitializationComplete(appCtx, null)

            val headless = FlutterEngine(appCtx)
            warmHeadlessEngine = headless

            // Wire native background audio/media channel on headless engine so interactive
            // audio widgets (Play, Pause, Resume, Seek, Speed, Stop) work while app is closed!
            val alarmsCh = MethodChannel(
                headless.dartExecutor.binaryMessenger,
                "quds.runtime/alarms",
            )
            alarmsCh.setMethodCallHandler { call, result ->
                when (call.method) {
                    "playAlarmSound" -> {
                        val pkgId = call.argument<String>("packageId") ?: ""
                        val soundPath = call.argument<String>("soundPath") ?: ""
                        val title = call.argument<String>("title") ?: "تشغيل صوت"
                        val body = call.argument<String>("body") ?: ""
                        val stopLabel = call.argument<String>("stopLabel") ?: "إيقاف"
                        val startMs = call.argument<Number>("startMs")?.toInt()?.coerceAtLeast(0) ?: 0
                        try {
                            QudsAlarmAudioService.startAlarm(
                                context = appCtx,
                                title = title,
                                body = body,
                                soundPath = soundPath,
                                stopLabel = stopLabel,
                                packageId = pkgId,
                                mediaStream = true,
                                startMs = startMs,
                            )
                            result.success(mapOf("ok" to true, "played" to true, "startMs" to startMs))
                        } catch (e: Throwable) {
                            result.success(mapOf("ok" to false, "error" to e.toString()))
                        }
                    }
                    "stopAlarmSound" -> {
                        try {
                            QudsAlarmAudioService.stopAlarm(appCtx)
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
                        result.success(QudsAlarmAudioService.pausePlayback(appCtx))
                    }
                    "resumeAudio" -> {
                        result.success(QudsAlarmAudioService.resumePlayback(appCtx))
                    }
                    "setAudioSpeed" -> {
                        val spd = call.argument<Number>("speed")?.toFloat() ?: 1.0f
                        result.success(QudsAlarmAudioService.setPlaybackSpeed(spd))
                    }
                    else -> result.notImplemented()
                }
            }

            val bgChannel = MethodChannel(
                headless.dartExecutor.binaryMessenger,
                "quds.runtime/home_widgets_bg",
            )
            warmBgChannel = bgChannel
            bgChannel.setMethodCallHandler { call, result ->
                if (call.method == "backgroundEngineReady") {
                    result.success(true)
                    warmEngineReady = true
                    val waiters = pendingEngineReadyCallbacks.toList()
                    pendingEngineReadyCallbacks.clear()
                    for (cb in waiters) cb(bgChannel)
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
            destroyWarmHeadlessEngine()
            val waiters = pendingEngineReadyCallbacks.toList()
            pendingEngineReadyCallbacks.clear()
            for (cb in waiters) cb(null)
        }
    }

    private fun applyBatchResults(
        appCtx: Context,
        rawResult: Any?,
        recordsById: Map<Int, QudsHomeWidgetStore.WidgetRecord>,
    ) {
        val list = rawResult as? List<*> ?: return
        for (item in list) {
            val map = item as? Map<*, *> ?: continue
            val widgetId = (map["widgetId"] as? Number)?.toInt() ?: continue
            val existing = recordsById[widgetId] ?: QudsHomeWidgetStore.get(appCtx, widgetId)
            applySingleResult(appCtx, map, existing)
        }
    }

    private fun applySingleResult(
        appCtx: Context,
        map: Map<*, *>,
        existing: QudsHomeWidgetStore.WidgetRecord?,
    ) {
        val widgetId = (map["widgetId"] as? Number)?.toInt() ?: existing?.widgetId ?: return
        val ok = map["ok"] == true
        val pngBytes = map["pngBytes"] as? ByteArray
        val nextUpdateMs = (map["nextUpdateMs"] as? Number)?.toLong() ?: 0L
        val refreshMinutes = (map["refreshMinutes"] as? Number)?.toInt() ?: 15
        val controlsJson = (map["controlsJson"] as? String)?.takeIf { it.isNotBlank() }
            ?: existing?.controlsJson
            ?: "[]"
        val seekEnabled = if (map.containsKey("seekEnabled")) {
            map["seekEnabled"] == true
        } else {
            existing?.seekEnabled == true
        }
        val hideRefreshButton = if (map.containsKey("hideRefreshButton")) {
            map["hideRefreshButton"] == true
        } else {
            existing?.hideRefreshButton == true
        }

        val now = System.currentTimeMillis()
        if (ok && pngBytes != null && pngBytes.isNotEmpty()) {
            try {
                QudsHomeWidgetStore.saveRenderedPng(appCtx, widgetId, pngBytes)
            } catch (_: Throwable) {}
            if (existing != null) {
                val updated = existing.copy(
                    refreshMinutes = refreshMinutes.coerceIn(1, 720),
                    nextUpdateMs = nextUpdateMs,
                    lastUpdatedMs = now,
                    controlsJson = controlsJson,
                    seekEnabled = seekEnabled,
                    hideRefreshButton = hideRefreshButton,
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
