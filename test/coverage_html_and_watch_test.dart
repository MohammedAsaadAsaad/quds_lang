import 'dart:io';

import 'package:quds/src/coverage_lcov.dart';
import 'package:test/test.dart';

void main() {
  group('Package 8 — HTML Line Coverage & quds test --watch/--html', () {
    test(
        'renderCoverageHtml highlights hit lines in green and missed lines in red',
        () async {
      const source = '''
classify(n: int) -> String:
  if n > 0:
    return "positive"
  return "non-positive"

test "only positive branch":
  expect(classify(5), equals("positive"))
''';
      final cov = await collectQudsFileCoverage(source, filePath: 'demo.quds');
      final html = renderCoverageHtml([cov], sources: {'demo.quds': source});
      expect(html, contains('Quds Coverage Report'));
      expect(html, contains('demo.quds'));
      expect(html, contains('class="hit"'));
      expect(html, contains('class="miss"'));
      expect(html, contains('return &quot;positive&quot;'));
      expect(html, contains('return &quot;non-positive&quot;'));
    });

    test(
        'quds test --coverage --html writes both lcov.info and colorized HTML report',
        () {
      final dir = Directory.systemTemp.createTempSync('quds_cov_html_');
      try {
        final testFile = File('${dir.path}/sample_test.quds')
          ..writeAsStringSync('''
score(x: int) -> int:
  if x > 10:
    return x * 2
  return x

test "high score":
  expect(score(20), equals(40))
''');
        final lcovOut = '${dir.path}/cov/lcov.info';
        final htmlOut = '${dir.path}/cov/index.html';
        final res = Process.runSync(
          Platform.resolvedExecutable,
          [
            'run',
            '${Directory.current.path}/bin/quds.dart',
            'test',
            '--coverage=$lcovOut',
            '--html=$htmlOut',
            testFile.path,
          ],
          workingDirectory: dir.path,
        );
        expect(
          res.exitCode,
          0,
          reason: 'stdout:\n${res.stdout}\nstderr:\n${res.stderr}',
        );
        expect(File(lcovOut).existsSync(), isTrue);
        expect(File(htmlOut).existsSync(), isTrue);
        final html = File(htmlOut).readAsStringSync();
        expect(html, contains('Quds Coverage Report'));
        expect(html, contains('class="hit"'));
        expect(html, contains('class="miss"'));
      } finally {
        dir.deleteSync(recursive: true);
      }
    });
  });
}
