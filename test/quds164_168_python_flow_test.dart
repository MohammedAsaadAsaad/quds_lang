import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('quds test passes QUDS-164..168 Wave B conformance suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/quds164_168_python_flow.quds'],
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final out = result.stdout.toString();
    expect(out, contains('ok QUDS-164 tuple swap'));
    expect(out, contains('ok QUDS-165 walrus'));
    expect(out, contains('ok QUDS-166 for..else'));
    expect(out, contains('ok QUDS-167 multi-resource using'));
    expect(out, contains('ok QUDS-168 lazy generator expressions'));
  }, timeout: const Timeout.factor(4));

  test(
      'Wave B compiles cleanly with --fatal-infos and matches interpreter parity',
      () async {
    const source = '''
class Res:
  tag: String
  log: List<String>
  init(this.tag, this.log):
    log.add("+{tag}")
  dispose():
    log.add("-{tag}")

@contextmanager
scoped(tag: String, log: List<String>) -> String:
  log.add("enter:{tag}")
  try:
    yield "val:{tag}"
  finally:
    log.add("exit:{tag}")

totalOf(xs: Iterable<int>) -> int:
  var s = 0
  for v in xs:
    s += v
  return s

main():
  var a = 1
  var b = 2
  (a, b) = (b, a)
  var head = 0
  var rest: List<int> = []
  var tail = 0
  [head, ...rest, tail] = [10, 20, 30, 40]

  var idx = 0
  data = ["hi", "quds"]
  next() -> String?:
    if idx >= data.length: return null
    out = data[idx]
    idx += 1
    return out

  seen: List<String> = []
  while (w := next()) != null:
    seen.add("{w}({w.length})")

  var noBreak = false
  for v in [1, 2, 3]:
    if v == 9: break
  else:
    noBreak = true

  log: List<String> = []
  using r1 = Res("1", log), r2 = Res("2", log):
    log.add("mid")
  using c = scoped("db", log):
    log.add("got:{c}")

  lazy5 = (x * x for x in 1..100000 if x % 2 == 1).take(3).toList()
  sumSq = totalOf(x * x for x in 1..4)
  walrusList = [y for x in [1, 2, 3, 4] if (y := x * 3) > 6]

  print "{a},{b}|{head},{rest},{tail}"
  print "{seen}|{noBreak}"
  print "{log}"
  print "{lazy5}|{sumSq}|{walrusList}"
''';
    final sandbox = Directory.systemTemp.createTempSync('quds164-waveB-');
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
      '2,1|10,[20, 30],40',
      '[hi(2), quds(4)]|true',
      '[+1, +2, mid, -2, -1, enter:db, got:val:db, exit:db]',
      '[1, 9, 25]|30|[9, 12]',
    ];
    expect(run.stdout, '${expectedLines.join('\n')}\n');

    final session = QudsSession();
    final interp = await session.run('$source\nmain()\n');
    expect(interp.succeeded, isTrue, reason: '${interp.error}');
    expect(interp.printedLines, expectedLines);
  }, timeout: const Timeout.factor(4));

  test('formatQuds preserves walrus := and generator expressions', () {
    const source = '''
demo():
  if (n:=10) > 5:
    print n
  g = (x * x for x in 1..5 if x % 2 == 0)
  print g
''';
    final formatted = formatQuds(source);
    expect(formatted, contains('if (n := 10) > 5:'));
    expect(formatted, contains('g = (x * x for x in 1..5 if x % 2 == 0)'));
    expect(formatQuds(formatted), formatted);
  });

  test(
      'Wave B rejects reassigning immutable bindings via destructuring or walrus',
      () {
    expect(
      () => compile('main():\n  a = 1\n  b = 2\n  (a, b) = (b, a)\n'),
      throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E202')),
    );
    expect(
      () => compile('main():\n  a = 1\n  if (a := 2) > 0:\n    print a\n'),
      throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E202')),
    );
  });
}
