/// Production-grade `dart:io` HTTP/HTTPS server (`QudsHttpServer`),
/// multi-core parallel `Isolate` worker cluster (`shared: true`),
/// filesystem-backed [DirectoryWebFileSource], rate limiting, gzip compression,
/// security headers, health/metrics endpoints, and graceful shutdown draining.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../interpreter/host_bridge.dart';
import 'ffi_loader.dart';
import 'framework_manifest.dart';
import 'multipart_parser.dart';
import 'startup_runner.dart';
import 'web_config.dart';
import 'web_engine.dart';
import 'web_plugin.dart';
import 'web_router.dart';
import 'web_types.dart';

/// Filesystem-backed [QudsWebFileSource] with fast mtime+size+content version
/// stamps enabling surgical hot-swap whenever any single file changes on disk.
class DirectoryWebFileSource implements QudsWebFileSource {
  DirectoryWebFileSource(String rootPath)
      : rootDir = Directory(rootPath).absolute;

  final Directory rootDir;

  File? _safeResolve(String relativePath) {
    final norm =
        relativePath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
    if (norm.isEmpty || norm.split('/').contains('..')) return null;
    final full = File('${rootDir.path}${Platform.pathSeparator}'
        '${norm.replaceAll('/', Platform.pathSeparator)}');
    final absRoot = rootDir.path;
    final absTarget = full.absolute.path;
    if (absTarget != absRoot &&
        !absTarget.startsWith('$absRoot${Platform.pathSeparator}')) {
      return null;
    }
    return full;
  }

  @override
  bool exists(String relativePath) {
    final f = _safeResolve(relativePath);
    return f != null && f.existsSync();
  }

  @override
  QudsWebFileEntry? readFile(String relativePath) {
    final f = _safeResolve(relativePath);
    if (f == null || !f.existsSync()) return null;
    final stat = f.statSync();
    final stamp = '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
    final lower = relativePath.toLowerCase();
    final isText = lower.endsWith('.quds') ||
        lower.endsWith('.qhtml') ||
        lower.endsWith('.yaml') ||
        lower.endsWith('.yml') ||
        lower.endsWith('.env') ||
        lower.contains('.env.') ||
        lower.endsWith('.css') ||
        lower.endsWith('.js') ||
        lower.endsWith('.json') ||
        lower.endsWith('.svg') ||
        lower.endsWith('.txt') ||
        lower.endsWith('.html');

    if (isText) {
      final content = f.readAsStringSync();
      return QudsWebFileEntry(
        relativePath: relativePath.replaceAll('\\', '/'),
        versionStamp: '$stamp:${fnv1aHex(content)}',
        textContent: content,
      );
    }
    final bytes = f.readAsBytesSync();
    return QudsWebFileEntry(
      relativePath: relativePath.replaceAll('\\', '/'),
      versionStamp: '$stamp:${fnv1aBytesHex(bytes)}',
      bytes: Uint8List.fromList(bytes),
    );
  }

  @override
  List<String> listFiles({String prefix = ''}) {
    final normPrefix =
        prefix.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+|/+$'), '');
    final base = normPrefix.isEmpty
        ? rootDir
        : Directory('${rootDir.path}${Platform.pathSeparator}'
            '${normPrefix.replaceAll('/', Platform.pathSeparator)}');
    if (!base.existsSync()) return const [];

    final rootPath = rootDir.path;
    final out = <String>[];
    for (final entity in base.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final abs = entity.absolute.path;
      if (!abs.startsWith('$rootPath${Platform.pathSeparator}')) continue;
      final rel = abs
          .substring(rootPath.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      if (rel.startsWith('.quds_web/') || rel.startsWith('.dart_tool/')) {
        continue;
      }
      out.add(rel);
    }
    out.sort();
    return out;
  }
}

/// Result of a per-IP rate-limit check.
class QudsRateLimitDecision {
  const QudsRateLimitDecision({
    required this.allowed,
    required this.limit,
    required this.remaining,
    required this.retryAfterSeconds,
  });

  final bool allowed;
  final int limit;
  final int remaining;
  final int retryAfterSeconds;
}

class _TokenBucket {
  _TokenBucket(this.tokens, this.lastRefillMs);
  double tokens;
  int lastRefillMs;
}

/// Lightweight bounded per-IP token-bucket rate limiter.
class QudsRateLimiter {
  QudsRateLimiter(this.requestsPerMinute, {this.maxTrackedIps = 4096});

  final int requestsPerMinute;
  final int maxTrackedIps;
  final Map<String, _TokenBucket> _buckets = {};

  int get trackedIpCount => _buckets.length;

  QudsRateLimitDecision check(String ip) {
    if (requestsPerMinute <= 0) {
      return const QudsRateLimitDecision(
        allowed: true,
        limit: 0,
        remaining: 0,
        retryAfterSeconds: 0,
      );
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final refillPerMs = requestsPerMinute / 60000.0;
    final cap = requestsPerMinute.toDouble();

    if (_buckets.length >= maxTrackedIps && !_buckets.containsKey(ip)) {
      _evictStale(nowMs);
    }

    final bucket = _buckets.putIfAbsent(ip, () => _TokenBucket(cap, nowMs));
    final elapsedMs = nowMs - bucket.lastRefillMs;
    if (elapsedMs > 0) {
      bucket.tokens = (bucket.tokens + elapsedMs * refillPerMs).clamp(0.0, cap);
      bucket.lastRefillMs = nowMs;
    }

    if (bucket.tokens >= 1.0) {
      bucket.tokens -= 1.0;
      return QudsRateLimitDecision(
        allowed: true,
        limit: requestsPerMinute,
        remaining: bucket.tokens.floor(),
        retryAfterSeconds: 0,
      );
    }

    final missing = 1.0 - bucket.tokens;
    final retrySec = ((missing / refillPerMs) / 1000.0).ceil().clamp(1, 60);
    return QudsRateLimitDecision(
      allowed: false,
      limit: requestsPerMinute,
      remaining: 0,
      retryAfterSeconds: retrySec,
    );
  }

  /// Evicts stale/excess IP buckets under memory pressure.
  void trimStale() {
    _evictStale(DateTime.now().millisecondsSinceEpoch);
  }

  void _evictStale(int nowMs) {
    final cutoff = nowMs - 120000;
    _buckets.removeWhere((_, b) => b.lastRefillMs < cutoff);
    if (_buckets.length >= maxTrackedIps) {
      final dropCount = (maxTrackedIps ~/ 4).clamp(1, _buckets.length);
      final toRemove = _buckets.keys.take(dropCount).toList();
      for (final k in toRemove) {
        _buckets.remove(k);
      }
    }
  }
}

/// Aggregated runtime telemetry across a single server or multi-worker cluster.
class QudsHttpServerMetrics {
  const QudsHttpServerMetrics({
    required this.pid,
    required this.workers,
    required this.workerRespawns,
    required this.uptimeSeconds,
    required this.cacheVersion,
    required this.draining,
    required this.tls,
    required this.totalRequests,
    required this.activeConnections,
    required this.cacheHits,
    required this.cacheMisses,
    required this.recompiles,
    required this.notModified304,
    required this.rateLimited429,
    required this.payloadTooLarge413,
    required this.timeouts504,
    required this.serverErrors5xx,
    required this.compressedResponses,
    required this.bytesSent,
    this.overloaded503 = 0,
    this.memoryShed503 = 0,
    this.rssMb = 0.0,
    this.maxMemoryMb = 0,
    this.maxConcurrentRequests = 0,
    this.activeSessions = 0,
    this.cachedArtifacts = 0,
  });

  final int pid;
  final int workers;
  final int workerRespawns;
  final int uptimeSeconds;
  final String cacheVersion;
  final bool draining;
  final bool tls;
  final int totalRequests;
  final int activeConnections;
  final int cacheHits;
  final int cacheMisses;
  final int recompiles;
  final int notModified304;
  final int rateLimited429;
  final int payloadTooLarge413;
  final int timeouts504;
  final int serverErrors5xx;
  final int compressedResponses;
  final int bytesSent;
  final int overloaded503;
  final int memoryShed503;
  final double rssMb;
  final int maxMemoryMb;
  final int maxConcurrentRequests;
  final int activeSessions;
  final int cachedArtifacts;

