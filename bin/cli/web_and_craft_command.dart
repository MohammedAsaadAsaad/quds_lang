part of '../quds.dart';

Future<void> _webServe(List<String> args) async {
  var rootDir = '.';
  var hasRootArg = false;
  QudsWebMode? mode;
  String? host;
  int? port;
  String? cacheVersion;
  String? cors;
  String? logFile;
  bool? prod;
  bool? sandbox;
  int? workers;
  bool? gzip;
  bool? securityHeaders;
  int? rateLimit;
  int? maxBodyMb;
  int? timeoutMs;
  bool? trustProxy;
  String? tlsCert;
  String? tlsKey;
  int? maxConcurrent;
  int? maxMemoryMb;
  bool? reactivity;
  var runStartup = false;
  var skipStartup = false;
  var foreground = false;
  var isWorker = false;
  final forwardedArgs = <String>[];

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      stdout.writeln(
        'Usage: quds web serve [dir] (or `qweb serve` / `quds serve`) '
        '[--host 127.0.0.1] [--port 8080] [--mode web|api] '
        '[--workers <N|auto>] [--max-concurrent <N>] [--max-memory-mb <MB>] '
        '[--cache-version v1] [--cors *] [--gzip|--no-gzip] '
        '[--security-headers] [--rate-limit <rpm>] [--max-body-mb <mb>] '
        '[--timeout-ms <ms>] [--trust-proxy] [--tls-cert <pem> --tls-key <pem>] '
        '[--reactivity|--no-reactivity] [--run-startup|--skip-startup] '
        '[--fg|--foreground] [--sandbox] [--prod]',
      );
      stdout.writeln(
        'All settings also support .env / .env.local (QUDS_WORKERS, '
        'QUDS_MAX_CONCURRENT_REQUESTS, QUDS_MAX_MEMORY_MB, QUDS_MAX_CACHE_ENTRIES, etc.).',
      );
      return;
    } else if (a == '--fg' || a == '--foreground') {
      foreground = true;
    } else if (a == '--run-startup') {
      runStartup = true;
      forwardedArgs.add('--run-startup');
    } else if (a == '--skip-startup') {
      skipStartup = true;
      forwardedArgs.add('--skip-startup');
    } else if (a == '--worker') {
      isWorker = true;
      foreground = true;
    } else if (a == '--log-file' && i + 1 < args.length) {
      logFile = args[++i];
    } else if (a == '--mode' && i + 1 < args.length) {
      final v = args[++i];
      mode = v == 'api' ? QudsWebMode.apiOnly : QudsWebMode.full;
      forwardedArgs.addAll(['--mode', v]);
    } else if (a == '--host' && i + 1 < args.length) {
      host = args[++i];
      forwardedArgs.addAll(['--host', host]);
    } else if (a == '--port' && i + 1 < args.length) {
      final raw = args[++i];
      port = int.tryParse(raw);
      forwardedArgs.addAll(['--port', raw]);
    } else if (a == '--cache-version' && i + 1 < args.length) {
      cacheVersion = args[++i];
      forwardedArgs.addAll(['--cache-version', cacheVersion]);
    } else if (a == '--cors' && i + 1 < args.length) {
      cors = args[++i];
      forwardedArgs.addAll(['--cors', cors]);
    } else if (a == '--workers' && i + 1 < args.length) {
      final raw = args[++i].trim().toLowerCase();
      workers = raw == 'auto' ? 0 : int.tryParse(raw);
      if (workers == null) {
        stderr.writeln(
            'Invalid --workers value "$raw". Use an integer or "auto".');
        exitCode = 64;
        return;
      }
      forwardedArgs.addAll(['--workers', raw]);
    } else if (a == '--max-concurrent' && i + 1 < args.length) {
      final raw = args[++i];
      maxConcurrent = int.tryParse(raw);
      forwardedArgs.addAll(['--max-concurrent', raw]);
    } else if (a == '--max-memory-mb' && i + 1 < args.length) {
      final raw = args[++i];
      maxMemoryMb = int.tryParse(raw);
      forwardedArgs.addAll(['--max-memory-mb', raw]);
    } else if (a == '--gzip') {
      gzip = true;
      forwardedArgs.add('--gzip');
    } else if (a == '--no-gzip') {
      gzip = false;
      forwardedArgs.add('--no-gzip');
    } else if (a == '--reactivity') {
      reactivity = true;
      forwardedArgs.add('--reactivity');
    } else if (a == '--no-reactivity') {
      reactivity = false;
      forwardedArgs.add('--no-reactivity');
    } else if (a == '--security-headers') {
      securityHeaders = true;
      forwardedArgs.add('--security-headers');
    } else if (a == '--rate-limit' && i + 1 < args.length) {
      final raw = args[++i];
      rateLimit = int.tryParse(raw);
      forwardedArgs.addAll(['--rate-limit', raw]);
    } else if (a == '--max-body-mb' && i + 1 < args.length) {
      final raw = args[++i];
      maxBodyMb = int.tryParse(raw);
      forwardedArgs.addAll(['--max-body-mb', raw]);
    } else if (a == '--timeout-ms' && i + 1 < args.length) {
      final raw = args[++i];
      timeoutMs = int.tryParse(raw);
      forwardedArgs.addAll(['--timeout-ms', raw]);
    } else if (a == '--trust-proxy') {
      trustProxy = true;
      forwardedArgs.add('--trust-proxy');
    } else if (a == '--tls-cert' && i + 1 < args.length) {
      tlsCert = args[++i];
      forwardedArgs.addAll(['--tls-cert', tlsCert]);
    } else if (a == '--tls-key' && i + 1 < args.length) {
      tlsKey = args[++i];
      forwardedArgs.addAll(['--tls-key', tlsKey]);
    } else if (a == '--prod') {
      prod = true;
      forwardedArgs.add('--prod');
    } else if (a == '--sandbox') {
      sandbox = true;
      forwardedArgs.add('--sandbox');
    } else if (!a.startsWith('-') && !hasRootArg) {
      rootDir = a;
      hasRootArg = true;
    } else {
      stderr.writeln('Unknown option for serve: $a');
      exitCode = 64;
      return;
    }
  }

  final dir = Directory(rootDir).absolute;
  if (!dir.existsSync()) {
    stderr.writeln('Directory not found: ${dir.path}');
    exitCode = 66;
    return;
  }

  final registry = QudsWebServerRegistry();

  // Pre-flight port & existing-server check (outside detached worker child)
  if (!isWorker) {
    final explicitPort = port != null;
    final fs = DirectoryWebFileSource(dir.path);
    final yamlEntry =
        fs.readFile('quds_web.yaml') ?? fs.readFile('quds_web.yml');
    final dotEnvEntry = fs.readFile('.env');
    final dotEnvLocalEntry = fs.readFile('.env.local');
    final envStore = QudsEnvStore(
      dotEnv: dotEnvEntry != null
          ? QudsEnvLoader.parse(dotEnvEntry.text, baseEnv: Platform.environment)
          : const {},
      dotEnvLocal: dotEnvLocalEntry != null
          ? QudsEnvLoader.parse(dotEnvLocalEntry.text,
              baseEnv: Platform.environment)
          : const {},
      systemEnv: Platform.environment,
    );
    final resolvedCfg = QudsWebConfig.resolve(
      yamlSource: yamlEntry?.text,
      env: envStore,
      hostOverride: host,
      portOverride: port,
    );
    final effectiveHost = resolvedCfg.host;
    final effectivePort = resolvedCfg.port;

    void setResolvedPort(int nextPort) {
      port = nextPort;
      // Update forwardedArgs so foreground plugin-runner uses the chosen port too.
      final updated = <String>[];
      var replaced = false;
      for (var i = 0; i < forwardedArgs.length; i++) {
        if (forwardedArgs[i] == '--port' && i + 1 < forwardedArgs.length) {
          updated.addAll(['--port', '$nextPort']);
          i++;
          replaced = true;
        } else {
          updated.add(forwardedArgs[i]);
        }
      }
      if (!replaced) {
        updated.addAll(['--port', '$nextPort']);
      }
      forwardedArgs
        ..clear()
        ..addAll(updated);
    }

    if (effectivePort > 0) {
      final normDir = QudsWebServerRegistry.normalizePath(dir.path);
      final existingOnPort = await registry.findLiveServerByPort(effectivePort);
      if (existingOnPort != null) {
        final sameProject = QudsWebServerRegistry.normalizePath(
              existingOnPort.record.rootDir,
            ) ==
            normDir;
        if (sameProject) {
          stdout.writeln(
            'Restarting existing Quds Web server for this project '
            '(PID ${existingOnPort.record.pid} on port $effectivePort)...',
          );
          await registry.stopByPid(existingOnPort.record.pid);
          await QudsWebServerRegistry.waitForPortRelease(
            effectiveHost,
            effectivePort,
          );
        } else if (!explicitPort) {
          final freePort = await QudsWebServerRegistry.findFreePort(
            effectiveHost,
            effectivePort + 1,
          );
          if (freePort == null) {
            stderr.writeln(
              'Port $effectivePort is in use by another Quds Web server '
              '(PID ${existingOnPort.record.pid}, ${existingOnPort.record.rootDir}), '
              'and no free fallback port was found.',
            );
            stderr.writeln(
              'Stop it with: qweb stop --port $effectivePort  |  or specify a port: qweb serve --port <port>',
            );
            exitCode = 1;
            return;
          }
          stdout.writeln(
            'Port $effectivePort is in use by another Quds Web project '
            '(PID ${existingOnPort.record.pid}) — using free port $freePort instead.',
          );
          setResolvedPort(freePort);
        } else {
          stderr.writeln(
            'Port $effectivePort is already in use by Quds Web server '
            'PID ${existingOnPort.record.pid} (${existingOnPort.record.rootDir}).',
          );
          stderr.writeln('  Stop it:        qweb stop --port $effectivePort');
          stderr.writeln(
              '  Use other port: qweb serve --port ${effectivePort + 1}');
          exitCode = 1;
          return;
        }
      }

      final targetPort = port ?? effectivePort;
      if (targetPort > 0 &&
          !await QudsWebServerRegistry.isPortAvailable(
            effectiveHost,
            targetPort,
          )) {
        if (!explicitPort) {
          final freePort = await QudsWebServerRegistry.findFreePort(
            effectiveHost,
            targetPort + 1,
          );
          if (freePort == null) {
            stderr.writeln(
              'Port $targetPort is already in use on $effectiveHost, '
              'and no free fallback port was found.',
            );
            stderr
                .writeln('Choose another port with: qweb serve --port <port>');
            exitCode = 1;
            return;
          }
          stdout.writeln(
            'Port $targetPort is already in use on $effectiveHost — using free port $freePort instead.',
          );
          setResolvedPort(freePort);
        } else {
          stderr.writeln(
            'Port $targetPort is already in use on $effectiveHost.',
          );
          stderr.writeln(
              'Choose another port with: qweb serve --port ${targetPort + 1}');
          exitCode = 1;
          return;
        }
      }
    }
  }

  // Default mode: spawn an independent background OS process with live IPC!
  if (!foreground && !isWorker) {
    final cliScript = Platform.script.toFilePath();
    final QudsLiveServerStatus status;
    try {
      status = await registry.spawnDetachedServer(
        projectDir: dir.path,
        qudsCliEntrypoint: cliScript,
        dartExecutable: _dartExecutable(),
        mode: mode,
        host: host,
        port: port,
        cacheVersion: cacheVersion,
        cors: cors,
        production: prod,
        sandbox: sandbox,
        workers: workers,
        gzip: gzip,
        securityHeaders: securityHeaders,
        rateLimitPerMinute: rateLimit,
        maxBodyMb: maxBodyMb,
        requestTimeoutMs: timeoutMs,
        trustProxy: trustProxy,
        tlsCertPath: tlsCert,
        tlsKeyPath: tlsKey,
        maxConcurrentRequests: maxConcurrent,
        maxMemoryMb: maxMemoryMb,
        reactivity: reactivity,
      );
    } on Object catch (error) {
      stderr.writeln('Failed to start Quds Web server: $error');
      exitCode = 1;
      return;
    }
    final rec = status.record;
    final memLimitStr = status.maxMemoryMb > 0
        ? '${status.rssMb.toStringAsFixed(1)} / ${status.maxMemoryMb} MB'
        : '${status.rssMb.toStringAsFixed(1)} MB';
    stdout.writeln(
      'Started independent Quds Web server process:\n'
      '  PID:     ${rec.pid}\n'
      '  URL:     ${rec.uri}\n'
      '  Workers: ${status.workers} (max concurrent: ${status.maxConcurrentRequests})\n'
      '  RAM RSS: $memLimitStr\n'
      '  Mode:    ${rec.mode}${status.tls ? ' (HTTPS/TLS)' : ''}\n'
      '  Cache:   ${status.cacheVersion}\n'
      '  Health:  ${rec.uri}/_quds/health  |  Metrics: ${rec.uri}/_quds/metrics\n'
      '  Root:    ${rec.rootDir}\n'
      '  Log:     ${rec.logFile ?? "(stdout)"}\n'
      'Manage with: quds web ps (or qweb ps)  |  quds web stop --port ${rec.port}  |  quds web stop --pid ${rec.pid}',
    );
    return;
  }

  // Foreground / plugin-runner delegation
  final pluginFiles = discoverPluginFiles(dir.path);
  final pubspecFile = File('${dir.path}${Platform.pathSeparator}pubspec.yaml');
  if (pluginFiles.isNotEmpty && !pubspecFile.existsSync() && !isWorker) {
    final fwDir = resolveFrameworkDirForProject(dir.path);
    if (fwDir != null) {
      final fwManifest = QudsFrameworkManifest.tryLoadFromDir(fwDir.path);
      if (fwManifest != null) {
        final sdkRoot = await _compilerRoot();
        await syncFrameworkDependenciesToProject(
          dir.path,
          fwManifest,
          qudsSdkPath: sdkRoot?.path,
          runPubGet: true,
          dartExecutable: _dartExecutable(),
        );
      }
    }
  }
  if (pluginFiles.isNotEmpty && pubspecFile.existsSync() && !isWorker) {
    final pkgConfig = File(
      '${dir.path}${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}package_config.json',
    );
    if (!pkgConfig.existsSync()) {
      stdout.writeln('Resolving plugin dependencies (`dart pub get`)...');
      var pubRes = await Process.run(
        _dartExecutable(),
        ['pub', 'get'],
        workingDirectory: dir.path,
      );
      if (pubRes.exitCode != 0) {
        pubRes = await Process.run(
          _dartExecutable(),
          ['pub', 'get', '--offline'],
          workingDirectory: dir.path,
        );
      }
      if (pubRes.exitCode != 0) {
        stderr.write('${pubRes.stdout}${pubRes.stderr}');
        exitCode = pubRes.exitCode;
        return;
      }
    }
    final runner = generateAutoPluginRunner(dir.path, pluginFiles);
    stdout.writeln(
      'Detected ${pluginFiles.length} plugin(s) in plugins/ -> booting via ${runner.path}',
    );
    final proc = await Process.start(
      _dartExecutable(),
      ['run', runner.path, '--worker', ...forwardedArgs],
      workingDirectory: dir.path,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await proc.exitCode;
    return;
  }

  // Worker or Foreground direct execution (always registers IPC control channel!)
  late final QudsHttpServer server;
  final completer = Completer<void>();
  late final QudsServerControlChannel control;
  try {
    server = QudsHttpServer(
      rootDir: dir.path,
      mode: mode,
      host: host,
      port: port,
      cacheVersion: cacheVersion,
      corsOrigin: cors,
      production: prod,
      sandbox: sandbox,
      workers: workers,
      gzip: gzip,
      securityHeaders: securityHeaders,
      rateLimitPerMinute: rateLimit,
      maxBodyBytes: maxBodyMb != null ? maxBodyMb * 1024 * 1024 : null,
      requestTimeoutMs: timeoutMs,
      trustProxy: trustProxy,
      tlsCertPath: tlsCert,
      tlsKeyPath: tlsKey,
      maxConcurrentRequests: maxConcurrent,
      maxMemoryMb: maxMemoryMb,
      reactivity: reactivity,
      runStartupOnBoot: !skipStartup,
      forceRunStartup: runStartup,
      logRequests: true,
      logFile: logFile,
    );
    await server.start();

    control = QudsServerControlChannel(
      server: server,
      registry: registry,
      logFile: logFile,
      onShutdownRequested: () async {
        await server.close(force: false);
        if (!completer.isCompleted) completer.complete();
      },
    );
    await control.start();
  } on Object catch (error, stack) {
    final msg = '[FATAL] Failed to start Quds Web server: $error\n$stack\n';
    if (logFile != null) {
      File(logFile)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(msg, mode: FileMode.append);
    } else {
      stderr.write(msg);
    }
    exitCode = 1;
    return;
  }

  final banner = 'Quds Web Server running at ${server.uri} '
      '(pid: $pid, workers: ${server.workerCount}, '
      'maxConcurrent: ${server.engine.config.maxConcurrentRequests}, '
      'maxMemMb: ${server.engine.config.maxMemoryMb}, '
      'mode: ${server.engine.config.mode.name}, '
      'gzip: ${server.engine.config.gzip}, '
      'cache: ${server.engine.activeCacheVersion}, '
      'native: ${server.engine.config.nativeLibraries.length})';
  if (logFile != null) {
    File(logFile)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('$banner\n', mode: FileMode.append);
  } else {
    stdout.writeln(banner);
    stdout.writeln(
        'Press Ctrl+C to stop gracefully (or run `quds web stop --port ${server.port}` / `qweb stop --port ${server.port}`).');
  }

  Future<void> triggerGracefulShutdown() async {
    await control.close();
    await server.close(force: false);
    if (!completer.isCompleted) completer.complete();
  }

  StreamSubscription<ProcessSignal>? sigIntSub;
  StreamSubscription<ProcessSignal>? sigTermSub;
  try {
    sigIntSub = ProcessSignal.sigint.watch().listen(
          (_) => triggerGracefulShutdown(),
          onError: (_) {},
        );
  } catch (_) {}
  if (!Platform.isWindows) {
    try {
      sigTermSub = ProcessSignal.sigterm.watch().listen(
            (_) => triggerGracefulShutdown(),
            onError: (_) {},
          );
    } catch (_) {}
  }

  await completer.future;
  await sigIntSub?.cancel();
  await sigTermSub?.cancel();
  await control.close();
}

