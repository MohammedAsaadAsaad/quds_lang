import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/compile_bundle_writer.dart';
import 'package:test/test.dart';

void main() {
  group('Pillar 3 — Native exe & WasmGC compilation targets', () {
    test('formatArtifactSize formats bytes, KB, and MB cleanly', () {
      expect(formatArtifactSize(512), '512 B');
      expect(formatArtifactSize(1536), '1.5 KB');
      expect(formatArtifactSize(2 * 1024 * 1024), '2.00 MB');
    });

    test('compiles Quds program to standalone native exe and WasmGC + HTML',
        () async {
      const qudsSource = '''
main():
  var sum = 0
  for i in 1..200001:
    sum = sum + (i * 3 - 1)
  print(sum)
''';
      final tempDir = await Directory.systemTemp.createTemp('quds_compile_p3_');
      try {
        final compiled = compile(qudsSource);
        for (final bundle in compiled.bundles) {
          final bFile = File('${tempDir.path}/${bundle.fileName}');
          await bFile.parent.create(recursive: true);
          await bFile.writeAsString(bundle.source);
        }
        final dartFile = File('${tempDir.path}/bench.dart');
        await dartFile.writeAsString(compiled.dart);

        // 1. Native AOT executable (`dart compile exe`)
        final exePath = '${tempDir.path}/bench.exe';
        final exeBuildSw = Stopwatch()..start();
        final exeBuild = await Process.run(
          Platform.resolvedExecutable,
          ['compile', 'exe', dartFile.path, '-o', exePath],
        );
        exeBuildSw.stop();
        expect(exeBuild.exitCode, 0,
            reason: 'exe build stderr: ${exeBuild.stderr}');
        final exeFile = File(exePath);
        expect(exeFile.existsSync(), isTrue);
        final exeBytes = exeFile.lengthSync();
        expect(exeBytes, greaterThan(100000));

        // Execute native binary and measure wall time
        final exeRunSw = Stopwatch()..start();
        final exeRun = await Process.run(exePath, const []);
        exeRunSw.stop();
        expect(exeRun.exitCode, 0);
        expect((exeRun.stdout as String).trim(), '60000700002');

        // 2. WebAssembly GC (`dart compile wasm`) + HTML harness
        final wasmPath = '${tempDir.path}/bench.wasm';
        final wasmBuildSw = Stopwatch()..start();
        final wasmBuild = await Process.run(
          Platform.resolvedExecutable,
          ['compile', 'wasm', dartFile.path, '-o', wasmPath],
        );
        wasmBuildSw.stop();
        expect(wasmBuild.exitCode, 0,
            reason: 'wasm build stderr: ${wasmBuild.stderr}');
        final wasmFile = File(wasmPath);
        final mjsFile = File('${tempDir.path}/bench.mjs');
        expect(wasmFile.existsSync(), isTrue);
        expect(mjsFile.existsSync(), isTrue);
        final wasmBytes = wasmFile.lengthSync();
        expect(wasmBytes, greaterThan(1000));

        final htmlFile = writeWasmHtmlHarness(wasmPath);
        expect(htmlFile.existsSync(), isTrue);
        final htmlText = htmlFile.readAsStringSync();
        expect(htmlText, contains('bench.wasm'));
        expect(htmlText, contains('bench.mjs'));
        expect(htmlText, contains('WebAssembly.compileStreaming'));

        // 3. Compare with interpreter on exact same program
        final session = QudsSession();
        final interpSw = Stopwatch()..start();
        final interpRes = await session.run('$qudsSource\nmain()\n');
        interpSw.stop();
        await session.dispose();
        expect(interpRes.succeeded, isTrue);
        expect(interpRes.printedLines.last.trim(), '60000700002');

        // Emit measured metrics for benchmark record
        stdout.writeln(
          '[Pillar3] exe=${formatArtifactSize(exeBytes)} '
          'build=${exeBuildSw.elapsedMilliseconds}ms '
          'run=${exeRunSw.elapsedMilliseconds}ms | '
          'wasm=${formatArtifactSize(wasmBytes)} '
          'build=${wasmBuildSw.elapsedMilliseconds}ms | '
          'interp=${interpSw.elapsedMilliseconds}ms',
        );
      } finally {
        await tempDir.delete(recursive: true);
      }
    }, timeout: const Timeout(Duration(seconds: 90)));
  });
}
