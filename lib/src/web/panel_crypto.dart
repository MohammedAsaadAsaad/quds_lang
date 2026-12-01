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

import '../crypto/ed25519.dart';

export '../crypto/ed25519.dart'
    show
        QudsEd25519KeyPair,
        constantTimeBytesEqual,
        constantTimeStringEqual,
        decodeBase64UrlStrict,
        ed25519PublicKeyFromSeed,
        ed25519Sign,
        ed25519Verify,
        generateEd25519KeyPair,
        qudsSha256Bytes,
        qudsSha256Hex,
        secureRandomBase64Url,
        secureRandomBytes,
        secureRandomHex;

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
    final pubKey = decodeBase64UrlStrict(publicKeyBase64Url);
    final sig = decodeBase64UrlStrict(signatureBase64Url);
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
