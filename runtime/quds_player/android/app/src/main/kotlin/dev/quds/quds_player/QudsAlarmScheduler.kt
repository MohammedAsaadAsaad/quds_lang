package dev.quds.quds_player

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject

object QudsAlarmScheduler {
    private const val PREFS_NAME = "quds_os_alarms_v1"

    private fun storageKey(packageId: String, alarmId: String): String =
        "${packageId.trim()}::${alarmId.trim()}"

    private fun requestCodeFor(key: String): Int = (key.hashCode() and 0x7FFFFFFF)

    fun schedule(
        context: Context,
        packageId: String,
        alarmId: String,
        triggerAtMs: Long,
        title: String,
        body: String,
        soundPath: String,
        stopLabel: String,
        repeatDaily: Boolean
    ): Map<String, Any> {
        val key = storageKey(packageId, alarmId)
        val now = System.currentTimeMillis()
        var targetMs = triggerAtMs
        if (targetMs <= now + 500L) {
            targetMs = now + 1000L
        }

        val json = JSONObject().apply {
            put("packageId", packageId)
            put("alarmId", alarmId)
            put("triggerAtMs", targetMs)
            put("title", title)
            put("body", body)
            put("soundPath", soundPath)
            put("stopLabel", stopLabel)
            put("repeatDaily", repeatDaily)
        }
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(key, json.toString()).apply()

        val scheduledMode = scheduleWithAlarmManager(
            context = context,
            key = key,
            packageId = packageId,
            alarmId = alarmId,
            triggerAtMs = targetMs,
            title = title,
            body = body,
            soundPath = soundPath,
            stopLabel = stopLabel,
            repeatDaily = repeatDaily
        )

        return mapOf(
            "ok" to true,
            "osScheduled" to true,
            "mode" to scheduledMode,
            "triggerAtMs" to targetMs,
            "repeatDaily" to repeatDaily
        )
    }

    private fun scheduleWithAlarmManager(
        context: Context,
        key: String,
        packageId: String,
        alarmId: String,
        triggerAtMs: Long,
        title: String,
        body: String,
        soundPath: String,
        stopLabel: String,
        repeatDaily: Boolean
    ): String {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return "no_alarm_manager"

        val intent = Intent(context, QudsAlarmReceiver::class.java).apply {
            action = QudsAlarmReceiver.ACTION_FIRE_ALARM
            putExtra("storageKey", key)
            putExtra("packageId", packageId)
            putExtra("alarmId", alarmId)
            putExtra("triggerAtMs", triggerAtMs)
            putExtra("title", title)
            putExtra("body", body)
            putExtra("soundPath", soundPath)
            putExtra("stopLabel", stopLabel)
            putExtra("repeatDaily", repeatDaily)
        }
        val reqCode = requestCodeFor(key)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val firePi = PendingIntent.getBroadcast(context, reqCode, intent, flags)

        val openIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val showPi = PendingIntent.getActivity(context, reqCode + 1, openIntent, flags)

        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                val info = AlarmManager.AlarmClockInfo(triggerAtMs, showPi)
                am.setAlarmClock(info, firePi)
                "alarm_clock"
            } else {
                am.setExact(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                "exact"
            }
        } catch (_: SecurityException) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                    "allow_while_idle"
                } else {
                    am.set(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                    "inexact"
                }
            } catch (_: Throwable) {
                "failed"
            }
        } catch (_: Throwable) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                    "exact_idle"
                } else {
                    am.set(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                    "inexact"
                }
            } catch (_: Throwable) {
                "failed"
            }
        }
    }

    fun cancel(context: Context, packageId: String, alarmId: String): Boolean {
        val key = storageKey(packageId, alarmId)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existed = prefs.contains(key)
        prefs.edit().remove(key).apply()

        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        if (am != null) {
            val intent = Intent(context, QudsAlarmReceiver::class.java).apply {
                action = QudsAlarmReceiver.ACTION_FIRE_ALARM
            }
            val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            val pi = PendingIntent.getBroadcast(context, requestCodeFor(key), intent, flags)
            if (pi != null) {
                am.cancel(pi)
                pi.cancel()
            }
        }
        return existed
    }

    fun cancelAllForPackage(context: Context, packageId: String): Int {
        val prefix = "${packageId.trim()}::"
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val keysToRemove = prefs.all.keys.filter { it.startsWith(prefix) }
        val editor = prefs.edit()
        var cancelled = 0
        for (key in keysToRemove) {
            editor.remove(key)
            if (am != null) {
                val intent = Intent(context, QudsAlarmReceiver::class.java).apply {
                    action = QudsAlarmReceiver.ACTION_FIRE_ALARM
                }
                val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                val pi = PendingIntent.getBroadcast(context, requestCodeFor(key), intent, flags)
                if (pi != null) {
                    am.cancel(pi)
                    pi.cancel()
                }
            }
            cancelled++
        }
        editor.apply()
        return cancelled
    }

    fun listForPackage(context: Context, packageId: String): List<Map<String, Any>> {
        val prefix = "${packageId.trim()}::"
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val out = mutableListOf<Map<String, Any>>()
        for ((key, raw) in prefs.all) {
            if (!key.startsWith(prefix)) continue
            val str = raw as? String ?: continue
            try {
                val obj = JSONObject(str)
                val triggerAtMs = obj.optLong("triggerAtMs", 0L)
                val repeatDaily = obj.optBoolean("repeatDaily", false)
                if (!repeatDaily && triggerAtMs <= now - 60_000L) continue
                out.add(
                    mapOf(
                        "id" to obj.optString("alarmId", ""),
                        "triggerAtEpochMs" to triggerAtMs,
                        "title" to obj.optString("title", ""),
                        "repeatDaily" to repeatDaily,
                        "persistent" to true
                    )
                )
            } catch (_: Throwable) {}
        }
        out.sortBy { (it["triggerAtEpochMs"] as? Long) ?: 0L }
        return out
    }

    fun removeStored(context: Context, key: String) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().remove(key).apply()
    }

    fun rescheduleAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val dayMs = 86_400_000L
        val entries = prefs.all
        for ((key, raw) in entries) {
            val str = raw as? String ?: continue
            try {
                val obj = JSONObject(str)
                val packageId = obj.optString("packageId", "")
                val alarmId = obj.optString("alarmId", "")
                var triggerAtMs = obj.optLong("triggerAtMs", 0L)
                val title = obj.optString("title", "Quds Alarm")
                val body = obj.optString("body", "")
                val soundPath = obj.optString("soundPath", "")
                val stopLabel = obj.optString("stopLabel", "إيقاف")
                val repeatDaily = obj.optBoolean("repeatDaily", false)

                if (triggerAtMs <= now + 1000L) {
                    if (repeatDaily) {
                        while (triggerAtMs <= now + 1000L) {
                            triggerAtMs += dayMs
                        }
                        obj.put("triggerAtMs", triggerAtMs)
                        prefs.edit().putString(key, obj.toString()).apply()
                    } else {
                        prefs.edit().remove(key).apply()
                        continue
                    }
                }
                scheduleWithAlarmManager(
                    context = context,
                    key = key,
                    packageId = packageId,
                    alarmId = alarmId,
                    triggerAtMs = triggerAtMs,
                    title = title,
                    body = body,
                    soundPath = soundPath,
                    stopLabel = stopLabel,
                    repeatDaily = repeatDaily
                )
            } catch (_: Throwable) {}
        }
    }
}
