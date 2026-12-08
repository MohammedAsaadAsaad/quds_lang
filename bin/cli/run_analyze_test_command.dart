part of '../quds.dart';

Future<void> _run(List<String> arguments, {String? buildTarget}) async {
  final options = <String>[];
  final programArguments = <String>[];
  String? entry;
  String? evalCode;
  final rest = arguments.skip(1).toList();
  final separator = rest.indexOf('--');
  final toolArguments = separator < 0 ? rest : rest.take(separator).toList();
  if (toolArguments.contains('--help') || toolArguments.contains('-h')) {
    _help(['help', buildTarget == null ? 'run' : 'build']);
    return;
  }
  const valued = {
    '-d',
    '--device-id',
    '--dart-define',
    '--dart-define-from-file',
    '--flavor',
    '--web-port',
    '--web-hostname',
    '--web-renderer',
    '--route',
    '--device-timeout',
    '--target-platform',
    '--dds-port',
    '--host-vmservice-port',
    '-D',
    '--define',
    '--verbosity',
    '--write-service-info',
  };
  for (var i = 0; i < rest.length; i++) {
    final arg = rest[i];
    if (arg == '--') {
      programArguments.addAll(rest.skip(i + 1));
      break;
    }
    if (arg == '-e' || arg == '--eval' || arg.startsWith('--eval=')) {
      if (arg.startsWith('--eval=')) {
        evalCode = arg.substring('--eval='.length);
      } else {
        if (++i >= rest.length) {
          stderr.writeln('Missing code for $arg.');
          exitCode = 64;
          return;
        }
        evalCode = rest[i];
      }
      continue;
    }
    if (arg == '-t' ||
        arg == '--target' ||
        arg.startsWith('--target=') ||
        (arg.startsWith('-t') && !arg.startsWith('--'))) {
      final String target;
      if (arg == '-t' || arg == '--target') {
        if (++i >= rest.length) {
          stderr.writeln('Missing Quds target.');
          exitCode = 64;
          return;
        }
        target = rest[i];
      } else {
        target =
            arg.startsWith('--target=') ? arg.substring(9) : arg.substring(2);
      }
      if (entry != null || !target.endsWith('.quds')) {
        stderr.writeln('Specify one .quds entry point.');
        exitCode = 64;
        return;
      }
      entry = target;
    } else if (valued.contains(arg)) {
      options.add(arg);
      if (++i >= rest.length) {
        stderr.writeln('Missing value for $arg.');
        exitCode = 64;
        return;
      }
      options.add(rest[i]);
    } else if (entry == null && !arg.startsWith('-') && arg.endsWith('.quds')) {
      entry = arg;
    } else {
      options.add(arg);
    }
  }
  Directory? evalTemp;
  if (evalCode != null) {
    if (entry != null || buildTarget != null) {
      stderr.writeln(
          'Cannot combine -e/--eval with a .quds file or platform build.');
      exitCode = 64;
      return;
    }
    evalTemp = Directory.systemTemp.createTempSync('quds-eval-');
    final trimmed = evalCode.trimLeft();
    final hasMain = RegExp(r'(^|\n)main\s*\(').hasMatch(trimmed);
    final source = hasMain
        ? '$evalCode\n'
        : 'main():\n${evalCode.split('\n').map((line) => '  $line').join('\n')}\n';
    final evalFile = File('${evalTemp.path}/eval.quds')
      ..writeAsStringSync(source);
    entry = evalFile.path;
  }
  final root = _packageRoot(Directory.current);
  final input = entry != null
      ? File(entry)
      : File(
          '${root.path}/${File('${root.path}/lib/main.quds').existsSync() ? 'lib/main.quds' : 'main.quds'}');
  if (entry == null && !input.existsSync()) {
    stderr.writeln(
        'No lib/main.quds or main.quds found. Specify a .quds entry point.');
    exitCode = 64;
    return;
  }
  try {
    if (evalTemp == null && _flutterPackage(input)) {
      await _runFlutter(
          input,
          [
            ...options,
            if (programArguments.isNotEmpty) ...programArguments,
          ],
          buildTarget: buildTarget);
      return;
    }
    if (buildTarget != null) {
      stderr.writeln('Platform builds require a Flutter project.');
      exitCode = 64;
      return;
    }
    final vmFlags = <String>[];
    final plainArgs = <String>[];
    for (var i = 0; i < options.length; i++) {
      final arg = options[i];
      if (!arg.startsWith('-')) {
        plainArgs.add(arg);
        continue;
      }
      if (arg == '--enable-asserts' ||
          arg == '--no-enable-asserts' ||
          arg == '--observe' ||
          arg.startsWith('--observe=') ||
          arg == '--enable-vm-service' ||
          arg.startsWith('--enable-vm-service=') ||
          arg == '--pause-isolates-on-start' ||
          arg == '--pause-isolates-on-exit' ||
          arg == '--pause-isolates-on-unhandled-exceptions' ||
          arg == '--disable-service-auth-codes' ||
          arg.startsWith('--write-service-info=') ||
          arg.startsWith('--verbosity=') ||
          arg.startsWith('--define=') ||
          (arg.startsWith('-D') && arg.length > 2)) {
        if (arg != '--no-enable-asserts') vmFlags.add(arg);
      } else if (arg == '-D' || arg == '--define') {
        if (i + 1 >= options.length) {
          stderr.writeln('Missing value for $arg.');
          exitCode = 64;
          return;
        }
        vmFlags.add('-D${options[++i]}');
      } else if (arg == '--verbosity' || arg == '--write-service-info') {
        if (i + 1 >= options.length) {
          stderr.writeln('Missing value for $arg.');
          exitCode = 64;
          return;
        }
        vmFlags.add('$arg=${options[++i]}');
      } else {
        stderr.writeln(
            'Unknown flag for quds run: $arg. Pass program flags after --.');
        exitCode = 64;
        return;
      }
    }
    final ui = CliUi.current;
    final runWatch = Stopwatch()..start();
    final output = ui.phase(
      'Compiling ${evalTemp == null ? input.path : 'snippet'}',
      () => _ensureOutput(input),
    );
    if (output == null) return;
    final mapFile = File('${output.path}.map');
    final sourceMap = mapFile.existsSync() ? mapFile.readAsStringSync() : null;
    final generatedName = output.uri.pathSegments.last;
    final qudsSource = input.existsSync() ? input.readAsStringSync() : null;
    final launchArgs = _withPackages(
        [...vmFlags, output.path, ...plainArgs, ...programArguments],
        input: evalTemp == null ? input : null);
    ui.detail('Running: ${_dartExecutable()} ${launchArgs.join(' ')}');
    final process = await Process.start(
      _dartExecutable(),
      launchArgs,
      workingDirectory: evalTemp == null
          ? _packageRoot(input.absolute.parent).path
          : Directory.current.path,
    );
    final streams = Future.wait([
      _copyMapped(process.stdout, stdout, sourceMap, generatedName,
          qudsSource: qudsSource),
      _copyMapped(process.stderr, stderr, sourceMap, generatedName,
          qudsSource: qudsSource),
    ]);
    exitCode = await process.exitCode;
    await streams;
    ui.detail(
        'Exited with code $exitCode (${ui.formatDuration(runWatch.elapsed)}).');
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  } finally {
    if (evalTemp != null && evalTemp.existsSync()) {
      evalTemp.deleteSync(recursive: true);
    }
  }
}

