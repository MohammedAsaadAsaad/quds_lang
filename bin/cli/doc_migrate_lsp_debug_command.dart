part of '../quds.dart';

Future<void> _doc(List<String> arguments) async {
  final testing = arguments.length >= 2 && arguments[1] == 'test';
  final html = arguments.length >= 2 && arguments[1] == 'html';
  if (testing || html) {
    final path = arguments.length >= 3 ? arguments[2] : null;
    final destination = html && arguments.length == 4 ? arguments[3] : null;
    if (path == null ||
        !path.endsWith('.quds') ||
        (html && (destination == null || !destination.endsWith('.html')))) {
      stderr.writeln(testing
          ? 'Usage: quds doc test <input.quds>'
          : 'Usage: quds doc html <input.quds> <output.html>');
      exitCode = 64;
      return;
    }
    final input = File(path);
    try {
      if (testing) {
        _docTest(input);
      } else {
        _docHtml(input, File(destination!));
      }
    } on CompilerException catch (error) {
      _reportCompilerError(error);
      exitCode = 65;
    } on FileSystemException catch (error) {
      stderr.writeln(error.message);
      exitCode = 74;
    }
    return;
  }

  String? outputPath;
  String? target;
  var serve = false;
  var port = 8088;
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '-o' || arg == '--output') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      outputPath = arguments[++i];
    } else if (arg.startsWith('--output=')) {
      outputPath = arg.substring('--output='.length);
    } else if (arg == '--serve') {
      serve = true;
    } else if (arg == '--port' && i + 1 < arguments.length) {
      port = int.tryParse(arguments[++i]) ?? 8088;
    } else if (arg.startsWith('--port=')) {
      port = int.tryParse(arg.substring('--port='.length)) ?? 8088;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for doc: $arg');
      exitCode = 64;
      return;
    } else if (target == null) {
      target = arg;
    } else {
      stderr.writeln(
          'Usage: quds doc [--serve] [--port <n>] [-o/--output <path>] <input.quds|dir>');
      exitCode = 64;
      return;
    }
  }
  target ??= Directory('lib').existsSync() ? 'lib' : '.';
  final type = FileSystemEntity.typeSync(target);
  if (type == FileSystemEntityType.notFound) {
    stderr.writeln('Cannot open file: $target');
    exitCode = 74;
    return;
  }
  try {
    if (serve) {
      final files = <File>[];
      if (type == FileSystemEntityType.file) {
        files.add(File(target));
      } else {
        _collectQudsFiles(Directory(target), files, <String>{});
      }
      files.sort((a, b) => a.path.compareTo(b.path));
      final siteDir = Directory(outputPath ?? 'doc/api');
      generateSearchableDocSite(files, siteDir);
      final server = await serveDocSite(siteDir, port: port);
      stdout.writeln(
          'Serving Quds searchable docs (${files.length} file(s)) at http://${server.address.address}:${server.port}/');
      stdout.writeln('Press Ctrl+C to stop.');
      await ProcessSignal.sigint.watch().first;
      await server.close(force: true);
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (!target.endsWith('.quds')) {
        stderr.writeln('Usage: quds doc [-o/--output <path>] <input.quds|dir>');
        exitCode = 64;
        return;
      }
      final input = File(target);
      if (outputPath != null) {
        _docHtml(input, File(outputPath));
        return;
      }
      _printFileDocs(input);
      return;
    }
    final files = <File>[];
    _collectQudsFiles(Directory(target), files, <String>{});
    files.sort((a, b) => a.path.compareTo(b.path));
    if (files.isEmpty) {
      stdout.writeln('No .quds files found.');
      return;
    }
    if (outputPath != null) {
      final outDir = Directory(outputPath)..createSync(recursive: true);
      final base = Directory(target).absolute.uri.normalizePath().toFilePath();
      final prefix = base.endsWith(Platform.pathSeparator)
          ? base
          : '$base${Platform.pathSeparator}';
      for (final file in files) {
        var rel = file.absolute.uri.normalizePath().toFilePath();
        if (rel.startsWith(prefix)) rel = rel.substring(prefix.length);
        final htmlRel = rel.endsWith('.quds')
            ? '${rel.substring(0, rel.length - 5)}.html'
            : '$rel.html';
        _docHtml(file, File('${outDir.path}${Platform.pathSeparator}$htmlRel'));
      }
      return;
    }
    for (final file in files) {
      _printFileDocs(file);
    }
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  }
}

