package dev.quds.quds_player

import android.app.ActivityManager
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import java.io.File
import java.io.RandomAccessFile

/**
 * Dedicated multi-task host Activity launched by standalone WebAPK-style .qapp shell apps.
 *
 * Uses `android:documentLaunchMode="intoExisting"` so each standalone .qapp gets its own
 * independent task in Android Recent Apps with the .qapp's own title and embedded icon,
 * completely separated from the Quds Player launcher home task.
 */
class StandaloneHostActivity : MainActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyStandaloneTaskDescription(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        applyStandaloneTaskDescription(intent)
    }

    override fun getInitialRoute(): String {
        val pkgId = intent?.getStringExtra("standalone_pkg_id")?.trim().orEmpty()
        val qappPath = intent?.getStringExtra("standalone_qapp_path")?.trim().orEmpty()
        val label = intent?.getStringExtra("standalone_label")?.trim().orEmpty()
        if (pkgId.isEmpty() && qappPath.isEmpty()) {
            return super.getInitialRoute() ?: "/"
        }
        return "/standalone?pkg=${Uri.encode(pkgId)}&path=${Uri.encode(qappPath)}&label=${Uri.encode(label)}"
    }

    private fun applyStandaloneTaskDescription(src: Intent?) {
        if (src == null) return
        val label = src.getStringExtra("standalone_label")?.trim().orEmpty()
        val qappPath = src.getStringExtra("standalone_qapp_path")?.trim().orEmpty()
        val iconBmp = extractEmbeddedQappIcon(qappPath)
        val effLabel = if (label.isNotEmpty()) label else "Quds App"
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                @Suppress("DEPRECATION")
                setTaskDescription(ActivityManager.TaskDescription(effLabel, iconBmp))
            } else {
                @Suppress("DEPRECATION")
                setTaskDescription(ActivityManager.TaskDescription(effLabel, iconBmp))
            }
        } catch (_: Throwable) {
            // Non-fatal on older OEM skins
        }
    }

    private fun extractEmbeddedQappIcon(qappPath: String): Bitmap? {
        if (qappPath.isEmpty()) return null
        val file = File(qappPath)
        if (!file.exists() || file.length() < 46L) return null
        return try {
            RandomAccessFile(file, "r").use { raf ->
                val header = ByteArray(46)
                raf.readFully(header)
                // Verify QAPP\x01 magic
                if (header[0] != 0x51.toByte() ||
                    header[1] != 0x41.toByte() ||
                    header[2] != 0x50.toByte() ||
                    header[3] != 0x50.toByte() ||
                    header[4] != 0x01.toByte()
                ) {
                    return null
                }
                val flags = header[5].toInt() and 0xFF
                if ((flags and 0x04) == 0) return null
                val iconLen =
                    ((header[38].toInt() and 0xFF) shl 24) or
                        ((header[39].toInt() and 0xFF) shl 16) or
                        ((header[40].toInt() and 0xFF) shl 8) or
                        (header[41].toInt() and 0xFF)
                if (iconLen <= 0 || 46L + iconLen > file.length()) return null
                val png = ByteArray(iconLen)
                raf.readFully(png)
                BitmapFactory.decodeByteArray(png, 0, png.size)
            }
        } catch (_: Throwable) {
            null
        }
    }
}
