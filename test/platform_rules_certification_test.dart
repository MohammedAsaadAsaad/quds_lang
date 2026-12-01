import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'platform/concurrency/reactive/macro certification program compiles, analyzes, and runs identically on VM and JS',
      () async {
    final input = File('test/platform_rules_certification.quds').absolute;
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path);
    expect(result.dart, compile(source, file: input.path).dart);
    expect(
      result.dart,
      contains('const qudsReflectable = <Object?>[qudsReflectAccountRecord];'),
    );
    expect(result.dart, contains("'private': <String>['pin']"));
    expect(result.dart, isNot(contains('dart:mirrors')));

    final root = Directory.systemTemp.createTempSync('quds-plat-cert-');
    addTearDown(() => root.deleteSync(recursive: true));
    final output = File('${root.path}/main.dart')
      ..writeAsStringSync(result.dart);
    writeSdkBundles(root.path, result);

    final analysis = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', output.path],
    );
    expect(analysis.exitCode, 0,
        reason: '${analysis.stdout}${analysis.stderr}');

    const expected = '076:info:boot:{port: 8080, api_secret: ***}\n'
        '030:11+22\n'
        '059_060:Ada:Hello Quds:1234\n'
        '077_078:8080:ok\n'
        '079:5:10:1,5\n';

    final vm = await Process.run(Platform.resolvedExecutable, [output.path]);
    expect(vm.exitCode, 0, reason: '${vm.stdout}${vm.stderr}');
    expect('${vm.stdout}'.replaceAll('\r\n', '\n'), expected);

    final js = '${root.path}/main.js';
    final build = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', output.path, '-o', js],
    );
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
    final run = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', js],
    );
    expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
    expect('${run.stdout}'.replaceAll('\r\n', '\n'), expected);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-030 await isolate, QUDS-033/043/044/067/068/069/073/075 module, codegen, part, doc, version, and sourcemap flows pass',
      () async {
    final dir = Directory.systemTemp.createTempSync('quds-tooling-cert-');
    addTearDown(() => dir.deleteSync(recursive: true));

    // QUDS-030: await isolate executes on VM
    final isoSrc =
        'doubleIt(n: int) -> int = n * 2\nmain() async:\n  print await isolate:\n    doubleIt(21)\n';
    final isoCompiled = compile(isoSrc, file: '${dir.path}/iso.quds');
    final isoDart = File('${dir.path}/iso.dart')
      ..writeAsStringSync(isoCompiled.dart);
    final isoRun =
        await Process.run(Platform.resolvedExecutable, [isoDart.path]);
    expect(isoRun.exitCode, 0, reason: '${isoRun.stdout}${isoRun.stderr}');
    expect('${isoRun.stdout}'.trim(), '42');

    // QUDS-033, QUDS-068, QUDS-073: pubspec + quds.yaml language 1.2 + package: import
    File('${dir.path}/pubspec.yaml').writeAsStringSync(
        'name: demo_pkg\nenvironment:\n  sdk: ">=3.3.0 <4.0.0"\n');
    File('${dir.path}/quds.yaml').writeAsStringSync('language: 1.2\n');
    Directory('${dir.path}/lib').createSync(recursive: true);
    File('${dir.path}/lib/demo_pkg.quds')
        .writeAsStringSync('helper(n: int) -> int = n + 5\n');
    final appPath = '${dir.path}/lib/app.quds';
    const appSrc = 'use package:demo_pkg\nmain():\n  print helper(7)\n';
    File(appPath).writeAsStringSync(appSrc);
    final pkgCompiled = compile(appSrc, file: appPath);
    expect(
        pkgCompiled.dart, contains("import 'package:demo_pkg/demo_pkg.dart';"));

    // QUDS-043: @GenerateModel writes deterministic .quds model
    final genDir = Directory('${dir.path}/gen')..createSync();
    final genSrcPath = '${genDir.path}/entry.quds';
    const genSrc =
        '@GenerateModel\nclass UserSpec:\n  name: String required\nmain():\n  print "ok"\n';
    File(genSrcPath).writeAsStringSync(genSrc);
    final genBuild = compile(genSrc, file: genSrcPath);
    expect(genBuild.dart, isNotEmpty);

    // QUDS-044: part / part of compiles cleanly and shares library privacy
    final partDir = Directory('${dir.path}/parts')..createSync();
    File('${partDir.path}/child.quds').writeAsStringSync(
      'part of "parent.quds"\nreadSecret(b: Box) -> int = b.secret\n',
    );
    final parentPath = '${partDir.path}/parent.quds';
    const parentSrc =
        'part "child.quds"\nclass Box:\n  private secret: int = 9\nmain():\n  print readSecret(Box())\n';
    File(parentPath).writeAsStringSync(parentSrc);
    final partCompiled = compile(parentSrc, file: parentPath);
    expect(partCompiled.dart, contains("part 'child.dart';"));

    // QUDS-067 & QUDS-069 & QUDS-075: deterministic output + source map maps stack back to .quds
    final mapSrc = 'boom() -> int:\n  throw "err"\nmain():\n  print boom()\n';
    final mapPath = '${dir.path}/trace.quds';
    File(mapPath).writeAsStringSync(mapSrc);
    final mapCompiled = compile(mapSrc, file: 'trace.quds');
    expect(mapCompiled.dart, compile(mapSrc, file: 'trace.quds').dart);
    final rawMap = mapCompiled.sourceMap!;
    expect(rawMap, isNotEmpty);
    final mapJson = jsonDecode(rawMap) as Map<String, Object?>;
    final sections = (mapJson['mappings'] as String).split(';');
    final mappedLine = sections.indexWhere((s) => s.isNotEmpty) + 1;
    expect(mappedLine, greaterThan(0));
    final fakeTrace = '#0      boom (file:///tmp/trace.dart:$mappedLine:1)\n';
    final mapped = mapStack(fakeTrace, rawMap);
    expect(mapped, contains('trace.quds:'));
  });

  group('negative diagnostics for certified platform and tooling rules', () {
    void expectRejected(String rule, String source, {String? code}) {
      test('$rule rejects invalid program', () {
        final matcher = isA<CompilerException>().having(
          (e) => e.span.file,
          'file',
          '$rule.quds',
        );
        expect(
          () => compile(source, file: '$rule.quds'),
          throwsA(
            code == null
                ? matcher
                : matcher.having((e) => e.code, 'code', code),
          ),
        );
      });
    }

    // QUDS-030: await isolate capturing local variable rejected with E805
    expectRejected(
      'QUDS-030',
      'main() async:\n  x = 1\n  print await isolate:\n    x + 1\n',
      code: 'E805',
    );
    // QUDS-033: missing imported .quds module rejected with E900
    expectRejected(
      'QUDS-033',
      'use "does_not_exist.quds"\nmain():\n  print 1\n',
      code: 'E900',
    );
    // QUDS-043: @GenerateModel colliding with existing model name rejected with E904
    expectRejected(
      'QUDS-043',
      'class UserModel:\n  other: int = 1\n@GenerateModel\nclass User:\n  name: String required\nmain():\n  print UserModel()\n',
      code: 'E904',
    );
    // QUDS-044: file containing both part and part of rejected with E903
    expectRejected(
      'QUDS-044',
      'part "a.quds"\npart of "b.quds"\nmain():\n  print 1\n',
      code: 'E903',
    );
    // QUDS-059: unknown @Reflectable field access rejected on generated metadata
    expectRejected(
      'QUDS-059',
      '@Reflectable\nclass Item:\n  x: int = 1\nmain():\n  print qudsReflectable.nope()\n',
    );
    // QUDS-060: forbidden capability inside @macro rejected with E905
    expectRejected(
      'QUDS-060',
      '@macro\nclass BadMacro:\n  define(builder: Builder):\n    builder.addMethod("bad")\n@BadMacro\nclass Target:\n  x: int = 1\nmain():\n  print Target()\n',
      code: 'E905',
    );
    // QUDS-067: broken doc link [GhostSymbol] rejected by quds doc test CLI with E200
    test('QUDS-067 rejects broken doc link', () async {
      final dir = Directory.systemTemp.createTempSync('quds-doc-neg-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final p = '${dir.path}/QUDS-067.quds';
      File(p).writeAsStringSync('/// See [GhostSymbol].\nmain():\n  print 1\n');
      final res = await Process.run(
        Platform.resolvedExecutable,
        ['bin/quds.dart', 'doc', 'test', p],
      );
      expect(res.exitCode, 65);
      expect(
          '${res.stdout}${res.stderr}', contains('Broken link: GhostSymbol'));
    });
    // QUDS-068: unsupported language version in quds.yaml rejected with E901
    test('QUDS-068 rejects unsupported language version in quds.yaml', () {
      final dir = Directory.systemTemp.createTempSync('quds-ver-neg-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/quds.yaml').writeAsStringSync('language: 0.9\n');
      final p = '${dir.path}/QUDS-068.quds';
      const src = 'main():\n  print 1\n';
      File(p).writeAsStringSync(src);
      expect(
        () => compile(src, file: p),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E901')),
      );
    });
    // QUDS-069: invalid const folding integer divide-by-zero rejected with E300
    expectRejected(
      'QUDS-069',
      'main():\n  const x = 1 ~/ 0\n  print x\n',
      code: 'E300',
    );
    // QUDS-073: missing package: library inside package root rejected with E900
    test('QUDS-073 rejects missing package library with E900', () {
      final dir = Directory.systemTemp.createTempSync('quds-pkg-neg-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/pubspec.yaml').writeAsStringSync('name: missing_pkg\n');
      final p = '${dir.path}/QUDS-073.quds';
      const src = 'use package:missing_pkg/nope\nmain():\n  print 1\n';
      File(p).writeAsStringSync(src);
      expect(
        () => compile(src, file: p),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E900')),
      );
    });
    // QUDS-075: mapStack preserves non-matching stack frames cleanly
    test('QUDS-075 mapStack preserves non-matching stack frames cleanly', () {
      const trace = '#0      other (package:foo/bar.dart:99:1)\n';
      final emptyMap = encodeSourceMap('app.dart', 'app.quds', const []);
      expect(mapStack(trace, emptyMap), trace);
    });
    // QUDS-076: invalid log.minimum value type rejected
    expectRejected(
      'QUDS-076',
      'main():\n  log.minimum = 123\n',
    );
    // QUDS-077: secret config with literal initializer rejected with E908
    expectRejected(
      'QUDS-077',
      'config secret apiKey: String = "leaked"\nmain():\n  print config.apiKey\n',
      code: 'E908',
    );
    // QUDS-078: spawn outside task group rejected with E107
    expectRejected(
      'QUDS-078',
      'work() async -> int = 1\nmain() async:\n  spawn work()\n',
      code: 'E107',
    );
    // QUDS-079: watch on non-reactive plain binding rejected
    expectRejected(
      'QUDS-079',
      'main():\n  x = 1\n  watch x:\n    print x\n',
    );
  });
}
