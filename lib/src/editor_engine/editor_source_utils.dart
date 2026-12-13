/// Shared pure-Dart source-offset, indentation, and AST parse helpers
/// for Quds editor engine modules.
library;

import '../ast.dart';
import '../lexer.dart';
import '../parser.dart';

typedef QudsDetailedParseResult = ({
  Program? program,
  List<CompilerException> parserErrors,
  CompilerException? fatalError,
});

final Map<String, List<Token>?> _tokenCache = {};
final Map<(bool, String), QudsDetailedParseResult> _detailedParseCache = {};
const int _maxAstParseCacheEntries = 128;

/// Returns `true` when [path] belongs to an installed third-party package under
/// `packages/...` (which stays resolvable via `use` imports but should not be
/// re-linted or scanned as user source on every edit).
bool isExternalPackageWorkspacePath(String path) {
  final norm = path.replaceAll('\\', '/');
  return norm.startsWith('packages/') || norm.contains('/packages/');
}

List<Token>? tryTokenizeQudsSource(String source, String file) {
  if (_tokenCache.containsKey(source)) {
    final hit = _tokenCache.remove(source);
    _tokenCache[source] = hit;
    return hit;
  }
  List<Token>? tokens;
  try {
    tokens = const Lexer().tokenize(source, file: file);
  } catch (_) {
    tokens = null;
  }
  if (_tokenCache.length >= _maxAstParseCacheEntries) {
    _tokenCache.remove(_tokenCache.keys.first);
  }
  _tokenCache[source] = tokens;
  return tokens;
}

QudsDetailedParseResult tryParseQudsSourceDetailed(
  String source,
  String file, {
  bool partial = true,
}) {
  final key = (partial, source);
  final existing = _detailedParseCache.remove(key);
  if (existing != null) {
    _detailedParseCache[key] = existing;
    return existing;
  }
  Program? parsed;
  List<CompilerException> parserErrors = const [];
  CompilerException? fatalError;
  try {
    final tokens =
        _tokenCache[source] ?? const Lexer().tokenize(source, file: file);
    if (!_tokenCache.containsKey(source)) {
      if (_tokenCache.length >= _maxAstParseCacheEntries) {
        _tokenCache.remove(_tokenCache.keys.first);
      }
      _tokenCache[source] = tokens;
    }
    final parser = Parser(tokens);
    parsed = parser.parse(partial: partial);
    if (parser.errors.isNotEmpty) {
      parserErrors = List<CompilerException>.unmodifiable(parser.errors);
    }
  } on CompilerException catch (err) {
    fatalError = err;
  }
  final result = (
    program: parsed,
    parserErrors: parserErrors,
    fatalError: fatalError,
  );
  if (_detailedParseCache.length >= _maxAstParseCacheEntries) {
    _detailedParseCache.remove(_detailedParseCache.keys.first);
  }
  _detailedParseCache[key] = result;
  return result;
}

Program? tryParseQudsSource(
  String source,
  String file, {
  bool partial = true,
}) {
  return tryParseQudsSourceDetailed(source, file, partial: partial).program;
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