  Map<String, Object?> toJson() => {
        'pid': pid,
        'workers': workers,
        'workerRespawns': workerRespawns,
        'uptimeSeconds': uptimeSeconds,
        'cacheVersion': cacheVersion,
        'draining': draining,
        'tls': tls,
        'totalRequests': totalRequests,
        'activeConnections': activeConnections,
        'maxConcurrentRequests': maxConcurrentRequests,
        'rssMb': double.parse(rssMb.toStringAsFixed(1)),
        'maxMemoryMb': maxMemoryMb,
        'activeSessions': activeSessions,
        'cachedArtifacts': cachedArtifacts,
        'cacheHits': cacheHits,
        'cacheMisses': cacheMisses,
        'recompiles': recompiles,
        'notModified304': notModified304,
        'rateLimited429': rateLimited429,
        'overloaded503': overloaded503,
        'memoryShed503': memoryShed503,
        'payloadTooLarge413': payloadTooLarge413,
        'timeouts504': timeouts504,
        'serverErrors5xx': serverErrors5xx,
        'compressedResponses': compressedResponses,
        'bytesSent': bytesSent,
      };

  /// Standard Prometheus / OpenMetrics text exposition format.
  String toPrometheusText() {
    final b = StringBuffer()
      ..writeln('# HELP quds_http_requests_total Total HTTP requests handled.')
      ..writeln('# TYPE quds_http_requests_total counter')
      ..writeln('quds_http_requests_total $totalRequests')
      ..writeln('# HELP quds_http_active_connections In-flight HTTP requests.')
      ..writeln('# TYPE quds_http_active_connections gauge')
      ..writeln('quds_http_active_connections $activeConnections')
      ..writeln('# HELP quds_http_max_concurrent_requests Concurrency cap.')
      ..writeln('# TYPE quds_http_max_concurrent_requests gauge')
      ..writeln('quds_http_max_concurrent_requests $maxConcurrentRequests')
      ..writeln('# HELP quds_process_rss_mb Process resident set memory in MB.')
      ..writeln('# TYPE quds_process_rss_mb gauge')
      ..writeln('quds_process_rss_mb ${rssMb.toStringAsFixed(1)}')
      ..writeln('# HELP quds_process_max_memory_mb Configured RSS cap in MB.')
      ..writeln('# TYPE quds_process_max_memory_mb gauge')
      ..writeln('quds_process_max_memory_mb $maxMemoryMb')
      ..writeln('# HELP quds_http_workers Active parallel worker isolates.')
      ..writeln('# TYPE quds_http_workers gauge')
      ..writeln('quds_http_workers $workers')
      ..writeln('# HELP quds_http_worker_respawns Auto-healed worker crashes.')
      ..writeln('# TYPE quds_http_worker_respawns counter')
      ..writeln('quds_http_worker_respawns $workerRespawns')
      ..writeln('# HELP quds_http_uptime_seconds Server uptime in seconds.')
      ..writeln('# TYPE quds_http_uptime_seconds gauge')
      ..writeln('quds_http_uptime_seconds $uptimeSeconds')
      ..writeln('# HELP quds_http_active_sessions Active in-memory sessions.')
      ..writeln('# TYPE quds_http_active_sessions gauge')
      ..writeln('quds_http_active_sessions $activeSessions')
      ..writeln(
          '# HELP quds_http_cached_artifacts Cached compiled bytecode units.')
      ..writeln('# TYPE quds_http_cached_artifacts gauge')
      ..writeln('quds_http_cached_artifacts $cachedArtifacts')
      ..writeln('# HELP quds_http_cache_hits_total Route/template cache hits.')
      ..writeln('# TYPE quds_http_cache_hits_total counter')
      ..writeln('quds_http_cache_hits_total $cacheHits')
      ..writeln('# HELP quds_http_304_total HTTP 304 Not Modified responses.')
      ..writeln('# TYPE quds_http_304_total counter')
      ..writeln('quds_http_304_total $notModified304')
      ..writeln('# HELP quds_http_429_total Rate-limited HTTP 429 responses.')
      ..writeln('# TYPE quds_http_429_total counter')
      ..writeln('quds_http_429_total $rateLimited429')
      ..writeln('# HELP quds_http_503_overloaded_total Concurrency-shed 503s.')
      ..writeln('# TYPE quds_http_503_overloaded_total counter')
      ..writeln('quds_http_503_overloaded_total $overloaded503')
      ..writeln('# HELP quds_http_503_memory_total Memory-shed 503s.')
      ..writeln('# TYPE quds_http_503_memory_total counter')
      ..writeln('quds_http_503_memory_total $memoryShed503')
      ..writeln('# HELP quds_http_5xx_total Server HTTP 5xx errors.')
      ..writeln('# TYPE quds_http_5xx_total counter')
      ..writeln('quds_http_5xx_total $serverErrors5xx')
      ..writeln('# HELP quds_http_gzip_total Gzip-compressed responses.')
      ..writeln('# TYPE quds_http_gzip_total counter')
      ..writeln('quds_http_gzip_total $compressedResponses')
      ..writeln('# HELP quds_http_bytes_sent_total Total response bytes sent.')
      ..writeln('# TYPE quds_http_bytes_sent_total counter')
      ..writeln('quds_http_bytes_sent_total $bytesSent');
    return b.toString();
  }
}

class _PayloadTooLargeException implements Exception {
  const _PayloadTooLargeException(this.maxBytes);
  final int maxBytes;
}

class _WorkerHandle {
  _WorkerHandle({
    required this.workerId,
    required this.isolate,
    required this.commandPort,
    required this.exitPort,
  });

