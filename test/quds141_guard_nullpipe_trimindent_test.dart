import 'dart:io';

import 'package:quds/quds.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:test/test.dart';

void main() {
  test('quds test passes guard-is-pattern, |?>, and String.trimIndent() suite',
      () {
    final result = Process.runSync(
      Platform.resolvedExecutable,
      [
        'run',
        'bin/quds.dart',
        'test',
        'test/quds141_guard_nullpipe_trimindent.quds'
      ],
      workingDirectory: Directory.current.path,
    );
    expect(
      result.exitCode,
      0,
      reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
    );
    expect(
      result.stdout.toString(),
      contains('guard value is Pattern else supports Ok'),
    );
    expect(
      result.stdout.toString(),
      contains('null-safe pipeline |?> evaluates LHS once'),
    );
    expect(
      result.stdout.toString(),
      contains('String.trimIndent removes common indentation'),
    );
  });

  test('guard value is Pattern else rejects non-exiting else branch (E316)',
      () {
    const source = '''
sealed type Box:
  Full(v: int)
  Empty

bad(b: Box) -> int:
  guard b is Full(v) else:
    x = 1
  return v
''';
    expect(
      () => compile(source, file: 'guard_pat_err.quds'),
      throwsA(
        isA<CompilerException>().having((e) => e.code, 'code', 'E316'),
      ),
    );
  });

  test(
      'interpreter evaluates guard-is-pattern, |?>, and trimIndent identically',
      () async {
    const source = '''
sealed type Opt:
  Some(x: int)
  None

unwrap(o: Opt) -> int:
  guard o is Some(v) else:
    return -1
  return v * 3

inc(n: int) -> int = n + 1
wrap(a: String, b: String, c: String) -> String = "{a}{b}{c}"

a = unwrap(Some(7))
b = unwrap(None())
var hits = 0
getNum(v: int?) -> int?:
  hits += 1
  return v
c = getNum(10) |?> inc |?> inc
d = getNum(null) |?> inc
e = (getNum("hi") |?> wrap("<", _, ">")) ?? "none"
s = """
    Line 1
      Line 2
""".trimIndent()
print("{a}|{b}|{c}|{d}|{hits}|{e}|{s}")
''';
    final session = QudsSession();
    final res = await session.run(source);
    expect(res.succeeded, isTrue, reason: '${res.error}');
    expect(
        res.printedLines.join('\n'), '21|-1|12|null|3|<hi>|Line 1\n  Line 2');
  });

  test('formatter and web_dart_preview preserve |?> cleanly', () {
    const source = '''
f(x: int) -> int = x + 1
g(v: int?) -> int? = v|?>f
''';
    final formatted = formatQuds(source);
    expect(formatted, contains('v |?> f'));
    final preview = previewQudsAsDart(formatted);
    expect(preview.dartCode, contains('== null ? null :'));
  });
}
