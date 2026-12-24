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

            // Drop any cancelled, superseded, or stale ghost alarms before playing audio!
            if (!QudsAlarmScheduler.isAlarmStillValid(context, packageId, storageKey, alarmGen)) {
                if (packageId.isNotEmpty() && alarmId.isNotEmpty()) {
                    QudsAlarmScheduler.cancel(context, packageId, alarmId)
                }
                return
            }

            if (repeatDaily && packageId.isNotEmpty() && alarmId.isNotEmpty()) {
                val nextMs = triggerAtMs + 86_400_000L
                QudsAlarmScheduler.schedule(
                    context = context,
                    packageId = packageId,
                    alarmId = alarmId,
                    triggerAtMs = nextMs,
                    title = title,
                    body = body,
                    soundPath = soundPath,
                    stopLabel = stopLabel,
                    repeatDaily = true
                )
            } else if (storageKey.isNotEmpty()) {
                QudsAlarmScheduler.removeStored(context, storageKey)
            }

            QudsAlarmAudioService.startAlarm(
                context = context,
                title = title,
                body = body,
                soundPath = soundPath,
                stopLabel = stopLabel
            )
        } finally {
            try {
                if (wake?.isHeld == true) wake.release()
            } catch (_: Throwable) {}
        }
    }
}
