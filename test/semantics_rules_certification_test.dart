import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'semantics rules certification program compiles, passes strict Dart analyze, and runs identically on VM and JS',
      () async {
    final input = File('test/semantics_rules_certification.quds').absolute;
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path);
    expect(result.dart, compile(source, file: input.path).dart);

    final root = Directory.systemTemp.createTempSync('quds-sem-cert-');
    addTearDown(() => root.deleteSync(recursive: true));
    final output = File('${root.path}/main.dart')
      ..writeAsStringSync(result.dart);
    writeSdkBundles(root.path, result);

    final analysis = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', output.path],
    );
    expect(analysis.exitCode, 0,
        reason: '${analysis.stdout}${analysis.stderr}');

    const expected = '052_088_089:2,1:9,ok:H:B:m:7\n'
        '054_055:true:12:3\n'
        '056_057_058:E5:ok:handled\n'
        '080_081_115:0,1,20,30:T-D\n'
        '082:42:null:7:true:hi\n'
        '083:omitted|val:null|val:5\n'
        '086_111:3+30:2+9:arg,def,a1,a2\n'
        '087:10\n'
        '091_093:99:10:3\n'
        '095_096_104:Ada#4:77:88:5.5\n'
        '107_110_112:37:12\n';

    final vm = await Process.run(Platform.resolvedExecutable, [output.path]);
    expect(vm.exitCode, 0, reason: '${vm.stdout}${vm.stderr}');
    expect('${vm.stdout}'.replaceAll('\r\n', '\n'), expected);

    final js = '${root.path}/main.js';
    final build = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', output.path, '-o', js],
    );
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
    final run = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', js],
    );
    expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
    expect('${run.stdout}'.replaceAll('\r\n', '\n'), expected);
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('negative diagnostics for certified semantics rules', () {
    void expectRejected(String rule, String source, {String? code}) {
      test('$rule rejects invalid program', () {
        final matcher = isA<CompilerException>().having(
          (e) => e.span.file,
          'file',
          '$rule.quds',
        );
        expect(
          () => compile(source, file: '$rule.quds'),
          throwsA(
            code == null
                ? matcher
                : matcher.having((e) => e.code, 'code', code),
          ),
        );
      });
    }

    // QUDS-052: refutable literal pattern cannot be destructured directly
    expectRejected(
      'QUDS-052',
      'main():\n  (1, b) = (1, 2)\n  print b\n',
    );
    // QUDS-054: non-const constructor called in const binding
    expectRejected(
      'QUDS-054',
      'class P:\n  x: int required\n  init(this.x)\nmain():\n  const p = P(1)\n  print p\n',
    );
    // QUDS-055: direct instantiation of singleton class rejected
    expectRejected(
      'QUDS-055',
      'singleton class S:\n  x: int = 1\nmain():\n  print S()\n',
    );
    // QUDS-056: mixin applied to class violating `on` superclass
    expectRejected(
      'QUDS-056',
      'class A:\n  x: int = 1\nmixin M on A:\n  m() -> int = 1\nclass B with M:\n  y: int = 2\nmain():\n  print B()\n',
    );
    // QUDS-057: extending a final class is rejected
    expectRejected(
      'QUDS-057',
      'final class Locked:\n  x: int = 1\nclass Sub extends Locked:\n  y: int = 2\nmain():\n  print Sub()\n',
    );
    // QUDS-058: calling undefined method on static non-dynamic proxy rejected
    expectRejected(
      'QUDS-058',
      'class P:\n  noSuchMethod(inv: Invocation) -> dynamic:\n    return 1\nmain():\n  p = P()\n  print p.nope()\n',
    );
    // QUDS-061: missing required annotation argument rejected with E500
    expectRejected(
      'QUDS-061',
      'annotation Need(caption: String):\n@Need()\nclass C:\n  x: int = 1\nmain():\n  print C()\n',
      code: 'E500',
    );
    // QUDS-080: non-bool condition in collection if rejected
    expectRejected(
      'QUDS-080',
      'main():\n  xs = [if 1: 2]\n  print xs\n',
    );
    // QUDS-081: unknown named argument rejected
    expectRejected(
      'QUDS-081',
      'f(a: int) -> int = a\nmain():\n  print f(bogus: 1)\n',
    );
    // QUDS-082: invalid explicit conversion rejected
    expectRejected(
      'QUDS-082',
      'class Box:\n  x: int = 1\nmain():\n  print Box() to int\n',
    );
    // QUDS-083: passing bare int where Optional<int> is required rejected
    expectRejected(
      'QUDS-083',
      'f(v: Optional<int> = missing) -> int = 0\nmain():\n  print f(42)\n',
    );
    // QUDS-086: default referring to later parameter rejected
    expectRejected(
      'QUDS-086',
      'f(a: int = b, b: int = 1) -> int = a + b\nmain():\n  print f()\n',
    );
    // QUDS-087: spreading wrong element type into typed variadic rejected
    expectRejected(
      'QUDS-087',
      'sum(...nums: int) -> int = nums.length\nmain():\n  print sum(...["bad"])\n',
    );
    // QUDS-088: list pattern destructuring on non-list rejected
    expectRejected(
      'QUDS-088',
      'main():\n  [a, b] = 123\n  print a\n',
    );
    // QUDS-089: record destructuring referencing nonexistent named field rejected
    expectRejected(
      'QUDS-089',
      'main():\n  (a, nope: b) = (1, ok: 2)\n  print b\n',
    );
    // QUDS-091: capture(...) referencing undefined name rejected
    expectRejected(
      'QUDS-091',
      'main():\n  f = capture(ghost) -> 1\n  print f()\n',
    );
    // QUDS-093: mutating readonly list alias rejected with E307
    expectRejected(
      'QUDS-093',
      'main():\n  xs: readonly List<int> = [1, 2]\n  xs.add(3)\n',
      code: 'E307',
    );
    // QUDS-095: argument satisfying only one half of intersection A & B rejected
    expectRejected(
      'QUDS-095',
      'interface A:\n  a: int\ninterface B:\n  b: int\nclass OnlyA implements A:\n  a: int = 1\nuseBoth(v: A & B) -> int = v.a\nmain():\n  print useBoth(OnlyA())\n',
    );
    // QUDS-096: wraps extension type is distinct from underlying raw int
    expectRejected(
      'QUDS-096',
      'type Meters wraps int:\n  require value >= 0\nneedM(m: Meters) -> int = 1\nmain():\n  print needM(5)\n',
    );
    // QUDS-104: bounded generic extension called on incompatible element type rejected
    expectRejected(
      'QUDS-104',
      'extend<T: num> List<T>:\n  firstNum() -> T = this[0]\nmain():\n  print ["a"].firstNum()\n',
    );
    // QUDS-107: ambiguous overloaded partial application rejected
    expectRejected(
      'QUDS-107',
      'f(a: int) -> int = a\nf(a: String) -> String = a\nmain():\n  g = f(_)\n  print g\n',
    );
    // QUDS-110: non-bool require contract condition rejected
    expectRejected(
      'QUDS-110',
      'f(n: int) -> int:\n  require n\n  return n\nmain():\n  print f(1)\n',
    );
    // QUDS-111: evaluating void expression inside argument position rejected
    expectRejected(
      'QUDS-111',
      'noop() -> void:\n  return\ntake(x: int) -> int = x\nmain():\n  print take(noop())\n',
    );
    // QUDS-112: duplicate imports introducing ambiguous name rejected with E204
    test('QUDS-112 rejects ambiguous duplicate import name with E204', () {
      final dir = Directory.systemTemp.createTempSync('quds-ambig-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/a.quds').writeAsStringSync('clash() -> int = 1\n');
      File('${dir.path}/b.quds').writeAsStringSync('clash() -> int = 2\n');
      final appPath = '${dir.path}/QUDS-112.quds';
      const src = 'use "a.quds"\nuse "b.quds"\nmain():\n  print clash()\n';
      File(appPath).writeAsStringSync(src);
      expect(
        () => compile(src, file: appPath),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E204')
            .having((e) => Uri.file(e.span.file).toFilePath(), 'file',
                Uri.file('${dir.path}/b.quds').toFilePath())),
      );
    });
    // QUDS-115: bare function name statement rejected with E110
    expectRejected(
      'QUDS-115',
      'ping() -> void:\n  return\nmain():\n  ping\n',
      code: 'E110',
    );
  });
}
