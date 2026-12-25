package dev.quds.quds_player

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager

class QudsAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_FIRE_ALARM = "dev.quds.quds_player.ACTION_FIRE_OS_ALARM"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_FIRE_ALARM) return

        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wake = try {
            pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "QudsPlayer:AlarmReceiverWake")
                ?.apply { acquire(15_000L) }
        } catch (_: Throwable) {
            null
        }

        try {
            val storageKey = intent.getStringExtra("storageKey") ?: ""
            val packageId = intent.getStringExtra("packageId") ?: ""
            val alarmId = intent.getStringExtra("alarmId") ?: ""
            val triggerAtMs = intent.getLongExtra("triggerAtMs", System.currentTimeMillis())
            val title = intent.getStringExtra("title") ?: "تنبيه قدس"
            val body = intent.getStringExtra("body") ?: ""
            val soundPath = intent.getStringExtra("soundPath") ?: ""
            val stopLabel = intent.getStringExtra("stopLabel") ?: "إيقاف"
            val repeatDaily = intent.getBooleanExtra("repeatDaily", false)
            val alarmGen = intent.getLongExtra("alarmGen", -1L)
            val liveChronometer = intent.getBooleanExtra("liveChronometer", false)
            val chronometerCountDown = intent.getBooleanExtra("chronometerCountDown", false)
            val chronometerBaseMs = intent.getLongExtra("chronometerBaseMs", 0L)
            val timeoutMs = intent.getLongExtra("timeoutMs", 0L)
            val subText = intent.getStringExtra("subText") ?: ""
            val afterTitle = intent.getStringExtra("afterTitle") ?: ""
            val afterBody = intent.getStringExtra("afterBody") ?: ""
            val afterSubText = intent.getStringExtra("afterSubText") ?: ""
            val afterTimeoutMs = intent.getLongExtra("afterTimeoutMs", 0L)

            // Drop any cancelled, superseded, or stale ghost alarms before playing audio!
            if (!QudsAlarmScheduler.isAlarmStillValid(context, packageId, storageKey, alarmGen)) {
                if (packageId.isNotEmpty() && alarmId.isNotEmpty()) {
                    QudsAlarmScheduler.cancel(context, packageId, alarmId)
                }
                return
            }

            if (repeatDaily && packageId.isNotEmpty() && alarmId.isNotEmpty()) {
                val nextMs = triggerAtMs + 86_400_000L
                val nextBase = if (chronometerBaseMs > 0L) chronometerBaseMs + 86_400_000L else 0L
                QudsAlarmScheduler.schedule(
                    context = context,
                    packageId = packageId,
                    alarmId = alarmId,
                    triggerAtMs = nextMs,
                    title = title,
                    body = body,
                    soundPath = soundPath,
                    stopLabel = stopLabel,
                    repeatDaily = true,
                    liveChronometer = liveChronometer,
                    chronometerCountDown = chronometerCountDown,
                    chronometerBaseMs = nextBase,
                    timeoutMs = timeoutMs,
                    subText = subText,
                    afterTitle = afterTitle,
                    afterBody = afterBody,
                    afterSubText = afterSubText,
                    afterTimeoutMs = afterTimeoutMs
                )
            } else if (storageKey.isNotEmpty()) {
                QudsAlarmScheduler.removeStored(context, storageKey)
            }

            if (liveChronometer) {
                val baseMs = if (chronometerBaseMs > 0L) chronometerBaseMs else triggerAtMs
                val effTimeout = if (timeoutMs > 0L) timeoutMs else 1_800_000L
                QudsAlarmAudioService.postLiveTimerNotification(
                    context = context,
                    packageId = packageId,
                    title = title,
                    body = body,
                    subText = subText,
                    baseEpochMs = baseMs,
                    countDown = chronometerCountDown,
                    timeoutMs = effTimeout
                )
                return
            }

            // Regular audio alarm: clear any prior pre-alarm live countdown first, then play audio
            // and automatically transition into the post-audio elapsed live notification on completion!
            if (packageId.isNotEmpty()) {
                QudsAlarmAudioService.cancelLiveTimerNotification(context, packageId)
            }
            QudsAlarmAudioService.startAlarm(
                context = context,
                title = title,
                body = body,
                soundPath = soundPath,
                stopLabel = stopLabel,
                packageId = packageId,
                afterTitle = afterTitle,
                afterBody = afterBody,
                afterSubText = afterSubText,
                afterBaseMs = triggerAtMs,
                afterTimeoutMs = afterTimeoutMs
            )
            if (packageId.isNotEmpty()) {
                try {
                    QudsWidgetRenderManager.enqueueRenderForPackage(context, packageId)
                } catch (_: Throwable) {}
            }
        } finally {
            try {
                if (wake?.isHeld == true) wake.release()
            } catch (_: Throwable) {}
        }
    }
}