  final int workerId;
  final Isolate isolate;
  final SendPort commandPort;
  final ReceivePort exitPort;
}

/// Real production-ready `dart:io` HTTP/HTTPS server wrapping [QudsWebEngine].
///
/// Capabilities:
/// - Multi-core parallel `Isolate` worker cluster (`workers: N` or `0` = auto)
///   sharing the same socket (`shared: true`) with crash auto-respawn
/// - Native TLS / HTTPS (`tlsCertPath` + `tlsKeyPath`)
/// - Automatic Gzip compression (`Accept-Encoding: gzip`)
/// - Security hardening headers (`nosniff`, `X-Frame-Options`, `HSTS`, etc.)
/// - Per-IP token-bucket rate limiter (`429 Too Many Requests` + `Retry-After`)
/// - Streaming max-body enforcement (`413`) + per-request timeout (`504`)
/// - Built-in `/_quds/health`, `/_quds/ready`, and `/_quds/metrics` (JSON/Prometheus)
/// - Coordinated graceful shutdown draining across all worker isolates
class QudsHttpServer {
  QudsHttpServer({
    required String rootDir,
    QudsWebMode? mode,
    String? host,
    int? port,
    String? cacheVersion,
    String? corsOrigin,
    bool? production,
    bool? sandbox,
    int? workers,
    bool? gzip,
    bool? securityHeaders,
    int? rateLimitPerMinute,
    int? maxBodyBytes,
    int? requestTimeoutMs,
    bool? trustProxy,
    String? tlsCertPath,
    String? tlsKeyPath,
    bool? healthEndpoints,
    int? gracefulShutdownMs,
    int? maxConcurrentRequests,
    int? backlog,
    int? idleTimeoutSec,
    int? maxMemoryMb,
    int? maxCacheEntries,
    int? maxSessions,
    int? sessionTtlMinutes,
    int? maxRateLimitIps,
    int? gzipMinBytes,
    int? vmMaxSteps,
    int? vmMaxCollectionLength,
    int? vmMaxStringLength,
    int? vmMaxCallDepth,
    bool? reactivity,
    List<QudsHostModule> hostModules = const [],
    List<QudsWebPlugin> plugins = const [],
    this.logRequests = false,
    this.logFile,
    this.runStartupOnBoot = true,
    this.forceRunStartup = false,
    int workerId = 0,
    bool isSiblingWorker = false,
    int? clusterTotalWorkers,
  })  : rootDir = Directory(rootDir).absolute.path,
        fileSource = DirectoryWebFileSource(rootDir),
        _startupHostModules = List<QudsHostModule>.unmodifiable(hostModules),
        _startupPlugins = List<QudsWebPlugin>.unmodifiable(plugins),
        _hasCustomInMemoryExtensions =
            hostModules.isNotEmpty || plugins.isNotEmpty,
        _modeOverride = mode,
        _corsOverride = corsOrigin,
        _productionOverride = production,
        _sandboxOverride = sandbox,
        _gzipOverride = gzip,
        _securityHeadersOverride = securityHeaders,
        _rateLimitOverride = rateLimitPerMinute,
        _maxBodyBytesOverride = maxBodyBytes,
        _requestTimeoutMsOverride = requestTimeoutMs,
        _trustProxyOverride = trustProxy,
        _tlsCertPathOverride = tlsCertPath,
        _tlsKeyPathOverride = tlsKeyPath,
        _healthEndpointsOverride = healthEndpoints,
        _gracefulShutdownMsOverride = gracefulShutdownMs,
        _maxConcurrentOverride = maxConcurrentRequests,
        _backlogOverride = backlog,
        _idleTimeoutSecOverride = idleTimeoutSec,
        _maxMemoryMbOverride = maxMemoryMb,
        _maxCacheEntriesOverride = maxCacheEntries,
        _maxSessionsOverride = maxSessions,
        _sessionTtlMinutesOverride = sessionTtlMinutes,
        _maxRateLimitIpsOverride = maxRateLimitIps,
        _gzipMinBytesOverride = gzipMinBytes,
        _vmMaxStepsOverride = vmMaxSteps,
        _vmMaxCollectionOverride = vmMaxCollectionLength,
        _vmMaxStringOverride = vmMaxStringLength,
        _vmMaxCallDepthOverride = vmMaxCallDepth,
        _workerId = workerId,
        _isSiblingWorker = isSiblingWorker,
        _clusterTotalWorkersOverride = clusterTotalWorkers,
        engine = QudsWebEngine(
          files: DirectoryWebFileSource(rootDir),
          frameworkFiles: _resolveFrameworkSource(rootDir),
          systemEnv: Platform.environment,
          hostModules: hostModules,
          plugins: plugins,
          modeOverride: mode,
          hostOverride: host,
          portOverride: port,
          cacheVersionOverride: cacheVersion,
          corsOverride: corsOrigin,
          productionOverride: production,
          sandboxOverride: sandbox,
          workersOverride: workers,
          gzipOverride: gzip,
          securityHeadersOverride: securityHeaders,
          rateLimitPerMinuteOverride: rateLimitPerMinute,
          maxBodyBytesOverride: maxBodyBytes,
          requestTimeoutMsOverride: requestTimeoutMs,
          trustProxyOverride: trustProxy,
          tlsCertPathOverride: tlsCertPath,
          tlsKeyPathOverride: tlsKeyPath,
          healthEndpointsOverride: healthEndpoints,
          gracefulShutdownMsOverride: gracefulShutdownMs,
          maxConcurrentRequestsOverride: maxConcurrentRequests,
          backlogOverride: backlog,
          idleTimeoutSecOverride: idleTimeoutSec,
          maxMemoryMbOverride: maxMemoryMb,
          maxCacheEntriesOverride: maxCacheEntries,
          maxSessionsOverride: maxSessions,
          sessionTtlMinutesOverride: sessionTtlMinutes,
          maxRateLimitIpsOverride: maxRateLimitIps,
          gzipMinBytesOverride: gzipMinBytes,
          vmMaxStepsOverride: vmMaxSteps,
          vmMaxCollectionLengthOverride: vmMaxCollectionLength,
          vmMaxStringLengthOverride: vmMaxStringLength,
          vmMaxCallDepthOverride: vmMaxCallDepth,
          reactivityOverride: reactivity,
        ) {
    // 1. Automatically load declarative native FFI libraries declared by the
    //    project's active framework (`framework.yaml`), resolved relative to
    //    the framework directory.
    final fwSource = engine.frameworkFiles;
    if (fwSource is DirectoryWebFileSource) {
      final fwManifest =
          QudsFrameworkManifest.tryLoadFromDir(fwSource.rootDir.path);
      if (fwManifest != null && fwManifest.nativeLibraries.isNotEmpty) {
        final fwNativeMods = QudsNativeFfiLoader.loadSpecs(
          fwManifest.nativeLibraries,
          rootDir: fwSource.rootDir.path,
          enforceCapabilities: engine.config.sandbox,
        );
        for (final mod in fwNativeMods) {
          engine.registerModule(mod);
        }
      }
    }

    // 2. Automatically load declarative native FFI libraries from quds_web.yaml
    //    (project declarations override framework libraries of the same name).
    if (engine.config.nativeLibraries.isNotEmpty) {
      final nativeMods = QudsNativeFfiLoader.loadAll(
        engine.config,
        rootDir: this.rootDir,
        enforceCapabilities: engine.config.sandbox,
      );
      for (final mod in nativeMods) {
        engine.registerModule(mod);
      }
    }
    _initRateLimiter();
  }

  final String rootDir;
  final DirectoryWebFileSource fileSource;
  final QudsWebEngine engine;
  final bool logRequests;
  final String? logFile;

  /// Live real-time pub/sub hub backing SSE streams and WebSocket rooms.
  QudsWebEventBus get eventBus => engine.eventBus;

  final bool _hasCustomInMemoryExtensions;
  final QudsWebMode? _modeOverride;
  final String? _corsOverride;
  final bool? _productionOverride;
  final bool? _sandboxOverride;
  final bool? _gzipOverride;
  final bool? _securityHeadersOverride;
  final int? _rateLimitOverride;
  final int? _maxBodyBytesOverride;
  final int? _requestTimeoutMsOverride;
  final bool? _trustProxyOverride;
  final String? _tlsCertPathOverride;
  final String? _tlsKeyPathOverride;
  final bool? _healthEndpointsOverride;
  final int? _gracefulShutdownMsOverride;
  final int? _maxConcurrentOverride;
  final int? _backlogOverride;
  final int? _idleTimeoutSecOverride;
  final int? _maxMemoryMbOverride;
  final int? _maxCacheEntriesOverride;
  final int? _maxSessionsOverride;
  final int? _sessionTtlMinutesOverride;
  final int? _maxRateLimitIpsOverride;
  final int? _gzipMinBytesOverride;
  final int? _vmMaxStepsOverride;
  final int? _vmMaxCollectionOverride;
  final int? _vmMaxStringOverride;
  final int? _vmMaxCallDepthOverride;

  final int _workerId;
  final bool _isSiblingWorker;
  final int? _clusterTotalWorkersOverride;
  final bool runStartupOnBoot;
  final bool forceRunStartup;
  final List<QudsHostModule> _startupHostModules;
  final List<QudsWebPlugin> _startupPlugins;
  QudsStartupRunResult? _lastStartupResult;

  QudsStartupRunResult? get lastStartupResult => _lastStartupResult;

  final DateTime _startedAt = DateTime.now();
  HttpServer? _server;
  QudsRateLimiter? _rateLimiter;
  int _activeWorkers = 1;
  int _workerRespawns = 0;
  final List<_WorkerHandle> _siblingWorkers = [];
  bool _draining = false;
  bool _closing = false;

  int _activeConnections = 0;
  int _requestSeq = 0;
  int _rateLimited429 = 0;
  int _overloaded503 = 0;
  int _memoryShed503 = 0;
  int _payloadTooLarge413 = 0;
  int _timeouts504 = 0;
  int _serverErrors5xx = 0;
  int _compressedResponses = 0;
  int _bytesSent = 0;
  String? _boundHost;
  int? _boundPort;

  bool get isRunning => _server != null;
  bool get isDraining => _draining;
  bool get isTls => engine.config.hasTls;
  int get workerCount => _activeWorkers;
  int get activeConnections => _activeConnections;
  int get port => _server?.port ?? _boundPort ?? engine.config.port;
  String get host => _boundHost ?? _server?.address.host ?? engine.config.host;
  Uri get uri => Uri.parse('${isTls ? 'https' : 'http'}://$host:$port');

  void registerModule(QudsHostModule module) => engine.registerModule(module);
  void registerPlugin(QudsWebPlugin plugin) => engine.registerPlugin(plugin);

  void bumpCacheVersion(String version) {
    engine.bumpCacheVersion(version);
    for (final w in _siblingWorkers) {
      try {
        w.commandPort.send({'cmd': 'bumpCache', 'version': version});
      } catch (_) {}
    }
  }

  void _initRateLimiter() {
    final rpm = engine.config.rateLimitPerMinute;
    if (rpm <= 0) {
      _rateLimiter = null;
      return;
    }
    final denom = (_clusterTotalWorkersOverride ?? _resolveEffectiveWorkers())
        .clamp(1, 64);
    final perWorkerRpm = (rpm / denom).ceil().clamp(1, rpm);
    _rateLimiter = QudsRateLimiter(
      perWorkerRpm,
      maxTrackedIps: engine.config.maxRateLimitIps,
    );
  }