void _printFileDocs(File input) {
  final lines = input.readAsLinesSync();
  final docs = <String>[];
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].trimLeft().startsWith('///')) continue;
    final comment = lines[i].trimLeft().substring(3).trim();
    final next = i + 1 < lines.length ? lines[i + 1].trim() : '';
    docs.add(next.isEmpty ? comment : '$next — $comment');
  }
  stdout.write(docs.isEmpty ? '' : '${docs.join('\n')}\n');
}

void _docHtml(File input, File output) {
  final lines = input.readAsLinesSync();
  final title = _escape(input.uri.pathSegments.last);
  final buffer = StringBuffer()
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html><head><meta charset="utf-8"><title>$title</title></head>')
    ..writeln('<body>')
    ..writeln('<h1>$title</h1>');
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].trimLeft().startsWith('///')) continue;
    final comment = lines[i].trimLeft().substring(3).trim();
    final next = i + 1 < lines.length ? lines[i + 1].trim() : '';
    if (next.isNotEmpty && !next.startsWith('///')) {
      buffer.writeln('<h2>${_escape(next)}</h2>');
    }
    buffer.writeln('<p>${_escape(comment)}</p>');
  }
  buffer.writeln('</body></html>');
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(buffer.toString());
  stdout.writeln('Wrote ${output.path}');
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

