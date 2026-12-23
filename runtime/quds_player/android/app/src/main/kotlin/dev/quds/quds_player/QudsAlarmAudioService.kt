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
        const val NOTIFICATION_ID = 94210
        const val ACTION_PLAY = "dev.quds.quds_player.ACTION_PLAY_ALARM_AUDIO"
        const val ACTION_STOP = "dev.quds.quds_player.ACTION_STOP_ALARM_AUDIO"

        fun startAlarm(
            context: Context,
            title: String,
            body: String,
            soundPath: String,
            stopLabel: String
        ) {
            val intent = Intent(context, QudsAlarmAudioService::class.java).apply {
                action = ACTION_PLAY
                putExtra("title", title)
                putExtra("body", body)
                putExtra("soundPath", soundPath)
                putExtra("stopLabel", stopLabel)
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
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            mp.setAudioAttributes(attrs)
            mp.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)

            val file = if (soundPath.isNotBlank()) File(soundPath) else null
            if (file != null && file.exists() && file.length() > 0L) {
                mp.setDataSource(file.absolutePath)
            } else {
                val fallbackUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                mp.setDataSource(applicationContext, fallbackUri)
            }

            mp.isLooping = false
            mp.setOnCompletionListener {
                stopPlaybackAndSelf()
            }
            mp.setOnErrorListener { _, _, _ ->
                stopPlaybackAndSelf()
                true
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

    private fun stopPlaybackAndSelf() {
        releasePlayer()
        releaseWakeLock()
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
