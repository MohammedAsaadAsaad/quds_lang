import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Type-safe bitflags (flags Name: with auto BigInt > 31 bits)', () {
    test('quds test passes test/quds151_flags.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds151_flags.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok auto-shifted flags support'),
      );
      expect(
        result.stdout.toString(),
        contains('ok flags with bit >= 31 auto-upgrade to BigInt'),
      );
    });

    test('interpreter and compiled Dart agree on int and BigInt flags',
        () async {
      const source = '''
flags Permission:
  read
  write
  delete
  editor = read | write

flags BigPerms:
  p0 = 1 << 0
  p35 = 1 << 35

main():
  var p = Permission.read | Permission.write
  p = p | Permission.delete
  p = p - Permission.write
  ok = (p to int) to? Permission
  bad = 99 to? Permission
  fromN = Permission.fromNames(["read", "delete"])

  bp = BigPerms.p0 | BigPerms.p35
  bpBits = bp to BigInt
  bpRt = bpBits to? BigPerms
  print "{p.bits}|{p.names.join(",")}|{Permission.read in p}|{Permission.write in p}|{ok == fromN}|{bad}"
  print "{BigPerms.p35 in bp}|{bp.names.join(",")}|{bpRt == bp}"
''';

      // 1. Interpreter
      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      // 2. Compiled Dart
      final built = compile(source, file: 'flags_parity.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_flags_');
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
        expect(
          interpOut,
          equals('5|read,delete|true|false|true|null\ntrue|p0,p35|true'),
        );
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('rejects duplicate flag bits, mixing different flags, and raw int ops',
        () {
      // Duplicate bit
      expect(
        () => compile(
          '''
flags BadBits:
  a = 1 << 1
  b = 1 << 1
''',
          file: 'dup_bit.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having(
                (e) => e.message, 'message', contains('Duplicate flag bit'))),
      );

      // Mixing two different flags types
      expect(
        () => compile(
          '''
flags A:
  x

flags B:
  y

main():
  bad = A.x | B.y
  print bad
''',
          file: 'mix_flags.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );

      // Mixing flags with raw int
      expect(
        () => compile(
          '''
flags A:
  x

main():
  bad = A.x | 1
  print bad
''',
          file: 'flags_int.quds',
        ),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
    });

    test('formatter and web_dart_preview handle flags cleanly', () {
      const source = '''
flags Permission:
  read
  write
  admin = read | write
''';
      final formatted = formatQuds(source);
      expect(formatted, contains('flags Permission:'));
      expect(formatted, contains('admin = read | write'));
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode, contains('extension type const Permission._'));
      expect(preview.dartCode, contains('static const Permission read'));
    });
  });
}