Future<void> _benchmark(List<String> arguments) async {
  const usage =
      'Usage: quds benchmark <input.quds> [--baseline <microseconds>] '
      '[--measure] [--warmup <count>] [--repeat <count>]';
  final args = [...arguments];
  final measured = args.remove('--measure');
  int? option(String name, int? fallback) {
    final index = args.indexOf(name);
    if (index == -1) return fallback;
    if (index + 1 >= args.length) throw FormatException(usage);
    final value = int.tryParse(args[index + 1]);
    if (value == null || value < 0) {
      throw FormatException('$name must be a nonnegative integer');
    }
    args.removeRange(index, index + 2);
    return value;
  }

  final ui = CliUi.current;
  try {
    final baseline = option('--baseline', null);
    final warmup = option('--warmup', 1)!;
    final repeat = option('--repeat', 5)!;
    if (repeat < 1 ||
        repeat > 100 ||
        warmup > 100 ||
        args.length != 2 ||
        !args[1].endsWith('.quds')) {
      throw FormatException(usage);
    }
    final input = File(args[1]);
    final source = input.readAsStringSync();
    final total = Stopwatch()..start();
    final compileWatch = Stopwatch()..start();
    final result = ui.phase(
      'Compiling ${input.path}',
      () => compile(source, file: input.path),
    );
    compileWatch.stop();
    final directory = Directory.systemTemp.createTempSync('quds-bench-');
    try {
      final stageWatch = Stopwatch()..start();
      final (dart, staged) = _temporaryDartTree(input, result, directory);
      stageWatch.stop();
      final debug = await ui.spin(
        'Checking debug output (${input.path})',
        () => Process.run(
            _dartExecutable(),
            _withPackages(['run', '--enable-asserts', dart.path],
                input: input)),
      );
      final release = await ui.spin(
        'Checking release output (${input.path})',
        () => Process.run(
            _dartExecutable(),
            _withPackages(['run', '--no-enable-asserts', dart.path],
                input: input)),
      );
      if (debug.exitCode != 0 || release.exitCode != 0) {
        stderr.write(_atQuds(
            debug.exitCode != 0 ? debug.stderr : release.stderr,
            staged.sourceMap,
            dart.uri.pathSegments.last));
        exitCode = debug.exitCode != 0 ? debug.exitCode : release.exitCode;
        return;
      }
      if (debug.stdout != release.stdout) {
        stderr.writeln('Debug/release output differs');
        exitCode = 1;
        return;
      }
      stdout.writeln('parity ok');
      if (measured) {
        final compilerSamples = <int>[];
        for (var i = 0; i < warmup + repeat; i++) {
          ui.step(i + 1, warmup + repeat, 'Measuring Quds compilation');
          final watch = Stopwatch()..start();
          final next = compile(source, file: input.path);
          watch.stop();
          if (next.dart != result.dart) {
            throw StateError('Compiler output changed during measurement');
          }
          if (i >= warmup) compilerSamples.add(watch.elapsedMicroseconds);
        }
        ui.clearProgress();
        final binary =
            '${directory.path}/bench${Platform.isWindows ? '.exe' : ''}';
        final aotWatch = Stopwatch()..start();
        final aot = await ui.spin(
          'Compiling AOT executable for benchmark',
          () => Process.run(_dartExecutable(), [
            'compile',
            'exe',
            if (_packageConfigPath() case final config?) '--packages=$config',
            dart.path,
            '-o',
            binary
          ]),
        );
        aotWatch.stop();
        if (aot.exitCode != 0) {
          stderr.write(_atQuds(
              aot.stderr, staged.sourceMap, dart.uri.pathSegments.last));
          exitCode = aot.exitCode;
          return;
        }
        final runtimeSamples = <int>[];
        for (var i = 0; i < warmup + repeat; i++) {
          ui.step(i + 1, warmup + repeat, 'Running AOT benchmark sample');
          final watch = Stopwatch()..start();
          final run = Process.runSync(binary, const []);
          watch.stop();
          if (run.exitCode != 0 || run.stdout != debug.stdout) {
            ui.clearProgress();
            stderr.writeln('Measured AOT execution failed or output differs');
            stderr.write(run.stderr);
            exitCode = run.exitCode == 0 ? 1 : run.exitCode;
            return;
          }
          if (i >= warmup) runtimeSamples.add(watch.elapsedMicroseconds);
        }
        ui.clearProgress();
        Map<String, Object> samples(List<int> values) {
          final sorted = [...values]..sort();
          return {
            'samples_us': values,
            'min_us': sorted.first,
            'median_us': sorted[sorted.length ~/ 2],
            'max_us': sorted.last
          };
        }

        final version = Process.runSync(_dartExecutable(), ['--version']);
        stdout.writeln('metrics ${jsonEncode({
              'schema': 1,
              'input': input.path,
              'source_bytes': utf8.encode(source).length,
              'dart_bytes': utf8.encode(staged.dart).length,
              'dart': '${version.stdout}${version.stderr}'.trim(),
              'os': Platform.operatingSystem,
              'processors': Platform.numberOfProcessors,
              'warmup': warmup,
              'repeat': repeat,
              'initial_quds_compile_us': compileWatch.elapsedMicroseconds,
              'module_staging_us': stageWatch.elapsedMicroseconds,
              'warm_quds_compile': samples(compilerSamples),
              'dart_aot_compile_us': aotWatch.elapsedMicroseconds,
              'aot_process_execution_including_startup':
                  samples(runtimeSamples),
              'output': '${debug.stdout}',
            })}');
      }
      total.stop();
      final elapsed = total.elapsedMicroseconds;
      stdout.writeln('elapsed $elapsed');
      if (baseline != null && elapsed > baseline) {
        stderr.writeln('Benchmark regression: $elapsed > $baseline');
        exitCode = 1;
      }
    } finally {
      directory.deleteSync(recursive: true);
    }
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  } on ProcessException catch (error) {
    stderr.writeln(error.message);
    exitCode = 69;
  }
}

