package dev.quds.quds_player

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class QudsBootReceiver : BroadcastReceiver() {
    companion object {
        const val PREFS_NAME = "quds_player_boot_prefs"
        const val KEY_OS_BOOT_AUTOSTART = "os_boot_autostart"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_LOCKED_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            try {
                QudsAlarmScheduler.rescheduleAll(context)
            } catch (_: Throwable) {}
            try {
                QudsWidgetUpdateScheduler.rescheduleAll(context)
                val pr = goAsync()
                QudsWidgetRenderManager.enqueueRenderAll(context, pr)
            } catch (_: Throwable) {}
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val enabled = prefs.getBoolean(KEY_OS_BOOT_AUTOSTART, false)
            if (enabled) {
                QudsPlayerForegroundService.startOrUpdate(
                    context,
                    "مشغّل قدس — نشط مع بدء النظام",
                    "اضغط لفتح واجهة ضبط الخدمات والنسخ المفسّرة"
                )
            }
        }
    }
}
