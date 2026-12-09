import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Inter-Isolate Data Passing (await isolate:)', () {
    test(
        'quds test passes test/quds156_isolate_data_passing.quds on real VM isolates',
        () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          'bin/quds.dart',
          'test',
          'test/quds156_isolate_data_passing.quds'
        ],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      final out = result.stdout.toString();
      expect(
          out,
          contains(
              'ok passing local primitives, records, lists, and defaults across isolates'));
      expect(
          out,
          contains(
              'ok passing value classes, literal unions, flags, units, and Result across isolates'));
      expect(
          out,
          contains(
              'ok isolate memory isolation preserves caller list without shared mutation'));
      expect(
          out,
          contains(
              'ok static method with local Map and class with non-sendable field do not capture this'));
      expect(
          out,
          contains(
              'ok parallel fan-out with await all and await settled across multiple isolates'));
      expect(
          out,
          contains(
              'ok binary Uint8List transfer and SendPort live progress streaming between isolates'));
    });

    test(
        'interpreter and compiled Dart VM agree on passing sendable data to await isolate',
        () async {
      const source = '''
value class Item:
  name: String required
  qty: int required

summarize(items: List<Item>, tax: int) -> (count: int, total: int):
  var total = 0
  for item in items:
    total += item.qty
  return (count: items.length, total: total + tax)

main() async:
  cart = [Item(name: "book", qty: 3), Item(name: "pen", qty: 7)]
  tax = 2
  summary = await isolate:
    summarize(cart, tax)
  print "{summary.count}:{summary.total}"
''';

      final session = QudsSession();
      final interp = await session.run('$source\nawait main()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      final built = compile(source, file: 'iso_parity.quds');
      expect(built.dart, contains('Future<({int count, int total})> _qIso0('));
      expect(built.dart, contains('Isolate.run(() => '));

      final tmp = await Directory.systemTemp.createTemp('quds_iso_');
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
        expect(interpOut, equals('2:12'));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test(
        'compile-time E805 rejects non-sendable arguments, return types, and invalid targets',
        () {
      // 1. Closure argument
      expect(
        () => compile('''
runFn(f: (int) -> int) -> int = f(1)
main() async:
  fn = (x: int) -> x + 1
  print await isolate:
    runFn(fn)
''', file: 'bad_closure.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E805')
            .having((e) => e.message, 'message', contains('not sendable'))),
      );

      // 2. Non-sendable Completer argument
      expect(
        () => compile('''
use dart:async show Completer
takeComp(c: Completer<int>) -> int = 1
main() async:
  c = Completer<int>()
  print await isolate:
    takeComp(c)
''', file: 'bad_completer.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E805')
            .having((e) => e.message, 'message', contains('Completer'))),
      );

      // 3. User class transitively containing a non-sendable Completer field
      expect(
        () => compile('''
use dart:async show Completer
class BadWrapper:
  gate: Completer<int> = Completer<int>()
useBad(w: BadWrapper) -> int = 1
main() async:
  w = BadWrapper()
  print await isolate:
    useBad(w)
''', file: 'bad_class.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E805')
            .having((e) => e.message, 'message', contains('BadWrapper'))),
      );

      // 4. Non-sendable return type
      expect(
        () => compile('''
use dart:async show Completer
makeComp() -> Completer<int> = Completer<int>()
main() async:
  c = await isolate:
    makeComp()
  print c
''', file: 'bad_return.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E805')
            .having((e) => e.message, 'message', contains('return type'))),
      );

      // 5. Instance method call (not top-level or static)
      expect(
        () => compile('''
class Worker:
  run(n: int) -> int = n + 1
main() async:
  w = Worker()
  print await isolate:
    w.run(5)
''', file: 'bad_instance.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E805')),
      );
    });

    test('web_dart_preview handles await isolate cleanly', () {
      const source = '''
work(n: int) -> int = n * 2
main() async:
  x = 21
  r = await isolate:
    work(x)
  print r
''';
      final preview = previewQudsAsDart(source);
      expect(preview.dartCode, contains('Isolate.run(() => work(x))'));
    });
  });
}
