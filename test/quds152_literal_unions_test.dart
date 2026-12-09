import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Literal Union Types (type Name = "A" | "B", 429 | 502)', () {
    test('quds test passes test/quds152_literal_unions.quds', () async {
      final result = await Process.run(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds152_literal_unions.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok string literal union validates literals'),
      );
      expect(
        result.stdout.toString(),
        contains('ok runtime safe and strict conversions plus is checks'),
      );
    });

    test('interpreter and compiled Dart agree on literal union runtime ops',
        () async {
      const source = '''
type HttpMethod = "GET" | "POST" | "DELETE"
type RetryStatus = 429 | 502 | 503

labelOf(m: HttpMethod) -> String:
  return match m:
    "GET": "r"
    "POST": "w"
    "DELETE": "d"

main():
  m: HttpMethod = "POST"
  rawOk: String = "GET"
  rawBad: String = "PATCH"
  ok = rawOk to? HttpMethod
  bad = rawBad to? HttpMethod
  strict = rawOk to HttpMethod
  code: int = 502
  badCode: int = 200
  print "{labelOf(m)}|{ok}|{bad}|{strict is HttpMethod}|{rawBad is HttpMethod}|{HttpMethod.values.length}|{code to? RetryStatus}|{badCode to? RetryStatus}"
''';

      // 1. Interpreter
      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      // 2. Compiled Dart
      final built = compile(source, file: 'lit_union_parity.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_lit_union_');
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
        expect(interpOut, equals('w|GET|null|true|false|3|502|null'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test(
        'rejects invalid literals, raw String assignment, non-exhaustive match, and malformed unions',
        () {
      // Invalid string literal passed to HttpMethod
      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"

send(m: HttpMethod):
  print m

main():
  send("FETCH")
''', file: 'bad_lit.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('FETCH'))),
      );

      // Invalid int literal bound to RetryStatus
      expect(
        () => compile('''
type RetryStatus = 429 | 502 | 503

main():
  s: RetryStatus = 200
  print s
''', file: 'bad_int_lit.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('200'))),
      );

      // Raw unvalidated String cannot be passed directly to HttpMethod
      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"

send(m: HttpMethod):
  print m

main():
  raw: String = "GET"
  send(raw)
''', file: 'raw_string.quds'),
        throwsA(isA<CompilerException>()),
      );

      // Non-exhaustive match expression on HttpMethod must fail with E314 listing missing case
      expect(
        () => compile('''
type HttpMethod = "GET" | "POST" | "DELETE"

classify(m: HttpMethod) -> String:
  return match m:
    "GET": "read"
    "POST": "write"
''', file: 'non_exhaustive.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E314')
            .having((e) => e.message, 'message', contains('"DELETE"'))),
      );

      // Invalid pattern in match on HttpMethod
      expect(
        () => compile('''
type HttpMethod = "GET" | "POST"

classify(m: HttpMethod) -> String:
  return match m:
    "GET": "read"
    "FETCH": "bad"
    _: "other"
''', file: 'bad_pattern.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('FETCH'))),
      );

      // Mixing String and int literals in the same literal union
      expect(
        () => compile('''
type Mixed = "GET" | 200
''', file: 'mixed_lit.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('cannot mix'))),
      );

      // Duplicate literal value in literal union
      expect(
        () => compile('''
type Dup = "GET" | "POST" | "GET"
''', file: 'dup_lit.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('Duplicate'))),
      );
    });

    test('formatter and web_dart_preview handle literal unions cleanly', () {
      const source = '''
type HttpMethod = "GET" | "POST" | "DELETE"

main():
  m: HttpMethod = "GET"
  print m
''';
      final formatted = formatQuds(source);
      expect(
          formatted, contains('type HttpMethod = "GET" | "POST" | "DELETE"'));
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode, contains('typedef HttpMethod = String;'));
    });
  });
}
