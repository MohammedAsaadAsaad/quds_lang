import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:test/test.dart';

void main() {
  group('Compile-time units (unit Name [wraps int|double]:)', () {
    test('quds test passes test/quds145_compile_time_units.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          'bin/quds.dart',
          'test',
          'test/quds145_compile_time_units.quds'
        ],
      );
      expect(result.exitCode, 0,
          reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}');
      expect(result.stdout.toString(),
          contains('ok double unit arithmetic, comparisons, ratio'));
      expect(result.stdout.toString(),
          contains('ok wraps int unit preserves exact integer arithmetic'));
      expect(
          result.stdout.toString(),
          contains(
              'ok qualified constructors and target-typed disambiguation'));
    });

    test('interpreter and compiled Dart agree on double and int units',
        () async {
      const source = '''
unit Distance:
  m = 1.0
  cm = 0.01
  km = 1000.0

unit DataSize wraps int:
  B = 1
  KB = 1024 * B
  MB = 1024 * KB

main():
  d: Distance = 5m
  t: Duration = 5m
  total = 2.5km + 400m
  print "{d.value}|{t.inMinutes}|{total to km}|{1km / 250m}"
  s = 2KB + 512B
  print "{s.value}|{s to KB}|{(3 * 1KB).value}|{(4KB ~/ 2).value}"
  q = Distance.km(1.2) + Distance.m(300)
  print "{q to km}|{q > 1km}"
''';
      final compiled = compile(source, file: 'units_parity.quds');
      final dir = Directory.systemTemp.createTempSync('quds_units_');
      try {
        final dartFile = File('${dir.path}/main.dart')
          ..writeAsStringSync(compiled.dart);
        final dartRun = Process.runSync(
            Platform.resolvedExecutable, ['run', dartFile.path]);
        expect(dartRun.exitCode, 0, reason: dartRun.stderr.toString());

        final session = QudsSession();
        final interp = await session.run('$source\nmain()\n');
        expect(interp.succeeded, isTrue, reason: '${interp.error}');
        expect(
          interp.printedLines.join('\n').trim(),
          dartRun.stdout.toString().trim(),
        );
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test(
        'rejects unit mixing, missing base 1, wraps int violations, and ambiguity',
        () {
      // Mixing incompatible units
      expect(
        () => compile(
          'unit Distance:\n  m = 1.0\n  km = 1000.0\nunit Mass:\n  g = 1.0\n  kg = 1000.0\nmain():\n  x = 5km + 3kg\n  print x\n',
          file: 'mix_units.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having(
                (e) => e.message, 'message', contains('incompatible units'))),
      );
      // Missing base scale = 1
      expect(
        () => compile(
          'unit Bad:\n  km = 1000.0\n  cm = 0.01\nmain():\n  print 1km\n',
          file: 'no_base.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('factor 1'))),
      );
      // Fractional factor inside wraps int
      expect(
        () => compile(
          'unit BadInt wraps int:\n  a = 1\n  b = 0.5\nmain():\n  print 1a\n',
          file: 'bad_int_factor.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
      // Fractional literal on wraps int
      expect(
        () => compile(
          'unit DataSize wraps int:\n  B = 1\n  KB = 1024\nmain():\n  x = 1.5B\n  print x\n',
          file: 'bad_int_lit.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having(
                (e) => e.message, 'message', contains('fractional literal'))),
      );
      // Scaling wraps int by double
      expect(
        () => compile(
          'unit DataSize wraps int:\n  B = 1\n  KB = 1024\nmain():\n  x = 2KB * 1.5\n  print x\n',
          file: 'bad_int_scale.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
      // Ambiguous untyped `5m` colliding with Duration
      expect(
        () => compile(
          'unit Distance:\n  m = 1.0\n  km = 1000.0\nmain():\n  x = 5m\n  print x\n',
          file: 'ambig_dur.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Ambiguous'))),
      );
      // Ambiguous untyped suffix across two user units, resolved by target typing
      expect(
        () => compile(
          'unit A:\n  u = 1.0\nunit B:\n  u = 1.0\nmain():\n  x = 5u\n  print x\n',
          file: 'ambig_two.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Ambiguous'))),
      );
      final ok = compile(
        'unit A:\n  u = 1.0\nunit B:\n  u = 1.0\nmain():\n  a: A = 5u\n  b = B.u(7)\n  print "{a.value}|{b.value}"\n',
        file: 'disambig_two.quds',
      );
      expect(ok.dart, contains('extension type const A(double value)'));
      expect(ok.dart, contains('extension type const B(double value)'));
    });

    test('formatter and web_dart_preview handle unit declarations cleanly', () {
      const source = '''
unit DataSize wraps int:
  B = 1
  KB = 1024 * B
''';
      final formatted = formatQuds(source);
      expect(formatted, contains('unit DataSize wraps int:'));
      expect(formatted, contains('KB = 1024 * B'));
      final preview = previewQudsAsDart(formatted);
      expect(preview.dartCode,
          contains('extension type const DataSize(int value)'));
    });
  });
}
