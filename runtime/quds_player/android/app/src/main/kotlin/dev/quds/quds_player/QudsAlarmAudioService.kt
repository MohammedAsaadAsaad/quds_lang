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
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.content.ContextCompat
import java.io.File

class QudsAlarmAudioService : Service() {
    companion object {
        const val CHANNEL_ID = "quds_alarm_audio_channel_v1"
        const val MEDIA_CHANNEL_ID = "quds_media_playback_channel_v1"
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

        private val playerLock = Any()
        @Volatile private var activePlayer: MediaPlayer? = null
        @Volatile private var activeSoundPath: String = ""
        @Volatile private var activePackageId: String = ""
        @Volatile private var activeIsMedia: Boolean = false
        @Volatile private var activePreparing: Boolean = false
        @Volatile private var activePaused: Boolean = false
        @Volatile private var activeStartMs: Int = 0
        @Volatile private var activeStopReason: String = "none" // none | completed | stopped | error
        @Volatile private var activeTrackSeq: Int = 0
        @Volatile private var activeSpeed: Float = 1.0f

        fun isActivelyPlayingMedia(): Boolean {
            synchronized(playerLock) {
                val mp = activePlayer ?: return false
                if (!activeIsMedia || activePaused) return false
                return try {
                    activePreparing || mp.isPlaying
                } catch (_: Throwable) {
                    false
                }
            }
        }

        fun getPlaybackStatus(): Map<String, Any> {
            synchronized(playerLock) {
                val mp = activePlayer
                if (mp == null) {
                    return mapOf(
                        "ok" to true,
                        "playing" to false,
                        "paused" to false,
                        "preparing" to activePreparing,
                        "completed" to (activeStopReason == "completed"),
                        "stopped" to (activeStopReason == "stopped"),
                        "stopReason" to activeStopReason,
                        "trackSeq" to activeTrackSeq,
                        "positionMs" to (if (activePreparing) activeStartMs else 0),
                        "durationMs" to 0,
                        "soundPath" to activeSoundPath,
                        "packageId" to activePackageId
                    )
                }
                return try {
                    val playing = !activePreparing && mp.isPlaying
                    val pos = if (activePreparing) activeStartMs else mp.currentPosition.coerceAtLeast(0)
                    val dur = if (activePreparing) 0 else mp.duration.coerceAtLeast(0)
                    mapOf(
                        "ok" to true,
                        "playing" to playing,
                        "paused" to (!playing && activePaused && !activePreparing),
                        "preparing" to activePreparing,
                        "completed" to false,
                        "stopped" to false,
                        "stopReason" to "none",
                        "trackSeq" to activeTrackSeq,
                        "positionMs" to pos,
                        "durationMs" to dur,
                        "soundPath" to activeSoundPath,
                        "packageId" to activePackageId
                    )
                } catch (_: Throwable) {
                    mapOf(
                        "ok" to true,
                        "playing" to false,
                        "paused" to false,
                        "preparing" to false,
                        "completed" to (activeStopReason == "completed"),
                        "stopped" to (activeStopReason == "stopped"),
                        "stopReason" to activeStopReason,
                        "trackSeq" to activeTrackSeq,
                        "positionMs" to 0,
                        "durationMs" to 0,
                        "soundPath" to "",
                        "packageId" to activePackageId
                    )
                }
            }
        }

        fun seekTo(positionMs: Int): Boolean {
            synchronized(playerLock) {
                val mp = activePlayer ?: return false
                return try {
                    val target = positionMs.coerceAtLeast(0)
                    if (activePreparing) {
                        activeStartMs = target
                        true
                    } else {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            mp.seekTo(target.toLong(), MediaPlayer.SEEK_CLOSEST)
                        } else {
                            mp.seekTo(target)
                        }
                        true
                    }
                } catch (_: Throwable) {
                    false
                }
            }
        }

        fun pausePlayback(context: Context? = null): Boolean {
            val ok: Boolean
            val pkg: String
            synchronized(playerLock) {
                pkg = activePackageId
                val mp = activePlayer ?: return false
                ok = try {
                    if (!activePreparing && mp.isPlaying) {
                        mp.pause()
                    }
                    activePaused = true
                    true
                } catch (_: Throwable) {
                    false
                }
            }
            if (ok && context != null && pkg.isNotBlank()) {
                try {
                    QudsWidgetRenderManager.enqueueRenderForPackage(context.applicationContext, pkg)
                } catch (_: Throwable) {}
            }
            return ok
        }

