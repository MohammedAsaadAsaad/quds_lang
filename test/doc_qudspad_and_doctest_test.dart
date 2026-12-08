import 'dart:convert';
import 'dart:io';

import 'package:quds/src/doc_html_site.dart';
import 'package:test/test.dart';

void main() {
  group('Package 9 — quds doc "Run in QudsPad" buttons & quds test --doc', () {
    test(
        'generateSearchableDocSite embeds QudsPad URLs & Run buttons for ```quds examples',
        () {
      final dir = Directory.systemTemp.createTempSync('quds_doc_pad_');
      try {
        final srcFile = File('${dir.path}/geometry.quds')..writeAsStringSync('''
/// Computes Euclidean distance squared between two points.
///
/// ```quds
/// d = distSq(0, 0, 3, 4)
/// assert d == 25
/// ```
distSq(x1: int, y1: int, x2: int, y2: int) -> int:
  dx = x2 - x1
  dy = y2 - y1
  return dx * dx + dy * dy
''');
        final outDir = Directory('${dir.path}/site');
        generateSearchableDocSite([srcFile], outDir);

        final indexHtml = File('${outDir.path}/index.html').readAsStringSync();
        expect(indexHtml, contains('▶ Run in QudsPad'));
        expect(
          indexHtml,
          contains('https://mohammedasaadasaad.github.io/quds_lang/#code='),
        );

        final searchIndex = jsonDecode(
                File('${outDir.path}/search_index.json').readAsStringSync())
            as List;
        final sym = searchIndex.single as Map<String, dynamic>;
        final examples = (sym['examples'] as List).cast<Map<String, dynamic>>();
        expect(examples.length, equals(1));
        final padUrl = examples.single['qudsPadUrl'] as String;
        final encoded = padUrl.split('#code=').last;
        var padded = encoded;
        while (padded.length % 4 != 0) {
          padded += '=';
        }
        final decoded = utf8.decode(base64Url.decode(padded));
        expect(decoded, contains('distSq(0, 0, 3, 4)'));
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test(
        'quds test --doc executes passing and failing ```quds doc examples via CLI',
        () {
      final dir = Directory.systemTemp.createTempSync('quds_doctest_cli_');
      try {
        final goodFile = File('${dir.path}/good.quds')..writeAsStringSync('''
/// Doubles a number.
///
/// ```quds
/// v = doubleIt(21)
/// assert v == 42
/// ```
doubleIt(n: int) -> int = n * 2
''');
        final passRes = Process.runSync(
          Platform.resolvedExecutable,
          [
            'run',
            '${Directory.current.path}/bin/quds.dart',
            'test',
            '--doc',
            goodFile.path,
          ],
          workingDirectory: dir.path,
        );
        expect(
          passRes.exitCode,
          0,
          reason: 'stdout:\n${passRes.stdout}\nstderr:\n${passRes.stderr}',
        );
        expect(passRes.stdout.toString(), contains('doubleIt'));
        expect(passRes.stdout.toString(), contains('Doc tests: 1/1 passed.'));

        final badFile = File('${dir.path}/bad.quds')..writeAsStringSync('''
/// Broken doc example.
///
/// ```quds
/// assert doubleIt(2) == 999
/// ```
doubleIt(n: int) -> int = n * 2
''');
        final failRes = Process.runSync(
          Platform.resolvedExecutable,
          [
            'run',
            '${Directory.current.path}/bin/quds.dart',
            'test',
            '--doc',
            badFile.path,
          ],
          workingDirectory: dir.path,
        );
        expect(failRes.exitCode, 1);
        expect(failRes.stderr.toString(), contains('doubleIt'));
        expect(failRes.stdout.toString(), contains('Doc tests: 0/1 passed.'));
      } finally {
        dir.deleteSync(recursive: true);
      }
    });
  });
}
