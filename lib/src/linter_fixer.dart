import 'linter.dart';

/// A single source edit applied by [autoFixLintIssues].
class QudsLintAutoFix {
  const QudsLintAutoFix({
    required this.rule,
    required this.line,
    required this.description,
  });

  final String rule;
  final int line;
  final String description;
}

/// Output of running safe automatic lint fixes on a Quds source file.
class QudsLintFixResult {
  const QudsLintFixResult({
    required this.source,
    required this.appliedFixes,
    required this.remainingDiagnostics,
  });

  final String source;
  final List<QudsLintAutoFix> appliedFixes;
  final List<QudsLintDiagnostic> remainingDiagnostics;

  bool get changed => appliedFixes.isNotEmpty;
}

/// Automatically applies safe, semantics-preserving fixes for lint findings:
/// - `prefer_immutable`: removes redundant `var ` keyword on never-reassigned bindings.
/// - `unused_import`: removes unused `use "..." as prefix` lines.
/// - `unreachable_code`: removes dead statements immediately after `return`/`break`/`continue`/`throw`.
QudsLintFixResult autoFixLintIssues(
  String source, {
  String file = '<input>',
  QudsLintConfig config = const QudsLintConfig(),
}) {
  final diagnostics = lintQudsSource(source, file: file, config: config);
  if (diagnostics.isEmpty) {
    return QudsLintFixResult(
      source: source,
      appliedFixes: const [],
      remainingDiagnostics: const [],
    );
  }

  final lines = source.split('\n');
  final linesToRemove = <int>{};
  final applied = <QudsLintAutoFix>[];

  // Process bottom-up so line numbers remain stable during inspection.
  final sorted = List<QudsLintDiagnostic>.from(diagnostics)
    ..sort((a, b) => b.line.compareTo(a.line));

  for (final d in sorted) {
    final idx = d.line - 1;
    if (idx < 0 || idx >= lines.length) continue;
    final currentLine = lines[idx];

    if (d.rule == 'prefer_immutable') {
      final fixed = currentLine.replaceFirstMapped(
        RegExp(r'^(\s*)var\s+'),
        (m) => m.group(1)!,
      );
      if (fixed != currentLine) {
        lines[idx] = fixed;
        applied.add(QudsLintAutoFix(
          rule: d.rule,
          line: d.line,
          description: 'Removed redundant `var` keyword.',
        ));
      }
    } else if (d.rule == 'unused_import') {
      if (currentLine.trimLeft().startsWith('use ')) {
        linesToRemove.add(idx);
        applied.add(QudsLintAutoFix(
          rule: d.rule,
          line: d.line,
          description: 'Removed unused import.',
        ));
      }
    } else if (d.rule == 'unreachable_code') {
      linesToRemove.add(idx);
      applied.add(QudsLintAutoFix(
        rule: d.rule,
        line: d.line,
        description: 'Removed unreachable statement.',
      ));
    } else if (d.rule == 'prefer_value_class') {
      final fixed = currentLine.replaceFirstMapped(
        RegExp(r'^(\s*)class(\s+\w+)'),
        (m) => '${m.group(1)}value class${m.group(2)}',
      );
      if (fixed != currentLine) {
        lines[idx] = fixed;
        applied.add(QudsLintAutoFix(
          rule: d.rule,
          line: d.line,
          description: 'Converted immutable data class to `value class`.',
        ));
      }
    } else if (d.rule == 'prefer_if_let') {
      final m = RegExp(
        r'^(\s*)if\s+([A-Za-z_]\w*)\.([A-Za-z_]\w*)\s*!=\s*null\s*:(.*)$',
      ).firstMatch(currentLine);
      if (m != null) {
        final indent = m.group(1)!;
        final obj = m.group(2)!;
        final prop = m.group(3)!;
        final tail = m.group(4)!;
        final exprRe = RegExp(
          '(?<![A-Za-z0-9_\\.])${RegExp.escape(obj)}\\.${RegExp.escape(prop)}(?![A-Za-z0-9_])',
        );
        if (tail.trim().isNotEmpty) {
          lines[idx] =
              '${indent}if let $prop = $obj.$prop:${tail.replaceAll(exprRe, prop)}';
        } else {
          lines[idx] = '${indent}if let $prop = $obj.$prop:';
          for (var j = idx + 1; j < lines.length; j++) {
            final bodyLine = lines[j];
            if (bodyLine.trim().isEmpty) continue;
            final bodyIndent = bodyLine.length - bodyLine.trimLeft().length;
            if (bodyIndent <= indent.length) break;
            lines[j] = bodyLine.replaceAll(exprRe, prop);
          }
        }
        applied.add(QudsLintAutoFix(
          rule: d.rule,
          line: d.line,
          description: 'Rewrote null check to `if let $prop = $obj.$prop:`.',
        ));
      }
    }
  }

  if (applied.isEmpty) {
    return QudsLintFixResult(
      source: source,
      appliedFixes: const [],
      remainingDiagnostics: diagnostics,
    );
  }

  final kept = <String>[
    for (var i = 0; i < lines.length; i++)
      if (!linesToRemove.contains(i)) lines[i],
  ];
  final updated = kept.join('\n');
  applied.sort((a, b) => a.line.compareTo(b.line));
  final remaining = lintQudsSource(updated, file: file, config: config);
  return QudsLintFixResult(
    source: updated,
    appliedFixes: applied,
    remainingDiagnostics: remaining,
  );
}