void _docTest(File input) {
  final source = input.readAsStringSync();
  final program = Parser(Lexer().tokenize(source, file: input.path)).parse();
  final names = <String>{
    for (final statement in program.statements)
      if (statement is FunctionDeclaration) statement.name,
    for (final statement in program.statements)
      if (statement is ClassDeclaration) statement.name,
  };
  final lines = source.split('\n');
  final examples = <String>[];
  final fence = StringBuffer();
  var inFence = false;
  final link = RegExp(r'\[([A-Za-z_][A-Za-z0-9_]*)\](?!\()');
  for (final line in lines) {
    final trimmed = line.trimLeft();
    if (!trimmed.startsWith('///')) continue;
    var body = trimmed.substring(3);
    if (body.startsWith(' ')) body = body.substring(1);
    if (body.startsWith('```')) {
      if (inFence) {
        examples.add(fence.toString());
        fence.clear();
        inFence = false;
      } else {
        inFence = true;
      }
      continue;
    }
    if (inFence) {
      fence.writeln(body);
      continue;
    }
    final found = link.firstMatch(body);
    if (found != null && !names.contains(found.group(1))) {
      throw CompilerException('E200', 'Broken link: ${found.group(1)}',
          SourceSpan(1, 1, 0, file: input.path));
    }
  }
  if (inFence) {
    throw CompilerException('E100', 'A doctest fence is not closed',
        SourceSpan(1, 1, 0, file: input.path));
  }
  for (final example in examples) {
    final directory = Directory.systemTemp.createTempSync('quds-doc-');
    try {
      final compiled = compile(example, file: input.path);
      writeSdkBundles(directory.path, compiled);
      final output = File('${directory.path}/doc.dart')
        ..writeAsStringSync(compiled.dart);
      final run = Process.runSync(
          _dartExecutable(), _withPackages([output.path], input: input));
      if (run.exitCode != 0) {
        stderr.write(run.stdout);
        stderr.write(run.stderr);
        exitCode = 65;
        return;
      }
    } on CompilerException catch (error) {
      _reportCompilerError(error);
      exitCode = 65;
      return;
    } finally {
      directory.deleteSync(recursive: true);
    }
  }
}

Future<void> _migrate(List<String> arguments) async {
  // Keep explicit `quds migrate <path/to/quds.yaml>` language-version migration.
  if (arguments.length == 2 &&
      !arguments[1].startsWith('-') &&
      (arguments[1].endsWith('.yaml') || arguments[1].endsWith('.yml'))) {
    _migrateQudsYaml(arguments[1]);
    return;
  }

  final workerOverride = Platform.environment['QUDS_MIGRATE_WORKER'];
  final Uri? worker =
      workerOverride != null && File(workerOverride).existsSync()
          ? Uri.file(workerOverride)
          : await _resolvePackageWorker('src/dart_migrate_worker.dart');
  if (worker == null) {
    stderr.writeln('Dart-to-Quds migration worker is unavailable.');
    exitCode = 1;
    return;
  }
  final ui = CliUi.current;
  ui.status('Starting Dart-to-Quds migration analyzer...');
  final config = _packageConfigPath();
  final workerEnv = <String, String>{
    ...Platform.environment,
    if (ui.verbose) 'QUDS_VERBOSE': '1',
    if (ui.quiet) 'QUDS_QUIET': '1',
  };
  final child = await Process.start(
    _dartExecutable(),
    [
      if (config != null && !worker.path.endsWith('.dill'))
        '--packages=$config',
      worker.toFilePath(),
      ...arguments.skip(1),
    ],
    environment: workerEnv,
    mode: ProcessStartMode.inheritStdio,
  );
  final termination = Platform.isWindows
      ? null
      : ProcessSignal.sigterm.watch().listen((_) => child.kill());
  try {
    exitCode = await child.exitCode;
  } finally {
    await termination?.cancel();
  }
}

