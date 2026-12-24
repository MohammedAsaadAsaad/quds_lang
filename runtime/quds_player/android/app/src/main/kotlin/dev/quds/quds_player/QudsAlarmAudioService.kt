package dev.quds.quds_player

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.content.ContextCompat
import java.io.File

class QudsAlarmAudioService : Service() {
    companion object {
        const val CHANNEL_ID = "quds_alarm_audio_channel_v1"
        const val LIVE_TIMER_CHANNEL_ID = "quds_live_timer_channel_v1"
        const val NOTIFICATION_ID = 94210
        const val ACTION_PLAY = "dev.quds.quds_player.ACTION_PLAY_ALARM_AUDIO"
        const val ACTION_STOP = "dev.quds.quds_player.ACTION_STOP_ALARM_AUDIO"

        private fun liveTimerNotifId(packageId: String): Int =
            94300 + ((packageId.trim().hashCode() and 0x7FFF) % 500)

        fun ensureLiveTimerChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(NotificationManager::class.java) ?: return
            if (nm.getNotificationChannel(LIVE_TIMER_CHANNEL_ID) != null) return
            val ch = NotificationChannel(
                LIVE_TIMER_CHANNEL_ID,
                "Quds Live Countdowns & Timers",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Dynamic live-updating countdown and elapsed timer notifications for Quds .qapp packages"
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(ch)
        }

        fun postLiveTimerNotification(
            context: Context,
            packageId: String,
            title: String,
            body: String,
            subText: String,
            baseEpochMs: Long,
            countDown: Boolean,
            timeoutMs: Long
        ) {
            try {
                ensureLiveTimerChannel(context)
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    ?: return
                val notifId = liveTimerNotifId(packageId)

                val openIntent = Intent(context, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                }
                val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                val openPi = PendingIntent.getActivity(context, notifId, openIntent, piFlags)

                val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Notification.Builder(context, LIVE_TIMER_CHANNEL_ID)
                } else {
                    @Suppress("DEPRECATION")
                    Notification.Builder(context)
                }

                builder
                    .setSmallIcon(R.mipmap.ic_launcher)
                    .setContentTitle(title.ifBlank { "مؤقت حي" })
                    .setContentText(body)
                    .setContentIntent(openPi)
                    .setCategory(Notification.CATEGORY_STATUS)
                    .setVisibility(Notification.VISIBILITY_PUBLIC)
                    .setOnlyAlertOnce(true)
                    .setShowWhen(true)
                    .setWhen(baseEpochMs)
                    .setUsesChronometer(true)

                if (subText.isNotBlank()) {
                    builder.setSubText(subText)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    builder.setChronometerCountDown(countDown)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && timeoutMs > 0L) {
                    builder.setTimeoutAfter(timeoutMs)
                }
                if (body.length > 36) {
                    builder.setStyle(Notification.BigTextStyle().bigText(body))
                }

                nm.notify(notifId, builder.build())
            } catch (_: Throwable) {}
        }

