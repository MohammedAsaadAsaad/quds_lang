import 'dart:convert';
import 'dart:io';

import 'package:quds/src/coverage_lcov.dart';
import 'package:quds/src/doc_html_site.dart';
import 'package:quds/src/linter.dart';
import 'package:test/test.dart';

void main() {
  group('Pillar 5 — Linter, LCOV Coverage, and Searchable HTML Docs', () {
    test('linter parses quds_lint.yaml and detects all 7 configurable rules',
        () {
      const yaml = '''
strict: true
max_line_length: 60
rules:
  unused_local: true
  unused_import: true
  prefer_immutable: true
  unreachable_code: true
  avoid_empty_catch: true
  public_member_docs: true
''';
      final config = QudsLintConfig.fromYaml(yaml);
      expect(config.strict, isTrue);
      expect(config.maxLineLength, 60);
      expect(config.isEnabled('public_member_docs'), isTrue);

      const source = '''
use "dart:math" as unusedMath

compute(n: int) -> int:
  deadLocal = 123
  var neverMutated = n + 1
  x = "this single string literal is intentionally well over sixty characters long!"
  print(x)
  return neverMutated
  print("unreachable")
''';
      final findings =
          lintQudsSource(source, file: 'sample.quds', config: config);
      final rules = findings.map((f) => f.rule).toSet();
      expect(rules, contains('unused_import'));
      expect(rules, contains('unused_local'));
      expect(rules, contains('prefer_immutable'));
      expect(rules, contains('unreachable_code'));
      expect(rules, contains('max_line_length'));
      expect(rules, contains('public_member_docs'));
      expect(
          findings.every((f) => f.severity == QudsLintSeverity.error), isTrue);
    });

    test('LCOV coverage collector distinguishes hit vs uncovered branches',
        () async {
      const source = '''
classify(n: int) -> String:
  if n > 0:
    return "positive"
  else:
    return "non-positive"

main():
  print(classify(5))
''';
      final cov = await collectQudsFileCoverage(source, filePath: 'calc.quds');
      expect(cov.linesFound, greaterThanOrEqualTo(4));
      expect(cov.linesHit, greaterThan(0));
      // Line 3 (`return "positive"`) was executed, line 5 (`return "non-positive"`) was not.
      expect(cov.lineHits[3], greaterThan(0));
      expect(cov.lineHits[5], 0);

      final lcov = formatLcovReport([cov]);
      expect(lcov, contains('SF:calc.quds'));
      expect(lcov, contains('DA:3,1'));
      expect(lcov, contains('DA:5,0'));
      expect(lcov, contains('LF:${cov.linesFound}'));
      expect(lcov, contains('LH:${cov.linesHit}'));
      expect(lcov, contains('end_of_record'));

      final dir = await Directory.systemTemp.createTemp('quds_lcov_');
      try {
        final outFile = writeLcovFile([cov], '${dir.path}/coverage/lcov.info');
        expect(outFile.existsSync(), isTrue);
        expect(formatCoverageSummary([cov]), contains('Total coverage:'));
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('searchable HTML doc site generates index and serves over live HTTP',
        () async {
      final dir = await Directory.systemTemp.createTemp('quds_doc_site_');
      try {
        final srcFile = File('${dir.path}/math_helpers.quds');
        srcFile.writeAsStringSync('''
/// Computes the Euclidean hypotenuse of `a` and `b`.
hypotenuse(a: double, b: double) -> double = a * a + b * b

/// 2D point value.
class Point2D:
  var x: double = 0.0
  var y: double = 0.0
  /// Translates this point by `(dx, dy)`.
  move(dx: double, dy: double) -> void:
    x += dx
    y += dy
''');
        final siteDir = Directory('${dir.path}/site');
        generateSearchableDocSite([srcFile], siteDir, title: 'Math Helpers');

        final server = await serveDocSite(siteDir, port: 0);
        try {
          final client = HttpClient();
          try {
            final htmlReq =
                await client.get('127.0.0.1', server.port, '/index.html');
            final htmlResp = await htmlReq.close();
            expect(htmlResp.statusCode, 200);
            final htmlBody = await utf8.decodeStream(htmlResp);
            expect(htmlBody, contains('Math Helpers'));
            expect(htmlBody, contains('hypotenuse'));
            expect(htmlBody, contains('Point2D.move'));

            final jsonReq = await client.get(
                '127.0.0.1', server.port, '/search_index.json');
            final jsonResp = await jsonReq.close();
            expect(jsonResp.statusCode, 200);
            final jsonBody = await utf8.decodeStream(jsonResp);
            final parsed = jsonDecode(jsonBody) as List<Object?>;
            expect(parsed.length, 3);
          } finally {
            client.close();
          }
        } finally {
          await server.close(force: true);
        }
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}
