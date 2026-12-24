package dev.quds.quds_player

import java.io.ByteArrayOutputStream
import java.io.File
import java.math.BigInteger
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.charset.StandardCharsets
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.Signature
import java.security.cert.CertificateFactory
import java.security.spec.PKCS8EncodedKeySpec

/**
 * Pure-JVM / pure-Kotlin APK Signature Scheme v2 signer (RSASSA-PKCS1-v1_5 + SHA-256)
 * with self-signed X.509 v3 DER certificate generation and persistent local key storage.
 *
 * Works 100% offline on Android API 24–36 (v2 is natively supported on API 24+ and
 * mandatory on API 30+ / targetSdk 30+) and passes Google's official `apksigner verify`.
 */
object QudsApkSigner {
    private const val APK_SIG_BLOCK_V2_ID = 0x7109871a
    private const val SIG_ALG_RSA_PKCS1_V1_5_SHA256 = 0x0103
    private const val CHUNK_SIZE_BYTES = 1024 * 1024 // 1 MiB
    private val APK_SIG_BLOCK_MAGIC = "APK Sig Block 42".toByteArray(StandardCharsets.US_ASCII)

    data class SigningIdentity(
        val privateKey: PrivateKey,
        val certDer: ByteArray,
    )

    fun loadOrCreateIdentity(storageFile: File): SigningIdentity {
        if (storageFile.exists() && storageFile.length() > 64) {
            try {
                val raw = storageFile.readBytes()
                val bb = ByteBuffer.wrap(raw).order(ByteOrder.BIG_ENDIAN)
                val magic = bb.int
                if (magic == 0x514B5331) { // QKS1
                    val keyLen = bb.int
                    val certLen = bb.int
                    if (keyLen > 0 && certLen > 0 && 12 + keyLen + certLen == raw.size) {
                        val keyBytes = ByteArray(keyLen)
                        val certBytes = ByteArray(certLen)
                        bb.get(keyBytes)
                        bb.get(certBytes)
                        val priv = KeyFactory.getInstance("RSA")
                            .generatePrivate(PKCS8EncodedKeySpec(keyBytes))
                        // Validate DER certificate parses cleanly
                        CertificateFactory.getInstance("X.509")
                            .generateCertificate(certBytes.inputStream())
                        return SigningIdentity(priv, certBytes)
                    }
                }
            } catch (_: Throwable) {
                // Corrupt key file — regenerate cleanly below
            }
        }
        val created = generateIdentity()
        try {
            storageFile.parentFile?.mkdirs()
            val keyBytes = created.privateKey.encoded
            val certBytes = created.certDer
            val out = ByteBuffer.allocate(12 + keyBytes.size + certBytes.size)
                .order(ByteOrder.BIG_ENDIAN)
            out.putInt(0x514B5331)
            out.putInt(keyBytes.size)
            out.putInt(certBytes.size)
            out.put(keyBytes)
            out.put(certBytes)
            storageFile.writeBytes(out.array())
        } catch (_: Throwable) {
            // Non-fatal; in-memory identity still signs cleanly
        }
        return created
    }

    fun generateIdentity(): SigningIdentity {
        val kpg = KeyPairGenerator.getInstance("RSA")
        kpg.initialize(2048, SecureRandom())
        val kp = kpg.generateKeyPair()
        val certDer = buildSelfSignedX509V3Cert(kp.private, kp.public.encoded)
        // Sanity check via standard X.509 parser
        CertificateFactory.getInstance("X.509").generateCertificate(certDer.inputStream())
        return SigningIdentity(kp.private, certDer)
    }

