import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('wraps ... where shorthand and to/to? conversions', () {
    test('quds test passes test/quds143_wraps_where_and_convert.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          'bin/quds.dart',
          'test',
          'test/quds143_wraps_where_and_convert.quds'
        ],
      );
      expect(result.exitCode, 0,
          reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}');
      expect(result.stdout.toString(),
          contains('ok single-line wraps where constructs valid values'));
      expect(result.stdout.toString(),
          contains('ok explicit to throws ConversionError'));
    });

    test('rejects compile-time const violating wraps where (E401)', () {
      expect(
        () => compile(
          'type Port wraps int where 1 <= value <= 65535\nmain():\n  const bad = Port(0)\n  print bad\n',
          file: 'bad_const_port.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E401')),
      );
    });

    test('rejects non-bool where predicate and mismatched conversion source',
        () {
      expect(
        () => compile(
          'type Bad wraps int where value + 1\nmain():\n  print Bad(1)\n',
          file: 'bad_pred.quds',
        ),
        throwsA(isA<CompilerException>()),
      );
      expect(
        () => compile(
          'type Port wraps int where 1 <= value <= 65535\nmain():\n  x = "8080" to? Port\n  print x\n',
          file: 'bad_source.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
    });

    test('interpreter and compiled Dart agree on wraps where and to/to?',
        () async {
      const source = '''
type Port wraps int where 1 <= value <= 65535:
  isPriv() -> bool = value < 1024

main():
  a = 80 to? Port
  b = 70000 to? Port
  print "{a != null}|{b == null}"
  if let p = a:
    print "{p.value}|{p.isPriv()}|{p to int}"
  var threw = false
  try:
    x = 0 to Port
    print x
  catch e: ConversionError:
    threw = true
  print threw
''';
      final compiled = compile(source, file: 'wraps_parity.quds');
      final dir = Directory.systemTemp.createTempSync('quds_wraps_');
      try {
        File('${dir.path}/quds_readonly.dart')
            .writeAsStringSync(readonlyRuntimeSource);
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

    test('formatter and web_dart_preview preserve wraps where cleanly', () {
      const source = 'type Port wraps int where 1 <= value <= 65535\n';
      final formatted = formatQuds(source);
      expect(formatted.trim(), 'type Port wraps int where 1 <= value <= 65535');
      final preview = previewQudsAsDart(formatted);
      expect(preview.dartCode, contains('extension type const Port._'));
      expect(preview.dartCode, contains('static Port? tryWrap'));
    });
  });
}