  int _resolveEffectiveWorkers() {
    if (_isSiblingWorker) return 1;
    final configured = engine.config.workers;
    final desired = configured == 0
        ? Platform.numberOfProcessors.clamp(1, 32)
        : configured.clamp(1, 64);
    if (desired > 1 && _hasCustomInMemoryExtensions) {
      // Custom in-memory closures/plugins cannot cross Dart Isolate boundaries;
      // fall back cleanly to 1 isolate while keeping declarative native FFI multi-core.
      return 1;
    }
    return desired;
  }

  void _writeLog(String line) {
    if (logFile != null && logFile!.isNotEmpty) {
      try {
        final f = File(logFile!);
        f.parent.createSync(recursive: true);
        f.writeAsStringSync('$line\n', mode: FileMode.append);
        return;
      } catch (_) {}
    }
    stdout.writeln(line);
  }

  Future<void> start({String? host, int? port}) async {
    await engine.startPlugins();
    if (!_isSiblingWorker && runStartupOnBoot) {
      final startupRes = await QudsWebStartupRunner.runIfNeeded(
        rootDir,
        configOverride: engine.config,
        force: forceRunStartup,
        trigger: forceRunStartup ? 'boot_forced' : 'boot',
        hostModules: _startupHostModules,
        plugins: _startupPlugins,
        onLog: _writeLog,
      );
      _lastStartupResult = startupRes;
      if (startupRes.executed && !startupRes.ok && startupRes.config.failFast) {
        throw StateError(
          'Project startup hook failed: ${startupRes.error ?? 'unknown error'}',
        );
      }
    }
    final bindHost = host ?? engine.config.host;
    final bindPort = port ?? engine.config.port;

    _closing = false;
    _draining = false;

    final effectiveWorkers = _resolveEffectiveWorkers();
    _activeWorkers = _clusterTotalWorkersOverride ?? effectiveWorkers;
    _initRateLimiter();

    if (engine.config.hasTls) {
      final ctx = SecurityContext()
        ..useCertificateChain(_resolveRelativePath(engine.config.tlsCertPath!))
        ..usePrivateKey(_resolveRelativePath(engine.config.tlsKeyPath!));
      _server = await HttpServer.bindSecure(
        bindHost,
        bindPort,
        ctx,
        backlog: engine.config.backlog,
        shared: true,
      );
    } else {
      _server = await HttpServer.bind(
        bindHost,
        bindPort,
        backlog: engine.config.backlog,
        shared: true,
      );
    }

    _server!.idleTimeout = Duration(seconds: engine.config.idleTimeoutSec);
    _boundHost = bindHost;
    _boundPort = _server!.port;

    _server!.listen(
      (ioReq) {
        runZonedGuarded(
          () => _handleIoRequest(ioReq),
          (error, stack) {
            _serverErrors5xx++;
            _writeLog('[FAULT-ISOLATED] Unhandled async request error: $error');
            try {
              ioReq.response.statusCode = 500;
              ioReq.response.write('Internal Server Error');
              ioReq.response.close();
            } catch (_) {}
          },
        );
      },
      onError: (Object err) {
        _writeLog('[FAULT-ISOLATED] HTTP socket stream error: $err');
      },
      cancelOnError: false,
    );

    if (!_isSiblingWorker && effectiveWorkers > 1) {
      final spawnFutures = <Future<void>>[];
      for (var wId = 1; wId < effectiveWorkers; wId++) {
        spawnFutures.add(_spawnSiblingWorker(wId, effectiveWorkers));
      }
      await Future.wait(spawnFutures);
    }
  }

  String _resolveRelativePath(String rawPath) {
    final f = File(rawPath);
    if (f.isAbsolute) return f.path;
    return '$rootDir${Platform.pathSeparator}$rawPath';
  }

  Future<void> _spawnSiblingWorker(int workerId, int totalWorkers) async {
    final readyPort = ReceivePort();
    final exitPort = ReceivePort();

    final cfg = <String, Object?>{
      'replyPort': readyPort.sendPort,
      'workerId': workerId,
      'totalWorkers': totalWorkers,
      'rootDir': rootDir,
      'host': _boundHost ?? engine.config.host,
      'port': _boundPort ?? port,
      'mode': _modeOverride?.name,
      'cacheVersion': engine.activeCacheVersion,
      'corsOrigin': _corsOverride,
      'production': _productionOverride,
      'sandbox': _sandboxOverride,
      'gzip': _gzipOverride,
      'securityHeaders': _securityHeadersOverride,
      'rateLimitPerMinute': _rateLimitOverride,
      'maxBodyBytes': _maxBodyBytesOverride,
      'requestTimeoutMs': _requestTimeoutMsOverride,
      'trustProxy': _trustProxyOverride,
      'tlsCertPath': _tlsCertPathOverride,
      'tlsKeyPath': _tlsKeyPathOverride,
      'healthEndpoints': _healthEndpointsOverride,
      'gracefulShutdownMs': _gracefulShutdownMsOverride,
      'maxConcurrentRequests': _maxConcurrentOverride,
      'backlog': _backlogOverride,
      'idleTimeoutSec': _idleTimeoutSecOverride,
      'maxMemoryMb': _maxMemoryMbOverride,
      'maxCacheEntries': _maxCacheEntriesOverride,
      'maxSessions': _maxSessionsOverride,
      'sessionTtlMinutes': _sessionTtlMinutesOverride,
      'maxRateLimitIps': _maxRateLimitIpsOverride,
      'gzipMinBytes': _gzipMinBytesOverride,
      'vmMaxSteps': _vmMaxStepsOverride,
      'vmMaxCollectionLength': _vmMaxCollectionOverride,
      'vmMaxStringLength': _vmMaxStringOverride,
      'vmMaxCallDepth': _vmMaxCallDepthOverride,
      'logRequests': logRequests,
      'logFile': logFile,
    };

    final iso = await Isolate.spawn(
      _qudsWebWorkerIsolateMain,
      cfg,
      onExit: exitPort.sendPort,
      debugName: 'quds-web-worker-$workerId',
    );

    final readyMsg = await readyPort.first.timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw StateError(
        'Worker isolate #$workerId timed out while binding port $_boundPort.',
      ),
    );
    readyPort.close();

    if (readyMsg is Map && readyMsg['error'] != null) {
      exitPort.close();
      iso.kill(priority: Isolate.immediate);
      throw StateError(
        'Worker isolate #$workerId failed to start: ${readyMsg['error']}',
      );
    }

    final commandPort = (readyMsg as Map)['commandPort'] as SendPort;
    final handle = _WorkerHandle(
      workerId: workerId,
      isolate: iso,
      commandPort: commandPort,
      exitPort: exitPort,
    );
    _siblingWorkers.add(handle);

    // Self-healing supervisor: respawn worker automatically if it dies unexpectedly.
    exitPort.listen((_) {
      exitPort.close();
      _siblingWorkers.remove(handle);
      if (!_closing && !_draining && _server != null) {
        _workerRespawns++;
        _writeLog(
          '[SUPERVISOR] Worker #$workerId exited unexpectedly -> respawning...',
        );
        unawaited(
          _spawnSiblingWorker(workerId, totalWorkers).catchError((Object e) {
            _writeLog('[SUPERVISOR] Failed to respawn worker #$workerId: $e');
          }),
        );
      }
    });
  }

  /// Collects local metrics for this isolate only.
  QudsHttpServerMetrics localMetrics() {
    final s = engine.stats;
    return QudsHttpServerMetrics(
      pid: pid,
      workers: _activeWorkers,
      workerRespawns: _workerRespawns,
      uptimeSeconds: DateTime.now().difference(_startedAt).inSeconds,
      cacheVersion: engine.activeCacheVersion,
      draining: _draining,
      tls: isTls,
      totalRequests: s.totalRequests,
      activeConnections: _activeConnections,
      cacheHits: s.cacheHits,
      cacheMisses: s.cacheMisses,
      recompiles: s.recompiles,
      notModified304: s.notModified304,
      rateLimited429: _rateLimited429,
      overloaded503: _overloaded503,
      memoryShed503: _memoryShed503,
      payloadTooLarge413: _payloadTooLarge413,
      timeouts504: _timeouts504,
      serverErrors5xx: _serverErrors5xx,
      compressedResponses: _compressedResponses,
      bytesSent: _bytesSent,
      rssMb: ProcessInfo.currentRss / (1024 * 1024),
      maxMemoryMb: engine.config.maxMemoryMb,
      maxConcurrentRequests: engine.config.maxConcurrentRequests,
      activeSessions: engine.activeSessions,
      cachedArtifacts: engine.cachedArtifacts,
    );
  }

