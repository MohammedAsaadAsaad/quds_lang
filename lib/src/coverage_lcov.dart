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