    /**
     * Signs an aligned unsigned APK [apkBytes] using APK Signature Scheme v2.
     */
    fun signApkV2(apkBytes: ByteArray, identity: SigningIdentity): ByteArray {
        val eocdOffset = findEocdOffset(apkBytes)
        val eocdBuf = ByteBuffer.wrap(apkBytes, eocdOffset, apkBytes.size - eocdOffset)
            .slice()
            .order(ByteOrder.LITTLE_ENDIAN)
        val cdSize = eocdBuf.getInt(12).toLong() and 0xFFFFFFFFL
        val cdOffset = eocdBuf.getInt(16).toLong() and 0xFFFFFFFFL
        require(cdOffset >= 0 && cdOffset + cdSize == eocdOffset.toLong()) {
            "Invalid ZIP structure: cdOffset=$cdOffset cdSize=$cdSize eocdOffset=$eocdOffset"
        }

        val cdOffInt = cdOffset.toInt()
        val eocdCopy = apkBytes.copyOfRange(eocdOffset, apkBytes.size)
        // Per APK Signature Scheme v2 spec, the EOCD digest uses the offset of the APK Signing Block,
        // which equals the original cdOffset before insertion.
        ByteBuffer.wrap(eocdCopy).order(ByteOrder.LITTLE_ENDIAN).putInt(16, cdOffInt)

        val contentDigest = computeV2ContentDigest(
            apkBytes = apkBytes,
            cdOffset = cdOffInt,
            eocdOffset = eocdOffset,
            eocdForDigest = eocdCopy,
        )

        val signedData = buildSignedData(contentDigest, identity.certDer)
        val sig = Signature.getInstance("SHA256withRSA")
        sig.initSign(identity.privateKey)
        sig.update(signedData)
        val signatureBytes = sig.sign()

        val pubKeySpki = extractSpkiFromCert(identity.certDer)
        val signerBytes = buildSignerBlock(signedData, signatureBytes, pubKeySpki)
        val v2SchemeValue = lengthPrefixed(lengthPrefixed(signerBytes))
        val signingBlock = buildApkSigningBlock(v2SchemeValue)

        // Assemble final signed APK: [ZIP entries] + [APK Signing Block] + [Central Directory] + [Updated EOCD]
        val finalEocd = apkBytes.copyOfRange(eocdOffset, apkBytes.size)
        val newCdOffset = cdOffInt + signingBlock.size
        ByteBuffer.wrap(finalEocd).order(ByteOrder.LITTLE_ENDIAN).putInt(16, newCdOffset)

        val out = ByteArrayOutputStream(apkBytes.size + signingBlock.size)
        out.write(apkBytes, 0, cdOffInt)
        out.write(signingBlock)
        out.write(apkBytes, cdOffInt, eocdOffset - cdOffInt)
        out.write(finalEocd)
        return out.toByteArray()
    }

    private fun findEocdOffset(zip: ByteArray): Int {
        val minOff = maxOf(0, zip.size - 65557)
        for (i in zip.size - 22 downTo minOff) {
            if (zip[i] == 0x50.toByte() &&
                zip[i + 1] == 0x4B.toByte() &&
                zip[i + 2] == 0x05.toByte() &&
                zip[i + 3] == 0x06.toByte()
            ) {
                val commentLen = ((zip[i + 20].toInt() and 0xFF) or ((zip[i + 21].toInt() and 0xFF) shl 8))
                if (i + 22 + commentLen == zip.size) {
                    return i
                }
            }
        }
        throw IllegalArgumentException("ZIP End of Central Directory record not found")
    }

    private fun computeV2ContentDigest(
        apkBytes: ByteArray,
        cdOffset: Int,
        eocdOffset: Int,
        eocdForDigest: ByteArray,
    ): ByteArray {
        val chunkDigests = ArrayList<ByteArray>()
        fun digestSection(buf: ByteArray, start: Int, length: Int) {
            var pos = start
            val end = start + length
            while (pos < end) {
                val chunkLen = minOf(CHUNK_SIZE_BYTES, end - pos)
                val md = MessageDigest.getInstance("SHA-256")
                md.update(0xa5.toByte())
                md.update(int32Le(chunkLen))
                md.update(buf, pos, chunkLen)
                chunkDigests.add(md.digest())
                pos += chunkLen
            }
        }

        digestSection(apkBytes, 0, cdOffset)
        digestSection(apkBytes, cdOffset, eocdOffset - cdOffset)
        digestSection(eocdForDigest, 0, eocdForDigest.size)

        val topMd = MessageDigest.getInstance("SHA-256")
        topMd.update(0x5a.toByte())
        topMd.update(int32Le(chunkDigests.size))
        for (d in chunkDigests) {
            topMd.update(d)
        }
        return topMd.digest()
    }