Future<void> _copyMapped(Stream<List<int>> input, IOSink output,
    String? sourceMap, String generatedName,
    {String? qudsSource}) async {
  final pending = StringBuffer();
  await for (final chunk in input.transform(utf8.decoder)) {
    pending.write(chunk);
    final text = pending.toString();
    final end = text.lastIndexOf('\n');
    if (end < 0) continue;
    pending.clear();
    pending.write(text.substring(end + 1));
    output.write(_atQuds(text.substring(0, end + 1), sourceMap, generatedName,
        qudsSource: qudsSource));
  }
  if (pending.isNotEmpty) {
    output.write(_atQuds(pending.toString(), sourceMap, generatedName,
        qudsSource: qudsSource));
  }
}

// Stage Quds modules at unique temporary URIs. Re-emitting directives from AST
// preserves source libraries and gives every module the same SDK bundle identity.
(File, Compilation) _temporaryDartTree(
    File input, Compilation root, Directory directory) {
  String canonical(String path) =>
      File(path).absolute.uri.normalizePath().toFilePath();
  String fileUri(String path) =>
      Uri.file(path).toString().replaceAll(r'$', '%24').replaceAll("'", '%27');
  final inputPath = canonical(input.path);
  final paths = <String>{
    inputPath,
    for (final path in root.dependencies)
      if (path.endsWith('.quds')) canonical(path)
  }.toList();
  final targets = {
    for (var i = 0; i < paths.length; i++)
      paths[i]: File('${directory.path}/module$i.dart')
  };
  Compilation? stagedRoot;
  for (final path in paths) {
    final compiled = path == inputPath
        ? root
        : compile(File(path).readAsStringSync(),
            file: path, packageConfigFrom: inputPath);
    walkAst(compiled.program, (node) {
      if (node is ImportDeclaration && !node.uri.startsWith('quds:')) {
        final target =
            resolveLibraryPath(path, node.uri, packageConfigFrom: inputPath);
        final staged = target == null ? null : targets[canonical(target)];
        if (staged != null) {
          compiled.semantics.resolvedImports[node] = fileUri(staged.path);
        } else {
          final uri = libraryTarget(node.uri);
          if (uri.endsWith('.dart') && !Uri.parse(uri).hasScheme) {
            compiled.semantics.resolvedImports[node] =
                fileUri(Uri.file(path).resolve(uri).toFilePath());
          }
        }
      } else if (node is PartDirective && node.uri.endsWith('.quds')) {
        final target = canonical(Uri.file(path).resolve(node.uri).toFilePath());
        if (targets[target] case final staged?) {
          compiled.semantics.resolvedParts[node] = fileUri(staged.path);
        }
      }
    });
    for (final entry
        in compiled.semantics.backendTypeImports.entries.toList()) {
      String? sourcePath;
      if (entry.value.startsWith('package:')) {
        sourcePath =
            resolveLibraryPath(path, entry.value, packageConfigFrom: inputPath);
      } else {
        final uri = Uri.parse(entry.value);
        final typePath = uri.scheme == 'file'
            ? uri.toFilePath()
            : !uri.hasScheme
                ? Uri.file(path).resolve(entry.value).toFilePath()
                : null;
        if (typePath != null && typePath.endsWith('.dart')) {
          sourcePath = '${typePath.substring(0, typePath.length - 5)}.quds';
        }
      }
      if (sourcePath == null) continue;
      final target = targets[canonical(sourcePath)];
      if (target != null) {
        compiled.semantics.backendTypeImports[entry.key] = fileUri(target.path);
      }
    }
    final emitter = DartEmitter(compiled.semantics);
    final dart = emitter.emit(compiled.program);
    final target = targets[path]!;
    target.writeAsStringSync(dart);
    final moduleMap = sourceMapFor(
      emitter,
      target.path,
      path,
      program: compiled.program,
      source: File(path).existsSync() ? File(path).readAsStringSync() : null,
    );
    if (moduleMap != null) {
      File('${target.path}.map').writeAsStringSync(moduleMap);
    }
    writeSdkBundles(directory.path, compiled);
    if (path == inputPath) {
      stagedRoot = Compilation(compiled.program, compiled.semantics, dart,
          sourceMap: moduleMap,
          dependencies: compiled.dependencies,
          models: compiled.models,
          bundles: compiled.bundles);
    }
  }
  return (targets[inputPath]!, stagedRoot!);
}