        fun cancelLiveTimerNotification(context: Context, packageId: String) {
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    ?: return
                nm.cancel(liveTimerNotifId(packageId))
            } catch (_: Throwable) {}
        }

        fun startAlarm(
            context: Context,
            title: String,
            body: String,
            soundPath: String,
            stopLabel: String,
            packageId: String = "",
            afterTitle: String = "",
            afterBody: String = "",
            afterSubText: String = "",
            afterBaseMs: Long = 0L,
            afterTimeoutMs: Long = 0L
        ) {
            val intent = Intent(context, QudsAlarmAudioService::class.java).apply {
                action = ACTION_PLAY
                putExtra("title", title)
                putExtra("body", body)
                putExtra("soundPath", soundPath)
                putExtra("stopLabel", stopLabel)
                putExtra("packageId", packageId)
                putExtra("afterTitle", afterTitle)
                putExtra("afterBody", afterBody)
                putExtra("afterSubText", afterSubText)
                putExtra("afterBaseMs", afterBaseMs)
                putExtra("afterTimeoutMs", afterTimeoutMs)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ContextCompat.startForegroundService(context, intent)
            } else {
                context.startService(intent)
            }
        }

        fun stopAlarm(context: Context) {
            val intent = Intent(context, QudsAlarmAudioService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var pendingAfterPkg: String = ""
    private var pendingAfterTitle: String = ""
    private var pendingAfterBody: String = ""
    private var pendingAfterSubText: String = ""
    private var pendingAfterBaseMs: Long = 0L
    private var pendingAfterTimeoutMs: Long = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_PLAY
        if (action == ACTION_STOP) {
            stopPlaybackAndSelf()
            return START_NOT_STICKY
        }

        val title = intent?.getStringExtra("title") ?: "تنبيه قدس"
        val body = intent?.getStringExtra("body") ?: ""
        val soundPath = intent?.getStringExtra("soundPath") ?: ""
        val stopLabel = intent?.getStringExtra("stopLabel") ?: "إيقاف"

        pendingAfterPkg = intent?.getStringExtra("packageId") ?: ""
        pendingAfterTitle = intent?.getStringExtra("afterTitle") ?: ""
        pendingAfterBody = intent?.getStringExtra("afterBody") ?: ""
        pendingAfterSubText = intent?.getStringExtra("afterSubText") ?: ""
        pendingAfterBaseMs = intent?.getLongExtra("afterBaseMs", 0L) ?: 0L
        pendingAfterTimeoutMs = intent?.getLongExtra("afterTimeoutMs", 0L) ?: 0L

        ensureChannel()
        val notif = buildNotification(title, body, stopLabel)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                )
            } else {
                startForeground(NOTIFICATION_ID, notif)
            }
        } catch (_: Throwable) {
            startForeground(NOTIFICATION_ID, notif)
        }

        playAudio(soundPath)
        return START_NOT_STICKY
    }

    private fun playAudio(soundPath: String) {
        releasePlayer()
        acquireWakeLock()

        try {
            val mp = MediaPlayer()
            val isRemoteUrl = soundPath.startsWith("https://", ignoreCase = true) ||
                soundPath.startsWith("http://", ignoreCase = true)
            val isRecitationLocal = soundPath.contains("husary", ignoreCase = true) ||
                soundPath.contains("quran", ignoreCase = true) ||
                soundPath.contains("mushaf", ignoreCase = true)
            val useMediaStream = isRemoteUrl || isRecitationLocal

            val attrs = AudioAttributes.Builder()
                .setUsage(
                    if (useMediaStream) AudioAttributes.USAGE_MEDIA
                    else AudioAttributes.USAGE_ALARM
                )
                .setContentType(
                    if (useMediaStream) AudioAttributes.CONTENT_TYPE_SPEECH
                    else AudioAttributes.CONTENT_TYPE_MUSIC
                )
                .build()
            mp.setAudioAttributes(attrs)
            mp.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)

            mp.isLooping = false
            mp.setOnCompletionListener {
                stopPlaybackAndSelf()
            }
            mp.setOnErrorListener { _, _, _ ->
                stopPlaybackAndSelf()
                true
            }

            if (isRemoteUrl) {
                mp.setDataSource(soundPath)
                mp.setOnPreparedListener { player ->
                    try {
                        player.start()
                    } catch (_: Throwable) {
                        stopPlaybackAndSelf()
                    }
                }
                mediaPlayer = mp
                mp.prepareAsync()
                return
            }

            val file = if (soundPath.isNotBlank()) File(soundPath) else null
            if (file != null && file.exists() && file.length() > 0L) {
                mp.setDataSource(file.absolutePath)
            } else {
                val fallbackUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                mp.setDataSource(applicationContext, fallbackUri)
            }

            mp.prepare()
            mp.start()
            mediaPlayer = mp
        } catch (_: Throwable) {
            stopPlaybackAndSelf()
        }
    }

    private fun acquireWakeLock() {
        releaseWakeLock()
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            wakeLock = pm?.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "QudsPlayer:AlarmAudioWake"
            )?.apply {
                acquire(5 * 60 * 1000L) // max 5 minutes safety cap
            }
        } catch (_: Throwable) {}
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Throwable) {}
        wakeLock = null
    }

    private fun releasePlayer() {
        try {
            mediaPlayer?.let {
                if (it.isPlaying) it.stop()
                it.reset()
                it.release()
            }
        } catch (_: Throwable) {}
        mediaPlayer = null
    }

    private fun postFollowUpIfConfigured() {
        val title = pendingAfterTitle
        val timeout = pendingAfterTimeoutMs
        if (title.isBlank() || timeout <= 0L) return
        val pkg = pendingAfterPkg
        val body = pendingAfterBody
        val sub = pendingAfterSubText
        val base = if (pendingAfterBaseMs > 0L) pendingAfterBaseMs else System.currentTimeMillis()
        // Clear so it's only posted once
        pendingAfterTitle = ""
        pendingAfterTimeoutMs = 0L

        val now = System.currentTimeMillis()
        val remainingMs = (base + timeout) - now
        if (remainingMs > 10_000L) {
            postLiveTimerNotification(
                context = applicationContext,
                packageId = pkg,
                title = title,
                body = body,
                subText = sub,
                baseEpochMs = base,
                countDown = false,
                timeoutMs = remainingMs
            )
        }
    }

    private fun stopPlaybackAndSelf() {
        releasePlayer()
        releaseWakeLock()
        postFollowUpIfConfigured()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Throwable) {}
        stopSelf()
    }

    override fun onDestroy() {
        releasePlayer()
        releaseWakeLock()
        super.onDestroy()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        val ch = NotificationChannel(
            CHANNEL_ID,
            "Quds Alarms & Audio Alerts",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Persistent background alarms and audio playback for Quds .qapp packages"
            setSound(null, null) // MediaPlayer plays the real alarm audio cleanly on USAGE_ALARM
            enableVibration(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(ch)
    }

    private fun buildNotification(title: String, body: String, stopLabel: String): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val openPi = PendingIntent.getActivity(this, 94211, openIntent, piFlags)

        val stopIntent = Intent(this, QudsAlarmAudioService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPi = PendingIntent.getService(this, 94212, stopIntent, piFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(if (body.isNotBlank()) body else "جاري التشغيل في الخلفية")
            .setContentIntent(openPi)
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(true)

        val stopAction = Notification.Action.Builder(
            null,
            stopLabel.ifBlank { "إيقاف" },
            stopPi
        ).build()
        builder.addAction(stopAction)

        if (body.length > 40) {
            builder.setStyle(Notification.BigTextStyle().bigText(body))
        }
        return builder.build()
    }
}
