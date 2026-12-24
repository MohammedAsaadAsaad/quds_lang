package dev.quds.quds_player

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.charset.StandardCharsets
import java.util.zip.CRC32
import java.util.zip.Deflater
import java.util.zip.ZipInputStream

/**
 * Pure-JVM / pure-Kotlin on-device WebAPK-style standalone shell APK minter for Quds .qapp packages.
 *
 * Takes the pre-compiled ~5 KB `quds_webapk_shell.apk` template and produces a unique,
 * installable, 4-byte-aligned, APK-Signature-Scheme-v2-signed Android APK with:
 *   - Unique Android package name (`dev.quds.qapp.<sanitized_id>`)
 *   - Real Arabic/English application & launcher label
 *   - Custom Adaptive Icon (foreground + background PNGs) & legacy launcher icon
 *   - SemVer-derived monotonic `android:versionCode` and `android:versionName`
 *   - Embedded `.qapp` package ID and path metadata for `LaunchActivity`
 */
object QudsWebApkMinter {
    private const val PLACEHOLDER_PKG = "dev.quds.qapp.placeholder"
    private const val PLACEHOLDER_LABEL = "QUDS_APP_LABEL_PLACEHOLDER"
    private const val PLACEHOLDER_PKG_ID = "QUDS_PKG_ID_PLACEHOLDER"
    private const val PLACEHOLDER_QAPP_PATH = "QUDS_QAPP_PATH_PLACEHOLDER"
    private const val PLACEHOLDER_VERSION = "QUDS_VER_PLACEHOLDER"

    private const val RES_STRING_POOL_TYPE = 0x0001
    private const val RES_TABLE_TYPE = 0x0002
    private const val RES_XML_TYPE = 0x0003
    private const val RES_XML_START_ELEMENT_TYPE = 0x0102
    private const val RES_TABLE_PACKAGE_TYPE = 0x0200
    private const val UTF8_FLAG = 1 shl 8

    private const val ATTR_RES_ID_VERSION_CODE = 0x0101021b

    data class MintedApkResult(
        val androidPackage: String,
        val versionCode: Int,
        val apkBytes: ByteArray,
    )

    private data class ZipEntryData(
        val name: String,
        val bytes: ByteArray,
        val storeUncompressed: Boolean,
        val alignBytes: Int,
    )

    /**
     * Converts any Quds `.qapp` ID into a guaranteed-valid Android package name under `dev.quds.qapp.*`.
     */
    fun sanitizeAndroidPackageName(qappId: String): String {
        val rawSegments = qappId.trim().lowercase()
            .replace('-', '_')
            .split('.')
            .filter { it.isNotBlank() }
        val cleanSegments = ArrayList<String>()
        for (seg in rawSegments) {
            val sb = StringBuilder()
            for (ch in seg) {
                if ((ch in 'a'..'z') || (ch in '0'..'9') || ch == '_') {
                    sb.append(ch)
                } else {
                    sb.append('_')
                }
            }
            var s = sb.toString().trim('_')
            if (s.isEmpty()) s = "app"
            if (s[0] !in 'a'..'z') s = "q_$s"
            cleanSegments.add(s)
        }
        var suffix = if (cleanSegments.isEmpty()) "app" else cleanSegments.joinToString("_")
        if (suffix.length > 60) {
            suffix = suffix.substring(0, 60).trimEnd('_')
        }
        if (suffix.isEmpty() || suffix[0] !in 'a'..'z') {
            suffix = "q_$suffix"
        }
        return "dev.quds.qapp.$suffix"
    }

    /**
     * Converts a SemVer string (e.g. `5.5.0`) into a positive Android `versionCode` integer.
     */
    fun versionCodeFromSemVer(versionName: String): Int {
        val nums = Regex("\\d+").findAll(versionName).mapNotNull { it.value.toIntOrNull() }.toList()
        if (nums.isEmpty()) return 1
        val major = nums.getOrElse(0) { 1 }.coerceIn(0, 999)
        val minor = nums.getOrElse(1) { 0 }.coerceIn(0, 99)
        val patch = nums.getOrElse(2) { 0 }.coerceIn(0, 99)
        val code = major * 10000 + minor * 100 + patch
        return maxOf(1, code)
    }

