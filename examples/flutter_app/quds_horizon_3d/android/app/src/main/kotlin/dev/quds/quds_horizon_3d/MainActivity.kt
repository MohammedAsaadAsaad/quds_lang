package dev.quds.quds_horizon_3d

import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.SoundPool
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var soundPool: SoundPool? = null
    private val soundIds = mutableMapOf<String, Int>()
    private var bgmPlayer: MediaPlayer? = null
    private var bgmWanted = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initAudio()

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "quds.horizon/native"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStorageDir" -> {
                    val dir = File(filesDir, "quds_horizon_codepush")
                    if (!dir.exists()) dir.mkdirs()
                    result.success(dir.absolutePath)
                }
                "playSfx" -> {
                    val name = call.argument<String>("name") ?: ""
                    val vol = (call.argument<Double>("volume") ?: 0.95).toFloat().coerceIn(0f, 1f)
                    val id = soundIds[name]
                    if (id != null) {
                        soundPool?.play(id, vol, vol, 1, 0, 1.0f)
                    }
                    result.success(null)
                }
                "setBgm" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    bgmWanted = enabled
                    if (enabled) {
                        startBgm()
                    } else {
                        try {
                            if (bgmPlayer?.isPlaying == true) bgmPlayer?.pause()
                        } catch (_: Exception) {}
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun initAudio() {
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        soundPool = SoundPool.Builder()
            .setMaxStreams(8)
            .setAudioAttributes(attrs)
            .build()

        val names = listOf("launch", "ring", "turbo", "laser", "boom", "hit", "codepush", "reward")
        for (n in names) {
            try {
                val afd = assets.openFd("flutter_assets/assets/sfx/sfx_$n.wav")
                val id = soundPool?.load(afd, 1) ?: 0
                if (id != 0) soundIds[n] = id
                afd.close()
            } catch (_: Exception) {}
        }
    }

    private fun startBgm() {
        try {
            if (bgmPlayer == null) {
                val afd = assets.openFd("flutter_assets/assets/sfx/sfx_bgm.wav")
                bgmPlayer = MediaPlayer().apply {
                    setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_GAME)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build()
                    )
                    setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                    isLooping = true
                    setVolume(0.28f, 0.28f)
                    prepare()
                }
                afd.close()
            }
            if (bgmPlayer?.isPlaying != true) {
                bgmPlayer?.start()
            }
        } catch (_: Exception) {}
    }

    override fun onPause() {
        super.onPause()
        try {
            if (bgmPlayer?.isPlaying == true) bgmPlayer?.pause()
        } catch (_: Exception) {}
    }

    override fun onResume() {
        super.onResume()
        if (bgmWanted) {
            startBgm()
        }
    }

    override fun onDestroy() {
        try {
            bgmPlayer?.release()
            bgmPlayer = null
            soundPool?.release()
            soundPool = null
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
