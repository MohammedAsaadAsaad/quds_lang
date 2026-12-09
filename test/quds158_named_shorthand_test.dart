import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('quds test passes QUDS-158 :name shorthand conformance suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/quds158_named_shorthand.quds'],
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final out = result.stdout.toString();
    expect(
        out,
        contains(
            'ok parenthesized calls, constructors, and copyWith accept :name'));
    expect(
        out,
        contains(
            'ok indented named blocks accept :name rows mixed with key: value'));
    expect(out, contains('ok named and mixed records accept :name fields'));
    expect(out, contains('ok juxtaposed calls accept :name shorthand'));
  }, timeout: const Timeout.factor(4));

  test('formatQuds preserves :name shorthand across all forms', () {
    const source = '''
value class User:
  id: int required
  name: String required
  role: String = "member"

demo():
  id = 1
  name = "Sara"
  u1 = User(:id, :name, role: "admin")
  u2 = User:
    :id
    :name
    role: "admin"
  pair = (:id, :name)
  mixed = (1, :name)
  print u1
  print u2
  print pair
  print mixed
''';
    final formatted = formatQuds(source);
    expect(formatted, contains('User(:id, :name, role: "admin")'));
    expect(formatted, contains('    :id\n'));
    expect(formatted, contains('    :name\n'));
    expect(formatted, contains('pair = (:id, :name)'));
    expect(formatted, contains('mixed = (1, :name)'));
    // Formatting must be idempotent.
    expect(formatQuds(formatted), formatted);
  });

  test('QUDS-158 shorthand passes strict analyze and interpreter parity',
      () async {
    const source = '''
value class Box:
  id: int required
  tag: String required

build(id: int, tag: String) -> Box:
  return Box:
    :id
    :tag

main():
  id = 5
  tag = "ok"
  b = build(:id, :tag)
  rec = (:id, :tag)
  print "{b.id}:{b.tag}|{rec.id}:{rec.tag}"
''';
    final sandbox = Directory.systemTemp.createTempSync('quds158-shorthand-');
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
    expect(run.stdout, '5:ok|5:ok\n');

    final session = QudsSession();
    final interp = await session.run('$source\nmain()\n');
    expect(interp.succeeded, isTrue, reason: '${interp.error}');
    expect(interp.printedLines, ['5:ok|5:ok']);
  }, timeout: const Timeout.factor(4));
}
