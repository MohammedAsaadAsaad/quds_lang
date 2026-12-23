/// Portable, optionally password-encrypted `.qbak` backup & device-transfer
/// codec for Quds `.qapp` isolated `workDir` data.
///
/// Format:
///   Magic (5 bytes): `QBAK1`
///   Header length (4 bytes, big-endian uint32)
///   Header UTF-8 JSON:
///     {
///       "version": 1,
///       "createdAt": ISO-8601,
///       "encrypted": bool,
///       "kdf": "pbkdf2-hmac-sha256" | "none",
///       "iterations": 12000,
///       "saltB64": String?,
///       "macB64": String?,
///       "apps": [ { "id": String, "name": String, "fileCount": int, "bytes": int } ]
///     }
///   Body bytes:
///     - If unencrypted: gzip(UTF-8 JSON of `{ "apps": { pkgId: { relPath: b64 } } }`)
///     - If encrypted:   SHA-256-CTR(encKey, salt, gzip(...)), authenticated with
///                       Encrypt-then-MAC HMAC-SHA256(macKey, salt || ciphertext).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Descriptor of one installed `.qapp` whose `workDir` should be backed up.
class QudsAppDataExportItem {
  const QudsAppDataExportItem({
    required this.packageId,
    required this.appName,
    required this.workDirPath,
  });

  final String packageId;
  final String appName;
  final String workDirPath;
}

/// Summary of one app contained inside a `.qbak` backup archive.
class QudsBackupAppInfo {
  const QudsBackupAppInfo({
    required this.packageId,
    required this.appName,
    required this.fileCount,
    required this.totalBytes,
  });

  final String packageId;
  final String appName;
  final int fileCount;
  final int totalBytes;
}

/// Unencrypted metadata header parsed from a `.qbak` file before decryption.
class QudsBackupSummary {
  const QudsBackupSummary({
    required this.version,
    required this.createdAt,
    required this.encrypted,
    required this.apps,
    required this.totalBytes,
  });

  final int version;
  final String createdAt;
  final bool encrypted;
  final List<QudsBackupAppInfo> apps;
  final int totalBytes;
}

/// Result of restoring a `.qbak` backup into target `workDir` directories.
class QudsBackupRestoreResult {
  const QudsBackupRestoreResult({
    required this.ok,
    required this.restoredApps,
    required this.restoredFiles,
    required this.restoredBytes,
    this.error = '',
  });

  final bool ok;
  final int restoredApps;
  final int restoredFiles;
  final int restoredBytes;
  final String error;
}

/// Pure-Dart authenticated backup codec for `.qbak` app data archives.
class QudsDataBackupCodec {
  static const List<int> _magic = [0x51, 0x42, 0x41, 0x4B, 0x31]; // "QBAK1"
  static const int _kdfIterations = 12000;

