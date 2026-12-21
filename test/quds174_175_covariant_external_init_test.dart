import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('quds test passes QUDS-174/175 conformance suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/quds174_175_covariant_external_init.quds'],
      workingDirectory: Directory.current.path,
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-174/175 compiles cleanly with --fatal-infos and matches interpreter parity',
      () async {
    const source = '''
class Animal:
  name: String
  covariant var buddy: Animal? = null

  chase(covariant target: Animal) -> String:
    return "{name}:{target.name}"

class Mouse extends Animal:
  init(super.name)

class Cat extends Animal:
  init(super.name)

  chase(target: Mouse) -> String:
    return "cat:{name}:{target.name}"

class ConstVec:
  x: int
  y: int

  const init(x: int, y: int):
    assert x >= 0
    this.x = x * 2
    this.y = y + 10

class ScaledNode:
  code: int
  var count: int = 0

  init(code: int):
    this.code = code * 3
    count = code + 1

main():
  c = Cat("Tom")
  m = Mouse("Jerry")
  a: Animal = c
  a.buddy = m
  print a.chase(m)
  print a.buddy?.name
  const v = ConstVec(4, 5)
  print v.x
  print v.y
  n = ScaledNode(6)
  print n.code
  print n.count
''';

    final temp = await Directory.systemTemp.createTemp('quds174-batch2-');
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
        'cat:Tom:Jerry',
        'Jerry',
        '8',
        '15',
        '18',
        '7',
      ];
      final compiledLines = (compiled.stdout as String)
          .trim()
          .split('\n')
          .map((l) => l.trim())
          .toList();
      expect(compiledLines, expectedLines);

      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.error, isNull, reason: '${interp.error}');
      expect(interp.printedLines, expectedLines);
    } finally {
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-174 external FFI Struct and external declarations pass --fatal-infos',
      () async {
    const ffiSource = '''
use dart:ffi as ffi

final class NativeVec2 extends ffi.Struct:
  @ffi.Float()
  external var x: double

  @ffi.Float()
  external var y: double

class NativeBridge:
  external var handle: int
  external property width: int:
    get
    set
  external init(handle: int)
  external factory init fromRaw(raw: int)
  external ping(code: int) -> int

external nativePing(value: int) -> int

main():
  print "ffi-ready"
''';

    final dart = compile(ffiSource).dart;
    expect(dart, contains('@ffi.Float()'));
    expect(dart, contains('external double x;'));
    expect(dart, contains('external double y;'));
    expect(dart, contains('external int handle;'));
    expect(dart, contains('external int get width;'));
    expect(dart, contains('external set width(int value);'));
    expect(dart, contains('external NativeBridge(int handle);'));
    expect(dart, contains('external factory NativeBridge.fromRaw(int raw);'));
    expect(dart, contains('external int ping(int '));
    expect(dart, contains('external int nativePing(int '));

    final temp = await Directory.systemTemp.createTemp('quds174-ffi-');
    try {
      final file = File('${temp.path}/ffi_test.quds');
      await file.writeAsString(ffiSource);
      final analyze = await Process.run(
        Platform.resolvedExecutable,
        [_qudsBin, 'analyze', '--fatal-infos', file.path],
        workingDirectory: temp.path,
      );
      expect(analyze.exitCode, 0,
          reason: '${analyze.stdout}\n${analyze.stderr}');
    } finally {
      await temp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('QUDS-174 external function reports runtime error in interpreter',
      () async {
    const src = '''
external nativeAdd(a: int, b: int) -> int
nativeAdd(1, 2)
''';
    final session = QudsSession();
    final res = await session.run(src);
    expect(res.error, isNotNull);
    expect('${res.error}', contains('External function'));
  });

  test('QUDS-174/175 compile-time error rejections', () {
    // covariant on top-level function parameter
    expect(
      () => compile('''
bad(covariant x: int) -> int = x
'''),
      throwsA(isA<CompilerException>()),
    );

    // covariant on static method parameter
    expect(
      () => compile('''
class A:
  static bad(covariant x: int) -> int = x
'''),
      throwsA(isA<CompilerException>()),
    );

    // covariant on immutable field
    expect(
      () => compile('''
class A:
  covariant x: int = 1
'''),
      throwsA(isA<CompilerException>()),
    );

    // external function with body
    expect(
      () => compile('''
external bad(x: int) -> int:
  return x
'''),
      throwsA(isA<CompilerException>()),
    );

    // external field with initializer
    expect(
      () => compile('''
class A:
  external var x: int = 1
'''),
      throwsA(isA<CompilerException>()),
    );

    // const init with runtime statement
    expect(
      () => compile('''
class A:
  x: int
  const init(x: int):
    this.x = x
    print x
'''),
      throwsA(isA<CompilerException>()),
    );
  });
}
