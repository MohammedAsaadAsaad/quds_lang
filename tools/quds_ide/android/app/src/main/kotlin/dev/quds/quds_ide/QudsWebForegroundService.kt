package dev.quds.quds_ide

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
import android.os.PowerManager

/**
 * Lightweight Android Foreground Service that keeps Quds IDE's embedded
 * local `QudsHttpServer` (`127.0.0.1:<port>`) running at full foreground CPU &
 * loopback-socket priority while the user browses the site in Chrome or any
 * external browser.
 *
 * Without an active foreground service + partial wake lock, modern Android OEMs
 * (especially Samsung One UI's Cached Apps Freezer / Freecess) freeze the IDE
 * process seconds after Chrome takes focus, causing all subsequent localhost
 * requests to hang indefinitely.
 */
class QudsWebForegroundService : Service() {
    companion object {
        const val ACTION_START = "dev.quds.quds_ide.action.START_WEB_SERVER"
        const val ACTION_STOP = "dev.quds.quds_ide.action.STOP_WEB_SERVER"
        const val EXTRA_URL = "url"
        private const val CHANNEL_ID = "quds_ide_web_local_server"
        private const val NOTIFICATION_ID = 8788
        private const val WAKELOCK_TIMEOUT_MS = 4L * 60L * 60L * 1000L // 4 hours safety cap
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelfCleanly()
            return START_NOT_STICKY
        }

        val url = intent?.getStringExtra(EXTRA_URL) ?: "http://127.0.0.1"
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
            // Gracefully degrade if OEM blocks foreground promotion in rare states.
        }

        acquireWakeLock()
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        // Required safety handler on Android 15+ (API 35) for dataSync FGS.
        stopSelfCleanly()
    }

    private fun acquireWakeLock() {
        try {
            val existing = wakeLock
            if (existing != null && existing.isHeld) {
                return
            }
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            val wl = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "quds_ide:LocalWebServer")
            wl.setReferenceCounted(false)
            wl.acquire(WAKELOCK_TIMEOUT_MS)
            wakeLock = wl
        } catch (_: Exception) {
        }
    }

    private fun releaseWakeLock() {
        try {
            val wl = wakeLock
            wakeLock = null
            if (wl != null && wl.isHeld) {
                wl.release()
            }
        } catch (_: Exception) {
        }
    }

    private fun stopSelfCleanly() {
        releaseWakeLock()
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

    override fun onDestroy() {
        releaseWakeLock()
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelfCleanly()
        super.onTaskRemoved(rootIntent)
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    "خادم Quds Web المحلي",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "يبقي خادم الموقع المحلي نشطاً وسريعاً أثناء التصفح في المتصفح"
                    setShowBadge(false)
                }
                nm.createNotificationChannel(ch)
            }
        }
    }

    private fun buildNotification(url: String): Notification {
        val openIdeIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentIntent = PendingIntent.getActivity(this, 0, openIdeIntent, piFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("خادم Quds Web المحلي يعمل")
            .setContentText("$url · متاح للتصفح السريع دون تعليق")
            .setSmallIcon(applicationInfo.icon)
            .setOngoing(true)
            .setContentIntent(contentIntent)
            .build()
    }
}