Future<void> _analyze(List<String> arguments) async {
  final dartFlags = <String>[];
  final targets = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--fatal-infos' ||
        arg == '--fatal-warnings' ||
        arg == '--no-fatal-warnings') {
      dartFlags.add(arg);
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for analyze: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  if (targets.isEmpty) targets.add('.');

  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (!target.endsWith('.quds')) {
        stderr.writeln('Expected a .quds file: $target');
        exitCode = 64;
        return;
      }
      final file = File(target);
      if (seen.add(file.absolute.path)) files.add(file);
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    stdout.writeln('No .quds files found.');
    return;
  }

  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  final singleExplicitFile =
      targets.length == 1 && FileSystemEntity.isFileSync(targets.first);
  var worstExit = 0;
  var failedCount = 0;
  for (var i = 0; i < files.length; i++) {
    final input = files[i];
    final label = files.length == 1
        ? 'Analyzing ${input.path}'
        : '[${i + 1}/${files.length}] Analyzing ${input.path}';
    final code = await _analyzeOne(
      input,
      dartFlags,
      quietSuccess: !singleExplicitFile,
      progressLabel: label,
    );
    if (code != 0) {
      failedCount++;
      if (worstExit == 0) worstExit = code;
    }
  }
  ui.clearProgress();
  if (!singleExplicitFile) {
    if (failedCount == 0) {
      stdout.writeln(
          'Analyzed ${files.length} file${files.length == 1 ? '' : 's'}: no issues found.');
    } else {
      stderr.writeln(
          'Analyzed ${files.length} file${files.length == 1 ? '' : 's'}: $failedCount failed.');
    }
  }
  ui.detail(
      'Analysis finished in ${ui.formatDuration(totalWatch.elapsed)} (${files.length - failedCount}/${files.length} clean).');
  exitCode = worstExit;
}

Future<int> _analyzeOne(
  File input,
  List<String> dartFlags, {
  bool quietSuccess = false,
  String? progressLabel,
}) async {
  final ui = CliUi.current;
  final label = progressLabel ?? 'Analyzing ${input.path}';
  try {
    final result = ui.phase(
      'Compiling ${input.path}',
      () => compile(input.readAsStringSync(), file: input.path),
    );
    final directory = Directory.systemTemp.createTempSync('quds-analyze-');
    try {
      final (output, staged) = _temporaryDartTree(input, result, directory);
      final analyzeArgs =
          _withPackages(['analyze', ...dartFlags, output.path], input: input);
      ui.detail('Running: ${_dartExecutable()} ${analyzeArgs.join(' ')}');
      final analysis = await ui.spin(
        label,
        () => Process.run(_dartExecutable(), analyzeArgs),
      );
      if (!quietSuccess || analysis.exitCode != 0) {
        _writeQuds(analysis.stdout, analysis.stderr, staged.sourceMap,
            output.uri.pathSegments.last);
      }
      return analysis.exitCode;
    } finally {
      directory.deleteSync(recursive: true);
    }
  } on CompilerException catch (error) {
    ui.clearProgress();
    _reportCompilerError(error);
    return 65;
  } on FileSystemException catch (error) {
    ui.clearProgress();
    stderr.writeln(error.message);
    return 74;
  }
}

void _lint(List<String> arguments) {
  var strict = false;
  var fix = false;
  var jsonFormat = false;
  String? configPath;
  final targets = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--strict') {
      strict = true;
    } else if (arg == '--fix') {
      fix = true;
    } else if (arg == '--format=json') {
      jsonFormat = true;
    } else if (arg == '--format' && i + 1 < arguments.length) {
      final fmt = arguments[++i];
      if (fmt != 'json' && fmt != 'text') {
        stderr.writeln('Unknown --format value: $fmt (expected text or json)');
        exitCode = 64;
        return;
      }
      jsonFormat = fmt == 'json';
    } else if (arg == '--config' && i + 1 < arguments.length) {
      configPath = arguments[++i];
    } else if (arg.startsWith('--config=')) {
      configPath = arg.substring('--config='.length);
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for lint: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  final root = _packageRoot(Directory.current);
  final config = configPath != null
      ? QudsLintConfig.fromYaml(File(configPath).readAsStringSync(),
          strictOverride: strict)
      : QudsLintConfig.loadFor(root, strictOverride: strict);

  if (targets.isEmpty) {
    targets.add(Directory('lib').existsSync() ? 'lib' : '.');
  }
  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (target.endsWith('.quds')) files.add(File(target));
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  final findings = <QudsLintDiagnostic>[];
  var totalFixes = 0;
  var fixedFiles = 0;
  for (final file in files) {
    final src = file.readAsStringSync();
    if (fix) {
      final res = autoFixLintIssues(src, file: file.path, config: config);
      if (res.changed) {
        file.writeAsStringSync(res.source);
        totalFixes += res.appliedFixes.length;
        fixedFiles++;
        if (!jsonFormat) {
          for (final applied in res.appliedFixes) {
            stdout.writeln(
              'Fixed ${file.path}:${applied.line} [${applied.rule}] — ${applied.description}',
            );
          }
        }
      }
      findings.addAll(res.remainingDiagnostics);
    } else {
      findings.addAll(
        lintQudsSource(
          src,
          file: file.path,
          config: config,
        ),
      );
    }
  }
  if (jsonFormat) {
    final rich = [
      for (final d in findings)
        QudsRichDiagnostic(
          code: d.rule,
          severity: d.severity.name,
          message: d.message,
          span: SourceSpan(d.line, d.column, 1, file: d.file),
        ),
    ];
    stdout.writeln(formatRichDiagnosticsJson(rich));
    if (findings.isNotEmpty && config.strict) exitCode = 1;
    return;
  }
  for (final d in findings) {
    stdout.writeln(d);
  }
  if (fix && totalFixes > 0) {
    stdout.writeln(
        'Applied $totalFixes auto-fix(es) across $fixedFiles file(s).');
  }
  if (findings.isEmpty) {
    stdout.writeln('No lint issues found across ${files.length} file(s).');
  } else {
    stdout.writeln(
        '${findings.length} lint issue(s) found across ${files.length} file(s).');
    if (config.strict) exitCode = 1;
  }
}