void _migrateQudsYaml(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    file.writeAsStringSync('language: 1.2\n');
    stdout.writeln('Migrated $path to language 1.2');
    return;
  }
  final source = file.readAsStringSync();
  final declared =
      RegExp(r'^[ \t]*language:[ \t]*"?([^"\s#]+)"?', multiLine: true)
          .firstMatch(source)
          ?.group(1);
  if (declared != null && declared != '1.2') {
    stdout.writeln('Left $path on language $declared');
    return;
  }
  if (declared == null) {
    file.writeAsStringSync('language: 1.2\n$source');
  }
  stdout.writeln('Migrated $path to language 1.2');
}

/// Proxies the Debug Adapter Protocol to `dart debug_adapter`.
///
/// A `.quds` program is built first. Breakpoints and stopped frames use the
/// `.quds` line. The Dart adapter debugs the generated file.
Future<void> _debug(List<String> arguments) async {
  if (arguments.contains('--vm')) {
    var outbound = Future<void>.value();
    void write(Map<String, dynamic> message) {
      outbound = outbound.then((_) async {
        stdout.write(encodeFrame(message));
        await stdout.flush();
      });
    }

    final dap = QudsDapSession(
      send: write,
      readFile: (path) {
        final f = File(path);
        return f.existsSync() ? f.readAsStringSync() : null;
      },
    );
    await for (final message in _readFrames(stdin)) {
      await dap.handleMessage(message);
      if (message['command'] == 'disconnect' ||
          message['command'] == 'terminate') {
        break;
      }
    }
    await dap.dispose();
    await outbound;
    return;
  }
  final translator = DebugTranslator(build: _debugBuild);
  final target = arguments.length >= 2 ? arguments[1] : null;
  final flutter = target != null && _flutterPackage(File(target));
  final executable = flutter ? _flutterExecutable() : _dartExecutable();
  if (executable == null) {
    stderr.writeln('Flutter was not found. Install Flutter and retry.');
    exitCode = 1;
    return;
  }
  final child = await Process.start(
    executable,
    [flutter ? 'debug-adapter' : 'debug_adapter'],
    environment:
        flutter ? desktopLaunchEnvironment(Platform.environment) : null,
    includeParentEnvironment: !flutter,
    runInShell: Platform.isWindows &&
        (executable.toLowerCase().endsWith('.bat') ||
            executable.toLowerCase().endsWith('.cmd')),
    mode: ProcessStartMode.normal,
  );
  child.stderr.listen(stderr.add);
  var outbound = Future<void>.value();
  void write(Map<String, dynamic> message) {
    outbound = outbound.then((_) async {
      stdout.write(encodeFrame(message));
      await stdout.flush();
    });
  }

  var inbound = Future<void>.value();
  FlutterDebugLive? live;
  void toAdapter(Map<String, dynamic> message) {
    inbound = inbound.then((_) async {
      child.stdin.write(encodeFrame(message));
      await child.stdin.flush();
    });
  }

  void console(String message) => write({
        'seq': 0,
        'type': 'event',
        'event': 'output',
        'body': {'category': 'stderr', 'output': '$message\n'}
      });
  final fromAdapter = _readFrames(child.stdout).listen((message) {
    if (live?.adapterMessage(message) == false) return;
    if (translator.shouldPresent(message)) write(translator.present(message));
  });
  final fromEditor = _readFrames(stdin).listen((message) {
    if (flutter &&
        message['type'] == 'request' &&
        live?.request(message) == true) {
      return;
    }
    String? baseline;
    _FlutterPreparation? prepared;
    if (flutter && message['command'] == 'launch') {
      final config = message['arguments'] as Map?;
      final program = config?['program'];
      final options = config?['toolArgs'] as List? ?? const [];
      final mode = config?['flutterMode'];
      if (program is String && program.endsWith('.quds')) {
        final input = File(program).absolute;
        prepared = _prepareFlutter(input,
            guardMain: false,
            targetPlatform: _flutterPlatform(
                options.map((value) => '$value').toList(),
                device: config?['deviceId'] as String?));
        _debugFlutterGraphs[input.path] = prepared;
        if (mode != 'release' &&
            mode != 'profile' &&
            !options.any((value) =>
                {'--release', '--profile', '--no-hot'}.contains(value))) {
          baseline = prepared.snapshot();
        }
      }
    }
    final action = translator.accept(message);
    if (action.reply != null) write(action.reply!);
    void refreshMaps(_FlutterPreparation graph) {
      for (final path in graph.files()) {
        final generated =
            _flutterGenerated(File(path), _packageRoot(File(path).parent));
        final map = File('${generated.path}.map');
        translator.bind(DebugBinary(path, generated.path,
            map.existsSync() ? map.readAsStringSync() : '',
            cwd: graph.root.path));
      }
    }

    if (action.message != null) {
      if (prepared != null) refreshMaps(prepared);
      if (prepared != null && baseline != null) {
        live?.dispose();
        final graph = prepared;
        live = FlutterDebugLive(
            snapshot: graph.snapshot,
            build: graph.build,
            initialSnapshot: baseline,
            buildError: graph.error,
            refreshMaps: () => refreshMaps(graph),
            send: (value) {
              if (value['type'] == 'response') {
                write(value);
              } else {
                toAdapter(value);
              }
            },
            output: console);
      }
      toAdapter(action.message!);
    }
  });
  try {
    await Future.any(
        [fromEditor.asFuture<void>(), child.exitCode.then((_) {})]);
    live?.dispose();
    await inbound;
    await outbound;
  } finally {
    live?.dispose();
    child.kill();
    await fromEditor.cancel();
    await fromAdapter.cancel();
  }
}

