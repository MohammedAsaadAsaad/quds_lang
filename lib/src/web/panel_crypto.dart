/// Cryptographic and security primitives for `quds web panel` (`qweb panel`)
/// and the Quds Control Flutter companion client.
///
/// Implements:
/// - Timing-safe equality helpers
/// - PBKDF2-HMAC-SHA256 password hashing (`qpanel$pbkdf2-sha256$...`)
/// - RFC 4648 Base32 & RFC 6238 TOTP 2FA (compatible with Google Authenticator / Aegis)
/// - Pure-Dart RFC 8032 Ed25519 digital signatures for zero-password paired devices
/// - Canonical HTTP request signing with timestamp + nonce anti-replay protection
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Constant-time byte comparison to prevent timing side-channel attacks.
bool constantTimeBytesEqual(List<int> a, List<int> b) {
  final maxLen = a.length > b.length ? a.length : b.length;
  var diff = a.length ^ b.length;
  for (var i = 0; i < maxLen; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    diff |= av ^ bv;
  }
  return diff == 0;
}

/// Constant-time UTF-8 string comparison.
bool constantTimeStringEqual(String a, String b) =>
    constantTimeBytesEqual(utf8.encode(a), utf8.encode(b));

/// Cryptographically secure random bytes backed by [math.Random.secure].
Uint8List secureRandomBytes(int length) {
  final rng = math.Random.secure();
  final out = Uint8List(length);
  for (var i = 0; i < length; i++) {
    out[i] = rng.nextInt(256);
  }
  return out;
}

/// Lowercase hex string of [byteLength] cryptographically random bytes.
String secureRandomHex(int byteLength) {
  const hex = '0123456789abcdef';
  final bytes = secureRandomBytes(byteLength);
  final buf = StringBuffer();
  for (final b in bytes) {
    buf
      ..write(hex[b >> 4])
      ..write(hex[b & 0x0f]);
  }
  return buf.toString();
}

/// URL-safe unpadded Base64 string of [byteLength] cryptographically random bytes.
String secureRandomBase64Url(int byteLength) =>
    base64UrlEncode(secureRandomBytes(byteLength)).replaceAll('=', '');

/// Generates a strong human-readable initial password (no ambiguous glyphs).
String generateStrongPassword({int length = 20}) {
  const alphabet =
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789@#%-_+=';
  final rng = math.Random.secure();
  final buf = StringBuffer();
  for (var i = 0; i < length; i++) {
    buf.write(alphabet[rng.nextInt(alphabet.length)]);
  }
  return buf.toString();
}

/// Computes SHA-256 hex digest of [bytes].
String panelSha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// PBKDF2-HMAC-SHA256 key derivation (RFC 2898 / RFC 8018).
Uint8List pbkdf2HmacSha256({
  required List<int> password,
  required List<int> salt,
  required int iterations,
  int dkLen = 32,
}) {
  if (iterations < 1) {
    throw ArgumentError.value(iterations, 'iterations', 'must be >= 1');
  }
  if (dkLen < 1) {
    throw ArgumentError.value(dkLen, 'dkLen', 'must be >= 1');
  }

  final hmac = Hmac(sha256, password);
  const hashLen = 32;
  final blockCount = (dkLen + hashLen - 1) ~/ hashLen;
  final out = Uint8List(blockCount * hashLen);
  final blockInput = Uint8List(salt.length + 4);
  blockInput.setRange(0, salt.length, salt);

  for (var blockIndex = 1; blockIndex <= blockCount; blockIndex++) {
    blockInput[salt.length] = (blockIndex >> 24) & 0xff;
    blockInput[salt.length + 1] = (blockIndex >> 16) & 0xff;
    blockInput[salt.length + 2] = (blockIndex >> 8) & 0xff;
    blockInput[salt.length + 3] = blockIndex & 0xff;

    var u = Uint8List.fromList(hmac.convert(blockInput).bytes);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = Uint8List.fromList(hmac.convert(u).bytes);
      for (var j = 0; j < hashLen; j++) {
        t[j] ^= u[j];
      }
    }
    out.setRange((blockIndex - 1) * hashLen, blockIndex * hashLen, t);
  }
  return Uint8List.sublistView(out, 0, dkLen);
}

/// Default PBKDF2-HMAC-SHA256 work factor for panel user passwords.
const int kDefaultPanelPbkdf2Iterations = 120000;

