/// Compile-time parser, validator, and runtime formatter for Quds string
/// interpolation format specifiers (`QUDS-160`), such as:
/// `{pi:.2f}`, `{id:04d}`, `{price:,.2f}`, `{flags:#x}`, `{name:>10}`,
/// `{ratio:.1%}`, `{x:+.2e}`, and `{val=:.2f}`.
library;

/// Parsed representation of a format specifier:
/// `[[fill]align][sign][#][0][width][,|_][.precision][type]`
class ParsedFormatSpec {
  const ParsedFormatSpec({
    required this.raw,
    this.fill,
    this.align,
    this.sign,
    this.alternate = false,
    this.zeroPad = false,
    this.width,
    this.grouping,
    this.precision,
    this.type,
  });

  final String raw;
  final String? fill;
  final String? align; // '<', '>', '^', '='
  final String? sign; // '+', '-', ' '
  final bool alternate; // '#'
  final bool zeroPad; // '0'
  final int? width;
  final String? grouping; // ',' or '_'
  final int? precision;
  final String? type; // 'd', 'f', 'F', 'e', 'E', 'x', 'X', 'b', 'o', '%', 's'

  bool get expectsInt =>
      type == 'd' || type == 'x' || type == 'X' || type == 'b' || type == 'o';

  bool get expectsNum =>
      expectsInt ||
      type == 'f' ||
      type == 'F' ||
      type == 'e' ||
      type == 'E' ||
      type == '%' ||
      sign != null ||
      alternate ||
      zeroPad ||
      grouping != null;
}

final RegExp _specPattern = RegExp(
  r'^(?:(?<fill>[^{}])?(?<align>[<>^=]))?'
  r'(?<sign>[+\- ])?'
  r'(?<alt>#)?'
  r'(?<zero>0)?'
  r'(?<width>[1-9][0-9]*)?'
  r'(?<group>[,_])?'
  r'(?:\.(?<prec>[0-9]+))?'
  r'(?<type>[dfFeExXbo%s])?$',
);

/// Parses and validates a Quds format specifier.
/// Throws [FormatException] when [spec] is invalid.
ParsedFormatSpec parseFormatSpec(String spec) {
  if (spec.isEmpty) {
    throw const FormatException('Empty format specifier after ":"');
  }
  final match = _specPattern.firstMatch(spec);
  if (match == null) {
    throw FormatException('Invalid format specifier ":$spec"');
  }
  final fill = match.namedGroup('fill');
  final align = match.namedGroup('align');
  final sign = match.namedGroup('sign');
  final alt = match.namedGroup('alt') != null;
  final zero = match.namedGroup('zero') != null;
  final widthStr = match.namedGroup('width');
  final group = match.namedGroup('group');
  final precStr = match.namedGroup('prec');
  final type = match.namedGroup('type');

  final width = widthStr == null ? null : int.parse(widthStr);
  final precision = precStr == null ? null : int.parse(precStr);

  if (type == 's' && (sign != null || alt || zero || group != null)) {
    throw FormatException(
        'String format type "s" does not allow sign, "#", "0", or grouping in ":$spec"');
  }
  if ((type == 'd' ||
          type == 'x' ||
          type == 'X' ||
          type == 'b' ||
          type == 'o') &&
      precision != null) {
    throw FormatException(
        'Precision ".$precision" is not allowed with integer format type "$type" in ":$spec"');
  }
  if (alt &&
      type != null &&
      type != 'x' &&
      type != 'X' &&
      type != 'b' &&
      type != 'o' &&
      type != 'f' &&
      type != 'F' &&
      type != 'e' &&
      type != 'E') {
    throw FormatException(
        'Alternate form "#" is not valid with format type "$type" in ":$spec"');
  }
  return ParsedFormatSpec(
    raw: spec,
    fill: fill,
    align: align,
    sign: sign,
    alternate: alt,
    zeroPad: zero,
    width: width,
    grouping: group,
    precision: precision,
    type: type,
  );
}