void _lock(List<String> arguments) {
  var verify = false;
  var targetDir = '.';
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--verify' || arg == '--check') {
      verify = true;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for lock: $arg');
      stderr.writeln('Usage: quds lock [--verify] [dir]');
      exitCode = 64;
      return;
    } else {
      targetDir = arg;
    }
  }
  final root = Directory(targetDir).absolute;
  if (!root.existsSync()) {
    stderr.writeln('Directory not found: $targetDir');
    exitCode = 74;
    return;
  }
  final lockFile = File('${root.path}/quds.lock');
  if (verify) {
    if (!lockFile.existsSync()) {
      stderr.writeln(
          'No quds.lock found in ${root.path}. Run `quds lock` first.');
      exitCode = 1;
      return;
    }
    final expected = QudsLockfile.fromJsonString(lockFile.readAsStringSync());
    final issues = verifyQudsLockfile(root, expected);
    if (issues.isEmpty) {
      stdout.writeln(
        'Verified quds.lock (${expected.entries.length} file(s), root ${expected.rootDigest.substring(0, 12)}).',
      );
      return;
    }
    for (final issue in issues) {
      stderr.writeln('  - $issue');
    }
    stderr.writeln(
        'Lockfile verification failed (${issues.length} mismatch(es)).');
    exitCode = 1;
    return;
  }

  final generated = generateQudsLockfile(root);
  lockFile.writeAsStringSync('${generated.toJsonString()}\n');
  stdout.writeln(
    'Wrote ${lockFile.path} (${generated.entries.length} file(s), root ${generated.rootDigest.substring(0, 12)}).',
  );
}

void _audit(List<String> arguments) {
  var strict = false;
  var verifyLock = false;
  final targets = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--strict') {
      strict = true;
    } else if (arg == '--verify-lock') {
      verifyLock = true;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for audit: $arg');
      stderr
          .writeln('Usage: quds audit [--strict] [--verify-lock] [targets...]');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  if (targets.isEmpty) {
    targets.add(Directory('lib').existsSync() ? 'lib' : '.');
  }
  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open target: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (target.endsWith('.quds')) files.add(File(target));
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  final report = auditQudsFiles(files);
  stdout.write(report.formatSummary());

  if (verifyLock) {
    final root = _packageRoot(Directory.current);
    final lockFile = File('${root.path}/quds.lock');
    if (!lockFile.existsSync()) {
      stderr.writeln('quds.lock missing in ${root.path}.');
      exitCode = 1;
      return;
    }
    final expected = QudsLockfile.fromJsonString(lockFile.readAsStringSync());
    final issues = verifyQudsLockfile(root, expected);
    if (issues.isNotEmpty) {
      for (final issue in issues) {
        stderr.writeln('  [LOCK] $issue');
      }
      exitCode = 1;
      return;
    }
    stdout.writeln(
        'Lockfile verified: ${expected.entries.length} file(s) intact.');
  }

  if (strict && report.highRiskCount > 0) {
    exitCode = 1;
  }
}

