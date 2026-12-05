/// Runtime exceptions, policy violations, and internal control-flow signals
/// for the embedded Quds interpreter (zero `dart:io` imports).
library;

import '../source.dart';

/// One frame in an interpreted Quds call stack.
class QudsStackFrame {
  const QudsStackFrame({
    required this.functionName,
    required this.span,
    this.locals = const {},
  });

  final String functionName;
  final SourceSpan span;
  final Map<String, Object?> locals;

  Map<String, Object?> toJson() => {
        'functionName': functionName,
        'file': span.file,
        'line': span.line,
        'column': span.column,
      };

  @override
  String toString() =>
      '$functionName (${span.file}:${span.line}:${span.column})';
}

/// Computes the Levenshtein edit distance between two strings (case-insensitive
/// bias gives slight preference to exact-case typos).
int qudsLevenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  final prev = List<int>.generate(b.length + 1, (j) => j);
  final curr = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    curr[0] = i;
    final ca = a.codeUnitAt(i - 1);
    for (var j = 1; j <= b.length; j++) {
      final cost = ca == b.codeUnitAt(j - 1) ? 0 : 1;
      final del = prev[j] + 1;
      final ins = curr[j - 1] + 1;
      final sub = prev[j - 1] + cost;
      var m = del < ins ? del : ins;
      if (sub < m) m = sub;
      curr[j] = m;
    }
    for (var j = 0; j <= b.length; j++) {
      prev[j] = curr[j];
    }
  }
  return prev[b.length];
}

/// Returns up to [maxResults] closest candidate names to [target] within
/// [maxDistance] edit distance (or case-insensitive exact matches).
List<String> qudsSuggestSimilar(
  String target,
  Iterable<String> candidates, {
  int? maxDistance,
  int maxResults = 3,
}) {
  if (target.isEmpty) return const [];
  final lowerTarget = target.toLowerCase();
  final limit = maxDistance ??
      (target.length <= 3
          ? 1
          : target.length <= 7
              ? 2
              : 3);
  final seen = <String>{};
  final scored = <(String name, int dist)>[];
  for (final cand in candidates) {
    if (cand.isEmpty || cand == target || !seen.add(cand)) continue;
    final lowerCand = cand.toLowerCase();
    if (lowerCand == lowerTarget) {
      scored.add((cand, 0));
      continue;
    }
    if ((cand.length - target.length).abs() > limit) continue;
    final dist = qudsLevenshtein(lowerTarget, lowerCand);
    if (dist <= limit) {
      scored.add((cand, dist));
    }
  }
  if (scored.isEmpty) return const [];
  scored.sort((a, b) {
    final c = a.$2.compareTo(b.$2);
    if (c != 0) return c;
    return a.$1.compareTo(b.$1);
  });
  return [
    for (var i = 0; i < scored.length && i < maxResults; i++) scored[i].$1,
  ];
}

/// Runtime error raised while interpreting Quds code, always anchored to
/// original `.quds` source coordinates, with optional smart typo suggestions,
/// source code snippet, and local variable snapshot.
class QudsRuntimeException implements Exception {
  const QudsRuntimeException(
    this.message,
    this.span, {
    this.code = 'R100',
    this.stackFrames = const [],
    this.cause,
    this.suggestions = const [],
    this.sourceLine,
    this.localSnapshot = const {},
  });

  final String code;
  final String message;
  final SourceSpan span;
  final List<QudsStackFrame> stackFrames;
  final Object? cause;

  /// Closest identifier/member names suggested via Levenshtein distance.
  final List<String> suggestions;

  /// Exact source line where this error occurred (if available).
  final String? sourceLine;

  /// Snapshot of local variable values at the failure site (if available).
  final Map<String, Object?> localSnapshot;

  /// Returns a copy enriched with source line context, locals, or suggestions.
  QudsRuntimeException withContext({
    String? sourceCode,
    Map<String, Object?>? locals,
    List<String>? suggestions,
  }) {
    String? line = sourceLine;
    if (line == null && sourceCode != null && span.line >= 1) {
      final lines = sourceCode.split('\n');
      if (span.line <= lines.length) {
        line = lines[span.line - 1].replaceAll('\r', '');
      }
    }
    if (this is QudsPolicyViolationException) {
      return this;
    }
    return QudsRuntimeException(
      message,
      span,
      code: code,
      stackFrames: stackFrames,
      cause: cause,
      suggestions: suggestions ?? this.suggestions,
      sourceLine: line,
      localSnapshot: (locals != null && locals.isNotEmpty)
          ? Map<String, Object?>.unmodifiable(locals)
          : localSnapshot,
    );
  }

