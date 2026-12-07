import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'compiler.dart';
import 'source.dart';

/// Result of compiling one `.quds` file inside a parallel build worker.
class ParallelBuildFileResult {
  const ParallelBuildFileResult({
    required this.inputPath,
    required this.succeeded,
    required this.dartSource,
    required this.sourceMap,
    required this.bundles,
    required this.elapsedMs,
    this.errorCode,
    this.errorMessage,
    this.errorLine,
    this.errorColumn,
  });

  final String inputPath;
  final bool succeeded;
  final String? dartSource;
  final String? sourceMap;
  final List<(String fileName, String source)> bundles;
  final int elapsedMs;
  final String? errorCode;
  final String? errorMessage;
  final int? errorLine;
  final int? errorColumn;
}

/// Summary of compiling a batch of `.quds` files across parallel Dart Isolates.
class ParallelBuildSummary {
  const ParallelBuildSummary({
    required this.results,
    required this.workerCount,
    required this.wallElapsed,
  });

  final List<ParallelBuildFileResult> results;
  final int workerCount;
  final Duration wallElapsed;

  int get succeededCount => results.where((r) => r.succeeded).length;
  int get failedCount => results.where((r) => !r.succeeded).length;
}

/// Compiles [inputFiles] concurrently across up to [jobs] Dart Isolates.
///
/// When [jobs] is `null` or `<= 0`, defaults to `Platform.numberOfProcessors`
/// clamped to `[1, inputFiles.length]`.
Future<ParallelBuildSummary> compileQudsFilesInParallel(
  List<File> inputFiles, {
  int? jobs,
  bool sourceMap = true,
  Map<String, String> sdkDirectoryByPath = const {},
}) async {
  final wall = Stopwatch()..start();
  if (inputFiles.isEmpty) {
    wall.stop();
    return ParallelBuildSummary(
      results: const [],
      workerCount: 0,
      wallElapsed: wall.elapsed,
    );
  }

  final requested =
      (jobs == null || jobs <= 0) ? Platform.numberOfProcessors : jobs;
  final workerCount = requested.clamp(1, inputFiles.length);

  if (workerCount == 1) {
    final results = <ParallelBuildFileResult>[];
    for (final file in inputFiles) {
      results.add(_compileSingleFile(
        file.path,
        sourceMap,
        sdkDirectoryByPath[file.path],
      ));
    }
    wall.stop();
    return ParallelBuildSummary(
      results: results,
      workerCount: 1,
      wallElapsed: wall.elapsed,
    );
  }

  // Partition files round-robin across worker isolates so heavy files spread evenly.
  final chunks = List.generate(workerCount, (_) => <(String, String?)>[]);
  for (var i = 0; i < inputFiles.length; i++) {
    final p = inputFiles[i].path;
    chunks[i % workerCount].add((p, sdkDirectoryByPath[p]));
  }

  final futures = <Future<List<ParallelBuildFileResult>>>[];
  for (final chunk in chunks) {
    futures.add(Isolate.run(() => _compileChunk(chunk, sourceMap)));
  }

  final chunkResults = await Future.wait(futures);
  final byPath = <String, ParallelBuildFileResult>{};
  for (final list in chunkResults) {
    for (final item in list) {
      byPath[item.inputPath] = item;
    }
  }
  final ordered = [for (final f in inputFiles) byPath[f.path]!];
  wall.stop();
  return ParallelBuildSummary(
    results: ordered,
    workerCount: workerCount,
    wallElapsed: wall.elapsed,
  );
}

List<ParallelBuildFileResult> _compileChunk(
  List<(String, String?)> items,
  bool sourceMap,
) {
  return [
    for (final (p, sdkDir) in items) _compileSingleFile(p, sourceMap, sdkDir),
  ];
}

ParallelBuildFileResult _compileSingleFile(
  String path,
  bool sourceMap,
  String? sdkDirectory,
) {
  final sw = Stopwatch()..start();
  try {
    final src = File(path).readAsStringSync();
    var res = compile(src, file: path);
    if (sdkDirectory != null &&
        sdkDirectory.isNotEmpty &&
        res.bundles.isNotEmpty) {
      res = relocateGeneratedLibraries(res, sdkDirectory);
    }
    sw.stop();
    return ParallelBuildFileResult(
      inputPath: path,
      succeeded: true,
      dartSource: res.dart,
      sourceMap: sourceMap ? res.sourceMap : null,
      bundles: [for (final b in res.bundles) (b.fileName, b.source)],
      elapsedMs: sw.elapsedMilliseconds,
    );
  } on CompilerException catch (err) {
    sw.stop();
    return ParallelBuildFileResult(
      inputPath: path,
      succeeded: false,
      dartSource: null,
      sourceMap: null,
      bundles: const [],
      elapsedMs: sw.elapsedMilliseconds,
      errorCode: err.code,
      errorMessage: err.message,
      errorLine: err.span.line,
      errorColumn: err.span.column,
    );
  } catch (err) {
    sw.stop();
    return ParallelBuildFileResult(
      inputPath: path,
      succeeded: false,
      dartSource: null,
      sourceMap: null,
      bundles: const [],
      elapsedMs: sw.elapsedMilliseconds,
      errorCode: 'E000',
      errorMessage: '$err',
    );
  }
}
