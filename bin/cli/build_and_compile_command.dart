part of '../quds.dart';

// Bump when previously generated Dart cannot satisfy the current lowering ABI.
const _generatedAbi = 'provider-defaults-v16';

final _watched = <String>{};

final _compiledHash = <String, String>{};

Future<void> _build(List<String> arguments) async {
  int? jobs;
  final filtered = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--jobs' || arg == '-j') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg (expected integer or "auto").');
        exitCode = 64;
        return;
      }
      final raw = arguments[++i];
      if (raw == 'auto') {
        jobs = 0;
      } else {
        final parsed = int.tryParse(raw);
        if (parsed == null || parsed < 1) {
          stderr.writeln('Invalid --jobs value: $raw');
          exitCode = 64;
          return;
        }
        jobs = parsed;
      }
    } else if (arg.startsWith('--jobs=')) {
      final raw = arg.substring('--jobs='.length);
      if (raw == 'auto') {
        jobs = 0;
      } else {
        final parsed = int.tryParse(raw);
        if (parsed == null || parsed < 1) {
          stderr.writeln('Invalid --jobs value: $raw');
          exitCode = 64;
          return;
        }
        jobs = parsed;
      }
    } else {
      filtered.add(arg);
    }
  }
  if (filtered.isNotEmpty && filtered.first == '--package') {
    if (filtered.length > 2) {
      stderr.writeln('Usage: quds build --package [dir] [--jobs=<N|auto>]');
      exitCode = 64;
      return;
    }
    final target = filtered.length == 2 ? filtered[1] : '.';
    await _buildPackage(Directory(target), jobs: jobs);
    return;
  }
  final watch = filtered.isNotEmpty && filtered.first == '--watch';
  final rest = watch ? filtered.skip(1).toList() : filtered;
  if (rest.length > 1) {
    stderr.writeln(
        'Usage: quds build [--watch] [input.quds] | quds build --package [dir] [--jobs=<N|auto>]');
    exitCode = 64;
    return;
  }
  File input;
  if (rest.isEmpty) {
    final root = _packageRoot(Directory.current);
    input = File(
        '${root.path}/${File('${root.path}/lib/main.quds').existsSync() ? 'lib/main.quds' : 'main.quds'}');
    if (!input.existsSync()) {
      stderr.writeln(
          'No lib/main.quds or main.quds found. Specify a .quds entry point.');
      exitCode = 64;
      return;
    }
  } else {
    final path = rest.single;
    if (!path.endsWith('.quds')) {
      stderr.writeln(
          'Usage: quds build [--watch] [input.quds] | quds build --package [dir] [--jobs=<N|auto>]');
      exitCode = 64;
      return;
    }
    input = File(path);
  }
  if (!watch) {
    final ui = CliUi.current;
    final total = Stopwatch()..start();
    ui.phase('Compiling ${input.path}', () => _writeTree(input, <String>{}));
    if (exitCode == 0) {
      ui.done('Build finished for ${input.path}', elapsed: total.elapsed);
    }
    return;
  }
  CliUi.current
      .status('Watching ${input.path} for changes (Ctrl+C to stop)...');
  await _watch(input);
}

