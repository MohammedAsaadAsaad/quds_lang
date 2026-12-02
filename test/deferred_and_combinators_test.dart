import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'QUDS-011 deferred Quds and Dart libraries + import/export combinators compile, analyze, and execute',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-deferred-comb-');
    addTearDown(() => root.deleteSync(recursive: true));

    // Provider module with multiple symbols
    final modQuds = File('${root.path}/mod.quds')..writeAsStringSync('''
alpha() -> int = 10
beta() -> int = 20
gamma() -> int = 30
''');

    // Re-export facade using show and hide combinators
    final facadeShowQuds = File('${root.path}/facade_show.quds')
      ..writeAsStringSync('export "mod.quds" show alpha, beta\n');
    final facadeHideQuds = File('${root.path}/facade_hide.quds')
      ..writeAsStringSync('export "mod.quds" hide gamma\n');

    // Deferred Quds module
    final lazyQuds = File('${root.path}/lazy_mod.quds')..writeAsStringSync('''
compute(x: int) -> int = x * 7
greet(name: String) -> String = "hi:{name}"

class LazyBox:
  value: int required
  read() -> int = value + 1
''');

    // 1) Combinator VM + JS parity program
    final combSrc = '''
use "mod.quds" show alpha, beta hide beta
use "facade_show.quds" as fs show beta
use "facade_hide.quds" as fh hide alpha

main():
  print "comb:{alpha()}:{fs.beta()}:{fh.beta()}"
''';
    final combQuds = File('${root.path}/comb_main.quds')
      ..writeAsStringSync(combSrc);

    for (final qFile in [modQuds, facadeShowQuds, facadeHideQuds, lazyQuds]) {
      final compiled = compile(qFile.readAsStringSync(), file: qFile.path);
      final dartPath = qFile.path.replaceFirst(RegExp(r'\.quds$'), '.dart');
      File(dartPath).writeAsStringSync(compiled.dart);
      writeSdkBundles(root.path, compiled);
    }

    final combCompiled = compile(combSrc, file: combQuds.path);
    final combDart = File('${root.path}/comb_main.dart')
      ..writeAsStringSync(combCompiled.dart);
    writeSdkBundles(root.path, combCompiled);

    final combAnalyze = await Process.run(
      Platform.resolvedExecutable,
      [
        'analyze',
        combDart.path,
        '${root.path}/mod.dart',
        '${root.path}/facade_show.dart',
        '${root.path}/facade_hide.dart',
      ],
    );
    expect(combAnalyze.exitCode, 0,
        reason: '${combAnalyze.stdout}${combAnalyze.stderr}');

    final combVm =
        await Process.run(Platform.resolvedExecutable, [combDart.path]);
    expect(combVm.exitCode, 0, reason: '${combVm.stdout}${combVm.stderr}');
    expect('${combVm.stdout}'.replaceAll('\r\n', '\n'), 'comb:10:20:20\n');

    final combJs = '${root.path}/comb_main.js';
    final combJsBuild = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', combDart.path, '-o', combJs],
    );
    expect(combJsBuild.exitCode, 0,
        reason: '${combJsBuild.stdout}${combJsBuild.stderr}');
    final combNode = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', combJs],
    );
    expect(combNode.exitCode, 0,
        reason: '${combNode.stdout}${combNode.stderr}');
    expect('${combNode.stdout}'.replaceAll('\r\n', '\n'), 'comb:10:20:20\n');

    // 2) Deferred Quds + deferred Dart imports (both ordering forms + combinators)
    final defSrc = '''
use "lazy_mod.quds" as lazy deferred
use "lazy_mod.quds" deferred as lazy2 show greet
use dart:math deferred as dm show sqrt

main() async:
  await lazy.loadLibrary()
  await lazy2.loadLibrary()
  await dm.loadLibrary()
  box = lazy.LazyBox(value: 8)
  print "def:{lazy.compute(6)}:{lazy2.greet("quds")}:{box.read()}:{dm.sqrt(25).toInt()}"
''';
    final defQuds = File('${root.path}/def_main.quds')
      ..writeAsStringSync(defSrc);
    final defCompiled = compile(defSrc, file: defQuds.path);
    final defDart = File('${root.path}/def_main.dart')
      ..writeAsStringSync(defCompiled.dart);
    writeSdkBundles(root.path, defCompiled);

    expect(defCompiled.dart, contains("deferred as lazy;"));
    expect(defCompiled.dart, contains("deferred as lazy2 show greet;"));
    expect(defCompiled.dart,
        contains("import 'dart:math' deferred as dm show sqrt;"));

    final defAnalyze = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', defDart.path, '${root.path}/lazy_mod.dart'],
    );
    expect(defAnalyze.exitCode, 0,
        reason: '${defAnalyze.stdout}${defAnalyze.stderr}');

    final defVm =
        await Process.run(Platform.resolvedExecutable, [defDart.path]);
    expect(defVm.exitCode, 0, reason: '${defVm.stdout}${defVm.stderr}');
    expect(
      '${defVm.stdout}'.replaceAll('\r\n', '\n'),
      'def:42:hi:quds:9:5\n',
    );

    // Also verify dart2js compiles deferred chunks cleanly
    final defJs = '${root.path}/def_main.js';
    final defJsBuild = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', defDart.path, '-o', defJs],
    );
    expect(defJsBuild.exitCode, 0,
        reason: '${defJsBuild.stdout}${defJsBuild.stderr}');
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('QUDS-011 negative diagnostics for deferred libraries & combinators',
      () {
    late Directory root;
    setUp(() {
      root = Directory.systemTemp.createTempSync('quds-deferred-neg-');
      File('${root.path}/mod.quds').writeAsStringSync('''
alpha() -> int = 1
beta() -> int = 2
class Box:
  v: int = 1
''');
      File('${root.path}/facade.quds')
          .writeAsStringSync('export "mod.quds" show alpha\n');
    });
    tearDown(() => root.deleteSync(recursive: true));

    void reject(String label, String src, String code) {
      test(label, () {
        final file = '${root.path}/app.quds';
        File(file).writeAsStringSync(src);
        expect(
          () => compile(src, file: file),
          throwsA(isA<CompilerException>().having((e) => e.code, 'code', code)),
        );
      });
    }

    reject(
      'deferred import without prefix is rejected',
      'use "mod.quds" deferred\nmain():\n  print 1\n',
      'E100',
    );
    reject(
      'loadLibrary on non-deferred import is E300',
      'use "mod.quds" as m\nmain() async:\n  await m.loadLibrary()\n',
      'E300',
    );
    reject(
      'deferred type annotation is E300',
      'use "mod.quds" deferred as m\nmain():\n  x: m.Box? = null\n  print x\n',
      'E300',
    );
    reject(
      'deferred type in is-check is E300',
      'use "mod.quds" deferred as m\nmain():\n  x: Object = 1\n  print x is m.Box\n',
      'E300',
    );
    reject(
      'deferred type as superclass is E300',
      'use "mod.quds" deferred as m\nclass Sub extends m.Box:\n  w: int = 2\nmain():\n  print 1\n',
      'E300',
    );
    reject(
      'show unknown symbol is E200',
      'use "mod.quds" show missingFn\nmain():\n  print 1\n',
      'E200',
    );
    reject(
      'accessing hidden symbol is E200',
      'use "mod.quds" hide beta\nmain():\n  print beta()\n',
      'E200',
    );
    reject(
      'accessing symbol excluded by combined show+hide is E200',
      'use "mod.quds" show alpha, beta hide beta\nmain():\n  print beta()\n',
      'E200',
    );
    reject(
      'accessing unexported symbol through facade is E200',
      'use "facade.quds"\nmain():\n  print beta()\n',
      'E200',
    );
  });
}