Future<void> _test(List<String> arguments) async {
  final regexPatterns = <String>[];
  final plainPatterns = <String>[];
  var failFast = false;
  var enableAsserts = true;
  var reporter = 'compact';
  String? coveragePath;
  String? coverageHtmlPath;
  var watchMode = false;
  var docTests = false;
  final targets = <String>[];

  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '-n' || arg == '--name') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing pattern for $arg');
        exitCode = 64;
        return;
      }
      regexPatterns.add(arguments[++i]);
    } else if (arg.startsWith('--name=')) {
      regexPatterns.add(arg.substring('--name='.length));
    } else if (arg == '-N' || arg == '--plain-name') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing substring for $arg');
        exitCode = 64;
        return;
      }
      plainPatterns.add(arguments[++i]);
    } else if (arg.startsWith('--plain-name=')) {
      plainPatterns.add(arg.substring('--plain-name='.length));
    } else if (arg == '--fail-fast') {
      failFast = true;
    } else if (arg == '--enable-asserts') {
      enableAsserts = true;
    } else if (arg == '--no-enable-asserts') {
      enableAsserts = false;
    } else if (arg == '--coverage') {
      coveragePath = 'coverage/lcov.info';
    } else if (arg.startsWith('--coverage=')) {
      coveragePath = arg.substring('--coverage='.length);
    } else if (arg == '--html') {
      coverageHtmlPath = 'coverage/index.html';
      coveragePath ??= 'coverage/lcov.info';
    } else if (arg.startsWith('--html=')) {
      coverageHtmlPath = arg.substring('--html='.length);
      coveragePath ??= 'coverage/lcov.info';
    } else if (arg == '--watch' || arg == '-w') {
      watchMode = true;
    } else if (arg == '--doc') {
      docTests = true;
    } else if (arg == '-r' || arg == '--reporter') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      reporter = arguments[++i];
    } else if (arg.startsWith('--reporter=')) {
      reporter = arg.substring('--reporter='.length);
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for test: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  if (docTests) {
    final docTargets = targets.isEmpty
        ? [Directory('lib').existsSync() ? 'lib' : '.']
        : targets;
    final docFiles = <File>[];
    final seenDoc = <String>{};
    for (final target in docTargets) {
      final type = FileSystemEntity.typeSync(target);
      if (type == FileSystemEntityType.notFound) {
        stderr.writeln('Cannot open file: $target');
        exitCode = 74;
        return;
      }
      if (type == FileSystemEntityType.file && target.endsWith('.quds')) {
        final f = File(target);
        if (seenDoc.add(f.absolute.path)) docFiles.add(f);
      } else if (type == FileSystemEntityType.directory) {
        final collected = <File>[];
        _collectQudsFiles(Directory(target), collected, <String>{});
        for (final f in collected) {
          if (seenDoc.add(f.absolute.path)) docFiles.add(f);
        }
      }
    }
    docFiles.sort((a, b) => a.path.compareTo(b.path));
    stdout.writeln('Running doc tests...');
    final report = await runQudsDocTests(docFiles);
    if (report.total == 0) {
      stdout.writeln('No ```quds doc examples found.');
      exitCode = 0;
      return;
    }
    for (final o in report.outcomes) {
      if (o.passed) {
        stdout.writeln(
            '  ✓ ${o.example.file}:${o.example.line} (${o.example.symbolName}) — passed (${o.elapsedMs}ms)');
      } else {
        stderr.writeln(
            '  ✗ ${o.example.file}:${o.example.line} (${o.example.symbolName}) — failed: ${o.error}');
      }
    }
    stdout.writeln('Doc tests: ${report.passed}/${report.total} passed.');
    exitCode = report.allPassed ? 0 : 1;
    return;
  }
  if (reporter != 'compact' && reporter != 'expanded') {
    stderr
        .writeln('Unknown reporter: $reporter (expected compact or expanded)');
    exitCode = 64;
    return;
  }
  for (final pattern in regexPatterns) {
    try {
      RegExp(pattern);
    } on FormatException catch (error) {
      stderr.writeln('Invalid --name regex "$pattern": ${error.message}');
      exitCode = 64;
      return;
    }
  }

  final explicitSingleFile =
      targets.length == 1 && FileSystemEntity.isFileSync(targets.first);
  if (targets.isEmpty) {
    if (Directory('test').existsSync()) {
      targets.add('test');
    } else {
      targets.add('.');
    }
  }

  final rootDir = _packageRoot(Directory.current);
  final isFlutterProject =
      _flutterPackage(File('${rootDir.path}/lib/main.quds'));
  final dartTestFiles = <String>[];
  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (isFlutterProject && target.endsWith('.dart')) {
        dartTestFiles.add(target);
        continue;
      }
      if (!target.endsWith('.quds')) {
        stderr.writeln('Expected a .quds file: $target');
        exitCode = 64;
        return;
      }
      final file = File(target);
      if (seen.add(file.absolute.path)) files.add(file);
    } else if (type == FileSystemEntityType.directory) {
      final collected = <File>[];
      _collectQudsFiles(Directory(target), collected, <String>{});
      final namedTests =
          collected.where((f) => f.path.endsWith('_test.quds')).toList();
      final selected = namedTests.isNotEmpty
          ? namedTests
          : collected.where((f) {
              final text = f.readAsStringSync();
              return RegExp(r'^(test|group)\s+"|^when\s+test\s*:',
                      multiLine: true)
                  .hasMatch(text);
            }).toList();
      for (final file in selected) {
        if (seen.add(file.absolute.path)) files.add(file);
      }
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  final hasFlutterDartTests = isFlutterProject &&
      (dartTestFiles.isNotEmpty ||
          targets.any((t) {
            final dir = Directory(t);
            return dir.existsSync() &&
                dir
                    .listSync(recursive: true)
                    .any((e) => e is File && e.path.endsWith('_test.dart'));
          }));
  Future<int> runFlutterDartTests() async {
    final flutterExe = _flutterExecutable();
    if (flutterExe == null) {
      stderr.writeln('Flutter was not found. Install Flutter and retry.');
      return 1;
    }
    final entryFile = File('${rootDir.path}/lib/main.quds');
    if (entryFile.existsSync()) {
      final built =
          _writeTree(entryFile, <String>{}, announce: false, flutter: true);
      if (!built) {
        return exitCode == 0 ? 65 : exitCode;
      }
    }
    final flutterArgs = <String>[
      'test',
      '-r',
      reporter,
      for (final p in regexPatterns) ...['--name', p],
      for (final p in plainPatterns) ...['--plain-name', p],
      ...dartTestFiles,
    ];
    final child = await Process.start(flutterExe, flutterArgs,
        mode: ProcessStartMode.inheritStdio);
    return await child.exitCode;
  }

  if (files.isEmpty && hasFlutterDartTests) {
    exitCode = await runFlutterDartTests();
    return;
  }
  if (files.isEmpty) {
    stderr.writeln('No test files found.');
    exitCode = 1;
    return;
  }

  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  var passedSuites = 0;
  var worstExit = 0;
  for (var i = 0; i < files.length; i++) {
    final input = files[i];
    if (!explicitSingleFile || reporter == 'expanded') {
      ui.clearProgress();
      stdout.writeln('==> ${input.path}');
    }
    final label = files.length == 1
        ? 'Running ${input.path}'
        : '[${i + 1}/${files.length}] Running ${input.path}';
    final code = await _runTestFile(
      input,
      regexPatterns: regexPatterns,
      plainPatterns: plainPatterns,
      failFast: failFast,
      enableAsserts: enableAsserts,
      reporter: reporter,
      progressLabel: label,
    );
    if (code == 0) {
      passedSuites++;
    } else {
      if (worstExit == 0) worstExit = code;
      if (failFast) break;
    }
  }
  ui.clearProgress();
  if (!explicitSingleFile || reporter == 'expanded') {
    stdout.writeln(
        '$passedSuites/${files.length} test file${files.length == 1 ? '' : 's'} passed.');
  }
  if (hasFlutterDartTests && (worstExit == 0 || !failFast)) {
    final flutterCode = await runFlutterDartTests();
    if (flutterCode != 0 && worstExit == 0) worstExit = flutterCode;
  }
  if (coveragePath != null && files.isNotEmpty) {
    final reports = <QudsFileCoverage>[];
    final sources = <String, String>{};
    for (final f in files) {
      final src = f.readAsStringSync();
      sources[f.path] = src;
      reports.add(await collectQudsFileCoverage(
        src,
        filePath: f.path,
      ));
    }
    final outFile = writeLcovFile(reports, coveragePath);
    stdout.writeln('Wrote LCOV coverage -> ${outFile.path}');
    if (coverageHtmlPath != null) {
      final htmlFile =
          writeCoverageHtmlFile(reports, coverageHtmlPath, sources: sources);
      stdout.writeln('Wrote HTML coverage -> ${htmlFile.path}');
    }
    stdout.write(formatCoverageSummary(reports));
  }
  ui.detail(
      'Test run finished in ${ui.formatDuration(totalWatch.elapsed)} ($passedSuites/${files.length} suites passed).');
  exitCode = worstExit;

  if (watchMode) {
    stdout.writeln(
        '[watch] Watching ${files.length} test file${files.length == 1 ? '' : 's'} for changes (Ctrl+C to stop)...');
    final mtimes = <String, DateTime>{};
    List<File> scanWatched() {
      final list = <File>[...files];
      final libDir = Directory('${rootDir.path}/lib');
      if (libDir.existsSync()) {
        _collectQudsFiles(libDir, list, <String>{});
      }
      final seenPaths = <String>{};
      return [
        for (final f in list)
          if (f.existsSync() && seenPaths.add(f.absolute.path)) f,
      ];
    }

    for (final f in scanWatched()) {
      mtimes[f.absolute.path] = f.lastModifiedSync();
    }
    while (true) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final changed = <File>[];
      for (final f in scanWatched()) {
        final modified = f.lastModifiedSync();
        final prev = mtimes[f.absolute.path];
        if (prev == null || modified.isAfter(prev)) {
          mtimes[f.absolute.path] = modified;
          changed.add(f);
        }
      }
      if (changed.isEmpty) continue;
      final affected = <File>{};
      for (final c in changed) {
        final abs = c.absolute.path;
        final direct = files.where((t) => t.absolute.path == abs).toList();
        if (direct.isNotEmpty) {
          affected.addAll(direct);
        } else {
          final base = c.uri.pathSegments.last;
          final matching = files
              .where(
                  (t) => t.existsSync() && t.readAsStringSync().contains(base))
              .toList();
          affected.addAll(matching.isNotEmpty ? matching : files);
        }
      }
      stdout.writeln(
          '[watch] Changed ${changed.map((f) => f.path).join(', ')} -> re-running ${affected.length} suite(s)...');
      for (final t in affected) {
        await _runTestFile(
          t,
          regexPatterns: regexPatterns,
          plainPatterns: plainPatterns,
          failFast: failFast,
          enableAsserts: enableAsserts,
          reporter: reporter,
        );
      }
    }
  }
}

