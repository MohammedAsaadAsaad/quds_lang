import 'dart:io';

import 'package:quds/quds.dart';
import 'package:quds/src/sdk.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('embedded quds:math matches lib/sdk/math.quds', () {
    final disk = File('lib/sdk/math.quds').readAsStringSync().trimRight();
    expect(embeddedSdk['math']?.trimRight(), disk);
  });

  test('quds test passes primary Decimal and RadixNumber suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/math_decimal_radix.quds'],
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final out = result.stdout.toString();
    expect(
      out,
      contains(
          'ok Decimal exact arithmetic, operators, comparisons, and rounding'),
    );
    expect(
      out,
      contains(
          'ok RadixNumber base-5 fractional arithmetic, rounding, and conversions'),
    );
    expect(
      out,
      contains(
          'ok RadixNumber cross-base conversions, base-3 exact 1/3, hex/binary, and error guards'),
    );
  }, timeout: const Timeout.factor(4));

  test('Decimal and RadixNumber pass strict analyze, Dart VM, and Node.js JS',
      () async {
    final sandbox = Directory.systemTemp.createTempSync('quds-decimal-radix-');
    addTearDown(() => sandbox.deleteSync(recursive: true));
    const source = '''
use quds:math::exact::decimal

main():
  mode: DecimalRounding = "halfEven"
  d = Decimal.parse("0.1") + Decimal.parse("0.2")
  a = RadixNumber.parse("12.34", base: 5)
  b = RadixNumber.parseNotation("3.21_5")
  sum5 = a + b
  dec = sum5.toDecimal(places: 2, rounding: mode)
  print "{d}|{sum5.toNotation()}|{dec}"
''';
    final compiled = compile(source, file: '${sandbox.path}/app.quds');
    writeSdkBundles(sandbox.path, compiled);
    final emitted = File('${sandbox.path}/app.dart')
      ..writeAsStringSync(compiled.dart);

    final analyze = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', '--fatal-infos', emitted.path],
    );
    expect(analyze.exitCode, 0, reason: '${analyze.stdout}\n${analyze.stderr}');

    final vm = await Process.run(
      Platform.resolvedExecutable,
      ['run', emitted.path],
    );
    expect(vm.exitCode, 0, reason: '${vm.stdout}\n${vm.stderr}');
    expect(vm.stdout, '0.3|21.10_5|11.20\n');

    final jsPath = '${sandbox.path}/app.js';
    final jsCompile = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', emitted.path, '-o', jsPath],
    );
    expect(jsCompile.exitCode, 0,
        reason: '${jsCompile.stdout}\n${jsCompile.stderr}');

    final jsRun = await Process.run('node', [jsPath]);
    expect(jsRun.exitCode, 0, reason: '${jsRun.stdout}\n${jsRun.stderr}');
    expect(jsRun.stdout, vm.stdout);
  }, timeout: const Timeout.factor(4));
}