/// Formats [value] according to a validated Quds format specifier [spec].
String formatQudsValue(Object? value, String spec) {
  final parsed = parseFormatSpec(spec);
  final type = parsed.type;
  final isNumber = value is num || value is BigInt;

  // String formatting (or non-numeric fallback when no numeric type was given)
  if (type == 's' || (type == null && !isNumber)) {
    var text = '$value';
    if (parsed.precision != null && text.length > parsed.precision!) {
      text = text.substring(0, parsed.precision!);
    }
    return _padFormatted(
      text,
      prefix: '',
      width: parsed.width,
      fill: parsed.fill ?? ' ',
      align: parsed.align ?? '<',
    );
  }

  if (!isNumber) {
    throw ArgumentError(
        'Format specifier ":$spec" expects a numeric value, got ${value.runtimeType}');
  }

  // Determine sign and magnitude
  final bool negative;
  String prefix = '';
  String body;

  if (type == 'd' || type == 'x' || type == 'X' || type == 'b' || type == 'o') {
    final BigInt big;
    if (value is BigInt) {
      big = value;
    } else if (value is int) {
      big = BigInt.from(value);
    } else if (value is double) {
      big = BigInt.from(value.truncate());
    } else {
      throw ArgumentError('Format type "$type" expects an integer value');
    }
    negative = big.isNegative;
    final absBig = big.abs();
    final radix = switch (type) {
      'x' || 'X' => 16,
      'b' => 2,
      'o' => 8,
      _ => 10,
    };
    body = absBig.toRadixString(radix);
    if (type == 'X') body = body.toUpperCase();
    if (parsed.grouping != null) {
      final step = (type == 'd') ? 3 : 4;
      body = _insertGrouping(body, parsed.grouping!, step);
    }
    if (parsed.alternate) {
      prefix = switch (type) {
        'x' => '0x',
        'X' => '0X',
        'b' => '0b',
        'o' => '0o',
        _ => '',
      };
    }
  } else {
    final double d =
        value is BigInt ? value.toDouble() : (value as num).toDouble();
    negative = d.isNegative && !d.isNaN;
    final absD = d.abs();
    if (d.isNaN) {
      body = (type == 'F' || type == 'E') ? 'NAN' : 'nan';
    } else if (d.isInfinite) {
      body = (type == 'F' || type == 'E') ? 'INF' : 'inf';
    } else if (type == 'f' || type == 'F') {
      final p = parsed.precision ?? 6;
      body = absD.toStringAsFixed(p);
      if (parsed.grouping != null) {
        body = _groupFloat(body, parsed.grouping!);
      }
      if (parsed.alternate && p == 0 && !body.contains('.')) {
        body = '$body.';
      }
    } else if (type == '%') {
      final p = parsed.precision ?? 6;
      body = (absD * 100.0).toStringAsFixed(p);
      if (parsed.grouping != null) {
        body = _groupFloat(body, parsed.grouping!);
      }
      body = '$body%';
    } else if (type == 'e' || type == 'E') {
      final p = parsed.precision ?? 6;
      body = _normalizeExp(absD.toStringAsExponential(p));
      if (type == 'E') body = body.toUpperCase();
    } else {
      // No explicit type on numeric value
      if (value is int && parsed.precision == null) {
        body = value.abs().toString();
        if (parsed.grouping != null) {
          body = _insertGrouping(body, parsed.grouping!, 3);
        }
      } else if (value is BigInt && parsed.precision == null) {
        body = value.abs().toString();
        if (parsed.grouping != null) {
          body = _insertGrouping(body, parsed.grouping!, 3);
        }
      } else if (parsed.precision != null) {
        body = absD.toStringAsFixed(parsed.precision!);
        if (parsed.grouping != null) {
          body = _groupFloat(body, parsed.grouping!);
        }
      } else {
        body = absD.toString();
        if (parsed.grouping != null) {
          body = _groupFloat(body, parsed.grouping!);
        }
      }
    }
  }

  final signChar = negative
      ? '-'
      : (parsed.sign == '+' ? '+' : (parsed.sign == ' ' ? ' ' : ''));
  final fullPrefix = '$signChar$prefix';
  final align = parsed.align ?? (parsed.zeroPad ? '=' : '>');
  final fill =
      parsed.fill ?? (parsed.zeroPad && parsed.align == null ? '0' : ' ');

  return _padFormatted(
    body,
    prefix: fullPrefix,
    width: parsed.width,
    fill: fill,
    align: align,
  );
}

String _normalizeExp(String s) {
  final idx = s.indexOf('e');
  if (idx < 0) return s;
  final mantissa = s.substring(0, idx);
  final expSign = s[idx + 1];
  var expDigits = s.substring(idx + 2);
  if (expDigits.length < 2) expDigits = expDigits.padLeft(2, '0');
  return '${mantissa}e$expSign$expDigits';
}

String _groupFloat(String s, String sep) {
  final dot = s.indexOf('.');
  if (dot < 0) return _insertGrouping(s, sep, 3);
  return '${_insertGrouping(s.substring(0, dot), sep, 3)}${s.substring(dot)}';
}

String _insertGrouping(String digits, String sep, int groupSize) {
  if (digits.length <= groupSize) return digits;
  final out = StringBuffer();
  final rem = digits.length % groupSize;
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (i - rem) % groupSize == 0) out.write(sep);
    out.write(digits[i]);
  }
  return out.toString();
}

String _padFormatted(
  String body, {
  required String prefix,
  required int? width,
  required String fill,
  required String align,
}) {
  final totalLen = prefix.length + body.length;
  if (width == null || totalLen >= width) return '$prefix$body';
  final pad = width - totalLen;
  if (align == '<') return '$prefix$body${fill * pad}';
  if (align == '=') return '$prefix${fill * pad}$body';
  if (align == '^') {
    final left = pad ~/ 2;
    final right = pad - left;
    return '${fill * left}$prefix$body${fill * right}';
  }
  return '${fill * pad}$prefix$body';
}

