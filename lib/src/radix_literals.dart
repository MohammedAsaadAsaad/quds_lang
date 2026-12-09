/// Canonical compile-time parser and validator for Quds exact numeric literals:
/// - Arbitrary-base radix literals (`QUDS-159`): `<base>r<digits>[.<frac>]`
///   e.g. `5r12.34`, `16rFF.8`, `2r1010_0101.11`, `3r0.1`.
/// - Exact base-10 decimal literals (`QUDS-159`): `dec"<digits>[.<frac>]"`
///   e.g. `dec"19.99"`, `dec"-0.05"`, `dec"1_000.50"`.
library quds.radix_literals;

/// Validated compile-time components of a `<base>r<digits>` radix literal.
class ParsedRadixLiteral {
  const ParsedRadixLiteral({
    required this.base,
    required this.digits,
    required this.scale,
  });

  final int base;
  final BigInt digits;
  final int scale;
}

/// Validated compile-time components of a `dec"..."` exact decimal literal.
class ParsedDecimalLiteral {
  const ParsedDecimalLiteral({
    required this.digits,
    required this.scale,
  });

  final BigInt digits;
  final int scale;
}

/// Human-readable allowed digit range for [base] (`2..36`).
String allowedDigitsForBase(int base) {
  if (base <= 10) {
    return '0..${base - 1}';
  }
  final maxLetter = String.fromCharCode('A'.codeUnitAt(0) + (base - 11));
  return '0..9, A..$maxLetter';
}

/// Parses and validates a radix literal lexeme such as `5r12.34` or
/// `2r1010_0101.11`. Throws a [FormatException] with a user-facing diagnostic
/// on any invalid base, digit, underscore placement, or scale.
ParsedRadixLiteral parseRadixLiteralText(String lexeme) {
  final sep = lexeme.indexOf('r');
  if (sep <= 0 || sep >= lexeme.length - 1) {
    throw FormatException('Invalid radix literal: $lexeme');
  }
  final baseText = lexeme.substring(0, sep);
  final base = int.tryParse(baseText);
  if (base == null || base < 2 || base > 36) {
    throw FormatException(
        'Radix literal base must be from 2 through 36 (found $baseText)');
  }
  final body = lexeme.substring(sep + 1);
  if (body.isEmpty) {
    throw FormatException('Radix literal is missing digits after ${base}r');
  }

  final radix = BigInt.from(base);
  var whole = BigInt.zero;
  var frac = BigInt.zero;
  var scale = 0;
  var sawDot = false;
  var sawDigit = false;
  var sawFracDigit = false;

  for (var i = 0; i < body.length; i++) {
    final ch = body[i];
    if (ch == '_') {
      continue;
    }
    if (ch == '.') {
      if (sawDot) {
        throw FormatException('Invalid radix literal: multiple decimal points');
      }
      if (!sawDigit) {
        throw FormatException(
            'Radix literal needs at least one digit before "."');
      }
      sawDot = true;
      continue;
    }
    final digit = _digitValue(ch);
    if (digit < 0 || digit >= base) {
      throw FormatException(
          "Invalid digit '$ch' in base-$base radix literal (allowed: ${allowedDigitsForBase(base)})");
    }
    if (sawDot) {
      scale++;
      frac = frac * radix + BigInt.from(digit);
      sawFracDigit = true;
    } else {
      whole = whole * radix + BigInt.from(digit);
    }
    sawDigit = true;
  }

  if (!sawDigit || (sawDot && !sawFracDigit)) {
    throw FormatException('Invalid radix literal: $lexeme');
  }
  if (scale > 100) {
    throw FormatException(
        'Radix literal scale $scale exceeds maximum supported scale 100');
  }

  final digits = whole * radix.pow(scale) + frac;
  return ParsedRadixLiteral(base: base, digits: digits, scale: scale);
}

/// Parses and validates a `dec"..."` literal lexeme.
/// Throws a [FormatException] with a user-facing diagnostic on invalid input.
ParsedDecimalLiteral parseDecimalLiteralText(String lexeme) {
  final doubleQuoted = lexeme.startsWith('dec"') && lexeme.endsWith('"');
  final singleQuoted = lexeme.startsWith("dec'") && lexeme.endsWith("'");
  if ((!doubleQuoted && !singleQuoted) || lexeme.length < 5) {
    throw FormatException('Invalid decimal literal: $lexeme');
  }
  final inner = lexeme.substring(4, lexeme.length - 1);
  return parseDecimalBody(inner);
}

/// Parses the body inside `dec"..."` (e.g. `19.99`, `-0.05`, `1_000.50`).
ParsedDecimalLiteral parseDecimalBody(String inner) {
  if (inner.isEmpty) {
    throw const FormatException('Decimal literal cannot be empty');
  }
  var index = 0;
  var negative = false;
  if (inner[0] == '+') {
    index = 1;
  } else if (inner[0] == '-') {
    negative = true;
    index = 1;
  }
  if (index >= inner.length) {
    throw FormatException('Invalid decimal literal: "$inner"');
  }

  final ten = BigInt.from(10);
  var whole = BigInt.zero;
  var frac = BigInt.zero;
  var scale = 0;
  var sawDot = false;
  var sawDigit = false;
  var sawFracDigit = false;

  for (var i = index; i < inner.length; i++) {
    final ch = inner[i];
    if (ch == '_') continue;
    if (ch == '.') {
      if (sawDot) {
        throw FormatException(
            'Invalid decimal literal "$inner": multiple decimal points');
      }
      sawDot = true;
      continue;
    }
    final digit = _digitValue(ch);
    if (digit < 0 || digit >= 10) {
      throw FormatException(
          "Invalid digit '$ch' in decimal literal \"$inner\"");
    }
    if (sawDot) {
      scale++;
      frac = frac * ten + BigInt.from(digit);
      sawFracDigit = true;
    } else {
      whole = whole * ten + BigInt.from(digit);
    }
    sawDigit = true;
  }

  if (!sawDigit || (sawDot && !sawFracDigit)) {
    throw FormatException('Invalid decimal literal: "$inner"');
  }
  if (scale > 100) {
    throw FormatException(
        'Decimal literal scale $scale exceeds maximum supported scale 100');
  }

  var digits = whole * ten.pow(scale) + frac;
  if (negative) digits = -digits;
  return ParsedDecimalLiteral(digits: digits, scale: scale);
}

int _digitValue(String ch) {
  final code = ch.codeUnitAt(0);
  if (code >= 48 && code <= 57) return code - 48; // 0-9
  if (code >= 65 && code <= 90) return code - 55; // A-Z
  if (code >= 97 && code <= 122) return code - 87; // a-z
  return -1;
}