Future<void> _webPs() async {
  final registry = QudsWebServerRegistry();
  final live = await registry.listLiveServers();
  if (live.isEmpty) {
    stdout.writeln('No running Quds Web server processes.');
    return;
  }
  stdout.writeln(
    '${'PID'.padRight(8)} ${'PORT'.padRight(7)} ${'WORKERS'.padRight(8)} '
    '${'RAM'.padRight(9)} ${'MODE'.padRight(7)} ${'CACHE'.padRight(7)} '
    '${'REQS'.padRight(7)} ${'ACTIVE'.padRight(7)} ${'UPTIME'.padRight(7)} ROOT',
  );
  stdout.writeln('-' * 98);
  for (final s in live) {
    final r = s.record;
    stdout.writeln(
      '${'${r.pid}'.padRight(8)} ${'${r.port}'.padRight(7)} '
      '${'${s.workers}'.padRight(8)} ${'${s.rssMb.toStringAsFixed(0)}MB'.padRight(9)} '
      '${r.mode.padRight(7)} ${s.cacheVersion.padRight(7)} '
      '${'${s.totalRequests}'.padRight(7)} ${'${s.activeConnections}'.padRight(7)} '
      '${'${s.uptimeSeconds}s'.padRight(7)} ${r.rootDir}',
    );
  }
}

