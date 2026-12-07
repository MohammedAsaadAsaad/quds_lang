import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Debugger Conditional Breakpoints, Logpoints & Watch Evaluator', () {
    test('Conditional Breakpoints & Logpoints execute in QudsDebugController',
        () async {
      const src = '''
var acc = 0
for i in 1..6:
  acc = acc + i
print("done={acc}")
''';
      final dbgLog = QudsDebugController();
      dbgLog.setBreakpoints('main.quds', [
        const QudsBreakpoint(
          file: 'main.quds',
          line: 3,
          logMessage: 'iter={i}',
        ),
      ]);
      final sessionLog = QudsSession(debugger: dbgLog);
      final resLog = await sessionLog.run(src, file: 'main.quds');
      expect(resLog.succeeded, isTrue);
      expect(
        resLog.printedLines.any((l) => l.contains('iter=3')),
        isTrue,
      );
      await sessionLog.dispose();

      final dbgCond = QudsDebugController();
      dbgCond.setBreakpoints('main.quds', [
        const QudsBreakpoint(
          file: 'main.quds',
          line: 3,
          condition: 'i == 4',
        ),
      ]);
      int? pausedI;
      dbgCond.onPaused.listen((ev) {
        pausedI = ev.locals['i'] as int? ?? ev.globals['i'] as int?;
        dbgCond.continueRun();
      });
      final sessionCond = QudsSession(debugger: dbgCond);
      final resCond = await sessionCond.run(src, file: 'main.quds');
      expect(resCond.succeeded, isTrue);
      expect(pausedI, 4);
      await sessionCond.dispose();
    });

    test('Watch Expressions evaluator evaluates expressions in scope',
        () async {
      final rows = await evaluateWatchExpressionsInScope(
        ['items.length', 'total * 2 + 5', 'user["name"]'],
        {
          'items': [10, 20, 30],
          'total': 40,
          'user': {'name': 'Quds', 'tier': 'Pro'},
        },
      );
      expect(rows, hasLength(3));
      expect(rows[0].ok, isTrue);
      expect(rows[0].formattedValue, '3');
      expect(rows[1].ok, isTrue);
      expect(rows[1].formattedValue, '85');
      expect(rows[2].ok, isTrue);
      expect(rows[2].formattedValue, '"Quds"');
    });
  });
}
