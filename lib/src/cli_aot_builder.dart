import 'dart:io';

import 'compile_bundle_writer.dart';

/// Result of compiling the Quds CLI entry point into a native AOT executable.
class QudsCliAotBuildResult {
  const QudsCliAotBuildResult({
    required this.binaryPath,
    required this.sizeBytes,
    required this.elapsed,
  });

  final String binaryPath;
  final int sizeBytes;
  final Duration elapsed;

  String get formattedSize => formatArtifactSize(sizeBytes);
}

/// Returns the default cached AOT CLI binary path under `.dart_tool/quds/bin/`.
String defaultAotCliBinaryPath(Directory repoRoot, {String name = 'quds'}) {
  final ext = Platform.isWindows ? '.exe' : '';
  return '${repoRoot.path}${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}quds${Platform.pathSeparator}bin${Platform.pathSeparator}$name$ext';
}

/// Compiles `bin/<name>.dart` into a standalone native AOT executable using
/// `dart compile exe` so subsequent `quds` invocations start in ~30–50ms
/// instead of recompiling 120K lines of Dart (~20–25s via `dart run`).
Future<QudsCliAotBuildResult> buildQudsCliAot({
  required Directory repoRoot,
  String entryScript = 'bin/quds.dart',
  String? outputPath,
  String? dartExecutable,
}) async {
  final dart = dartExecutable ?? Platform.resolvedExecutable;
  final entryFile =
      File('${repoRoot.path}${Platform.pathSeparator}$entryScript');
  if (!entryFile.existsSync()) {
    throw FileSystemException('CLI entry script not found', entryFile.path);
  }
  final outPath = outputPath ??
      defaultAotCliBinaryPath(
        repoRoot,
        name: entryScript.endsWith('qweb.dart') ? 'qweb' : 'quds',
      );
  final outFile = File(outPath);
  outFile.parent.createSync(recursive: true);

  final args = <String>['compile', 'exe'];
  final pubspecFile =
      File('${repoRoot.path}${Platform.pathSeparator}pubspec.yaml');
  if (pubspecFile.existsSync()) {
    final m = RegExp(r'^version:\s*(\S+)', multiLine: true)
        .firstMatch(pubspecFile.readAsStringSync());
    if (m != null) {
      args.add('-Dquds.version=${m.group(1)}');
    }
  }
  args.addAll([entryFile.path, '-o', outFile.path]);

  final sw = Stopwatch()..start();
  final proc = await Process.run(
    dart,
    args,
    workingDirectory: repoRoot.path,
  );
  sw.stop();
  if (proc.exitCode != 0) {
    throw ProcessException(
      dart,
      args,
      'AOT CLI compilation failed:\n${proc.stderr}\n${proc.stdout}',
      proc.exitCode,
    );
  }
  return QudsCliAotBuildResult(
    binaryPath: outFile.path,
    sizeBytes: outFile.lengthSync(),
    elapsed: sw.elapsed,
  );
}

/// Resolves the fastest available invocation for the Quds CLI inside [repoRoot].
///
/// Prefers the precompiled native AOT binary when present and newer than
/// `bin/quds.dart`; falls back to `[dartExecutable, 'run', 'bin/quds.dart']`.
List<String> resolveFastQudsCliInvocation(
  Directory repoRoot, {
  String? dartExecutable,
}) {
  final aotFile = File(defaultAotCliBinaryPath(repoRoot));
  final entryFile = File(
      '${repoRoot.path}${Platform.pathSeparator}bin${Platform.pathSeparator}quds.dart');
  if (aotFile.existsSync() && entryFile.existsSync()) {
    final aotMtime = aotFile.lastModifiedSync();
    final entryMtime = entryFile.lastModifiedSync();
    if (!aotMtime.isBefore(entryMtime)) {
      return [aotFile.path];
    }
  }
  return [
    dartExecutable ?? Platform.resolvedExecutable,
    'run',
    entryFile.path,
  ];
}
