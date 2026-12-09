import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Parallel async settled (await settled:)', () {
    test('quds test passes test/quds154_await_settled.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds154_await_settled.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok await settled returns heterogeneous Result tuple'),
      );
    });

    test('interpreter and compiled Dart agree on await settled', () async {
      const source = '''
okVal(v: String) async -> String:
  await Future.delayed(Duration(milliseconds: 10))
  return v

okNum(n: int) async -> int:
  await Future.delayed(Duration(milliseconds: 5))
  return n

boom() async -> String:
  await Future.delayed(Duration(milliseconds: 8))
  throw StateError("bad")

main() async:
  (r1, r2, r3) = await settled:
    okVal("ok")
    okNum(7)
    boom()
  s1 = match r1:
    Ok(v): v
    Error(_): "err"
  s2 = match r2:
    Ok(v): "{v}"
    Error(_): "err"
  s3 = match r3:
    Ok(_): "ok"
    Error(_): "caught"
  print "{s1}|{s2}|{s3}"
''';

      final session = QudsSession();
      final interp = await session.run('$source\nawait main()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      final built = compile(source, file: 'settled_parity.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_settled_');
      try {
        await File('${tmp.path}/quds_readonly.dart')
            .writeAsString(readonlyRuntimeSource);
        final mainFile = File('${tmp.path}/main.dart');
        await mainFile.writeAsString(built.dart);
        final run = await Process.run(
          Platform.resolvedExecutable,
          ['run', mainFile.path],
        );
        expect(run.exitCode, 0, reason: 'stderr:\n${run.stderr}');
        final dartOut = (run.stdout as String).trim();
        expect(interpOut, equals(dartOut));
        expect(interpOut, equals('ok|7|caught'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('rejects await settled outside async (E803)', () {
      expect(
        () => compile('''
f() async -> int = 1
main():
  r = await settled:
    f()
  print r
''', file: 'bad_settled.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E803')),
      );
    });

    test('formatter and web_dart_preview handle await settled cleanly', () {
      const source = '''
f() async -> int = 1
main() async:
  (a, b) = await settled:
    f()
    f()
  print a
''';
      final formatted = formatQuds(source);
      expect(formatted, contains('await settled:'));
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode, contains('Future.wait'));
      expect(preview.dartCode, contains('Error(e)'));
    });
  });
}
