import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  group(
      'Package 7 — Chained Loop Fusion & O(1) Match Jump Table in QudsFnBytecodeVm',
      () {
    test(
        'fuses xs.where().map().where().fold() into a single zero-intermediate-list loop',
        () async {
      const code = '''
compute(xs: List<int>, threshold: int) -> int:
  return xs.where(x -> x > threshold).map(x -> x * 3 + 1).where(y -> y % 2 == 0).fold(0, (acc, v) -> acc + v)

var big = []
var i = 1
while i <= 2000:
  big.add(i)
  i += 1
print(compute(big, 10))
''';
      // Verify bytecode actually fused into ONE single loop with ZERO makeList!
      final program = Parser(const Lexer().tokenize(code)).parse();
      final fn = program.statements.first as FunctionDeclaration;
      final compiled = QudsFnBytecodeCompiler.tryCompile(
        QudsUserFunction(
          name: fn.name,
          parameters: fn.parameters,
          body: fn.body,
          expressionBody: fn.expressionBody,
          closure: QudsEnvironment(),
          span: fn.span,
        ),
      );
      expect(compiled, isNotNull);
      var jumpBacks = 0;
      var makeLists = 0;
      for (var pc = 0; pc < compiled!.code.length; pc += 4) {
        final op = compiled.code[pc];
        if (op == QudsFnOp.jumpBack) jumpBacks++;
        if (op == QudsFnOp.makeList) makeLists++;
      }
      expect(jumpBacks, equals(1));
      expect(makeLists, equals(0));

      // Verify exact runtime parity!
      var expected = 0;
      for (var k = 1; k <= 2000; k++) {
        if (k > 10) {
          final y = k * 3 + 1;
          if (y % 2 == 0) expected += y;
        }
      }
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run(code);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, equals(['$expected']));
    });

    test('chained .where().map().any() and .every() short-circuit cleanly',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run('''
checkChain(xs: List<int>) -> String:
  a = xs.where(x -> x > 0).map(x -> x * 10).any(y -> y == 30)
  b = xs.where(x -> x > 0).map(x -> x * 10).every(y -> y >= 10)
  c = xs.where(x -> x > 0).map(x -> x * 10).every(y -> y < 30)
  return "{a}|{b}|{c}"

print(checkChain([-2, 0, 1, 2, 3, 4]))
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, equals(['true|true|false']));
    });

    test(
        'compiles literal MatchExpression (int, String, or-pattern, wildcard) into QudsFnOp.matchTable',
        () async {
      const code = '''
classify(code: int) -> String:
  return match code:
    200 | 201: "OK"
    404: "Not Found"
    500: "Server Error"
    _: "Other"

tag(name: String) -> int:
  return match name:
    "alpha": 1
    "beta": 2
    _: 0

print("{classify(200)}|{classify(201)}|{classify(404)}|{classify(500)}|{classify(418)}")
print("{tag("alpha")}|{tag("beta")}|{tag("gamma")}")
''';
      final program = Parser(const Lexer().tokenize(code)).parse();
      final fn = program.statements.first as FunctionDeclaration;
      final compiled = QudsFnBytecodeCompiler.tryCompile(
        QudsUserFunction(
          name: fn.name,
          parameters: fn.parameters,
          body: fn.body,
          expressionBody: fn.expressionBody,
          closure: QudsEnvironment(),
          span: fn.span,
        ),
      );
      expect(compiled, isNotNull);
      var hasMatchTable = false;
      for (var pc = 0; pc < compiled!.code.length; pc += 4) {
        if (compiled.code[pc] == QudsFnOp.matchTable) hasMatchTable = true;
      }
      expect(hasMatchTable, isTrue);

      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run(code);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(
          res.printedLines,
          equals([
            'OK|OK|Not Found|Server Error|Other',
            '1|2|0',
          ]));
    });
  });
}