Future<void> _webStop(List<String> args) async {
  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    stdout.writeln(
      'Usage: quds stop --port <port> | --pid <pid> | <pid-or-port> | --all',
    );
    return;
  }

  final registry = QudsWebServerRegistry();
  if (args.contains('--all')) {
    final stopped = await registry.stopAll();
    if (stopped.isEmpty) {
      stdout.writeln('No running Quds Web servers to stop.');
    } else {
      for (final r in stopped) {
        stdout.writeln('Stopped PID ${r.pid} (port ${r.port}, ${r.rootDir})');
      }
    }
    return;
  }

  int? targetPort;
  int? targetPid;
  int? rawTarget;
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--port' && i + 1 < args.length) {
      targetPort = int.tryParse(args[++i]);
    } else if (a == '--pid' && i + 1 < args.length) {
      targetPid = int.tryParse(args[++i]);
    } else {
      rawTarget = int.tryParse(a);
    }
  }

  QudsRunningServerRecord? stopped;
  if (targetPort != null) {
    stopped = await registry.stopByPort(targetPort);
  } else if (targetPid != null) {
    stopped = await registry.stopByPid(targetPid);
  } else if (rawTarget != null) {
    stopped = await registry.stopByTarget(rawTarget);
  } else {
    stderr.writeln(
      'Invalid target. Use: quds stop --port <port> | --pid <pid> | --all',
    );
    exitCode = 64;
    return;
  }

  if (stopped == null) {
    stderr
        .writeln('No running Quds Web server matched the specified port/PID.');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Stopped Quds Web server PID ${stopped.pid} (port ${stopped.port}, ${stopped.rootDir}).',
  );
}

