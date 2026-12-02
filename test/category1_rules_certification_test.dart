import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'QUDS-008/022/026/085 classes, parameter forms, constructors, and static overloading execute identically on VM and JS',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-cat1-cert-');
    addTearDown(() => root.deleteSync(recursive: true));

    const src = '''
# QUDS-008: Classes with fields, defaults, required fields, generated constructors, subclass forwarding
class BaseItem:
  id: int required
  tag: String = "base"

class DetailedItem extends BaseItem:
  weight: int = 10

# QUDS-026: Explicit init, named init, factory init, const init, super(...), redirecting this(...)
class Point:
  x: int
  y: int
  const init(this.x, this.y)
  const init origin() this(0, 0)
  factory init fromSum(total: int) -> Point = Point(total ~/ 2, total - total ~/ 2)

class LabeledPoint extends Point:
  caption: String
  const init(x: int, y: int, this.caption) super(x, y)

# QUDS-022: Positional, required named, optional named, bracketed optional positional
formatRow(first: int, [second: int = 2, third: int = 3]) -> String = "{first}-{second}-{third}"
namedRow(head: int, tag: String required, scale: int = 5) -> String = "{tag}:{head * scale}"

# QUDS-085: Deterministic compile-time static overloading (top-level & class methods)
describe(v: int) -> String = "int:{v}"
describe(v: String) -> String = "str:{v}"
describe(a: int, b: int) -> String = "pair:{a + b}"

class Formatter:
  fmt(v: int) -> String = "c-int:{v}"
  fmt(v: String) -> String = "c-str:{v}"

class SubFormatter extends Formatter:
  fmt(v: int) -> String = "sub-int:{v}"

main():
  d = DetailedItem(id: 7, weight: 25)
  const p0 = Point.origin()
  p1 = Point.fromSum(9)
  lp = LabeledPoint(3, 4, "P")

  r1 = formatRow(1)
  r2 = formatRow(1, 9)
  r3 = formatRow(1, 9, 8)
  n1 = namedRow(4, tag: "A")
  n2 = namedRow(4, tag: "B", scale: 3)

  f: Formatter = SubFormatter()
  print "cls:{d.id}:{d.tag}:{d.weight}"
  print "ctor:{p0.x},{p0.y}|{p1.x},{p1.y}|{lp.x},{lp.y},{lp.caption}"
  print "params:{r1}|{r2}|{r3}|{n1}|{n2}"
  print "ovl:{describe(5)}|{describe("hi")}|{describe(2, 3)}|{f.fmt(6)}|{f.fmt("ok")}"
''';

    final qudsFile = File('${root.path}/main.quds')..writeAsStringSync(src);
    final compiled = compile(src, file: qudsFile.path);
    expect(compiled.dart, compile(src, file: qudsFile.path).dart);
    final dartFile = File('${root.path}/main.dart')
      ..writeAsStringSync(compiled.dart);
    writeSdkBundles(root.path, compiled);

    final analysis = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', dartFile.path],
    );
    expect(analysis.exitCode, 0,
        reason: '${analysis.stdout}${analysis.stderr}');

    const expected = 'cls:7:base:25\n'
        'ctor:0,0|4,5|3,4,P\n'
        'params:1-2-3|1-9-3|1-9-8|A:20|B:12\n'
        'ovl:int:5|str:hi|pair:5|sub-int:6|c-str:ok\n';

    final vm = await Process.run(Platform.resolvedExecutable, [dartFile.path]);
    expect(vm.exitCode, 0, reason: '${vm.stdout}${vm.stderr}');
    expect('${vm.stdout}'.replaceAll('\r\n', '\n'), expected);

    final js = '${root.path}/main.js';
    final build = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', dartFile.path, '-o', js],
    );
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
    final node = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', js],
    );
    expect(node.exitCode, 0, reason: '${node.stdout}${node.stderr}');
    expect('${node.stdout}'.replaceAll('\r\n', '\n'), expected);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-074 deterministic formatter honors quds.yaml project config and CLI overrides',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-fmt-cert-');
    addTearDown(() => root.deleteSync(recursive: true));

    // Project config with 4-space indentation and single_line_if: false
    File('${root.path}/quds.yaml').writeAsStringSync('''
language: 1.2
format:
  indent: 4
  line_length: 60
  single_line_if: false
''');

    final unformatted = '''
# Keep comment
add(a:int,b:int)->int:
  if a>0:
    return a+b
  return 0
''';
    final target = File('${root.path}/app.quds')
      ..writeAsStringSync(unformatted);

    // 1. Check mode detects unformatted file (exit != 0)
    final checkBefore = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/quds.dart', 'format', '--check', target.path],
    );
    expect(checkBefore.exitCode, isNot(0));

    // 2. Format using quds.yaml project config
    final fmtRun = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/quds.dart', 'format', target.path],
    );
    expect(fmtRun.exitCode, 0, reason: '${fmtRun.stdout}${fmtRun.stderr}');
    final afterFirst = target.readAsStringSync();
    expect(afterFirst, contains('    if a > 0:\n        return a + b'));
    expect(afterFirst, contains('# Keep comment'));

    // 3. Idempotent on second run and --check returns 0
    final checkAfter = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/quds.dart', 'format', '--check', target.path],
    );
    expect(checkAfter.exitCode, 0,
        reason: '${checkAfter.stdout}${checkAfter.stderr}');
    expect(
      formatQuds(afterFirst, indent: 4, width: 60, singleLineIf: false),
      afterFirst,
    );

    // 4. Explicit CLI --indent overrides quds.yaml
    final cliOverride = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/quds.dart', 'format', '--indent=2', '--stdout', target.path],
    );
    expect(cliOverride.exitCode, 0,
        reason: '${cliOverride.stdout}${cliOverride.stderr}');
    expect(
        '${cliOverride.stdout}', contains('\n  if a > 0:\n    return a + b'));

    // 5. Negative: invalid syntax fails formatting with non-zero exit
    final badFile = File('${root.path}/bad.quds')
      ..writeAsStringSync('main(:\n  print 1\n');
    final badRun = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/quds.dart', 'format', badFile.path],
    );
    expect(badRun.exitCode, isNot(0));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-064 quds test executes test/group/expect sync and async cases and reports failures',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-test-cert-');
    addTearDown(() => root.deleteSync(recursive: true));

    final okFile = File('${root.path}/pass_test.quds')..writeAsStringSync('''
group "math checks":
  test "sync expect":
    expect(2 + 3, 5)
  test "async expect" async:
    v = await Future<int>.value(9)
    expect(v, 9)
''');
    final okRun = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/quds.dart', 'test', okFile.path],
    );
    expect(okRun.exitCode, 0, reason: '${okRun.stdout}${okRun.stderr}');
    expect('${okRun.stdout}', contains('ok sync expect'));
    expect('${okRun.stdout}', contains('ok async expect'));

    final failFile = File('${root.path}/fail_test.quds')..writeAsStringSync('''
test "expected mismatch":
  expect(1 + 1, 99)
''');
    final failRun = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/quds.dart', 'test', failFile.path],
    );
    expect(failRun.exitCode, isNot(0));
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('Category 1 negative diagnostics (QUDS-008/022/026/085)', () {
    void reject(String label, String src, String code) {
      test(label, () {
        expect(
          () => compile(src, file: 'cat1_neg.quds'),
          throwsA(isA<CompilerException>().having((e) => e.code, 'code', code)),
        );
      });
    }

    reject(
      'QUDS-008 missing required field rejects with E500',
      'class User:\n  name: String required\nmain():\n  print User()\n',
      'E500',
    );
    reject(
      'QUDS-022 positional argument after named rejects',
      'f(a: int, b: int = 1) -> int = a + b\nmain():\n  print f(b: 2, 1)\n',
      'E500',
    );
    reject(
      'QUDS-026 non-const constructor called in const context rejects',
      'class A:\n  x: int\n  init(this.x):\n    print x\nmain():\n  const a = A(1)\n  print a\n',
      'E401',
    );
    reject(
      'QUDS-085 ambiguous overload call rejects with E310',
      'pick(x: num) -> int = 1\npick(x: Object) -> int = 2\nmain():\n  print pick(3)\n',
      'E310',
    );
    reject(
      'QUDS-085 unselected overload tear-off rejects with E311',
      'pick(x: int) -> int = x\npick(x: String) -> int = x.length\nmain():\n  f = pick\n  print f\n',
      'E311',
    );
  });
}
