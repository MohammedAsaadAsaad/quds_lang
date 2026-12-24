import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/complete.dart';
import 'package:test/test.dart';

Future<ProcessResult> _compileAndRunDart(
  String qudsSource, {
  bool enableAsserts = true,
}) async {
  final compilation = compile(qudsSource);
  final dir = Directory.systemTemp.createTempSync('quds_contracts_test_');
  try {
    final dartFile = File('${dir.path}/main.dart');
    dartFile.writeAsStringSync(compilation.dart);
    for (final bundle in compilation.bundles) {
      File('${dir.path}/${bundle.fileName}').writeAsStringSync(bundle.source);
    }
    final args = <String>[
      if (enableAsserts) '--enable-asserts',
      dartFile.path,
    ];
    return await Process.run(Platform.resolvedExecutable, args);
  } finally {
    dir.deleteSync(recursive: true);
  }
}

void main() {
  group('QUDS-178 Function Contracts — Placement & Ordering Rules', () {
    test('rejects require appearing after ensure in block function', () {
      const src = '''
bad(x: int) -> int:
  ensure result >= 0
  require x > 0
  return x
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('require contracts must appear before ensure'),
          ),
        ),
      );
    });

    test('rejects require appearing after ensure! in block function', () {
      const src = '''
bad(x: int) -> int:
  ensure! result >= 0
  require x > 0
  return x
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('require contracts must appear before ensure'),
          ),
        ),
      );
    });

    test('rejects require appearing after ensure on expression-bodied header',
        () {
      const src = '''
bad(x: int) -> int ensure result >= 0 require x > 0 = x
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('require contracts must appear before ensure'),
          ),
        ),
      );
    });

    test('rejects ensure after a regular body statement', () {
      const src = '''
bad(x: int) -> int:
  y = x + 1
  ensure result > 0
  return y
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('must appear at the start of the function body'),
          ),
        ),
      );
    });

    test('rejects ensure! after a regular body statement', () {
      const src = '''
bad(x: int) -> int:
  y = x + 1
  ensure! result > 0
  return y
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('must appear at the start of the function body'),
          ),
        ),
      );
    });

    test('rejects ensure inside a nested block', () {
      const src = '''
bad(x: int) -> int:
  if x > 0:
    ensure result > 0
  return x
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('must appear at the start of the function body'),
          ),
        ),
      );
    });

    test('rejects require after a body statement in a parameterized function',
        () {
      const src = '''
bad(x: int) -> int:
  y = x + 1
  require x > 0
  return y
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('must appear at the start of the function body'),
          ),
        ),
      );
    });

    test('rejects require ... else after a body statement', () {
      const src = '''
bad() -> int:
  y = 1
  require y > 0 else "must be positive"
  return y
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('must appear at the start of the function body'),
          ),
        ),
      );
    });
  });

  group('QUDS-178 Function Contracts — Compile-Time Verification (E420/E421)',
      () {
    test('rejects constant call violating require with E420', () {
      const src = '''
withdraw(amount: double, balance: double) -> double:
  require amount > 0, amount <= balance
  ensure! result >= 0
  return balance - amount

main():
  print withdraw(-5.0, 100.0)
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having((e) => e.code, 'code', 'E420'),
        ),
      );
    });

    test('rejects multi-parameter constant call violating require with E420',
        () {
      const src = '''
withdraw(amount: double, balance: double) -> double:
  require amount > 0, amount <= balance
  return balance - amount

main():
  print withdraw(150.0, 100.0)
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having((e) => e.code, 'code', 'E420'),
        ),
      );
    });

    test('rejects range require violation at compile time (E420)', () {
      const src = '''
clampPercent(x: int) -> int
  require x in -1000..1000
  ensure result in 0..100
  = if x < 0: 0 else if x > 100: 100 else: x

main():
  print clampPercent(5000)
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having((e) => e.code, 'code', 'E420'),
        ),
      );
    });

    test('rejects empty list literal violating items.isNotEmpty (E420)', () {
      const src = '''
firstOf(items: List<int>) -> int:
  require items.isNotEmpty
  return items[0]

main():
  empty: List<int> = []
  print firstOf([])
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having((e) => e.code, 'code', 'E420'),
        ),
      );
    });

    test('rejects constant return violating ensure with E421', () {
      const src = '''
alwaysBad(x: int) -> int:
  require x >= 0
  ensure result >= 0
  if x == 0:
    return -1
  return x
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having((e) => e.code, 'code', 'E421'),
        ),
      );
    });

    test('rejects expression body constant violating ensure! with E421', () {
      const src = '''
badPercent() -> int
  ensure! result in 0..100
  = 150
''';
      expect(
        () => compile(src),
        throwsA(
          isA<CompilerException>().having((e) => e.code, 'code', 'E421'),
        ),
      );
    });

    test('rejects non-bool contract condition and non-String message', () {
      expect(
        () => compile('f(x: int) -> int:\n  require x + 1\n  return x\n'),
        throwsA(isA<CompilerException>()),
      );
      expect(
        () =>
            compile('f(x: int) -> int:\n  require x > 0 else 42\n  return x\n'),
        throwsA(isA<CompilerException>()),
      );
      expect(
        () => compile('f(x: int) -> int:\n  ensure result + 1\n  return x\n'),
        throwsA(isA<CompilerException>()),
      );
    });
  });

  group('QUDS-178 Function Contracts — Dart Codegen & Dev vs Release Behavior',
      () {
    test(
        'emits ArgumentError for require, assert for ensure, StateError for ensure!',
        () {
      const src = '''
withdraw(amount: double, balance: double) -> double:
  require amount > 0 else "amount must be positive"
  require amount <= balance
  ensure result <= balance
  ensure! result >= 0 else "negative balance"
  return balance - amount
''';
      final compiled = compile(src);
      expect(compiled.dart,
          contains('throw ArgumentError("amount must be positive")'));
      expect(compiled.dart,
          contains('throw ArgumentError("require failed: amount <= balance")'));
      expect(compiled.dart,
          contains('assert((_q3 <= _q2), "ensure failed: result <= balance")'));
      expect(compiled.dart, contains('throw StateError("negative balance")'));
    });

    test(
        'ensure runs in dev/asserts mode and is stripped with zero overhead in release/no-asserts mode, while require & ensure! stay active in BOTH',
        () async {
      const src = '''
class Probe:
  var calls: int = 0
  verify(v: int) -> bool:
    calls += 1
    return v >= 0

brokenDevEnsure(x: int, p: Probe) -> int:
  require x >= 0 else "x must be non-negative"
  ensure p.verify(result) else "dev ensure failed"
  return x - 10

brokenStrictEnsure(x: int) -> int:
  require x >= 0
  ensure! result >= 0 else "strict ensure failed"
  return x - 10

withdraw(amount: double, balance: double) -> double:
  require amount > 0, amount <= balance else "invalid withdrawal"
  ensure result <= balance
  ensure! result >= 0
  return balance - amount

clampPercent(x: int) -> int
  require x in -1000..1000
  ensure result in 0..100
  = if x < 0: 0 else if x > 100: 100 else: x

main():
  p = Probe()
  print "ok:{withdraw(30.0, 100.0)}:{clampPercent(150)}"
  var neg = -3
  try:
    brokenDevEnsure(neg, p)
    print "req:missed"
  catch e:
    print "req:{e}"
  try:
    var small = 2
    r = brokenDevEnsure(small, p)
    print "dev:{r}:probes={p.calls}"
  catch e:
    print "dev:caught:probes={p.calls}"
  try:
    var small2 = 2
    brokenStrictEnsure(small2)
    print "strict:missed"
  catch e:
    print "strict:{e}"
''';

      // 1. Dev / Test mode (--enable-asserts): require, ensure, and ensure! ALL trigger!
      final devRes = await _compileAndRunDart(src, enableAsserts: true);
      expect(devRes.exitCode, 0, reason: devRes.stderr.toString());
      final devLines = devRes.stdout.toString().trim().split('\n');
      expect(devLines[0], 'ok:70.0:100');
      expect(
          devLines[1], contains('Invalid argument(s): x must be non-negative'));
      expect(devLines[2], 'dev:caught:probes=1');
      expect(devLines[3], contains('Bad state: strict ensure failed'));

      // 2. Release mode (no --enable-asserts): ensure is 100% stripped (probes=0!),
      // while require AND ensure! STILL enforce at runtime!
      final relRes = await _compileAndRunDart(src, enableAsserts: false);
      expect(relRes.exitCode, 0, reason: relRes.stderr.toString());
      final relLines = relRes.stdout.toString().trim().split('\n');
      expect(relLines[0], 'ok:70.0:100');
      expect(
          relLines[1], contains('Invalid argument(s): x must be non-negative'));
      expect(relLines[2], 'dev:-8:probes=0');
      expect(relLines[3], contains('Bad state: strict ensure failed'));
    });

    test('supports async functions, void functions, and class methods',
        () async {
      const src = '''
class Counter:
  var count: int = 0

  add(delta: int) -> void:
    require delta > 0
    ensure! count > 0
    count += delta

  fetchScaled(factor: int) async -> Future<int>:
    require factor > 0
    ensure result >= factor
    return factor * 2

main() async:
  c = Counter()
  c.add(5)
  v = await c.fetchScaled(4)
  print "{c.count}:{v}"
''';
      final res = await _compileAndRunDart(src, enableAsserts: true);
      expect(res.exitCode, 0, reason: res.stderr.toString());
      expect(res.stdout.toString().trim(), '5:8');
    });
  });

  group('QUDS-178 Function Contracts — Interpreter & IDE Signature Support',
      () {
    test(
        'interpreter enforces require, ensure, and ensure! on functions & methods',
        () async {
      const src = '''
withdraw(amount: double, balance: double) -> double:
  require amount > 0, amount <= balance else "invalid withdrawal"
  ensure result <= balance
  ensure! result >= 0 else "negative balance"
  return balance - amount

badStrict(x: int) -> int:
  require x >= 0
  ensure! result >= 0 else "strict fail"
  return x - 10

class Wallet:
  var balance: double = 100.0
  spend(amount: double) -> double:
    require amount > 0 else "must spend > 0"
    ensure! result >= 0
    balance -= amount
    return balance

print withdraw(25.0, 100.0)
try:
  withdraw(-1.0, 100.0)
catch e:
  print "caught_req:{e}"
try:
  badStrict(2)
catch e:
  print "caught_strict:{e}"
w = Wallet()
print w.spend(40.0)
''';
      final session = QudsSession();
      final res = await session.run(src);
      expect(res.succeeded, isTrue, reason: res.error?.toString());
      expect(res.printedLines[0], '75.0');
      expect(res.printedLines[1], contains('invalid withdrawal'));
      expect(res.printedLines[2], contains('strict fail'));
      expect(res.printedLines[3], '60.0');
    });

    test('IDE completion signature surfaces require and ensure! contracts', () {
      const src = '''
withdraw(amount: double, balance: double) -> double:
  require amount > 0, amount <= balance
  ensure! result >= 0
  return balance - amount

main():
  withd
''';
      final items = completeAt(
        source: src,
        line: 6,
        character: 7,
        compileSource: (s) {
          try {
            return compile(s);
          } catch (_) {
            return null;
          }
        },
      );
      final hit =
          items.where((item) => item['label'] == 'withdraw').firstOrNull;
      expect(hit, isNotNull);
      final detail = '${hit!['detail']}';
      expect(detail, contains('require amount > 0, amount <= balance'));
      expect(detail, contains('ensure! result >= 0'));
    });
  });
}
