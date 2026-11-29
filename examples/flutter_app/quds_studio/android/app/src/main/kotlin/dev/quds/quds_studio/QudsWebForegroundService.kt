package dev.quds.quds_studio

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Lightweight Android Foreground Service that keeps Quds Studio's embedded
 * local HTTP server (`127.0.0.1:8787`) running at full foreground CPU & socket
 * priority while the user browses the site in Chrome or another browser.
 *
 * Without a foreground service, modern Android OEMs (e.g. Samsung One UI)
 * aggressively throttle background processes, causing multi-second stalls on
 * localhost page navigation.
 */
class QudsWebForegroundService : Service() {
    companion object {
        const val ACTION_START = "dev.quds.quds_studio.action.START_WEB_SERVER"
        const val ACTION_STOP = "dev.quds.quds_studio.action.STOP_WEB_SERVER"
        const val EXTRA_URL = "url"
        private const val CHANNEL_ID = "quds_web_local_server"
        private const val NOTIFICATION_ID = 8787
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelfCleanly()
            return START_NOT_STICKY
        }

        val url = intent?.getStringExtra(EXTRA_URL) ?: "http://127.0.0.1:8787"
        ensureNotificationChannel()
        val notification = buildNotification(url)

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
            // Gracefully degrade if OEM blocks foreground start in rare states.
        }
        return START_NOT_STICKY
    }

    private fun stopSelfCleanly() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
        stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelfCleanly()
        super.onTaskRemoved(rootIntent)
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            val existing = nm.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    "خادم Quds Web المحلي",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "يبقي خادم الموقع المحلي سريعاً أثناء التصفح في المتصفح"
                    setShowBadge(false)
                }
                nm.createNotificationChannel(ch)
            }
        }
    }

    private fun buildNotification(url: String): Notification {
        val openStudioIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentIntent = PendingIntent.getActivity(this, 0, openStudioIntent, piFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("خادم Quds Web المحلي يعمل")
            .setContentText("$url · سريع بلا تقييد في الخلفية")
            .setSmallIcon(applicationInfo.icon)
            .setOngoing(true)
            .setContentIntent(contentIntent)
            .build()
    }
}
