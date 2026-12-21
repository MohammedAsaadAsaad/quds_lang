import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('quds test passes QUDS-169..171 Wave C conformance suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/quds169_171_python_advanced.quds'],
      workingDirectory: Directory.current.path,
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'Wave C compiles cleanly with --fatal-infos and matches interpreter parity',
      () async {
    const source = '''
use quds:collection

connect(host: String, port: int = 80, tls: bool = false) -> String:
  return "{host}:{port}:{tls}"

@memoize
topFib(n: int) -> int:
  if n <= 1:
    return n
  return topFib(n - 1) + topFib(n - 2)

main():
  cfg = (host: "quds.dev", port: 443, tls: true)
  print connect(...cfg)

  var M = [
    [1, 2, 3],
    [4, 5, 6],
    [7, 8, 9],
  ]
  M[1, 1] = 50
  print M[1, 1]
  print M[0..2, 2]
  print M[0..2 step 2, 0..2 step 2]

  v = [-2, 1, 4, -5, 3]
  print v[v > 0]
  print M[M > 6]

  var memoHitsCheck = 0

  @memoize(maxSize: 3)
  fib(n: int) -> int:
    memoHitsCheck += 1
    if n <= 1:
      return n
    return fib(n - 1) + fib(n - 2)

  print fib(12)
  print memoHitsCheck
  print fib(12)
  print memoHitsCheck
  print topFib(20)

  z = zip(["a", "b"], [10, 20, 30])
  print z.length
  print z[1].\$1
  print combinations([1, 2, 3], 2)
  print permutations([1, 2], 2)
  print product([[1, 2], [3, 4]])
''';

    final temp = await Directory.systemTemp.createTemp('quds169-waveC-');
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
        'quds.dev:443:true',
        '50',
        '[3, 6, 9]',
        '[[1, 3], [7, 9]]',
        '[1, 4, 3]',
        '[50, 7, 8, 9]',
        '144',
        '13',
        '144',
        '13',
        '6765',
        '2',
        'b',
        '[[1, 2], [1, 3], [2, 3]]',
        '[[1, 2], [2, 1]]',
        '[[1, 3], [1, 4], [2, 3], [2, 4]]',
      ];
      expect(compiled.stdout, '${expectedLines.join('\n')}\n');

      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      expect(interp.printedLines, expectedLines);
    } finally {
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'formatQuds preserves record splats, multidimensional slices, and @memoize',
      () {
    const src = '''
@memoize(maxSize: 64)
f(a: int, b: int) -> int = a + b

main():
  cfg = (a: 1, b: 2)
  print f(...cfg)
  m = [[1, 2, 3], [4, 5, 6]]
  print m[0..1, 0..2 step 2]
  v = [-1, 2, 3]
  print v[v > 0]
''';
    final once = formatQuds(src);
    final twice = formatQuds(once);
    expect(twice, once);
    expect(once, contains('@memoize(maxSize: 64)'));
    expect(once, contains('f(...cfg)'));
    expect(once, contains('m[0..1, 0..2 step 2]'));
    expect(once, contains('v[v > 0]'));
  });

  test(
      'Wave C rejects invalid record splats, slice assignments, and @memoize usages',
      () {
    expect(
      () => compile('''
f(a: int, b: String) -> void:
  print a
main():
  bad = (a: 1, unknown: 2)
  f(...bad)
'''),
      throwsA(isA<CompilerException>()),
    );

    expect(
      () => compile('''
f(a: int, b: int) -> int = a + b
main():
  dup = (a: 1, b: 2)
  print f(10, ...dup)
'''),
      throwsA(isA<CompilerException>()),
    );

    expect(
      () => compile('''
main():
  var m = [[1, 2], [3, 4]]
  m[0..1, 0] = 5
'''),
      throwsA(isA<CompilerException>()),
    );

    expect(
      () => compile('''
main():
  m = [[1, 2], [3, 4]]
  print m[0..1 step 0, 0]
'''),
      throwsA(isA<CompilerException>()),
    );

    expect(
      () => compile('''
@memoize(maxSize: 0)
bad(x: int) -> int = x
'''),
      throwsA(isA<CompilerException>()),
    );

    expect(
      () => compile('''
@memoize
bad(x: int) -> void:
  print x
'''),
      throwsA(isA<CompilerException>()),
    );
  });
}
