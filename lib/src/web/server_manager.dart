/// Multi-site process isolation, local IPC control channel, and server
/// registry for Quds Web (`quds serve`, `quds ps`, `quds stop`).
///
/// Each site runs in its own independent OS worker process with a private
/// loopback IPC HTTP/JSON control socket (`127.0.0.1:0` + random auth token),
/// allowing the primary `quds` CLI to:
/// - List all live web server processes with real-time telemetry over IPC
/// - Gracefully terminate any running server by `--port`, `--pid`, or `--all`
/// - Live-bump client cache versions (`bumpCacheVersion`) without restart
/// - Inspect per-server log files
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'io_server.dart';
import 'project_scaffold.dart';
import 'web_config.dart';

/// Persisted metadata for one running Quds Web worker process.
class QudsRunningServerRecord {
  const QudsRunningServerRecord({
    required this.pid,
    required this.host,
    required this.port,
    required this.uri,
    required this.rootDir,
    required this.mode,
    required this.startedAtIso,
    required this.controlPort,
    required this.controlToken,
    this.logFile,
  });

  final int pid;
  final String host;
  final int port;
  final String uri;
  final String rootDir;
  final String mode;
  final String startedAtIso;
  final int controlPort;
  final String controlToken;
  final String? logFile;

  Map<String, Object?> toJson() => {
        'pid': pid,
        'host': host,
        'port': port,
        'uri': uri,
        'rootDir': rootDir,
        'mode': mode,
        'startedAtIso': startedAtIso,
        'controlPort': controlPort,
        'controlToken': controlToken,
        if (logFile != null) 'logFile': logFile,
      };

  static QudsRunningServerRecord fromJson(Map<String, Object?> json) =>
      QudsRunningServerRecord(
        pid: (json['pid'] as num).toInt(),
        host: '${json['host'] ?? '127.0.0.1'}',
        port: (json['port'] as num).toInt(),
        uri: '${json['uri'] ?? ''}',
        rootDir: '${json['rootDir'] ?? ''}',
        mode: '${json['mode'] ?? 'full'}',
        startedAtIso: '${json['startedAtIso'] ?? ''}',
        controlPort: (json['controlPort'] as num).toInt(),
        controlToken: '${json['controlToken'] ?? ''}',
        logFile: json['logFile']?.toString(),
      );
}

/// Live telemetry snapshot fetched from a worker process over IPC.
class QudsLiveServerStatus {
  const QudsLiveServerStatus({
    required this.record,
    required this.cacheVersion,
    required this.uptimeSeconds,
    required this.totalRequests,
    required this.cacheHits,
    required this.cacheMisses,
    required this.recompiles,
    required this.notModified304,
    this.workers = 1,
    this.activeConnections = 0,
    this.rateLimited429 = 0,
    this.compressedResponses = 0,
    this.tls = false,
    this.rssMb = 0.0,
    this.maxMemoryMb = 0,
    this.maxConcurrentRequests = 256,
    this.overloaded503 = 0,
    this.memoryShed503 = 0,
  });

  final QudsRunningServerRecord record;
  final String cacheVersion;
  final int uptimeSeconds;
  final int totalRequests;
  final int cacheHits;
  final int cacheMisses;
  final int recompiles;
  final int notModified304;
  final int workers;
  final int activeConnections;
  final int rateLimited429;
  final int compressedResponses;
  final bool tls;
  final double rssMb;
  final int maxMemoryMb;
  final int maxConcurrentRequests;
  final int overloaded503;
  final int memoryShed503;

  Map<String, Object?> toJson() => {
        ...record.toJson(),
        'cacheVersion': cacheVersion,
        'uptimeSeconds': uptimeSeconds,
        'totalRequests': totalRequests,
        'cacheHits': cacheHits,
        'cacheMisses': cacheMisses,
        'recompiles': recompiles,
        'notModified304': notModified304,
        'workers': workers,
        'activeConnections': activeConnections,
        'rateLimited429': rateLimited429,
        'compressedResponses': compressedResponses,
        'tls': tls,
        'rssMb': rssMb,
        'maxMemoryMb': maxMemoryMb,
        'maxConcurrentRequests': maxConcurrentRequests,
        'overloaded503': overloaded503,
        'memoryShed503': memoryShed503,
      };
}

