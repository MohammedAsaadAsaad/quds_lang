import 'dart:convert';
import 'dart:math' as math;

import 'source.dart';

/// Rust-grade rich diagnostic formatter supporting multi-line source snippets,
/// caret highlights, targeted fix-it hints, ANSI colors, and `--format=json`.
class QudsRichDiagnostic {
  const QudsRichDiagnostic({
    required this.code,
    required this.severity,
    required this.message,
    required this.span,
    this.suggestion,
    this.helpUrl,
  });

  final String code;
  final String severity;
  final String message;
  final SourceSpan span;
  final String? suggestion;
  final String? helpUrl;

  factory QudsRichDiagnostic.fromCompilerException(
    CompilerException error, {
    String? sourceLine,
  }) =>
      QudsRichDiagnostic(
        code: error.code,
        severity: 'error',
        message: error.message,
        span: error.span,
        suggestion: suggestFixForCompilerError(
          error.code,
          error.message,
          sourceLine: sourceLine,
        ),
      );

  Map<String, Object?> toJson() => {
        'code': code,
        'severity': severity,
        'message': message,
        'file': span.file,
        'line': span.line,
        'column': span.column,
        'length': span.length,
        if (suggestion != null) 'suggestion': suggestion,
        if (helpUrl != null) 'helpUrl': helpUrl,
      };
}

/// Suggests an actionable fix hint based on Quds compiler error [code] & [message].
String? suggestFixForCompilerError(
  String code,
  String message, {
  String? sourceLine,
}) {
  final lower = message.toLowerCase();
  if (code == 'E308' || lower.contains('nullable value')) {
    return 'Check for null first (`if x == null: return ...`), use `?.`, or provide a fallback with `??`.';
  }
  if (code == 'E202' || lower.contains('immutable')) {
    return 'Declare the variable with `var` if it needs to be reassigned.';
  }
  if (code == 'E203' || lower.contains('shadow')) {
    return 'Use `shadow name = ...` if you intentionally want to shadow an outer binding.';
  }
  if (code == 'E300' && lower.contains('to')) {
    return 'Use explicit conversion `value to Type` or safe conversion `value to? Type`.';
  }
  if (lower.contains('unexpected character: {') ||
      lower.contains('unexpected character: ;')) {
    return 'Quds uses `:` with indentation instead of braces `{}` and does not require semicolons `;`.';
  }
  if (sourceLine != null && sourceLine.contains('import ')) {
    return 'In Quds, library imports use `use "uri" as alias` instead of `import`.';
  }
  return null;
}

/// Renders a Rust-style multi-line diagnostic snippet with surrounding context.
String renderRustStyleDiagnostic(
  QudsRichDiagnostic diag,
  String source, {
  bool color = false,
}) {
  final red = color ? '\x1b[1;31m' : '';
  final yellow = color ? '\x1b[1;33m' : '';
  final cyan = color ? '\x1b[36m' : '';
  final green = color ? '\x1b[1;32m' : '';
  final bold = color ? '\x1b[1m' : '';
  final reset = color ? '\x1b[0m' : '';

  final sevColor = diag.severity == 'warning' ? yellow : red;
  final lines = source.split('\n');
  final maxLineIdx = lines.isEmpty ? 0 : lines.length - 1;
  final lineIdx = (diag.span.line - 1).clamp(0, maxLineIdx).toInt();
  final startIdx = math.max(0, lineIdx - 1);
  final endIdx = math.min(maxLineIdx, lineIdx + 1);
  final gutterW = '${endIdx + 1}'.length;

  final buf = StringBuffer();
  buf.writeln(
      '$sevColor${diag.severity}[${diag.code}]$reset: $bold${diag.message}$reset');
  buf.writeln(
      '${' ' * gutterW}$cyan-->$reset ${diag.span.file}:${diag.span.line}:${diag.span.column}');
  buf.writeln('${' ' * gutterW} $cyan|$reset');

  for (var i = startIdx; i <= endIdx; i++) {
    final numStr = '${i + 1}'.padLeft(gutterW);
    final lineText = lines[i].endsWith('\r')
        ? lines[i].substring(0, lines[i].length - 1)
        : lines[i];
    buf.writeln('$cyan$numStr |$reset $lineText');
    if (i == lineIdx) {
      final col = math.max(1, diag.span.column);
      final caretLen = math.max(1, diag.span.length);
      final pad = ' ' * (col - 1);
      final carets = '^' * caretLen;
      buf.writeln('${' ' * gutterW} $cyan|$reset $pad$sevColor$carets$reset');
    }
  }
  buf.writeln('${' ' * gutterW} $cyan|$reset');

  final lineText = lineIdx < lines.length ? lines[lineIdx] : null;
  final hint = diag.suggestion ??
      suggestFixForCompilerError(diag.code, diag.message, sourceLine: lineText);
  if (hint != null) {
    buf.writeln('${' ' * gutterW} $green= help:$reset $hint');
  }
  return buf.toString();
}

/// Encodes a list of rich diagnostics into machine-readable JSON (`--format=json`).
String formatRichDiagnosticsJson(List<QudsRichDiagnostic> diagnostics) =>
    const JsonEncoder.withIndent('  ')
        .convert({'diagnostics': diagnostics.map((d) => d.toJson()).toList()});
