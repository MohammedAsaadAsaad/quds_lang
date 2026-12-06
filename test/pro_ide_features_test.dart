import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Senior Pro IDE Features Engine (#1–#10)', () {
    test('#1 Sticky Scroll computes enclosing class/method/loop headers', () {
      const src = '''
class InvoiceEngine:
  calcTotal(items: List<int>) -> int:
    var sum = 0
    for n in items:
      if n > 0:
        sum = sum + n
        print(sum)
    return sum
''';
      final scopes = computeStickyScrollScopes(src, 7);
      expect(scopes.map((s) => s.kind), ['class', 'method', 'for', 'if']);
      expect(scopes.first.headerText, contains('class InvoiceEngine'));
      expect(scopes.last.headerText, contains('if n > 0'));
    });

    test(
        '#2 Conditional Breakpoints & Logpoints execute in QudsDebugController',
        () async {
      const src = '''
var acc = 0
for i in 1..6:
  acc = acc + i
print("done={acc}")
''';
      final dbg = QudsDebugController();
      dbg.setBreakpoints('main.quds', [
        const QudsBreakpoint(
          file: 'main.quds',
          line: 3,
          logMessage: 'iter i={i} acc={acc}',
        ),
        const QudsBreakpoint(
          file: 'main.quds',
          line: 3,
          condition: 'i == 4',
        ),
      ]);
      // Test conditional breakpoint pause + non-stopping logpoint separately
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

    test(
        '#3 Inline Parameter Name Hints resolves positional args from AST & workspace',
        () {
      const src = '''
drawRect(x: int, y: int, width: int, height: int, filled: bool) -> void:
  print("{x},{y},{width},{height},{filled}")

main() -> void:
  drawRect(10, 20, 300, 120, true)
''';
      final hints = computeParameterNameHints(src);
      expect(hints[5], isNotNull);
      expect(
        hints[5]!.formattedSummary,
        'x: 10, y: 20, width: 300, height: 120, filled: true',
      );
    });

    test(
        '#4 AST Refactoring: Extract Variable, Extract Function, Inline Variable',
        () {
      const src = '''
computePrice(qty: int, unitPrice: int) -> int:
  tax = qty * unitPrice * 15 / 100
  total = qty * unitPrice + tax
  return total
''';
      // Extract Variable
      final exprStart = src.indexOf('qty * unitPrice');
      final exprEnd = exprStart + 'qty * unitPrice'.length;
      final extVar = extractVariableRefactoring(
        src,
        exprStart,
        exprEnd,
        varName: 'subtotal',
      );
      expect(extVar, isNotNull);
      expect(extVar!.updatedSource, contains('subtotal = qty * unitPrice'));
      expect(extVar.updatedSource, contains('tax = subtotal * 15 / 100'));

      // Extract Function
      final ln2Start = src.indexOf('  tax =');
      final ln3End = src.indexOf('\n  return');
      final extFn = extractFunctionRefactoring(
        src,
        ln2Start,
        ln3End,
        fnName: 'calcWithTax',
      );
      expect(extFn, isNotNull);
      expect(extFn!.updatedSource,
          contains('calcWithTax(qty: int, unitPrice: int)'));
      expect(extFn.updatedSource, contains('return total'));
      expect(
          extFn.updatedSource, contains('total = calcWithTax(qty, unitPrice)'));

      // Inline Variable
      final taxLineOff = src.indexOf('tax =');
      final inlined = inlineVariableRefactoring(src, taxLineOff);
      expect(inlined, isNotNull);
      expect(inlined!.updatedSource, isNot(contains('tax =')));
      expect(inlined.updatedSource, contains('(qty * unitPrice * 15 / 100)'));
    });

    test('#5 Interactive Diff Hunks & Single-Hunk Revert', () {
      const baseline = 'a = 1\nb = 2\nc = 3\nd = 4\n';
      const current = 'a = 10\nb = 2\nc = 3\nd = 40\ne = 5\n';
      final hunks = computeLineDiffHunks(baseline, current);
      expect(hunks, hasLength(2));
      expect(hunks[0].kind, QudsDiffHunkKind.modified);
      expect(hunks[0].startLine, 1);

      // Revert ONLY hunk 0 (a = 10 -> a = 1) while preserving hunk 1 (d = 40, e = 5)
      final afterRevert = revertSingleHunk(baseline, current, hunks[0]);
      expect(afterRevert, 'a = 1\nb = 2\nc = 3\nd = 40\ne = 5\n');
    });

    test('#6 AST Smart Selection Expand / Shrink chain grows strictly', () {
      const src = '''
greet(name: String) -> String:
  if name != "":
    msg = formatTag(name, 42)
    return msg
  return "anon"
''';
      final off = src.indexOf('name, 42') + 2;
      final chain = computeSmartSelectionChain(src, off);
      expect(chain.length, greaterThanOrEqualTo(5));
      expect(src.substring(chain.first.start, chain.first.end), 'name');
      expect(
        chain
            .any((r) => src.substring(r.start, r.end) == 'formatTag(name, 42)'),
        isTrue,
      );
      expect(chain.last.start, 0);
      expect(chain.last.end, src.length);
    });

    test(
        '#7 Workspace TODO / FIXME / BUG / HACK / NOTE scanner orders by severity',
        () {
      final ws = QudsWorkspace(files: {
        'main.quds': '# TODO: add caching\nx = 1\n# BUG: race condition\n',
        'app/ui.qhtml': '<!-- FIXME: align mobile header -->\n',
      });
      final todos = scanWorkspaceTodoItems(ws);
      expect(todos, hasLength(3));
      expect(todos[0].tag, 'BUG');
      expect(todos[1].tag, 'FIXME');
      expect(todos[2].tag, 'TODO');
    });

    test(
        '#8 Safe Rename / Move File rewrites all cross-file use file:... imports',
        () {
      final ws = QudsWorkspace(files: {
        'app/utils.quds': 'doubleIt(n: int) -> int:\n  return n * 2\n',
        'app/main.quds': 'use file:./utils.quds as u\nprint(u.doubleIt(5))\n',
        'tests/spec.quds':
            'use file:../app/utils.quds as u\nexpect(u.doubleIt(3), 6)\n',
      });
      final plan =
          planSafeRenameFile(ws, 'app/utils.quds', 'shared/math_utils.quds');
      expect(plan.updates, hasLength(2));
      applySafeRenamePlan(ws, plan);
      expect(ws.readFile('app/utils.quds'), isNull);
      expect(ws.readFile('shared/math_utils.quds'), isNotNull);
      expect(
        ws.readFile('app/main.quds'),
        contains('use file:../shared/math_utils.quds as u'),
      );
      expect(
        ws.readFile('tests/spec.quds'),
        contains('use file:../shared/math_utils.quds as u'),
      );
    });

    test(
        '#9 Inline Color Literal extraction and format-preserving serialization',
        () {
      const src = '''
primary = Color(0xFF38BDF8)
accentHex = "#F97316"
''';
      final colors = extractColorLiterals(src);
      expect(colors, hasLength(2));
      expect(colors[0].argb, 0xFF38BDF8);
      expect(colors[0].format, QudsColorFormat.argbHex0x);
      expect(colors[1].argb, 0xFFF97316);
      expect(colors[1].format, QudsColorFormat.hashRgb6);
      expect(formatColorLiteral(0xFF10B981, colors[0].format), '0xFF10B981');
      expect(formatColorLiteral(0xFF10B981, colors[1].format), '#10B981');
    });

    test('#10 Watch Expressions evaluator evaluates expressions in scope',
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
