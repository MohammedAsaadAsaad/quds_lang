/// **Quds `.qpkg` Universal Signed Plugin Package Format** (100% Pure Dart).
///
/// Packages a declarative [QudsPluginManifest], a verified `.qbc` [QbcBundle]
/// (`.quds` source files + optional precompiled Tier-1 bytecode), optional
/// binary/text [assets] (templates, JSON configs, icons), and metadata into a
/// single tamper-evident binary container signed with RFC 8032 Ed25519.
///
/// Binary layout (`QPKG1`):
/// - `[0..4]`   Magic header: `Q P K G 0x01` (5 bytes)
/// - `[5]`      Flags: `bit0 = signed`, `bit1 = hasTier1Bytecode`
/// - `[6..37]`  SHA-256 of canonical payload (32 bytes)
/// - `[38..41]` `uint32` big-endian payload length `L`
/// - `[42..42+L-1]` Canonical payload:
///     - `manifestJson` (`uint32` len + UTF-8 JSON)
///     - `metadataJson` (`uint32` len + UTF-8 JSON)
///     - `createdAtIso` (`uint32` len + UTF-8)
///     - `qbcBytes`     (`uint32` len + embedded `.qbc` bundle bytes)
///     - `assets`       (`uint32` count, sorted by path: `path` + raw bytes)
/// - Optional trailer (when `bit0 == 1`):
///     - `[+0..+31]`  Ed25519 signer public key (32 bytes)
///     - `[+32..+95]` Ed25519 signature over `bytes[0 .. 42+L-1]` (64 bytes)
library;

import 'dart:convert';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import 'plugin_host.dart';
import 'qbc_format.dart';

/// Machine-readable exception thrown when decoding, verifying, or loading a
/// `.qpkg` plugin package fails.
class QpkgException implements Exception {
  const QpkgException(this.code, this.message);

  /// Machine-readable error code:
  /// - `QPKG01`: Invalid magic / unsupported format version / truncated container
  /// - `QPKG02`: Corrupt payload or SHA-256 checksum mismatch
  /// - `QPKG03`: Missing, invalid, or untrusted Ed25519 signature
  /// - `QPKG04`: Invalid manifest or missing entry point
  /// - `QPKG05`: Embedded `.qbc` bundle or bytecode verification failed
  /// - `QPKG06`: Capability grant policy violation
  final String code;
  final String message;

  @override
  String toString() => 'QpkgException($code): $message';
}

/// In-memory representation of a Quds `.qpkg` plugin package.
class QpkgPackage {
  QpkgPackage({
    required this.manifest,
    required this.bundle,
    Map<String, Uint8List> assets = const {},
    Map<String, Object?> metadata = const {},
    String? createdAtIso,
  })  : assets = Map.unmodifiable({
          for (final e in assets.entries) e.key: Uint8List.fromList(e.value),
        }),
        metadata = Map.unmodifiable(metadata),
        createdAtIso = createdAtIso ?? DateTime.now().toUtc().toIso8601String();

  /// Compiles `.quds` source [files] into a [QbcBundle] and builds a
  /// [QpkgPackage] ready for signing and distribution.
  factory QpkgPackage.build({
    required QudsPluginManifest manifest,
    required Map<String, String> files,
    Map<String, Uint8List> assets = const {},
    Map<String, Object?> metadata = const {},
    bool includeBytecode = true,
    String? createdAtIso,
  }) {
    if (!files.containsKey(manifest.entryPoint)) {
      throw QpkgException(
        'QPKG04',
        'Plugin entry point `${manifest.entryPoint}` is missing from files.',
      );
    }
    final bundle = QbcBundle.compileFromSources(
      entryPoint: manifest.entryPoint,
      files: files,
      precompileTier1: includeBytecode,
    );
    return QpkgPackage(
      manifest: manifest,
      bundle: bundle,
      assets: assets,
      metadata: metadata,
      createdAtIso: createdAtIso,
    );
  }

  final QudsPluginManifest manifest;
  final QbcBundle bundle;
  final Map<String, Uint8List> assets;
  final Map<String, Object?> metadata;
  final String createdAtIso;
}

/// Verified decode result returned by [QpkgCodec.decode].
class QpkgDecodeResult {
  const QpkgDecodeResult({
    required this.package,
    required this.payloadSha256Hex,
    required this.isSigned,
    required this.signatureVerified,
    required this.trustedSigner,
    this.signerPublicKey,
  });

  final QpkgPackage package;
  final String payloadSha256Hex;
  final bool isSigned;
  final bool signatureVerified;
  final bool trustedSigner;
  final Uint8List? signerPublicKey;

  String? get signerPublicKeyHex =>
      signerPublicKey == null ? null : QpkgCodec._toHex(signerPublicKey!);
}

