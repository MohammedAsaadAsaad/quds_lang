import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Pillar 4 — Bytecode VM Fast Scalar Kernel, Inline Caches & Parity',
      () {
    test(
        'fast scalar kernel runs 200k numeric loop accurately and exports globals',
        () async {
      const source = '''
var sum = 0
for i in 1..200001:
  sum = sum + (i * 3 - 1)
print(sum)
''';
      final session = QudsSession();
      final res = await session.run(source);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.usedBytecodeVm, isTrue);
      expect(res.printedLines, ['60000700002']);
      expect(session.getVariable('sum'), 60000700002);
      await session.dispose();
    });

    test('fast scalar kernel enforces maxSteps policy violation', () async {
      const source = '''
var sum = 0
for i in 1..50000:
  sum = sum + i
''';
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(maxSteps: 1000),
      );
      final res = await session.run(source);
      expect(res.succeeded, isFalse);
      expect(res.error, isA<QudsPolicyViolationException>());
      await session.dispose();
    });

    test(
        'inline caches handle polymorphic call/field sites safely without mis-dispatch',
        () async {
      const source = '''
class Circle:
  var val: double = 0.0
  score(k: double) -> double:
    val = val + k
    return val * 2.0

class Square:
  var val: double = 0.0
  score(k: double) -> double:
    val = val + k * 3.0
    return val + 10.0

c = Circle(val: 1.0)
s = Square(val: 2.0)
items = [c, s, c, s]
var total = 0.0
for idx in 0..3:
  obj = items[idx]
  total = total + obj.score(1.0) + obj.val
print(total)
''';
      final session = QudsSession();
      final res = await session.run(source);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      // idx=0 Circle: val=2, score=4 -> +6
      // idx=1 Square: val=5, score=15 -> +20
      // idx=2 Circle: val=3, score=6 -> +9
      // idx=3 Square: val=8, score=18 -> +26
      // total = 6 + 20 + 9 + 26 = 61.0
      expect(res.printedLines, ['61.0']);
      await session.dispose();
    });

    test(
        'method shadowing and bare sibling method calls work with optimized exposure',
        () async {
      const source = '''
helper() -> int = 999

class Calc:
  var base: int = 10
  helper() -> int:
    return base + 1
  internalOnly() -> int:
    return base * 2
  compute() -> int:
    return helper() + internalOnly()

c = Calc(base: 5)
print("{helper()},{c.compute()}")
''';
      final session = QudsSession();
      final res = await session.run(source);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, ['999,16']);
      await session.dispose();
    });

    test(
        'zero-allocation range loop preserves continue, break, step, and \$ context',
        () async {
      const source = '''
var acc = 0
for i in 1..20 step 2:
  if i == 5:
    continue
  if i > 11:
    break
  acc += i
var idxSum = 0
for j in 10..12:
  idxSum += \$.index
print("{acc},{idxSum}")
''';
      final session = QudsSession();
      final res = await session.run(source);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      // odd 1..11 skipping 5: 1 + 3 + 7 + 9 + 11 = 31; $.index sum: 0 + 1 + 2 = 3
      expect(res.printedLines, ['31,3']);
      await session.dispose();
    });
  });
}