    private fun buildSignedData(contentDigest: ByteArray, certDer: ByteArray): ByteArray {
        // digest entry: uint32(algId) + lengthPrefixed(digest)
        val digestEntry = ByteArrayOutputStream().apply {
            write(int32Le(SIG_ALG_RSA_PKCS1_V1_5_SHA256))
            write(lengthPrefixed(contentDigest))
        }.toByteArray()
        val digestsSeq = lengthPrefixed(lengthPrefixed(digestEntry))
        val certsSeq = lengthPrefixed(lengthPrefixed(certDer))
        val additionalAttrsSeq = int32Le(0)

        return ByteArrayOutputStream().apply {
            write(digestsSeq)
            write(certsSeq)
            write(additionalAttrsSeq)
        }.toByteArray()
    }

    private fun buildSignerBlock(
        signedData: ByteArray,
        signatureBytes: ByteArray,
        pubKeySpki: ByteArray,
    ): ByteArray {
        val sigEntry = ByteArrayOutputStream().apply {
            write(int32Le(SIG_ALG_RSA_PKCS1_V1_5_SHA256))
            write(lengthPrefixed(signatureBytes))
        }.toByteArray()
        val sigsSeq = lengthPrefixed(lengthPrefixed(sigEntry))

        return ByteArrayOutputStream().apply {
            write(lengthPrefixed(signedData))
            write(sigsSeq)
            write(lengthPrefixed(pubKeySpki))
        }.toByteArray()
    }

    private fun buildApkSigningBlock(v2SchemeValue: ByteArray): ByteArray {
        // Pair: uint64(4 + value.size) + uint32(ID) + value
        val pairLen = 4L + v2SchemeValue.size.toLong()
        val pairBytes = ByteArrayOutputStream().apply {
            write(int64Le(pairLen))
            write(int32Le(APK_SIG_BLOCK_V2_ID))
            write(v2SchemeValue)
        }.toByteArray()

        // Size of block excludes the initial uint64 size field, includes pairs + trailing uint64 + 16-byte magic
        val sizeOfBlock = pairBytes.size.toLong() + 8L + 16L
        return ByteArrayOutputStream().apply {
            write(int64Le(sizeOfBlock))
            write(pairBytes)
            write(int64Le(sizeOfBlock))
            write(APK_SIG_BLOCK_MAGIC)
        }.toByteArray()
    }

    private fun extractSpkiFromCert(certDer: ByteArray): ByteArray {
        val cert = CertificateFactory.getInstance("X.509")
            .generateCertificate(certDer.inputStream())
        return cert.publicKey.encoded
    }

    private fun lengthPrefixed(data: ByteArray): ByteArray {
        val out = ByteArray(4 + data.size)
        ByteBuffer.wrap(out, 0, 4).order(ByteOrder.LITTLE_ENDIAN).putInt(data.size)
        System.arraycopy(data, 0, out, 4, data.size)
        return out
    }

    private fun int32Le(v: Int): ByteArray =
        ByteBuffer.allocate(4).order(ByteOrder.LITTLE_ENDIAN).putInt(v).array()