DebugBinary? _debugBuild(String qudsPath, void Function(String message) fail) {
  final input = File(qudsPath);
  if (!input.existsSync()) {
    fail('No such file: $qudsPath');
    return null;
  }
  final absolute = input.absolute.path;
  if (_flutterPackage(input)) {
    final prepared = _debugFlutterGraphs.putIfAbsent(
        absolute, () => _prepareFlutter(input, guardMain: false));
    if (!prepared.build()) {
      fail(prepared.error() ?? 'Quds could not build $absolute');
      return null;
    }
    final map = File('${prepared.target.path}.map');
    return DebugBinary(absolute, prepared.target.path,
        map.existsSync() ? map.readAsStringSync() : '',
        cwd: prepared.root.path);
  }
  try {
    final result = compile(input.readAsStringSync(), file: absolute);
    final saved = exitCode;
    final flutter = _flutterPackage(input);
    final root = _packageRoot(File(absolute).parent);
    final generated =
        flutter ? _flutterGenerated(input, root) : _outputFile(input);
    exitCode = 0;
    final bool built;
    try {
      built = _writeTree(input, <String>{},
          announce: false, flutter: flutter, initial: result);
    } finally {
      exitCode = saved;
    }
    if (!built) {
      fail('Quds could not build the generated dependency graph for $absolute');
      return null;
    }
    final map = result.sourceMap ?? '';
    return DebugBinary(absolute, generated.path, map,
        cwd: flutter ? root.path : null);
  } on CompilerException catch (error) {
    fail('$error');
    return null;
  }
}

Stream<Map<String, dynamic>> _readFrames(Stream<List<int>> input) async* {
  final buffer = <int>[];
  await for (final chunk in input) {
    buffer.addAll(chunk);
    while (true) {
      final headerEnd = _headerEnd(buffer);
      if (headerEnd < 0) break;
      final header = utf8.decode(buffer.sublist(0, headerEnd));
      final match = RegExp(r'Content-Length: (\d+)').firstMatch(header);
      if (match == null) {
        stderr.writeln('Expected a Content-Length header');
        return;
      }
      final length = int.parse(match.group(1)!);
      final start = headerEnd + 4;
      if (buffer.length < start + length) break;
      final body = utf8.decode(buffer.sublist(start, start + length));
      buffer.removeRange(0, start + length);
      final decoded = jsonDecode(body);
      if (decoded is! Map) continue;
      yield decoded
          .map((key, value) => MapEntry(key.toString(), value as dynamic));
    }
  }
}

