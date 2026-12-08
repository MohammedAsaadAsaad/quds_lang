import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Point 1: QudsFnBytecodeVm try/catch/finally, Closures/Upvalues & .qbc',
      () {
    test(
        'compiles and executes try/catch/else/finally, throw, rethrow, and typed catch in QudsFnBytecodeVm',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
var log = []

safeDiv(a: int, b: int) -> int:
  try:
    if b == 0:
      throw "DIV_ZERO"
    res = a ~/ b
    log.add("ok")
    return res
  catch e:
    log.add("caught:" + "{e}")
    return -1
  finally:
    log.add("fin")

rethrowDemo(flag: bool) -> String:
  try:
    try:
      if flag:
        throw "BOOM"
      return "clean"
    catch e:
      log.add("inner:" + "{e}")
      rethrow
  catch outer:
    return "recovered:" + "{outer}"

r1 = safeDiv(10, 2)
r2 = safeDiv(10, 0)
r3 = rethrowDemo(true)
r4 = rethrowDemo(false)
[r1, r2, r3, r4, log]
''');

      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      expect(out[0], 5);
      expect(out[1], -1);
      expect(out[2], 'recovered:BOOM');
      expect(out[3], 'clean');
      expect(out[4], ['ok', 'fin', 'caught:DIV_ZERO', 'fin', 'inner:BOOM']);

      // Confirm BOTH functions actually compiled to QudsFnBytecodeVm (not AST fallback!)
      final safeDivFn = session.getVariable('safeDiv') as QudsUserFunction;
      final compiledSafe = QudsFnBytecodeCompiler.getOrCompile(safeDivFn);
      expect(compiledSafe, isNotNull);
      expect(compiledSafe!.exceptionHandlers, isNotEmpty);

      final rethrowFn = session.getVariable('rethrowDemo') as QudsUserFunction;
      final compiledRethrow = QudsFnBytecodeCompiler.getOrCompile(rethrowFn);
      expect(compiledRethrow, isNotNull);
      expect(
          compiledRethrow!.exceptionHandlers.length, greaterThanOrEqualTo(2));
    });

    test(
        'compiles closures & local functions with live shared mutable upvalues in QudsFnBytecodeVm',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
makeCounter(start: int) -> List:
  var count = start
  inc = (delta: int) -> :
    count = count + delta
    return count
  peek() -> int:
    return count
  return [inc, peek]

pair = makeCounter(10)
inc = pair[0]
peek = pair[1]
a = inc(5)
b = inc(7)
c = peek()
[a, b, c]
''');

      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.value, [15, 22, 22]);

      // Confirm enclosing makeCounter AND returned closure compiled to bytecode!
      final makeCounterFn =
          session.getVariable('makeCounter') as QudsUserFunction;
      final compiledOuter = QudsFnBytecodeCompiler.getOrCompile(makeCounterFn);
      expect(compiledOuter, isNotNull);

      final incFn = session.getVariable('inc') as QudsUserFunction;
      final compiledInc = QudsFnBytecodeCompiler.getOrCompile(incFn);
      expect(compiledInc, isNotNull);

      final peekFn = session.getVariable('peek') as QudsUserFunction;
      final compiledPeek = QudsFnBytecodeCompiler.getOrCompile(peekFn);
      expect(compiledPeek, isNotNull);
    });

    test(
        'QbcBundle precompiles & round-trips QudsCompiledUserFn with exceptionHandlers in .qbc',
        () async {
      const src = '''
guardedAdd(a: int, b: int) -> int:
  try:
    if a < 0:
      throw "NEG"
    return a + b
  catch e:
    return -99
  finally:
    x = 1
''';
      final bundle = QbcBundle.compileFromSources(
        entryPoint: 'main.quds',
        files: {'main.quds': src},
        precompileTier1: false,
        precompileFunctions: true,
      );
      expect(bundle.compiledFunctions.containsKey('main.quds::guardedAdd'),
          isTrue);
      final origFn = bundle.compiledFunctions['main.quds::guardedAdd']!;
      expect(origFn.exceptionHandlers, isNotEmpty);

      final kp = generateEd25519KeyPair();
      final bytes = QbcCodec.encodeBundle(bundle, signingSeed: kp.seed);
      final decoded = QbcCodec.decodeBundle(
        bytes,
        trustedPublicKey: kp.publicKey,
        requireSignature: true,
      );
      final rtFn = decoded.bundle.compiledFunctions['main.quds::guardedAdd'];
      expect(rtFn, isNotNull);
      expect(rtFn!.code, origFn.code);
      expect(rtFn.exceptionHandlers.length, origFn.exceptionHandlers.length);
      expect(rtFn.arity, 2);
    });
  });

  group('Point 2: QudsFnBytecodeOptimizer (Constant Folding + Peephole + DCE)',
      () {
    test(
        'folds constant arithmetic/branches, eliminates dead code, and preserves exception tables',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
computeOptimized(x: int) -> int:
  k = (2 * 30) + (100 ~/ 4) - 5
  if false:
    dead = 999999
    return dead
  try:
    if x < 0:
      throw "NEG"
    return x + k
    unreachable = 12345
  catch e:
    return -k

[computeOptimized(10), computeOptimized(-3)]
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.value, [90, -80]);

      final fn = session.getVariable('computeOptimized') as QudsUserFunction;
      final unopt = QudsFnBytecodeCompiler.tryCompile(fn, optimize: false)!;
      final (opt, stats) = QudsFnBytecodeOptimizer.optimizeWithStats(unopt);
      expect(stats.constantsFolded, greaterThanOrEqualTo(3));
      expect(stats.deadInstructionsRemoved, greaterThan(0));
      expect(stats.instructionsAfter, lessThan(stats.instructionsBefore));
      expect(opt.exceptionHandlers, isNotEmpty);
    });
  });

  group('Point 3: Monomorphic Inline Caching & Typed Buffers', () {
    test(
        'records monomorphic IC hits on hot QudsInstance field reads and writes',
        () async {
      QudsFnBytecodeVm.resetIcStats();
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
class Vec2:
  var x: double = 0.0
  var y: double = 0.0

stepMany(v: Vec2, n: int) -> double:
  var i = 0
  while i < n:
    v.x = v.x + 1.5
    v.y = v.y + 0.5
    i = i + 1
  return v.x + v.y

p = Vec2()
stepMany(p, 50)
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.value, closeTo(100.0, 1e-9));
      // 50 iterations * 4 cached field ops (2 reads + 2 writes) -> many IC hits!
      expect(QudsFnBytecodeVm.icHits, greaterThan(150));
      expect(QudsFnBytecodeVm.icMisses, greaterThanOrEqualTo(1));
    });

    test(
        'supports Float32Array, Float64Array, Int32Array, Uint8Array fast operations and VM indexing',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
computeBuffers() -> List:
  a = Float32Array([1.0, 2.0, 3.0, 4.0])
  b = Float32Array(4)
  b.fill(2.0)
  d = a.dot(b)
  a.addInPlace(b)
  a.scale(0.5)

  i32 = Int32Array([10, 20, 30])
  i32[1] = 25
  var acc = 0
  var k = 0
  while k < i32.length:
    acc = acc + i32[k]
    k = k + 1

  u8 = Uint8Array([300, -5, 128])
  f64 = Float64Array([1.25, 2.75])
  var fSum = 0.0
  for v in f64:
    fSum = fSum + v

  return [d, a.sum(), acc, u8[0], u8[1], u8[2], u8.byteLength, fSum]

computeBuffers()
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      expect(out[0], closeTo(20.0, 1e-5)); // (1+2+3+4)*2 = 20
      expect(out[1], closeTo(9.0, 1e-5)); // ([3,4,5,6]*0.5).sum() = 9
      expect(out[2], 65); // 10 + 25 + 30
      expect(out[3], 255); // clamped
      expect(out[4], 0); // clamped
      expect(out[5], 128);
      expect(out[6], 3);
      expect(out[7], closeTo(4.0, 1e-9));
    });
  });

  group('Point 4: Memory & Allocation Quota (maxHeapBytes)', () {
    test('enforces maxHeapBytes on Typed Buffers, strings, lists, and objects',
        () async {
      // 1. Typed buffer exceeds quota cleanly
      final s1 = QudsSession(maxHeapBytes: 1024);
      addTearDown(s1.dispose);
      final r1 = await s1.run('buf = Float64Array(500)\nbuf.length');
      expect(r1.succeeded, isFalse);
      expect(r1.error, isA<QudsPolicyViolationException>());
      expect(
        (r1.error as QudsPolicyViolationException).kind,
        QudsPolicyViolationKind.memoryLimit,
      );

      // 2. Runaway list/string allocation loop exceeds quota cleanly
      final s2 = QudsSession(maxHeapBytes: 4096);
      addTearDown(s2.dispose);
      final r2 = await s2.run('''
var items = []
var i = 0
while i < 2000:
  items.add("payload_" + "{i}")
  i = i + 1
items.length
''');
      expect(r2.succeeded, isFalse);
      expect(r2.error, isA<QudsPolicyViolationException>());
      expect(
        (r2.error as QudsPolicyViolationException).kind,
        QudsPolicyViolationKind.memoryLimit,
      );

      // 3. Normal workload within quota succeeds and reports allocatedBytes
      final s3 = QudsSession(maxHeapBytes: 64 * 1024);
      addTearDown(s3.dispose);
      final r3 = await s3.run('''
buf = Uint8Array(256)
buf.fill(42)
buf[0]
''');
      expect(r3.succeeded, isTrue, reason: '${r3.error}');
      expect(r3.value, 42);
      expect(s3.allocatedBytes, greaterThanOrEqualTo(256));
    });
  });
}