  /// Aggregates live metrics across master + all parallel worker isolates.
  Future<QudsHttpServerMetrics> collectClusterMetrics() async {
    final m = localMetrics();
    if (_siblingWorkers.isEmpty) return m;

    var totalReqs = m.totalRequests;
    var activeConns = m.activeConnections;
    var hits = m.cacheHits;
    var misses = m.cacheMisses;
    var recompiles = m.recompiles;
    var notMod = m.notModified304;
    var rl429 = m.rateLimited429;
    var ov503 = m.overloaded503;
    var mem503 = m.memoryShed503;
    var p413 = m.payloadTooLarge413;
    var t504 = m.timeouts504;
    var e5xx = m.serverErrors5xx;
    var gzipped = m.compressedResponses;
    var bytes = m.bytesSent;
    var sessions = m.activeSessions;
    var artifacts = m.cachedArtifacts;

    final queries = <Future<Map<String, Object?>?>>[];
    for (final w in List<_WorkerHandle>.from(_siblingWorkers)) {
      queries.add(() async {
        final rp = ReceivePort();
        try {
          w.commandPort.send({'cmd': 'stats', 'reply': rp.sendPort});
          final msg = await rp.first.timeout(const Duration(milliseconds: 250));
          return msg is Map<String, Object?> ? msg : null;
        } catch (_) {
          return null;
        } finally {
          rp.close();
        }
      }());
    }

    final results = await Future.wait(queries);
    for (final r in results) {
      if (r == null) continue;
      totalReqs += (r['totalRequests'] as num? ?? 0).toInt();
      activeConns += (r['activeConnections'] as num? ?? 0).toInt();
      hits += (r['cacheHits'] as num? ?? 0).toInt();
      misses += (r['cacheMisses'] as num? ?? 0).toInt();
      recompiles += (r['recompiles'] as num? ?? 0).toInt();
      notMod += (r['notModified304'] as num? ?? 0).toInt();
      rl429 += (r['rateLimited429'] as num? ?? 0).toInt();
      ov503 += (r['overloaded503'] as num? ?? 0).toInt();
      mem503 += (r['memoryShed503'] as num? ?? 0).toInt();
      p413 += (r['payloadTooLarge413'] as num? ?? 0).toInt();
      t504 += (r['timeouts504'] as num? ?? 0).toInt();
      e5xx += (r['serverErrors5xx'] as num? ?? 0).toInt();
      gzipped += (r['compressedResponses'] as num? ?? 0).toInt();
      bytes += (r['bytesSent'] as num? ?? 0).toInt();
      sessions += (r['activeSessions'] as num? ?? 0).toInt();
      artifacts += (r['cachedArtifacts'] as num? ?? 0).toInt();
    }

    return QudsHttpServerMetrics(
      pid: m.pid,
      workers: 1 + _siblingWorkers.length,
      workerRespawns: m.workerRespawns,
      uptimeSeconds: m.uptimeSeconds,
      cacheVersion: m.cacheVersion,
      draining: m.draining,
      tls: m.tls,
      totalRequests: totalReqs,
      activeConnections: activeConns,
      cacheHits: hits,
      cacheMisses: misses,
      recompiles: recompiles,
      notModified304: notMod,
      rateLimited429: rl429,
      overloaded503: ov503,
      memoryShed503: mem503,
      payloadTooLarge413: p413,
      timeouts504: t504,
      serverErrors5xx: e5xx,
      compressedResponses: gzipped,
      bytesSent: bytes,
      rssMb: ProcessInfo.currentRss / (1024 * 1024),
      maxMemoryMb: m.maxMemoryMb,
      maxConcurrentRequests: m.maxConcurrentRequests,
      activeSessions: sessions,
      cachedArtifacts: artifacts,
    );
  }

