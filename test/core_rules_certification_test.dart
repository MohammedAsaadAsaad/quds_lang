import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'core rules certification program compiles, passes strict Dart analyze, and runs identically on VM and JS',
      () async {
    final input = File('test/core_rules_certification.quds').absolute;
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path);
    expect(result.dart, compile(source, file: input.path).dart);

    final root = Directory.systemTemp.createTempSync('quds-core-cert-');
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

    const expected = '001_002:10:12\n'
        '003:3:2:2:10:quds\n'
        '005:yes:no\n'
        '020:brace:{ok}:quds:10:raw\\n{not_interp}\n'
        '021:11:3\n'
        '031:5:-1\n'
        '048:42\n'
        '053:body,second,first\n'
        '084:12:7\n'
        '090:5\n'
        '102:fallback:0:abc:3\n'
        '106:11\n';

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

  group('negative diagnostics for certified core rules', () {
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

    // QUDS-001: missing colon / inconsistent indentation
    expectRejected('QUDS-001', 'main()\n  print 1\n');
    // QUDS-002: reassigning immutable binding
    expectRejected('QUDS-002', 'main():\n  x = 1\n  x = 2\n');
    // QUDS-003: incompatible list element type
    expectRejected('QUDS-003', 'main():\n  xs: List<int> = [1, "bad"]\n');
    // QUDS-005: non-bool if condition
    expectRejected('QUDS-005', 'main():\n  if 123:\n    print 1\n');
    // QUDS-019: non-const annotation argument
    expectRejected(
      'QUDS-019',
      'annotation Tag(v: int)\ngetX() -> int = 1\n@Tag(v: getX())\nmain():\n  print 1\n',
      code: 'E401',
    );
    // QUDS-020: invalid expression inside interpolation
    expectRejected('QUDS-020', 'main():\n  print "{missingVar}"\n',
        code: 'E200');
    // QUDS-021: ++ is forbidden in Quds
    expectRejected('QUDS-021', 'main():\n  var x = 1\n  x++\n');
    // QUDS-031: if let requires nullable scrutinee
    expectRejected(
        'QUDS-031', 'main():\n  x = 5\n  if let v = x:\n    print v\n');
    // QUDS-032: multiline non-void function requires explicit return
    expectRejected('QUDS-032', 'f() -> int:\n  x = 1\nmain():\n  print f()\n');
    // QUDS-048: require condition must be bool
    expectRejected('QUDS-048', 'main():\n  require 42\n');
    // QUDS-053: await inside defer in non-async function
    expectRejected(
      'QUDS-053',
      'f() -> void:\n  defer await Future.value(1)\nmain():\n  f()\n',
      code: 'E803',
    );
    // QUDS-084: parameters are immutable unless marked var
    expectRejected('QUDS-084',
        'f(x: int) -> int:\n  x = 2\n  return x\nmain():\n  print f(1)\n');
    // QUDS-090: reassigning outer immutable binding without shadow
    expectRejected(
      'QUDS-090',
      'main():\n  x = 1\n  if true:\n    x = 2\n',
    );
    // QUDS-102: direct member access on nullable receiver
    expectRejected(
      'QUDS-102',
      'f(s: String?) -> int = s.length\nmain():\n  print f(null)\n',
      code: 'E308',
    );
    // QUDS-106: do: expression block missing result
    expectRejected(
      'QUDS-106',
      'main():\n  x: int = do:\n    y = 1\n  print x\n',
    );
  });
}
