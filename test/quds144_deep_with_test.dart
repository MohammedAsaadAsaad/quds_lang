import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Deep with: immutable updates', () {
    test('quds test passes test/quds144_deep_with.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds144_deep_with.quds'],
      );
      expect(result.exitCode, 0,
          reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}');
      expect(result.stdout.toString(),
          contains('ok postfix deep with updates nested value classes'));
      expect(result.stdout.toString(),
          contains('ok receiver expression in deep with is evaluated once'));
    });

    test('interpreter and compiled Dart agree on deep with updates', () async {
      const source = '''
value class Addr:
  city: String
  zip: String

value class User:
  name: String
  addr: Addr

main():
  u = User(name: "Ali", addr: Addr(city: "Ramallah", zip: "100"))
  u2 = u with:
    name = "Omar"
    addr.city = "Jerusalem"
    addr.zip = "91000"
  print "{u.name}:{u.addr.city}:{u.addr.zip}"
  print "{u2.name}:{u2.addr.city}:{u2.addr.zip}"
''';
      final compiled = compile(source, file: 'deep_with_parity.quds');
      final dir = Directory.systemTemp.createTempSync('quds_deep_with_');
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

    test(
        'rejects invalid deep paths, duplicates, conflicts, and nullable intermediates',
        () {
      const models = '''
value class Addr:
  city: String

value class User:
  name: String
  addr: Addr
  optAddr: Addr?
''';
      // Unknown nested field
      expect(
        () => compile(
          '$models\nmain():\n  u = User(name: "A", addr: Addr(city: "X"), optAddr: null)\n  v = u with:\n    addr.nope = "Y"\n  print v\n',
          file: 'bad_field.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
      // Duplicate path
      expect(
        () => compile(
          '$models\nmain():\n  u = User(name: "A", addr: Addr(city: "X"), optAddr: null)\n  v = u with:\n    addr.city = "Y"\n    addr.city = "Z"\n  print v\n',
          file: 'dup_path.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Duplicate'))),
      );
      // Ancestor + descendant conflict
      expect(
        () => compile(
          '$models\nmain():\n  u = User(name: "A", addr: Addr(city: "X"), optAddr: null)\n  v = u with:\n    addr = Addr(city: "Y")\n    addr.city = "Z"\n  print v\n',
          file: 'conflict_path.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having(
                (e) => e.message, 'message', contains('Cannot update both'))),
      );
      // Nullable intermediate field
      expect(
        () => compile(
          '$models\nmain():\n  u = User(name: "A", addr: Addr(city: "X"), optAddr: null)\n  v = u with:\n    optAddr.city = "Z"\n  print v\n',
          file: 'null_mid.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E308')),
      );
    });

    test('web_dart_preview emits nested copyWith cleanly', () {
      const source = '''
value class Addr:
  city: String

value class User:
  addr: Addr

update(u: User) -> User = u with:
  addr.city = "Jerusalem"
''';
      final preview = previewQudsAsDart(source);
      expect(
        preview.dartCode,
        contains("u.copyWith(addr: u.addr.copyWith(city: 'Jerusalem'))"),
      );
    });
  });
}
