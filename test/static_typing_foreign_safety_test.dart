import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'QUDS-014/101 closed external Dart packages enforce strict static checking without silent dynamic fallback on VM and JS',
      () async {
    final rawRoot = Directory.systemTemp.createTempSync('quds-closed-foreign-');
    addTearDown(() => rawRoot.deleteSync(recursive: true));
    final root = Directory(rawRoot.resolveSymbolicLinksSync());

    final pkgDir = Directory('${root.path}/calc_pkg/lib')
      ..createSync(recursive: true);
    File('${pkgDir.path}/calc_pkg.dart').writeAsStringSync('''
int addPair(int a, int b) => a + b;
String greet(String name) => 'hi:\$name';
class Counter {
  final int base;
  const Counter(this.base);
  int bump(int delta) => base + delta;
}
''');

    final appDir = Directory('${root.path}/app')..createSync(recursive: true);
    Directory('${appDir.path}/.dart_tool').createSync(recursive: true);
    File('${appDir.path}/pubspec.yaml').writeAsStringSync('''
name: app
version: 0.1.0
environment:
  sdk: ^3.0.0
''');
    File('${appDir.path}/.dart_tool/package_config.json').writeAsStringSync(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'calc_pkg',
            'rootUri': Uri.directory('${root.path}/calc_pkg').toString(),
            'packageUri': 'lib/',
            'languageVersion': '3.0',
          },
          {
            'name': 'app',
            'rootUri': '../',
            'packageUri': 'lib/',
            'languageVersion': '3.0',
          },
        ],
      }),
    );

    const validSrc = '''
use package:calc_pkg/calc_pkg.dart as calc

type IntMapper = (int) -> int

applyAll(items: List<int>, fn: IntMapper) -> List<int>:
  out: List<int> = []
  for x in items:
    out.add(fn(x))
  return out

acceptDynamic(x: dynamic) -> String = "{x}"

main():
  sum = calc.addPair(19, 23)
  msg = calc.greet("quds")
  c = calc.Counter(10)
  mapped = applyAll([1, 2, 3], n -> n * 2)
  empty: List<String> = []
  dyn = acceptDynamic(99)
  print "{sum}|{msg}|{c.bump(5)}|{mapped.length}|{empty.length}|{dyn}"
''';
    final mainQuds = File('${appDir.path}/main.quds')
      ..writeAsStringSync(validSrc);
    final compiled = compile(validSrc, file: mainQuds.path);
    expect(compiled.semantics.warnings, isEmpty,
        reason: compiled.semantics.warnings.map((w) => '$w').join('\n'));

    final mainDart = File('${appDir.path}/main.dart')
      ..writeAsStringSync(compiled.dart);
    writeSdkBundles(appDir.path, compiled);

    const expected = '42|hi:quds|15|3|0|99\n';
    final vm = await Process.run(Platform.resolvedExecutable, [mainDart.path]);
    expect(vm.exitCode, 0, reason: '${vm.stdout}${vm.stderr}');
    expect('${vm.stdout}'.replaceAll('\r\n', '\n'), expected);

    // Closed foreign Dart package must reject unknown prefixed symbols statically (no silent dynamic).
    expect(
      () => compile('''
use package:calc_pkg/calc_pkg.dart as calc
main():
  print calc.doesNotExist(1)
''', file: mainQuds.path),
      throwsA(isA<CompilerException>()),
    );

    // Closed foreign Dart package must reject undefined unprefixed identifiers statically.
    expect(
      () => compile('''
use package:calc_pkg/calc_pkg.dart as calc
main():
  print totallyUndefinedIdentifier
''', file: mainQuds.path),
      throwsA(isA<CompilerException>()),
    );

    // Closed foreign Dart package must reject wrong argument types statically.
    expect(
      () => compile('''
use package:calc_pkg/calc_pkg.dart as calc
main():
  print calc.addPair("bad", 2)
''', file: mainQuds.path),
      throwsA(isA<CompilerException>()),
    );
  });

  test(
      'QUDS-014/101 unresolved foreign Dart package emits explicit W301 warning instead of silent fallback',
      () {
    final compiled = compile('''
use package:nonexistent_foreign_sdk/api.dart as ext
main():
  x = ext.someWidget()
  print x
''', file: 'test/unresolved_foreign.quds');
    expect(
      compiled.semantics.warnings.any((w) => w.code == 'W301'),
      isTrue,
      reason: 'Expected W301 warning for unresolved foreign package metadata',
    );
  });

  group('QUDS-014/101 contextual inference & no unsafe implicit conversions',
      () {
    void expectReject(String src, String code) {
      expect(
        () => compile(src, file: 'test/static_neg.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', code)),
      );
    }

    test('E302 rejects empty list without contextual type', () {
      expectReject('''
main():
  xs = []
  print xs
''', 'E302');
    });

    test('E302 rejects ambiguous unannotated lambda without contextual type',
        () {
      expectReject('''
main():
  f = x -> x
  print f
''', 'E302');
    });

    test('E300 rejects unsafe implicit double-to-int and String-to-int', () {
      expectReject('''
main():
  x: int = 3.14
  print x
''', 'E300');
      expectReject('''
main():
  x: int = "42"
  print x
''', 'E300');
    });
  });
}