/// Private loopback IPC control channel attached to a running [QudsHttpServer].
class QudsServerControlChannel {
  QudsServerControlChannel({
    required this.server,
    required this.registry,
    this.logFile,
    this.onShutdownRequested,
  });

  final QudsHttpServer server;
  final QudsWebServerRegistry registry;
  final String? logFile;
  final Future<void> Function()? onShutdownRequested;

  HttpServer? _ipcServer;
  late String _token;
  final DateTime _startedAt = DateTime.now();
  QudsRunningServerRecord? _record;

  QudsRunningServerRecord? get record => _record;

  Future<QudsRunningServerRecord> start() async {
    _token = _randomToken();
    _ipcServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _ipcServer!.listen(_handleControlRequest);

    _record = QudsRunningServerRecord(
      pid: pid,
      host: server.host,
      port: server.port,
      uri: server.uri.toString(),
      rootDir: server.rootDir,
      mode: server.engine.config.mode.name,
      startedAtIso: _startedAt.toUtc().toIso8601String(),
      controlPort: _ipcServer!.port,
      controlToken: _token,
      logFile: logFile,
    );
    registry.register(_record!);
    return _record!;
  }

  Future<void> close() async {
    if (_record != null) {
      registry.unregister(pid: _record!.pid, port: _record!.port);
    }
    await _ipcServer?.close(force: true);
    _ipcServer = null;
  }

  Future<void> _handleControlRequest(HttpRequest req) async {
    try {
      final supplied = req.headers.value('x-quds-control-token');
      if (supplied != _token) {
        req.response.statusCode = 401;
        req.response.write(jsonEncode({'error': 'Unauthorized IPC token'}));
        await req.response.close();
        return;
      }

      final path = req.uri.path;
      req.response.headers.contentType = ContentType.json;

      if (req.method == 'GET' && path == '/_control/status') {
        final m = await server.collectClusterMetrics();
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'ok': true,
          'pid': pid,
          'host': server.host,
          'port': server.port,
          'uri': server.uri.toString(),
          'rootDir': server.rootDir,
          'mode': server.engine.config.mode.name,
          'cacheVersion': m.cacheVersion,
          'uptimeSeconds': DateTime.now().difference(_startedAt).inSeconds,
          'workers': m.workers,
          'activeConnections': m.activeConnections,
          'totalRequests': m.totalRequests,
          'cacheHits': m.cacheHits,
          'cacheMisses': m.cacheMisses,
          'recompiles': m.recompiles,
          'notModified304': m.notModified304,
          'rateLimited429': m.rateLimited429,
          'compressedResponses': m.compressedResponses,
          'tls': m.tls,
          'rssMb': double.parse(m.rssMb.toStringAsFixed(1)),
          'maxMemoryMb': m.maxMemoryMb,
          'maxConcurrentRequests': m.maxConcurrentRequests,
          'overloaded503': m.overloaded503,
          'memoryShed503': m.memoryShed503,
        }));
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && path == '/_control/bump-cache') {
        final raw = await utf8.decoder.bind(req).join();
        final data =
            raw.trim().isEmpty ? const <String, Object?>{} : jsonDecode(raw);
        final ver = data is Map ? '${data['version'] ?? ''}'.trim() : '';
        if (ver.isEmpty) {
          req.response.statusCode = 400;
          req.response.write(jsonEncode({'error': 'Missing version'}));
          await req.response.close();
          return;
        }
        server.bumpCacheVersion(ver);
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'ok': true,
          'cacheVersion': server.engine.activeCacheVersion,
        }));
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && path == '/_control/shutdown') {
        req.response.statusCode = 200;
        req.response
            .write(jsonEncode({'ok': true, 'stopping': true, 'pid': pid}));
        await req.response.close();
        // Trigger graceful draining shutdown right after flushing IPC reply.
        unawaited(Future<void>.microtask(() async {
          await close();
          if (onShutdownRequested != null) {
            await onShutdownRequested!();
          } else {
            await server.close(force: false);
          }
        }));
        return;
      }

      req.response.statusCode = 404;
      req.response.write(jsonEncode({'error': 'Unknown IPC endpoint'}));
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = 500;
        await req.response.close();
      } catch (_) {}
    }
  }

  static String _randomToken() {
    const hex = '0123456789abcdef';
    final rng = math.Random.secure();
    return List.generate(32, (_) => hex[rng.nextInt(16)]).join();
  }
}