Iterable<Statement> _activeTestStatements(
    List<Statement> statements, SemanticModel semantics) sync* {
  for (final statement in statements) {
    if (semantics.skipped.contains(statement)) continue;
    if (statement is WhenStatement) {
      yield* _activeTestStatements(statement.body, semantics);
    } else {
      yield statement;
    }
  }
}

Future<int> _runTestFile(
  File input, {
  required List<String> regexPatterns,
  required List<String> plainPatterns,
  required bool failFast,
  required bool enableAsserts,
  String reporter = 'compact',
  String? progressLabel,
}) async {
  final ui = CliUi.current;
  final label = progressLabel ?? 'Running ${input.path}';
  try {
    final source = input.readAsStringSync();
    final isFlutterTest = _flutterPackage(input) &&
        (source.contains('package:flutter/') ||
            source.contains('package:flutter_test/'));
    final result = ui.phase(
      'Compiling ${input.path}',
      () => compile(source,
          file: input.path, testing: true, flutter: isFlutterTest),
    );
    if (isFlutterTest) {
      final flutterExe = _flutterExecutable();
      if (flutterExe == null) {
        stderr.writeln('Flutter was not found. Install Flutter and retry.');
        return 1;
      }
      final built = _writeTree(input, <String>{},
          announce: false, flutter: true, initial: result);
      if (!built) return exitCode == 0 ? 65 : exitCode;
      final root = _packageRoot(input.absolute.parent);
      final generated = _flutterGenerated(input, root);
      final activeTop =
          _activeTestStatements(result.program.statements, result.semantics)
              .toList();
      final hasMain = activeTop
          .whereType<FunctionDeclaration>()
          .any((f) => f.name == 'main');
      if (!hasMain) {
        final tests = activeTop.whereType<TestDeclaration>().toList();
        final calls = [
          for (final test in tests)
            '  await ${result.semantics.declarations[test]!.dartName}();',
        ].join('\n');
        final existing = generated.readAsStringSync();
        generated.writeAsStringSync(
            '$existing\nFuture<void> main() async {\n$calls\n}\n');
      }
      final flutterArgs = <String>[
        'test',
        '-r',
        reporter,
        for (final p in regexPatterns) ...['--name', p],
        for (final p in plainPatterns) ...['--plain-name', p],
        generated.path,
      ];
      ui.detail('Running: $flutterExe ${flutterArgs.join(' ')}');
      final run = await ui.spin(
        label,
        () => Process.run(flutterExe, flutterArgs, workingDirectory: root.path),
      );
      _writeQuds(run.stdout, run.stderr, result.sourceMap,
          generated.uri.pathSegments.last);
      return run.exitCode;
    }
    final activeTop =
        _activeTestStatements(result.program.statements, result.semantics)
            .toList();
    final tests = activeTop.whereType<TestDeclaration>().toList();
    final hasFilter = regexPatterns.isNotEmpty || plainPatterns.isNotEmpty;
    bool matchesName(String name) {
      for (final pattern in regexPatterns) {
        if (!RegExp(pattern).hasMatch(name)) return false;
      }
      for (final plain in plainPatterns) {
        if (!name.contains(plain)) return false;
      }
      return true;
    }

    final legacy = activeTop
        .whereType<FunctionDeclaration>()
        .where((function) =>
            (function.name == 'test' || function.name.startsWith('test')) &&
            function.parameters.isEmpty &&
            function.generator.isEmpty &&
            (!hasFilter || matchesName(function.name)))
        .toList();
    bool hasTest(TestDeclaration declaration) =>
        declaration.kind == 'test' ||
        declaration.body.whereType<TestDeclaration>().any(hasTest);
    if (!tests.any(hasTest) && legacy.isEmpty) {
      stderr.writeln('No tests found in ${input.path}');
      return 1;
    }
    // Use a separate driver so a source main() cannot bypass test discovery.
    // Only this appended bridge sees private generated test declarations.
    final occupied = result.semantics.declarations.values
        .expand((symbol) => [symbol.name, symbol.dartName])
        .toSet();
    var entry = 'qudsTestEntrypoint';
    var suffix = 0;
    while (occupied.contains(entry)) {
      entry = 'qudsTestEntrypoint${++suffix}';
    }
    final setup = StringBuffer();
    if (tests.isNotEmpty && failFast) {
      setup.writeln('  _qTestFailFast = true;');
    }
    if (tests.isNotEmpty && hasFilter) {
      final checks = <String>[
        for (final p in regexPatterns)
          'RegExp(${jsonEncode(p).replaceAll(r'$', r'\$')}).hasMatch(name)',
        for (final p in plainPatterns)
          'name.contains(${jsonEncode(p).replaceAll(r'$', r'\$')})',
      ];
      setup.writeln('  _qTestFilter = (name) => ${checks.join(' && ')};');
    }
    final calls = [
      ...tests.map((test) =>
          '  await ${result.semantics.declarations[test]!.dartName}();'),
      ...legacy.map((function) => '  ${function.isAsync ? 'await ' : ''}'
          '${result.semantics.declarations[function]!.dartName}();'),
    ].join('\n');
    // A raw failure count of 256 becomes a successful exit on POSIX.
    final status = tests.isNotEmpty ? '_qTestFailed == 0 ? 0 : 1' : '0';
    final projectPackageConfig = File(
        '${_packageRoot(input.absolute.parent).path}/.dart_tool/package_config.json');
    if (result.dart.contains('package:matcher/') &&
        _packageConfigPath() == null &&
        !projectPackageConfig.existsSync()) {
      stderr.writeln('Could not find the package config for matcher');
      return 1;
    }
    final directory = Directory.systemTemp.createTempSync('quds-test-');
    try {
      final (suite, staged) = _temporaryDartTree(input, result, directory);
      suite.writeAsStringSync('${staged.dart}\nFuture<int> $entry() async {\n'
          '$setup$calls\n  return $status;\n}\n');
      final suiteUri = jsonEncode(suite.uri.toString()).replaceAll(r'$', r'\$');
      final output = File('${directory.path}/main.dart')
        ..writeAsStringSync("import 'dart:io' as io;\n"
            'import $suiteUri as suite;\n'
            'Future<void> main() async {\n'
            '  io.exitCode = await suite.$entry();\n}\n');
      final runArgs = _withPackages(
          [if (enableAsserts) '--enable-asserts', output.path],
          input: input);
      ui.detail('Running: ${_dartExecutable()} ${runArgs.join(' ')}');
      final run = await ui.spin(
        label,
        () => Process.run(_dartExecutable(), runArgs),
      );
      _writeQuds(run.stdout, run.stderr, staged.sourceMap,
          suite.uri.pathSegments.last);
      return run.exitCode;
    } finally {
      directory.deleteSync(recursive: true);
    }
  } on CompilerException catch (error) {
    ui.clearProgress();
    _reportCompilerError(error);
    return 65;
  } on FileSystemException catch (error) {
    ui.clearProgress();
    stderr.writeln(error.message);
    return 74;
  }
}

