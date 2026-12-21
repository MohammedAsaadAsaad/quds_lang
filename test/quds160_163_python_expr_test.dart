import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('quds test passes QUDS-160..163 Wave A conformance suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/quds160_163_python_expr.quds'],
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final out = result.stdout.toString();
    expect(out, contains('ok QUDS-160 format specifiers'));
    expect(out, contains('ok QUDS-161 slice step'));
    expect(out, contains('ok QUDS-162 power operator'));
    expect(out, contains('ok QUDS-163 chained comparisons'));
  }, timeout: const Timeout.factor(4));

  test(
      'Wave A compiles cleanly with --fatal-infos and matches interpreter parity',
      () async {
    const source = '''
main():
  pi = 3.14159265
  id = 7
  nums = [0, 1, 2, 3, 4, 5]
  rev = nums[.. step -1]
  evens = nums[0..5 step 2]
  srev = "quds"[.. step -1]
  p1 = 2 ** 3 ** 2
  p2 = -2 ** 2
  p3 = 2 ** -2
  var acc = 3
  acc **= 3
  var steps = 0
  bump(v: int) -> int:
    steps += 1
    return v
  chained = bump(1) == bump(1) < bump(5) != bump(9)
  print "{pi:.2f}|{id:04d}|{pi=:.1f}"
  print "{rev}|{evens}|{srev}"
  print "{p1}|{p2}|{p3}|{acc}"
  print "{chained}|{steps}"
''';
    final sandbox = Directory.systemTemp.createTempSync('quds160-waveA-');
    addTearDown(() => sandbox.deleteSync(recursive: true));
    final entry = File('${sandbox.path}/main.quds')..writeAsStringSync(source);

    final analyze = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'analyze', '--fatal-infos', entry.path],
      workingDirectory: sandbox.path,
    );
    expect(analyze.exitCode, 0, reason: '${analyze.stdout}\n${analyze.stderr}');

    final run = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'run', entry.path],
      workingDirectory: sandbox.path,
    );
    expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
    final expectedLines = [
      '3.14|0007|pi=3.1',
      '[5, 4, 3, 2, 1, 0]|[0, 2, 4]|sduq',
      '512|-4|0.25|27',
      'true|4',
    ];
    expect(run.stdout, '${expectedLines.join('\n')}\n');

    final session = QudsSession();
    final interp = await session.run('$source\nmain()\n');
    expect(interp.succeeded, isTrue, reason: '${interp.error}');
    expect(interp.printedLines, expectedLines);
  }, timeout: const Timeout.factor(4));

  test('formatQuds preserves **, **=, format specs, and slice step cleanly',
      () {
    const source = '''
demo():
  a = 2**3**2
  var x = 2
  x**=3
  s = "{a:04d} {x=:.0f}"
  r = [1, 2, 3, 4][.. step -1]
  ok = 1==1<2!=3
  print "{s} {r} {ok}"
''';
    final formatted = formatQuds(source);
    expect(formatted, contains('a = 2 ** 3 ** 2'));
    expect(formatted, contains('x **= 3'));
    expect(formatted, contains('"{a:04d} {x=:.0f}"'));
    expect(formatted, contains('[1, 2, 3, 4][.. step -1]'));
    expect(formatted, contains('ok = 1 == 1 < 2 != 3'));
    expect(formatQuds(formatted), formatted);
  });

  test(
      'Wave A rejects invalid format specifiers, zero slice step, and bad ** types at compile time',
      () {
    expect(
      () => compile('main():\n  x = 1\n  print "{x:invalid}"\n'),
      throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E006')),
    );
    expect(
      () => compile('main():\n  s = "hi"\n  print "{s:04d}"\n'),
      throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
    );
    expect(
      () => compile('main():\n  a = [1, 2, 3]\n  print a[.. step 0]\n'),
      throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E300')),
    );
    expect(
      () => compile('main():\n  var x = 2\n  x **= -1\n'),
      throwsA(isA<CompilerException>()),
    );
  });
}