  /// Gracefully drains in-flight requests (when [force] is false) and shuts
  /// down master + all sibling worker isolates cleanly.
  Future<void> close({bool force = false}) async {
    if (_closing) return;
    _closing = true;
    _draining = true;

    // 1. Signal all sibling worker isolates to drain & close in parallel.
    if (_siblingWorkers.isNotEmpty) {
      final workersSnapshot = List<_WorkerHandle>.from(_siblingWorkers);
      final shutdowns = <Future<void>>[];
      for (final w in workersSnapshot) {
        shutdowns.add(() async {
          final rp = ReceivePort();
          try {
            w.commandPort.send({
              'cmd': 'shutdown',
              'force': force,
              'reply': rp.sendPort,
            });
            await rp.first.timeout(
              Duration(
                milliseconds:
                    force ? 400 : (engine.config.gracefulShutdownMs + 1000),
              ),
            );
          } catch (_) {
            w.isolate.kill(priority: Isolate.immediate);
          } finally {
            rp.close();
            w.exitPort.close();
          }
        }());
      }
      await Future.wait(shutdowns);
      _siblingWorkers.clear();
    }

    // 2. Stop accepting new connections and close active real-time streams.
    await engine.shutdown();
    final srv = _server;
    _server = null;
    if (srv != null) {
      if (force) {
        await srv.close(force: true);
      } else {
        // Wait for in-flight requests up to gracefulShutdownMs before force-closing.
        final drainDeadline = DateTime.now()
            .add(Duration(milliseconds: engine.config.gracefulShutdownMs));
        unawaited(srv.close(force: false));
        while (
            _activeConnections > 0 && DateTime.now().isBefore(drainDeadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        if (_activeConnections > 0) {
          await srv.close(force: true);
        }
      }
    }

    await engine.stopPlugins();
  }

  String _resolveClientIp(HttpRequest ioReq, Map<String, String> headers) {
    if (engine.config.trustProxy) {
      final xff = headers['x-forwarded-for'];
      if (xff != null && xff.trim().isNotEmpty) {
        return xff.split(',').first.trim();
      }
      final xri = headers['x-real-ip'];
      if (xri != null && xri.trim().isNotEmpty) {
        return xri.trim();
      }
    }
    return ioReq.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
  }

  void _applySecurityHeaders(HttpResponse res) {
    if (!engine.config.securityHeaders) return;
    res.headers.set('x-content-type-options', 'nosniff');
    res.headers.set('x-frame-options', 'SAMEORIGIN');
    res.headers.set('referrer-policy', 'strict-origin-when-cross-origin');
    res.headers.set('x-xss-protection', '0');
    res.headers.set(
      'permissions-policy',
      'geolocation=(), microphone=(), camera=()',
    );
    if (isTls) {
      res.headers.set(
        'strict-transport-security',
        'max-age=31536000; includeSubDomains',
      );
    }
  }

  static bool _isCompressibleContentType(String ct) {
    final lower = ct.toLowerCase();
    return lower.startsWith('text/') ||
        lower.contains('application/json') ||
        lower.contains('application/javascript') ||
        lower.contains('application/xml') ||
        lower.contains('image/svg+xml');
  }

  Future<bool> _tryHandleBuiltInOpsEndpoint(
    HttpRequest ioReq,
    String requestId,
  ) async {
    if (!engine.config.healthEndpoints) return false;
    final path = ioReq.uri.path;
    if (path != '/_quds/health' &&
        path != '/_quds/ready' &&
        path != '/_quds/metrics') {
      return false;
    }

    final res = ioReq.response;
    res.bufferOutput = true;
    res.headers.set('x-request-id', requestId);
    res.headers.set('cache-control', 'no-store');
    _applySecurityHeaders(res);

    if (path == '/_quds/health') {
      final payload = utf8.encode(jsonEncode({
        'status': 'ok',
        'pid': pid,
        'workers': _activeWorkers,
        'uptimeSeconds': DateTime.now().difference(_startedAt).inSeconds,
        'cacheVersion': engine.activeCacheVersion,
        'tls': isTls,
      }));
      res.statusCode = 200;
      res.headers.contentType = ContentType.json;
      res.contentLength = payload.length;
      res.add(payload);
      await res.close();
      return true;
    }

    if (path == '/_quds/ready') {
      final ready = !_draining && _server != null;
      final payload = utf8.encode(jsonEncode({
        'ready': ready,
        'draining': _draining,
        'workers': _activeWorkers,
        'activeConnections': _activeConnections,
      }));
      res.statusCode = ready ? 200 : 503;
      res.headers.contentType = ContentType.json;
      res.contentLength = payload.length;
      res.add(payload);
      await res.close();
      return true;
    }

    // `/_quds/metrics` (JSON default or Prometheus text format)
    final metrics = await collectClusterMetrics();
    final accept =
        (ioReq.headers.value(HttpHeaders.acceptHeader) ?? '').toLowerCase();
    final fmt = ioReq.uri.queryParameters['format']?.toLowerCase();
    if (fmt == 'prometheus' ||
        (fmt == null &&
            accept.contains('text/plain') &&
            !accept.contains('application/json'))) {
      final bytes = utf8.encode(metrics.toPrometheusText());
      res.statusCode = 200;
      res.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/plain; version=0.0.4; charset=utf-8',
      );
      res.contentLength = bytes.length;
      res.add(bytes);
      await res.close();
      return true;
    }

    final bytes = utf8.encode(jsonEncode(metrics.toJson()));
    res.statusCode = 200;
    res.headers.contentType = ContentType.json;
    res.contentLength = bytes.length;
    res.add(bytes);
    await res.close();
    return true;
  }

  Future<void> _handleIoRequest(HttpRequest ioReq) async {
    _activeConnections++;
    final sw = Stopwatch()..start();
    final incomingId = ioReq.headers.value('x-request-id')?.trim();
    final requestId = (incomingId != null && incomingId.isNotEmpty)
        ? incomingId
        : 'q-$_workerId-${++_requestSeq}';

    try {
      if (engine.refreshConfigIfChanged()) {
        _initRateLimiter();
      }

      if (await _tryHandleBuiltInOpsEndpoint(ioReq, requestId)) {
        return;
      }

      // 1. Concurrency Backpressure Guard (max_concurrent_requests / QUDS_MAX_CONCURRENT_REQUESTS)
      final maxConcCluster = engine.config.maxConcurrentRequests;
      if (maxConcCluster > 0) {
        final perWorkerCap =
            (maxConcCluster / _activeWorkers).ceil().clamp(1, maxConcCluster);
        if (_activeConnections > perWorkerCap) {
          _overloaded503++;
          ioReq.response.bufferOutput = true;
          ioReq.response.statusCode = 503;
          ioReq.response.headers.set('x-request-id', requestId);
          ioReq.response.headers.set('retry-after', '1');
          ioReq.response.headers.set('x-quds-overload', 'concurrency');
          _applySecurityHeaders(ioReq.response);
          final body = utf8.encode(jsonEncode({
            'error': 'Server Busy — Max Concurrent Requests Reached',
            'status': 503,
            'maxConcurrentRequests': maxConcCluster,
          }));
          ioReq.response.headers.contentType = ContentType.json;
          ioReq.response.contentLength = body.length;
          ioReq.response.add(body);
          await ioReq.response.close();
          return;
        }
      }

      // 2. Live RSS Memory Guard (max_memory_mb / QUDS_MAX_MEMORY_MB)
      final maxMemMb = engine.config.maxMemoryMb;
      if (maxMemMb > 0) {
        final limitBytes = maxMemMb * 1024 * 1024;
        if (ProcessInfo.currentRss > limitBytes) {
          // First try reclaiming caches & stale sessions immediately.
          engine.trimMemoryCaches();
          _rateLimiter?.trimStale();
          final rssAfter = ProcessInfo.currentRss;
          if (rssAfter > limitBytes) {
            _memoryShed503++;
            final rssMb =
                double.parse((rssAfter / (1024 * 1024)).toStringAsFixed(1));
            ioReq.response.bufferOutput = true;
            ioReq.response.statusCode = 503;
            ioReq.response.headers.set('x-request-id', requestId);
            ioReq.response.headers.set('retry-after', '2');
            ioReq.response.headers.set('x-quds-overload', 'memory');
            _applySecurityHeaders(ioReq.response);
            final body = utf8.encode(jsonEncode({
              'error': 'Server Memory Ceiling Reached',
              'status': 503,
              'rssMb': rssMb,
              'maxMemoryMb': maxMemMb,
            }));
            ioReq.response.headers.contentType = ContentType.json;
            ioReq.response.contentLength = body.length;
            ioReq.response.add(body);
            await ioReq.response.close();
            return;
          }
        }
      }

      // Instant 204 for /favicon.ico when no custom favicon exists.
      if (ioReq.uri.path == '/favicon.ico' &&
          !fileSource.exists('public/favicon.ico')) {
        ioReq.response.statusCode = 204;
        ioReq.response.headers.set('x-request-id', requestId);
        ioReq.response.headers.set('cache-control', 'public, max-age=86400');
        await ioReq.response.close();
        return;
      }

      final headers = <String, String>{};
      ioReq.headers.forEach((name, values) {
        headers[name.toLowerCase()] = values.join(', ');
      });

      final clientIp = _resolveClientIp(ioReq, headers);

      // Per-IP Token-Bucket Rate Limiting
      final limiter = _rateLimiter;
      if (limiter != null) {
        final decision = limiter.check(clientIp);
        ioReq.response.headers.set('x-ratelimit-limit', '${decision.limit}');
        ioReq.response.headers
            .set('x-ratelimit-remaining', '${decision.remaining}');
        if (!decision.allowed) {
          _rateLimited429++;
          ioReq.response.bufferOutput = true;
          ioReq.response.statusCode = 429;
          ioReq.response.headers.set('x-request-id', requestId);
          ioReq.response.headers
              .set('retry-after', '${decision.retryAfterSeconds}');
          _applySecurityHeaders(ioReq.response);
          final body = utf8.encode(jsonEncode({
            'error': 'Too Many Requests',
            'status': 429,
            'retryAfterSeconds': decision.retryAfterSeconds,
          }));
          ioReq.response.headers.contentType = ContentType.json;
          ioReq.response.contentLength = body.length;
          ioReq.response.add(body);
          await ioReq.response.close();
          return;
        }
      }

      final bodyBytes = await _readAllBytes(
        ioReq,
        maxBytes: engine.config.maxBodyBytes,
      );
      final rawBody =
          bodyBytes.isEmpty ? '' : utf8.decode(bodyBytes, allowMalformed: true);

      final webReq = QudsWebRequest(
        method: ioReq.method,
        path: ioReq.uri.path,
        queryParams: ioReq.uri.queryParameters,
        headers: headers,
        rawBody: rawBody,
        bodyBytes: bodyBytes,
        remoteAddress: clientIp,
      );

      final webRes = await engine
          .handle(webReq)
          .timeout(Duration(milliseconds: engine.config.requestTimeoutMs));
      sw.stop();

      if (webRes.statusCode >= 500) _serverErrors5xx++;

      // Real-time SSE or WebSocket upgrade requested by route handler.
      final rt = webRes.realtimeSpec;
      if (rt != null) {
        if (rt.kind == QudsWebRealtimeKind.sse) {
          await _serveSse(ioReq, webRes, rt, requestId);
        } else {
          await _serveWebSocket(ioReq, webRes, rt, requestId);
        }
        return;
      }

      // Streaming file download / HTTP Range (206 Partial Content) support.
      final fsSpec = webRes.fileStreamSpec;
      if (fsSpec != null) {
        await _serveFileStream(ioReq, webRes, fsSpec, requestId);
        return;
      }

      // Chunked Streaming SSR (`res.writeChunk(...)` / `res.flush()`).
      if (webRes.isStreaming &&
          webRes.statusCode != 304 &&
          webRes.statusCode != 204 &&
          ioReq.method.toUpperCase() != 'HEAD') {
        ioReq.response.bufferOutput = false;
        ioReq.response.statusCode = webRes.statusCode;
        ioReq.response.headers.set('x-request-id', requestId);
        ioReq.response.headers.set(
          HttpHeaders.contentTypeHeader,
          webRes.contentType,
        );
        _applySecurityHeaders(ioReq.response);
        for (final entry in webRes.headers.entries) {
          ioReq.response.headers.set(entry.key, entry.value);
        }
        for (final cookie in webRes.setCookies) {
          ioReq.response.headers
              .add(HttpHeaders.setCookieHeader, cookie.toSetCookieHeader());
        }
        for (final chunk in webRes.streamedChunks) {
          final bytes = utf8.encode(chunk);
          ioReq.response.add(bytes);
          _bytesSent += bytes.length;
          await ioReq.response.flush();
        }
        await ioReq.response.close();
        return;
      }

      ioReq.response.bufferOutput = true;
      ioReq.response.statusCode = webRes.statusCode;
      ioReq.response.headers.set('x-request-id', requestId);
      if (_activeWorkers > 1) {
        ioReq.response.headers.set('x-quds-worker', 'w$_workerId');
      }
      _applySecurityHeaders(ioReq.response);

      if (webRes.statusCode != 304 && webRes.statusCode != 204) {
        ioReq.response.headers.set(
          HttpHeaders.contentTypeHeader,
          webRes.contentType,
        );
      }
      for (final entry in webRes.headers.entries) {
        ioReq.response.headers.set(entry.key, entry.value);
      }
      for (final cookie in webRes.setCookies) {
        ioReq.response.headers
            .add(HttpHeaders.setCookieHeader, cookie.toSetCookieHeader());
      }

      if (webRes.statusCode != 304 &&
          webRes.statusCode != 204 &&
          ioReq.method.toUpperCase() != 'HEAD') {
        var bodyOut = webRes.buildBodyBytes();
        final acceptEnc = (headers['accept-encoding'] ?? '').toLowerCase();
        final alreadyEncoded = webRes.headers.containsKey('content-encoding');
        if (engine.config.gzip &&
            !alreadyEncoded &&
            bodyOut.length >= engine.config.gzipMinBytes &&
            acceptEnc.contains('gzip') &&
            _isCompressibleContentType(webRes.contentType)) {
          bodyOut = Uint8List.fromList(gzip.encode(bodyOut));
          ioReq.response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
          final existingVary = ioReq.response.headers.value('vary');
          if (existingVary == null ||
              !existingVary.toLowerCase().contains('accept-encoding')) {
            ioReq.response.headers.set(
              'vary',
              existingVary == null
                  ? 'Accept-Encoding'
                  : '$existingVary, Accept-Encoding',
            );
          }
          _compressedResponses++;
        }
        ioReq.response.contentLength = bodyOut.length;
        ioReq.response.add(bodyOut);
        _bytesSent += bodyOut.length;
      }
      await ioReq.response.close();

      if (logRequests) {
        final ms = (sw.elapsedMicroseconds / 1000).toStringAsFixed(1);
        final cacheTag = webRes.headers['x-quds-cache'];
        final suffix = cacheTag != null ? ' [CACHE:$cacheTag]' : '';
        final wTag = _activeWorkers > 1 ? '[w$_workerId] ' : '';
        _writeLog(
          '  $wTag${ioReq.method.padRight(6)} ${ioReq.uri.path} '
          '-> ${webRes.statusCode} (${ms}ms)$suffix',
        );
      }
    } on _PayloadTooLargeException catch (e) {
      _payloadTooLarge413++;
      try {
        ioReq.response.bufferOutput = true;
        ioReq.response.persistentConnection = false;
        ioReq.response.statusCode = 413;
        ioReq.response.headers.set('x-request-id', requestId);
        ioReq.response.headers.contentType = ContentType.json;
        final body = utf8.encode(jsonEncode({
          'error': 'Payload Too Large',
          'status': 413,
          'maxBodyBytes': e.maxBytes,
        }));
        ioReq.response.contentLength = body.length;
        ioReq.response.add(body);
        await ioReq.response.flush();
        await ioReq.response.close();
      } catch (_) {}
    } on TimeoutException {
      _timeouts504++;
      _serverErrors5xx++;
      try {
        ioReq.response.bufferOutput = true;
        ioReq.response.statusCode = 504;
        ioReq.response.headers.set('x-request-id', requestId);
        ioReq.response.headers.contentType = ContentType.json;
        final body = utf8.encode(jsonEncode({
          'error': 'Gateway Timeout',
          'status': 504,
          'timeoutMs': engine.config.requestTimeoutMs,
        }));
        ioReq.response.contentLength = body.length;
        ioReq.response.add(body);
        await ioReq.response.close();
      } catch (_) {}
    } catch (e) {
      _serverErrors5xx++;
      _writeLog('[FAULT-ISOLATED] Request error: $e');
      try {
        ioReq.response.statusCode = 500;
        ioReq.response.headers.set('x-request-id', requestId);
        ioReq.response.write('Internal Server Error: $e');
        await ioReq.response.close();
      } catch (_) {}
    } finally {
      _activeConnections--;
    }
  }

  Future<void> _serveSse(
    HttpRequest ioReq,
    QudsWebResponse webRes,
    QudsWebRealtimeSpec spec,
    String requestId,
  ) async {
    final res = ioReq.response;
    res.bufferOutput = false;
    res.statusCode = 200;
    res.headers.set('x-request-id', requestId);
    res.headers.set(
      HttpHeaders.contentTypeHeader,
      'text/event-stream; charset=utf-8',
    );
    res.headers.set('cache-control', 'no-cache, no-transform');
    res.headers.set('connection', 'keep-alive');
    res.headers.set('x-accel-buffering', 'no');
    for (final entry in webRes.headers.entries) {
      res.headers.set(entry.key, entry.value);
    }
    for (final cookie in webRes.setCookies) {
      res.headers.add(HttpHeaders.setCookieHeader, cookie.toSetCookieHeader());
    }

    if (spec.initialData != null || spec.initialEvent != null) {
      final initFrame = QudsWebRealtimeEvent(
        channel: spec.channel,
        event: spec.initialEvent ?? 'message',
        data: spec.initialData ?? '',
        id: 0,
      ).toSseFrame();
      res.add(utf8.encode(initFrame));
      await res.flush();
    }

    final closed = Completer<void>();
    Timer? heartbeat;
    late final StreamSubscription<QudsWebRealtimeEvent> sub;

    Future<void> cleanup() async {
      heartbeat?.cancel();
      heartbeat = null;
      await sub.cancel();
      if (!closed.isCompleted) closed.complete();
    }

    sub = engine.eventBus.subscribe(spec.channel).listen(
      (ev) async {
        try {
          res.add(utf8.encode(ev.toSseFrame()));
          await res.flush();
        } catch (_) {
          unawaited(cleanup());
        }
      },
      onDone: () => unawaited(cleanup()),
      onError: (_) => unawaited(cleanup()),
    );

    heartbeat = Timer.periodic(
      Duration(seconds: spec.heartbeatSeconds),
      (_) async {
        try {
          res.add(utf8.encode(': keepalive\n\n'));
          await res.flush();
        } catch (_) {
          unawaited(cleanup());
        }
      },
    );

    unawaited(res.done.whenComplete(() => cleanup()));
    await closed.future;
    try {
      await res.close();
    } catch (_) {}
  }

  Future<void> _serveWebSocket(
    HttpRequest ioReq,
    QudsWebResponse webRes,
    QudsWebRealtimeSpec spec,
    String requestId,
  ) async {
    if (!WebSocketTransformer.isUpgradeRequest(ioReq)) {
      final res = ioReq.response;
      res.statusCode = 426;
      res.headers.set('x-request-id', requestId);
      res.headers.set('upgrade', 'websocket');
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({
        'error': 'WebSocket upgrade required.',
        'status': 426,
        'channel': spec.channel,
      }));
      await res.close();
      return;
    }

    final ws = await WebSocketTransformer.upgrade(ioReq);
    final hubConn = engine.hub.connect(
      (frame) {
        if (ws.readyState == WebSocket.open) {
          ws.add(frame);
        }
      },
      userId: ioReq.headers.value('x-quds-user-id'),
    );
    engine.hub.join(hubConn.connectionId, spec.channel);

    late final StreamSubscription<QudsWebRealtimeEvent> busSub;
    busSub = engine.eventBus.subscribe(spec.channel).listen(
      (ev) {
        if (ws.readyState == WebSocket.open) {
          ws.add(jsonEncode({
            'id': ev.id,
            'channel': ev.channel,
            'event': ev.event,
            'data': ev.data,
          }));
        }
      },
      onDone: () {
        if (ws.readyState == WebSocket.open) ws.close();
      },
    );

    try {
      await for (final incoming in ws) {
        engine.eventBus.publish(spec.channel, 'ws_message', incoming);
      }
    } finally {
      engine.hub.disconnect(hubConn.connectionId);
      await busSub.cancel();
      try {
        await ws.close();
      } catch (_) {}
    }
  }