Future<void> _format(List<String> arguments) async {
  var check = false;
  var outputMode = 'write';
  int? cliIndent;
  int? cliWidth;
  bool? cliSingleLineIf;
  var stdinQhtml = false;
  final targets = <String>[];

  int? parsePositiveInt(String flag, String raw) {
    final value = int.tryParse(raw);
    if (value == null || value < 1) {
      stderr.writeln('Invalid value for $flag: $raw');
      exitCode = 64;
      return null;
    }
    return value;
  }

  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--check' || arg == '--set-exit-if-changed') {
      check = true;
    } else if (arg == '--stdin-qhtml') {
      stdinQhtml = true;
    } else if (arg == '--stdout') {
      outputMode = 'show';
    } else if (arg == '-o' || arg == '--output') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      outputMode = arguments[++i];
    } else if (arg.startsWith('--output=')) {
      outputMode = arg.substring('--output='.length);
    } else if (arg == '--no-single-line-if') {
      cliSingleLineIf = false;
    } else if (arg == '--indent') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for --indent');
        exitCode = 64;
        return;
      }
      final parsed = parsePositiveInt('--indent', arguments[++i]);
      if (parsed == null) return;
      cliIndent = parsed;
    } else if (arg.startsWith('--indent=')) {
      final parsed =
          parsePositiveInt('--indent', arg.substring('--indent='.length));
      if (parsed == null) return;
      cliIndent = parsed;
    } else if (arg == '-l' || arg == '--width' || arg == '--line-length') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      final parsed = parsePositiveInt(arg, arguments[++i]);
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('--width=')) {
      final parsed =
          parsePositiveInt('--width', arg.substring('--width='.length));
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('--line-length=')) {
      final parsed = parsePositiveInt(
          '--line-length', arg.substring('--line-length='.length));
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('-l') && arg.length > 2) {
      final parsed = parsePositiveInt('-l', arg.substring(2));
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for format: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }

  QudsFormatConfig configForDir(Directory start) {
    var dir = start.absolute;
    while (true) {
      final manifest = File('${dir.path}${Platform.pathSeparator}quds.yaml');
      if (manifest.existsSync()) {
        try {
          return parseQudsFormatConfig(manifest.readAsStringSync());
        } catch (_) {
          return const QudsFormatConfig();
        }
      }
      final parent = dir.parent;
      if (parent.path == dir.path) return const QudsFormatConfig();
      dir = parent;
    }
  }

  if (!const {'write', 'show', 'none'}.contains(outputMode)) {
    stderr.writeln(
        'Invalid value for --output: $outputMode (expected write, show, or none)');
    exitCode = 64;
    return;
  }
  final toStdout = outputMode == 'show';
  final dryRun = outputMode == 'none' || check;

  if (stdinQhtml) {
    final cfg = configForDir(Directory.current);
    final source = await utf8.decoder.bind(stdin).join();
    final formatted = formatQhtml(
      source,
      indent: cliIndent ?? cfg.indent,
      width: cliWidth ?? cfg.width,
      singleLineIf: cliSingleLineIf ?? cfg.singleLineIf,
    );
    stdout.write(formatted);
    if (check && formatted != source) exitCode = 1;
    return;
  }

  if (targets.isEmpty) targets.add('.');

  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (!target.endsWith('.quds') && !target.endsWith('.qhtml')) {
        stderr.writeln('Expected a .quds or .qhtml file: $target');
        exitCode = 64;
        return;
      }
      final file = File(target);
      final key = file.absolute.path;
      if (seen.add(key)) files.add(file);
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen, includeQhtml: true);
    }
  }

  if (toStdout && files.length != 1) {
    stderr.writeln(
        '--stdout / --output=show requires a single .quds or .qhtml file.');
    exitCode = 64;
    return;
  }

  files.sort((a, b) => a.path.compareTo(b.path));
  var changed = 0;
  var hadError = false;
  final singleFileTarget =
      targets.length == 1 && FileSystemEntity.isFileSync(targets.first);

  final ui = CliUi.current;
  final formatWatch = Stopwatch()..start();
  for (var i = 0; i < files.length; i++) {
    final input = files[i];
    if (!toStdout) {
      ui.step(i + 1, files.length, 'Formatting ${input.path}');
    }
    try {
      final cfg = configForDir(input.parent);
      final indent = cliIndent ?? cfg.indent;
      final width = cliWidth ?? cfg.width;
      final singleLineIf = cliSingleLineIf ?? cfg.singleLineIf;
      final source = input.readAsStringSync();
      final String formatted;
      if (input.path.endsWith('.qhtml')) {
        formatted = formatQhtml(
          source,
          indent: indent,
          width: width,
          singleLineIf: singleLineIf,
        );
      } else {
        Parser(Lexer().tokenize(source, file: input.path)).parse();
        formatted = formatQuds(
          source,
          indent: indent,
          width: width,
          singleLineIf: singleLineIf,
        );
      }
      if (toStdout) {
        stdout.write(formatted);
        if (check && formatted != source) exitCode = 1;
        return;
      }
      final diff = formatted != source;
      if (dryRun) {
        if (diff) {
          ui.clearProgress();
          changed++;
          stdout.writeln('Unformatted ${input.path}');
        }
      } else {
        if (diff) {
          input.writeAsStringSync(formatted);
          changed++;
        }
        if (singleFileTarget || diff) {
          ui.clearProgress();
          stdout.writeln('Formatted ${input.path}');
        }
      }
    } on CompilerException catch (error) {
      ui.clearProgress();
      _reportCompilerError(error);
      hadError = true;
      exitCode = 65;
    } on FileSystemException catch (error) {
      ui.clearProgress();
      stderr.writeln(error.message);
      hadError = true;
      exitCode = 74;
    }
  }
  ui.clearProgress();
  if (!toStdout) {
    ui.detail(
        'Formatted ${files.length} file(s) ($changed changed) in ${ui.formatDuration(formatWatch.elapsed)}.');
  }

  if (hadError) return;
  if (check) {
    if (changed > 0) {
      exitCode = 1;
    }
    return;
  }
  if (!singleFileTarget) {
    stdout.writeln(
        'Formatted ${files.length} file${files.length == 1 ? '' : 's'} ($changed changed).');
  }
}

void _collectQudsFiles(
  Directory dir,
  List<File> out,
  Set<String> seen, {
  bool includeQhtml = false,
}) {
  const skipped = {
    '.git',
    '.dart_tool',
    '.quds_backup',
    '.quds_web',
    'build',
    'node_modules',
  };
  for (final entity in dir.listSync(followLinks: false)) {
    final name = entity.uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .lastOrNull;
    if (entity is Directory) {
      if (name != null && skipped.contains(name)) continue;
      _collectQudsFiles(entity, out, seen, includeQhtml: includeQhtml);
    } else if (entity is File &&
        (entity.path.endsWith('.quds') ||
            (includeQhtml && entity.path.endsWith('.qhtml')))) {
      final key = entity.absolute.path;
      if (seen.add(key)) out.add(entity);
    }
  }
}
