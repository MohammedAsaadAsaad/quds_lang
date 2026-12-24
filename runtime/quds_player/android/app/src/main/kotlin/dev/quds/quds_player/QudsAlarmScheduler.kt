package dev.quds.quds_player

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject

object QudsAlarmScheduler {
    private const val PREFS_NAME = "quds_os_alarms_v1"

    private val LEGACY_PRAYER_ALARM_IDS = listOf(
        "prayer_fajr", "prayer_sunrise", "prayer_dhuhr", "prayer_asr", "prayer_maghrib", "prayer_isha",
        "fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha",
        "adhan_test_10s", "prayer_snooze"
    )

    private fun storageKey(packageId: String, alarmId: String): String =
        "${packageId.trim()}::${alarmId.trim()}"

    private fun genKey(packageId: String): String =
        "__gen__::${packageId.trim()}"

    private fun requestCodeFor(key: String): Int = (key.hashCode() and 0x7FFFFFFF)

    fun currentGeneration(context: Context, packageId: String): Long {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getLong(genKey(packageId), 0L)
    }

    fun isAlarmStillValid(
        context: Context,
        packageId: String,
        storageKey: String,
        alarmGen: Long
    ): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val curGen = prefs.getLong(genKey(packageId), 0L)
        // Reject any alarm scheduled before the most recent cancelAllForPackage() call
        // (including legacy v2.6/v2.7 alarms whose alarmGen == -1L once a cancelAll happened).
        if (curGen > 0L && alarmGen < curGen) {
            return false
        }
        if (storageKey.isEmpty()) return false
        val raw = prefs.getString(storageKey, null) ?: return false
        return try {
            val obj = JSONObject(raw)
            val storedGen = obj.optLong("alarmGen", 0L)
            if (curGen > 0L && storedGen < curGen) return false
            if (alarmGen >= 0L && storedGen != alarmGen) return false
            true
        } catch (_: Throwable) {
            false
        }
    }

    fun schedule(
        context: Context,
        packageId: String,
        alarmId: String,
        triggerAtMs: Long,
        title: String,
        body: String,
        soundPath: String,
        stopLabel: String,
        repeatDaily: Boolean,
        liveChronometer: Boolean = false,
        chronometerCountDown: Boolean = false,
        chronometerBaseMs: Long = 0L,
        timeoutMs: Long = 0L,
        subText: String = "",
        afterTitle: String = "",
        afterBody: String = "",
        afterSubText: String = "",
        afterTimeoutMs: Long = 0L
    ): Map<String, Any> {
        val key = storageKey(packageId, alarmId)
        val now = System.currentTimeMillis()
        var targetMs = triggerAtMs
        if (targetMs <= now + 500L) {
            targetMs = now + 1000L
        }

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val curGen = prefs.getLong(genKey(packageId), 0L)

        val json = JSONObject().apply {
            put("packageId", packageId)
            put("alarmId", alarmId)
            put("triggerAtMs", targetMs)
            put("title", title)
            put("body", body)
            put("soundPath", soundPath)
            put("stopLabel", stopLabel)
            put("repeatDaily", repeatDaily)
            put("alarmGen", curGen)
            put("liveChronometer", liveChronometer)
            put("chronometerCountDown", chronometerCountDown)
            put("chronometerBaseMs", chronometerBaseMs)
            put("timeoutMs", timeoutMs)
            put("subText", subText)
            put("afterTitle", afterTitle)
            put("afterBody", afterBody)
            put("afterSubText", afterSubText)
            put("afterTimeoutMs", afterTimeoutMs)
        }
        prefs.edit().putString(key, json.toString()).commit()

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
            repeatDaily = repeatDaily,
            alarmGen = curGen,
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

        return mapOf(
            "ok" to true,
            "osScheduled" to true,
            "mode" to scheduledMode,
            "triggerAtMs" to targetMs,
            "repeatDaily" to repeatDaily,
            "alarmGen" to curGen,
            "liveChronometer" to liveChronometer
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
        repeatDaily: Boolean,
        alarmGen: Long,
        liveChronometer: Boolean = false,
        chronometerCountDown: Boolean = false,
        chronometerBaseMs: Long = 0L,
        timeoutMs: Long = 0L,
        subText: String = "",
        afterTitle: String = "",
        afterBody: String = "",
        afterSubText: String = "",
        afterTimeoutMs: Long = 0L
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
            putExtra("alarmGen", alarmGen)
            putExtra("liveChronometer", liveChronometer)
            putExtra("chronometerCountDown", chronometerCountDown)
            putExtra("chronometerBaseMs", chronometerBaseMs)
            putExtra("timeoutMs", timeoutMs)
            putExtra("subText", subText)
            putExtra("afterTitle", afterTitle)
            putExtra("afterBody", afterBody)
            putExtra("afterSubText", afterSubText)
            putExtra("afterTimeoutMs", afterTimeoutMs)
        }
        val reqCode = requestCodeFor(key)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val firePi = PendingIntent.getBroadcast(context, reqCode, intent, flags)

        val openIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val showPi = PendingIntent.getActivity(context, reqCode + 1, openIntent, flags)

        return try {
            if (!liveChronometer && Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                val info = AlarmManager.AlarmClockInfo(triggerAtMs, showPi)
                am.setAlarmClock(info, firePi)
                "alarm_clock"
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, firePi)
                "exact_idle"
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

    private fun cancelPendingKey(context: Context, am: AlarmManager?, key: String) {
        if (am == null) return
        val reqCode = requestCodeFor(key)
        val intent = Intent(context, QudsAlarmReceiver::class.java).apply {
            action = QudsAlarmReceiver.ACTION_FIRE_ALARM
        }
        val existingPi = PendingIntent.getBroadcast(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )
        if (existingPi != null) {
            am.cancel(existingPi)
            existingPi.cancel()
        } else {
            val fallbackPi = PendingIntent.getBroadcast(
                context,
                reqCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.cancel(fallbackPi)
            fallbackPi.cancel()
        }
    }

    fun cancel(context: Context, packageId: String, alarmId: String): Boolean {
        val key = storageKey(packageId, alarmId)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existed = prefs.contains(key)
        prefs.edit().remove(key).commit()

        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        cancelPendingKey(context, am, key)
        return existed
    }

    fun cancelAllForPackage(context: Context, packageId: String): Int {
        val pkg = packageId.trim()
        val prefix = "$pkg::"
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

        val nextGen = prefs.getLong(genKey(pkg), 0L) + 1L

        val keysToRemove = prefs.all.keys.filter {
            !it.startsWith("__gen__::") && (it.startsWith(prefix) || it.startsWith("::"))
        }
        val editor = prefs.edit()
        editor.putLong(genKey(pkg), nextGen)

        val cancelledKeys = mutableSetOf<String>()
        for (key in keysToRemove) {
            editor.remove(key)
            cancelPendingKey(context, am, key)
            cancelledKeys.add(key)
        }

        // Also clear any currently visible live timer notification for this package
        QudsAlarmAudioService.cancelLiveTimerNotification(context, pkg)

        if (pkg.contains("prayer")) {
            val legacyKeys = mutableListOf<String>()
            for (aid in LEGACY_PRAYER_ALARM_IDS) {
                legacyKeys.add(storageKey(pkg, aid))
                legacyKeys.add(storageKey("", aid))
            }
            val pNames = listOf("fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha")
            for (d in 0..6) {
                for (pn in pNames) {
                    legacyKeys.add(storageKey(pkg, "p_d${d}_$pn"))
                    legacyKeys.add(storageKey(pkg, "p_pre_d${d}_$pn"))
                    legacyKeys.add(storageKey(pkg, "p_live30_d${d}_$pn"))
                }
            }
            legacyKeys.add(storageKey(pkg, "p_live_now"))
            for (lk in legacyKeys) {
                if (lk !in cancelledKeys) {
                    val intent = Intent(context, QudsAlarmReceiver::class.java).apply {
                        action = QudsAlarmReceiver.ACTION_FIRE_ALARM
                    }
                    val pi = PendingIntent.getBroadcast(
                        context,
                        requestCodeFor(lk),
                        intent,
                        PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                    )
                    if (pi != null && am != null) {
                        am.cancel(pi)
                        pi.cancel()
                    }
                }
            }
        }

        editor.commit()
        return cancelledKeys.size
    }

    fun listForPackage(context: Context, packageId: String): List<Map<String, Any>> {
        val pkg = packageId.trim()
        val prefix = "$pkg::"
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val curGen = prefs.getLong(genKey(pkg), 0L)
        val now = System.currentTimeMillis()
        val out = mutableListOf<Map<String, Any>>()
        for ((key, raw) in prefs.all) {
            if (!key.startsWith(prefix)) continue
            val str = raw as? String ?: continue
            try {
                val obj = JSONObject(str)
                val storedGen = obj.optLong("alarmGen", 0L)
                if (curGen > 0L && storedGen < curGen) continue
                val triggerAtMs = obj.optLong("triggerAtMs", 0L)
                val repeatDaily = obj.optBoolean("repeatDaily", false)
                if (!repeatDaily && triggerAtMs <= now - 60_000L) continue
                out.add(
                    mapOf(
                        "id" to obj.optString("alarmId", ""),
                        "triggerAtEpochMs" to triggerAtMs,
                        "title" to obj.optString("title", ""),
                        "repeatDaily" to repeatDaily,
                        "liveChronometer" to obj.optBoolean("liveChronometer", false),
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
        prefs.edit().remove(key).commit()
    }

    fun rescheduleAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val dayMs = 86_400_000L
        val entries = prefs.all
        for ((key, raw) in entries) {
            if (key.startsWith("__gen__::")) continue
            val str = raw as? String ?: continue
            try {
                val obj = JSONObject(str)
                val packageId = obj.optString("packageId", "")
                val curGen = prefs.getLong(genKey(packageId), 0L)
                val storedGen = obj.optLong("alarmGen", 0L)
                if (curGen > 0L && storedGen < curGen) {
                    prefs.edit().remove(key).commit()
                    continue
                }
                val alarmId = obj.optString("alarmId", "")
                var triggerAtMs = obj.optLong("triggerAtMs", 0L)
                val title = obj.optString("title", "Quds Alarm")
                val body = obj.optString("body", "")
                val soundPath = obj.optString("soundPath", "")
                val stopLabel = obj.optString("stopLabel", "إيقاف")
                val repeatDaily = obj.optBoolean("repeatDaily", false)
                val liveChronometer = obj.optBoolean("liveChronometer", false)
                val chronometerCountDown = obj.optBoolean("chronometerCountDown", false)
                var chronometerBaseMs = obj.optLong("chronometerBaseMs", 0L)
                val timeoutMs = obj.optLong("timeoutMs", 0L)
                val subText = obj.optString("subText", "")
                val afterTitle = obj.optString("afterTitle", "")
                val afterBody = obj.optString("afterBody", "")
                val afterSubText = obj.optString("afterSubText", "")
                val afterTimeoutMs = obj.optLong("afterTimeoutMs", 0L)

                if (triggerAtMs <= now + 1000L) {
                    if (repeatDaily) {
                        while (triggerAtMs <= now + 1000L) {
                            triggerAtMs += dayMs
                            if (chronometerBaseMs > 0L) chronometerBaseMs += dayMs
                        }
                        obj.put("triggerAtMs", triggerAtMs)
                        obj.put("chronometerBaseMs", chronometerBaseMs)
                        prefs.edit().putString(key, obj.toString()).commit()
                    } else {
                        prefs.edit().remove(key).commit()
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
                    repeatDaily = repeatDaily,
                    alarmGen = storedGen,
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
            } catch (_: Throwable) {}
        }
    }
}
