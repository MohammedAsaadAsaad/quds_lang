import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Class and value class where invariants', () {
    test('quds test passes test/quds146_class_invariants.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        ['run', 'bin/quds.dart', 'test', 'test/quds146_class_invariants.quds'],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok value class where invariant accepts valid construction'),
      );
      expect(
        result.stdout.toString(),
        contains('ok deep with: validates nested and outer invariants'),
      );
    });

    test('interpreter and compiled Dart agree on class where invariants',
        () async {
      const source = '''
value class DateRange:
  start: int
  end: int
  where start <= end

value class Booking:
  title: String
  range: DateRange
  where title.isNotEmpty

class PositiveBase:
  x: int
  where x > 0

class OrderedChild extends PositiveBase:
  y: int
  where y > x

main():
  r = DateRange(1, 5)
  moved = r with:
    start = 10
    end = 25
  print "{moved.start}-{moved.end}"

  b = Booking("Quds", DateRange(2, 4))
  b2 = b with:
    range.start = 8
    range.end = 12
  print "{b2.title}:{b2.range.start}-{b2.range.end}"

  var failures = 0
  try:
    bad1 = DateRange(9, 3)
    print bad1
  catch err: ArgumentError:
    failures += 1

  try:
    bad2 = r with:
      end = 0
    print bad2
  catch err: ArgumentError:
    failures += 1

  try:
    bad3 = b with:
      range.end = 1
    print bad3
  catch err: ArgumentError:
    failures += 1

  try:
    bad4 = OrderedChild(x: 5, y: 2)
    print bad4
  catch err: ArgumentError:
    failures += 1

  c = OrderedChild(x: 2, y: 7)
  print "{c.x},{c.y},fail={failures}"
''';

      // 1. Interpreter
      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      // 2. Compiled Dart
      final built = compile(source, file: 'invariants.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_invariants_');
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
        expect(interpOut, equals('10-25\nQuds:8-12\n2,7,fail=4'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('rejects non-bool where, interface where, and invalid const where',
        () {
      expect(
        () => compile(
          '''
value class Bad:
  x: int
  where x + 1
''',
          file: 'bad_where.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.message, 'message', contains('bool'))),
      );

      expect(
        () => compile(
          '''
interface BadIface:
  where true
''',
          file: 'iface_where.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.message, 'message', contains('where invariants'))),
      );

      expect(
        () => compile(
          '''
class ConstRange:
  start: int
  end: int
  where start <= end

  const init(this.start, this.end)

main():
  const r = ConstRange(10, 5)
  print r
''',
          file: 'const_where.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', equals('E401'))),
      );
    });

    test('formatter and web_dart_preview preserve class where invariants', () {
      const source = '''
value class DateRange:
  start: int
  end: int
  where start <= end
''';
      final formatted = formatQuds(source);
      expect(formatted, contains('where start <= end'));
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode, contains('if (!(start <= end))'));
      expect(preview.dartCode, contains('ArgumentError'));
    });
  });
}
