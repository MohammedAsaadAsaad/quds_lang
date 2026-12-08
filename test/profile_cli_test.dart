import 'dart:convert';
import 'dart:io';

import 'package:quds/src/profile_report.dart';
import 'package:test/test.dart';

void main() {
  group('Point 5 — quds profile (CPU/memory flamegraph & JSON)', () {
    test(
        'QudsProfileReport captures hot .quds lines, call trees, folded stacks, JSON, and interactive HTML flamegraph',
        () async {
      const source = '''
fib(n: int) -> int:
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

main() -> void:
  val = fib(10)
  print("fib={val}")
''';
      final report = await QudsProfileReport.profileSource(
        source,
        file: 'fib_bench.quds',
        runs: 2,
        rssBeforeBytes: 1000000,
        readRssBytes: () => 1120000,
      );

      expect(report.runs, equals(2));
      expect(report.totalCalls, greaterThan(10));
      expect(report.hotLines, isNotEmpty);
      expect(report.rssDeltaBytes, equals(120000));
      expect(report.printedLines, equals(['fib=55']));

      final json = report.toJson();
      expect(json['schema'], equals('quds.profile.v1'));
      expect(json['file'], equals('fib_bench.quds'));
      expect((json['hotLines'] as List), isNotEmpty);
      expect((json['foldedStacks'] as List), isNotEmpty);

      final folded = report.toFoldedStacks();
      expect(folded, contains('fib (fib_bench.quds:'));

      final html = report.toFlamegraphHtml();
      expect(html, contains('<!doctype html>'));
      expect(html, contains('<svg id="flame"'));
      expect(html, contains('fib_bench.quds'));

      final term = report.formatTerminalReport();
      expect(term, contains('Quds Profile Report — fib_bench.quds'));
      expect(term, contains('Top Hot Lines (.quds):'));
    });

    test(
        'CLI `quds profile` emits valid JSON and writes interactive flamegraph HTML',
        () async {
      final tmp = await Directory.systemTemp.createTemp('quds_profile_cli_');
      try {
        final script = File('${tmp.path}/sample.quds');
        final flameHtml = '${tmp.path}/flame.html';
        await script.writeAsString('''
work(n: int) -> int:
  var s = 0
  for i in 1..n:
    s += i * i
  return s

main() -> void:
  print(work(50))
''');

        final res = await Process.run(
          Platform.resolvedExecutable,
          [
            'run',
            'bin/quds.dart',
            'profile',
            script.path,
            '--format=json',
            '--flamegraph=$flameHtml',
          ],
        );
        expect(res.exitCode, 0, reason: '${res.stderr}');
        final parsed = jsonDecode('${res.stdout}') as Map<String, Object?>;
        expect(parsed['schema'], equals('quds.profile.v1'));
        expect((parsed['hotLines'] as List), isNotEmpty);
        expect(File(flameHtml).existsSync(), isTrue);
        expect(File(flameHtml).readAsStringSync(), contains('<svg id="flame"'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });
  });
}
