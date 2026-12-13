/// Inline color literal extraction and format-preserving serialization (Pure Dart).
library;

import 'editor_source_utils.dart';

enum QudsColorFormat { argbHex0x, hashRgb6, hashArgb8, hashRgb3 }

/// A color literal detected in `.quds`, `.qhtml`, `.css`, or `.json` source.
class QudsColorLiteralMatch {
  const QudsColorLiteralMatch({
    required this.start,
    required this.end,
    required this.line,
    required this.column,
    required this.argb,
    required this.rawText,
    required this.format,
  });

  final int start;
  final int end;
  final int line;
  final int column;
  final int argb;
  final String rawText;
  final QudsColorFormat format;
}

final RegExp _colorLiteralRe = RegExp(
  r'\b0[xX]([0-9A-Fa-f]{8})\b|#([0-9A-Fa-f]{8}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b',
);

/// Extracts inline color literals (`0xFF38BDF8`, `#38BDF8`, `#FF38BDF8`, `#38F`)
/// with exact offsets, line/column, ARGB value, and original format.
List<QudsColorLiteralMatch> extractColorLiterals(String source) {
  if (source.isEmpty ||
      (!source.contains('#') &&
          !source.contains('0x') &&
          !source.contains('0X'))) {
    return const [];
  }
  final starts = lineStartOffsets(source);
  final out = <QudsColorLiteralMatch>[];

  for (final m in _colorLiteralRe.allMatches(source)) {
    final raw = m.group(0)!;
    final g0x = m.group(1);
    final gHash = m.group(2);
    late final int argb;
    late final QudsColorFormat format;

    if (g0x != null) {
      argb = int.parse(g0x, radix: 16);
      format = QudsColorFormat.argbHex0x;
    } else if (gHash != null) {
      // Skip `#` if it starts a Quds line comment (must be inside quotes or CSS/QHTML value,
      // or immediately preceded by whitespace/punctuation where `#` isn't comment text like `# 123456`)
      if (gHash.length == 8) {
        argb = int.parse(gHash, radix: 16);
        format = QudsColorFormat.hashArgb8;
      } else if (gHash.length == 6) {
        argb = 0xFF000000 | int.parse(gHash, radix: 16);
        format = QudsColorFormat.hashRgb6;
      } else {
        final r = gHash[0];
        final g = gHash[1];
        final b = gHash[2];
        argb = 0xFF000000 | int.parse('$r$r$g$g$b$b', radix: 16);
        format = QudsColorFormat.hashRgb3;
      }
    } else {
      continue;
    }

    final line = lineForOffset(starts, m.start);
    final col = m.start - offsetForLine(starts, line, source.length) + 1;
    out.add(QudsColorLiteralMatch(
      start: m.start,
      end: m.end,
      line: line,
      column: col,
      argb: argb,
      rawText: raw,
      format: format,
    ));
  }
  return out;
}

/// Formats an [argb] integer back into the original literal [format].
String formatColorLiteral(int argb, QudsColorFormat format) {
  final hex8 =
      (argb & 0xFFFFFFFF).toRadixString(16).toUpperCase().padLeft(8, '0');
  final hex6 = hex8.substring(2);
  return switch (format) {
    QudsColorFormat.argbHex0x => '0x$hex8',
    QudsColorFormat.hashArgb8 => '#$hex8',
    QudsColorFormat.hashRgb6 => '#$hex6',
    QudsColorFormat.hashRgb3 => '#$hex6',
  };
}
