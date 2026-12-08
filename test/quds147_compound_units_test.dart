import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:test/test.dart';

void main() {
  group('Compound compile-time units (unit C = A / B, unit C = A * B)', () {
    test('quds test passes test/quds147_compound_units.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds147_compound_units.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok Distance / Duration yields Speed and converts cleanly'),
      );
      expect(
        result.stdout.toString(),
        contains('ok Area = Distance * Distance supports multiply'),
      );
    });

    test('interpreter and compiled Dart agree on compound units', () async {
      const source = '''
unit Distance:
  m = 1
  km = 1000 * m

unit Speed = Distance / Duration:
  mps = 1
  kph = mps / 3.6

unit Area = Distance * Distance:
  sqm = 1
  sqkm = 1000000 * sqm

unit Pixel wraps int:
  px = 1

unit PixelArea wraps int = Pixel * Pixel:
  px2 = 1

main():
  s = 120km / 2h
  d = s * 30m
  d2 = 30m * s
  t = 180km / s
  s2 = 400m / 10s
  a = 5m * 4m
  side = a / 4m
  pxArea = 12px * 5px
  pxW = pxArea ~/ 5px
  print "{(s to kph).round()},{(d to km).round()},{(d2 to km).round()},{t.inHours},{(s2 to mps).round()}"
  print "{(a to sqm).round()},{(side to m).round()},{pxArea to px2},{pxW to px},{pxArea to int}"
''';

      // 1. Interpreter
      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      // 2. Compiled Dart
      final built = compile(source, file: 'compound_units.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_compound_units_');
      try {
        final mainFile = File('${tmp.path}/main.dart');
        await mainFile.writeAsString(built.dart);
        final run = await Process.run(
          Platform.resolvedExecutable,
          ['run', mainFile.path],
        );
        expect(run.exitCode, 0, reason: 'stderr:\n${run.stderr}');
        final dartOut = (run.stdout as String).trim();
        expect(interpOut, equals(dartOut));
        expect(interpOut, equals('60,30,30,3,40\n20,5,60.0,12.0,60'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('rejects invalid compound unit declarations and illegal combinations',
        () {
      // Unknown operand unit
      expect(
        () => compile(
          '''
unit Speed = Unknown / Duration:
  mps = 1
''',
          file: 'unknown_op.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Unknown unit'))),
      );

      // A / A is already dimensionless double ratio
      expect(
        () => compile(
          '''
unit Distance:
  m = 1

unit BadRatio = Distance / Distance:
  one = 1
''',
          file: 'self_ratio.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('dimensionless'))),
      );

      // Division compound unit wrapping int is rejected
      expect(
        () => compile(
          '''
unit Pixel wraps int:
  px = 1

unit BadSpeed wraps int = Pixel / Duration:
  pps = 1
''',
          file: 'int_div.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('must wrap double'))),
      );

      // wraps int with double operand is rejected
      expect(
        () => compile(
          '''
unit Distance:
  m = 1

unit BadArea wraps int = Distance * Distance:
  sqm = 1
''',
          file: 'int_double_op.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('int-backed'))),
      );

      // Duplicate/conflicting formula is rejected
      expect(
        () => compile(
          '''
unit Distance:
  m = 1

unit Speed = Distance / Duration:
  mps = 1

unit Velocity = Distance / Duration:
  mps2 = 1
''',
          file: 'dup_formula.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('already defined'))),
      );

      // Unrelated combination still rejected
      expect(
        () => compile(
          '''
unit Distance:
  m = 1
  km = 1000 * m

unit Speed = Distance / Duration:
  mps = 1

main():
  bad = 10km * 2h
  print bad
''',
          file: 'illegal_combo.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
    });

    test('formatter and web_dart_preview handle compound units cleanly', () {
      const source = '''
unit Distance:
  m = 1

unit Speed = Distance / Duration:
  mps = 1
  kph = mps / 3.6
''';
      final formatted = formatQuds(source);
      expect(formatted, contains('unit Speed = Distance / Duration:'));
      final preview = previewQudsAsDart(source);
      expect(
          preview.dartCode, contains('// Derived unit: Distance / Duration'));
      expect(preview.dartCode,
          contains('extension type const Speed(double value)'));
    });
  });
}
