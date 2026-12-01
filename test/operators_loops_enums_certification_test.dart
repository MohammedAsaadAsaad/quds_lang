import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'operators, loops, collections, and enhanced enums certification runs identically on VM and JS',
      () async {
    final input =
        File('test/operators_loops_enums_certification.quds').absolute;
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path);
    expect(result.dart, compile(source, file: input.path).dart);

    final root = Directory.systemTemp.createTempSync('quds-ole-cert-');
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

    const expected = '004:3:3:true:def:haha:yoyo\n'
        '006:12:0,2,4:4:3:30\n'
        '018:4,8:3,4:0,4,8\n'
        '025:95:true:ringed:inner\n';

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

  group('negative diagnostics for QUDS-004, 006, 018, 025', () {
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

    // QUDS-004: logical `and` requires bool operands
    expectRejected(
      'QUDS-004',
      'main():\n  print 1 and true\n',
    );
    // QUDS-006: step on non-range iterable rejected
    expectRejected(
      'QUDS-006',
      'main():\n  for x in [1, 2, 3] step 2:\n    print x\n',
    );
    // QUDS-018: non-bool filter condition in comprehension rejected
    expectRejected(
      'QUDS-018',
      'main():\n  xs = [x for x in [1, 2] if x]\n  print xs\n',
    );
    // QUDS-025: mutable var field on enum rejected with E706
    expectRejected(
      'QUDS-025',
      'enum Bad:\n  A(v: 1)\n  var v: int required\nmain():\n  print Bad.A\n',
      code: 'E706',
    );
  });
}
