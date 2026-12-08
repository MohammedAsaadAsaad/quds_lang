import 'dart:io';

import 'package:test/test.dart';

void main() {
  test(
      'QudsSession & QudsBytecodeVm execute Hello World, recursion, and loops under real dart2js + Node.js',
      () async {
    final nodeCheck = await Process.run('node', ['--version']);
    if (nodeCheck.exitCode != 0) {
      markTestSkipped('node not available in PATH');
      return;
    }

    final tmpDir = await Directory.systemTemp.createTemp('quds_js_compat_');
    final driver =
        File('${Directory.current.path}/.dart_tool/quds_js_driver.dart');
    final jsOut = '${tmpDir.path}/driver.js';
    try {
      await driver.writeAsString('''
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';

Future<void> main() async {
  if (!identical(0, 0.0)) {
    throw StateError('Expected JS runtime where identical(0, 0.0) is true');
  }
  final session = QudsSession(policy: QudsExecutionPolicy.scientific());
  final r1 = await session.run(\'\'\'
greet(name: String) -> String = "Hello, {name}!"
main() -> void:
  print(greet("World"))
  nums = [1, 2, 3, 4, 5]
  doubled = nums.map(n -> n * 2)
  print("Total={doubled.fold(0, (a, b) -> a + b)}")
main()
\'\'\');
  if (!r1.succeeded) throw StateError('Hello World failed: \${r1.error}');

  final s2 = QudsSession(policy: QudsExecutionPolicy.scientific());
  final r2 = await s2.run(\'\'\'
fib(n: int) -> int:
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

var sum = 0
for i in 1..100:
  sum += i
print("fib(12)={fib(12)} sum={sum}")
\'\'\');
  if (!r2.succeeded) throw StateError('Bytecode fib failed: \${r2.error}');

  final s3 = QudsSession(policy: QudsExecutionPolicy.scientific());
  final r3 = await s3.run(\'\'\'
updateProfile(name: Optional<String> = missing, bio: Optional<String?> = missing) -> String:
  n = if name.isPresent: name.value else: "(unchanged)"
  b = if bio.isPresent: (bio.value ?? "(cleared)") else: "(unchanged)"
  return "{n}:{b}"
print(updateProfile())
print(updateProfile(bio: present(null)))
print(updateProfile(name: present("Omar")))
\'\'\');
  if (!r3.succeeded) throw StateError('Optional test failed: \${r3.error}');

  final preview = previewQudsAsDart('main() -> void:\\n  print("ok")\\n');
  if (preview.errors.isNotEmpty) throw StateError('Preview failed');

  print('\${r1.printedLines.join("|")}::\${r2.printedLines.join("|")}::\${r3.printedLines.join("|")}');
}
''');

      final compileRes = await Process.run(
        Platform.resolvedExecutable,
        ['compile', 'js', '-O1', driver.path, '-o', jsOut],
      );
      expect(compileRes.exitCode, 0, reason: '${compileRes.stderr}');

      final runRes = await Process.run(
        'node',
        ['-e', "globalThis.self = globalThis; require('$jsOut');"],
      );
      expect(runRes.exitCode, 0, reason: '${runRes.stderr}');
      expect(
        '${runRes.stdout}'.trim(),
        equals(
          'Hello, World!|Total=30::fib(12)=144 sum=5050::(unchanged):(unchanged)|(unchanged):(cleared)|Omar:(unchanged)',
        ),
      );
    } finally {
      if (driver.existsSync()) driver.deleteSync();
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    }
  });
}