  Future<void> _serveFileStream(
    HttpRequest ioReq,
    QudsWebResponse webRes,
    QudsFileStreamSpec spec,
    String requestId,
  ) async {
    final res = ioReq.response;
    res.headers.set('x-request-id', requestId);
    _applySecurityHeaders(res);
    for (final entry in webRes.headers.entries) {
      res.headers.set(entry.key, entry.value);
    }

    final rawPath = spec.filePath.trim();
    final File file;
    if (File(rawPath).isAbsolute) {
      file = File(rawPath);
    } else {
      final norm =
          rawPath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
      if (norm.split('/').contains('..')) {
        res.statusCode = HttpStatus.forbidden;
        res.write('Forbidden path.');
        await res.close();
        return;
      }
      file = File(
          '$rootDir${Platform.pathSeparator}${norm.replaceAll('/', Platform.pathSeparator)}');
    }

    if (!file.existsSync()) {
      res.statusCode = HttpStatus.notFound;
      res.write('File not found.');
      await res.close();
      return;
    }

    final totalLength = file.lengthSync();
    final mime = spec.contentType ?? QudsWebRouter.mimeTypeFor(file.path);
    res.headers.set(HttpHeaders.contentTypeHeader, mime);
    res.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (!spec.inline) {
      final name = (spec.downloadFilename ??
              file.path.split(Platform.pathSeparator).last)
          .replaceAll('"', '_');
      res.headers.set('content-disposition', 'attachment; filename="$name"');
    }

    final rangeHeader = ioReq.headers.value(HttpHeaders.rangeHeader);
    QudsByteRange? range;
    if (rangeHeader != null && rangeHeader.trim().isNotEmpty) {
      try {
        range = QudsByteRange.parse(rangeHeader, totalLength);
      } on RangeError {
        res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$totalLength');
        await res.close();
        return;
      }
    }

    if (range != null) {
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(HttpHeaders.contentRangeHeader, range.contentRangeHeader);
      res.headers.contentLength = range.length;
      if (ioReq.method.toUpperCase() != 'HEAD') {
        await res.addStream(file.openRead(range.start, range.end + 1));
        _bytesSent += range.length;
      }
    } else {
      res.statusCode = webRes.statusCode;
      res.headers.contentLength = totalLength;
      if (ioReq.method.toUpperCase() != 'HEAD') {
        await res.addStream(file.openRead());
        _bytesSent += totalLength;
      }
    }
    await res.close();
  }