  /// Exports one or more apps' `workDir` folders into a single `.qbak` byte
  /// buffer, optionally encrypted with [password].
  static Uint8List exportWorkDirs({
    required List<QudsAppDataExportItem> items,
    String password = '',
  }) {
    final appsSummary = <Map<String, Object?>>[];
    final appsPayload = <String, Map<String, String>>{};

    for (final item in items) {
      final dir = Directory(item.workDirPath);
      final fileMap = <String, String>{};
      var totalBytes = 0;

      if (dir.existsSync()) {
        final rootPath = dir.path.replaceAll('\\', '/');
        final rootPrefix = rootPath.endsWith('/') ? rootPath : '$rootPath/';
        for (final entity
            in dir.listSync(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          final norm = entity.path.replaceAll('\\', '/');
          if (!norm.startsWith(rootPrefix)) continue;
          final rel = norm.substring(rootPrefix.length);
          if (rel.isEmpty ||
              rel.startsWith('/') ||
              rel.contains('..') ||
              rel.startsWith('assets/')) {
            // Skip materialized immutable package binary assets (re-extracted on boot)
            continue;
          }
          try {
            final data = entity.readAsBytesSync();
            totalBytes += data.length;
            fileMap[rel] = base64Encode(data);
          } catch (_) {
            // Skip transient unreadable files cleanly
          }
        }
      }

      appsPayload[item.packageId] = fileMap;
      appsSummary.add({
        'id': item.packageId,
        'name': item.appName,
        'fileCount': fileMap.length,
        'bytes': totalBytes,
      });
    }

    final plainJson = utf8.encode(jsonEncode({'apps': appsPayload}));
    final compressed = Uint8List.fromList(gzip.encode(plainJson));

    final trimmedPwd = password;
    final encrypted = trimmedPwd.isNotEmpty;
    Uint8List bodyBytes;
    String? saltB64;
    String? macB64;

    if (encrypted) {
      final rng = Random.secure();
      final salt = Uint8List.fromList(
        List<int>.generate(16, (_) => rng.nextInt(256)),
      );
      final keys = _pbkdf2Sha256(
        Uint8List.fromList(utf8.encode(trimmedPwd)),
        salt,
        _kdfIterations,
        64,
      );
      final encKey = Uint8List.sublistView(keys, 0, 32);
      final macKey = Uint8List.sublistView(keys, 32, 64);

      bodyBytes = _ctrTransform(encKey, salt, compressed);
      final macInput = Uint8List(salt.length + bodyBytes.length)
        ..setRange(0, salt.length, salt)
        ..setRange(salt.length, salt.length + bodyBytes.length, bodyBytes);
      final mac = _hmacSha256(macKey, macInput);

      saltB64 = base64Encode(salt);
      macB64 = base64Encode(mac);
    } else {
      bodyBytes = compressed;
    }

    final headerJson = utf8.encode(
      jsonEncode({
        'version': 1,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'encrypted': encrypted,
        'kdf': encrypted ? 'pbkdf2-hmac-sha256' : 'none',
        'iterations': encrypted ? _kdfIterations : 0,
        if (saltB64 != null) 'saltB64': saltB64,
        if (macB64 != null) 'macB64': macB64,
        'apps': appsSummary,
      }),
    );

    final out = BytesBuilder(copy: false);
    out.add(_magic);
    final lenBuf = ByteData(4)..setUint32(0, headerJson.length, Endian.big);
    out.add(lenBuf.buffer.asUint8List());
    out.add(headerJson);
    out.add(bodyBytes);
    return out.toBytes();
  }

  /// Parses the archive header without decrypting user data.
  static QudsBackupSummary inspect(Uint8List bytes) {
    final parsed = _splitArchive(bytes);
    final header = parsed.header;
    final rawApps = (header['apps'] as List?) ?? const <Object?>[];
    final apps = <QudsBackupAppInfo>[];
    var total = 0;
    for (final entry in rawApps) {
      if (entry is! Map) continue;
      final b = (entry['bytes'] as num?)?.toInt() ?? 0;
      total += b;
      apps.add(
        QudsBackupAppInfo(
          packageId: '${entry['id'] ?? ''}',
          appName: '${entry['name'] ?? entry['id'] ?? ''}',
          fileCount: (entry['fileCount'] as num?)?.toInt() ?? 0,
          totalBytes: b,
        ),
      );
    }
    return QudsBackupSummary(
      version: (header['version'] as num?)?.toInt() ?? 1,
      createdAt: '${header['createdAt'] ?? ''}',
      encrypted: header['encrypted'] == true,
      apps: apps,
      totalBytes: total,
    );
  }

  /// Decrypts (if needed), verifies HMAC authenticity, and restores selected
  /// apps' `workDir` files via [workDirResolver].
  static QudsBackupRestoreResult restore({
    required Uint8List bytes,
    required String Function(String packageId) workDirResolver,
    Set<String>? selectedPackageIds,
    String password = '',
  }) {
    try {
      final parsed = _splitArchive(bytes);
      final header = parsed.header;
      final encrypted = header['encrypted'] == true;
      Uint8List compressed;

      if (encrypted) {
        if (password.isEmpty) {
          return const QudsBackupRestoreResult(
            ok: false,
            restoredApps: 0,
            restoredFiles: 0,
            restoredBytes: 0,
            error: 'هذا الملف مشفّر — يرجى إدخال كلمة المرور أولاً.',
          );
        }
        final saltB64 = '${header['saltB64'] ?? ''}';
        final macB64 = '${header['macB64'] ?? ''}';
        final iterations =
            (header['iterations'] as num?)?.toInt() ?? _kdfIterations;
        if (saltB64.isEmpty ||
            macB64.isEmpty ||
            iterations <= 0 ||
            iterations > 200000) {
          return const QudsBackupRestoreResult(
            ok: false,
            restoredApps: 0,
            restoredFiles: 0,
            restoredBytes: 0,
            error: 'ترويسة التشفير في الملف غير صالحة.',
          );
        }
        final salt = Uint8List.fromList(base64Decode(saltB64));
        final expectedMac = Uint8List.fromList(base64Decode(macB64));
        final keys = _pbkdf2Sha256(
          Uint8List.fromList(utf8.encode(password)),
          salt,
          iterations,
          64,
        );
        final encKey = Uint8List.sublistView(keys, 0, 32);
        final macKey = Uint8List.sublistView(keys, 32, 64);

        final macInput = Uint8List(salt.length + parsed.body.length)
          ..setRange(0, salt.length, salt)
          ..setRange(
              salt.length, salt.length + parsed.body.length, parsed.body);
        final actualMac = _hmacSha256(macKey, macInput);

        if (!_constantTimeEquals(expectedMac, actualMac)) {
          return const QudsBackupRestoreResult(
            ok: false,
            restoredApps: 0,
            restoredFiles: 0,
            restoredBytes: 0,
            error: 'كلمة المرور غير صحيحة أو تم تعديل الملف.',
          );
        }
        compressed = _ctrTransform(encKey, salt, parsed.body);
      } else {
        compressed = parsed.body;
      }

      final plainBytes = gzip.decode(compressed);
      final rootObj = jsonDecode(utf8.decode(plainBytes));
      if (rootObj is! Map || rootObj['apps'] is! Map) {
        return const QudsBackupRestoreResult(
          ok: false,
          restoredApps: 0,
          restoredFiles: 0,
          restoredBytes: 0,
          error: 'بنية البيانات داخل ملف النسخ الاحتياطي تالفة.',
        );
      }

      final appsMap = rootObj['apps'] as Map;
      var restoredApps = 0;
      var restoredFiles = 0;
      var restoredBytes = 0;

      for (final entry in appsMap.entries) {
        final pkgId = '${entry.key}';
        if (selectedPackageIds != null && !selectedPackageIds.contains(pkgId)) {
          continue;
        }
        final targetDirPath = workDirResolver(pkgId);
        if (targetDirPath.isEmpty) continue;
        final targetDir = Directory(targetDirPath);
        if (!targetDir.existsSync()) {
          targetDir.createSync(recursive: true);
        }
        final filesMap = entry.value;
        if (filesMap is! Map) continue;
        restoredApps++;
        for (final fe in filesMap.entries) {
          final rel = '${fe.key}'.replaceAll('\\', '/');
          if (rel.isEmpty || rel.startsWith('/') || rel.contains('..')) {
            continue;
          }
          final contentBytes = base64Decode('${fe.value}');
          final outFile = File('${targetDir.path}/$rel');
          outFile.parent.createSync(recursive: true);
          outFile.writeAsBytesSync(contentBytes, flush: true);
          restoredFiles++;
          restoredBytes += contentBytes.length;
        }
      }

      return QudsBackupRestoreResult(
        ok: true,
        restoredApps: restoredApps,
        restoredFiles: restoredFiles,
        restoredBytes: restoredBytes,
      );
    } catch (e) {
      return QudsBackupRestoreResult(
        ok: false,
        restoredApps: 0,
        restoredFiles: 0,
        restoredBytes: 0,
        error: 'فشل قراءة ملف النسخ الاحتياطي: $e',
      );
    }
  }

  static ({Map<String, Object?> header, Uint8List body}) _splitArchive(
      Uint8List bytes) {
    if (bytes.length < 9) {
      throw const FormatException('Archive too short');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) {
        throw const FormatException('Not a valid .qbak backup archive');
      }
    }
    final headerLen =
        ByteData.sublistView(bytes, 5, 9).getUint32(0, Endian.big);
    if (headerLen <= 0 || 9 + headerLen > bytes.length) {
      throw const FormatException('Invalid .qbak header length');
    }
    final headerRaw =
        utf8.decode(Uint8List.sublistView(bytes, 9, 9 + headerLen));
    final header = jsonDecode(headerRaw);
    if (header is! Map) {
      throw const FormatException('Malformed .qbak header JSON');
    }
    final body = Uint8List.sublistView(bytes, 9 + headerLen);
    return (header: Map<String, Object?>.from(header), body: body);
  }