Future<void> _compile(List<String> arguments) async {
  const targets = {
    'exe',
    'aot-snapshot',
    'jit-snapshot',
    'kernel',
    'js',
    'wasm',
  };
  if (arguments.length < 2 ||
      arguments[1] == '-h' ||
      arguments[1] == '--help') {
    _help(['help', 'compile']);
    return;
  }
  final target = arguments[1];
  if (!targets.contains(target)) {
    stderr.writeln('Unknown compile target: $target');
    stderr.writeln(
        'Supported targets: exe, aot-snapshot, jit-snapshot, kernel, js, wasm');
    exitCode = 64;
    return;
  }
  final rest = arguments.skip(2).toList();
  if (_hasHelpFlag(rest)) {
    final helpProc = await Process.start(
      _dartExecutable(),
      ['compile', target, '--help'],
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await helpProc.exitCode;
    return;
  }
  const valuedFlags = {
    '-o',
    '--output',
    '-D',
    '--define',
    '-p',
    '--packages',
    '-S',
    '--save-debugging-info',
    '--depfile',
    '--target-os',
    '--target-arch',
    '--verbosity',
    '--extra-gen-snapshot-options',
    '--extra-compiler-option',
    '--dump-info',
    '--server-snapshots',
    '-m',
  };
  final flags = <String>[];
  final trainingArgs = <String>[];
  String? entry;
  String? explicitOutput;
  var hasOutput = false;
  var hasPackages = false;
  var emitWasmHtml = false;
  for (var i = 0; i < rest.length; i++) {
    final arg = rest[i];
    if (arg == '--') {
      trainingArgs.addAll(rest.skip(i + 1));
      break;
    }
    if (arg == '--html' && target == 'wasm') {
      emitWasmHtml = true;
      continue;
    }
    if (entry != null && target == 'jit-snapshot' && !arg.startsWith('-')) {
      trainingArgs.add(arg);
      continue;
    }
    if (arg == '-o' || arg == '--output') {
      hasOutput = true;
      if (i + 1 < rest.length) explicitOutput = rest[i + 1];
    } else if (arg.startsWith('--output=')) {
      hasOutput = true;
      explicitOutput = arg.substring('--output='.length);
    } else if (arg.startsWith('-o') &&
        arg.length > 2 &&
        !arg.startsWith('--')) {
      hasOutput = true;
      explicitOutput = arg.substring(2);
    }
    if (arg == '-p' || arg == '--packages' || arg.startsWith('--packages=')) {
      hasPackages = true;
    }
    if (valuedFlags.contains(arg)) {
      if (i + 1 >= rest.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      flags.add(arg);
      flags.add(rest[++i]);
    } else if (arg.startsWith('-')) {
      flags.add(arg);
    } else if (entry == null && arg.endsWith('.quds')) {
      entry = arg;
    } else if (target == 'jit-snapshot' && entry != null) {
      trainingArgs.add(arg);
    } else {
      stderr.writeln('Expected a .quds input file, got: $arg');
      exitCode = 64;
      return;
    }
  }
  final root = _packageRoot(Directory.current);
  final input = entry != null
      ? File(entry)
      : File(
          '${root.path}/${File('${root.path}/lib/main.quds').existsSync() ? 'lib/main.quds' : 'main.quds'}');
  if (!input.existsSync()) {
    stderr.writeln(entry == null
        ? 'No lib/main.quds or main.quds found. Specify a .quds entry point.'
        : 'Cannot open file: ${input.path}');
    exitCode = entry == null ? 64 : 74;
    return;
  }
  final ui = CliUi.current;
  final total = Stopwatch()..start();
  try {
    final output = ui.phase(
      'Compiling ${input.path} to Dart',
      () => _ensureOutput(input),
    );
    if (output == null) return;
    final compileArgs = <String>['compile', target, ...flags];
    String? targetOutput = explicitOutput;
    if (!hasOutput) {
      final stem = input.path.endsWith('.quds')
          ? input.path.substring(0, input.path.length - 5)
          : input.path;
      final ext = switch (target) {
        'exe' => '.exe',
        'aot-snapshot' => '.aot',
        'jit-snapshot' => '.jit',
        'kernel' => '.dill',
        'js' => '.js',
        'wasm' => '.wasm',
        _ => '',
      };
      targetOutput = '$stem$ext';
      compileArgs.addAll(['-o', targetOutput]);
    }
    if (!hasPackages && target != 'js' && target != 'wasm') {
      final pkgArgs = _withPackages(const [], input: input);
      compileArgs.addAll(pkgArgs);
    }
    compileArgs.add(output.path);
    compileArgs.addAll(trainingArgs);
    ui.status(targetOutput == null
        ? 'Building $target from ${input.path}...'
        : 'Building $target -> $targetOutput...');
    ui.detail('Running: ${_dartExecutable()} ${compileArgs.join(' ')}');
    final child = await Process.start(
      _dartExecutable(),
      compileArgs,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await child.exitCode;
    if (exitCode == 0) {
      var sizeSuffix = '';
      if (targetOutput != null) {
        final outFile = File(targetOutput);
        if (outFile.existsSync()) {
          sizeSuffix = ' (${formatArtifactSize(outFile.lengthSync())})';
        }
        if (emitWasmHtml && target == 'wasm') {
          final htmlFile = writeWasmHtmlHarness(targetOutput);
          ui.detail('Generated WasmGC HTML runner -> ${htmlFile.path}');
        }
      }
      ui.done(
        targetOutput == null
            ? 'Compiled $target'
            : 'Compiled $target -> $targetOutput$sizeSuffix',
        elapsed: total.elapsed,
      );
    }
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  }
}

Future<void> _buildPackage(Directory target, {int? jobs}) async {
  if (!target.existsSync()) {
    stderr.writeln('Directory not found: ${target.path}');
    exitCode = 64;
    return;
  }
  final root = _packageRoot(target.absolute);
  if (!File('${root.path}/pubspec.yaml').existsSync()) {
    stderr.writeln('No pubspec.yaml found for ${target.path}');
    exitCode = 64;
    return;
  }
  final libDir = Directory('${root.path}/lib');
  if (!libDir.existsSync()) {
    stderr.writeln('No lib/ directory found in ${root.path}');
    exitCode = 64;
    return;
  }
  final sources = <File>[];
  void collect(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.') || name == 'quds_gen' || name == '_quds_sdk') {
        continue;
      }
      if (entity is Directory) {
        collect(entity);
      } else if (entity is File && name.endsWith('.quds')) {
        sources.add(entity);
      }
    }
  }

  collect(libDir);
  sources.sort((a, b) => a.path.compareTo(b.path));
  if (sources.isEmpty) {
    stdout.writeln('No .quds files found under ${libDir.path}');
    return;
  }
  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  var builtCount = 0;
  final sdkDir = Directory('${root.path}/lib/src/_quds_sdk');

  final effectiveJobs = jobs ?? (sources.length >= 4 ? 0 : 1);
  final useParallel = effectiveJobs != 1 && sources.length >= 2;
  if (useParallel) {
    final sdkDirMap = <String, String>{};
    for (final input in sources) {
      final output =
          File('${input.path.substring(0, input.path.length - 5)}.dart');
      final runtime = File('${sdkDir.path}/quds_readonly.dart');
      final runtimeUri = _relativeGeneratedUri(output.parent, runtime);
      sdkDirMap[input.path] =
          runtimeUri.substring(0, runtimeUri.lastIndexOf('/') + 1);
    }
    ui.status(
        'Compiling ${sources.length} file(s) in parallel across worker isolates...');
    final summary = await compileQudsFilesInParallel(
      sources,
      jobs: effectiveJobs,
      sdkDirectoryByPath: sdkDirMap,
    );
    for (final item in summary.results) {
      if (!item.succeeded) {
        stderr.writeln(
          '${item.inputPath}:${item.errorLine ?? 1}:${item.errorColumn ?? 1}: '
          'error[${item.errorCode ?? 'E000'}]: ${item.errorMessage ?? 'Compilation failed'}',
        );
        exitCode = 65;
        return;
      }
      final output = File(
          '${item.inputPath.substring(0, item.inputPath.length - 5)}.dart');
      final existing = output.existsSync() ? output.readAsStringSync() : null;
      if (existing != null && !existing.startsWith(_generatedHeader)) {
        stderr.writeln(
            'Refusing to overwrite non-generated file: ${output.path}');
        exitCode = 73;
        return;
      }
      for (final (fileName, bundleSrc) in item.bundles) {
        final bundleOut = File('${output.parent.path}/$fileName');
        bundleOut.parent.createSync(recursive: true);
        if (!bundleOut.existsSync() ||
            bundleOut.readAsStringSync() != bundleSrc) {
          bundleOut.writeAsStringSync(bundleSrc);
        }
      }
      final dartCode = item.dartSource!;
      if (existing != null && existing == dartCode) {
        stdout.writeln('Unchanged ${output.path}');
        continue;
      }
      output.parent.createSync(recursive: true);
      output.writeAsStringSync(dartCode);
      builtCount++;
      stdout.writeln('Built ${output.path}');
    }
    ui.done(
      'Package build finished ($builtCount rebuilt, ${sources.length - builtCount} unchanged, ${summary.workerCount} workers)',
      elapsed: totalWatch.elapsed,
    );
    return;
  }

  for (var i = 0; i < sources.length; i++) {
    final input = sources[i];
    ui.step(i + 1, sources.length, 'Building ${input.path}');
    try {
      final source = input.readAsStringSync();
      var result = compile(source, file: input.path);
      final output =
          File('${input.path.substring(0, input.path.length - 5)}.dart');
      if (result.bundles.isNotEmpty) {
        final runtime = File('${sdkDir.path}/quds_readonly.dart');
        final runtimeUri = _relativeGeneratedUri(output.parent, runtime);
        final directory =
            runtimeUri.substring(0, runtimeUri.lastIndexOf('/') + 1);
        result = relocateGeneratedLibraries(result, directory);
      }
      final existing = output.existsSync() ? output.readAsStringSync() : null;
      if (existing != null && !existing.startsWith(_generatedHeader)) {
        ui.clearProgress();
        stderr.writeln(
            'Refusing to overwrite non-generated file: ${output.path}');
        exitCode = 73;
        return;
      }
      writeSdkBundles(output.parent.path, result);
      ui.clearProgress();
      if (existing != null && existing == result.dart) {
        stdout.writeln('Unchanged ${output.path}');
        continue;
      }
      output.parent.createSync(recursive: true);
      output.writeAsStringSync(result.dart);
      builtCount++;
      stdout.writeln('Built ${output.path}');
    } on CompilerException catch (error) {
      ui.clearProgress();
      _reportCompilerError(error);
      exitCode = 65;
      return;
    } on FileSystemException catch (error) {
      ui.clearProgress();
      stderr.writeln(error.message);
      exitCode = 74;
      return;
    }
  }
  ui.done(
    'Package build finished ($builtCount rebuilt, ${sources.length - builtCount} unchanged)',
    elapsed: totalWatch.elapsed,
  );
}

Future<void> _watch(File input) async {
  var stamp = '';
  var manifestStamp = '';
  final ownerRoot = _packageRoot(input.absolute.parent);
  List<String> manifestFiles() => [
        for (final name in const ['pubspec.yaml', 'quds.yaml'])
          if (File('${ownerRoot.path}/$name').existsSync())
            File('${ownerRoot.path}/$name')
                .absolute
                .uri
                .normalizePath()
                .toFilePath(),
      ];

  while (exitCode == 0) {
    final currentManifests = manifestFiles();
    final nextManifestStamp = _stamp(currentManifests);
    final manifestChanged =
        manifestStamp.isNotEmpty && nextManifestStamp != manifestStamp;
    if (manifestChanged) {
      stdout.writeln('Dependencies changed; refreshing project...');
      final pubspec = File('${ownerRoot.path}/pubspec.yaml');
      if (pubspec.existsSync()) {
        final offline = await Process.run(
          Platform.resolvedExecutable,
          ['pub', 'get', '--offline'],
          workingDirectory: ownerRoot.path,
        );
        if (offline.exitCode != 0) {
          await Process.run(
            Platform.resolvedExecutable,
            ['pub', 'get'],
            workingDirectory: ownerRoot.path,
          );
        }
      }
    }
    if (_watched.isEmpty ||
        manifestChanged ||
        _stamp(_watched.toList()) != stamp) {
      _watched.clear();
      _compiledHash.clear();
      if (!_writeTree(input, <String>{})) return;
      for (final manifest in manifestFiles()) {
        _watched.add(manifest);
      }
      final pkgConfig =
          File('${ownerRoot.path}/.dart_tool/package_config.json');
      if (pkgConfig.existsSync()) {
        _watched.add(pkgConfig.absolute.uri.normalizePath().toFilePath());
      }
      // The baseline is the bytes this build read. Re-reading after "Built"
      // would miss a write that landed while that line was still flushing.
      stamp = _baseline();
      manifestStamp = _stamp(manifestFiles());
      await stdout.flush();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

String _baseline() {
  final ordered = _watched.toList()..sort();
  final buffer = StringBuffer();
  for (final path in ordered) {
    final hash = _compiledHash[path];
    buffer.write(hash == null ? _stamp([path]) : '$path $hash\n');
  }
  return buffer.toString();
}

bool _writeTree(File input, Set<String> seen,
    {bool announce = true,
    bool flutter = false,
    Compilation? initial,
    Directory? projectRoot,
    String? configOrigin}) {
  final path = input.absolute.uri.normalizePath().toFilePath();
  if (!seen.add(path)) return exitCode == 0;
  try {
    final bytes = input.readAsBytesSync();
    _compiledHash[path] = sha256Hex(bytes);
    final ownerRoot = projectRoot ?? _packageRoot(input.absolute.parent);
    final origin = configOrigin ?? path;
    final destination = _outputFileForRoot(input, ownerRoot,
        flutter: flutter, configOrigin: origin);
    if (initial == null &&
        _cachedOutput(input, destination, projectRoot: ownerRoot)) {
      if (announce) stdout.writeln('Unchanged ${destination.path}');
      _watched.add(path);
      final saved = jsonDecode(
          _cacheFile(input, projectRoot: ownerRoot).readAsStringSync()) as Map;
      final cachedPaths = (saved['paths'] as List?)?.cast<String>() ?? const [];
      for (final dependency in cachedPaths) {
        if (dependency.endsWith('.dart')) {
          _watched.add(dependency);
          continue;
        }
        if (!dependency.endsWith('.quds')) continue;
        _watched.add(dependency);
        if (dependency == path) continue;
        if (!_writeTree(File(dependency), seen,
            announce: announce,
            flutter: flutter,
            projectRoot: ownerRoot,
            configOrigin: origin)) {
          return false;
        }
      }
      return exitCode == 0;
    }
    final source = utf8.decode(bytes);
    final result =
        initial ?? compile(source, file: input.path, packageConfigFrom: origin);
    final artifactRoot =
        flutter ? Directory('${ownerRoot.path}/.dart_tool/quds/out') : null;
    if (!_emitGenerated(input, result,
        announce: announce,
        destination: destination,
        artifactRoot: artifactRoot,
        projectRoot: ownerRoot,
        configOrigin: origin,
        flutter: flutter,
        sourceText: source)) {
      return false;
    }
    _watched.add(path);
    for (final dependency in result.dependencies) {
      if (dependency.endsWith('.dart')) {
        _watched.add(dependency);
        continue;
      }
      if (!dependency.endsWith('.quds')) continue;
      _watched.add(dependency);
      if (dependency == path) continue;
      if (!_writeTree(File(dependency), seen,
          announce: announce,
          flutter: flutter,
          projectRoot: ownerRoot,
          configOrigin: origin)) {
        return false;
      }
    }
    return exitCode == 0;
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
    return false;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
    return false;
  }
}

Compilation _rewriteTreeImports(File input, Compilation result, File output,
    Directory ownerRoot, String origin, bool flutter, String? sourceText) {
  final inputPath = input.absolute.uri.normalizePath().toFilePath();
  var rewritten = false;
  walkAst(result.program, (node) {
    if (node is! ImportDeclaration || node.uri.startsWith('quds:')) return;
    final target =
        resolveLibraryPath(inputPath, node.uri, packageConfigFrom: origin);
    if (target == null || !File(target).existsSync()) return;
    final needsRewrite = node.uri.startsWith('package:') ||
        node.uri.startsWith('generated:') ||
        !_isUnderDirectory(target, ownerRoot.path) ||
        !_isUnderDirectory(inputPath, ownerRoot.path);
    if (!needsRewrite) return;
    final targetOutput = _outputFileForRoot(File(target), ownerRoot,
        flutter: flutter, configOrigin: origin);
    final relative = _relativeGeneratedUri(output.parent, targetOutput);
    if (result.semantics.resolvedImports[node] != relative) {
      result.semantics.resolvedImports[node] = relative;
      rewritten = true;
    }
  });
  for (final entry in result.semantics.backendTypeImports.entries.toList()) {
    String? target;
    if (entry.value.startsWith('package:')) {
      target =
          resolveLibraryPath(inputPath, entry.value, packageConfigFrom: origin);
    } else {
      final uri = Uri.tryParse(entry.value);
      final dartPath = uri == null
          ? null
          : uri.scheme == 'file'
              ? uri.toFilePath()
              : !uri.hasScheme
                  ? Uri.file(inputPath).resolve(entry.value).toFilePath()
                  : null;
      if (dartPath != null && dartPath.endsWith('.dart')) {
        target = '${dartPath.substring(0, dartPath.length - 5)}.quds';
      }
    }
    if (target == null || !File(target).existsSync()) continue;
    final targetOutput = _outputFileForRoot(File(target), ownerRoot,
        flutter: flutter, configOrigin: origin);
    final relative = _relativeGeneratedUri(output.parent, targetOutput);
    if (entry.value != relative) {
      result.semantics.backendTypeImports[entry.key] = relative;
      rewritten = true;
    }
  }
  if (!rewritten) return result;
  final emitter = DartEmitter(result.semantics);
  final dart = emitter.emit(result.program);
  final source =
      sourceText ?? (input.existsSync() ? input.readAsStringSync() : null);
  return Compilation(result.program, result.semantics, dart,
      sourceMap: source == null
          ? result.sourceMap
          : sourceMapFor(emitter, output.path, input.path,
              program: result.program, source: source),
      dependencies: result.dependencies,
      models: result.models,
      bundles: result.bundles);
}

bool _emitGenerated(File input, Compilation result,
    {bool announce = true,
    File? destination,
    Directory? artifactRoot,
    Directory? projectRoot,
    String? configOrigin,
    bool flutter = false,
    String? sourceText}) {
  final ownerRoot = projectRoot ?? _packageRoot(input.absolute.parent);
  final origin = configOrigin ?? input.absolute.path;
  final output = destination ??
      _outputFileForRoot(input, ownerRoot,
          flutter: flutter, configOrigin: origin);
  result = _rewriteTreeImports(
      input, result, output, ownerRoot, origin, flutter, sourceText);
  final shared =
      artifactRoot ?? Directory('${ownerRoot.path}/.dart_tool/quds/out');
  final runtime = File('${shared.path}/quds_readonly.dart');
  final runtimeUri = _relativeGeneratedUri(output.parent, runtime);
  final directory = runtimeUri.substring(0, runtimeUri.lastIndexOf('/') + 1);
  result = relocateGeneratedLibraries(result, directory);
  final existing = output.existsSync() ? output.readAsStringSync() : null;
  if (existing != null && !existing.startsWith(_generatedHeader)) {
    stderr.writeln('Refusing to overwrite non-generated file: ${output.path}');
    exitCode = 73;
    return false;
  }
  final isLocal = _isUnderDirectory(input.absolute.path, ownerRoot.path);
  if (isLocal) {
    _writeModels(input, result);
  }
  writeSdkBundles(output.parent.path, result);
  final paths = {...result.dependencies, input.absolute.path}.toList()..sort();
  final sources = _digestListed(paths, input);
  final outputDigest = sha256Hex(utf8.encode(result.dart));
  final cache = _cacheFile(input, projectRoot: ownerRoot);
  if (existing != null &&
      existing == result.dart &&
      _cacheFresh(cache, sources, outputDigest)) {
    if (announce) stdout.writeln('Unchanged ${output.path}');
    return true;
  }
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(result.dart);
  if (result.sourceMap != null) {
    File('${output.path}.map').writeAsStringSync(result.sourceMap!);
  }
  cache.parent.createSync(recursive: true);
  cache.writeAsStringSync(jsonEncode({
    'abi': _generatedAbi,
    'sources': sources,
    'output': outputDigest,
    'artifacts': {
      if (result.sourceMap != null)
        '${output.absolute.path}.map':
            sha256Hex(utf8.encode(result.sourceMap!)),
      for (final bundle in result.bundles)
        File('${output.parent.path}/${bundle.fileName}')
            .absolute
            .uri
            .normalizePath()
            .toFilePath(): sha256Hex(utf8.encode(bundle.source)),
    },
    'paths': paths,
    'generated': [for (final model in result.models) model.fileName],
  }));
  if (announce) stdout.writeln('Built ${output.path}');
  return true;
}

bool _isUnderDirectory(String filePath, String directoryPath) {
  final file = _canonicalPathCli(filePath);
  final dir = _canonicalPathCli(directoryPath);
  final prefix = dir.endsWith('/') ? dir : '$dir/';
  return Platform.isWindows
      ? file.toLowerCase().startsWith(prefix.toLowerCase())
      : file.startsWith(prefix);
}

String _canonicalPathCli(String path) {
  final file = File(path);
  if (file.existsSync()) {
    try {
      return file.resolveSymbolicLinksSync().replaceAll('\\', '/');
    } on FileSystemException {/* fall through */}
  }
  final dir = Directory(path);
  if (dir.existsSync()) {
    try {
      return dir.resolveSymbolicLinksSync().replaceAll('\\', '/');
    } on FileSystemException {/* fall through */}
  }
  return File(path)
      .absolute
      .uri
      .normalizePath()
      .toFilePath()
      .replaceAll('\\', '/');
}

/// Generated Dart lives under the package's `.dart_tool/quds/out`, mirroring
/// the source path. A lone file with no package root uses its own directory.
File _outputFile(File input) {
  final root = _packageRoot(input.absolute.parent);
  return _outputFileForRoot(input, root);
}

File _outputFileForRoot(File input, Directory ownerRoot,
    {bool flutter = false, String? configOrigin}) {
  final absolute = input.absolute;
  final sep = Platform.pathSeparator;
  final baseOut = '${ownerRoot.path}$sep.dart_tool${sep}quds${sep}out';
  if (_isUnderDirectory(absolute.path, ownerRoot.path)) {
    if (flutter) return _flutterGenerated(input, ownerRoot);
    final fileCanon = _canonicalPathCli(absolute.path);
    final rootCanon = _canonicalPathCli(ownerRoot.path);
    final prefix = rootCanon.endsWith('/') ? rootCanon : '$rootCanon/';
    final relative = fileCanon.substring(prefix.length).replaceAll('/', sep);
    final dartName = relative.endsWith('.quds')
        ? '${relative.substring(0, relative.length - 5)}.dart'
        : '$relative.dart';
    return File('$baseOut$sep$dartName');
  }
  final info = packageFileInfo(absolute.path, packageConfigFrom: configOrigin);
  if (info != null) {
    final rel = info.relativeInsideLib.replaceAll('/', sep);
    final dartRel = rel.endsWith('.quds')
        ? '${rel.substring(0, rel.length - 5)}.dart'
        : '$rel.dart';
    return File('$baseOut${sep}_packages$sep${info.name}$sep$dartRel');
  }
  final hash = sha256Hex(utf8.encode(absolute.path)).substring(0, 12);
  final name = absolute.uri.pathSegments.last;
  final dartName = name.endsWith('.quds')
      ? '${name.substring(0, name.length - 5)}.dart'
      : '$name.dart';
  return File('$baseOut${sep}_external$sep$hash$sep$dartName');
}

Directory _packageRoot(Directory start) {
  var current = start;
  while (true) {
    if (File('${current.path}/pubspec.yaml').existsSync() ||
        File('${current.path}/quds.yaml').existsSync()) {
      return current;
    }
    final parent = current.parent;
    if (parent.path == current.path) return start;
    current = parent;
  }
}

File _cacheFile(File input, {Directory? projectRoot}) {
  final name = sha256Hex(utf8.encode(input.absolute.path));
  if (projectRoot != null &&
      !_isUnderDirectory(input.absolute.path, projectRoot.path)) {
    return File('${projectRoot.path}/.dart_tool/quds/cache/$name.json');
  }
  return File('${input.parent.path}/.dart_tool/quds/cache/$name.json');
}

bool _cacheFresh(File cache, String sources, String output) {
  if (!cache.existsSync()) return false;
  final saved = jsonDecode(cache.readAsStringSync());
  return saved is Map &&
      saved['sources'] == sources &&
      saved['output'] == output &&
      _artifactsFresh(saved);
}

bool _artifactsFresh(Map saved) {
  if (saved['abi'] != _generatedAbi) return false;
  final artifacts = saved['artifacts'];
  if (artifacts is! Map) return false; // invalidate pre-graph caches once
  for (final entry in artifacts.entries) {
    if (entry.key is! String || entry.value is! String) return false;
    final file = File(entry.key as String);
    if (!file.existsSync() ||
        sha256Hex(file.readAsBytesSync()) != entry.value) {
      return false;
    }
  }
  return true;
}

void _writeModels(File input, Compilation result) {
  final cache = _cacheFile(input);
  final previous = _savedGenerated(cache);
  final current = <String>[];
  final directory = Directory('${input.parent.path}/generated');
  for (final model in result.models) {
    current.add(model.fileName);
    final file = File('${directory.path}/${model.fileName}');
    file.parent.createSync(recursive: true);
    if (!file.existsSync() || file.readAsStringSync() != model.source) {
      file.writeAsStringSync(model.source);
    }
    final map = File('${file.path}.map');
    if (!map.existsSync() || map.readAsStringSync() != model.sourceMap) {
      map.writeAsStringSync(model.sourceMap);
    }
  }
  for (final name in previous) {
    if (current.contains(name)) continue;
    final file = File('${directory.path}/$name');
    if (file.existsSync()) file.deleteSync();
    final map = File('${file.path}.map');
    if (map.existsSync()) map.deleteSync();
  }
}

List<String> _savedGenerated(File cache) {
  if (!cache.existsSync()) return const [];
  final saved = jsonDecode(cache.readAsStringSync());
  if (saved is! Map) return const [];
  final names = saved['generated'];
  if (names is! List) return const [];
  return [for (final name in names) '$name'];
}

String _digestListed(List<String> paths, File input) {
  final bytes = BytesBuilder();
  bytes.add(utf8.encode('language ${_languageVersion(input)}\n'));
  for (final path in paths) {
    bytes.add(utf8.encode('$path\n'));
    final file = File(path);
    if (file.existsSync()) bytes.add(file.readAsBytesSync());
    bytes.add(const [0]);
  }
  bytes.add(utf8.encode('sdk\n'));
  bytes.add(utf8.encode(sdkDigestMaterial()));
  bytes.add(const [0]);
  return sha256Hex(bytes.takeBytes());
}

/// True when the generated Dart still matches the sources recorded last time.
bool _cachedOutput(File input, File output, {Directory? projectRoot}) {
  if (!output.existsSync()) return false;
  final cache = _cacheFile(input, projectRoot: projectRoot);
  if (!cache.existsSync()) return false;
  final saved = jsonDecode(cache.readAsStringSync());
  if (saved is! Map) return false;
  final paths = saved['paths'];
  if (paths is! List || paths.isEmpty) return false;
  final listed = [for (final path in paths) '$path'];
  final digest = _digestListed(listed, input);
  final outputDigest = sha256Hex(utf8.encode(output.readAsStringSync()));
  return saved['sources'] == digest &&
      saved['output'] == outputDigest &&
      _artifactsFresh(saved);
}

File? _ensureOutput(File input,
    [Set<String>? visited, Directory? projectRoot, String? configOrigin]) {
  final seen = visited ?? <String>{};
  final path = input.absolute.uri.normalizePath().toFilePath();
  final ownerRoot = projectRoot ?? _packageRoot(input.absolute.parent);
  final origin = configOrigin ?? path;
  final output = _outputFileForRoot(input, ownerRoot, configOrigin: origin);
  if (!seen.add(path)) return output;
  final List<String> dependencies;
  final cached = _cachedOutput(input, output, projectRoot: ownerRoot);
  if (cached) {
    final saved =
        jsonDecode(_cacheFile(input, projectRoot: ownerRoot).readAsStringSync())
            as Map;
    dependencies = (saved['paths'] as List).cast<String>();
  } else {
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path, packageConfigFrom: origin);
    if (!_emitGenerated(input, result,
        announce: false,
        destination: output,
        projectRoot: ownerRoot,
        configOrigin: origin,
        sourceText: source)) {
      return null;
    }
    dependencies = result.dependencies;
  }
  for (final dependency in dependencies) {
    if (!dependency.endsWith('.quds') || dependency == path) continue;
    if (_ensureOutput(File(dependency), seen, ownerRoot, origin) == null) {
      return null;
    }
  }
  // A rebuilt dependency may replace a shared SDK bundle. Revalidate a cached
  // caller afterwards so it never calls helper names from the previous bundle.
  if (cached && !_cachedOutput(input, output, projectRoot: ownerRoot)) {
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path, packageConfigFrom: origin);
    if (!_emitGenerated(input, result,
        announce: false,
        destination: output,
        projectRoot: ownerRoot,
        configOrigin: origin,
        sourceText: source)) {
      return null;
    }
  }
  return output;
}

String _languageVersion(File input) {
  final yaml = File('${input.parent.path}/quds.yaml');
  if (!yaml.existsSync()) return '1.2';
  final match = RegExp(r'^[ \t]*language:[ \t]*"?([^"\s#]+)"?', multiLine: true)
      .firstMatch(yaml.readAsStringSync());
  return match?.group(1) ?? '1.2';
}

String _stamp(List<String> paths) {
  final ordered = [...paths]..sort();
  final buffer = StringBuffer();
  for (final path in ordered) {
    final file = File(path);
    if (!file.existsSync()) {
      buffer.write('$path missing\n');
      continue;
    }
    buffer.write('$path ${sha256Hex(file.readAsBytesSync())}\n');
  }
  return buffer.toString();
}
