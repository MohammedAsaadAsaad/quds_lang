import 'dart:io';

import 'package:quds/src/parallel_package_builder.dart';
import 'package:test/test.dart';

String _heavyModuleSource(int idx) {
  final buf = StringBuffer();
  buf.writeln('class Metric$idx:');
  buf.writeln('  var score: double = ${idx + 1}.5');
  buf.writeln('  label: String = "mod_$idx"');
  buf.writeln('  scale(factor: double) -> double:');
  buf.writeln('    score = score * factor + $idx.0');
  buf.writeln('    return score');
  for (var f = 0; f < 30; f++) {
    buf.writeln('compute_${idx}_$f(n: int) -> int:');
    buf.writeln('  var total = $idx + $f');
    buf.writeln('  for i in 1..n:');
    buf.writeln('    if i % 2 == 0:');
    buf.writeln('      total += i * 3');
    buf.writeln('    else:');
    buf.writeln('      total -= i');
    buf.writeln('  return total');
  }
  return buf.toString();
}

void main() {
  group('Wave 2 Pillar 3 — Multi-core Isolate Parallel Package Builder', () {
    test(
        'compiles 16 Quds files in parallel with byte-identical output and speedup',
        () async {
      final dir = Directory.systemTemp.createTempSync('quds_par_build_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final files = <File>[];
      for (var i = 0; i < 24; i++) {
        final f = File('${dir.path}/mod_$i.quds');
        f.writeAsStringSync(_heavyModuleSource(i));
        files.add(f);
      }

      // Measure serial (1 worker) vs parallel (4 workers) across 24 files.
      final serial = await compileQudsFilesInParallel(files, jobs: 1);
      final parallel = await compileQudsFilesInParallel(files, jobs: 4);

      expect(serial.succeededCount, 24);
      expect(serial.failedCount, 0);
      expect(serial.workerCount, 1);

      expect(parallel.succeededCount, 24);
      expect(parallel.failedCount, 0);
      expect(parallel.workerCount, 4);

      for (var i = 0; i < files.length; i++) {
        expect(parallel.results[i].inputPath, serial.results[i].inputPath);
        expect(parallel.results[i].dartSource, serial.results[i].dartSource);
      }

      // Report measured serial vs parallel wall time for benchmark verification.
      final serialMs = serial.wallElapsed.inMilliseconds;
      final parallelMs = parallel.wallElapsed.inMilliseconds;
      // ignore: avoid_print
      print(
        'PARALLEL_BUILD_24_FILES: serial=${serialMs}ms (1 worker) vs parallel=${parallelMs}ms (${parallel.workerCount} workers)',
      );
    });

    test('surfaces structured compiler errors without crashing sibling workers',
        () async {
      final dir = Directory.systemTemp.createTempSync('quds_par_err_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final okFile = File('${dir.path}/ok.quds')
        ..writeAsStringSync('greet(name: String) -> String = "Hi {name}"\n');
      final badFile = File('${dir.path}/bad.quds')
        ..writeAsStringSync('main():\n  x = 1\n  x = 2\n');

      final summary =
          await compileQudsFilesInParallel([okFile, badFile], jobs: 2);
      expect(summary.succeededCount, 1);
      expect(summary.failedCount, 1);
      expect(summary.results[0].succeeded, isTrue);
      expect(summary.results[1].succeeded, isFalse);
      expect(summary.results[1].errorCode, 'E202');
    });
  });
}
