import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('quds test passes QUDS-172/173/176/177 conformance suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/quds172_173_176_177_dart_parity.quds'],
      workingDirectory: Directory.current.path,
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'Batch 1 compiles cleanly with --fatal-infos and matches interpreter parity',
      () async {
    const source = '''
flags Perm:
  read
  write
  exec

main() async:
  var maybeList: List<int>? = null
  var hits = 0
  bump() -> int:
    hits += 1
    return 0
  print maybeList?[bump()]
  print hits
  maybeList = [10, 20, 30]
  print maybeList?[-1]
  print maybeList?[0..1]

  var maybeMat: List<List<int>>? = [[1, 2], [3, 4]]
  print maybeMat?[1, 0]

  var x = 29
  x %= 6
  print x
  x = 29
  x ~/= 4
  print x
  var b = 0xA
  b |= 0x5
  b &= 0xC
  b ^= 0x6
  b <<= 2
  b >>= 1
  print b

  var p = Perm.read
  p |= Perm.exec
  p ^= Perm.read
  print p.contains(Perm.exec)
  print p.contains(Perm.read)

  gen = (n: int) sync* -> :
    for i in 1..n:
      yield i * i
  print gen(4).toList()

  sgen = async* (n: int) -> :
    for i in 1..n:
      yield i + 100
  var sOut: List<int> = []
  await for item in sgen(3):
    sOut.add(item)
  print sOut

  var steps: List<String> = []
  match 1:
    1:
      steps.add("a")
      continue mid
    label mid
    2:
      steps.add("b")
      continue tail
    label tail
    _:
      steps.add("c")
  print steps
''';

    final temp = await Directory.systemTemp.createTemp('quds172-batch1-');
    try {
      final file = File('${temp.path}/main.quds');
      await file.writeAsString(source);

      final analyze = await Process.run(
        Platform.resolvedExecutable,
        [_qudsBin, 'analyze', '--fatal-infos', file.path],
        workingDirectory: temp.path,
      );
      expect(analyze.exitCode, 0,
          reason: '${analyze.stdout}\n${analyze.stderr}');

      final compiled = await Process.run(
        Platform.resolvedExecutable,
        [_qudsBin, 'run', file.path],
        workingDirectory: temp.path,
      );
      expect(compiled.exitCode, 0,
          reason: '${compiled.stdout}\n${compiled.stderr}');

      final expectedLines = [
        'null',
        '0',
        '30',
        '[10, 20]',
        '3',
        '5',
        '7',
        '20',
        'true',
        'false',
        '[1, 4, 9, 16]',
        '[101, 102, 103]',
        '[a, b, c]',
      ];
      final compiledLines = (compiled.stdout as String)
          .trim()
          .split('\n')
          .map((l) => l.trim())
          .toList();
      expect(compiledLines, expectedLines);

      final session = QudsSession();
      final interp = await session.run('$source\nawait main()\n');
      expect(interp.error, isNull, reason: '${interp.error}');
      expect(interp.printedLines, expectedLines);
    } finally {
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'Batch 1 formatter round-trips ?[, compound ops, generator lambdas, and labeled arms',
      () {
    const src = '''
main():
  var a: List<int>? = [1, 2, 3]
  v = a?[0]
  var x = 10
  x %= 3
  x ~/= 2
  x |= 4
  x &= 5
  x ^= 1
  x <<= 2
  x >>= 1
  x >>>= 1
  g = (n: int) sync* -> :
    yield n
  match x:
    1:
      continue done
    label done
    _:
      print v
''';
    final formatted = formatQuds(src);
    expect(formatted, contains('a?[0]'));
    expect(formatted, contains('x %= 3'));
    expect(formatted, contains('x ~/= 2'));
    expect(formatted, contains('x >>>= 1'));
    expect(formatted, contains('label done'));
    expect(formatQuds(formatted), formatted);
  });

  test('Batch 1 compile-time error rejections', () {
    // Assigning through ?[
    expect(
      () => compile('''
main():
  var a: List<int>? = [1]
  a?[0] = 2
'''),
      throwsA(isA<CompilerException>()),
    );

    // Returning a value from a sync* lambda
    expect(
      () => compile('''
main():
  g = () sync* -> :
    return 42
'''),
      throwsA(isA<CompilerException>()),
    );

    // await inside sync* lambda
    expect(
      () => compile('''
fetch() async -> int:
  return 1
main():
  g = () sync* -> :
    yield await fetch()
'''),
      throwsA(isA<CompilerException>()),
    );

    // Duplicate match arm label
    expect(
      () => compile('''
main():
  match 1:
    label dup
    1:
      print 1
    label dup
    _:
      print 2
'''),
      throwsA(isA<CompilerException>()),
    );

    // break cannot target a match arm label
    expect(
      () => compile('''
main():
  match 1:
    1:
      break done
    label done
    _:
      print 2
'''),
      throwsA(isA<CompilerException>()),
    );
  });
}