/// High-level inspection metadata returned by [QpkgCodec.inspect].
class QpkgInspectInfo {
  const QpkgInspectInfo({
    required this.manifest,
    required this.totalBytes,
    required this.payloadSha256Hex,
    required this.isSigned,
    required this.signatureVerified,
    required this.trustedSigner,
    required this.sourceFileCount,
    required this.assetPaths,
    required this.hasTier1Bytecode,
    required this.bytecodeFunctionCount,
    required this.createdAtIso,
    required this.metadata,
    this.signerPublicKeyHex,
  });

  final QudsPluginManifest manifest;
  final int totalBytes;
  final String payloadSha256Hex;
  final bool isSigned;
  final bool signatureVerified;
  final bool trustedSigner;
  final String? signerPublicKeyHex;
  final int sourceFileCount;
  final List<String> assetPaths;
  final bool hasTier1Bytecode;
  final int bytecodeFunctionCount;
  final String createdAtIso;
  final Map<String, Object?> metadata;

  int get assetCount => assetPaths.length;

  Map<String, Object?> toJson() => {
        'manifest': manifest.toJson(),
        'totalBytes': totalBytes,
        'payloadSha256': payloadSha256Hex,
        'isSigned': isSigned,
        'signatureVerified': signatureVerified,
        'trustedSigner': trustedSigner,
        if (signerPublicKeyHex != null)
          'signerPublicKeyHex': signerPublicKeyHex,
        'sourceFileCount': sourceFileCount,
        'assetCount': assetCount,
        'assetPaths': assetPaths,
        'hasTier1Bytecode': hasTier1Bytecode,
        'bytecodeFunctionCount': bytecodeFunctionCount,
        'createdAtIso': createdAtIso,
        'metadata': metadata,
      };
}

/// Deterministic binary encoder, decoder, and cryptographic verifier for
/// `.qpkg` universal plugin packages.
class QpkgCodec {
  static const List<int> _magic = [0x51, 0x50, 0x4B, 0x47, 0x01]; // QPKG\x01
  static const int _headerSize = 42; // 5 magic + 1 flags + 32 sha256 + 4 len
  static const int _flagSigned = 0x01;
  static const int _flagHasBytecode = 0x02;

  /// Encodes [package] into canonical `.qpkg` bytes.
  ///
  /// When [signingSeed] (32-byte Ed25519 private seed) is supplied, appends a
  /// verifiable Ed25519 signature covering the header and full payload.
  static Uint8List encode(
    QpkgPackage package, {
    Uint8List? signingSeed,
  }) {
    if (!package.bundle.files.containsKey(package.manifest.entryPoint)) {
      throw QpkgException(
        'QPKG04',
        'Manifest entry point `${package.manifest.entryPoint}` not found in bundle.',
      );
    }

    final qbcBytes = QbcCodec.encodeBundle(package.bundle);
    final payload = _encodePayload(package, qbcBytes);
    final digest = qudsSha256Bytes(payload);

    var flags = 0;
    if (signingSeed != null) flags |= _flagSigned;
    if (package.bundle.compiledPrograms.isNotEmpty) {
      flags |= _flagHasBytecode;
    }

    final bodyLen = _headerSize + payload.length;
    final body = Uint8List(bodyLen);
    body.setRange(0, 5, _magic);
    body[5] = flags;
    body.setRange(6, 38, digest);
    _writeUint32(body, 38, payload.length);
    body.setRange(_headerSize, bodyLen, payload);

    if (signingSeed == null) {
      return body;
    }

    final pubKey = ed25519PublicKeyFromSeed(signingSeed);
    final sig = ed25519Sign(signingSeed, body);
    final out = Uint8List(bodyLen + 96);
    out.setRange(0, bodyLen, body);
    out.setRange(bodyLen, bodyLen + 32, pubKey);
    out.setRange(bodyLen + 32, bodyLen + 96, sig);
    return out;
  }