  // ── Pure-Dart SHA-256, HMAC-SHA256, PBKDF2-HMAC-SHA256, SHA-256-CTR ──────

  static const List<int> _k256 = [
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];

  static int _rotr(int x, int n) =>
      ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

  static Uint8List _sha256(Uint8List msg) {
    final len = msg.length;
    final bitLen = len * 8;
    final padLen = ((len + 9 + 63) ~/ 64) * 64;
    final buf = Uint8List(padLen);
    buf.setRange(0, len, msg);
    buf[len] = 0x80;
    final bd = ByteData.sublistView(buf);
    bd.setUint32(padLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.big);
    bd.setUint32(padLen - 4, bitLen & 0xffffffff, Endian.big);

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;
    final w = Uint32List(64);

    for (var offset = 0; offset < padLen; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = bd.getUint32(offset + i * 4, Endian.big);
      }
      for (var i = 16; i < 64; i++) {
        final s0 =
            _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 =
            _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + _k256[i] + w[i]) & 0xffffffff;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;
        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    final out = Uint8List(32);
    final obd = ByteData.sublistView(out);
    obd.setUint32(0, h0, Endian.big);
    obd.setUint32(4, h1, Endian.big);
    obd.setUint32(8, h2, Endian.big);
    obd.setUint32(12, h3, Endian.big);
    obd.setUint32(16, h4, Endian.big);
    obd.setUint32(20, h5, Endian.big);
    obd.setUint32(24, h6, Endian.big);
    obd.setUint32(28, h7, Endian.big);
    return out;
  }