/// Hashes [password] using salted PBKDF2-HMAC-SHA256.
///
/// Format: `qpanel$pbkdf2-sha256$<iterations>$<saltB64Url>$<hashB64Url>`.
String hashPanelPassword(
  String password, {
  int iterations = kDefaultPanelPbkdf2Iterations,
}) {
  final safeIterations = iterations < 1000 ? 1000 : iterations;
  final salt = secureRandomBytes(16);
  final dk = pbkdf2HmacSha256(
    password: utf8.encode(password),
    salt: salt,
    iterations: safeIterations,
    dkLen: 32,
  );
  final saltB64 = base64UrlEncode(salt).replaceAll('=', '');
  final dkB64 = base64UrlEncode(dk).replaceAll('=', '');
  return 'qpanel\$pbkdf2-sha256\$$safeIterations\$$saltB64\$$dkB64';
}

/// Verifies [password] against an [encodedHash] in constant time.
bool verifyPanelPassword(String password, String encodedHash) {
  final parts = encodedHash.split(r'$');
  if (parts.length != 5 ||
      parts[0] != 'qpanel' ||
      parts[1] != 'pbkdf2-sha256') {
    return false;
  }
  final iterations = int.tryParse(parts[2]);
  if (iterations == null || iterations < 1000 || iterations > 2000000) {
    return false;
  }
  try {
    final salt = _decodeBase64UrlUnpadded(parts[3]);
    final expected = _decodeBase64UrlUnpadded(parts[4]);
    if (salt.length < 8 || expected.length < 16) return false;
    final actual = pbkdf2HmacSha256(
      password: utf8.encode(password),
      salt: salt,
      iterations: iterations,
      dkLen: expected.length,
    );
    return constantTimeBytesEqual(actual, expected);
  } catch (_) {
    return false;
  }
}

Uint8List _decodeBase64UrlUnpadded(String value) {
  final norm = base64Url.normalize(value);
  return Uint8List.fromList(base64Url.decode(norm));
}

// ---------------------------------------------------------------------------
// Base32 (RFC 4648) & TOTP 2FA (RFC 6238 / RFC 4226)
// ---------------------------------------------------------------------------

const String _base32Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

/// Encodes [bytes] to RFC 4648 Base32 without padding.
String base32Encode(List<int> bytes) {
  if (bytes.isEmpty) return '';
  final out = StringBuffer();
  var buffer = 0;
  var bitsLeft = 0;
  for (final b in bytes) {
    buffer = (buffer << 8) | (b & 0xff);
    bitsLeft += 8;
    while (bitsLeft >= 5) {
      bitsLeft -= 5;
      out.write(_base32Alphabet[(buffer >> bitsLeft) & 0x1f]);
    }
  }
  if (bitsLeft > 0) {
    out.write(_base32Alphabet[(buffer << (5 - bitsLeft)) & 0x1f]);
  }
  return out.toString();
}

/// Decodes an RFC 4648 Base32 string (ignoring spaces, dashes, and `=`).
Uint8List base32Decode(String encoded) {
  final clean = encoded
      .toUpperCase()
      .replaceAll('=', '')
      .replaceAll(' ', '')
      .replaceAll('-', '');
  if (clean.isEmpty) return Uint8List(0);
  final out = <int>[];
  var buffer = 0;
  var bitsLeft = 0;
  for (var i = 0; i < clean.length; i++) {
    final idx = _base32Alphabet.indexOf(clean[i]);
    if (idx < 0) {
      throw FormatException('Invalid Base32 character: ${clean[i]}');
    }
    buffer = (buffer << 5) | idx;
    bitsLeft += 5;
    if (bitsLeft >= 8) {
      bitsLeft -= 8;
      out.add((buffer >> bitsLeft) & 0xff);
    }
  }
  return Uint8List.fromList(out);
}

/// Generates a 160-bit Base32 TOTP secret suitable for Authenticator apps.
String generateTotpSecret() => base32Encode(secureRandomBytes(20));