Future<void> _webNewProject(
  List<String> args, {
  QudsWebMode defaultMode = QudsWebMode.full,
  bool allowDefaultCurrentDir = false,
  String commandLabel = 'qweb new',
}) async {
  var mode = defaultMode;
  var host = '127.0.0.1';
  var port = 8080;
  var force = false;
  var runPub = true;
  String? appName;
  String? frameworkSource;
  String? targetDir;

  void printUsage(IOSink sink) {
    final dirHint = allowDefaultCurrentDir ? '[dir]' : '<dir>';
    sink.writeln(
      'Usage: $commandLabel $dirHint [--web | --full | --api] [--framework <path|git|name>] [--name <app>] [--host 127.0.0.1] [--port 8080] [--no-pub] [--force]',
    );
  }

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      printUsage(stdout);
      return;
    } else if (a == '--api') {
      mode = QudsWebMode.apiOnly;
    } else if (a == '--web' || a == '--full') {
      mode = QudsWebMode.full;
    } else if (a == '--force' || a == '-f') {
      force = true;
    } else if (a == '--no-pub') {
      runPub = false;
    } else if (a == '--framework' && i + 1 < args.length) {
      frameworkSource = args[++i];
    } else if (a.startsWith('--framework=')) {
      frameworkSource = a.substring('--framework='.length);
    } else if (a == '--port' && i + 1 < args.length) {
      final parsed = int.tryParse(args[++i]);
      if (parsed == null || parsed < 1 || parsed > 65535) {
        stderr.writeln('Invalid port: ${args[i]}');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a.startsWith('--port=')) {
      final raw = a.substring('--port='.length);
      final parsed = int.tryParse(raw);
      if (parsed == null || parsed < 1 || parsed > 65535) {
        stderr.writeln('Invalid port: $raw');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a == '--host' && i + 1 < args.length) {
      host = args[++i];
    } else if (a.startsWith('--host=')) {
      host = a.substring('--host='.length);
    } else if (a == '--name' && i + 1 < args.length) {
      appName = args[++i];
    } else if (a.startsWith('--name=')) {
      appName = a.substring('--name='.length);
    } else if (a.startsWith('-')) {
      stderr.writeln('Unknown option for $commandLabel: $a');
      printUsage(stderr);
      exitCode = 64;
      return;
    } else if (targetDir == null) {
      targetDir = a;
    } else {
      stderr.writeln('Unexpected argument for $commandLabel: $a');
      printUsage(stderr);
      exitCode = 64;
      return;
    }
  }

  if (targetDir == null) {
    if (allowDefaultCurrentDir) {
      targetDir = '.';
    } else {
      printUsage(stderr);
      exitCode = 64;
      return;
    }
  }

  try {
    if (frameworkSource != null && frameworkSource.trim().isNotEmpty) {
      final sdkRoot = await _compilerRoot();
      final res = await QudsFrameworkCli.scaffoldProjectWithFramework(
        targetDir,
        frameworkSource: frameworkSource.trim(),
        mode: mode,
        appName: appName,
        host: host,
        port: port,
        overwrite: force,
        runPubGet: runPub,
        qudsSdkPath: sdkRoot?.path,
      );
      final kind = mode == QudsWebMode.apiOnly ? 'REST API' : 'Web';
      stdout.writeln(
        'Created Quds $kind project in $targetDir with framework "${res.frameworkName}" '
        '(${res.createdFiles.length} files):',
      );
      for (final rel in res.createdFiles) {
        stdout.writeln('  + $rel');
      }
      if (res.addedPubPackages.isNotEmpty) {
        stdout.writeln(
          '  [pub] Synced framework dependencies: ${res.addedPubPackages.join(', ')}',
        );
      }
      if (res.onCreateResult != null && !res.onCreateResult!.succeeded) {
        stderr.writeln(
          'Warning: framework on_create hook failed: ${res.onCreateResult!.error}',
        );
        exitCode = res.onCreateResult!.exitCode == 0
            ? 1
            : res.onCreateResult!.exitCode;
        return;
      }
      stdout.writeln('');
      stdout.writeln('Next steps:');
      stdout.writeln(
        targetDir == '.' ? '  qweb serve' : '  cd $targetDir && qweb serve',
      );
      return;
    }

    final created = scaffoldQudsWebProject(
      targetDir,
      mode: mode,
      appName: appName,
      host: host,
      port: port,
      overwrite: force,
    );
    final kind = mode == QudsWebMode.apiOnly ? 'REST API' : 'Web';
    stdout.writeln(
        'Created Quds $kind project in $targetDir (${created.length} files):');
    for (final rel in created) {
      stdout.writeln('  + $rel');
    }
    stdout.writeln('');
    stdout.writeln('Next steps:');
    if (targetDir == '.') {
      stdout.writeln('  qweb serve');
      stdout.writeln('  qweb panel --sites-root .');
    } else {
      stdout.writeln('  qweb serve $targetDir');
      stdout.writeln('  qweb panel --sites-root $targetDir');
    }
  } on StateError catch (e) {
    stderr.writeln('Error: ${e.message}');
    exitCode = 73;
  } on ArgumentError catch (e) {
    stderr.writeln('Error: ${e.message}');
    exitCode = 64;
  }
}

Future<void> _webStartupCommand(List<String> args) async {
  var dir = '.';
  var hasDir = false;
  var force = false;
  var showStatus = false;
  var reset = false;

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      stdout.writeln(
        'Usage: qweb startup [dir] [--force] [--status] [--reset]\n'
        '  Runs the project startup hook (startup.quds and/or quds_web.yaml startup: commands).\n'
        '  --force   Run even if mode is `once` and it has already completed\n'
        '  --status  Print JSON startup configuration and execution state\n'
        '  --reset   Reset the `once` completion marker so startup runs again on next boot',
      );
      return;
    } else if (a == '--force' || a == '-f') {
      force = true;
    } else if (a == '--status') {
      showStatus = true;
    } else if (a == '--reset') {
      reset = true;
    } else if (!a.startsWith('-') && !hasDir) {
      dir = a;
      hasDir = true;
    } else {
      stderr.writeln('Unknown option for startup: $a');
      exitCode = 64;
      return;
    }
  }

  final absDir = Directory(dir).absolute.path;
  if (!Directory(absDir).existsSync()) {
    stderr.writeln('Directory not found: $absDir');
    exitCode = 66;
    return;
  }

  if (reset) {
    QudsWebStartupRunner.resetState(absDir);
    stdout.writeln('Startup state reset for $absDir');
    if (!force && !showStatus) return;
  }

  if (showStatus) {
    final status = QudsWebStartupRunner.readStatus(absDir);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(status));
    return;
  }

  final res = await QudsWebStartupRunner.runIfNeeded(
    absDir,
    force: force || true,
    trigger: 'cli',
    onLog: stdout.writeln,
  );
  if (res.skipped) {
    stdout.writeln('Startup skipped: ${res.skipReason ?? 'not configured'}');
    return;
  }
  if (!res.ok) {
    stderr.writeln('Startup failed: ${res.error ?? 'unknown error'}');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Startup completed cleanly in ${res.durationMs}ms '
    '(runs: ${res.state.runCount}).',
  );
}

