/// Shared pure-Dart source-offset, indentation, and AST parse helpers
/// for Quds editor engine modules.
library;

import '../ast.dart';
import '../lexer.dart';
import '../parser.dart';

Program? tryParseQudsSource(String source, String file) {
  try {
    final tokens = const Lexer().tokenize(source, file: file);
    return Parser(tokens).parse();
  } catch (_) {
    return null;
  }
}

List<int> lineStartOffsets(String source) {
  final starts = <int>[0];
  for (var i = 0; i < source.length; i++) {
    if (source.codeUnitAt(i) == 0x0A) {
      starts.add(i + 1);
    }
  }
  return starts;
}

int offsetForLine(List<int> starts, int line, int sourceLength) {
  if (line <= 1) return 0;
  final idx = line - 1;
  if (idx >= starts.length) return sourceLength;
  return starts[idx];
}

int lineEndOffset(String source, List<int> starts, int line) {
  final idx = line - 1;
  if (idx < 0) return 0;
  if (idx + 1 < starts.length) {
    final nextStart = starts[idx + 1];
    return nextStart > 0 && source.codeUnitAt(nextStart - 1) == 0x0A
        ? nextStart - 1
        : nextStart;
  }
  return source.length;
}

int lineForOffset(List<int> starts, int offset) {
  var lo = 0;
  var hi = starts.length - 1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (starts[mid] <= offset) {
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return hi + 1;
}

int indentOfLine(String line) {
  var n = 0;
  while (n < line.length) {
    final c = line.codeUnitAt(n);
    if (c == 0x20) {
      n++;
    } else if (c == 0x09) {
      n += 2;
    } else {
      break;
    }
  }
  return n;
}

int computeBlockEndLine(List<String> lines, int startLine) {
  if (startLine < 1 || startLine > lines.length) return startLine;
  final headerIndent = indentOfLine(lines[startLine - 1]);
  var lastBodyLine = startLine;
  for (var ln = startLine + 1; ln <= lines.length; ln++) {
    final raw = lines[ln - 1];
    if (raw.trim().isEmpty) continue;
    final ind = indentOfLine(raw);
    if (ind <= headerIndent) break;
    lastBodyLine = ln;
  }
  return lastBodyLine;
}

bool isIdentChar(int c) =>
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    (c >= 0x30 && c <= 0x39) ||
    c == 0x5F;

bool isIdentStart(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F;
