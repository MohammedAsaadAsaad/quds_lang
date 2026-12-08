import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group(
      'Point 4 — Bytecode VM: fused List.map/where/fold, closures & try/catch',
      () {
    test(
        'fuses List.where / List.map / List.fold / any / every directly into bytecode with exact semantics & short-circuit',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run('''
computePipeline(nums: List<int>, offset: int) -> int:
  evens = nums.where(x -> x % 2 == 0)
  scaled = evens.map(x -> x * 3 + offset)
  return scaled.fold(0, (acc, v) -> acc + v)

checkPreds(nums: List<int>) -> String:
  hasBig = nums.any(x -> x > 4)
  allPos = nums.every(x -> x > 0)
  shortAny = [1, 2, 0].any(x -> x == 2 or (10 ~/ x) > 0)
  shortEvery = [2, 0, 1].every(x -> x > 0 and (10 ~/ x) > 0)
  return "{hasBig}|{allPos}|{shortAny}|{shortEvery}"

print(computePipeline([1, 2, 3, 4, 5, 6], 10))
print(checkPreds([1, 2, 3, 4, 5]))
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      // evens=[2,4,6] -> scaled=[16,22,28] -> fold=66
      expect(res.printedLines, equals(['66', 'true|true|true|false']));

      final fnPipe = session.getVariable('computePipeline') as QudsUserFunction;
      final fnPred = session.getVariable('checkPreds') as QudsUserFunction;
      expect(QudsFnBytecodeCompiler.getOrCompile(fnPipe), isNotNull);
      expect(QudsFnBytecodeCompiler.getOrCompile(fnPred), isNotNull);
    });

    test(
        'per-iteration closure capture inside fused List.map preserves distinct values',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run('''
buildAdders(xs: List<int>, bonus: int) -> List<dynamic>:
  return xs.map(x -> (y) -> x * 10 + y + bonus)

main() -> void:
  fns = buildAdders([1, 2, 3], 5)
  var out = ""
  for f in fns:
    out += "{f(1)},"
  print(out)

main()
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, equals(['16,26,36,']));

      final fn = session.getVariable('buildAdders') as QudsUserFunction;
      expect(QudsFnBytecodeCompiler.getOrCompile(fn), isNotNull);
    });

    test(
        'mutable upvalue closures + try/catch/finally inside bytecode functions work seamlessly',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run('''
makeSafeAccumulator(start: int) -> dynamic:
  var sum = start
  var errors = 0
  return (items: List<int>) -> :
    var finRan = 0
    try:
      sum = items.fold(sum, (acc, x) -> acc + (100 ~/ x))
    catch e:
      errors += 1
    finally:
      finRan = 1
    return "{sum}:{errors}:{finRan}"

acc = makeSafeAccumulator(10)
print(acc([10, 5]))
print(acc([2, 0]))
print(acc([4]))
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, equals(['40:0:1', '40:1:1', '65:1:1']));

      final fn = session.getVariable('makeSafeAccumulator') as QudsUserFunction;
      expect(QudsFnBytecodeCompiler.getOrCompile(fn), isNotNull);
    });

    test(
        'runtime is-List guard falls back cleanly when receiver is a custom class defining .map',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run('''
class Box:
  value: int
  map(fn: dynamic) -> int:
    return fn(value)

applyMap(target: dynamic) -> dynamic:
  return target.map(x -> x + 7)

print(applyMap([1, 2, 3]))
print(applyMap(Box(value: 35)))
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, equals(['[8, 9, 10]', '42']));

      final fn = session.getVariable('applyMap') as QudsUserFunction;
      expect(QudsFnBytecodeCompiler.getOrCompile(fn), isNotNull);
    });

    test(
        'fused bytecode List.where + map + fold handles 20,000 elements swiftly',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final sw = Stopwatch()..start();
      final res = await session.run('''
bench(n: int) -> int:
  var xs: List<int> = []
  var i = 0
  while i < n:
    xs.add(i)
    i += 1
  return xs.where(x -> x % 2 == 0).map(x -> x + 1).fold(0, (a, b) -> a + b)

print(bench(20000))
''');
      sw.stop();
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, equals(['100000000']));
      expect(sw.elapsedMilliseconds, lessThan(4000));
    });
  });
}