    private fun int64Le(v: Long): ByteArray =
        ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN).putLong(v).array()

    // ----- Minimal RFC 5280 Self-Signed X.509 v3 DER Certificate Builder -----

    private fun buildSelfSignedX509V3Cert(privateKey: PrivateKey, publicKeySpki: ByteArray): ByteArray {
        val version = derExplicitTag(0, derInteger(BigInteger.valueOf(2))) // v3
        val serialBytes = ByteArray(8).also { SecureRandom().nextBytes(it); it[0] = (it[0].toInt() and 0x7F).toByte() }
        val serial = derInteger(BigInteger(1, serialBytes).max(BigInteger.ONE))
        // sha256WithRSAEncryption: OID 1.2.840.113549.1.1.11 + NULL
        val sha256RsaAlgId = derSequence(
            derOid(byteArrayOf(0x2A, 0x86.toByte(), 0x48, 0x86.toByte(), 0xF7.toByte(), 0x0D, 0x01, 0x01, 0x0B)),
            byteArrayOf(0x05, 0x00),
        )
        val dn = buildDistinguishedName("Quds Player Local Signer", "Quds Runtime")
        val validity = derSequence(
            derTag(0x17, "250101000000Z".toByteArray(StandardCharsets.US_ASCII)), // UTCTime 2025-01-01
            derTag(0x18, "20550101000000Z".toByteArray(StandardCharsets.US_ASCII)), // GeneralizedTime 2055-01-01
        )

        val tbs = derSequence(
            version,
            serial,
            sha256RsaAlgId,
            dn,
            validity,
            dn,
            publicKeySpki,
        )

        val sig = Signature.getInstance("SHA256withRSA")
        sig.initSign(privateKey)
        sig.update(tbs)
        val sigBytes = sig.sign()

        val sigBitString = ByteArray(1 + sigBytes.size)
        sigBitString[0] = 0x00
        System.arraycopy(sigBytes, 0, sigBitString, 1, sigBytes.size)

        return derSequence(
            tbs,
            sha256RsaAlgId,
            derTag(0x03, sigBitString),
        )
    }

    private fun buildDistinguishedName(cn: String, org: String): ByteArray {
        // CN = 2.5.4.3 (0x55 0x04 0x03), O = 2.5.4.10 (0x55 0x04 0x0A)
        val cnAttr = derSet(
            derSequence(
                derOid(byteArrayOf(0x55, 0x04, 0x03)),
                derTag(0x0C, cn.toByteArray(StandardCharsets.UTF_8)),
            )
        )
        val oAttr = derSet(
            derSequence(
                derOid(byteArrayOf(0x55, 0x04, 0x0A)),
                derTag(0x0C, org.toByteArray(StandardCharsets.UTF_8)),
            )
        )
        return derSequence(oAttr, cnAttr)
    }

    private fun derSequence(vararg parts: ByteArray): ByteArray = derTag(0x30, concat(*parts))
    private fun derSet(vararg parts: ByteArray): ByteArray = derTag(0x31, concat(*parts))
    private fun derOid(encodedOidBody: ByteArray): ByteArray = derTag(0x06, encodedOidBody)
    private fun derInteger(v: BigInteger): ByteArray = derTag(0x02, v.toByteArray())
    private fun derExplicitTag(tagNum: Int, inner: ByteArray): ByteArray = derTag(0xA0 or tagNum, inner)

    private fun derTag(tag: Int, body: ByteArray): ByteArray {
        val lenBytes = derLength(body.size)
        val out = ByteArray(1 + lenBytes.size + body.size)
        out[0] = tag.toByte()
        System.arraycopy(lenBytes, 0, out, 1, lenBytes.size)
        System.arraycopy(body, 0, out, 1 + lenBytes.size, body.size)
        return out
    }

    private fun derLength(len: Int): ByteArray {
        if (len < 0x80) return byteArrayOf(len.toByte())
        if (len <= 0xFF) return byteArrayOf(0x81.toByte(), len.toByte())
        if (len <= 0xFFFF) return byteArrayOf(0x82.toByte(), (len shr 8).toByte(), len.toByte())
        return byteArrayOf(
            0x83.toByte(),
            (len shr 16).toByte(),
            (len shr 8).toByte(),
            len.toByte(),
        )
    }

    private fun concat(vararg parts: ByteArray): ByteArray {
        val total = parts.sumOf { it.size }
        val out = ByteArray(total)
        var pos = 0
        for (p in parts) {
            System.arraycopy(p, 0, out, pos, p.size)
            pos += p.size
        }
        return out
    }
}
