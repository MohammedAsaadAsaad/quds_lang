/// Pure-Dart RFC 8032 Ed25519 digital signatures and SHA-256 helpers.
///
/// Zero `dart:io` or native FFI dependencies — runs identically on iOS, Android,
/// Desktop, Web, and Server for signing `.qbc` bytecode, CodePush releases,
/// Edge Workers, `.qpkg` plugins, and paired-device API requests.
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

/// Returns the raw 32-byte SHA-256 digest of [bytes].
Uint8List qudsSha256Bytes(List<int> bytes) =>
    Uint8List.fromList(sha256.convert(bytes).bytes);

/// Lowercase hex SHA-256 digest of [bytes].
String qudsSha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// Decodes unpadded URL-safe Base64 to bytes.
Uint8List decodeBase64UrlStrict(String input) {
  final cleaned = input.trim();
  final pad = (4 - (cleaned.length % 4)) % 4;
  return Uint8List.fromList(base64Url.decode('$cleaned${'=' * pad}'));
}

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
      qudsSha256Hex(publicKey).substring(0, 16).toUpperCase();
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
