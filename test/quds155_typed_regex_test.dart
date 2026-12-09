import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Compile-time Validated Typed Regex (regex"...")', () {
    test('quds test passes test/quds155_typed_regex.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds155_typed_regex.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok named capture groups produce strongly typed records'),
      );
    });

    test('interpreter and compiled Dart agree on typed regex', () async {
      const source = r'''
main():
  dateRx = regex"^(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})$"
  d = dateRx.parse("2026-07-19")
  hostRx = regex"^(?<host>[a-z]+)(?::(?<port>\d+))?$"i
  h1 = hostRx.parse("API:443")
  h2 = hostRx.parse("LOCAL")
  kvRx = regex"(?<k>[a-z]+)=(?<v>\d+)"
  all = kvRx.parseAll("a=1 b=22")
  nums = regex"\d+"
  parts = nums.split("x10y20z")
  out1 = if d != null: "{d.year}/{d.month}/{d.day}" else: "none"
  out2 = if h1 != null: "{h1.host}:{h1.port ?? '-'}" else: "none"
  out3 = if h2 != null: "{h2.host}:{h2.port ?? '-'}" else: "none"
  out4 = "{all.length}:{all[1].k}={all[1].v}"
  out5 = "{nums.exactMatch('42')}:{nums.exactMatch('a42')}:{parts.join(',')}"
  print "{out1}|{out2}|{out3}|{out4}|{out5}"
''';

      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      final built = compile(source, file: 'regex_parity.quds');
      expect(built.dart,
          contains('QudsRegex<({String year, String month, String day})>'));

      final tmp = await Directory.systemTemp.createTemp('quds_regex_');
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
          equals('2026/07/19|API:443|LOCAL:-|2:b=22|true:false:x,y,z'),
        );
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test(
        'compile-time rejects invalid regex syntax, flags, duplicate groups, and field typos',
        () {
      // 1. Invalid regex pattern syntax
      expect(
        () => compile(r'''
main():
  rx = regex"[unclosed"
  print rx
''', file: 'bad_syntax.quds'),
        throwsA(isA<CompilerException>().having(
            (e) => e.message, 'message', contains('Invalid regex literal'))),
      );

      // 2. Unknown regex flag
      expect(
        () => compile(r'''
main():
  rx = regex"\d+"g
  print rx
''', file: 'bad_flag.quds'),
        throwsA(isA<CompilerException>().having(
            (e) => e.message, 'message', contains('Unknown regex flag'))),
      );

      // 3. Duplicate regex flag
      expect(
        () => compile(r'''
main():
  rx = regex"\d+"ii
  print rx
''', file: 'dup_flag.quds'),
        throwsA(isA<CompilerException>().having(
            (e) => e.message, 'message', contains('Duplicate regex flag'))),
      );

      // 4. Duplicate named capture group
      expect(
        () => compile(r'''
main():
  rx = regex"(?<a>\d+)-(?<a>\d+)"
  print rx
''', file: 'dup_group.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.message, 'message', contains('Duplicate'))),
      );

      // 5. Typo accessing nonexistent record field on parsed match
      expect(
        () => compile(r'''
main():
  rx = regex"^(?<year>\d{4})$"
  d = rx.parse("2026")
  if d != null:
    print d.yaer
''', file: 'bad_field.quds'),
        throwsA(isA<CompilerException>()),
      );
    });

    test('formatter and web_dart_preview handle regex literals cleanly', () {
      const source = r'''
main():
  rx = regex"^(?<year>\d{4})$"i
  print rx.matches("2026")
''';
      final formatted = formatQuds(source);
      expect(formatted, contains(r'regex"^(?<year>\d{4})$"i'));
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode,
          contains("RegExp(r'^(?<year>\\d{4})\$', caseSensitive: false)"));
    });
  });
}
