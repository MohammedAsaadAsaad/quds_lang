/// Pure-Dart authentication, JWT (HS256), role-based access control, and named
/// authorization policy engine for Quds Web.
///
/// Zero `dart:io` dependencies so routes, guards, and tests work identically in
/// memory and on live HTTP servers.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'web_types.dart';

/// Verified JWT payload & metadata returned by [QudsJwt.verify].
class QudsJwtClaims {
  const QudsJwtClaims({
    required this.header,
    required this.payload,
  });

  final Map<String, Object?> header;
  final Map<String, Object?> payload;

  String? get subject => payload['sub']?.toString();
  String? get issuer => payload['iss']?.toString();
  String? get audience => payload['aud']?.toString();

  List<String> get roles {
    final raw = payload['roles'] ?? payload['role'];
    if (raw is List) {
      return [for (final r in raw) '$r'];
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }

  bool hasRole(String role) {
    final lower = role.trim().toLowerCase();
    return roles.any((r) => r.trim().toLowerCase() == lower);
  }
}

/// Pure-Dart RFC 7519 JSON Web Token (HS256) signer & verifier.
class QudsJwt {
  const QudsJwt._();

  /// Signs [claims] with HMAC-SHA256 using [secret].
  static String sign(
    Map<String, Object?> claims, {
    required String secret,
    int? expiresInSeconds,
    String? issuer,
    String? audience,
    String? subject,
    DateTime? now,
  }) {
    if (secret.isEmpty) {
      throw ArgumentError('JWT secret cannot be empty.');
    }
    final ts = (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/ 1000;
    final header = <String, Object?>{'alg': 'HS256', 'typ': 'JWT'};
    final payload = <String, Object?>{
      ...claims,
      if (!claims.containsKey('iat')) 'iat': ts,
      if (expiresInSeconds != null && expiresInSeconds > 0)
        'exp': ts + expiresInSeconds,
      if (issuer != null && issuer.isNotEmpty) 'iss': issuer,
      if (audience != null && audience.isNotEmpty) 'aud': audience,
      if (subject != null && subject.isNotEmpty) 'sub': subject,
    };

    final h64 = _base64UrlNoPad(utf8.encode(jsonEncode(header)));
    final p64 = _base64UrlNoPad(utf8.encode(jsonEncode(payload)));
    final signingInput = '$h64.$p64';
    final sig = _hmacSha256(utf8.encode(secret), utf8.encode(signingInput));
    return '$signingInput.${_base64UrlNoPad(sig)}';
  }

  /// Verifies HS256 signature, `exp`, `nbf`, optional `issuer`, and optional
  /// `audience`. Returns `null` if invalid or expired.
  static QudsJwtClaims? verify(
    String token, {
    required String secret,
    String? expectedIssuer,
    String? expectedAudience,
    int clockSkewSeconds = 5,
    DateTime? now,
  }) {
    if (secret.isEmpty) return null;
    final parts = token.trim().split('.');
    if (parts.length != 3) return null;

    final headerBytes = _decodeBase64Url(parts[0]);
    final payloadBytes = _decodeBase64Url(parts[1]);
    final sigBytes = _decodeBase64Url(parts[2]);
    if (headerBytes == null || payloadBytes == null || sigBytes == null) {
      return null;
    }

    final Map<String, Object?> header;
    final Map<String, Object?> payload;
    try {
      final hDec = jsonDecode(utf8.decode(headerBytes));
      final pDec = jsonDecode(utf8.decode(payloadBytes));
      if (hDec is! Map || pDec is! Map) return null;
      header = hDec.cast<String, Object?>();
      payload = pDec.cast<String, Object?>();
    } catch (_) {
      return null;
    }

    if ('${header['alg'] ?? ''}' != 'HS256') return null;

    final signingInput = '${parts[0]}.${parts[1]}';
    final expectedSig =
        _hmacSha256(utf8.encode(secret), utf8.encode(signingInput));
    if (!_constantTimeEqual(sigBytes, expectedSig)) return null;

    final ts = (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/ 1000;
    final exp = (payload['exp'] as num?)?.toInt();
    if (exp != null && ts > exp + clockSkewSeconds) return null;

    final nbf = (payload['nbf'] as num?)?.toInt();
    if (nbf != null && ts + clockSkewSeconds < nbf) return null;

    if (expectedIssuer != null &&
        expectedIssuer.isNotEmpty &&
        '${payload['iss'] ?? ''}' != expectedIssuer) {
      return null;
    }
    if (expectedAudience != null && expectedAudience.isNotEmpty) {
      final aud = payload['aud'];
      final ok = aud is List
          ? aud.map((e) => '$e').contains(expectedAudience)
          : '$aud' == expectedAudience;
      if (!ok) return null;
    }

    return QudsJwtClaims(header: header, payload: payload);
  }

  /// Extracts a `Bearer <token>` credential from an HTTP `Authorization` header.
  static String? extractBearerToken(String? authHeader) {
    if (authHeader == null) return null;
    final trimmed = authHeader.trim();
    if (trimmed.length < 8) return null;
    if (!trimmed.toLowerCase().startsWith('bearer ')) return null;
    final tok = trimmed.substring(7).trim();
    return tok.isEmpty ? null : tok;
  }

  static String _base64UrlNoPad(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static Uint8List? _decodeBase64Url(String input) {
    try {
      final pad = (4 - (input.length % 4)) % 4;
      return Uint8List.fromList(base64Url.decode('$input${'=' * pad}'));
    } catch (_) {
      return null;
    }
  }

  static bool _constantTimeEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static Uint8List _hmacSha256(List<int> key, List<int> message) {
    const blockSize = 64;
    var k = key.length > blockSize ? _sha256(key) : Uint8List.fromList(key);
    if (k.length < blockSize) {
      final padded = Uint8List(blockSize);
      padded.setRange(0, k.length, k);
      k = padded;
    }
    final oKeyPad = Uint8List(blockSize);
    final iKeyPad = Uint8List(blockSize);
    for (var i = 0; i < blockSize; i++) {
      oKeyPad[i] = k[i] ^ 0x5c;
      iKeyPad[i] = k[i] ^ 0x36;
    }
    final inner = Uint8List(blockSize + message.length)
      ..setRange(0, blockSize, iKeyPad)
      ..setRange(blockSize, blockSize + message.length, message);
    final innerHash = _sha256(inner);
    final outer = Uint8List(blockSize + innerHash.length)
      ..setRange(0, blockSize, oKeyPad)
      ..setRange(blockSize, blockSize + innerHash.length, innerHash);
    return _sha256(outer);
  }

  static Uint8List _sha256(List<int> data) {
    const k = <int>[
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

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;

    final bitLen = data.length * 8;
    final rem = (data.length + 9) % 64;
    final padLen = rem == 0 ? 0 : 64 - rem;
    final total = data.length + 9 + padLen;
    final msg = Uint8List(total);
    msg.setRange(0, data.length, data);
    msg[data.length] = 0x80;
    final bd = ByteData.sublistView(msg);
    bd.setUint32(total - 8, (bitLen ~/ 0x100000000) & 0xffffffff);
    bd.setUint32(total - 4, bitLen & 0xffffffff);

    final w = Uint32List(64);
    int rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

    for (var offset = 0; offset < total; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = bd.getUint32(offset + i * 4);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final t1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final t2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + t1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (t1 + t2) & 0xffffffff;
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
    obd.setUint32(0, h0);
    obd.setUint32(4, h1);
    obd.setUint32(8, h2);
    obd.setUint32(12, h3);
    obd.setUint32(16, h4);
    obd.setUint32(20, h5);
    obd.setUint32(24, h6);
    obd.setUint32(28, h7);
    return out;
  }
}

/// Predicate evaluating whether an authenticated [user] satisfies a named
/// authorization policy for [request].
typedef QudsAuthPolicyEvaluator = bool Function(
  Map<String, Object?> user,
  QudsWebRequest request,
);

/// Registry of named authorization policies usable across routes and guards.
class QudsAuthPolicyRegistry {
  final Map<String, QudsAuthPolicyEvaluator> _policies = {};

  void register(String name, QudsAuthPolicyEvaluator evaluator) {
    _policies[name.trim()] = evaluator;
  }

  bool hasPolicy(String name) => _policies.containsKey(name.trim());

  bool evaluate(
    String name,
    Map<String, Object?> user,
    QudsWebRequest request,
  ) {
    final fn = _policies[name.trim()];
    if (fn == null) return false;
    return fn(user, request);
  }

  /// Checks whether [user] contains at least one role in [requiredRoles].
  static bool userHasAnyRole(
    Map<String, Object?> user,
    List<String> requiredRoles,
  ) {
    if (requiredRoles.isEmpty) return true;
    final userRoles = extractRoles(user);
    final lowerSet = {for (final r in userRoles) r.toLowerCase()};
    for (final req in requiredRoles) {
      if (lowerSet.contains(req.trim().toLowerCase())) return true;
    }
    return false;
  }

  static List<String> extractRoles(Map<String, Object?> user) {
    final raw = user['roles'] ?? user['role'];
    if (raw is List) {
      return [for (final r in raw) '$r'.trim()]
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }
}
