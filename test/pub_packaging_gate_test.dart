import 'dart:io';

import 'package:test/test.dart';

String get _qudsBin => File('bin/quds.dart').absolute.path;

Future<ProcessResult> _runQuds(List<String> args, {required String cwd}) =>
    Process.run(Platform.resolvedExecutable, [_qudsBin, ...args],
        workingDirectory: cwd);

Future<ProcessResult> _pubGet(String cwd) async {
  final offline = await Process.run(
      Platform.resolvedExecutable, ['pub', 'get', '--offline'],
      workingDirectory: cwd);
  if (offline.exitCode == 0) return offline;
  return Process.run(Platform.resolvedExecutable, ['pub', 'get'],
      workingDirectory: cwd);
}

void main() {
  test(
      'QUDS-071 dual .quds + generated .dart package passes pub publish --dry-run (0 warnings) and runs in Dart-only (VM+JS) and Quds consumers',
      () async {
    final rawRoot = Directory.systemTemp.createTempSync('quds-pub-gate-');
    addTearDown(() => rawRoot.deleteSync(recursive: true));
    final root = Directory(rawRoot.resolveSymbolicLinksSync());

    // 1. Create a realistic publishable Quds library package.
    final pkgDir = Directory('${root.path}/quds_calc_pkg')
      ..createSync(recursive: true);
    Directory('${pkgDir.path}/lib/src').createSync(recursive: true);
    File('${pkgDir.path}/pubspec.yaml').writeAsStringSync('''
name: quds_calc_pkg
description: >-
  Deterministic dual-published Quds and Dart calculation utilities package
  demonstrating zero-compiler Dart consumer compatibility.
version: 1.0.0
repository: https://github.com/MohammedAsaadAsaad/quds_lang
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
    File('${pkgDir.path}/LICENSE').writeAsStringSync(
        'MIT License\n\nCopyright (c) 2026 Quds Contributors\n');
    File('${pkgDir.path}/README.md').writeAsStringSync(
        '# quds_calc_pkg\n\nDual-published Quds and Dart package.\n');
    File('${pkgDir.path}/CHANGELOG.md')
        .writeAsStringSync('## 1.0.0\n\n- Initial stable release.\n');

    File('${pkgDir.path}/lib/src/math_helper.quds').writeAsStringSync('''
scale(value: int, factor: int = 2) -> int = value * factor
''');
    File('${pkgDir.path}/lib/quds_calc_pkg.quds').writeAsStringSync('''
use "src/math_helper.quds"

class InvoiceTotal:
  subtotal: int required
  tax: int = 0
  grandTotal() -> int = subtotal + tax

computeScaled(base: int, bonus: int = 5) -> int = scale(base, factor: 3) + bonus
''');

    // Run quds build --package and verify deterministic re-run.
    final build1 =
        await _runQuds(['build', '--package', pkgDir.path], cwd: pkgDir.path);
    expect(build1.exitCode, 0, reason: '${build1.stdout}\n${build1.stderr}');
    final generatedMain = File('${pkgDir.path}/lib/quds_calc_pkg.dart');
    final generatedHelper = File('${pkgDir.path}/lib/src/math_helper.dart');
    expect(generatedMain.existsSync(), isTrue);
    expect(generatedHelper.existsSync(), isTrue);
    final firstBytes = generatedMain.readAsStringSync();
    expect(firstBytes, isNot(contains('package:quds')));

    final build2 =
        await _runQuds(['build', '--package', pkgDir.path], cwd: pkgDir.path);
    expect(build2.exitCode, 0, reason: '${build2.stdout}\n${build2.stderr}');
    expect('${build2.stdout}', contains('Unchanged'));
    expect(generatedMain.readAsStringSync(), firstBytes);

    // Run dart pub get + dart pub publish --dry-run -> MUST pass with 0 warnings
    // and include both .quds sources and generated .dart files.
    final pkgPubGet = await _pubGet(pkgDir.path);
    expect(pkgPubGet.exitCode, 0,
        reason: '${pkgPubGet.stdout}\n${pkgPubGet.stderr}');
    final dryRun = await Process.run(
      Platform.resolvedExecutable,
      ['pub', 'publish', '--dry-run'],
      workingDirectory: pkgDir.path,
    );
    final dryOutput = '${dryRun.stdout}\n${dryRun.stderr}';
    expect(dryRun.exitCode, 0, reason: dryOutput);
    expect(dryOutput, contains('Package has 0 warnings.'));
    expect(dryOutput, contains('quds_calc_pkg.quds'));
    expect(dryOutput, contains('quds_calc_pkg.dart'));

    // 2. Pure Dart-only consumer (NO Quds compiler dependency) runs on VM and JS!
    final dartConsumer = Directory('${root.path}/dart_only_consumer')
      ..createSync(recursive: true);
    Directory('${dartConsumer.path}/bin').createSync(recursive: true);
    File('${dartConsumer.path}/pubspec.yaml').writeAsStringSync('''
name: dart_only_consumer
publish_to: none
version: 0.1.0
environment:
  sdk: '>=3.3.0 <4.0.0'
dependencies:
  quds_calc_pkg:
    path: ../quds_calc_pkg
''');
    File('${dartConsumer.path}/bin/main.dart').writeAsStringSync('''
import 'package:quds_calc_pkg/quds_calc_pkg.dart';

void main() {
  final inv = InvoiceTotal(subtotal: 100, tax: 15);
  final scaled = computeScaled(10, 7);
  print('dart-consumer:\${inv.grandTotal()}:\$scaled');
}
''');
    final consumerGet = await _pubGet(dartConsumer.path);
    expect(consumerGet.exitCode, 0,
        reason: '${consumerGet.stdout}\n${consumerGet.stderr}');
    final consumerAnalyze = await Process.run(
      Platform.resolvedExecutable,
      ['analyze'],
      workingDirectory: dartConsumer.path,
    );
    expect(consumerAnalyze.exitCode, 0,
        reason: '${consumerAnalyze.stdout}\n${consumerAnalyze.stderr}');
    final consumerVm = await Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/main.dart'],
      workingDirectory: dartConsumer.path,
    );
    expect(consumerVm.exitCode, 0,
        reason: '${consumerVm.stdout}\n${consumerVm.stderr}');
    expect('${consumerVm.stdout}'.trim(), 'dart-consumer:115:37');

    final jsOut = '${dartConsumer.path}/main.js';
    final consumerJsBuild = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', 'bin/main.dart', '-o', jsOut],
      workingDirectory: dartConsumer.path,
    );
    expect(consumerJsBuild.exitCode, 0,
        reason: '${consumerJsBuild.stdout}\n${consumerJsBuild.stderr}');
    final consumerNode = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', jsOut],
    );
    expect(consumerNode.exitCode, 0,
        reason: '${consumerNode.stdout}\n${consumerNode.stderr}');
    expect('${consumerNode.stdout}'.trim(), 'dart-consumer:115:37');

    // 3. Quds consumer imports `use package:quds_calc_pkg` cleanly.
    final qudsConsumer = Directory('${root.path}/quds_consumer')
      ..createSync(recursive: true);
    Directory('${qudsConsumer.path}/bin').createSync(recursive: true);
    File('${qudsConsumer.path}/pubspec.yaml').writeAsStringSync('''
name: quds_consumer
version: 0.1.0
environment:
  sdk: '>=3.3.0 <4.0.0'
dependencies:
  quds_calc_pkg:
    path: ../quds_calc_pkg
''');
    File('${qudsConsumer.path}/bin/app.quds').writeAsStringSync('''
use package:quds_calc_pkg

main():
  inv = InvoiceTotal(subtotal: 40, tax: 2)
  print "quds-consumer:{inv.grandTotal()}:{computeScaled(4)}"
''');
    final qGet = await _pubGet(qudsConsumer.path);
    expect(qGet.exitCode, 0, reason: '${qGet.stdout}\n${qGet.stderr}');
    final qRun =
        await _runQuds(['run', 'bin/app.quds'], cwd: qudsConsumer.path);
    expect(qRun.exitCode, 0, reason: '${qRun.stdout}\n${qRun.stderr}');
    expect('${qRun.stdout}'.trim(), 'quds-consumer:42:17');

    // 4. Negative safety check: refuses to overwrite hand-written .dart file.
    File('${pkgDir.path}/lib/handwritten.quds')
        .writeAsStringSync('val() -> int = 1\n');
    File('${pkgDir.path}/lib/handwritten.dart')
        .writeAsStringSync('// hand-written Dart file\nint val() => 99;\n');
    final refused =
        await _runQuds(['build', '--package', pkgDir.path], cwd: pkgDir.path);
    expect(refused.exitCode, 73,
        reason: '${refused.stdout}\n${refused.stderr}');
    expect('${refused.stderr}', contains('Refusing to overwrite'));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