Future<void> _serve(LspSession session) async {
  // Notifications can arrive while a response is flushing. IOSink must not
  // be written while it is bound to its flush stream; serialize every frame.
  var writes = Future<void>.value();
  void send(Map<String, dynamic> message) {
    final frame = encodeFrame(message);
    writes = writes.then((_) async {
      stdout.write(frame);
      await stdout.flush();
    });
  }

  session.emit = send;
  final buffer = <int>[];
  await for (final chunk in stdin) {
    buffer.addAll(chunk);
    while (true) {
      final headerEnd = _headerEnd(buffer);
      if (headerEnd < 0) break;
      final header = utf8.decode(buffer.sublist(0, headerEnd));
      final match = RegExp(r'Content-Length: (\d+)').firstMatch(header);
      if (match == null) {
        stderr.writeln('Expected a Content-Length header');
        exitCode = 64;
        return;
      }
      final length = int.parse(match.group(1)!);
      final start = headerEnd + 4;
      if (buffer.length < start + length) break;
      final body = utf8.decode(buffer.sublist(start, start + length));
      buffer.removeRange(0, start + length);
      final decoded = jsonDecode(body);
      if (decoded is! Map) continue;
      final message = decoded
          .map((key, value) => MapEntry(key.toString(), value as dynamic));
      final exchange = session.handle(message);
      final frames = [
        if (exchange.response case final response?) response,
        ...exchange.notifications,
      ];
      for (final frame in frames) {
        send(frame);
      }
      if (frames.isNotEmpty) await writes;
    }
  }
}

int _headerEnd(List<int> buffer) {
  for (var i = 0; i + 3 < buffer.length; i++) {
    if (buffer[i] == 13 &&
        buffer[i + 1] == 10 &&
        buffer[i + 2] == 13 &&
        buffer[i + 3] == 10) {
      return i;
    }
  }
  return -1;
}

Future<Uri?> _resolvePackageWorker(String relativeLibPath) async {
  try {
    final resolved = await Isolate.resolvePackageUri(
        Uri.parse('package:quds/$relativeLibPath'));
    if (resolved != null) return resolved;
  } catch (_) {}
  final config = _packageConfigPath();
  if (config != null) {
    final file = File(config);
    final data = jsonDecode(file.readAsStringSync()) as Map;
    for (final entry in data['packages'] as List) {
      if (entry['name'] == 'quds' || entry['name'] == 'quds_lang') {
        var root = file.uri.resolve(entry['rootUri'] as String);
        if (!root.path.endsWith('/')) {
          root = root.replace(path: '${root.path}/');
        }
        return root
            .resolve(entry['packageUri'] as String? ?? 'lib/')
            .resolve(relativeLibPath);
      }
    }
  }
  final compilerRoot = await _compilerRoot();
  if (compilerRoot != null) {
    final candidate = File(
        '${compilerRoot.path}${Platform.pathSeparator}lib${Platform.pathSeparator}$relativeLibPath');
    if (candidate.existsSync()) return candidate.uri;
  }
  return null;
}

// Kept out of normal CLI imports: the Dart documentation AST parser is loaded
// only by this optional editor service, never by build/run/pub/create.
Future<void> _docPreviewService() async {
  final config = _packageConfigPath();
  final library = await _resolvePackageWorker('src/dart_doc_worker.dart');
  if (library == null) {
    stderr.writeln('Documentation preview service unavailable.');
    exitCode = 1;
    return;
  }
  final child = await Process.start(_dartExecutable(),
      [if (config != null) '--packages=$config', library.toFilePath()],
      mode: ProcessStartMode.inheritStdio);
  final termination = Platform.isWindows
      ? null
      : ProcessSignal.sigterm.watch().listen((_) => child.kill());
  try {
    exitCode = await child.exitCode;
  } finally {
    await termination?.cancel();
  }
}

