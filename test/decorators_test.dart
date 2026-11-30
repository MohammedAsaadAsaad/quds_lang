import 'dart:io';

import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

Future<QudsRunResult> _runBothModes(String source,
    {bool expectSuccess = true}) async {
  final astSession = QudsSession(
    policy: QudsExecutionPolicy.scientific(),
  );
  final vmSession = QudsSession(
    policy: QudsExecutionPolicy.scientific(),
  );
  final astRes = await astSession.run(source, preferBytecode: false);
  final vmRes = await vmSession.run(source, preferBytecode: true);

  if (expectSuccess) {
    expect(astRes.succeeded, isTrue, reason: 'AST error: ${astRes.error}');
    expect(vmRes.succeeded, isTrue, reason: 'VM error: ${vmRes.error}');
    expect(vmRes.printedLines, astRes.printedLines,
        reason: 'Universal VM stdout diverged from AST evaluator');
  } else {
    expect(astRes.succeeded, isFalse, reason: 'Expected AST failure');
    expect(vmRes.succeeded, isFalse, reason: 'Expected VM failure');
  }
  return astRes;
}

void main() {
  group('QUDS-116 Phase 1: Function & Method Decorators', () {
    test('bare and parameterized decorators with fn.name and variadic args',
        () async {
      final res = await _runBothModes('''
decorator doubleResult(fn: Function):
  wrapper(...args: Object?):
    return fn(...args) * 2
  return wrapper

decorator scale(factor: int):
  apply(fn: Function):
    wrapper(...args: Object?):
      print("calling {fn.name}")
      return fn(...args) * factor
    return wrapper
  return apply

@doubleResult
add(a: int, b: int) -> int:
  return a + b

@scale(10)
triple(x: int) -> int:
  return x * 3

print(add(3, 4))
print(triple(2))
''');
      expect(res.printedLines, ['14', 'calling triple', '60']);
    });

    test(
        'stacked decorators wrap bottom-to-top and evaluate args top-to-bottom',
        () async {
      final res = await _runBothModes('''
decorator tag(tagName: String):
  print("eval {tagName}")
  apply(fn: Function):
    wrapper(x: int):
      print("enter {tagName}")
      out = fn(x)
      print("exit {tagName}")
      return out
    return wrapper
  return apply

@tag("outer")
@tag("inner")
work(v: int) -> int:
  print("body {v}")
  return v + 1

print("result={work(5)}")
''');
      expect(res.printedLines, [
        'eval outer',
        'eval inner',
        'enter outer',
        'enter inner',
        'body 5',
        'exit inner',
        'exit outer',
        'result=6',
      ]);
    });

    test('contextual decorator keyword does not break variable named decorator',
        () async {
      final res = await _runBothModes('''
var decorator = 42
decorator += 8
print(decorator)
''');
      expect(res.printedLines, ['50']);
    });

    test(
        'instance and static method decorators preserve this and per-instance state',
        () async {
      final res = await _runBothModes('''
use quds:decorators as dec

var computeRuns = 0

decorator shout(fn: Function):
  wrapper(...args: Object?):
    return "{fn(...args)}!"
  return wrapper

class Calc:
  var factor: int = 2

  @dec.memo
  compute(n: int) -> int:
    computeRuns += 1
    return n * this.factor

  @shout
  static greet(name: String) -> String:
    return "Hello {name}"

c1 = Calc(factor: 3)
c2 = Calc(factor: 10)
print(c1.compute(5))
print(c1.compute(5))
print(c2.compute(5))
print(c2.compute(5))
print("runs={computeRuns}")
print(Calc.greet("Quds"))
''');
      expect(
          res.printedLines, ['15', '15', '50', '50', 'runs=2', 'Hello Quds!']);
    });

    test(
        'compile-time annotations coexist and non-decorator @plainFn fails R210',
        () async {
      final ok = await _runBothModes('''
annotation Tag(label: String)

@Tag(label: "safe")
@deprecated
ping() -> String:
  return "pong"

print(ping())
''');
      expect(ok.printedLines, ['pong']);

      final bad = await _runBothModes('''
notADecorator(fn: Function) -> Function:
  return fn

@notADecorator
hello() -> int:
  return 1
''', expectSuccess: false);
      expect('${bad.error}', contains('R210'));
    });
  });

  group('QUDS-116 Standard Library: quds:decorators', () {
    test(
        '@dec.memo, @dec.cache, @dec.once, @dec.retry, @dec.timed, @dec.logCall, @dec.deprecatedCall',
        () async {
      final res = await _runBothModes('''
use quds:decorators as dec

var fibCalls = 0
@dec.memo
fib(n: int) -> int:
  fibCalls += 1
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

print("fib10={fib(10)} calls={fibCalls}")

var initCount = 0
@dec.once
loadConfig() -> String:
  initCount += 1
  return "cfg-{initCount}"

print("{loadConfig()},{loadConfig()}")

var attempts = 0
@dec.retry(3)
flaky() -> String:
  attempts += 1
  if attempts < 3:
    throw "transient"
  return "ok-on-{attempts}"

print(flaky())

@dec.logCall("DBG")
square(x: int) -> int:
  return x * x

square(4)

@dec.deprecatedCall("use square")
oldSq(x: int) -> int:
  return x * x

print("{oldSq(3)},{oldSq(4)}")
''');
      expect(res.printedLines, [
        'fib10=55 calls=11',
        'cfg-1,cfg-1',
        'ok-on-3',
        'DBG -> square(4)',
        'DBG <- square => 16',
        '[deprecated] `oldSq` is deprecated: use square',
        '9,16',
      ]);
    });

    test('@dec.throttle suppresses rapid repeated calls', () async {
      final res = await _runBothModes('''
use quds:decorators as dec

var hits = 0
@dec.throttle(500)
fire(v: int) -> int:
  hits += 1
  return v * 10

a = fire(1)
b = fire(2)
print("a={a} b={b} hits={hits}")
''');
      expect(res.printedLines, ['a=10 b=10 hits=1']);
    });
  });

  group('QUDS-116 Phase 2: Class & Field/Property Decorators', () {
    test('@dec.singleton guarantees single reused instance', () async {
      final res = await _runBothModes('''
use quds:decorators as dec

@dec.singleton
class AppConfig:
  var theme: String = "dark"

a = AppConfig()
b = AppConfig()
a.theme = "light"
print("{b.theme} same={identical(a, b)}")
''');
      expect(res.printedLines, ['light same=true']);
    });

    test(
        '@dec.clamp, @dec.trimmed, @dec.nonEmpty, @dec.range, @dec.observable & inheritance',
        () async {
      final res = await _runBothModes('''
use quds:decorators as dec

var changes = []

class Hero:
  @dec.trimmed
  @dec.nonEmpty
  var name: String = "  Salah  "

  @dec.clamp(0, 100)
  @dec.observable((oldVal, newVal) -> changes.add("{oldVal}->{newVal}"))
  var hp: int = 150

  @dec.range(1, 10)
  var level: int = 1

  takeDamage(amount: int):
    hp = hp - amount

class Boss extends Hero:
  var title: String = "Dragon"

h = Hero()
print("init={h.name}:{h.hp}")
h.hp = 40
h.takeDamage(999)
print("after={h.hp} changes={changes}")

b = Boss(name: "  Boss  ", hp: 250, level: 5)
print("boss={b.name}:{b.hp}:{b.level}")

var caughtEmpty = false
try:
  h.name = "   "
catch e:
  caughtEmpty = true

var caughtRange = false
try:
  h.level = 99
catch e:
  caughtRange = true

print("caughtEmpty={caughtEmpty} caughtRange={caughtRange}")
''');
      expect(res.printedLines, [
        'init=Salah:100',
        'after=0 changes=[100->40, 40->0]',
        'boss=Boss:100:5',
        'caughtEmpty=true caughtRange=true',
      ]);
    });

    test('custom field descriptor with get/set/onChange hooks', () async {
      final res = await _runBothModes('''
decorator shoutField():
  return map:
    "set": (next) -> next.trim()
    "get": (cur) -> cur.toUpperCase()
    "onChange": (o, n) -> print("changed {o} -> {n}")

class Banner:
  @shoutField()
  var text: String = "  hello  "

b = Banner()
print(b.text)
b.text = "  quds  "
print(b.text)
''');
      expect(res.printedLines, ['HELLO', 'changed hello -> quds', 'QUDS']);
    });
  });

  group('QUDS-116 Compiler & Dart Lowering Parity + Editor Engine', () {
    test(
        'compiles decorated functions, methods, and fields to Dart and matches stdout',
        () async {
      const source = '''
decorator doubleInt(fn: (int) -> int) -> (int) -> int:
  return (x: int) -> fn(x) * 2

decorator offsetInt(delta: int) -> ((int) -> int) -> (int) -> int:
  return (fn: (int) -> int) -> (x: int) -> fn(x) + delta

decorator clampInt(lo: int, hi: int) -> (int) -> int:
  return (v: int) -> if v < lo: lo else if v > hi: hi else: v

@offsetInt(3)
@doubleInt
addOne(x: int) -> int:
  return x + 1

class Meter:
  @clampInt(0, 100)
  var value: int = 120

  @doubleInt
  scale(x: int) -> int:
    return x + this.value

main():
  print(addOne(5))
  m = Meter()
  print(m.value)
  m.value = -25
  print(m.value)
  m.value = 10
  print(m.scale(2))
''';
      final compiled = compile(source);
      expect(compiled.dart, contains('offsetInt(3)(doubleInt(_\$raw_'));
      expect(compiled.dart, contains('set value(int _\$v)'));
      expect(compiled.dart,
          contains('_\$wrapped_scale = doubleInt(_\$raw_scale);'));

      final dir = Directory.systemTemp.createTempSync('quds_dec_parity_');
      try {
        for (final b in compiled.bundles) {
          File('${dir.path}/${b.fileName}').writeAsStringSync(b.source);
        }
        final dartFile = File('${dir.path}/main.dart')
          ..writeAsStringSync(compiled.dart);
        final proc = await Process.run('dart', ['run', dartFile.path]);
        expect(proc.exitCode, 0, reason: 'dart run stderr: ${proc.stderr}');
        final dartLines = (proc.stdout as String)
            .trim()
            .split('\n')
            .map((l) => l.trim())
            .toList();
        expect(dartLines, ['15', '100', '0', '24']);
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test('compiler rejects non-decorator plain function with E210', () {
      const badSource = '''
plainFn(x: int) -> int:
  return x

@plainFn
target(x: int) -> int:
  return x
''';
      expect(
        () => compile(badSource),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E210')),
      );
    });

    test(
        'editor engine highlights decorator keyword & dotted @decorators and completes @',
        () {
      final engine = QudsEditorEngine();
      const src = '''
use quds:decorators as dec
decorator log(fn: Function):
  return fn

@dec.memo
@web.get("/api/test")
f() -> int:
  return 1
''';
      final spans = engine.highlight(src);
      expect(
        spans.any((s) =>
            s.text == 'decorator' &&
            s.category == QudsTokenCategory.declarationKeyword),
        isTrue,
      );
      expect(
        spans.any((s) =>
            s.text == '@dec.memo' &&
            s.category == QudsTokenCategory.annotation),
        isTrue,
      );
      expect(
        spans.any((s) =>
            s.text == '@web.get' && s.category == QudsTokenCategory.annotation),
        isTrue,
      );

      final atCompletions = engine.completeAt('@dec.', 5);
      expect(atCompletions.any((c) => c.label == 'dec.memo'), isTrue);
      expect(atCompletions.any((c) => c.label == 'dec.clamp'), isTrue);
      expect(atCompletions.any((c) => c.label == 'dec.singleton'), isTrue);
    });
  });
}