  /// Decodes and verifies a `.qpkg` binary artifact.
  ///
  /// Enforces:
  /// 1. `QPKG1` magic & length framing
  /// 2. SHA-256 payload integrity
  /// 3. Ed25519 signature authenticity & [trustedPublicKeys] trust store check
  /// 4. Embedded `.qbc` bundle decoding & [QudsBytecodeVerifier] static checks
  static QpkgDecodeResult decode(
    Uint8List bytes, {
    List<Uint8List>? trustedPublicKeys,
    bool requireSignature = false,
    bool verifyEmbeddedBytecode = true,
  }) {
    if (bytes.length < _headerSize) {
      throw const QpkgException(
        'QPKG01',
        'Truncated .qpkg header (expected at least 42 bytes).',
      );
    }
    for (var i = 0; i < 5; i++) {
      if (bytes[i] != _magic[i]) {
        throw const QpkgException(
          'QPKG01',
          'Invalid .qpkg magic header or unsupported version.',
        );
      }
    }

    final flags = bytes[5];
    final isSigned = (flags & _flagSigned) != 0;
    final expectedSha = Uint8List.sublistView(bytes, 6, 38);
    final payloadLen = _readUint32(bytes, 38);
    final bodyEnd = _headerSize + payloadLen;
    final expectedTotal = isSigned ? bodyEnd + 96 : bodyEnd;

    if (payloadLen < 0 || bytes.length != expectedTotal) {
      throw QpkgException(
        'QPKG01',
        'Invalid .qpkg length: expected $expectedTotal bytes, got ${bytes.length}.',
      );
    }

    final payload = Uint8List.sublistView(bytes, _headerSize, bodyEnd);
    final actualSha = qudsSha256Bytes(payload);
    if (!constantTimeBytesEqual(expectedSha, actualSha)) {
      throw const QpkgException(
        'QPKG02',
        'SHA-256 integrity verification failed (payload corrupted or tampered).',
      );
    }

    final mustTrustKey =
        trustedPublicKeys != null && trustedPublicKeys.isNotEmpty;
    if ((requireSignature || mustTrustKey) && !isSigned) {
      throw const QpkgException(
        'QPKG03',
        'Unsigned .qpkg package rejected by trust policy.',
      );
    }

    Uint8List? signerPubKey;
    var sigVerified = false;
    var trustedSigner = false;

    if (isSigned) {
      signerPubKey = Uint8List.fromList(
        Uint8List.sublistView(bytes, bodyEnd, bodyEnd + 32),
      );
      final sig = Uint8List.sublistView(bytes, bodyEnd + 32, bodyEnd + 96);
      final signedMessage = Uint8List.sublistView(bytes, 0, bodyEnd);
      sigVerified = ed25519Verify(signerPubKey, signedMessage, sig);
      if (!sigVerified) {
        throw const QpkgException(
          'QPKG03',
          'Ed25519 signature verification failed.',
        );
      }
      if (mustTrustKey) {
        for (final key in trustedPublicKeys) {
          if (key.length == 32 && constantTimeBytesEqual(key, signerPubKey)) {
            trustedSigner = true;
            break;
          }
        }
        if (!trustedSigner) {
          throw const QpkgException(
            'QPKG03',
            'Plugin signer public key is not in host trustedPublicKeys.',
          );
        }
      }
    }

    final package = _decodePayload(
      payload,
      verifyEmbeddedBytecode: verifyEmbeddedBytecode,
    );

    return QpkgDecodeResult(
      package: package,
      payloadSha256Hex: _toHex(actualSha),
      isSigned: isSigned,
      signatureVerified: sigVerified,
      trustedSigner: trustedSigner,
      signerPublicKey: signerPubKey,
    );
  }

  /// Decodes, verifies integrity & optional trust keys, and returns a concise
  /// [QpkgInspectInfo] summary without throwing on untrusted signers when
  /// [trustedPublicKeys] is provided (sets `trustedSigner: false` instead).
  static QpkgInspectInfo inspect(
    Uint8List bytes, {
    List<Uint8List>? trustedPublicKeys,
  }) {
    final decoded = decode(
      bytes,
      trustedPublicKeys: null,
      requireSignature: false,
      verifyEmbeddedBytecode: true,
    );

    var trusted = false;
    if (decoded.signerPublicKey != null &&
        trustedPublicKeys != null &&
        trustedPublicKeys.isNotEmpty) {
      for (final key in trustedPublicKeys) {
        if (key.length == 32 &&
            constantTimeBytesEqual(key, decoded.signerPublicKey!)) {
          trusted = true;
          break;
        }
      }
    }

    final pkg = decoded.package;
    var fnCount = 0;
    for (final prog in pkg.bundle.compiledPrograms.values) {
      fnCount += prog.functions.length;
    }
    final assetPaths = pkg.assets.keys.toList()..sort();

    return QpkgInspectInfo(
      manifest: pkg.manifest,
      totalBytes: bytes.length,
      payloadSha256Hex: decoded.payloadSha256Hex,
      isSigned: decoded.isSigned,
      signatureVerified: decoded.signatureVerified,
      trustedSigner: trusted,
      signerPublicKeyHex: decoded.signerPublicKeyHex,
      sourceFileCount: pkg.bundle.files.length,
      assetPaths: List.unmodifiable(assetPaths),
      hasTier1Bytecode: pkg.bundle.compiledPrograms.isNotEmpty,
      bytecodeFunctionCount: fnCount,
      createdAtIso: pkg.createdAtIso,
      metadata: pkg.metadata,
    );
  }

