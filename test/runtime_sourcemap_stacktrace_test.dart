import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'mapStackMulti maps frames across multiple files, file:// URIs, nearest lines, and unmangles names',
      () {
    final mapA = encodeSourceMap('pricing.dart', 'lib/pricing.quds', [
      (10, const SourceSpan(3, 5, 10, file: 'lib/pricing.quds')),
    ]);
    final mapAData = jsonDecode(mapA) as Map<String, Object?>;
    mapAData['x_qudsNames'] = {'_q_discount': 'discount'};

    final mapB = encodeSourceMap('main.dart', 'lib/main.quds', [
      (20, const SourceSpan(7, 3, 10, file: 'lib/main.quds')),
    ]);

    const rawStack = '''
Unhandled exception:
Bad state: invalid discount
#0      _q_discount (file:///tmp/out/pricing.dart:11:5)
#1      main (file:///tmp/out/main.dart:20:3)
''';

    final mapped = mapStackMulti(
      rawStack,
      sourceMaps: {
        'pricing.dart': jsonEncode(mapAData),
        'main.dart': mapB,
      },
    );

    expect(mapped, contains('#0      discount (lib/pricing.quds:3:5)'));
    expect(mapped, contains('#1      main (lib/main.quds:7:3)'));
    expect(mapped, isNot(contains('pricing.dart')));
    expect(mapped, isNot(contains('main.dart')));
  });

  test(
      'quds run maps multi-file imported .quds runtime exceptions back to .quds lines',
      () {
    final dir = Directory.systemTemp.createTempSync('quds_stack_run_');
    try {
      File('${dir.path}/pricing.quds').writeAsStringSync('''
discount(price: double, pct: double) -> double:
  require pct >= 0 and pct <= 100
  return price * (1.0 - pct / 100.0)
''');
      File('${dir.path}/main.quds').writeAsStringSync('''
use "./pricing.quds"

main() -> void:
  print(discount(100.0, 150.0))
''');
      final res = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          '${Directory.current.path}/bin/quds.dart',
          'run',
          '${dir.path}/main.quds'
        ],
        workingDirectory: dir.path,
      );
      expect(res.exitCode, isNot(0));
      final combined = '${res.stdout}\n${res.stderr}';
      expect(combined, contains('pricing.quds:2:'));
      expect(combined, contains('main.quds:4:'));
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test(
      'quds test maps failing imported module stack frames to .quds coordinates',
      () {
    final dir = Directory.systemTemp.createTempSync('quds_stack_test_');
    try {
      File('${dir.path}/helper.quds').writeAsStringSync('''
failHere(x: int) -> int:
  require x > 0
  return x
''');
      File('${dir.path}/app_test.quds').writeAsStringSync('''
use "./helper.quds"

test "rethrows with mapped stack":
  expect(failHere(-5), equals(1))
''');
      final res = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          '${Directory.current.path}/bin/quds.dart',
          'test',
          '${dir.path}/app_test.quds'
        ],
        workingDirectory: dir.path,
      );
      expect(res.exitCode, isNot(0));
      final combined = '${res.stdout}\n${res.stderr}';
      expect(combined, contains('helper.quds:2:'));
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
}
