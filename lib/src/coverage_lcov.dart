import 'dart:io';

import 'ast.dart';
import 'interpreter/policy.dart';
import 'interpreter/session.dart';
import 'lexer.dart';
import 'parser.dart';

/// Per-file line coverage metrics collected from executing Quds code/tests.
class QudsFileCoverage {
  const QudsFileCoverage({
    required this.filePath,
    required this.lineHits,
  });

  final String filePath;

  /// Map of 1-indexed executable source line -> hit count (`0` means uncovered).
  final Map<int, int> lineHits;

  int get linesFound => lineHits.length;
  int get linesHit => lineHits.values.where((c) => c > 0).length;
  double get percent =>
      linesFound == 0 ? 100.0 : (linesHit * 100.0) / linesFound;
}

/// Collects executable line numbers from a Quds AST and records runtime hit
/// counts by running [source] through [QudsSession] with statement interception.
Future<QudsFileCoverage> collectQudsFileCoverage(
  String source, {
  required String filePath,
  bool invokeMainIfPresent = true,
}) async {
  final tokens = const Lexer().tokenize(source, file: filePath);
  final program = Parser(tokens).parse();

  final executableLines = <int>{};
  var hasMain = false;
  var hasTests = false;

  void collectStmtLines(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is ImportDeclaration) continue;
      if (s is FunctionDeclaration) {
        if (s.name == 'main') hasMain = true;
        if (s.body != null) {
          collectStmtLines(s.body!);
        } else if (s.expressionBody != null) {
          executableLines.add(s.span.line);
        }
        continue;
      }
      if (s is ClassDeclaration) {
        for (final m in s.methods) {
          if (m.body != null) {
            collectStmtLines(m.body!);
          } else if (m.expressionBody != null) {
            executableLines.add(m.span.line);
          }
        }
        continue;
      }
      if (s is TestDeclaration) {
        hasTests = true;
        collectStmtLines(s.body);
        continue;
      }
      executableLines.add(s.span.line);
      switch (s) {
        case IfStatement(:final thenBody, :final elseBody):
          collectStmtLines(thenBody);
          collectStmtLines(elseBody);
        case ForStatement(:final body, :final elseBody):
          collectStmtLines(body);
          collectStmtLines(elseBody);
        case WhileStatement(:final body, :final elseBody):
          collectStmtLines(body);
          collectStmtLines(elseBody);
        case TryStatement(:final body, :final catches, :final finallyBody):
          collectStmtLines(body);
          for (final c in catches) {
            collectStmtLines(c.body);
          }
          if (finallyBody.isNotEmpty) collectStmtLines(finallyBody);
        default:
          break;
      }
    }
  }

  collectStmtLines(program.statements);

  final hitCounts = <int, int>{
    for (final line in executableLines.toList()..sort()) line: 0,
  };

  final session = QudsSession(
    policy: QudsExecutionPolicy.standard(
      maxSteps: 5000000,
      onStatementIntercept: (event) {
        if (event.span.file == filePath &&
            hitCounts.containsKey(event.span.line)) {
          hitCounts[event.span.line] = hitCounts[event.span.line]! + 1;
        }
        return const QudsInterceptDecision.allow();
      },
    ),
  );

  try {
    final execSource = (invokeMainIfPresent && hasMain && !hasTests)
        ? '$source\nmain()\n'
        : source;
    await session.run(execSource, file: filePath, preferBytecode: false);
  } finally {
    await session.dispose();
  }

  return QudsFileCoverage(filePath: filePath, lineHits: hitCounts);
}

/// Formats one or more [QudsFileCoverage] entries into standard LCOV format
/// (`coverage/lcov.info`) compatible with `genhtml`, Codecov, and VS Code.
String formatLcovReport(List<QudsFileCoverage> files) {
  final buf = StringBuffer();
  for (final file in files) {
    buf.writeln('TN:');
    buf.writeln('SF:${file.filePath}');
    final lines = file.lineHits.keys.toList()..sort();
    for (final line in lines) {
      buf.writeln('DA:$line,${file.lineHits[line]}');
    }
    buf.writeln('LF:${file.linesFound}');
    buf.writeln('LH:${file.linesHit}');
    buf.writeln('end_of_record');
  }
  return buf.toString();
}

/// Writes [files] to [outputPath] (creating parent directories as needed).
File writeLcovFile(List<QudsFileCoverage> files, String outputPath) {
  final out = File(outputPath);
  out.parent.createSync(recursive: true);
  out.writeAsStringSync(formatLcovReport(files));
  return out;
}

/// Returns a concise human-readable coverage summary table.
String formatCoverageSummary(List<QudsFileCoverage> files) {
  final buf = StringBuffer();
  var totalFound = 0;
  var totalHit = 0;
  for (final f in files) {
    totalFound += f.linesFound;
    totalHit += f.linesHit;
    buf.writeln(
      '  ${f.filePath}: ${f.linesHit}/${f.linesFound} lines (${f.percent.toStringAsFixed(1)}%)',
    );
  }
  final totalPct = totalFound == 0 ? 100.0 : (totalHit * 100.0) / totalFound;
  buf.writeln(
    'Total coverage: $totalHit/$totalFound lines (${totalPct.toStringAsFixed(1)}%)',
  );
  return buf.toString();
}

