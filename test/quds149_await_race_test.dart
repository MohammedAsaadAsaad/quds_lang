import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:test/test.dart';

void main() {
  group('Parallel async race (await race:)', () {
    test('quds test passes test/quds149_await_race.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds149_await_race.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok await race returns the fastest arm result'),
      );
      expect(
        result.stdout.toString(),
        contains('ok await race suppresses slower failing arms'),
      );
    });

    test('interpreter and compiled Dart agree on await race', () async {
      const source = '''
fetch(name: String, ms: int) async -> String:
  await Future.delayed(Duration(milliseconds: ms))
  return name

main() async:
  winner = await race:
    fetch("slow", 90)
    fetch("fast", 5)
    fetch("mid", 45)
  print winner
''';

      // 1. Interpreter
      final session = QudsSession();
      final interp = await session.run('$source\nawait main()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      // 2. Compiled Dart
      final built = compile(source, file: 'await_race_parity.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_await_race_');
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
        expect(interpOut, equals('fast'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('rejects await race outside async (E803)', () {
      expect(
        () => compile(
          '''
main():
  x = await race:
    1
    2
  print x
''',
          file: 'sync_race.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E803')),
      );
    });

    test('formatter and web_dart_preview handle await race cleanly', () {
      const source = '''
pick(a: Future<String>, b: Future<String>) async -> String:
  return await race:
    a
    b
''';
      final formatted = formatQuds(source);
      expect(formatted, contains('await race:'));
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode, contains('await Future.any([a, b])'));
    });
  });
}