    fun mintSignedApk(
        templateApkBytes: ByteArray,
        packageId: String,
        appLabel: String,
        versionName: String,
        qappPath: String,
        legacyIconPng: ByteArray?,
        adaptiveFgPng: ByteArray?,
        adaptiveBgPng: ByteArray?,
        identity: QudsApkSigner.SigningIdentity,
    ): MintedApkResult {
        val androidPkg = sanitizeAndroidPackageName(packageId)
        val cleanLabel = appLabel.trim().ifEmpty { packageId }
        val cleanVer = versionName.trim().ifEmpty { "1.0.0" }
        val verCode = versionCodeFromSemVer(cleanVer)

        val replacements = mapOf(
            PLACEHOLDER_PKG to androidPkg,
            PLACEHOLDER_LABEL to cleanLabel,
            PLACEHOLDER_PKG_ID to packageId,
            PLACEHOLDER_QAPP_PATH to qappPath,
            PLACEHOLDER_VERSION to cleanVer,
        )

        val entries = ArrayList<ZipEntryData>()
        ZipInputStream(ByteArrayInputStream(templateApkBytes)).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                if (entry.isDirectory) continue
                val origBytes = zis.readBytes()
                val name = entry.name
                val finalBytes = when (name) {
                    "AndroidManifest.xml" -> patchBinaryManifest(origBytes, replacements, verCode)
                    "resources.arsc" -> patchResourcesArscPackageName(origBytes, androidPkg)
                    "res/mipmap-xxxhdpi-v4/ic_launcher.png" ->
                        if (legacyIconPng != null && legacyIconPng.isNotEmpty()) legacyIconPng else origBytes
                    "res/mipmap-xxxhdpi-v4/ic_launcher_fg.png" ->
                        if (adaptiveFgPng != null && adaptiveFgPng.isNotEmpty()) adaptiveFgPng else origBytes
                    "res/mipmap-xxxhdpi-v4/ic_launcher_bg.png" ->
                        if (adaptiveBgPng != null && adaptiveBgPng.isNotEmpty()) adaptiveBgPng else origBytes
                    else -> origBytes
                }
                // Android 11+ (targetSdk >= 30) REQUIRES resources.arsc to be STORED and 4-byte aligned.
                val storeUncompressed = (name == "resources.arsc") || name.endsWith(".png")
                val align = if (storeUncompressed) 4 else 1
                entries.add(ZipEntryData(name, finalBytes, storeUncompressed, align))
            }
        }

        val unsignedApk = buildAlignedZip(entries)
        val signedApk = QudsApkSigner.signApkV2(unsignedApk, identity)
        return MintedApkResult(
            androidPackage = androidPkg,
            versionCode = verCode,
            apkBytes = signedApk,
        )
    }

    /**
     * Rewrites the AXML binary `RES_STRING_POOL_TYPE` chunk in [axml] using exact string
     * replacements (preserving all string indices and XML tree chunks untouched), and
     * optionally updates `<manifest android:versionCode>`'s int32 value.
     */
    fun patchBinaryManifest(
        axml: ByteArray,
        replacements: Map<String, String>,
        newVersionCode: Int? = null,
    ): ByteArray {
        val bb = ByteBuffer.wrap(axml).order(ByteOrder.LITTLE_ENDIAN)
        val docType = bb.getShort(0).toInt() and 0xFFFF
        val docHeaderSize = bb.getShort(2).toInt() and 0xFFFF
        require(docType == RES_XML_TYPE) { "Expected RES_XML_TYPE (0x0003), got 0x${docType.toString(16)}" }

        val spStart = docHeaderSize
        val spType = bb.getShort(spStart).toInt() and 0xFFFF
        val spHeaderSize = bb.getShort(spStart + 2).toInt() and 0xFFFF
        val spChunkSize = bb.getInt(spStart + 4)
        require(spType == RES_STRING_POOL_TYPE) { "Expected RES_STRING_POOL_TYPE at offset $spStart" }

        val stringCount = bb.getInt(spStart + 8)
        val styleCount = bb.getInt(spStart + 12)
        val flags = bb.getInt(spStart + 16)
        val stringsStart = bb.getInt(spStart + 20)
        val isUtf8 = (flags and UTF8_FLAG) != 0

        val strings = ArrayList<String>(stringCount)
        val offsetsBase = spStart + spHeaderSize
        val dataBase = spStart + stringsStart

        for (i in 0 until stringCount) {
            val relOff = bb.getInt(offsetsBase + i * 4)
            val s = if (isUtf8) {
                readUtf8PoolString(axml, dataBase + relOff)
            } else {
                readUtf16PoolString(axml, dataBase + relOff)
            }
            strings.add(replacements[s] ?: s)
        }

        // Preserve any trailing XML chunks verbatim
        val restBytes = axml.copyOfRange(spStart + spChunkSize, axml.size)

        // Optionally patch android:versionCode int32 value inside restBytes
        if (newVersionCode != null && newVersionCode > 0) {
            patchManifestVersionCodeInRest(restBytes, strings, newVersionCode)
        }

        // Rebuild UTF-16LE string pool (styleCount == 0 for compiled AndroidManifest.xml)
        require(styleCount == 0) { "Unexpected styled strings in AndroidManifest.xml" }
        val newPool = encodeUtf16StringPool(strings)

        val totalSize = docHeaderSize + newPool.size + restBytes.size
        val out = ByteArray(totalSize)
        System.arraycopy(axml, 0, out, 0, docHeaderSize)
        ByteBuffer.wrap(out, 0, docHeaderSize).order(ByteOrder.LITTLE_ENDIAN).putInt(4, totalSize)
        System.arraycopy(newPool, 0, out, docHeaderSize, newPool.size)
        System.arraycopy(restBytes, 0, out, docHeaderSize + newPool.size, restBytes.size)
        return out
    }

    private fun patchManifestVersionCodeInRest(
        rest: ByteArray,
        strings: List<String>,
        newVersionCode: Int,
    ) {
        val bb = ByteBuffer.wrap(rest).order(ByteOrder.LITTLE_ENDIAN)
        var pos = 0
        var resourceIds: IntArray? = null

        while (pos + 8 <= rest.size) {
            val type = bb.getShort(pos).toInt() and 0xFFFF
            val headerSize = bb.getShort(pos + 2).toInt() and 0xFFFF
            val chunkSize = bb.getInt(pos + 4)
            if (chunkSize <= 0 || pos + chunkSize > rest.size) break

            if (type == 0x0180) { // RES_XML_RESOURCE_MAP_TYPE
                val count = (chunkSize - headerSize) / 4
                resourceIds = IntArray(count) { idx -> bb.getInt(pos + headerSize + idx * 4) }
            } else if (type == RES_XML_START_ELEMENT_TYPE) {
                val elemNameIdx = bb.getInt(pos + headerSize + 4)
                val elemName = strings.getOrNull(elemNameIdx)
                if (elemName == "manifest") {
                    val attrStart = bb.getShort(pos + headerSize + 8).toInt() and 0xFFFF
                    val attrSize = bb.getShort(pos + headerSize + 10).toInt() and 0xFFFF
                    val attrCount = bb.getShort(pos + headerSize + 12).toInt() and 0xFFFF
                    val attrsBase = pos + headerSize + attrStart
                    for (i in 0 until attrCount) {
                        val attrOff = attrsBase + i * attrSize
                        val nameIdx = bb.getInt(attrOff + 4)
                        val resId = resourceIds?.getOrNull(nameIdx) ?: 0
                        val attrName = strings.getOrNull(nameIdx)
                        if (resId == ATTR_RES_ID_VERSION_CODE || attrName == "versionCode") {
                            // Res_value starts at attrOff + 12: uint16 size, uint8 res0, uint8 dataType, int32 data
                            val dataType = rest[attrOff + 15].toInt() and 0xFF
                            if (dataType == 0x10 || dataType == 0x11) { // TYPE_INT_DEC or TYPE_INT_HEX
                                bb.putInt(attrOff + 16, newVersionCode)
                                return
                            }
                        }
                    }
                }
            }
            pos += chunkSize
        }
    }

    private fun readUtf8PoolString(buf: ByteArray, startOffset: Int): String {
        var pos = startOffset
        // Skip UTF-16 character length (1 or 2 bytes)
        val firstCharLen = buf[pos++].toInt() and 0xFF
        if ((firstCharLen and 0x80) != 0) pos++
        // Read UTF-8 byte length (1 or 2 bytes)
        var byteLen = buf[pos++].toInt() and 0xFF
        if ((byteLen and 0x80) != 0) {
            val low = buf[pos++].toInt() and 0xFF
            byteLen = ((byteLen and 0x7F) shl 8) or low
        }
        return String(buf, pos, byteLen, StandardCharsets.UTF_8)
    }

    private fun readUtf16PoolString(buf: ByteArray, startOffset: Int): String {
        val bb = ByteBuffer.wrap(buf).order(ByteOrder.LITTLE_ENDIAN)
        var pos = startOffset
        var charLen = bb.getShort(pos).toInt() and 0xFFFF
        pos += 2
        if ((charLen and 0x8000) != 0) {
            val low = bb.getShort(pos).toInt() and 0xFFFF
            pos += 2
            charLen = ((charLen and 0x7FFF) shl 16) or low
        }
        return String(buf, pos, charLen * 2, StandardCharsets.UTF_16LE)
    }

    private fun encodeUtf16StringPool(strings: List<String>): ByteArray {
        val offsets = IntArray(strings.size)
        val strData = ByteArrayOutputStream()

        for (i in strings.indices) {
            offsets[i] = strData.size()
            val s = strings[i]
            val len = s.length
            if (len > 0x7FFF) {
                val hi = ((len shr 16) and 0x7FFF) or 0x8000
                val lo = len and 0xFFFF
                strData.write(hi and 0xFF)
                strData.write((hi shr 8) and 0xFF)
                strData.write(lo and 0xFF)
                strData.write((lo shr 8) and 0xFF)
            } else {
                strData.write(len and 0xFF)
                strData.write((len shr 8) and 0xFF)
            }
            val utf16 = s.toByteArray(StandardCharsets.UTF_16LE)
            strData.write(utf16)
            // Null UTF-16LE terminator
            strData.write(0)
            strData.write(0)
        }

        // Pad string data to 4-byte boundary
        while (strData.size() % 4 != 0) {
            strData.write(0)
        }

        val headerSize = 28
        val stringsStart = headerSize + strings.size * 4
        val chunkSize = stringsStart + strData.size()

        val out = ByteBuffer.allocate(chunkSize).order(ByteOrder.LITTLE_ENDIAN)
        out.putShort(RES_STRING_POOL_TYPE.toShort())
        out.putShort(headerSize.toShort())
        out.putInt(chunkSize)
        out.putInt(strings.size)
        out.putInt(0) // styleCount
        out.putInt(0) // flags (UTF-16LE, unsorted)
        out.putInt(stringsStart)
        out.putInt(0) // stylesStart
        for (off in offsets) {
            out.putInt(off)
        }
        out.put(strData.toByteArray())
        return out.array()
    }

    /**
     * Overwrites the fixed 256-byte (`char16_t[128]`) package name inside `RES_TABLE_PACKAGE_TYPE`
     * in `resources.arsc` without changing any chunk sizes or offsets.
     */
    fun patchResourcesArscPackageName(arsc: ByteArray, newPackageName: String): ByteArray {
        val out = arsc.copyOf()
        val bb = ByteBuffer.wrap(out).order(ByteOrder.LITTLE_ENDIAN)
        val tableType = bb.getShort(0).toInt() and 0xFFFF
        val tableHeaderSize = bb.getShort(2).toInt() and 0xFFFF
        require(tableType == RES_TABLE_TYPE) { "Expected RES_TABLE_TYPE in resources.arsc" }

        var pos = tableHeaderSize
        var patched = false
        while (pos + 8 <= out.size) {
            val type = bb.getShort(pos).toInt() and 0xFFFF
            val chunkSize = bb.getInt(pos + 4)
            if (chunkSize <= 0 || pos + chunkSize > out.size) break
            if (type == RES_TABLE_PACKAGE_TYPE) {
                // ResTable_package: [0..8) header, [8..12) uint32 id, [12..268) char16_t name[128]
                val nameOffset = pos + 12
                for (i in 0 until 256) {
                    out[nameOffset + i] = 0
                }
                val encoded = newPackageName.take(127).toByteArray(StandardCharsets.UTF_16LE)
                System.arraycopy(encoded, 0, out, nameOffset, encoded.size)
                patched = true
                break
            }
            pos += chunkSize
        }
        require(patched) { "RES_TABLE_PACKAGE_TYPE not found in resources.arsc" }
        return out
    }

    /**
     * Writes a deterministic, clean, 4-byte-aligned ZIP archive (with STORED uncompressed
     * `resources.arsc` aligned on a 4-byte boundary as mandated by Android 11+).
     */
    private fun buildAlignedZip(entries: List<ZipEntryData>): ByteArray {
        val out = ByteArrayOutputStream()
        val cd = ByteArrayOutputStream()

        for (e in entries) {
            val nameBytes = e.name.toByteArray(StandardCharsets.UTF_8)
            val crc = CRC32().apply { update(e.bytes) }.value
            val method: Int
            val compressed: ByteArray

            if (e.storeUncompressed) {
                method = 0 // STORED
                compressed = e.bytes
            } else {
                val def = deflateRaw(e.bytes)
                if (def.size < e.bytes.size) {
                    method = 8 // DEFLATED
                    compressed = def
                } else {
                    method = 0
                    compressed = e.bytes
                }
            }

            val localOffset = out.size()
            val headerLenNoExtra = 30 + nameBytes.size
            val extraLen = if (e.alignBytes > 1) {
                val rem = (localOffset + headerLenNoExtra) % e.alignBytes
                if (rem == 0) 0 else e.alignBytes - rem
            } else {
                0
            }

            // Local File Header
            val lfh = ByteBuffer.allocate(30 + nameBytes.size + extraLen).order(ByteOrder.LITTLE_ENDIAN)
            lfh.putInt(0x04034b50)
            lfh.putShort(20) // version needed
            lfh.putShort(0)  // flags
            lfh.putShort(method.toShort())
            lfh.putShort(0)  // mod time
            lfh.putShort(0x0021) // mod date (1980-01-01)
            lfh.putInt(crc.toInt())
            lfh.putInt(compressed.size)
            lfh.putInt(e.bytes.size)
            lfh.putShort(nameBytes.size.toShort())
            lfh.putShort(extraLen.toShort())
            lfh.put(nameBytes)
            for (p in 0 until extraLen) lfh.put(0)

            out.write(lfh.array())
            out.write(compressed)

            // Central Directory Header
            val cdh = ByteBuffer.allocate(46 + nameBytes.size).order(ByteOrder.LITTLE_ENDIAN)
            cdh.putInt(0x02014b50)
            cdh.putShort(20) // version made by
            cdh.putShort(20) // version needed
            cdh.putShort(0)  // flags
            cdh.putShort(method.toShort())
            cdh.putShort(0)
            cdh.putShort(0x0021)
            cdh.putInt(crc.toInt())
            cdh.putInt(compressed.size)
            cdh.putInt(e.bytes.size)
            cdh.putShort(nameBytes.size.toShort())
            cdh.putShort(0)  // extra len in CD
            cdh.putShort(0)  // comment len
            cdh.putShort(0)  // disk number
            cdh.putShort(0)  // internal attrs
            cdh.putInt(0)    // external attrs
            cdh.putInt(localOffset)
            cdh.put(nameBytes)
            cd.write(cdh.array())
        }

        val cdOffset = out.size()
        val cdBytes = cd.toByteArray()
        out.write(cdBytes)

        // End of Central Directory Record (22 bytes)
        val eocd = ByteBuffer.allocate(22).order(ByteOrder.LITTLE_ENDIAN)
        eocd.putInt(0x06054b50)
        eocd.putShort(0)
        eocd.putShort(0)
        eocd.putShort(entries.size.toShort())
        eocd.putShort(entries.size.toShort())
        eocd.putInt(cdBytes.size)
        eocd.putInt(cdOffset)
        eocd.putShort(0)
        out.write(eocd.array())

        return out.toByteArray()
    }

    private fun deflateRaw(input: ByteArray): ByteArray {
        val deflater = Deflater(Deflater.BEST_COMPRESSION, true)
        deflater.setInput(input)
        deflater.finish()
        val baos = ByteArrayOutputStream(input.size)
        val buf = ByteArray(4096)
        while (!deflater.finished()) {
            val n = deflater.deflate(buf)
            if (n > 0) baos.write(buf, 0, n)
        }
        deflater.end()
        return baos.toByteArray()
    }
}