  static Future<Uint8List> _readAllBytes(
    HttpRequest req, {
    required int maxBytes,
  }) async {
    final m = req.method.toUpperCase();
    if ((m == 'GET' || m == 'HEAD') && req.contentLength <= 0) {
      return Uint8List(0);
    }
    if (req.contentLength > maxBytes) {
      // Drain safely before rejecting so keep-alive sockets stay clean.
      try {
        await req.drain<void>();
      } catch (_) {}
      throw _PayloadTooLargeException(maxBytes);
    }
    final builder = BytesBuilder(copy: false);
    var total = 0;
    var exceeded = false;
    final drainCap = maxBytes + 65536;
    await for (final chunk in req) {
      total += chunk.length;
      if (total > maxBytes) {
        exceeded = true;
        if (total > drainCap) {
          throw _PayloadTooLargeException(maxBytes);
        }
        continue;
      }
      builder.add(chunk);
    }
    if (exceeded) {
      throw _PayloadTooLargeException(maxBytes);
    }
    return builder.takeBytes();
  }

  static DirectoryWebFileSource? _resolveFrameworkSource(String rootDir) {
    final absRoot = Directory(rootDir).absolute.path;
    final files = DirectoryWebFileSource(absRoot);
    final cfgEntry =
        files.readFile('quds_web.yaml') ?? files.readFile('quds_web.yml');
    if (cfgEntry != null) {
      final cfg = QudsWebConfig.resolve(yamlSource: cfgEntry.text);
      final raw = cfg.frameworkPath;
      if (raw != null && raw.isNotEmpty) {
        final abs = Directory(
          raw.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(raw)
              ? raw
              : '$absRoot${Platform.pathSeparator}$raw',
        );
        if (abs.existsSync()) {
          return DirectoryWebFileSource(abs.path);
        }
        // Fallback: check installed frameworks by name or CLI alias.
        final installed = QudsFrameworkRegistry().findByNameOrCli(raw);
        if (installed != null && Directory(installed.path).existsSync()) {
          return DirectoryWebFileSource(installed.path);
        }
        return null;
      }
    }
    final localFw = Directory('$absRoot${Platform.pathSeparator}framework');
    if (localFw.existsSync()) {
      return DirectoryWebFileSource(localFw.path);
    }
    return null;
  }
}

/// Entrypoint for sibling worker isolates spawned by [QudsHttpServer].
Future<void> _qudsWebWorkerIsolateMain(Map<String, Object?> cfg) async {
  final replyPort = cfg['replyPort'] as SendPort;
  final commandPort = ReceivePort();

  QudsHttpServer? server;
  try {
    final modeName = cfg['mode'] as String?;
    final mode = modeName == null
        ? null
        : (modeName == QudsWebMode.apiOnly.name
            ? QudsWebMode.apiOnly
            : QudsWebMode.full);

    server = QudsHttpServer(
      rootDir: cfg['rootDir'] as String,
      mode: mode,
      host: cfg['host'] as String?,
      port: cfg['port'] as int?,
      cacheVersion: cfg['cacheVersion'] as String?,
      corsOrigin: cfg['corsOrigin'] as String?,
      production: cfg['production'] as bool?,
      sandbox: cfg['sandbox'] as bool?,
      workers: 1,
      gzip: cfg['gzip'] as bool?,
      securityHeaders: cfg['securityHeaders'] as bool?,
      rateLimitPerMinute: cfg['rateLimitPerMinute'] as int?,
      maxBodyBytes: cfg['maxBodyBytes'] as int?,
      requestTimeoutMs: cfg['requestTimeoutMs'] as int?,
      trustProxy: cfg['trustProxy'] as bool?,
      tlsCertPath: cfg['tlsCertPath'] as String?,
      tlsKeyPath: cfg['tlsKeyPath'] as String?,
      healthEndpoints: cfg['healthEndpoints'] as bool?,
      gracefulShutdownMs: cfg['gracefulShutdownMs'] as int?,
      maxConcurrentRequests: cfg['maxConcurrentRequests'] as int?,
      backlog: cfg['backlog'] as int?,
      idleTimeoutSec: cfg['idleTimeoutSec'] as int?,
      maxMemoryMb: cfg['maxMemoryMb'] as int?,
      maxCacheEntries: cfg['maxCacheEntries'] as int?,
      maxSessions: cfg['maxSessions'] as int?,
      sessionTtlMinutes: cfg['sessionTtlMinutes'] as int?,
      maxRateLimitIps: cfg['maxRateLimitIps'] as int?,
      gzipMinBytes: cfg['gzipMinBytes'] as int?,
      vmMaxSteps: cfg['vmMaxSteps'] as int?,
      vmMaxCollectionLength: cfg['vmMaxCollectionLength'] as int?,
      vmMaxStringLength: cfg['vmMaxStringLength'] as int?,
      vmMaxCallDepth: cfg['vmMaxCallDepth'] as int?,
      logRequests: (cfg['logRequests'] as bool?) ?? false,
      logFile: cfg['logFile'] as String?,
      workerId: (cfg['workerId'] as int?) ?? 1,
      isSiblingWorker: true,
      clusterTotalWorkers: (cfg['totalWorkers'] as int?) ?? 1,
    );

    await server.start(
      host: cfg['host'] as String?,
      port: cfg['port'] as int?,
    );

    replyPort.send({'ok': true, 'commandPort': commandPort.sendPort});

    await for (final msg in commandPort) {
      if (msg is! Map) continue;
      final cmd = msg['cmd'] as String?;
      if (cmd == 'bumpCache') {
        final v = msg['version']?.toString();
        if (v != null && v.isNotEmpty) {
          server.bumpCacheVersion(v);
        }
      } else if (cmd == 'stats') {
        final rp = msg['reply'] as SendPort?;
        rp?.send(server.localMetrics().toJson());
      } else if (cmd == 'shutdown') {
        final force = msg['force'] == true;
        final rp = msg['reply'] as SendPort?;
        await server.close(force: force);
        rp?.send({'ok': true});
        commandPort.close();
        break;
      }
    }
  } catch (e) {
    try {
      replyPort.send({'error': '$e'});
    } catch (_) {}
    await server?.close(force: true);
    commandPort.close();
  }
}
