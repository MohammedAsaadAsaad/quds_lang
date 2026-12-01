import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'OOP, async, and expression certification program compiles, passes strict Dart analyze, and runs identically on VM and JS',
      () async {
    final input = File('test/oop_async_certification.quds').absolute;
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path);
    expect(result.dart, compile(source, file: input.path).dart);

    final root = Directory.systemTemp.createTempSync('quds-oop-cert-');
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

    const expected = '007_009:10:D1\n'
        '010:14:5,6\n'
        '012_049:true:caught:bad-input\n'
        '013:-1:2\n'
        '015_016:42:priv\n'
        '017_027_035:unit:D1:mix:D1:L9\n'
        '023:6:11\n'
        '028:open:f1,closed:f1\n'
        '029:big:15:1+2\n'
        '034:12:12\n'
        '039:0,10,30,99\n';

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

  group('negative diagnostics for certified OOP, async, and expression rules',
      () {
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

    // QUDS-007: expression-bodied function return type mismatch
    expectRejected(
      'QUDS-007',
      'f(n: int) -> int = "bad"\nmain():\n  print f(1)\n',
    );
    // QUDS-009: missing required named argument in constructor block
    expectRejected(
      'QUDS-009',
      'class Item:\n  id: int required\nmain():\n  x = Item()\n  print x\n',
    );
    // QUDS-010: await outside async function
    expectRejected(
      'QUDS-010',
      'work() async -> int = 1\nmain():\n  x = await work()\n  print x\n',
    );
    // QUDS-012: catch without try
    expectRejected(
      'QUDS-012',
      'main():\n  catch e:\n    print e\n',
    );
    // QUDS-013: assigning nullable String? to non-nullable String
    expectRejected(
      'QUDS-013',
      'main():\n  a: String? = null\n  b: String = a\n  print b\n',
    );
    // QUDS-015: writing to getter-only property
    expectRejected(
      'QUDS-015',
      'class Box:\n  property v: int:\n    get = 1\nmain():\n  b = Box()\n  b.v = 2\n',
    );
    // QUDS-016: accessing private member across library boundary is rejected
    test('QUDS-016 rejects cross-library private access', () {
      final dir = Directory.systemTemp.createTempSync('quds-vis-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/vault.quds').writeAsStringSync(
        'class Vault:\n  private pin() -> int = 1\n',
      );
      final appPath = '${dir.path}/QUDS-016.quds';
      const appSource = 'use "vault.quds"\nmain():\n  print Vault().pin()\n';
      File(appPath).writeAsStringSync(appSource);
      expect(
        () => compile(appSource, file: appPath),
        throwsA(isA<CompilerException>()
            .having((e) => e.span.file, 'file', appPath)),
      );
    });
    // QUDS-017: final mixin class combination rejected
    expectRejected(
      'QUDS-017',
      'final mixin class Bad:\n  x: int = 1\nmain():\n  print 1\n',
    );
    // QUDS-023: multiline lambda missing explicit return
    expectRejected(
      'QUDS-023',
      'main():\n  f = (x: int) -> int:\n    y = x + 1\n  print f(1)\n',
    );
    // QUDS-027: mixin applied to class not satisfying `on` constraint
    expectRejected(
      'QUDS-027',
      'class Animal:\n  n: int = 1\nmixin Walkable on Animal:\n  walk() -> int = 1\nclass Rock with Walkable:\n  r: int = 1\nmain():\n  print Rock()\n',
    );
    // QUDS-028: using on class without dispose()
    expectRejected(
      'QUDS-028',
      'class Plain:\n  x: int = 1\nmain():\n  using p = Plain():\n    print p.x\n',
    );
    // QUDS-029: non-bool match guard rejected
    expectRejected(
      'QUDS-029',
      'main():\n  x = match 1:\n    n if 42: n\n    _: 0\n  print x\n',
    );
    // QUDS-034: extension type violating require invariant at compile-time const
    expectRejected(
      'QUDS-034',
      'type NonNeg wraps int:\n  require value >= 0\nmain():\n  const bad = NonNeg(-1)\n  print bad\n',
      code: 'E401',
    );
    // QUDS-035: instantiating abstract class directly rejected
    expectRejected(
      'QUDS-035',
      'abstract class Base:\n  x: int = 1\nmain():\n  print Base()\n',
    );
    // QUDS-039: spreading non-iterable into list literal rejected
    expectRejected(
      'QUDS-039',
      'main():\n  xs = [...42]\n  print xs\n',
    );
    // QUDS-049: rethrow outside catch rejected with E107
    expectRejected(
      'QUDS-049',
      'main():\n  rethrow\n',
      code: 'E107',
    );
  });
}
