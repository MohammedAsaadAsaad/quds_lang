import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'unconstrained foreign generic values, polymorphic callbacks, and foreign record types analyze and run identically on VM and JS',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-poly-cb-');
    addTearDown(() => root.deleteSync(recursive: true));

    final apiSrc = File('test/fixtures/function_values/api.dart').absolute;
    final apiCopy = File('${root.path}/api.dart')
      ..writeAsStringSync(apiSrc.readAsStringSync());

    const qudsSrc = '''
use "api.dart" as native

qudsId<T>(x: T) -> T = x
qudsNum<T: num>(x: T) -> T = x

runPoly(f: <T>(T) -> T) -> String = "{f(10)}:{f("ok")}:{f<bool>(true)}"

runBounded(f: <T: num>(T) -> T) -> num = f(3) + f(1.5)

main():
  # 1. Unconstrained foreign generic function values + explicit & inferred calls
  saved = native.identity
  a = saved(42)
  b = saved("hi")
  c = saved<bool>(false)
  mono: (int) -> int = saved
  explicitMono = saved<int>

  # 2. Unconstrained bounded foreign generic function value
  boundedFn = native.bounded
  n1 = boundedFn(4)
  n2 = boundedFn(2.5)

  # 3. Polymorphic Quds callbacks receiving both Quds and Dart generic functions
  p1 = runPoly(qudsId)
  p2 = runPoly(native.identity)
  p3 = runPoly(saved)
  b1 = runBounded(qudsNum)
  b2 = runBounded(native.bounded)

  # 4. Foreign Dart polymorphic callbacks (T Function<T>(T))
  dp1 = native.invokePoly(qudsId)
  dp2 = native.invokePoly(native.identity)
  db1 = native.invokeBoundedPoly(qudsNum)

  # 5. Nullable polymorphic function type
  opt: (<T>(T) -> T)? = null

  # 6. Foreign Dart record types (positional & named)
  pair = native.makePair(7, "rec")
  named = native.makeNamedRecord(9, "tag")

  print "unconstrained:{a}:{b}:{c}:{mono(7)}:{explicitMono(8)}"
  print "bounded:{n1}:{n2}"
  print "poly:{p1}|{p2}|{p3}|{b1}|{b2}"
  print "dartPoly:{dp1}|{dp2}|{db1}|{opt == null}"
  print "record:{pair.\$1}:{pair.\$2}:{named.x}:{named.tag}"
''';

    final mainQuds = File('${root.path}/main.quds')..writeAsStringSync(qudsSrc);
    final compiled = compile(qudsSrc, file: mainQuds.path);
    final mainDart = File('${root.path}/main.dart')
      ..writeAsStringSync(compiled.dart);
    writeSdkBundles(root.path, compiled);

    final analysis = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', mainDart.path, apiCopy.path],
    );
    expect(analysis.exitCode, 0,
        reason: '${analysis.stdout}${analysis.stderr}');

    const expected = 'unconstrained:42:hi:false:7:8\n'
        'bounded:4:2.5\n'
        'poly:10:ok:true|10:ok:true|10:ok:true|4.5|4.5\n'
        'dartPoly:5:poly|5:poly|6.5|true\n'
        'record:7:rec:9:tag\n';

    final vm = await Process.run(Platform.resolvedExecutable, [mainDart.path]);
    expect(vm.exitCode, 0, reason: '${vm.stdout}${vm.stderr}');
    expect('${vm.stdout}'.replaceAll('\r\n', '\n'), expected);

    final js = '${root.path}/main.js';
    final build = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', mainDart.path, '-o', js],
    );
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
    final node = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', js],
    );
    expect(node.exitCode, 0, reason: '${node.stdout}${node.stderr}');
    expect('${node.stdout}'.replaceAll('\r\n', '\n'), expected);
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('polymorphic generic function negative diagnostics', () {
    void reject(String label, String body, String code) {
      test(label, () {
        final src = 'use fixtures/function_values/api.dart as native\n$body';
        expect(
          () => compile(src, file: 'test/poly_neg.quds'),
          throwsA(isA<CompilerException>().having((e) => e.code, 'code', code)),
        );
      });
    }

    reject(
      'violating bound on unconstrained foreign generic value rejects with E300',
      'main():\n  f = native.bounded\n  print f("nope")\n',
      'E300',
    );
    reject(
      'explicit type argument violating bound on stored polymorphic value rejects with E300',
      'main():\n  f = native.bounded\n  g = f<String>\n  print g\n',
      'E300',
    );
    reject(
      'passing monomorphic function to polymorphic callback rejects with E500',
      'runPoly(f: <T>(T) -> T) -> int = f(1)\n'
          'mono(x: int) -> int = x\n'
          'main():\n  print runPoly(mono)\n',
      'E500',
    );
    reject(
      'mismatched type bound on polymorphic callback rejects with E300',
      'runPoly(f: <T>(T) -> T) -> int = f(1)\n'
          'main():\n  print runPoly(native.bounded)\n',
      'E300',
    );
    reject(
      'calling nullable polymorphic function without null check rejects with E308',
      'main():\n  opt: (<T>(T) -> T)? = null\n  print opt(1)\n',
      'E308',
    );
  });
}
