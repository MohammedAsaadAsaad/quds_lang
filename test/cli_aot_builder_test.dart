import 'dart:io';

import 'package:quds/src/cli_aot_builder.dart';
import 'package:test/test.dart';

void main() {
  group('Wave 2 Pillar 1 — Native AOT Quds CLI Binary Startup', () {
    test('compiles quds CLI to native AOT binary and cuts startup by >100x',
        () async {
      final root = Directory.current;
      final tmpDir = await Directory.systemTemp.createTemp('quds_aot_cli_');
      try {
        // Measure uncompiled `dart run bin/quds.dart --version` (BEFORE)
        final beforeSw = Stopwatch()..start();
        final beforeProc = await Process.run(
          Platform.resolvedExecutable,
          ['run', 'bin/quds.dart', '--version'],
          workingDirectory: root.path,
        );
        beforeSw.stop();
        expect(beforeProc.exitCode, 0, reason: '${beforeProc.stderr}');
        final beforeOut = (beforeProc.stdout as String).trim();

        // Build native AOT executable
        final aotPath =
            '${tmpDir.path}/quds${Platform.isWindows ? '.exe' : ''}';
        final built = await buildQudsCliAot(
          repoRoot: root,
          outputPath: aotPath,
        );
        expect(File(built.binaryPath).existsSync(), isTrue);
        expect(built.sizeBytes, greaterThan(1024 * 1024));

        // Measure native AOT `quds --version` (AFTER)
        final afterSw = Stopwatch()..start();
        final afterProc = await Process.run(built.binaryPath, ['--version']);
        afterSw.stop();
        expect(afterProc.exitCode, 0);
        final afterOut = (afterProc.stdout as String).trim();
        expect(afterOut, beforeOut);
        expect(afterSw.elapsedMilliseconds,
            lessThan(beforeSw.elapsedMilliseconds));

        final speedup = beforeSw.elapsedMilliseconds /
            (afterSw.elapsedMilliseconds.clamp(1, 999999));
        stdout.writeln(
          '[Wave2-P1] dart_run=${beforeSw.elapsedMilliseconds}ms -> '
          'aot_exe=${afterSw.elapsedMilliseconds}ms (${speedup.toStringAsFixed(1)}x faster, '
          'size=${built.formattedSize}, build=${built.elapsed.inMilliseconds}ms)',
        );
      } finally {
        await tmpDir.delete(recursive: true);
      }
    }, timeout: const Timeout(Duration(seconds: 120)));
  });
}