Future<void> _webCommand(List<String> args) async {
  void printWebUsage(IOSink sink) {
    sink.writeln('Usage (shorthand: `qweb <subcommand>`):');
    sink.writeln(
        '  quds web new <dir> [--web | --api] [--framework <path|git|name>] [--name <app>] [--host 127.0.0.1] [--port 8080] [--no-pub] [--force]');
    sink.writeln(
        '  quds web init [dir] [--web | --api] [--framework <path|git|name>] [--name <app>] [--host 127.0.0.1] [--port 8080] [--no-pub] [--force]');
    sink.writeln('  quds web serve [dir] [options]');
    sink.writeln('  quds web restart [dir] [options]');
    sink.writeln('  quds web ps | list');
    sink.writeln('  quds web stop --port <port> | --pid <pid> | --all');
    sink.writeln('  quds web logs <pid-or-port>');
    sink.writeln('  quds web bump-cache <pid-or-port> <new_version>');
    sink.writeln(
        '  quds web panel [--host 127.0.0.1] [--port 9090] [--sites-root <dir>] [--allow-ip <ip/cidr>] [--tls-cert <pem> --tls-key <pem>] [--behind-tls-proxy]');
    sink.writeln(
        '  quds web add <pkg[:^x.y.z|@^x.y.z]> [--version ^x.y.z] [--dir .] [--no-pub]');
    sink.writeln(
        '  quds web remove <pkg> [pkg2 ...] [--dir .] [--keep-plugin] [--no-pub]');
    sink.writeln('  quds web framework <install|list|remove|run> [args...]');
    sink.writeln('  quds web startup [dir] [--force] [--status] [--reset]');
    sink.writeln('  quds web craft [command] [args]');
    sink.writeln(
        '  quds web site <add|list|info|start|stop|restart|recycle|remove|bind|unbind|vdir|rewrite|header|ip>');
    sink.writeln('  quds web pool <add|list|info|recycle|remove>');
    sink.writeln('  quds web gateway <start|status|reload|stop>');
    sink.writeln('  quds web service <generate|web-config>');
    sink.writeln('  quds web test [dir] [--json]');
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printWebUsage(stdout);
    return;
  }
  final sub = args.first;
  if (sub == 'test') {
    exitCode = await runQudsWebTestRunner(args.skip(1).toList());
    return;
  }
  if (sub == 'site' ||
      sub == 'sites' ||
      sub == 'pool' ||
      sub == 'pools' ||
      sub == 'gateway' ||
      sub == 'gw' ||
      sub == 'service' ||
      sub == 'svc') {
    var cliScript = Platform.script.toFilePath();
    if (cliScript.endsWith('${Platform.pathSeparator}qweb.dart')) {
      final sibling =
          '${File(cliScript).parent.path}${Platform.pathSeparator}quds.dart';
      if (File(sibling).existsSync()) {
        cliScript = sibling;
      }
    }
    exitCode = await runQudsWebHostCli(
      sub,
      args.skip(1).toList(),
      qudsCliEntrypoint: cliScript,
    );
    return;
  }
  if (sub == 'new' || sub == 'create') {
    await _webNewProject(
      args.skip(1).toList(),
      defaultMode: QudsWebMode.full,
      allowDefaultCurrentDir: false,
      commandLabel: 'qweb $sub',
    );
    return;
  }
  if (sub == 'init') {
    await _webNewProject(
      args.skip(1).toList(),
      defaultMode: QudsWebMode.full,
      allowDefaultCurrentDir: true,
      commandLabel: 'qweb init',
    );
    return;
  }
  if (sub == 'framework' || sub == 'fw') {
    await _webFrameworkCommand(args.skip(1).toList());
    return;
  }
  if (sub == 'startup') {
    await _webStartupCommand(args.skip(1).toList());
    return;
  }
  if (sub == 'serve' || sub == 'restart') {
    await _webServe(args.skip(1).toList());
    return;
  }
  if (sub == 'list' || sub == 'ps') {
    await _webPs();
    return;
  }
  if (sub == 'stop') {
    await _webStop(args.skip(1).toList());
    return;
  }
  if (sub == 'panel') {
    await _webPanel(args.skip(1).toList());
    return;
  }
  if (sub == 'craft') {
    await _craftCommand(args.skip(1).toList());
    return;
  }
  if (sub == 'bump-cache') {
    if (args.length < 3) {
      stderr.writeln('Usage: quds web bump-cache <pid-or-port> <new_version>');
      exitCode = 64;
      return;
    }
    final target = int.tryParse(args[1]);
    if (target == null) {
      stderr.writeln('Invalid port/PID: ${args[1]}');
      exitCode = 64;
      return;
    }
    final next =
        await QudsWebServerRegistry().bumpCacheVersionByTarget(target, args[2]);
    if (next == null) {
      stderr.writeln('No running server matched $target.');
      exitCode = 1;
      return;
    }
    stdout.writeln('Updated client cache version on $target -> $next');
    return;
  }
  if (sub == 'logs') {
    if (args.length < 2) {
      stderr.writeln('Usage: quds web logs <pid-or-port>');
      exitCode = 64;
      return;
    }
    final target = int.tryParse(args[1]);
    final live = await QudsWebServerRegistry().listLiveServers();
    QudsRunningServerRecord? match;
    for (final s in live) {
      if (s.record.port == target || s.record.pid == target) {
        match = s.record;
        break;
      }
    }
    if (match == null || match.logFile == null) {
      stderr.writeln('No log file found for server $target.');
      exitCode = 1;
      return;
    }
    final f = File(match.logFile!);
    stdout.write(f.existsSync() ? f.readAsStringSync() : '(empty log)\n');
    return;
  }
  if (sub == 'remove' || sub == 'rm' || sub == 'uninstall') {
    final packages = <String>[];
    var dir = '.';
    var keepPlugin = false;
    var runPub = true;
    for (var i = 1; i < args.length; i++) {
      final a = args[i];
      if (a == '-h' || a == '--help') {
        stdout.writeln(
          'Usage: quds web remove <pkg> [pkg2 ...] [--dir .] [--keep-plugin] [--no-pub]',
        );
        return;
      } else if (a == '--dir' && i + 1 < args.length) {
        dir = args[++i];
      } else if (a.startsWith('--dir=')) {
        dir = a.substring('--dir='.length);
      } else if (a == '--keep-plugin') {
        keepPlugin = true;
      } else if (a == '--no-pub') {
        runPub = false;
      } else if (a.startsWith('-')) {
        stderr.writeln('Unknown option for web remove: $a');
        exitCode = 64;
        return;
      } else {
        packages.add(a);
      }
    }
    if (packages.isEmpty) {
      stderr.writeln(
        'Usage: quds web remove <pkg> [pkg2 ...] [--dir .] [--keep-plugin] [--no-pub]',
      );
      exitCode = 64;
      return;
    }

    var anyMissing = false;
    for (var i = 0; i < packages.length; i++) {
      final pkg = packages[i];
      final isLast = i == packages.length - 1;
      try {
        final res = await removePubPluginFromProject(
          dir,
          pkg,
          removePluginFile: !keepPlugin,
          runPubGet: runPub && isLast,
          dartExecutable: _dartExecutable(),
        );
        if (!res.changed) {
          stderr.writeln('Package "$pkg" was not found in $dir.');
          anyMissing = true;
          continue;
        }
        if (res.removedFromPubspec) {
          stdout.writeln('Removed ${res.packageName} from ${res.pubspecPath}');
        }
        for (final f in res.removedFiles) {
          stdout.writeln('Removed $f');
        }
        if (runPub && isLast && res.pubGetExitCode != 0) {
          stderr.writeln(
            'dart pub get exited with ${res.pubGetExitCode}:\n${res.pubGetOutput}',
          );
          exitCode = res.pubGetExitCode;
          return;
        }
      } on ArgumentError catch (e) {
        stderr.writeln(e.message ?? e.toString());
        exitCode = 64;
        return;
      }
    }
    if (anyMissing) {
      exitCode = 1;
    }
    return;
  }

  if (sub != 'add') {
    stderr.writeln('Unknown `quds web` subcommand: $sub');
    printWebUsage(stderr);
    exitCode = 64;
    return;
  }

  final packages = <String>[];
  var version = 'any';
  var dir = '.';
  var runPub = true;
  for (var i = 1; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      stdout.writeln(
        'Usage: quds web add <pkg[:^x.y.z|@^x.y.z]> [--version ^x.y.z] [--dir .] [--no-pub]',
      );
      return;
    } else if (a == '--version' && i + 1 < args.length) {
      version = args[++i];
    } else if (a.startsWith('--version=')) {
      version = a.substring('--version='.length);
    } else if (a == '--dir' && i + 1 < args.length) {
      dir = args[++i];
    } else if (a.startsWith('--dir=')) {
      dir = a.substring('--dir='.length);
    } else if (a == '--no-pub') {
      runPub = false;
    } else if (a.startsWith('-')) {
      stderr.writeln('Unknown option for web add: $a');
      exitCode = 64;
      return;
    } else {
      packages.add(a);
    }
  }
  if (packages.isEmpty) {
    stderr.writeln(
      'Usage: quds web add <pkg[:^x.y.z|@^x.y.z]> [--version ^x.y.z] [--dir .] [--no-pub]',
    );
    exitCode = 64;
    return;
  }
  if (packages.length > 1 && version != 'any') {
    stderr.writeln(
      'Cannot use --version with multiple packages; specify inline versions instead (e.g. `qweb add crypto:^3.0.7 http:^1.2.0`).',
    );
    exitCode = 64;
    return;
  }

  final sdkRoot = await _compilerRoot();
  for (var i = 0; i < packages.length; i++) {
    final rawPkg = packages[i];
    final isLast = i == packages.length - 1;
    try {
      final res = await addPubPluginToProject(
        dir,
        rawPkg,
        versionConstraint: version,
        qudsSdkPath: sdkRoot?.path,
        runPubGet: runPub && isLast,
        dartExecutable: _dartExecutable(),
      );
      if (res.packageName == 'auth') {
        stdout.writeln(
          'Scaffolded built-in auth middleware and routes (${res.pluginFilePath})',
        );
        continue;
      }
      final verb = res.updatedExisting ? 'Updated' : 'Added';
      stdout.writeln(
        '$verb ${res.packageName} (${res.versionConstraint}) in ${res.pubspecPath}',
      );
      stdout.writeln('Generated plugin ${res.pluginFilePath}');
      if (runPub && isLast && res.pubGetExitCode != 0) {
        stderr.writeln(
          'dart pub get exited with ${res.pubGetExitCode}:\n${res.pubGetOutput}',
        );
        exitCode = res.pubGetExitCode;
        return;
      }
      final parsedName = parsePackageVersionSpec(rawPkg).name.toLowerCase();
      final hostAlias = (parsedName == 'sqlite' ||
              parsedName == 'sqlite3' ||
              parsedName == 'postgres')
          ? 'db'
          : parsedName.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
      stdout.writeln(
        'Ready! Import in any route via: use host:$hostAlias as $hostAlias',
      );
    } on ArgumentError catch (e) {
      stderr.writeln(e.message ?? e.toString());
      exitCode = 64;
      return;
    }
  }
  stdout.writeln('Then run: quds web serve $dir (or `qweb serve $dir`)');
}