/// Manages the local registry of independent Quds Web server processes and
/// communicates with each worker over its loopback IPC control channel.
class QudsWebServerRegistry {
  QudsWebServerRegistry({String? registryDir})
      : registryDir = registryDir ?? _defaultRegistryDir();

  final String registryDir;

  File get _registryFile =>
      File('$registryDir${Platform.pathSeparator}servers.json');

  Directory get logsDir =>
      Directory('$registryDir${Platform.pathSeparator}logs');

  static String _defaultRegistryDir() {
    final override = Platform.environment['QUDS_WEB_REGISTRY_DIR'];
    if (override != null && override.trim().isNotEmpty) {
      return override.trim();
    }
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    final sep = Platform.pathSeparator;
    return '$home$sep.quds${sep}web';
  }

  List<QudsRunningServerRecord> readRawRecords() {
    final f = _registryFile;
    if (!f.existsSync()) return const [];
    try {
      final raw = f.readAsStringSync().trim();
      if (raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            QudsRunningServerRecord.fromJson(item.cast<String, Object?>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  void _writeRawRecords(List<QudsRunningServerRecord> records) {
    final dir = Directory(registryDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final tmp = File('${_registryFile.path}.$pid.tmp');
    tmp.writeAsStringSync(
      const JsonEncoder.withIndent('  ')
          .convert([for (final r in records) r.toJson()]),
    );
    tmp.renameSync(_registryFile.path);
  }

  void register(QudsRunningServerRecord record) {
    final list = readRawRecords()
        .where(
            (r) => r.port != record.port && r.controlPort != record.controlPort)
        .toList()
      ..add(record);
    _writeRawRecords(list);
  }

  void unregister({int? pid, int? port}) {
    final list = readRawRecords().where((r) {
      if (pid != null && port != null) {
        return !(r.pid == pid && r.port == port);
      }
      if (pid != null && r.pid == pid) return false;
      if (port != null && r.port == port) return false;
      return true;
    }).toList();
    _writeRawRecords(list);
  }

  /// Queries EVERY registered server over its live IPC channel, prunes stale
  /// entries from the registry, and returns active statuses sorted by port.
  Future<List<QudsLiveServerStatus>> listLiveServers() async {
    final raw = readRawRecords();
    if (raw.isEmpty) return const [];

    final liveRecords = <QudsRunningServerRecord>[];
    final statuses = <QudsLiveServerStatus>[];

    for (final rec in raw) {
      final status = await pingServer(rec);
      if (status != null) {
        liveRecords.add(rec);
        statuses.add(status);
      }
    }

    if (liveRecords.length != raw.length) {
      _writeRawRecords(liveRecords);
    }

    statuses.sort((a, b) => a.record.port.compareTo(b.record.port));
    return statuses;
  }

  /// Pings one registered server over its loopback IPC control channel.
  Future<QudsLiveServerStatus?> pingServer(
    QudsRunningServerRecord record, {
    Duration timeout = const Duration(milliseconds: 900),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri =
          Uri.parse('http://127.0.0.1:${record.controlPort}/_control/status');
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set('x-quds-control-token', record.controlToken);
      final res = await req.close().timeout(timeout);
      if (res.statusCode != 200) return null;
      final body = await utf8.decoder.bind(res).join().timeout(timeout);
      final data = jsonDecode(body) as Map<String, Object?>;
      return QudsLiveServerStatus(
        record: record,
        cacheVersion: '${data['cacheVersion'] ?? 'v1'}',
        uptimeSeconds: (data['uptimeSeconds'] as num?)?.toInt() ?? 0,
        totalRequests: (data['totalRequests'] as num?)?.toInt() ?? 0,
        cacheHits: (data['cacheHits'] as num?)?.toInt() ?? 0,
        cacheMisses: (data['cacheMisses'] as num?)?.toInt() ?? 0,
        recompiles: (data['recompiles'] as num?)?.toInt() ?? 0,
        notModified304: (data['notModified304'] as num?)?.toInt() ?? 0,
        workers: (data['workers'] as num?)?.toInt() ?? 1,
        activeConnections: (data['activeConnections'] as num?)?.toInt() ?? 0,
        rateLimited429: (data['rateLimited429'] as num?)?.toInt() ?? 0,
        compressedResponses:
            (data['compressedResponses'] as num?)?.toInt() ?? 0,
        tls: data['tls'] == true,
        rssMb: (data['rssMb'] as num?)?.toDouble() ?? 0.0,
        maxMemoryMb: (data['maxMemoryMb'] as num?)?.toInt() ?? 0,
        maxConcurrentRequests:
            (data['maxConcurrentRequests'] as num?)?.toInt() ?? 256,
        overloaded503: (data['overloaded503'] as num?)?.toInt() ?? 0,
        memoryShed503: (data['memoryShed503'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Stops a running server matched by HTTP [port].
  Future<QudsRunningServerRecord?> stopByPort(int port) async {
    final live = await listLiveServers();
    for (final s in live) {
      if (s.record.port == port) {
        await _stopRecord(s.record);
        return s.record;
      }
    }
    return null;
  }

  /// Stops a running server matched by OS [pid].
  Future<QudsRunningServerRecord?> stopByPid(int pid) async {
    final live = await listLiveServers();
    for (final s in live) {
      if (s.record.pid == pid) {
        await _stopRecord(s.record);
        return s.record;
      }
    }
    return null;
  }

  /// Stops a server matching either [pidOrPort] as PID or as HTTP port.
  Future<QudsRunningServerRecord?> stopByTarget(int pidOrPort) async {
    final live = await listLiveServers();
    for (final s in live) {
      if (s.record.port == pidOrPort || s.record.pid == pidOrPort) {
        await _stopRecord(s.record);
        return s.record;
      }
    }
    return null;
  }

  /// Stops all running Quds Web servers cleanly over IPC.
  Future<List<QudsRunningServerRecord>> stopAll() async {
    final live = await listLiveServers();
    final stopped = <QudsRunningServerRecord>[];
    for (final s in live) {
      await _stopRecord(s.record);
      stopped.add(s.record);
    }
    return stopped;
  }

  /// Bumps the client cache version on a running worker over IPC without restart.
  Future<String?> bumpCacheVersionByTarget(
    int pidOrPort,
    String newVersion,
  ) async {
    final live = await listLiveServers();
    QudsRunningServerRecord? target;
    for (final s in live) {
      if (s.record.port == pidOrPort || s.record.pid == pidOrPort) {
        target = s.record;
        break;
      }
    }
    if (target == null) return null;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final uri = Uri.parse(
        'http://127.0.0.1:${target.controlPort}/_control/bump-cache',
      );
      final req = await client.postUrl(uri);
      req.headers.set('x-quds-control-token', target.controlToken);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'version': newVersion}));
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final body = await utf8.decoder.bind(res).join();
      final data = jsonDecode(body) as Map<String, Object?>;
      return data['cacheVersion']?.toString();
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _stopRecord(QudsRunningServerRecord rec) async {
    // 1. Send graceful IPC shutdown request
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final uri =
          Uri.parse('http://127.0.0.1:${rec.controlPort}/_control/shutdown');
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 2));
      req.headers.set('x-quds-control-token', rec.controlToken);
      final res = await req.close().timeout(const Duration(seconds: 2));
      await res.drain<void>();
    } catch (_) {
      // Fall through to OS signal check
    } finally {
      client.close(force: true);
    }

    // 2. Wait briefly for clean exit, then fall back to OS signal
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (DateTime.now().isBefore(deadline)) {
      final alive = await pingServer(
        rec,
        timeout: const Duration(milliseconds: 200),
      );
      if (alive == null) break;
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    final stillUp = await pingServer(
      rec,
      timeout: const Duration(milliseconds: 200),
    );
    if (stillUp != null && rec.pid != pid) {
      Process.killPid(rec.pid);
    }
    unregister(pid: rec.pid, port: rec.port);
  }

  /// Normalizes a filesystem path for reliable cross-platform comparisons
  /// (case-insensitive on Windows, forward slashes, no trailing slash).
  static String normalizePath(String p) {
    var n = p.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    if (Platform.isWindows) n = n.toLowerCase();
    return n;
  }

  /// Checks whether [host]:[port] can currently be bound by a TCP server.
  static Future<bool> isPortAvailable(String host, int port) async {
    try {
      final s = await ServerSocket.bind(host, port);
      await s.close();
      return true;
    } on SocketException {
      return false;
    }
  }

  /// Probes `[startPort .. startPort + maxAttempts - 1]` on [host] and returns
  /// the first bindable TCP port, or `null` if none is available.
  static Future<int?> findFreePort(
    String host,
    int startPort, {
    int maxAttempts = 50,
  }) async {
    for (var offset = 0; offset < maxAttempts; offset++) {
      final candidate = startPort + offset;
      if (candidate <= 0 || candidate > 65535) break;
      if (await isPortAvailable(host, candidate)) {
        return candidate;
      }
    }
    return null;
  }

  /// Polls until [host]:[port] becomes bindable (e.g. after stopping an older
  /// process on Windows) or [timeout] elapses.
  static Future<bool> waitForPortRelease(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (await isPortAvailable(host, port)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return isPortAvailable(host, port);
  }

  /// Finds the live server currently listening on [port], if any.
  Future<QudsLiveServerStatus?> findLiveServerByPort(int port) async {
    for (final s in await listLiveServers()) {
      if (s.record.port == port) return s;
    }
    return null;
  }

  /// Finds all live servers serving [projectDir].
  Future<List<QudsLiveServerStatus>> findLiveServersByRoot(
    String projectDir,
  ) async {
    final normTarget = normalizePath(Directory(projectDir).absolute.path);
    final matches = <QudsLiveServerStatus>[];
    for (final s in await listLiveServers()) {
      if (normalizePath(s.record.rootDir) == normTarget) {
        matches.add(s);
      }
    }
    return matches;
  }

  /// Spawns an independent detached OS worker process for [projectDir] and
  /// waits until it registers and responds over its IPC control channel.
  Future<QudsLiveServerStatus> spawnDetachedServer({
    required String projectDir,
    required String qudsCliEntrypoint,
    String? dartExecutable,
    QudsWebMode? mode,
    String? host,
    int? port,
    String? cacheVersion,
    String? cors,
    bool? production,
    bool? sandbox,
    int? workers,
    bool? gzip,
    bool? securityHeaders,
    int? rateLimitPerMinute,
    int? maxBodyMb,
    int? requestTimeoutMs,
    bool? trustProxy,
    String? tlsCertPath,
    String? tlsKeyPath,
    int? maxConcurrentRequests,
    int? maxMemoryMb,
    bool? reactivity,
    Duration startupTimeout = const Duration(seconds: 20),
  }) async {
    final absProject = Directory(projectDir).absolute.path;
    final dartBin = dartExecutable ?? Platform.resolvedExecutable;

    if (!logsDir.existsSync()) logsDir.createSync(recursive: true);
    final logPath =
        '${logsDir.path}${Platform.pathSeparator}server_${DateTime.now().millisecondsSinceEpoch}.log';

    final workerFlags = <String>[
      '--worker',
      '--log-file',
      logPath,
      if (mode != null) ...[
        '--mode',
        mode == QudsWebMode.apiOnly ? 'api' : 'web'
      ],
      if (host != null) ...['--host', host],
      if (port != null) ...['--port', '$port'],
      if (cacheVersion != null) ...['--cache-version', cacheVersion],
      if (cors != null) ...['--cors', cors],
      if (production == true) '--prod',
      if (sandbox == true) '--sandbox',
      if (workers != null) ...['--workers', workers == 0 ? 'auto' : '$workers'],
      if (gzip == true) '--gzip',
      if (gzip == false) '--no-gzip',
      if (securityHeaders == true) '--security-headers',
      if (rateLimitPerMinute != null) ...[
        '--rate-limit',
        '$rateLimitPerMinute'
      ],
      if (maxBodyMb != null) ...['--max-body-mb', '$maxBodyMb'],
      if (requestTimeoutMs != null) ...['--timeout-ms', '$requestTimeoutMs'],
      if (trustProxy == true) '--trust-proxy',
      if (tlsCertPath != null) ...['--tls-cert', tlsCertPath],
      if (tlsKeyPath != null) ...['--tls-key', tlsKeyPath],
      if (maxConcurrentRequests != null) ...[
        '--max-concurrent',
        '$maxConcurrentRequests'
      ],
      if (maxMemoryMb != null) ...['--max-memory-mb', '$maxMemoryMb'],
      if (reactivity == true) '--reactivity',
      if (reactivity == false) '--no-reactivity',
    ];

    final pluginFiles = discoverPluginFiles(absProject);
    final pubspec = File('$absProject${Platform.pathSeparator}pubspec.yaml');

    final List<String> procArgs;
    final String workDir;
    if (pluginFiles.isNotEmpty && pubspec.existsSync()) {
      final pkgConfig = File(
        '$absProject${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}package_config.json',
      );
      if (!pkgConfig.existsSync()) {
        var pubRes = await Process.run(
          dartBin,
          ['pub', 'get'],
          workingDirectory: absProject,
        );
        if (pubRes.exitCode != 0) {
          pubRes = await Process.run(
            dartBin,
            ['pub', 'get', '--offline'],
            workingDirectory: absProject,
          );
        }
        if (pubRes.exitCode != 0) {
          throw StateError(
            'Failed to resolve plugin dependencies in $absProject (`dart pub get` exited ${pubRes.exitCode}):\n'
            '${pubRes.stdout}${pubRes.stderr}',
          );
        }
      }
      final runner = generateAutoPluginRunner(absProject, pluginFiles);
      procArgs = ['run', runner.path, ...workerFlags];
      workDir = absProject;
    } else {
      final lowerEntry = qudsCliEntrypoint.toLowerCase();
      final isCompiledSnapshot =
          lowerEntry.endsWith('.snapshot') || lowerEntry.endsWith('.dill');
      if (isCompiledSnapshot) {
        procArgs = [
          qudsCliEntrypoint,
          'serve',
          absProject,
          ...workerFlags,
        ];
        workDir = absProject;
      } else {
        procArgs = [
          'run',
          qudsCliEntrypoint,
          'serve',
          absProject,
          ...workerFlags,
        ];
        final candidateRoot = File(qudsCliEntrypoint).parent.parent;
        final hasPubspec =
            File('${candidateRoot.path}${Platform.pathSeparator}pubspec.yaml')
                .existsSync();
        workDir = hasPubspec
            ? candidateRoot.absolute.path
            : Directory.current.absolute.path;
      }
    }

    final existingPids = {for (final r in readRawRecords()) r.pid};
    final proc = await Process.start(
      dartBin,
      procArgs,
      workingDirectory: workDir,
      environment: {
        ...Platform.environment,
        'QUDS_WEB_REGISTRY_DIR': registryDir,
      },
      mode: ProcessStartMode.detached,
    );

    final normProject = normalizePath(absProject);
    final normLogPath = normalizePath(logPath);
    final spawnedPid = proc.pid;
    final deadline = DateTime.now().add(startupTimeout);

    while (DateTime.now().isBefore(deadline)) {
      final records = readRawRecords();
      for (final rec in records) {
        final logMatches =
            rec.logFile != null && normalizePath(rec.logFile!) == normLogPath;
        final rootMatches = normalizePath(rec.rootDir) == normProject;
        final matchesSpawn = rec.pid == spawnedPid ||
            logMatches ||
            (!existingPids.contains(rec.pid) &&
                rootMatches &&
                (port != null && port != 0 && rec.port == port));
        if (matchesSpawn) {
          final status = await pingServer(rec);
          if (status != null) return status;
        }
      }
      final logFileObj = File(logPath);
      if (logFileObj.existsSync()) {
        final content = logFileObj.readAsStringSync();
        if (content.contains('[FATAL]')) {
          throw StateError(
            'Detached Quds Web server exited with a startup error.\n'
            'Log ($logPath):\n$content',
          );
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }

    final logSnippet = File(logPath).existsSync()
        ? File(logPath).readAsStringSync()
        : '(no log output)';
    throw StateError(
      'Detached Quds Web server failed to become ready within '
      '${startupTimeout.inSeconds}s.\nLog ($logPath):\n$logSnippet',
    );
  }
}
