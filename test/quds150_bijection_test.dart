import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:test/test.dart';

void main() {
  group('Compile-time 1-to-1 bijection (<->)', () {
    test('quds test passes test/quds150_bijection.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds150_bijection.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok distinct-type bijection supports direct bidirectional'),
      );
      expect(
        result.stdout.toString(),
        contains('ok named bijection generates typed toRight / toLeft'),
      );
    });

    test('interpreter and compiled Dart agree on bijection lookups', () async {
      const source = '''
bijection HttpStatus:
  200 <-> "OK"
  404 <-> "Not Found"

bijection Lang(code <-> name):
  "ar" <-> "العربية"
  "en" <-> "English"

bijection Shift:
  "A" <-> "B"
  "B" <-> "C"

main():
  print "{HttpStatus[200]}|{HttpStatus["Not Found"]}|{HttpStatus[999]}"
  print "{Lang.toName("ar")}|{Lang.toCode("English")}|{Lang.length}"
  print "{Shift.forward["B"]}|{Shift.backward["B"]}|{HttpStatus.containsLeft(200)}|{HttpStatus.containsRight("NO")}"
''';

      // 1. Interpreter
      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      // 2. Compiled Dart
      final built = compile(source, file: 'bijection_parity.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_bijection_');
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
        expect(
          interpOut,
          equals('OK|404|null\nالعربية|en|2\nC|A|true|false'),
        );
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('rejects duplicate left/right values and ambiguous same-type []', () {
      // Duplicate left value
      expect(
        () => compile(
          '''
bijection DupLeft:
  1 <-> "a"
  1 <-> "b"
''',
          file: 'dup_left.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Duplicate left'))),
      );

      // Duplicate right value (violates 1-to-1)
      expect(
        () => compile(
          '''
bijection DupRight:
  1 <-> "same"
  2 <-> "same"
''',
          file: 'dup_right.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Duplicate right'))),
      );

      // Ambiguous direct indexing when both sides have the same type
      expect(
        () => compile(
          '''
bijection Lang(code <-> name):
  "ar" <-> "العربية"
  "en" <-> "English"

main():
  print Lang["ar"]
''',
          file: 'ambig_index.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Ambiguous'))),
      );

      // Wrong argument type for distinct-type indexing
      expect(
        () => compile(
          '''
bijection HttpStatus:
  200 <-> "OK"

main():
  print HttpStatus[true]
''',
          file: 'bad_arg.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
    });

    test('formatter and web_dart_preview handle bijection cleanly', () {
      const source = '''
bijection Lang(code <-> name):
  "ar" <-> "العربية"
  "en" <-> "English"
''';
      final formatted = formatQuds(source);
      expect(formatted, contains('bijection Lang(code <-> name):'));
      expect(formatted, contains('"ar" <-> "العربية"'));
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode, contains('abstract final class Lang'));
      expect(preview.dartCode, contains('toName'));
      expect(preview.dartCode, contains('toCode'));
    });
  });
}