Future<void> _runCraftTokensWithAutoPlugins(
  String dir,
  List<String> tokens, {
  String? frameworkDir,
  bool globalMode = false,
}) async {
  final absDir = Directory(dir).absolute.path;
  final sdkRoot = await _compilerRoot();
  final sep = Platform.pathSeparator;

  if (!globalMode) {
    final pluginFiles = discoverPluginFiles(absDir, frameworkDir: frameworkDir);
    if (pluginFiles.isNotEmpty) {
      final fwDir = frameworkDir ?? resolveFrameworkDirForProject(absDir)?.path;
      final pubspec = File('$absDir${sep}pubspec.yaml');
      if (!pubspec.existsSync() && fwDir != null) {
        final fwManifest = QudsFrameworkManifest.tryLoadFromDir(fwDir);
        if (fwManifest != null) {
          await syncFrameworkDependenciesToProject(
            absDir,
            fwManifest,
            qudsSdkPath: sdkRoot?.path,
            runPubGet: true,
            dartExecutable: _dartExecutable(),
          );
        }
      }
      if (pubspec.existsSync()) {
        final pkgConfig =
            File('$absDir$sep.dart_tool${sep}package_config.json');
        if (!pkgConfig.existsSync()) {
          var pubRes = await Process.run(
            _dartExecutable(),
            ['pub', 'get'],
            workingDirectory: absDir,
          );
          if (pubRes.exitCode != 0) {
            pubRes = await Process.run(
              _dartExecutable(),
              ['pub', 'get', '--offline'],
              workingDirectory: absDir,
            );
          }
          if (pubRes.exitCode != 0) {
            stderr.write('${pubRes.stdout}${pubRes.stderr}');
            exitCode = pubRes.exitCode;
            return;
          }
        }
        final runner = generateAutoCraftRunner(
          absDir,
          pluginFiles,
          frameworkDir: frameworkDir,
        );
        final proc = await Process.start(
          _dartExecutable(),
          ['run', runner.path, ...tokens],
          workingDirectory: absDir,
          mode: ProcessStartMode.inheritStdio,
        );
        exitCode = await proc.exitCode;
        return;
      }
    }
  }

  final cli = QudsFrameworkCli(
    absDir,
    frameworkDir: frameworkDir,
    qudsSdkPath: sdkRoot?.path,
  );
  final result = await cli.runCommandTokens(
    tokens,
    echoToStdout: true,
    globalMode: globalMode,
  );
  if (!result.succeeded) {
    if (result.error != null) stderr.writeln(result.error);
    exitCode = result.exitCode == 0 ? 1 : result.exitCode;
  }
}

Future<void> _craftCommand(List<String> args) async {
  var dir = '.';
  String? explicitFramework;
  final rest = <String>[];
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--dir' && i + 1 < args.length) {
      dir = args[++i];
    } else if (a.startsWith('--dir=')) {
      dir = a.substring('--dir='.length);
    } else if (a == '--framework' && i + 1 < args.length) {
      explicitFramework = args[++i];
    } else if (a.startsWith('--framework=')) {
      explicitFramework = a.substring('--framework='.length);
    } else {
      rest.add(a);
    }
  }

  final cli = QudsFrameworkCli(dir, frameworkDir: explicitFramework);
  if (rest.isEmpty ||
      rest.first == 'list' ||
      rest.first == '-h' ||
      rest.first == '--help') {
    final cmds = await cli.discoverCommands();
    if (cmds.isEmpty) {
      stdout.writeln(
        'No framework or project CLI commands found in $dir.\n'
        'Add .quds commands under `cli/commands/` or configure `framework:` in quds_web.yaml.',
      );
      return;
    }
    stdout.writeln('Available Quds Craft commands (${cmds.length}):');
    for (final c in cmds) {
      stdout.writeln(
        '  ${c.name.padRight(22)} [${c.sourceLabel}] ${c.description}',
      );
    }
    stdout.writeln('\nRun: qweb craft <command> [args...] [--flags]');
    return;
  }

  await _runCraftTokensWithAutoPlugins(
    dir,
    rest,
    frameworkDir: explicitFramework,
  );
}

