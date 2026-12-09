import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Cross-feature language integration & edge cases', () {
    test('quds test passes test/quds153_cross_feature_integration.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          'bin/quds.dart',
          'test',
          'test/quds153_cross_feature_integration.quds',
        ],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok value class invariants, copyWith, with'),
      );
      expect(
        result.stdout.toString(),
        contains('ok contextual keywords flags, bijection, race, unit'),
      );
    });

    test(
        'interpreter and compiled Dart agree on cross-feature interactions & await race errors',
        () async {
      const source = '''
type HttpMethod = "GET" | "POST" | "DELETE"

flags Permission:
  read
  write
  delete

bijection CodeMap(code <-> name):
  200 <-> "OK"
  404 <-> "Missing"

value class Req(method: HttpMethod, perms: Permission = Permission.read)

fastOk() async -> String:
  await Future.delayed(Duration(milliseconds: 10))
  return "won"

slowErr() async -> String:
  await Future.delayed(Duration(milliseconds: 50))
  throw StateError("late")

main() async:
  r = Req("GET").copyWith(method: "POST")
  var p = Permission.read | Permission.write | Permission.delete
  p -= Permission.write
  maybe: HttpMethod? = null
  m = maybe ?? "DELETE"
  pair: (HttpMethod, String) = ("GET", CodeMap[200] ?? "")
  win = await race:
    fastOk()
    slowErr()
  print "{r.method}|{p.names.join(",")}|{m}|{pair.\$1}:{pair.\$2}|{win}"
''';

      final session = QudsSession();
      final interp = await session.run('$source\nawait main()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      final built = compile(source, file: 'cross_parity.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_cross_');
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
        expect(interpOut, equals('POST|read,delete|DELETE|GET:OK|won'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('rejects invalid literals in copyWith, with, record, Optional, and ??',
        () {
      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"
value class Req(method: HttpMethod)
main():
  r = Req("GET").copyWith(method: "FETCH")
  print r
''', file: 'bad_copywith.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );

      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"
value class Req(method: HttpMethod)
main():
  r = Req("GET") with:
    method = "FETCH"
  print r
''', file: 'bad_with.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );

      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"
main():
  pair: (HttpMethod, int) = ("FETCH", 1)
  print pair
''', file: 'bad_record.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );

      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"
main():
  maybe: HttpMethod? = null
  x = maybe ?? "FETCH"
  print x
''', file: 'bad_coalesce.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );

      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"
main():
  weights: Map<HttpMethod, int> = map:
    "GET": 1
  print weights["FETCH"]
''', file: 'bad_map_key.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
      );
    });

    test('multi-file imports export unit, bijection, flags, and literal unions',
        () async {
      final tmp = await Directory.systemTemp.createTemp('quds_cross_import_');
      try {
        await File('${tmp.path}/defs.quds').writeAsString('''
type HttpMethod = "GET" | "POST"

flags Perm:
  read
  write

bijection Codes(code <-> label):
  200 <-> "OK"

unit Dist:
  m = 1.0
  km = 1000.0
''');
        await File('${tmp.path}/main.quds').writeAsString('''
use "defs.quds" show HttpMethod, Perm, Codes, Dist

main():
  m: HttpMethod = "POST"
  raw: String = "GET"
  parsed = raw to? HttpMethod
  p = Perm.read | Perm.write
  d: Dist = 2km
  print "{m}|{parsed}|{HttpMethod.values.length}|{p.bits}|{Codes[200]}|{d to m}"
''');
        final defsBuilt = compile(
          await File('${tmp.path}/defs.quds').readAsString(),
          file: '${tmp.path}/defs.quds',
        );
        final mainBuilt = compile(
          await File('${tmp.path}/main.quds').readAsString(),
          file: '${tmp.path}/main.quds',
        );
        await File('${tmp.path}/quds_readonly.dart')
            .writeAsString(readonlyRuntimeSource);
        await File('${tmp.path}/defs.dart').writeAsString(defsBuilt.dart);
        await File('${tmp.path}/main.dart').writeAsString(mainBuilt.dart);
        final run = await Process.run(
          Platform.resolvedExecutable,
          ['run', '${tmp.path}/main.dart'],
        );
        expect(run.exitCode, 0, reason: 'stderr:\n${run.stderr}');
        expect(
          (run.stdout as String).trim(),
          equals('POST|GET|2|3|OK|2000.0'),
        );
      } finally {
        await tmp.delete(recursive: true);
      }
    });
  });
}
