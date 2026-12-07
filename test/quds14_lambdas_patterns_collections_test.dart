import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

Future<String> _compileAndRun(String source, String name) async {
  final dir = await Directory.systemTemp.createTemp('quds14_test_');
  try {
    final compilation = compile(source, file: '$name.quds');
    writeSdkBundles(dir.path, compilation);
    final dartFile = File('${dir.path}/$name.dart');
    await dartFile.writeAsString(compilation.dart);
    final res = await Process.run('dart', ['run', dartFile.path]);
    if (res.exitCode != 0) {
      fail('Generated Dart failed (exit ${res.exitCode}):\n'
          '--- DART ---\n${compilation.dart}\n'
          '--- STDERR ---\n${res.stderr}');
    }
    return '${res.stdout}'.trim();
  } finally {
    await dir.delete(recursive: true);
  }
}

Future<String> _runInInterpreter(String source,
    {bool invokeMain = true}) async {
  final session = QudsSession();
  final runSource = invokeMain ? '$source\nmain()\n' : source;
  final result = await session.run(runSource);
  expect(result.succeeded, isTrue, reason: '${result.error}');
  return result.printedLines.join('\n').trim();
}

void main() {
  group('Point 1: Multiline & async lambdas', () {
    test(
        'multiline lambda inside parenthesized call (nested + if + setState-style)',
        () async {
      const source = '''
runAll(action: () -> void) -> void:
  action()

applyEach(items: List<int>, fn: (int) -> void) -> void:
  for item in items:
    fn(item)

main() -> void:
  var total = 0
  var log = ""
  runAll(() -> :
    total += 10
    if total >= 10:
      runAll(() -> :
        total += 5
        log = "done:{total}"
      )
  )
  applyEach([1, 2, 3], (n) -> :
    if n % 2 == 1:
      total += n
  )
  print("{log}|{total}")
''';
      final compiledOut = await _compileAndRun(source, 'multiline_lambda');
      expect(compiledOut, equals('done:15|19'));

      final interpOut = await _runInInterpreter(source);
      expect(interpOut, equals('done:15|19'));
    });

    test(
        'multiline lambda with multiple arguments and named arguments inside parens',
        () async {
      const source = '''
combine(prefix: String, work: (int) -> int, suffix: String = "!") -> String:
  v = work(7)
  return "{prefix}{v}{suffix}"

main() -> void:
  out = combine(
    "v=",
    (x) -> :
      y = x * 2
      return y + 1
    ,
    suffix: "."
  )
  print(out)
''';
      final compiledOut = await _compileAndRun(source, 'multiline_lambda_args');
      expect(compiledOut, equals('v=15.'));

      final interpOut = await _runInInterpreter(source);
      expect(interpOut, equals('v=15.'));
    });

    test(
        'explicit async lambdas: async () ->, async (x) ->, () async ->, async x ->',
        () async {
      const source = '''
use dart:async

fetchValue(x: int) async -> Future<int>:
  return x * 10

invokeCallback(cb: () -> void) -> void:
  cb()

main() async -> Future<void>:
  f1 = async () -> 42
  f2 = async (n: int) -> :
    v = await fetchValue(n)
    return v + 1
  f3 = (a: int, b: int) async -> a + b
  f4 = async x -> x + 5
  a = await f1()
  b = await f2(3)
  c = await f3(4, 6)
  d = await f4(7)
  var side = 0
  invokeCallback(async () -> :
    side = 99
  )
  print("{a},{b},{c},{d},{side}")
''';
      final compilation = compile(source, file: 'async_lambda_test.quds');
      expect(compilation.dart, contains('() async => 42'));
      expect(compilation.dart, matches(RegExp(r'\(int \w+\) async \{')));
      expect(
          compilation.dart, matches(RegExp(r'\(int \w+, int \w+\) async =>')));

      final compiledOut = await _compileAndRun(source, 'async_lambdas');
      expect(compiledOut, equals('42,31,10,12,99'));

      final interpOut = await _runInInterpreter(
        '''
fetchValue(x: int) async -> Future<int>:
  return x * 10

invokeCallback(cb: () -> void) -> void:
  cb()

runDemo() async -> Future<void>:
  f1 = async () -> 42
  f2 = async (n: int) -> :
    v = await fetchValue(n)
    return v + 1
  f3 = (a: int, b: int) async -> a + b
  f4 = async x -> x + 5
  a = await f1()
  b = await f2(3)
  c = await f3(4, 6)
  d = await f4(7)
  var side = 0
  invokeCallback(async () -> :
    side = 99
  )
  print("{a},{b},{c},{d},{side}")

await runDemo()
''',
        invokeMain: false,
      );
      expect(interpOut, equals('42,31,10,12,99'));
    });

    test('multiline lambda inside named block (onPressed: async () -> :)',
        () async {
      const source = '''
class Button:
  caption: String
  onPressed: () -> void

main() -> void:
  var tapped = false
  btn = Button:
    caption: "Run"
    onPressed: async () -> :
      tapped = true
  btn.onPressed()
  print("{btn.caption}:{tapped}")
''';
      final compiledOut = await _compileAndRun(source, 'named_block_async');
      expect(compiledOut, equals('Run:true'));

      final interpOut = await _runInInterpreter(source);
      expect(interpOut, equals('Run:true'));
    });
  });

  group('Point 2: Pattern/RegExp on String & flexible collection if/else', () {
    test(
        'String methods accept RegExp as Pattern (replaceAll, replaceFirst, split, contains, startsWith, indexOf, lastIndexOf)',
        () async {
      const source = '''
sanitize(raw: String) -> String:
  cleaned = raw.trim().replaceAll(RegExp(r"[^a-zA-Z0-9_-]"), "_")
  return cleaned if cleaned.isNotEmpty else "quds_app"

main() -> void:
  s = sanitize("Hello World! 2026")
  parts = "a, b;  c".split(RegExp(r"[,;\\s]+"))
  hasDigits = "v123".contains(RegExp(r"\\d+"))
  starts = "abc123".startsWith(RegExp(r"[a-z]+"))
  idx = "foo42bar".indexOf(RegExp(r"\\d+"))
  lastIdx = "a1b2c".lastIndexOf(RegExp(r"\\d"))
  first = "11-22-33".replaceFirst(RegExp(r"\\d+"), "XX")
  print("{s}|{parts.join('-')}|{hasDigits}|{starts}|{idx}|{lastIdx}|{first}")
''';
      final compiledOut = await _compileAndRun(source, 'string_regexp_pattern');
      expect(compiledOut,
          equals('Hello_World__2026|a-b-c|true|true|3|3|XX-22-33'));

      final interpOut = await _runInInterpreter(source);
      expect(
          interpOut, equals('Hello_World__2026|a-b-c|true|true|3|3|XX-22-33'));
    });

    test(
        'multi-element and heterogeneous if/else inside children: and list literals',
        () async {
      const source = '''
class Widget:
  tag: String

class Header extends Widget:
  title: String

class Spacer extends Widget:
  size: int

class Toggle extends Widget:
  on: bool

class Input extends Widget:
  hint: String

class Column:
  children: List<Widget>

build(busy: bool, useInput: bool) -> Column:
  return Column:
    children:
      Header(tag: "h", title: "Top")
      if busy:
        Spacer(tag: "s", size: 8)
        Header(tag: "h2", title: "Loading")
      if useInput:
        Input(tag: "in", hint: "Path")
      else:
        Toggle(tag: "tg", on: true)

main() -> void:
  c1 = build(true, true)
  c2 = build(false, false)
  tags1 = c1.children.map((w) -> w.tag).join(",")
  tags2 = c2.children.map((w) -> w.tag).join(",")
  inferred = [Header(tag: "a", title: "A"), Spacer(tag: "b", size: 4)]
  print("{tags1}|{tags2}|{inferred.length}")
''';
      final compiledOut = await _compileAndRun(source, 'collection_if_hetero');
      expect(compiledOut, equals('h,s,h2,in|h,tg|2'));

      final interpOut = await _runInInterpreter(source);
      expect(interpOut, equals('h,s,h2,in|h,tg|2'));
    });

    test('unrelated heterogeneous list elements still fail static type check',
        () {
      const bad = '''
main() -> void:
  xs = [1, "oops"]
  print(xs)
''';
      expect(() => compile(bad, file: 'bad_list.quds'), throwsA(anything));
    });
  });
}
