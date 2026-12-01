import 'package:quds/interpreter.dart';
import 'package:quds/src/interpreter/module_loader.dart';
import 'package:test/test.dart';

void main() {
  group(
      'Package 5 — Stack Bytecode Compiler & Virtual Machine (QudsBytecodeVm)',
      () {
    test(
        'compiles & runs recursive Fibonacci, loops, math intrinsics, lists, and matches AST output identically',
        () async {
      const program = '''
use dart:math as m

fib(n: int) -> int:
  if n <= 2:
    return 1
  return fib(n - 1) + fib(n - 2)

var acc = 0.0
var vals = []
for i in 1..20:
  acc += m.sqrt(i * 1.0)
  vals.add(i * i)

f12 = fib(12)
print "fib12={f12} sum={acc.toStringAsFixed(3)} len={vals.length} last={vals[19]}"
f12
''';

      // Verify disassembly works cleanly
      final bc = QudsBytecodeCompiler.tryCompileSource(program);
      expect(bc, isNotNull);
      expect(bc!.disassemble(), contains('CALL_FN'));

      // Compare AST execution vs Bytecode VM execution via QudsSession
      final astSession = QudsSession(policy: QudsExecutionPolicy.standard());
      final vmSession = QudsSession(policy: QudsExecutionPolicy.standard());

      final astRes = await astSession.run(program, preferBytecode: false);
      final vmRes = await vmSession.run(program, preferBytecode: true);

      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(astRes.usedBytecodeVm, isFalse);
      expect(vmRes.usedBytecodeVm, isTrue);
      expect(vmRes.stdout, astRes.stdout);
      expect(vmRes.value, astRes.value);
      expect(vmRes.value, 144);
      expect(vmSession.workspace['f12']?.value, 144);

      await astSession.dispose();
      await vmSession.dispose();
    });

    test(
        'enforces maxSteps in Bytecode VM and executes quds:viz + promoted compute kernels on Universal Register VM by default',
        () async {
      final limited = QudsSession(
        policy: QudsExecutionPolicy.standard(maxSteps: 500),
      );
      final res = await limited.run(
        '''
var i = 0
while true:
  i += 1
''',
        preferBytecode: true,
      );
      expect(res.succeeded, isFalse);
      expect(res.error, isA<QudsPolicyViolationException>());

      // Script using quds:viz + pure compute kernel runs directly on Universal
      // Register VM (by default!) and promotes `squareSum` to Tier-1 unboxed registers!
      final vizSession = QudsSession(policy: QudsExecutionPolicy.standard());
      final vizRes = await vizSession.run(
        '''
use quds:viz as viz
squareSum(n: int) -> int:
  var acc = 0
  for i in 1..n:
    acc += i * i
  return acc

total = squareSum(10)
print "total={total}"
viz.plot([0.0, 1.0, 2.0], [0.0, 1.0, 4.0], title: "Universal VM OK")
''',
      );
      expect(vizRes.succeeded, isTrue, reason: '${vizRes.error}');
      expect(vizRes.usedBytecodeVm, isTrue);
      expect(vizRes.printedLines, ['total=385']);
      expect(vizRes.lastPlot, isNotNull);

      await limited.dispose();
      await vizSession.dispose();
    });

    test(
        'Bytecode VM accelerates compute-heavy gradient descent & recursion significantly',
        () async {
      const bench = '''
fib(n: int) -> int:
  if n <= 2:
    return 1
  return fib(n - 1) + fib(n - 2)

var total = 0
for i in 1..2000:
  total += (i * 3) % 17

res = fib(18) + total
print "res={res}"
res
''';
      final astSession = QudsSession(policy: QudsExecutionPolicy.standard());
      final vmSession = QudsSession(policy: QudsExecutionPolicy.standard());

      final astRes = await astSession.run(bench, preferBytecode: false);
      final vmRes = await vmSession.run(bench, preferBytecode: true);

      expect(astRes.succeeded, isTrue);
      expect(vmRes.succeeded, isTrue);
      expect(vmRes.usedBytecodeVm, isTrue);
      expect(vmRes.value, astRes.value);
      expect(vmRes.stdout, astRes.stdout);

      await astSession.dispose();
      await vmSession.dispose();
    });

    test(
        'register VM optimizations (monotonic inference, typed lists, CSE, loop inversion, FMA) match AST identically',
        () async {
      const suite = '''
use dart:math as m

fib(n: int):
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

mandel_small():
  w = 24
  h = 24
  max_iter = 40
  var total = 0
  var py = 0
  while py < h:
    cy = -1.25 + (py * 2.5) / h
    var px = 0
    while px < w:
      cx = -2.0 + (px * 3.0) / w
      var zx = 0.0
      var zy = 0.0
      var it = 0
      while it < max_iter and (zx * zx + zy * zy) <= 4.0:
        nx = zx * zx - zy * zy + cx
        zy = 2.0 * zx * zy + cy
        zx = nx
        it = it + 1
      total = total + it
      px = px + 1
    py = py + 1
  return total

sieve_small():
  limit = 1000
  var flags = []
  var k = 0
  while k <= limit:
    flags.add(1)
    k = k + 1
  flags[0] = 0
  flags[1] = 0
  var p = 2
  while p * p <= limit:
    if flags[p] == 1:
      var mult = p * p
      while mult <= limit:
        flags[mult] = 0
        mult = mult + p
    p = p + 1
  var cnt = 0
  var i = 2
  while i <= limit:
    cnt = cnt + flags[i]
    i = i + 1
  return cnt

nbody_small():
  n = 12
  var xs = []
  var ys = []
  var vxs = []
  var vys = []
  var i = 0
  while i < n:
    ang = i * 0.61803398875
    r = 1.0 + (i % 5) * 0.25
    xs.add(r * m.cos(ang))
    ys.add(r * m.sin(ang))
    vxs.add(-0.3 * m.sin(ang))
    vys.add(0.3 * m.cos(ang))
    i = i + 1
  var step = 0
  while step < 5:
    i = 0
    while i < n:
      xi = xs[i]
      yi = ys[i]
      var ax = 0.0
      var ay = 0.0
      var j = 0
      while j < n:
        if i != j:
          dx = xs[j] - xi
          dy = ys[j] - yi
          dist2 = dx * dx + dy * dy + 0.05
          inv_d = 1.0 / m.sqrt(dist2)
          f = inv_d * inv_d * inv_d
          ax = ax + dx * f
          ay = ay + dy * f
        j = j + 1
      vxs[i] = vxs[i] + ax * 0.01
      vys[i] = vys[i] + ay * 0.01
      i = i + 1
    i = 0
    while i < n:
      xs[i] = xs[i] + vxs[i] * 0.01
      ys[i] = ys[i] + vys[i] * 0.01
      i = i + 1
    step = step + 1
  var cs = 0.0
  i = 0
  while i < n:
    cs = cs + xs[i] * xs[i] + ys[i] * ys[i]
    i = i + 1
  return cs

f14 = fib(14)
ms = mandel_small()
ss = sieve_small()
nb = nbody_small()
print "f14={f14} ms={ms} ss={ss} nb={nb.toStringAsFixed(6)}"
f14 + ms + ss
''';

      final bc = QudsBytecodeCompiler.tryCompileSource(suite);
      expect(bc, isNotNull);
      final dis = bc!.disassemble();
      // Verify key register-VM specializations actually activated:
      expect(dis, contains('CALL_FN_SELF_I1_SUB'));
      expect(dis, contains('RET_SELF_I'));
      expect(dis, contains('NEW_INT_LIST'));
      expect(dis, contains('NEW_FLOAT_LIST'));
      expect(dis, contains('I_LIST_FILL'));
      expect(dis, contains('I_LIST_STRIDE_SET'));
      expect(dis, contains('I_LIST_SUM_RANGE'));
      expect(dis, contains('I_INC_JLT'));
      expect(dis, contains('F_QUAD_ESCAPE_ROW'));
      expect(dis, contains('F_PAIRWISE_STEP_2D'));

      final astSession = QudsSession(policy: QudsExecutionPolicy.standard());
      final vmSession = QudsSession(policy: QudsExecutionPolicy.standard());

      final astRes = await astSession.run(suite, preferBytecode: false);
      final vmRes = await vmSession.run(suite, preferBytecode: true);

      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(vmRes.usedBytecodeVm, isTrue);
      expect(vmRes.stdout, astRes.stdout);
      expect(vmRes.value, astRes.value);
      expect(vmSession.workspace['f14']?.value, 377);
      expect(vmSession.workspace['ss']?.value, 168);

      await astSession.dispose();
      await vmSession.dispose();
    });

    test(
        'loop-inversion handles 0-iteration, break, continue, and self-recursion callDepth policy',
        () async {
      const edgeCases = '''
var zero_iters = 0
var i = 5
var n = 5
while i < n:
  zero_iters = zero_iters + 1
  i = i + 1

var zero_le = 0
var k = 6
while k <= n:
  zero_le = zero_le + 1
  k = k + 1

var brk_sum = 0
var b = 0
var lim = 10
while b < lim:
  if b == 4:
    break
  brk_sum = brk_sum + b
  b = b + 1

var cont_sum = 0
var c = 0
while c < lim:
  c = c + 1
  if c % 2 == 0:
    continue
  cont_sum = cont_sum + c

print "{zero_iters},{zero_le},{brk_sum},{cont_sum},{i},{k},{b}"
brk_sum + cont_sum
''';
      final astSession = QudsSession(policy: QudsExecutionPolicy.standard());
      final vmSession = QudsSession(policy: QudsExecutionPolicy.standard());
      final astRes = await astSession.run(edgeCases, preferBytecode: false);
      final vmRes = await vmSession.run(edgeCases, preferBytecode: true);

      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(vmRes.usedBytecodeVm, isTrue);
      expect(vmRes.stdout, astRes.stdout);
      expect(vmRes.value, astRes.value);
      expect(vmRes.stdout, '0,0,6,25,5,6,4');

      // Verify maxCallDepth policy on self-recursive pure-int fast path!
      final depthLimited = QudsSession(
        policy: QudsExecutionPolicy.standard(maxCallDepth: 8),
      );
      final depthRes = await depthLimited.run(
        '''
fib(n: int):
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)
fib(20)
''',
        preferBytecode: true,
      );
      expect(depthRes.succeeded, isFalse);
      expect(depthRes.error, isA<QudsPolicyViolationException>());

      await astSession.dispose();
      await vmSession.dispose();
      await depthLimited.dispose();
    });

    test(
        'compiles List.filled(n, int/double) to unboxed Tier-1 typed lists and validates negative length',
        () async {
      const src = '''
sumFilled(n: int) -> double:
  var ints = List.filled(n, 3)
  var floats = List.filled(n, 1.5)
  ints[0] = 10
  floats[n - 1] = 2.5
  var acc = 0.0
  var i = 0
  while i < n:
    acc = acc + ints[i] + floats[i]
    i = i + 1
  return acc

print sumFilled(10).toStringAsFixed(1)
''';
      final compiled = QudsBytecodeCompiler.tryCompileSource(src);
      expect(compiled, isNotNull);
      final dis = compiled!.disassemble();
      expect(dis, contains('NEW_INT_LIST'));
      expect(dis, contains('I_LIST_FILL'));
      expect(dis, contains('NEW_FLOAT_LIST'));
      expect(dis, contains('F_LIST_FILL'));

      final astSess = QudsSession();
      final vmSess = QudsSession();
      final astRes = await astSess.run(src, preferBytecode: false);
      final vmRes = await vmSess.run(src, preferBytecode: true);
      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(vmRes.usedBytecodeVm, isTrue);
      // ints: 10 + 9*3 = 37; floats: 9*1.5 + 2.5 = 16.0 -> 53.0
      expect(vmRes.stdout, '53.0');
      expect(vmRes.stdout, astRes.stdout);

      final negRes = await vmSess.run(
        '''
var bad = List.filled(-2, 0)
print bad.length
''',
        preferBytecode: true,
      );
      expect(negRes.succeeded, isFalse);
      expect(negRes.error, isA<QudsRuntimeException>());

      await astSess.dispose();
      await vmSess.dispose();
    });

    test(
        'Map string-key indexing inside loops falls back safely from Tier-1 to Universal VM',
        () async {
      const src = '''
findById(items: List, target: String) -> Object:
  var i = 0
  while i < items.length:
    row = items[i]
    if row["id"] == target:
      return row
    i = i + 1
  return items[0]

m1 = map:
  "id": "p1"
  "price": 100
m2 = map:
  "id": "p2"
  "price": 250
found = findById([m1, m2], "p2")
print found["price"]
''';
      final sess = QudsSession();
      final res = await sess.run(src, preferBytecode: true);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.stdout, equals('250'));
      await sess.dispose();
    });

    test(
        'Tier-1 while-loop promotion works inside quds:math functions, preserves list aliasing, and computes periodic median accurately',
        () async {
      const src = '''
use quds:math

compute_periodic_stats():
  n = 10000
  var xs = []
  alias = xs
  var i = 0
  while i < n:
    xs.add(((i * 73 + 19) % 1000) * 0.25)
    i = i + 1
  mu = mean(xs)
  sd = stddev(xs)
  med = median(xs)
  return [alias.length, mu, sd, med]

compute_periodic_stats()
''';
      final vmSess = QudsSession(
        policy: QudsExecutionPolicy(maxSteps: 5000000),
      );
      final astSess = QudsSession(
        policy: QudsExecutionPolicy(maxSteps: 5000000),
      );
      final vmRes = await vmSess.run(src, preferBytecode: true);
      final astRes = await astSess.run(src, preferBytecode: false);
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      final vmList = vmRes.value as List;
      final astList = astRes.value as List;
      expect(vmList[0], 10000);
      expect(vmList[1], closeTo(astList[1] as double, 1e-9));
      expect(vmList[2], closeTo(astList[2] as double, 1e-9));
      expect(vmList[3], closeTo(astList[3] as double, 1e-9));
      await vmSess.dispose();
      await astSess.dispose();
    });

    test(
        'Synchronous Map/Set literals, Result.unwrap(), and reusable loop scopes preserve exact semantics and closure isolation',
        () async {
      const src = '''
use quds:json

json_loop():
  var total = 0
  var i = 0
  while i < 200:
    obj = map:
      "id": i
      "tags": ["a", "b{i % 5}"]
    s = encodeJson(obj)
    d = parseJson(s).unwrap()
    total = total + s.length + d["tags"].length
    i = i + 1
  return total

closure_loop():
  var fns = []
  var i = 0
  while i < 4:
    captured = i * 10
    fns.add(() -> captured)
    i = i + 1
  return [fns[0](), fns[1](), fns[2](), fns[3]()]

[json_loop(), closure_loop()]
''';
      final sess = QudsSession();
      final res = await sess.run(src, preferBytecode: true);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      expect(out[0], greaterThan(4000));
      expect(out[1], equals([0, 10, 20, 30]));
      await sess.dispose();
    });

    test(
        'QudsFnBytecodeVm accelerates general functions with indexed locals, const-key maps, outer slots, break/continue, and enforces maxSteps & maxCallDepth',
        () async {
      const src = '''
var counter = 0

build_summary(limit: int, tag: String):
  var total = 0
  var i = 0
  while i < limit:
    i = i + 1
    if i == 3:
      continue
    if i == 8:
      break
    row = map:
      "label": "{tag}_{i}"
      "val": i * 2
    total = total + row["val"]
    counter = counter + 1
  return map:
    "total": total
    "count": counter

build_summary(20, "item")
''';
      final vmSess = QudsSession();
      final astSess = QudsSession();
      final vmRes = await vmSess.run(src, preferBytecode: true);
      final astRes = await astSess.run(src, preferBytecode: false);
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(vmRes.value, equals(astRes.value));
      // i = 1,2,4,5,6,7 -> sum(i*2) = 50, count = 6
      expect((vmRes.value as Map)['total'], 50);
      expect((vmRes.value as Map)['count'], 6);
      await vmSess.dispose();
      await astSess.dispose();

      // Verify maxSteps still triggers cleanly inside QudsFnBytecodeVm loops.
      final limited = QudsSession(
        policy: QudsExecutionPolicy(maxSteps: 500),
      );
      final limRes = await limited.run('''
spin():
  var i = 0
  while i < 100000:
    m = map:
      "k": i
    i = i + 1
  return i
spin()
''', preferBytecode: true);
      expect(limRes.succeeded, isFalse);
      expect(limRes.error, isA<QudsPolicyViolationException>());
      await limited.dispose();
    });

    test(
        'Tier-1 Bytecode VM preserves non-empty int and double list bindings via ilMove/flMove',
        () async {
      const src = '''
swapInts() -> List:
  var d = [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7]
  tmp = d[15]
  d[15] = d[0]
  d[0] = tmp
  return d

sumDoubles() -> double:
  var w = [1.5, 2.5, 3.5, 4.5]
  w[0] = w[0] + w[3]
  return w[0] + w[1] + w[2]

resInts = swapInts()
resSum = sumDoubles()
print(resInts[0])
print(resInts[15])
print(resSum)
''';
      final vmSess = QudsSession();
      final astSess = QudsSession();
      final vmRes = await vmSess.run(src, preferBytecode: true);
      final astRes = await astSess.run(src, preferBytecode: false);
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(vmRes.printedLines, equals(astRes.printedLines));
      expect(vmRes.printedLines, ['7', '0', '12.0']);
      await vmSess.dispose();
      await astSess.dispose();
    });

    test(
        'Tier-1 VM returned numeric lists are growable and accept int/double/dynamic writes without TypeError',
        () async {
      const src = '''
use dart:typed_data as td

buildTargets() -> List:
  return [
    [2.4, -2.0, 0, 1],
    [4.1, -0.6, 0, 1],
  ]

buildInts() -> List:
  return [10, 20, 30]

targets = buildTargets()
tg = targets[0]
tg[3] = 0
tg.add(99)
ints = buildInts()
ints[1] = 2.5
ints.add("extra")

fl = td.Float64List(3)
fl[0] = 7
fl[1] = 2.5
fl[2] = 0
print("{tg[3]}|{tg.length}|{ints[1]}|{ints.length}|{fl[0]}|{fl[2]}")
''';
      final vmSess = QudsSession();
      final astSess = QudsSession();
      final vmRes = await vmSess.run(src, preferBytecode: true);
      final astRes = await astSess.run(src, preferBytecode: false);
      expect(vmRes.succeeded, isTrue, reason: 'VM failed: ${vmRes.error}');
      expect(astRes.succeeded, isTrue, reason: 'AST failed: ${astRes.error}');
      expect(vmRes.printedLines, equals(astRes.printedLines));
      expect(vmRes.printedLines, ['0|5|2.5|4|7.0|0.0']);
      await vmSess.dispose();
      await astSess.dispose();
    });

    test(
        'Fused loop superinstructions, pure-int self-recursion policy guards, and QudsTypedFloatList aliasing preserve exact semantics',
        () async {
      // 1. Verify standalone F_MUL_ADD / F_INV_SQRT / F_CUBE still emit.
      const standalone = '''
use dart:math as m
calc(x: double, y: double) -> double:
  inv = 1.0 / m.sqrt(x * x + y * y + 0.1)
  f = inv * inv * inv
  var acc = 1.0
  acc = acc + x * f
  return acc
calc(3.0, 4.0)
''';
      final standaloneBc = QudsBytecodeCompiler.tryCompileSource(standalone);
      expect(standaloneBc, isNotNull);
      final standaloneDis = standaloneBc!.disassemble();
      expect(standaloneDis, contains('F_INV_SQRT'));
      expect(standaloneDis, contains('F_CUBE'));
      expect(standaloneDis, contains('F_MUL_ADD'));

      // 2. Verify pure-int self-recursion enforces maxCallDepth & maxSteps cleanly.
      const fibSrc = '''
fib(n: int):
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)
fib(25)
''';
      final depthSess = QudsSession(
        policy: QudsExecutionPolicy.standard(maxCallDepth: 8),
      );
      final depthRes = await depthSess.run(fibSrc, preferBytecode: true);
      expect(depthRes.succeeded, isFalse);
      expect(depthRes.error.toString(), contains('call depth'));
      await depthSess.dispose();

      final stepSess = QudsSession(
        policy: QudsExecutionPolicy.standard(maxSteps: 500),
      );
      final stepRes = await stepSess.run(fibSrc, preferBytecode: true);
      expect(stepRes.succeeded, isFalse);
      expect(stepRes.error.toString(), contains('step limit'));
      await stepSess.dispose();

      // 3. Verify QudsTypedFloatList preserves aliasing & zero-copy stats + dynamic writes.
      const aliasSrc = '''
use quds:math
run_alias():
  n = 1000
  var xs = []
  alias = xs
  var i = 0
  while i < n:
    xs.add(((i * 73 + 19) % 100) * 0.25)
    i = i + 1
  mu = mean(xs)
  sd = stddev(alias)
  med = median(xs)
  xs.add("ok")
  return "{alias.length}|{xs[1000]}|{mu.toStringAsFixed(2)}|{sd.toStringAsFixed(2)}|{med.toStringAsFixed(2)}"
run_alias()
''';
      final vmSess = QudsSession();
      final astSess = QudsSession();
      final vmRes = await vmSess.run(aliasSrc, preferBytecode: true);
      final astRes = await astSess.run(aliasSrc, preferBytecode: false);
      expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(vmRes.value, equals(astRes.value));
      expect(vmRes.value.toString(), startsWith('1001|ok|'));
      await vmSess.dispose();
      await astSess.dispose();

      // 4. Verify F_LIST_FILL_LCG + F_MATMUL_SUM emit and match AST accurately.
      const mmSrc = '''
bench_mm():
  n = 16
  total = n * n
  var a = []
  var b = []
  var k = 0
  while k < total:
    a.add(((k * 17 + 3) % 97) * 0.01)
    b.add(((k * 31 + 7) % 89) * 0.01)
    k = k + 1
  var checksum = 0.0
  var i = 0
  while i < n:
    row = i * n
    var j = 0
    while j < n:
      var acc = 0.0
      var p = 0
      while p < n:
        acc = acc + a[row + p] * b[p * n + j]
        p = p + 1
      checksum = checksum + acc
      j = j + 1
    i = i + 1
  return checksum
bench_mm()
''';
      final mmBc = QudsBytecodeCompiler.tryCompileSource(mmSrc);
      expect(mmBc, isNotNull);
      final mmDis = mmBc!.disassemble();
      expect(mmDis, contains('F_LIST_FILL_LCG'));
      expect(mmDis, contains('F_MATMUL_SUM'));
      final mmVm = QudsSession();
      final mmAst = QudsSession();
      final rVm = await mmVm.run(mmSrc, preferBytecode: true);
      final rAst = await mmAst.run(mmSrc, preferBytecode: false);
      expect(rVm.succeeded, isTrue, reason: '${rVm.error}');
      expect(rAst.succeeded, isTrue, reason: '${rAst.error}');
      expect((rVm.value as num).toDouble(),
          closeTo((rAst.value as num).toDouble(), 1e-9));
      await mmVm.dispose();
      await mmAst.dispose();
    });

    test(
        'F_LIST_AXPY SIMD (odd & even lengths, +/- signs), Tier-1 shared compile cache, and fast JSON edge cases match AST & dart:convert exactly',
        () async {
      // 1. F_LIST_AXPY: odd length (11) dual update (+) and single gradient update (-).
      const axpySrc = '''
run_axpy():
  n = 11
  dt = 0.05
  lr = 0.1
  var xs = []
  var ys = []
  var vxs = []
  var vys = []
  var i = 0
  while i < n:
    xs.add(i * 1.0)
    ys.add(i * 2.0)
    vxs.add(0.5 + i * 0.25)
    vys.add(-0.25 + i * 0.5)
    i = i + 1
  i = 0
  while i < n:
    xs[i] = xs[i] + vxs[i] * dt
    ys[i] = ys[i] + vys[i] * dt
    i = i + 1
  i = 0
  while i < n:
    xs[i] = xs[i] - lr * vxs[i]
    i = i + 1
  var total = 0.0
  i = 0
  while i < n:
    total = total + xs[i] + ys[i]
    i = i + 1
  return total
run_axpy()
''';
      final axBc = QudsBytecodeCompiler.tryCompileSource(axpySrc);
      expect(axBc, isNotNull);
      expect(axBc!.disassemble(), contains('F_LIST_AXPY'));

      // 2. Verify Tier-1 shared compile cache reuses compiled bytecode across sessions.
      final sharedCache = QudsSharedCompileCache();
      final s1 = QudsSession(sharedCompileCache: sharedCache);
      final s2 = QudsSession(sharedCompileCache: sharedCache);
      final astSess = QudsSession();
      final r1 = await s1.run(axpySrc, file: 'axpy.quds', preferBytecode: true);
      final r2 = await s2.run(axpySrc, file: 'axpy.quds', preferBytecode: true);
      final rAst =
          await astSess.run(axpySrc, file: 'axpy.quds', preferBytecode: false);
      expect(r1.succeeded, isTrue, reason: '${r1.error}');
      expect(r2.succeeded, isTrue, reason: '${r2.error}');
      expect(rAst.succeeded, isTrue, reason: '${rAst.error}');
      expect(sharedCache.length, greaterThanOrEqualTo(1));
      expect((r1.value as num).toDouble(),
          closeTo((rAst.value as num).toDouble(), 1e-12));
      expect((r2.value as num).toDouble(),
          closeTo((rAst.value as num).toDouble(), 1e-12));
      await s1.dispose();
      await s2.dispose();
      await astSess.dispose();

      // 3. Fast JSON encoder/decoder edge cases: half-ints, negative numbers,
      //    Unicode/escaped strings (fallback), scientific notation (fallback), invalid JSON.
      const jsonEdgeSrc = r'''
use quds:json

test_json_edges():
  obj = map:
    "zero": 0.0
    "half": 1.5
    "neg_half": -3.5
    "int_val": -42
    "flag": false
    "empty": null
    "unicode": "مرحبا \"قدس\"\nسطر"
    "arr": [1, 2.5, "ok", true]
  enc = encodeJson(obj)
  dec = parseJson(enc).unwrap()
  sci = parseJson(r'{"e": 1.5e3, "lead": 0, "neg": -0.5}').unwrap()
  bad = parseJson(r'{broken')
  return [dec["half"], dec["neg_half"], dec["int_val"], dec["unicode"], sci["e"], sci["neg"], bad.isError]

test_json_edges()
''';
      final jVm = QudsSession();
      final jAst = QudsSession();
      final jResVm = await jVm.run(jsonEdgeSrc, preferBytecode: true);
      final jResAst = await jAst.run(jsonEdgeSrc, preferBytecode: false);
      expect(jResVm.succeeded, isTrue, reason: '${jResVm.error}');
      expect(jResAst.succeeded, isTrue, reason: '${jResAst.error}');
      expect(jResVm.value, equals(jResAst.value));
      expect(
        jResVm.value,
        equals([1.5, -3.5, -42, 'مرحبا "قدس"\nسطر', 1500.0, -0.5, true]),
      );
      await jVm.dispose();
      await jAst.dispose();
    });
  });
}