  static Uint8List _encodePayload(QpkgPackage pkg, Uint8List qbcBytes) {
    final manifestBytes = utf8.encode(jsonEncode(pkg.manifest.toJson()));
    final metaBytes = utf8.encode(jsonEncode(pkg.metadata));
    final createdBytes = utf8.encode(pkg.createdAtIso);
    final sortedAssetKeys = pkg.assets.keys.toList()..sort();

    final builder = BytesBuilder(copy: false);
    void writeChunk(List<int> data) {
      final lenBuf = Uint8List(4);
      _writeUint32(lenBuf, 0, data.length);
      builder.add(lenBuf);
      builder.add(data);
    }

    writeChunk(manifestBytes);
    writeChunk(metaBytes);
    writeChunk(createdBytes);
    writeChunk(qbcBytes);

    final countBuf = Uint8List(4);
    _writeUint32(countBuf, 0, sortedAssetKeys.length);
    builder.add(countBuf);
    for (final key in sortedAssetKeys) {
      writeChunk(utf8.encode(key));
      writeChunk(pkg.assets[key]!);
    }
    return builder.takeBytes();
  }

  static QpkgPackage _decodePayload(
    Uint8List payload, {
    required bool verifyEmbeddedBytecode,
  }) {
    var offset = 0;
    Uint8List readChunk(String label) {
      if (offset + 4 > payload.length) {
        throw QpkgException('QPKG02', 'Truncated .qpkg field `$label`.');
      }
      final len = _readUint32(payload, offset);
      offset += 4;
      if (len < 0 || offset + len > payload.length) {
        throw QpkgException(
          'QPKG02',
          'Out-of-bounds .qpkg field `$label` length $len.',
        );
      }
      final slice = Uint8List.sublistView(payload, offset, offset + len);
      offset += len;
      return slice;
    }

    final manifestRaw = utf8.decode(readChunk('manifest'));
    final metaRaw = utf8.decode(readChunk('metadata'));
    final createdAtIso = utf8.decode(readChunk('createdAtIso'));
    final qbcBytes = readChunk('qbcBundle');

    if (offset + 4 > payload.length) {
      throw const QpkgException('QPKG02', 'Truncated .qpkg asset count.');
    }
    final assetCount = _readUint32(payload, offset);
    offset += 4;
    if (assetCount < 0 || assetCount > 4096) {
      throw QpkgException(
        'QPKG02',
        'Invalid .qpkg asset count: $assetCount.',
      );
    }

    final assets = <String, Uint8List>{};
    for (var i = 0; i < assetCount; i++) {
      final path = utf8.decode(readChunk('asset[$i].path'));
      final data = Uint8List.fromList(readChunk('asset[$i].data'));
      assets[path] = data;
    }
    if (offset != payload.length) {
      throw const QpkgException(
        'QPKG02',
        'Trailing unexpected bytes in .qpkg payload.',
      );
    }

    QudsPluginManifest manifest;
    Map<String, Object?> metadata;
    try {
      final mJson = jsonDecode(manifestRaw);
      if (mJson is! Map) {
        throw const FormatException('Manifest must be a JSON object.');
      }
      manifest = QudsPluginManifest.fromJson(Map<String, Object?>.from(mJson));
      final metaJson = jsonDecode(metaRaw);
      metadata = metaJson is Map
          ? Map<String, Object?>.from(metaJson)
          : const <String, Object?>{};
    } catch (e) {
      throw QpkgException('QPKG04', 'Invalid manifest/metadata JSON: $e');
    }

    QbcDecodedBundle decodedBundle;
    try {
      decodedBundle = QbcCodec.decodeBundle(
        Uint8List.fromList(qbcBytes),
        verifyEmbeddedBytecode: verifyEmbeddedBytecode,
      );
    } on QbcException catch (e) {
      throw QpkgException('QPKG05', 'Embedded .qbc failed verification: $e');
    }

    if (!decodedBundle.bundle.files.containsKey(manifest.entryPoint)) {
      throw QpkgException(
        'QPKG04',
        'Entry point `${manifest.entryPoint}` missing from embedded .qbc bundle.',
      );
    }

    return QpkgPackage(
      manifest: manifest,
      bundle: decodedBundle.bundle,
      assets: assets,
      metadata: metadata,
      createdAtIso: createdAtIso,
    );
  }

  static void _writeUint32(Uint8List buf, int offset, int value) {
    buf[offset] = (value >> 24) & 0xFF;
    buf[offset + 1] = (value >> 16) & 0xFF;
    buf[offset + 2] = (value >> 8) & 0xFF;
    buf[offset + 3] = value & 0xFF;
  }

  static int _readUint32(Uint8List buf, int offset) =>
      (buf[offset] << 24) |
      (buf[offset + 1] << 16) |
      (buf[offset + 2] << 8) |
      buf[offset + 3];

  static String _toHex(Uint8List bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}
