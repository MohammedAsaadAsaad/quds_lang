import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Editor Refactoring & Selection Engines', () {
    test('AST Refactoring: Extract Variable, Extract Function, Inline Variable',
        () {
      const src = '''
computePrice(qty: int, unitPrice: int) -> int:
  tax = qty * unitPrice * 15 / 100
  total = qty * unitPrice + tax
  return total
''';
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

      final ln2Start = src.indexOf('  tax =');
      final ln3End = src.indexOf('\n  return');
      final extFn = extractFunctionRefactoring(
        src,
        ln2Start,
        ln3End,
        fnName: 'calcWithTax',
      );
      expect(extFn, isNotNull);
      expect(
        extFn!.updatedSource,
        contains('calcWithTax(qty: int, unitPrice: int)'),
      );
      expect(extFn.updatedSource, contains('return total'));
      expect(
        extFn.updatedSource,
        contains('total = calcWithTax(qty, unitPrice)'),
      );

      final taxLineOff = src.indexOf('tax =');
      final inlined = inlineVariableRefactoring(src, taxLineOff);
      expect(inlined, isNotNull);
      expect(inlined!.updatedSource, isNot(contains('tax =')));
      expect(inlined.updatedSource, contains('(qty * unitPrice * 15 / 100)'));
    });

    test('AST Smart Selection Expand / Shrink chain grows strictly', () {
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

    test('Safe Rename / Move File rewrites all cross-file use file:... imports',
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
  });
}
