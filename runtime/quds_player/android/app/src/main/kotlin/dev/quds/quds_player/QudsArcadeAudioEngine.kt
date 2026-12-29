package dev.quds.quds_player

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.SoundPool
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.pow
import kotlin.math.sin
import kotlin.random.Random

/**
 * Low-latency procedural 16-bit PCM arcade audio engine for Quds Player.
 * Pre-synthesizes original SFX presets into SoundPool (zero external assets)
 * and provides an optional mellow ambient synth background music loop.
 */
class QudsArcadeAudioEngine(private val context: Context) {
    private val soundPool: SoundPool
    private val loadedIds = mutableMapOf<String, Int>()
    private var bgmPlayer: MediaPlayer? = null
    private var bgmFile: File? = null
    private var initialized = false

    init {
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        soundPool = SoundPool.Builder()
            .setMaxStreams(10)
            .setAudioAttributes(attrs)
            .build()
    }

    @Synchronized
    private fun ensureInitialized() {
        if (initialized) return
        initialized = true
        val dir = File(context.cacheDir, "quds_arcade_sfx").apply { mkdirs() }
        val presets = listOf(
            "brick",
            "steel",
            "paddle",
            "laser",
            "teleport",
            "explosion",
            "powerup",
            "win",
            "gameover"
        )
        for (name in presets) {
            val f = File(dir, "$name.wav")
            if (!f.exists() || f.length() < 64L) {
                FileOutputStream(f).use { it.write(synthesizePresetWav(name)) }
            }
            val sid = soundPool.load(f.absolutePath, 1)
            loadedIds[name] = sid
        }
        val bgm = File(dir, "ambient_bgm.wav")
        if (!bgm.exists() || bgm.length() < 1024L) {
            FileOutputStream(bgm).use { it.write(synthesizeAmbientBgmWav()) }
        }
        bgmFile = bgm
    }

    fun playSfx(name: String, volume: Float = 0.6f, pitch: Float = 1.0f) {
        ensureInitialized()
        val key = name.lowercase()
        val sid = loadedIds[key] ?: loadedIds["brick"] ?: return
        val vol = volume.coerceIn(0.0f, 1.0f)
        val rate = pitch.coerceIn(0.5f, 2.0f)
        soundPool.play(sid, vol, vol, 1, 0, rate)
    }

    @Synchronized
    fun setBgm(enabled: Boolean) {
        if (!enabled) {
            try {
                bgmPlayer?.stop()
                bgmPlayer?.release()
            } catch (_: Throwable) {
            }
            bgmPlayer = null
            return
        }
        ensureInitialized()
        val file = bgmFile ?: return
        if (bgmPlayer != null) return
        try {
            val mp = MediaPlayer()
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            mp.setDataSource(file.absolutePath)
            mp.isLooping = true
            mp.setVolume(0.24f, 0.24f)
            mp.prepare()
            mp.start()
            bgmPlayer = mp
        } catch (_: Throwable) {
            bgmPlayer = null
        }
    }

    fun release() {
        setBgm(false)
        try {
            soundPool.release()
        } catch (_: Throwable) {
        }
    }