  static Uint8List _hmacSha256(Uint8List key, Uint8List data) {
    final kBlock = Uint8List(64);
    final normKey = key.length > 64 ? _sha256(key) : key;
    kBlock.setRange(0, normKey.length, normKey);

    final inner = Uint8List(64 + data.length);
    final outer = Uint8List(64 + 32);
    for (var i = 0; i < 64; i++) {
      inner[i] = kBlock[i] ^ 0x36;
      outer[i] = kBlock[i] ^ 0x5c;
    }
    inner.setRange(64, 64 + data.length, data);
    final innerHash = _sha256(inner);
    outer.setRange(64, 96, innerHash);
    return _sha256(outer);
  }

  static Uint8List _pbkdf2Sha256(
    Uint8List password,
    Uint8List salt,
    int iterations,
    int dkLen,
  ) {
    final blocks = (dkLen + 31) ~/ 32;
    final out = Uint8List(blocks * 32);
    for (var block = 1; block <= blocks; block++) {
      final saltBlock = Uint8List(salt.length + 4);
      saltBlock.setRange(0, salt.length, salt);
      ByteData.sublistView(saltBlock).setUint32(salt.length, block, Endian.big);
      var u = _hmacSha256(password, saltBlock);
      final t = Uint8List.fromList(u);
      for (var i = 1; i < iterations; i++) {
        u = _hmacSha256(password, u);
        for (var j = 0; j < 32; j++) {
          t[j] ^= u[j];
        }
      }
      out.setRange((block - 1) * 32, block * 32, t);
    }
    return Uint8List.sublistView(out, 0, dkLen);
  }

  static Uint8List _ctrTransform(
      Uint8List key, Uint8List nonce, Uint8List input) {
    final out = Uint8List(input.length);
    final blockInput = Uint8List(key.length + nonce.length + 4);
    blockInput.setRange(0, key.length, key);
    blockInput.setRange(key.length, key.length + nonce.length, nonce);
    final bd = ByteData.sublistView(blockInput);

    var counter = 0;
    var offset = 0;
    while (offset < input.length) {
      bd.setUint32(key.length + nonce.length, counter, Endian.big);
      final ks = _sha256(blockInput);
      final take = min(32, input.length - offset);
      for (var i = 0; i < take; i++) {
        out[offset + i] = input[offset + i] ^ ks[i];
      }
      offset += take;
      counter++;
    }
    return out;
  }

  static bool _constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