Future<void> _eval(List<String> args) async {
  var sandbox = false;
  final rest = <String>[];
  for (final arg in args) {
    if (arg == '--sandbox') {
      sandbox = true;
    } else if (arg == '--scientific') {
      sandbox = false;
    } else {
      rest.add(arg);
    }
  }
  if (rest.isEmpty) {
    stderr.writeln(
        'Usage: quds eval [--sandbox|--scientific] <code-or-file.quds>');
    exitCode = 64;
    return;
  }
  final target = rest.join(' ');
  final file = File(target);
  final source = file.existsSync() ? file.readAsStringSync() : target;
  final sourceName = file.existsSync() ? file.path : '<eval>';

  final session = QudsSession(
    policy: sandbox
        ? QudsExecutionPolicy.strictSandbox()
        : QudsExecutionPolicy.scientific(),
    allowTopLevelRebind: true,
  );
  final sub = session.events.listen((event) {
    if (event is QudsPrintEvent) {
      stdout.writeln(event.text);
    }
  });
  final result = await session.run(source, file: sourceName);
  await Future<void>.delayed(Duration.zero);
  await sub.cancel();
  await session.dispose();

  if (!result.succeeded) {
    stderr.writeln('${result.error}');
    exitCode = 1;
    return;
  }
  if (result.printedLines.isEmpty && result.value != null) {
    stdout.writeln(qudsFormatValue(result.value));
  }
}

Future<void> _repl(List<String> args) async {
  final sandbox = args.contains('--sandbox');
  final session = QudsSession(
    policy: sandbox
        ? QudsExecutionPolicy.strictSandbox()
        : QudsExecutionPolicy.scientific(),
    allowTopLevelRebind: true,
  );
  final sub = session.events.listen((event) {
    if (event is QudsPrintEvent) {
      stdout.writeln(event.text);
    }
  });

  stdout.writeln(
      'Quds Interactive REPL (${sandbox ? 'strictSandbox' : 'scientific'} mode). '
      'Type :vars, :clear, :quit.');

  final buffer = StringBuffer();
  var inBlock = false;
  while (true) {
    stdout.write(inBlock ? '... ' : 'quds> ');
    final line = stdin.readLineSync();
    if (line == null) break;
    final trimmed = line.trim();

    if (!inBlock && trimmed == ':quit') break;
    if (!inBlock && trimmed == ':clear') {
      session.clear();
      stdout.writeln('Workspace cleared.');
      continue;
    }
    if (!inBlock && trimmed == ':vars') {
      final ws = session.workspace;
      if (ws.isEmpty) {
        stdout.writeln('(workspace empty)');
      } else {
        for (final entry in ws.values) {
          stdout.writeln(
              '  ${entry.mutable ? 'var ' : ''}${entry.name}: ${entry.typeName} = ${entry.summary}');
        }
      }
      continue;
    }

    if (inBlock) {
      if (trimmed.isEmpty) {
        inBlock = false;
        final res = await session.run(buffer.toString(), file: '<repl>');
        buffer.clear();
        if (!res.succeeded) {
          stderr.writeln('${res.error}');
        } else if (res.printedLines.isEmpty && res.value != null) {
          stdout.writeln('=> ${qudsFormatValue(res.value)}');
        }
      } else {
        buffer.writeln(line);
      }
      continue;
    }

    if (trimmed.isEmpty) continue;
    if (trimmed.endsWith(':')) {
      inBlock = true;
      buffer.writeln(line);
      continue;
    }

    final res = await session.run(line, file: '<repl>');
    if (!res.succeeded) {
      stderr.writeln('${res.error}');
    } else if (res.printedLines.isEmpty && res.value != null) {
      stdout.writeln('=> ${qudsFormatValue(res.value)}');
    }
  }

  await sub.cancel();
  await session.dispose();
}