/// Computes the 6-digit RFC 6238 TOTP code for [secretBase32] at [timestamp].
String computeTotp(
  String secretBase32, {
  DateTime? timestamp,
  int periodSeconds = 30,
  int digits = 6,
}) {
  final now = (timestamp ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
  final counter = (now ~/ 1000) ~/ periodSeconds;
  return computeHotp(secretBase32, counter, digits: digits);
}

/// Computes an RFC 4226 HOTP code for [counter].
String computeHotp(
  String secretBase32,
  int counter, {
  int digits = 6,
}) {
  final key = base32Decode(secretBase32);
  final counterBytes = Uint8List(8);
  var c = counter;
  for (var i = 7; i >= 0; i--) {
    counterBytes[i] = c & 0xff;
    c >>= 8;
  }
  final digest = Hmac(sha1, key).convert(counterBytes).bytes;
  final offset = digest[digest.length - 1] & 0x0f;
  final binary = ((digest[offset] & 0x7f) << 24) |
      ((digest[offset + 1] & 0xff) << 16) |
      ((digest[offset + 2] & 0xff) << 8) |
      (digest[offset + 3] & 0xff);
  final mod = math.pow(10, digits).toInt();
  return (binary % mod).toString().padLeft(digits, '0');
}

/// Verifies a user-supplied TOTP [code] within `±window` steps.
///
/// Returns the matched time-step counter on success, or `null` if invalid or
/// replayed (`step <= lastAcceptedStep`).
int? verifyTotp(
  String secretBase32,
  String code, {
  DateTime? timestamp,
  int periodSeconds = 30,
  int digits = 6,
  int window = 1,
  int? lastAcceptedStep,
}) {
  final clean = code.replaceAll(RegExp(r'[\s\-]'), '');
  if (clean.length != digits || !RegExp(r'^\d+$').hasMatch(clean)) {
    return null;
  }
  final nowSec =
      (timestamp ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/ 1000;
  final currentStep = nowSec ~/ periodSeconds;

  for (var delta = -window; delta <= window; delta++) {
    final step = currentStep + delta;
    if (step < 0) continue;
    if (lastAcceptedStep != null && step <= lastAcceptedStep) continue;
    final expected = computeHotp(secretBase32, step, digits: digits);
    if (constantTimeStringEqual(clean, expected)) {
      return step;
    }
  }
  return null;
}

/// Builds a standard `otpauth://totp/...` URI for QR code enrollment.
String totpProvisioningUri({
  required String username,
  required String secretBase32,
  String issuer = 'Quds Panel',
}) {
  final encIssuer = Uri.encodeComponent(issuer);
  final encUser = Uri.encodeComponent(username);
  return 'otpauth://totp/$encIssuer:$encUser'
      '?secret=$secretBase32&issuer=$encIssuer&algorithm=SHA1&digits=6&period=30';
}

// ---------------------------------------------------------------------------
// Pure-Dart RFC 8032 Ed25519 Digital Signatures
// ---------------------------------------------------------------------------

/// An Ed25519 key pair (32-byte private seed + 32-byte compressed public key).
class QudsEd25519KeyPair {
  const QudsEd25519KeyPair({
    required this.seed,
    required this.publicKey,
  });

  final Uint8List seed;
  final Uint8List publicKey;

  String get seedBase64Url => base64UrlEncode(seed).replaceAll('=', '');
  String get publicKeyBase64Url =>
      base64UrlEncode(publicKey).replaceAll('=', '');

  /// Short human-readable SHA-256 fingerprint of the public key.
  String get fingerprint =>
      panelSha256Hex(publicKey).substring(0, 16).toUpperCase();
}

final BigInt _edP = (BigInt.one << 255) - BigInt.from(19);
final BigInt _edL = (BigInt.one << 252) +
    BigInt.parse('27742317777372353535851937790883648493');
final BigInt _edD =
    (_edMod(-BigInt.from(121665)) * _edModInv(BigInt.from(121666))) % _edP;
final BigInt _ed2D = (BigInt.two * _edD) % _edP;
final BigInt _edSqrtM1 = _edModPow(BigInt.two, (_edP - BigInt.one) >> 2);

BigInt _edMod(BigInt v) {
  final r = v % _edP;
  return r.isNegative ? r + _edP : r;
}

BigInt _edModPow(BigInt base, BigInt exp) => _edMod(base).modPow(exp, _edP);

BigInt _edModInv(BigInt v) => _edMod(v).modInverse(_edP);

class _EdPoint {
  const _EdPoint(this.x, this.y, this.z, this.t);

  final BigInt x;
  final BigInt y;
  final BigInt z;
  final BigInt t;

  static final _EdPoint neutral =
      _EdPoint(BigInt.zero, BigInt.one, BigInt.one, BigInt.zero);

  static final _EdPoint base = _createBase();

  static _EdPoint _createBase() {
    final by = (BigInt.from(4) * _edModInv(BigInt.from(5))) % _edP;
    final bx = _edRecoverX(by, false)!;
    return _EdPoint(bx, by, BigInt.one, (bx * by) % _edP);
  }
}

BigInt? _edRecoverX(BigInt y, bool sign) {
  if (y >= _edP) return null;
  final y2 = (y * y) % _edP;
  final u = _edMod(y2 - BigInt.one);
  final v = _edMod(_edD * y2 + BigInt.one);
  final v3 = (v * v % _edP) * v % _edP;
  final v7 = (v3 * v3 % _edP) * v % _edP;
  var x = (u * v3 % _edP) *
      _edModPow(u * v7 % _edP, (_edP - BigInt.from(5)) >> 3) %
      _edP;
  final check = (v * x % _edP) * x % _edP;
  if (check != u) {
    if (check == _edMod(-u)) {
      x = (x * _edSqrtM1) % _edP;
    } else {
      return null;
    }
  }
  if (x == BigInt.zero && sign) return null;
  if (x.isOdd != sign) x = _edMod(-x);
  return x;
}

_EdPoint _edAdd(_EdPoint p1, _EdPoint p2) {
  final a = _edMod((p1.y - p1.x) * (p2.y - p2.x));
  final b = _edMod((p1.y + p1.x) * (p2.y + p2.x));
  final c = _edMod(p1.t * _ed2D * p2.t);
  final d = _edMod(BigInt.two * p1.z * p2.z);
  final e = _edMod(b - a);
  final f = _edMod(d - c);
  final g = _edMod(d + c);
  final h = _edMod(b + a);
  return _EdPoint(
    (e * f) % _edP,
    (g * h) % _edP,
    (f * g) % _edP,
    (e * h) % _edP,
  );
}

_EdPoint _edScalarMul(_EdPoint point, BigInt scalar) {
  var q = _EdPoint.neutral;
  var p = point;
  var k = scalar;
  while (k > BigInt.zero) {
    if (k.isOdd) {
      q = _edAdd(q, p);
    }
    p = _edAdd(p, p);
    k >>= 1;
  }
  return q;
}

Uint8List _edEncodePoint(_EdPoint p) {
  final zInv = _edModInv(p.z);
  final x = (p.x * zInv) % _edP;
  final y = (p.y * zInv) % _edP;
  final out = _bigIntToLeBytes(y, 32);
  if (x.isOdd) out[31] |= 0x80;
  return out;
}

_EdPoint? _edDecodePoint(Uint8List bytes) {
  if (bytes.length != 32) return null;
  final copy = Uint8List.fromList(bytes);
  final sign = (copy[31] & 0x80) != 0;
  copy[31] &= 0x7f;
  final y = _leBytesToBigInt(copy);
  final x = _edRecoverX(y, sign);
  if (x == null) return null;
  return _EdPoint(x, y, BigInt.one, (x * y) % _edP);
}

bool _edPointsEqual(_EdPoint a, _EdPoint b) {
  final xEq = (a.x * b.z) % _edP == (b.x * a.z) % _edP;
  final yEq = (a.y * b.z) % _edP == (b.y * a.z) % _edP;
  return xEq && yEq;
}

BigInt _leBytesToBigInt(List<int> bytes) {
  var result = BigInt.zero;
  for (var i = bytes.length - 1; i >= 0; i--) {
    result = (result << 8) | BigInt.from(bytes[i] & 0xff);
  }
  return result;
}

Uint8List _bigIntToLeBytes(BigInt value, int length) {
  final out = Uint8List(length);
  var v = value;
  for (var i = 0; i < length; i++) {
    out[i] = (v & BigInt.from(0xff)).toInt();
    v >>= 8;
  }
  return out;
}

BigInt _edClampScalar(List<int> hashPrefix32) {
  final s = Uint8List.fromList(hashPrefix32.sublist(0, 32));
  s[0] &= 248;
  s[31] &= 127;
  s[31] |= 64;
  return _leBytesToBigInt(s);
}

/// Generates a fresh Ed25519 key pair.
QudsEd25519KeyPair generateEd25519KeyPair() {
  final seed = secureRandomBytes(32);
  return QudsEd25519KeyPair(
    seed: seed,
    publicKey: ed25519PublicKeyFromSeed(seed),
  );
}

/// Derives the 32-byte Ed25519 public key from a 32-byte private [seed].
Uint8List ed25519PublicKeyFromSeed(Uint8List seed) {
  if (seed.length != 32) {
    throw ArgumentError.value(
        seed.length, 'seed', 'Ed25519 seed must be 32 bytes');
  }
  final h = sha512.convert(seed).bytes;
  final a = _edClampScalar(h);
  return _edEncodePoint(_edScalarMul(_EdPoint.base, a));
}

/// Signs [message] with a 32-byte Ed25519 private [seed], returning a 64-byte signature.
Uint8List ed25519Sign(Uint8List seed, List<int> message) {
  if (seed.length != 32) {
    throw ArgumentError.value(
        seed.length, 'seed', 'Ed25519 seed must be 32 bytes');
  }
  final h = sha512.convert(seed).bytes;
  final a = _edClampScalar(h);
  final prefix = h.sublist(32, 64);
  final pubKey = _edEncodePoint(_edScalarMul(_EdPoint.base, a));

  final rHash = sha512.convert([...prefix, ...message]).bytes;
  final r = _leBytesToBigInt(rHash) % _edL;
  final rEncoded = _edEncodePoint(_edScalarMul(_EdPoint.base, r));

  final kHash = sha512.convert([...rEncoded, ...pubKey, ...message]).bytes;
  final k = _leBytesToBigInt(kHash) % _edL;
  final s = (r + k * a) % _edL;
  final sEncoded = _bigIntToLeBytes(s, 32);

  final sig = Uint8List(64);
  sig.setRange(0, 32, rEncoded);
  sig.setRange(32, 64, sEncoded);
  return sig;
}

/// Verifies a 64-byte Ed25519 [signature] over [message] using 32-byte [publicKey].
bool ed25519Verify(
    Uint8List publicKey, List<int> message, Uint8List signature) {
  if (publicKey.length != 32 || signature.length != 64) return false;
  final pointA = _edDecodePoint(publicKey);
  if (pointA == null) return false;
  final rBytes = Uint8List.sublistView(signature, 0, 32);
  final pointR = _edDecodePoint(rBytes);
  if (pointR == null) return false;
  final s = _leBytesToBigInt(Uint8List.sublistView(signature, 32, 64));
  // Enforce canonical S < L to prevent signature malleability.
  if (s >= _edL) return false;

  final kHash = sha512.convert([...rBytes, ...publicKey, ...message]).bytes;
  final k = _leBytesToBigInt(kHash) % _edL;

  // Verify cofactor-8 equation: 8 * (S*B) == 8 * (R + k*A)
  final lhs = _edScalarMul(_EdPoint.base, (BigInt.from(8) * s) % _edL);
  final rhs = _edScalarMul(
    _edAdd(pointR, _edScalarMul(pointA, k)),
    BigInt.from(8),
  );
  return _edPointsEqual(lhs, rhs);
}

// ---------------------------------------------------------------------------
// Signed Paired-Device HTTP Request Protocol (for Quds Control Flutter App)
// ---------------------------------------------------------------------------

/// Builds the canonical signing string for a paired device HTTP request.
String buildDeviceRequestCanonical({
  required String method,
  required String pathAndQuery,
  required int timestampSeconds,
  required String nonce,
  required List<int> bodyBytes,
}) {
  final bodyHash = panelSha256Hex(bodyBytes);
  return '${method.toUpperCase()}\n$pathAndQuery\n$timestampSeconds\n$nonce\n$bodyHash';
}

/// Signs an HTTP request for a paired Flutter/CLI client and returns the 4 auth headers.
Map<String, String> signDeviceRequestHeaders({
  required String deviceId,
  required Uint8List seed,
  required String method,
  required String pathAndQuery,
  List<int> bodyBytes = const [],
  int? timestampSeconds,
  String? nonce,
}) {
  final ts = timestampSeconds ??
      (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000);
  final n = nonce ?? secureRandomHex(16);
  final canonical = buildDeviceRequestCanonical(
    method: method,
    pathAndQuery: pathAndQuery,
    timestampSeconds: ts,
    nonce: n,
    bodyBytes: bodyBytes,
  );
  final sig = ed25519Sign(seed, utf8.encode(canonical));
  return {
    'X-Quds-Device-Id': deviceId,
    'X-Quds-Timestamp': '$ts',
    'X-Quds-Nonce': n,
    'X-Quds-Signature': base64UrlEncode(sig).replaceAll('=', ''),
  };
}

/// Verifies a signed paired-device request signature.
bool verifyDeviceRequestSignature({
  required String publicKeyBase64Url,
  required String method,
  required String pathAndQuery,
  required int timestampSeconds,
  required String nonce,
  required List<int> bodyBytes,
  required String signatureBase64Url,
}) {
  try {
    final pubKey = _decodeBase64UrlUnpadded(publicKeyBase64Url);
    final sig = _decodeBase64UrlUnpadded(signatureBase64Url);
    final canonical = buildDeviceRequestCanonical(
      method: method,
      pathAndQuery: pathAndQuery,
      timestampSeconds: timestampSeconds,
      nonce: nonce,
      bodyBytes: bodyBytes,
    );
    return ed25519Verify(pubKey, utf8.encode(canonical), sig);
  } catch (_) {
    return false;
  }
}

/// Decodes unpadded URL-safe Base64 to bytes.
Uint8List decodeBase64UrlStrict(String input) =>
    _decodeBase64UrlUnpadded(input);