        fun resumePlayback(context: Context? = null): Boolean {
            val ok: Boolean
            val pkg: String
            synchronized(playerLock) {
                pkg = activePackageId
                val mp = activePlayer ?: return false
                ok = try {
                    if (!activePreparing && !mp.isPlaying) {
                        mp.start()
                        applySpeedSafe(mp, activeSpeed)
                    }
                    activePaused = false
                    true
                } catch (_: Throwable) {
                    false
                }
            }
            if (ok && context != null && pkg.isNotBlank()) {
                try {
                    QudsWidgetRenderManager.enqueueRenderForPackage(context.applicationContext, pkg)
                } catch (_: Throwable) {}
            }
            return ok
        }

        private fun applySpeedSafe(mp: MediaPlayer, spd: Float) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
            val clamped = spd.coerceIn(0.5f, 2.0f)
            if (kotlin.math.abs(clamped - 1.0f) < 0.01f && !mp.isPlaying) return
            try {
                val params = mp.playbackParams
                params.speed = clamped
                mp.playbackParams = params
            } catch (_: Throwable) {}
        }

        fun setPlaybackSpeed(speed: Float): Boolean {
            val clamped = speed.coerceIn(0.5f, 2.0f)
            synchronized(playerLock) {
                activeSpeed = clamped
                val mp = activePlayer ?: return true
                return try {
                    if (!activePreparing && mp.isPlaying) {
                        applySpeedSafe(mp, clamped)
                    }
                    true
                } catch (_: Throwable) {
                    false
                }
            }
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
            afterTimeoutMs: Long = 0L,
            mediaStream: Boolean = false,
            startMs: Int = 0
        ) {
            synchronized(playerLock) {
                activeStopReason = "none"
                activePreparing = true
            }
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
                putExtra("mediaStream", mediaStream)
                putExtra("startMs", startMs.coerceAtLeast(0))
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                try {
                    ContextCompat.startForegroundService(context, intent)
                } catch (_: Throwable) {
                    try {
                        context.startService(intent)
                    } catch (_: Throwable) {}
                }
            } else {
                try {
                    context.startService(intent)
                } catch (_: Throwable) {}
            }
        }

        fun stopAlarm(context: Context) {
            synchronized(playerLock) {
                activeStopReason = "stopped"
                activePreparing = false
                activePaused = false
            }
            val intent = Intent(context, QudsAlarmAudioService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingGraceStop: Runnable? = null
    private var widgetProgressPulse: Runnable? = null
    private var isForegroundActive: Boolean = false
    private var foregroundIsMedia: Boolean = false
    private var currentTrackIsMedia: Boolean = false
    private var currentPackageId: String = ""

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var pendingAfterPkg: String = ""
    private var pendingAfterTitle: String = ""
    private var pendingAfterBody: String = ""
    private var pendingAfterSubText: String = ""
    private var pendingAfterBaseMs: Long = 0L
    private var pendingAfterTimeoutMs: Long = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    private fun cancelPendingGraceStop() {
        pendingGraceStop?.let { mainHandler.removeCallbacks(it) }
        pendingGraceStop = null
    }

    private fun stopWidgetProgressPulse() {
        widgetProgressPulse?.let { mainHandler.removeCallbacks(it) }
        widgetProgressPulse = null
    }

    private fun startWidgetProgressPulse() {
        stopWidgetProgressPulse()
        val pkg = currentPackageId
        if (pkg.isBlank() || !currentTrackIsMedia) return
        val pulse = object : Runnable {
            override fun run() {
                if (!currentTrackIsMedia || currentPackageId.isBlank()) {
                    stopWidgetProgressPulse()
                    return
                }
                val stillPlaying = isActivelyPlayingMedia()
                if (stillPlaying) {
                    val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                    val screenOn = try {
                        pm?.isInteractive != false
                    } catch (_: Throwable) {
                        true
                    }
                    if (screenOn) {
                        try {
                            QudsWidgetRenderManager.enqueueRenderIfIdle(applicationContext, currentPackageId)
                        } catch (_: Throwable) {}
                    }
                    mainHandler.postDelayed(this, 6000L)
                } else {
                    val hasPlayer = synchronized(playerLock) { activePlayer != null }
                    if (hasPlayer) {
                        mainHandler.postDelayed(this, 6000L)
                    } else {
                        stopWidgetProgressPulse()
                    }
                }
            }
        }
        widgetProgressPulse = pulse
        mainHandler.postDelayed(pulse, 6000L)
    }

    private fun notifyWidgetsImmediate(pkg: String) {
        if (pkg.isBlank()) return
        try {
            QudsWidgetRenderManager.enqueueRenderForPackage(applicationContext, pkg)
        } catch (_: Throwable) {}
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        cancelPendingGraceStop()
        val action = intent?.action ?: ACTION_PLAY
        if (action == ACTION_STOP) {
            synchronized(playerLock) {
                activeStopReason = "stopped"
                activePreparing = false
                activePaused = false
            }
            stopPlaybackAndSelf()
            return START_NOT_STICKY
        }

        val title = intent?.getStringExtra("title") ?: "تنبيه قدس"
        val body = intent?.getStringExtra("body") ?: ""
        val soundPath = intent?.getStringExtra("soundPath") ?: ""
        val stopLabel = intent?.getStringExtra("stopLabel") ?: "إيقاف"
        val mediaStream = intent?.getBooleanExtra("mediaStream", false) ?: false
        val startMs = (intent?.getIntExtra("startMs", 0) ?: 0).coerceAtLeast(0)
        val pkgId = intent?.getStringExtra("packageId")?.trim().orEmpty()
        val isMedia = mediaStream ||
            soundPath.startsWith("https://", ignoreCase = true) ||
            soundPath.startsWith("http://", ignoreCase = true)
        currentTrackIsMedia = isMedia
        if (pkgId.isNotEmpty()) {
            currentPackageId = pkgId
        }
        synchronized(playerLock) {
            activeIsMedia = isMedia
            if (pkgId.isNotEmpty()) {
                activePackageId = pkgId
            }
        }

        pendingAfterPkg = pkgId
        pendingAfterTitle = intent?.getStringExtra("afterTitle") ?: ""
        pendingAfterBody = intent?.getStringExtra("afterBody") ?: ""
        pendingAfterSubText = intent?.getStringExtra("afterSubText") ?: ""
        pendingAfterBaseMs = intent?.getLongExtra("afterBaseMs", 0L) ?: 0L
        pendingAfterTimeoutMs = intent?.getLongExtra("afterTimeoutMs", 0L) ?: 0L

        if (isMedia) {
            ensureMediaChannel()
        } else {
            ensureChannel()
        }
        val notif = buildNotification(title, body, stopLabel, isMedia)
        if (isForegroundActive && foregroundIsMedia == isMedia) {
            try {
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                nm?.notify(NOTIFICATION_ID, notif)
            } catch (_: Throwable) {}
        } else {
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
            isForegroundActive = true
            foregroundIsMedia = isMedia
        }

        playAudio(soundPath, mediaStream, startMs)
        return START_NOT_STICKY
    }

    private fun playAudio(soundPath: String, mediaStream: Boolean = false, startMs: Int = 0) {
        cancelPendingGraceStop()
        stopWidgetProgressPulse()
        releasePlayer()
        acquireWakeLock(longSession = mediaStream)

        try {
            val mp = MediaPlayer()
            val isRemoteUrl = soundPath.startsWith("https://", ignoreCase = true) ||
                soundPath.startsWith("http://", ignoreCase = true)
            val useMediaStream = mediaStream || isRemoteUrl

            val attrs = AudioAttributes.Builder()
                .setUsage(
                    if (useMediaStream) AudioAttributes.USAGE_MEDIA
                    else AudioAttributes.USAGE_ALARM
                )
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
            mp.setAudioAttributes(attrs)
            mp.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)

            mp.isLooping = false
            mp.setOnCompletionListener { player ->
                var isCurrent = false
                var pkg = ""
                synchronized(playerLock) {
                    if (activePlayer === player) {
                        activeStopReason = "completed"
                        isCurrent = true
                        pkg = activePackageId
                    }
                }
                if (useMediaStream && isCurrent) {
                    releasePlayer()
                    stopWidgetProgressPulse()
                    if (pkg.isNotBlank()) {
                        try {
                            val interactiveWidgets = QudsHomeWidgetStore.getRecordsForPackage(applicationContext, pkg)
                                .filter { it.hasInteractiveOverlay() }
                            if (interactiveWidgets.isNotEmpty()) {
                                QudsWidgetRenderManager.enqueueActionForPackage(
                                    context = applicationContext,
                                    packageId = pkg,
                                    action = "media_completed",
                                    payloadJson = "{}",
                                )
                            } else {
                                notifyWidgetsImmediate(pkg)
                            }
                        } catch (_: Throwable) {}
                    }
                    cancelPendingGraceStop()
                    val graceTask = Runnable {
                        val stillIdle = synchronized(playerLock) {
                            activePlayer == null && !activePreparing
                        }
                        if (stillIdle) {
                            stopPlaybackAndSelf()
                        }
                    }
                    pendingGraceStop = graceTask
                    mainHandler.postDelayed(graceTask, 4500L)
                } else {
                    stopPlaybackAndSelf()
                }
            }
            mp.setOnErrorListener { player, _, _ ->
                synchronized(playerLock) {
                    if (activePlayer === player) {
                        activeStopReason = "error"
                    }
                }
                stopPlaybackAndSelf()
                true
            }

            if (isRemoteUrl) {
                synchronized(playerLock) {
                    mediaPlayer = mp
                    activePlayer = mp
                    activeSoundPath = soundPath
                    activePreparing = true
                    activePaused = false
                    activeStartMs = startMs
                    activeStopReason = "none"
                    activeTrackSeq += 1
                }
                mp.setDataSource(soundPath)
                mp.setOnPreparedListener { player ->
                    try {
                        val seekTarget: Int
                        val shouldPause: Boolean
                        val pkg: String
                        synchronized(playerLock) {
                            if (activePlayer !== player) return@setOnPreparedListener
                            seekTarget = activeStartMs
                            shouldPause = activePaused
                            pkg = activePackageId
                            if (seekTarget <= 0) {
                                activePreparing = false
                            }
                        }
                        if (seekTarget > 0) {
                            player.setOnSeekCompleteListener { seeked ->
                                try {
                                    val pauseNow: Boolean
                                    synchronized(playerLock) {
                                        if (activePlayer !== seeked) return@setOnSeekCompleteListener
                                        activePreparing = false
                                        pauseNow = activePaused
                                    }
                                    if (!pauseNow) {
                                        seeked.start()
                                        applySpeedSafe(seeked, activeSpeed)
                                        startWidgetProgressPulse()
                                    }
                                    notifyWidgetsImmediate(pkg)
                                } catch (_: Throwable) {
                                    stopPlaybackAndSelf()
                                }
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                player.seekTo(seekTarget.toLong(), MediaPlayer.SEEK_CLOSEST)
                            } else {
                                player.seekTo(seekTarget)
                            }
                        } else if (!shouldPause) {
                            player.start()
                            applySpeedSafe(player, activeSpeed)
                            startWidgetProgressPulse()
                            notifyWidgetsImmediate(pkg)
                        } else {
                            notifyWidgetsImmediate(pkg)
                        }
                    } catch (_: Throwable) {
                        synchronized(playerLock) {
                            if (activePlayer === player) activeStopReason = "error"
                        }
                        stopPlaybackAndSelf()
                    }
                }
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
            if (startMs > 0) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    mp.seekTo(startMs.toLong(), MediaPlayer.SEEK_CLOSEST)
                } else {
                    mp.seekTo(startMs)
                }
            }
            mp.start()
            if (useMediaStream) {
                applySpeedSafe(mp, activeSpeed)
            }
            synchronized(playerLock) {
                mediaPlayer = mp
                activePlayer = mp
                activeSoundPath = soundPath
                activePreparing = false
                activePaused = false
                activeStartMs = startMs
                activeStopReason = "none"
                activeTrackSeq += 1
            }
            if (useMediaStream) {
                startWidgetProgressPulse()
                notifyWidgetsImmediate(currentPackageId)
            }
        } catch (_: Throwable) {
            synchronized(playerLock) {
                activeStopReason = "error"
            }
            stopPlaybackAndSelf()
        }
    }

    private fun acquireWakeLock(longSession: Boolean = false) {
        releaseWakeLock()
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            wakeLock = pm?.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "QudsPlayer:AlarmAudioWake"
            )?.apply {
                val capMs = if (longSession) 60 * 60 * 1000L else 5 * 60 * 1000L
                acquire(capMs)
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
        synchronized(playerLock) {
            try {
                mediaPlayer?.let {
                    if (it.isPlaying) it.stop()
                    it.reset()
                    it.release()
                }
            } catch (_: Throwable) {}
            if (activePlayer === mediaPlayer) {
                activePlayer = null
                activeSoundPath = ""
                activePreparing = false
                activePaused = false
                activeStartMs = 0
            }
            mediaPlayer = null
        }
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
        cancelPendingGraceStop()
        stopWidgetProgressPulse()
        val pkgToSync = currentPackageId
        isForegroundActive = false
        releasePlayer()
        releaseWakeLock()
        postFollowUpIfConfigured()
        if (pkgToSync.isNotBlank() && currentTrackIsMedia) {
            notifyWidgetsImmediate(pkgToSync)
        }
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
        cancelPendingGraceStop()
        stopWidgetProgressPulse()
        isForegroundActive = false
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

    private fun ensureMediaChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(MEDIA_CHANNEL_ID) != null) return
        val ch = NotificationChannel(
            MEDIA_CHANNEL_ID,
            "Quds Media Playback",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Quiet ongoing media playback controls for Quds .qapp packages"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(ch)
    }

    private fun buildNotification(
        title: String,
        body: String,
        stopLabel: String,
        isMedia: Boolean = false
    ): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val openPi = PendingIntent.getActivity(this, 94211, openIntent, piFlags)

        val stopIntent = Intent(this, QudsAlarmAudioService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPi = PendingIntent.getService(this, 94212, stopIntent, piFlags)

        val channelId = if (isMedia) MEDIA_CHANNEL_ID else CHANNEL_ID
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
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
            .setOnlyAlertOnce(true)
            .setCategory(if (isMedia) Notification.CATEGORY_SERVICE else Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(!isMedia)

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