String _escapeCoverageHtml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Renders a self-contained dark-mode HTML coverage report highlighting
/// covered lines in green and uncovered executable lines in red.
String renderCoverageHtml(
  List<QudsFileCoverage> files, {
  Map<String, String>? sources,
}) {
  var totalFound = 0;
  var totalHit = 0;
  for (final f in files) {
    totalFound += f.linesFound;
    totalHit += f.linesHit;
  }
  final totalPct = totalFound == 0 ? 100.0 : (totalHit * 100.0) / totalFound;

  final buf = StringBuffer()
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html lang="en"><head><meta charset="utf-8">')
    ..writeln('<title>Quds Line Coverage Report</title>')
    ..writeln('<style>')
    ..writeln(
        'body{font-family:ui-monospace,SFMono-Regular,Menlo,monospace;background:#0f1117;color:#e6edf3;margin:0;padding:24px;}')
    ..writeln(
        '.header{display:flex;justify-content:space-between;align-items:center;border-bottom:1px solid #2b313c;padding-bottom:16px;margin-bottom:20px;}')
    ..writeln(
        '.badge{background:#1f6feb;color:#fff;padding:6px 12px;border-radius:999px;font-weight:700;}')
    ..writeln(
        '.file-card{background:#161b22;border:1px solid #30363d;border-radius:10px;margin-bottom:20px;overflow:hidden;}')
    ..writeln(
        '.file-title{padding:10px 14px;background:#1c2128;border-bottom:1px solid #30363d;display:flex;justify-content:space-between;font-weight:600;}')
    ..writeln(
        '.bar{height:6px;background:#21262d;width:100%;}.bar-fill{height:100%;background:#3fb950;}')
    ..writeln(
        'table{width:100%;border-collapse:collapse;font-size:13px;line-height:1.5;}')
    ..writeln(
        'td{padding:1px 10px;vertical-align:top;white-space:pre;}.ln{width:44px;text-align:right;color:#8b949e;user-select:none;}.hits{width:54px;text-align:right;color:#8b949e;}')
    ..writeln(
        'tr.hit{background:rgba(46,160,67,0.18);}tr.hit .hits{color:#3fb950;font-weight:700;}')
    ..writeln(
        'tr.miss{background:rgba(248,81,73,0.22);}tr.miss .hits{color:#f85149;font-weight:700;}')
    ..writeln('</style></head><body>')
    ..writeln('<div class="header">')
    ..writeln('  <h1>Quds Coverage Report</h1>')
    ..writeln(
        '  <span class="badge">${totalPct.toStringAsFixed(1)}% ($totalHit / $totalFound lines)</span>')
    ..writeln('</div>');

  for (final f in files) {
    final pct = f.percent.toStringAsFixed(1);
    final src = sources?[f.filePath] ??
        (File(f.filePath).existsSync()
            ? File(f.filePath).readAsStringSync()
            : null);
    final srcLines = src?.split('\n') ?? const <String>[];
    final maxLine = srcLines.isNotEmpty
        ? srcLines.length
        : (f.lineHits.isEmpty
            ? 0
            : f.lineHits.keys.reduce((a, b) => a > b ? a : b));

    buf
      ..writeln('<div class="file-card">')
      ..writeln(
          '  <div class="file-title"><span>${_escapeCoverageHtml(f.filePath)}</span><span>${f.linesHit}/${f.linesFound} ($pct%)</span></div>')
      ..writeln(
          '  <div class="bar"><div class="bar-fill" style="width:$pct%"></div></div>')
      ..writeln('  <table>');

    for (var ln = 1; ln <= maxLine; ln++) {
      final hits = f.lineHits[ln];
      final cls = hits == null ? '' : (hits > 0 ? 'hit' : 'miss');
      final hitLabel = hits == null ? '' : (hits > 0 ? '×$hits' : '0');
      final code =
          ln <= srcLines.length ? _escapeCoverageHtml(srcLines[ln - 1]) : '';
      buf.writeln(
          '    <tr class="$cls"><td class="ln">$ln</td><td class="hits">$hitLabel</td><td>$code</td></tr>');
    }

    buf
      ..writeln('  </table>')
      ..writeln('</div>');
  }

  buf.writeln('</body></html>');
  return buf.toString();
}

/// Writes the HTML coverage report for [files] to [outputPath].
File writeCoverageHtmlFile(
  List<QudsFileCoverage> files,
  String outputPath, {
  Map<String, String>? sources,
}) {
  final out = File(outputPath);
  out.parent.createSync(recursive: true);
  out.writeAsStringSync(renderCoverageHtml(files, sources: sources));
  return out;
}
