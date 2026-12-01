import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'advanced rules certification program compiles, passes strict Dart analyze, and runs identically on VM and JS',
      () async {
    final input = File('test/advanced_rules_certification.quds').absolute;
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path);
    expect(result.dart, compile(source, file: input.path).dart);

    final root = Directory.systemTemp.createTempSync('quds-adv-cert-');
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

    const expected = '036_042:6,8:0:2\n'
        '037:1,2,10\n'
        '038:10:20:ok\n'
        '041:quds\n'
        '046:21\n'
        '047:local:443:null\n'
        '050_051:true:Omar,dev:Ali,null\n'
        '097_098:12:12\n'
        '103:9\n'
        '105:15\n'
        '108_109:ok:7|err:non-positive\n';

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

  group('negative diagnostics for certified advanced rules', () {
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

    // QUDS-036: operator == must return bool
    expectRejected(
      'QUDS-036',
      'class Bad:\n  operator ==(other: Object) -> int = 1\nmain():\n  print Bad()\n',
    );
    // QUDS-037: yield outside generator
    expectRejected(
      'QUDS-037',
      'f() -> int:\n  yield 1\n  return 0\nmain():\n  print f()\n',
    );
    // QUDS-038: record destructuring arity mismatch
    expectRejected(
      'QUDS-038',
      'main():\n  (a, b, c) = (1, 2)\n  print a\n',
    );
    // QUDS-041: reassigning immutable late binding
    expectRejected(
      'QUDS-041',
      'main():\n  late x: int\n  x = 1\n  x = 2\n',
    );
    // QUDS-042: non-const static const initializer
    expectRejected(
      'QUDS-042',
      'mk() -> int = 1\nclass C:\n  static const v: int = mk()\nmain():\n  print C.v\n',
    );
    // QUDS-046: invoking non-callable class instance
    expectRejected(
      'QUDS-046',
      'class Plain:\n  x: int = 1\nmain():\n  p = Plain()\n  print p(1)\n',
    );
    // QUDS-047: with on nullable receiver without with?
    expectRejected(
      'QUDS-047',
      'class B:\n  x: int = 1\nmain():\n  b: B? = null\n  c = with b:\n    x: 2\n  print c\n',
      code: 'E308',
    );
    // QUDS-050: mutable var field rejected inside value class
    expectRejected(
      'QUDS-050',
      'value class BadVal:\n  var x: int = 1\nmain():\n  print BadVal()\n',
    );
    // QUDS-051: unknown copyWith field rejected
    expectRejected(
      'QUDS-051',
      'value class P:\n  x: int = 1\nmain():\n  print P().copyWith(nope: 2)\n',
    );
    // QUDS-097 / QUDS-098: non-exhaustive match expression on sealed type
    expectRejected(
      'QUDS-097',
      'sealed type S:\n  A()\n  B()\nf(s: S) -> int = match s:\n  A(): 1\nmain():\n  print f(A())\n',
    );
    expectRejected(
      'QUDS-098',
      'sealed type E:\n  One()\n  Two()\nf(e: E) -> int = match e:\n  One(): 1\nmain():\n  print f(One())\n',
    );
    // QUDS-103: constant violating wrapped type require invariant rejected with E401
    expectRejected(
      'QUDS-103',
      'type Pos wraps int:\n  require value > 0\nmain():\n  const bad = Pos(0)\n  print bad\n',
      code: 'E401',
    );
    // QUDS-105: pipeline target type mismatch
    expectRejected(
      'QUDS-105',
      'len(s: String) -> int = s.length\nmain():\n  print 42 |> len\n',
    );
    // QUDS-108: incompatible Result arm type
    expectRejected(
      'QUDS-108',
      'f() -> Result<int, String> = Ok("bad")\nmain():\n  print f()\n',
    );
    // QUDS-109: ? propagation outside Result-returning function is E600
    expectRejected(
      'QUDS-109',
      'ok() -> Result<int, String> = Ok(1)\nf() -> int:\n  x = ok()?\n  return x\nmain():\n  print f()\n',
      code: 'E600',
    );
  });
}
