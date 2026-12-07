import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

Future<String> _compileAndRun(String source) async {
  final result = compile(source);
  final dir = await Directory.systemTemp.createTemp('quds13_test_');
  try {
    for (final bundle in result.bundles) {
      final support = File('${dir.path}/${bundle.fileName}');
      await support.parent.create(recursive: true);
      await support.writeAsString(bundle.source);
    }
    final file = File('${dir.path}/main.dart');
    await file.writeAsString(result.dart);
    final proc = await Process.run(Platform.resolvedExecutable, [file.path]);
    expect(proc.exitCode, 0,
        reason:
            'Generated Dart failed:\n${proc.stderr}\n--- DART ---\n${result.dart}');
    return (proc.stdout as String).trim();
  } finally {
    await dir.delete(recursive: true);
  }
}

Future<String> _interpret(String source) async {
  final session = QudsSession();
  try {
    final result = await session.run('$source\nmain()\n');
    expect(result.succeeded, isTrue,
        reason: 'Interpreter error: ${result.error}');
    return result.printedLines.join('\n').trim();
  } finally {
    await session.dispose();
  }
}

void main() {
  group('Quds 1.3 Ergonomics (compiler + interpreter parity)', () {
    test('inline assignment and compound-assignment lambdas', () async {
      const source = '''
class Counter:
  var value: int = 0

runVoid(cb: () -> void) -> void:
  cb()

applyInt(v: int, cb: (int) -> void) -> void:
  cb(v)

setState(fn: () -> void) -> void:
  fn()

main():
  var x = 0
  var active = false
  c = Counter()
  arr = [1, 2, 3]
  runVoid(() -> x = 42)
  applyInt(8, (v: int) -> x += v)
  runVoid(() -> setState(() -> active = true))
  runVoid(() -> c.value += 7)
  runVoid(() -> arr[0] = 99)
  print("{x},{active},{c.value},{arr[0]}")
''';
      expect(await _compileAndRun(source), '50,true,7,99');
      expect(await _interpret(source), '50,true,7,99');
    });

    test('closure flow promotion for immutable nullable locals and parameters',
        () async {
      const source = '''
callIt(fn: () -> int) -> int = fn()

maybeName(ok: bool) -> String?:
  if ok:
    return "Quds"
  return null

measureParam(s: String?) -> int:
  if s == null:
    return -1
  return callIt(() -> s.length)

measureLocal(ok: bool) -> int:
  title = maybeName(ok)
  if title == null:
    return 0
  return callIt(() -> title.length)

main():
  print("{measureParam("hello")},{measureParam(null)},{measureLocal(true)},{measureLocal(false)}")
''';
      expect(await _compileAndRun(source), '5,-1,4,0');
      expect(await _interpret(source), '5,-1,4,0');
    });

    test(
        'closure flow promotion still rejects mutable nullable locals (soundness)',
        () {
      const source = '''
callIt(fn: () -> int) -> int = fn()

bad(ok: bool) -> int:
  var s: String? = "hi"
  if not ok:
    s = null
  if s == null:
    return 0
  return callIt(() -> s.length)
''';
      expect(
        () => compile(source),
        throwsA(
          isA<CompilerException>().having((e) => e.code, 'code', 'E308'),
        ),
      );
    });

    test('pipeline |> first-argument shorthand alongside _ hole and bare fn',
        () async {
      const source = '''
doubleIt(n: int) -> int = n * 2
add(a: int, b: int) -> int = a + b
sub(a: int, b: int) -> int = a - b
tag(n: int, prefix: String = "#") -> String = "{prefix}{n}"

main():
  a = 10 |> add(5)
  b = 3 |> doubleIt |> add(4) |> sub(_, 2)
  c = 7 |> tag(prefix: "Q")
  print("{a},{b},{c}")
''';
      expect(await _compileAndRun(source), '15,8,Q7');
      expect(await _interpret(source), '15,8,Q7');
    });

    test('for (k, v) in iterable destructuring for Map and Record pairs',
        () async {
      const source = '''
main():
  scores = map:
    "ali": 10
    "sara": 25
  var total = 0
  var keys = ""
  for (k, v) in scores:
    keys += k
    total += v
  pairs = [("x", 3), ("y", 4)]
  var psum = 0
  for (tag, n) in pairs:
    keys += tag
    psum += n
  print("{keys},{total},{psum}")
''';
      expect(await _compileAndRun(source), 'alisaraxy,35,7');
      expect(await _interpret(source), 'alisaraxy,35,7');
    });
  });
}