    private fun synthesizePresetWav(name: String): ByteArray {
        val sr = 22050
        val durMs = when (name) {
            "brick" -> 58
            "steel" -> 68
            "paddle" -> 76
            "laser" -> 92
            "teleport" -> 140
            "explosion" -> 230
            "powerup" -> 240
            "win" -> 420
            "gameover" -> 380
            else -> 70
        }
        val samples = (sr * durMs) / 1000
        val pcm = ShortArray(samples)
        val rng = Random(name.hashCode())

        for (i in 0 until samples) {
            val t = i.toDouble() / sr
            val frac = i.toDouble() / samples
            val env = (1.0 - frac).pow(1.6)
            val s = when (name) {
                "brick" -> {
                    val f = 520.0 + 180.0 * (1.0 - frac)
                    sin(2.0 * PI * f * t) * 0.75 + sin(4.0 * PI * f * t) * 0.25
                }
                "steel" -> {
                    (sin(2.0 * PI * 1120.0 * t) * 0.55 + sin(2.0 * PI * 1690.0 * t) * 0.45) *
                        exp(-frac * 4.5)
                }
                "paddle" -> sin(2.0 * PI * (280.0 + 140.0 * frac) * t)
                "laser" -> {
                    val f = 1280.0 - 940.0 * frac
                    ((2.0 * PI * f * t) % (2.0 * PI)) / PI - 1.0
                }
                "teleport" -> sin(2.0 * PI * (420.0 + 620.0 * sin(frac * PI)) * t)
                "explosion" -> {
                    val noise = rng.nextDouble() * 2.0 - 1.0
                    val bass = sin(2.0 * PI * (95.0 - 55.0 * frac) * t)
                    (noise * 0.65 + bass * 0.60) * exp(-frac * 3.0)
                }
                "powerup" -> {
                    val notes = doubleArrayOf(523.25, 659.25, 783.99, 1046.5)
                    val hz = notes[(frac * notes.size).toInt().coerceIn(0, notes.lastIndex)]
                    sin(2.0 * PI * hz * t)
                }
                "win" -> {
                    val notes = doubleArrayOf(523.25, 659.25, 783.99, 1046.5, 1318.5)
                    val hz = notes[(frac * notes.size).toInt().coerceIn(0, notes.lastIndex)]
                    sin(2.0 * PI * hz * t) * 0.8 + sin(4.0 * PI * hz * t) * 0.2
                }
                "gameover" -> {
                    val notes = doubleArrayOf(392.0, 349.23, 311.13, 261.63)
                    val hz = notes[(frac * notes.size).toInt().coerceIn(0, notes.lastIndex)]
                    sin(2.0 * PI * hz * t)
                }
                else -> sin(2.0 * PI * 440.0 * t)
            }
            pcm[i] = (s * env * 28000.0).toInt().coerceIn(-32767, 32767).toShort()
        }
        return wrapPcmWav(pcm, sr)
    }

    private fun synthesizeAmbientBgmWav(): ByteArray {
        val sr = 22050
        val durSec = 6.0
        val samples = (sr * durSec).toInt()
        val pcm = ShortArray(samples)
        // Warm minimalist synth arpeggio (C minor / Eb major arcade chill loop)
        val arp = doubleArrayOf(
            261.63, 311.13, 392.00, 523.25,
            233.08, 311.13, 392.00, 466.16,
            207.65, 261.63, 311.13, 392.00,
            196.00, 246.94, 293.66, 392.00
        )
        val stepSamples = samples / arp.size
        for (i in 0 until samples) {
            val t = i.toDouble() / sr
            val stepIdx = (i / stepSamples).coerceIn(0, arp.lastIndex)
            val localFrac = (i % stepSamples).toDouble() / stepSamples
            val noteEnv = sin(localFrac * PI).pow(0.75)
            val hz = arp[stepIdx]
            val pad = sin(2.0 * PI * (hz * 0.5) * t) * 0.45
            val lead = sin(2.0 * PI * hz * t) * 0.55 * noteEnv
            pcm[i] = ((pad + lead) * 11000.0).toInt().coerceIn(-32767, 32767).toShort()
        }
        return wrapPcmWav(pcm, sr)
    }

    private fun wrapPcmWav(pcm: ShortArray, sampleRate: Int): ByteArray {
        val dataLen = pcm.size * 2
        val buf = ByteBuffer.allocate(44 + dataLen).order(ByteOrder.LITTLE_ENDIAN)
        buf.put("RIFF".toByteArray(Charsets.US_ASCII))
        buf.putInt(36 + dataLen)
        buf.put("WAVE".toByteArray(Charsets.US_ASCII))
        buf.put("fmt ".toByteArray(Charsets.US_ASCII))
        buf.putInt(16)
        buf.putShort(1)
        buf.putShort(1)
        buf.putInt(sampleRate)
        buf.putInt(sampleRate * 2)
        buf.putShort(2)
        buf.putShort(16)
        buf.put("data".toByteArray(Charsets.US_ASCII))
        buf.putInt(dataLen)
        for (s in pcm) buf.putShort(s)
        return buf.array()
    }
}