  /// Formats a developer-friendly diagnostic with source line caret (`^~~~`),
  /// "Did you mean?" / "هل تقصد؟" suggestions, local variable values, and stack trace.
  String formatDetailed({String? sourceCode, bool arabic = true}) {
    final buf = StringBuffer();
    buf.writeln('${span.file}:${span.line}:${span.column}: $code: $message');

    var line = sourceLine;
    if (line == null && sourceCode != null && span.line >= 1) {
      final lines = sourceCode.split('\n');
      if (span.line <= lines.length) {
        line = lines[span.line - 1].replaceAll('\r', '');
      }
    }
    if (line != null) {
      final lineNo = '${span.line}';
      final pad = ' ' * lineNo.length;
      final col = (span.column - 1).clamp(0, line.length);
      final caretLen = span.length > 1 ? span.length : 1;
      final caret = caretLen == 1 ? '^' : '^${'~' * (caretLen - 1)}';
      buf.writeln('$pad |');
      buf.writeln('$lineNo | $line');
      buf.writeln('$pad | ${' ' * col}$caret');
    }

    if (suggestions.isNotEmpty) {
      final list = suggestions.map((s) => '`$s`').join(', ');
      if (arabic) {
        buf.writeln('Hint / تلميح: Did you mean $list? / هل تقصد $list؟');
      } else {
        buf.writeln('Hint: Did you mean $list?');
      }
    }

    final mergedLocals = <String, Object?>{...localSnapshot};
    if (mergedLocals.isEmpty && stackFrames.isNotEmpty) {
      mergedLocals.addAll(stackFrames.last.locals);
    }
    if (mergedLocals.isNotEmpty) {
      final entries = mergedLocals.entries.take(10).map((e) {
        final raw = '${e.value}';
        final shown = raw.length > 48 ? '${raw.substring(0, 45)}...' : raw;
        return '${e.key} = $shown';
      }).join(', ');
      if (arabic) {
        buf.writeln('Locals / المتغيرات المحلية: $entries');
      } else {
        buf.writeln('Locals: $entries');
      }
    }

    for (final frame in stackFrames.reversed) {
      buf.writeln('  at $frame');
    }
    return buf.toString().trimRight();
  }

  @override
  String toString() {
    final buffer = StringBuffer(
        '${span.file}:${span.line}:${span.column}: $code: $message');
    if (sourceLine != null) {
      final lineNo = '${span.line}';
      final pad = ' ' * lineNo.length;
      final col = (span.column - 1).clamp(0, sourceLine!.length);
      final caretLen = span.length > 1 ? span.length : 1;
      final caret = caretLen == 1 ? '^' : '^${'~' * (caretLen - 1)}';
      buffer.write('\n$lineNo | $sourceLine');
      buffer.write('\n$pad | ${' ' * col}$caret');
    }
    for (final frame in stackFrames.reversed) {
      buffer.write('\n  at $frame');
    }
    return buffer.toString();
  }
}

/// Specific policy boundary violated during interpreted execution.
enum QudsPolicyViolationKind {
  stepLimit,
  timeout,
  callDepth,
  collectionLimit,
  stringLimit,
  memoryLimit,
  loopLimit,
  outputLimit,
  primitiveLimit,
  libraryDenied,
  featureDisabled,
  permissionDenied,
  interceptDenied,
  stopped,
}

/// Thrown when interpreted Quds code exceeds a configured resource guard,
/// tries to use a disabled feature/library, or is denied by a host interceptor.
class QudsPolicyViolationException extends QudsRuntimeException {
  const QudsPolicyViolationException(
    this.kind,
    super.message,
    super.span, {
    super.stackFrames = const [],
    this.capability,
    this.detail,
  }) : super(code: 'P100');

  final QudsPolicyViolationKind kind;
  final String? capability;
  final Object? detail;
}

/// Thrown when a `to Type` conversion fails in interpreted Quds code.
class QudsConversionError implements Exception {
  const QudsConversionError(this.message);
  final String message;

  @override
  String toString() => 'ConversionError: $message';
}

// ---------------------------------------------------------------------------
// Internal control-flow signals (caught inside the evaluator, never exposed).
// ---------------------------------------------------------------------------

class ReturnSignal {
  const ReturnSignal(this.value);
  final Object? value;
}

class BreakSignal {
  const BreakSignal({this.label, this.value, this.hasValue = false});
  final String? label;
  final Object? value;
  final bool hasValue;
}

class ContinueSignal {
  const ContinueSignal({this.label});
  final String? label;
}

class ResultSignal {
  const ResultSignal(this.value);
  final Object? value;
}

class PropagateErrorSignal {
  const PropagateErrorSignal(this.errorResult);
  final Object? errorResult;
}

class QudsThrownValue implements Exception {
  const QudsThrownValue(this.value, this.span, this.stackFrames);
  final Object? value;
  final SourceSpan span;
  final List<QudsStackFrame> stackFrames;

  @override
  String toString() => '$value';
}