Future<void> _webFrameworkCommand(List<String> args) async {
  void printUsage(IOSink sink) {
    sink.writeln('Usage: qweb framework <subcommand> [options]');
    sink.writeln('');
    sink.writeln('Subcommands:');
    sink.writeln(
        '  install <path|git-url> [--link] [--force] [--no-shim]   Install a Quds Web framework and register its CLI');
    sink.writeln(
        '  list                                                    List all installed Quds Web frameworks');
    sink.writeln(
        '  remove <name|cli>                                       Uninstall a framework and remove its CLI shim');
    sink.writeln(
        '  run <name|cli> [args...]                                Execute a framework command (project-first)');
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printUsage(stdout);
    return;
  }

  final sub = args.first;
  final rest = args.skip(1).toList();
  final registry = QudsFrameworkRegistry();

  if (sub == 'list' || sub == 'ls') {
    final items = registry.list();
    if (items.isEmpty) {
      stdout.writeln('No Quds Web frameworks installed yet.');
      stdout.writeln('Install one with: qweb framework install <path|git-url>');
      return;
    }
    stdout.writeln('Installed Quds Web frameworks (${items.length}):');
    for (final r in items) {
      final modeTag = r.linked ? 'linked' : 'installed';
      stdout.writeln(
        '  ${r.name.padRight(16)} cli=${r.cliName.padRight(12)} v${r.version} [$modeTag]  ${r.path}',
      );
      if (r.description.isNotEmpty) {
        stdout.writeln('    ${r.description}');
      }
    }
    return;
  }

  if (sub == 'install' || sub == 'add') {
    var link = false;
    var force = false;
    var createShim = true;
    String? source;
    for (final a in rest) {
      if (a == '--link') {
        link = true;
      } else if (a == '--force' || a == '-f') {
        force = true;
      } else if (a == '--no-shim') {
        createShim = false;
      } else if (a == '-h' || a == '--help') {
        printUsage(stdout);
        return;
      } else if (source == null && !a.startsWith('-')) {
        source = a;
      } else {
        stderr.writeln('Unexpected argument for `qweb framework install`: $a');
        exitCode = 64;
        return;
      }
    }
    if (source == null) {
      stderr.writeln(
          'Usage: qweb framework install <path|git-url> [--link] [--force]');
      exitCode = 64;
      return;
    }
    try {
      final rec = await registry.install(
        source,
        link: link,
        force: force,
        createShim: createShim,
      );
      stdout.writeln(
        'Installed framework "${rec.name}" v${rec.version} -> ${rec.path}',
      );
      if (rec.shimPath != null) {
        stdout
            .writeln('  CLI command ready: `${rec.cliName}` (${rec.shimPath})');
      }
      stdout.writeln('  Try: ${rec.cliName} list');
    } on Object catch (e) {
      stderr.writeln('Error installing framework: $e');
      exitCode = 1;
    }
    return;
  }

  if (sub == 'remove' || sub == 'uninstall' || sub == 'rm') {
    if (rest.isEmpty) {
      stderr.writeln('Usage: qweb framework remove <name|cli>');
      exitCode = 64;
      return;
    }
    final target = rest.first;
    final removed = registry.remove(target);
    if (!removed) {
      stderr.writeln('Framework "$target" is not installed.');
      exitCode = 1;
      return;
    }
    stdout.writeln('Removed framework "$target" and its CLI shim.');
    return;
  }

  if (sub == 'run') {
    if (rest.isEmpty) {
      stderr.writeln('Usage: qweb framework run <name|cli> [command...]');
      exitCode = 64;
      return;
    }
    final fwKey = rest.first;
    final cmdArgs = rest.skip(1).toList();
    var dir = '.';
    final filteredTokens = <String>[];
    for (var i = 0; i < cmdArgs.length; i++) {
      final a = cmdArgs[i];
      if (a == '--dir' && i + 1 < cmdArgs.length) {
        dir = cmdArgs[++i];
      } else if (a.startsWith('--dir=')) {
        dir = a.substring('--dir='.length);
      } else {
        filteredTokens.add(a);
      }
    }

    final absDir = Directory(dir).absolute.path;
    final sep = Platform.pathSeparator;
    final inProject = File('$absDir${sep}quds_web.yaml').existsSync() ||
        File('$absDir${sep}quds_web.yml').existsSync();

    // Project-first resolution (Laravel artisan model!):
    // Inside a project, always prefer the project's pinned `./framework/`.
    Directory? resolvedFw;
    var globalMode = false;
    if (inProject) {
      resolvedFw = resolveFrameworkDirForProject(absDir);
      if (resolvedFw == null) {
        final rec = registry.findByNameOrCli(fwKey);
        if (rec != null && Directory(rec.path).existsSync()) {
          resolvedFw = Directory(rec.path).absolute;
        }
      }
    } else {
      globalMode = true;
      final rec = registry.findByNameOrCli(fwKey);
      if (rec != null && Directory(rec.path).existsSync()) {
        resolvedFw = Directory(rec.path).absolute;
      } else if (Directory(fwKey).existsSync()) {
        resolvedFw = Directory(fwKey).absolute;
      }
    }

    if (resolvedFw == null) {
      stderr.writeln(
        'Framework "$fwKey" is not installed and no local framework was found in $absDir.\n'
        'Install it with: qweb framework install <path|git-url>',
      );
      exitCode = 1;
      return;
    }

    final manifest = QudsFrameworkManifest.tryLoadFromDir(resolvedFw.path);
    final cliLabel = manifest?.effectiveCliName ?? fwKey;

    if (filteredTokens.isEmpty ||
        filteredTokens.first == 'list' ||
        filteredTokens.first == '-h' ||
        filteredTokens.first == '--help') {
      final cli = QudsFrameworkCli(absDir, frameworkDir: resolvedFw.path);
      final cmds = await cli.discoverCommands(
        includeProjectCommands: !globalMode,
      );
      stdout.writeln(
        '${manifest?.name ?? fwKey} v${manifest?.version ?? '0.1.0'} '
        '(${globalMode ? 'global' : 'project: $absDir'})',
      );
      if (manifest != null && manifest.description.isNotEmpty) {
        stdout.writeln('  ${manifest.description}');
      }
      stdout.writeln('\nAvailable commands (${cmds.length}):');
      for (final c in cmds) {
        final isGlob = manifest?.isGlobalCommand(c.name) == true;
        final tag = isGlob ? 'global' : c.sourceLabel;
        stdout.writeln('  ${c.name.padRight(22)} [$tag] ${c.description}');
      }
      stdout.writeln('\nRun: $cliLabel <command> [args...] [--flags]');
      return;
    }

    await _runCraftTokensWithAutoPlugins(
      absDir,
      filteredTokens,
      frameworkDir: resolvedFw.path,
      globalMode: globalMode,
    );
    return;
  }

  stderr.writeln('Unknown `qweb framework` subcommand: $sub');
  printUsage(stderr);
  exitCode = 64;
}

