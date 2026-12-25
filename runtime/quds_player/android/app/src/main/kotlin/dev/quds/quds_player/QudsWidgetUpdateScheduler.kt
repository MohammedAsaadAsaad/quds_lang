package dev.quds.quds_player

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Schedules continuous background updates for Quds Home Screen Widgets using
 * Android's [AlarmManager], honoring both periodic intervals (`refreshMinutes`)
 * and exact semantic boundaries returned by `.qapp` packages (`nextUpdateMs`,
 * e.g., exact next prayer transition or midnight Hijri date rollover).
 */
object QudsWidgetUpdateScheduler {
    private const val REQUEST_CODE_BASE = 760_000

    fun scheduleNext(context: Context, record: QudsHomeWidgetStore.WidgetRecord) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val now = System.currentTimeMillis()
        val intervalMs = record.refreshMinutes.coerceIn(1, 720) * 60_000L
        val periodicTrigger = now + intervalMs
        val targetMs = if (record.nextUpdateMs > now + 15_000L && record.nextUpdateMs < periodicTrigger) {
            record.nextUpdateMs
        } else {
            periodicTrigger
        }

        val intent = Intent(context, QudsHomeWidgetProvider::class.java).apply {
            action = QudsHomeWidgetProvider.ACTION_REFRESH_WIDGET
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, record.widgetId)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pi = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE_BASE + record.widgetId,
            intent,
            flags,
        )

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && alarmManager.canScheduleExactAlarms()) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, targetMs, pi)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, targetMs, pi)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, targetMs, pi)
            }
        } catch (_: Throwable) {
            try {
                alarmManager.set(AlarmManager.RTC_WAKEUP, targetMs, pi)
            } catch (_: Throwable) {}
        }
    }

    fun cancel(context: Context, widgetId: Int) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val intent = Intent(context, QudsHomeWidgetProvider::class.java).apply {
            action = QudsHomeWidgetProvider.ACTION_REFRESH_WIDGET
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        }
        val flags = PendingIntent.FLAG_NO_CREATE or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pi = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE_BASE + widgetId,
            intent,
            flags,
        )
        if (pi != null) {
            alarmManager.cancel(pi)
            pi.cancel()
        }
    }

    fun rescheduleAll(context: Context) {
        val activeIds = QudsHomeWidgetStore.getActiveWidgetIds(context).toSet()
        for (rec in QudsHomeWidgetStore.getAll(context)) {
            if (activeIds.isEmpty() || activeIds.contains(rec.widgetId)) {
                scheduleNext(context, rec)
            }
        }
    }
}