/// Self-contained Dart helper emitted into compiled Dart output when
/// `FormatSpecExpression` is used (`_useFmt`).
const String dartFormatHelperSource = r'''
String _qFmt(Object? value, String spec) {
  final m = RegExp(
    r'^(?:([^{}])?([<>^=]))?([+\- ])?(#)?(0)?([1-9][0-9]*)?([,_])?(?:\.([0-9]+))?([dfFeExXbo%s])?$',
  ).firstMatch(spec)!;
  final fill0 = m.group(1);
  final align0 = m.group(2);
  final sign = m.group(3);
  final alt = m.group(4) != null;
  final zero = m.group(5) != null;
  final width = m.group(6) == null ? null : int.parse(m.group(6)!);
  final group = m.group(7);
  final prec = m.group(8) == null ? null : int.parse(m.group(8)!);
  final type = m.group(9);
  String grp(String d, String sep, int step) {
    if (d.length <= step) return d;
    final b = StringBuffer();
    final rem = d.length % step;
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (i - rem) % step == 0) b.write(sep);
      b.write(d[i]);
    }
    return b.toString();
  }
  String grpFloat(String s, String sep) {
    final dot = s.indexOf('.');
    return dot < 0 ? grp(s, sep, 3) : '${grp(s.substring(0, dot), sep, 3)}${s.substring(dot)}';
  }
  String pad(String body, String prefix, String fill, String align) {
    final len = prefix.length + body.length;
    if (width == null || len >= width) return '$prefix$body';
    final p = width - len;
    if (align == '<') return '$prefix$body${fill * p}';
    if (align == '=') return '$prefix${fill * p}$body';
    if (align == '^') {
      final l = p ~/ 2;
      return '${fill * l}$prefix$body${fill * (p - l)}';
    }
    return '${fill * p}$prefix$body';
  }
  final isNum = value is num || value is BigInt;
  if (type == 's' || (type == null && !isNum)) {
    var t = '$value';
    if (prec != null && t.length > prec) t = t.substring(0, prec);
    return pad(t, '', fill0 ?? ' ', align0 ?? '<');
  }
  bool neg;
  var prefix = '';
  String body;
  if (type == 'd' || type == 'x' || type == 'X' || type == 'b' || type == 'o') {
    final big = value is BigInt ? value : BigInt.from((value as num).truncate());
    neg = big.isNegative;
    final radix = type == 'x' || type == 'X' ? 16 : type == 'b' ? 2 : type == 'o' ? 8 : 10;
    body = big.abs().toRadixString(radix);
    if (type == 'X') body = body.toUpperCase();
    if (group != null) body = grp(body, group, type == 'd' ? 3 : 4);
    if (alt) {
      prefix = type == 'x' ? '0x' : type == 'X' ? '0X' : type == 'b' ? '0b' : type == 'o' ? '0o' : '';
    }
  } else {
    final d = value is BigInt ? value.toDouble() : (value as num).toDouble();
    neg = d.isNegative && !d.isNaN;
    final a = d.abs();
    if (d.isNaN) {
      body = (type == 'F' || type == 'E') ? 'NAN' : 'nan';
    } else if (d.isInfinite) {
      body = (type == 'F' || type == 'E') ? 'INF' : 'inf';
    } else if (type == 'f' || type == 'F') {
      final p = prec ?? 6;
      body = a.toStringAsFixed(p);
      if (group != null) body = grpFloat(body, group);
      if (alt && p == 0 && !body.contains('.')) body = '$body.';
    } else if (type == '%') {
      final p = prec ?? 6;
      body = (a * 100.0).toStringAsFixed(p);
      if (group != null) body = grpFloat(body, group);
      body = '$body%';
    } else if (type == 'e' || type == 'E') {
      final p = prec ?? 6;
      final raw = a.toStringAsExponential(p);
      final idx = raw.indexOf('e');
      if (idx < 0) {
        body = raw;
      } else {
        var expD = raw.substring(idx + 2);
        if (expD.length < 2) expD = expD.padLeft(2, '0');
        body = '${raw.substring(0, idx)}e${raw[idx + 1]}$expD';
      }
      if (type == 'E') body = body.toUpperCase();
    } else if ((value is int || value is BigInt) && prec == null) {
      body = value is BigInt ? value.abs().toString() : (value as int).abs().toString();
      if (group != null) body = grp(body, group, 3);
    } else if (prec != null) {
      body = a.toStringAsFixed(prec);
      if (group != null) body = grpFloat(body, group);
    } else {
      body = a.toString();
      if (group != null) body = grpFloat(body, group);
    }
  }
  final sc = neg ? '-' : (sign == '+' ? '+' : (sign == ' ' ? ' ' : ''));
  return pad(body, '$sc$prefix', fill0 ?? (zero && align0 == null ? '0' : ' '), align0 ?? (zero ? '=' : '>'));
}
''';