Future<void> _webPanel(List<String> args) async {
  var host = '127.0.0.1';
  var port = 9090;
  String? dataDir;
  String? tlsCert;
  String? tlsKey;
  var behindTlsProxy = false;
  var adminUser = 'admin';
  String? adminPassword = Platform.environment['QUDS_PANEL_ADMIN_PASSWORD'];
  final allowedIps = <String>[];
  final sitesRoots = <String>[];

  void printPanelUsage(IOSink sink) {
    sink.writeln('Usage: quds web panel [options]   (shorthand: `qweb panel`)');
    sink.writeln('');
    sink.writeln(
        'Hardened control plane & web dashboard for running Quds Web servers.');
    sink.writeln('Options:');
    sink.writeln(
        '  --host <host>              Bind host (default: 127.0.0.1; non-loopback requires TLS)');
    sink.writeln('  --port <port>              Bind port (default: 9090)');
    sink.writeln(
        '  --data-dir <dir>           Panel state/audit directory (default: ~/.quds/web/panel)');
    sink.writeln(
        '  --sites-root <dir>         Allowed site root directory (repeatable; defaults to cwd)');
    sink.writeln(
        '  --allow-ip <ip/cidr,...>   Restrict panel access to specific IPs or IPv4 CIDRs');
    sink.writeln(
        '  --tls-cert <pem>           TLS certificate chain PEM for HTTPS');
    sink.writeln('  --tls-key <pem>            TLS private key PEM for HTTPS');
    sink.writeln(
        '  --behind-tls-proxy         Allow non-loopback binding behind an HTTPS reverse proxy');
    sink.writeln(
        '  --admin-user <name>        Initial bootstrap admin username (default: admin)');
    sink.writeln(
        '  --admin-password <pass>    Initial bootstrap admin password (or QUDS_PANEL_ADMIN_PASSWORD)');
  }

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      printPanelUsage(stdout);
      return;
    } else if (a == '--host' && i + 1 < args.length) {
      host = args[++i];
    } else if (a.startsWith('--host=')) {
      host = a.substring('--host='.length);
    } else if (a == '--port' && i + 1 < args.length) {
      final parsed = int.tryParse(args[++i]);
      if (parsed == null || parsed < 0 || parsed > 65535) {
        stderr.writeln('Invalid --port value.');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a.startsWith('--port=')) {
      final parsed = int.tryParse(a.substring('--port='.length));
      if (parsed == null || parsed < 0 || parsed > 65535) {
        stderr.writeln('Invalid --port value.');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a == '--data-dir' && i + 1 < args.length) {
      dataDir = args[++i];
    } else if (a.startsWith('--data-dir=')) {
      dataDir = a.substring('--data-dir='.length);
    } else if (a == '--sites-root' && i + 1 < args.length) {
      sitesRoots.add(args[++i]);
    } else if (a.startsWith('--sites-root=')) {
      sitesRoots.add(a.substring('--sites-root='.length));
    } else if (a == '--allow-ip' && i + 1 < args.length) {
      allowedIps.addAll(args[++i].split(','));
    } else if (a.startsWith('--allow-ip=')) {
      allowedIps.addAll(a.substring('--allow-ip='.length).split(','));
    } else if (a == '--tls-cert' && i + 1 < args.length) {
      tlsCert = args[++i];
    } else if (a.startsWith('--tls-cert=')) {
      tlsCert = a.substring('--tls-cert='.length);
    } else if (a == '--tls-key' && i + 1 < args.length) {
      tlsKey = args[++i];
    } else if (a.startsWith('--tls-key=')) {
      tlsKey = a.substring('--tls-key='.length);
    } else if (a == '--behind-tls-proxy') {
      behindTlsProxy = true;
    } else if (a == '--admin-user' && i + 1 < args.length) {
      adminUser = args[++i];
    } else if (a.startsWith('--admin-user=')) {
      adminUser = a.substring('--admin-user='.length);
    } else if (a == '--admin-password' && i + 1 < args.length) {
      adminPassword = args[++i];
    } else if (a.startsWith('--admin-password=')) {
      adminPassword = a.substring('--admin-password='.length);
    } else {
      stderr.writeln('Unknown option for `quds web panel`: $a');
      printPanelUsage(stderr);
      exitCode = 64;
      return;
    }
  }

  if (sitesRoots.isEmpty) {
    sitesRoots.add(Directory.current.absolute.path);
  }

  final registry = QudsWebServerRegistry();
  final store = QudsPanelStore(
    dataDir: dataDir,
    allowedSiteRoots: sitesRoots,
  );
  final generatedPass = store.ensureBootstrapAdmin(
    username: adminUser,
    password: adminPassword,
  );

  var cliScript = Platform.script.toFilePath();
  if (cliScript.endsWith('${Platform.pathSeparator}qweb.dart')) {
    final sibling =
        '${File(cliScript).parent.path}${Platform.pathSeparator}quds.dart';
    if (File(sibling).existsSync()) {
      cliScript = sibling;
    }
  }

  final panel = QudsPanelServer(
    store: store,
    registry: registry,
    host: host,
    port: port,
    tlsCertPath: tlsCert,
    tlsKeyPath: tlsKey,
    behindTlsProxy: behindTlsProxy,
    allowedIps: allowedIps,
    qudsCliEntrypoint: cliScript,
  );

  try {
    await panel.start();
  } on Object catch (error) {
    stderr.writeln('Failed to start Quds Web Panel: $error');
    exitCode = 1;
    return;
  }

  stdout.writeln('Quds Web Panel running at ${panel.uri}');
  stdout.writeln('  Data dir:      ${store.dataDir}');
  stdout.writeln('  Allowed roots: ${store.allowedSiteRoots.join(", ")}');
  stdout.writeln(
    '  Security:      PBKDF2-SHA256 • 2FA TOTP • Ed25519 Device Auth • CSRF • Strict CSP'
    '${panel.isSecureTransport ? " • TLS" : " • Loopback-Only"}',
  );
  if (generatedPass != null) {
    stdout.writeln('');
    stdout.writeln('Initial admin credentials (shown once):');
    stdout.writeln('  Username: $adminUser');
    stdout.writeln('  Password: $generatedPass');
    stdout.writeln(
        'Tip: Enable 2FA TOTP in the Security tab right after signing in.');
  }
  stdout.writeln('');
  stdout.writeln('Press Ctrl+C to stop Quds Web Panel gracefully.');

  final done = Completer<void>();
  Future<void> shutdown() async {
    if (done.isCompleted) return;
    done.complete();
    await panel.close(force: false);
    stdout.writeln('Quds Web Panel stopped.');
  }

  StreamSubscription<ProcessSignal>? sigInt;
  StreamSubscription<ProcessSignal>? sigTerm;
  sigInt = ProcessSignal.sigint.watch().listen((_) => unawaited(shutdown()));
  if (!Platform.isWindows) {
    sigTerm =
        ProcessSignal.sigterm.watch().listen((_) => unawaited(shutdown()));
  }
  await done.future;
  await sigInt.cancel();
  await sigTerm?.cancel();
}

// ---------------------------------------------------------------------------
// QBC Binary Bytecode & Ed25519 Keygen CLI Commands
// ---------------------------------------------------------------------------

Uint8List _loadKeyFileOrBase64(String pathOrEncoded, int expectedBytes) {
  final f = File(pathOrEncoded);
  final raw =
      f.existsSync() ? f.readAsStringSync().trim() : pathOrEncoded.trim();
  final decoded = decodeBase64UrlStrict(raw);
  if (decoded.length != expectedBytes) {
    throw FormatException(
      'Expected $expectedBytes-byte key in `$pathOrEncoded`, got ${decoded.length} bytes.',
    );
  }
  return decoded;
}

Future<void> _keygenCommand(List<String> args) async {
  var prefix = 'quds_signing';
  for (var i = 0; i < args.length; i++) {
    if ((args[i] == '-o' || args[i] == '--out') && i + 1 < args.length) {
      prefix = args[++i];
    } else if (args[i] == '-h' || args[i] == '--help') {
      stdout.writeln('Usage: quds keygen [-o <prefix>]');
      stdout.writeln(
          'Generates an RFC 8032 Ed25519 signing key pair (<prefix>.key and <prefix>.pub).');
      return;
    }
  }
  final pair = generateEd25519KeyPair();
  final keyFile = File('$prefix.key');
  final pubFile = File('$prefix.pub');
  keyFile.parent.createSync(recursive: true);
  keyFile.writeAsStringSync('${pair.seedBase64Url}\n');
  pubFile.writeAsStringSync('${pair.publicKeyBase64Url}\n');
  stdout.writeln('Generated Ed25519 key pair:');
  stdout.writeln('  Private seed: ${keyFile.path} (KEEP SECRET)');
  stdout.writeln('  Public key:   ${pubFile.path}');
  stdout.writeln('  Fingerprint:  ${pair.fingerprint}');
}
