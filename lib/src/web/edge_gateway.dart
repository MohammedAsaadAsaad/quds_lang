/// Built-in Multi-Site Edge Gateway, Reverse Proxy, Virtual Directory Server,
/// URL Rewrite Engine, Zero-Downtime Rolling Recycler, and App Pool Watchdog
/// with Rapid-Fail Protection for Quds Web.
///
/// Routes a single shared HTTP (and optional HTTPS) port to multiple isolated
/// Quds Web sites by `Host:` header, with loopback IPC control (`gateway.json`)
/// so headless `quds web` CLI commands and `quds web panel` / Quds Control
/// manage the live gateway identically.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'host_catalog.dart';
import 'io_server.dart';
import 'server_manager.dart';

/// Abstraction over a running upstream worker backing one [QudsSiteDefinition].
///
/// Production CLI deployments run isolated OS worker processes via
/// [QudsWebServerRegistry.spawnDetachedServer]; embedded / test deployments can
/// run lightweight in-process [QudsHttpServer] workers or custom test doubles.
abstract class QudsSiteWorkerHandle {
  String get siteName;
  String get host;
  int get port;
  int get workerPid;
  DateTime get startedAt;
  bool get isAlive;

  /// Optional live memory reading in MB (0 if unavailable).
  Future<double> rssMb() async => 0.0;

  /// Graceful stop (draining in-flight requests up to [gracefulDrainMs]).
  Future<void> stop({int gracefulDrainMs = 5000});
}

/// Factory callback creating a live worker on a loopback port for [site].
typedef QudsSiteWorkerLauncher = Future<QudsSiteWorkerHandle> Function({
  required QudsSiteDefinition site,
  required QudsAppPoolConfig pool,
  required int port,
});

/// In-process [QudsHttpServer] worker handle (zero subprocess overhead).
class _InProcessSiteWorker implements QudsSiteWorkerHandle {
  _InProcessSiteWorker({
    required this.siteName,
    required this.server,
    required this.startedAt,
  });

  @override
  final String siteName;
  final QudsHttpServer server;
  @override
  final DateTime startedAt;
  bool _stopped = false;

  @override
  String get host => '127.0.0.1';

  @override
  int get port => server.port;

  @override
  int get workerPid => pid;

  @override
  bool get isAlive => !_stopped;

  @override
  Future<double> rssMb() async => ProcessInfo.currentRss / (1024.0 * 1024.0);

  @override
  Future<void> stop({int gracefulDrainMs = 5000}) async {
    if (_stopped) return;
    _stopped = true;
    await server.close(force: false);
  }
}

/// Isolated OS process worker handle spawned via [QudsWebServerRegistry].
class _DetachedProcessSiteWorker implements QudsSiteWorkerHandle {
  _DetachedProcessSiteWorker({
    required this.siteName,
    required this.registry,
    required this.record,
    required this.startedAt,
  });

  @override
  final String siteName;
  final QudsWebServerRegistry registry;
  final QudsRunningServerRecord record;
  @override
  final DateTime startedAt;
  bool _stopped = false;

  @override
  String get host => record.host;

  @override
  int get port => record.port;

  @override
  int get workerPid => record.pid;

  @override
  bool get isAlive => !_stopped;

  @override
  Future<double> rssMb() async {
    final live = await registry.pingServer(record);
    if (live == null) {
      _stopped = true;
      return 0.0;
    }
    return live.rssMb;
  }

  @override
  Future<void> stop({int gracefulDrainMs = 5000}) async {
    if (_stopped) return;
    _stopped = true;
    await registry.stopByPid(record.pid);
  }
}

class _ActiveSiteRuntime {
  _ActiveSiteRuntime({
    required this.siteName,
    required this.poolName,
  });

  final String siteName;
  String poolName;
  QudsSiteWorkerHandle? worker;
  QudsSiteState state = QudsSiteState.stopped;
  int requestsHandled = 0;
  int totalRecycles = 0;
  int totalRestarts = 0;
  DateTime? lastRecycleAt;
  String? lastError;
  final List<DateTime> crashTimestamps = [];
  bool recyclingInProgress = false;

  Map<String, Object?> toJson() => {
        'name': siteName,
        'pool': poolName,
        'state': state.name,
        'upstreamPort': worker?.port ?? 0,
        'workerPid': worker?.workerPid ?? 0,
        'requestsHandled': requestsHandled,
        'totalRecycles': totalRecycles,
        'totalRestarts': totalRestarts,
        'recentCrashes': crashTimestamps.length,
        if (lastRecycleAt != null)
          'lastRecycleIso': lastRecycleAt!.toUtc().toIso8601String(),
        if (lastError != null) 'lastError': lastError,
      };
}

/// Persisted metadata written to `gateway.json` while [QudsEdgeGateway] runs.
class QudsGatewayRuntimeRecord {
  const QudsGatewayRuntimeRecord({
    required this.pid,
    required this.httpHost,
    required this.httpPort,
    this.httpsPort = 0,
    required this.controlPort,
    required this.controlToken,
    required this.startedAtIso,
  });

  final int pid;
  final String httpHost;
  final int httpPort;
  final int httpsPort;
  final int controlPort;
  final String controlToken;
  final String startedAtIso;

  Map<String, Object?> toJson() => {
        'pid': pid,
        'httpHost': httpHost,
        'httpPort': httpPort,
        'httpsPort': httpsPort,
        'controlPort': controlPort,
        'controlToken': controlToken,
        'startedAtIso': startedAtIso,
      };

  static QudsGatewayRuntimeRecord fromJson(Map<String, Object?> json) =>
      QudsGatewayRuntimeRecord(
        pid: (json['pid'] as num?)?.toInt() ?? 0,
        httpHost: '${json['httpHost'] ?? '0.0.0.0'}',
        httpPort: (json['httpPort'] as num?)?.toInt() ?? 0,
        httpsPort: (json['httpsPort'] as num?)?.toInt() ?? 0,
        controlPort: (json['controlPort'] as num?)?.toInt() ?? 0,
        controlToken: '${json['controlToken'] ?? ''}',
        startedAtIso: '${json['startedAtIso'] ?? ''}',
      );
}

/// Loopback IPC client used by `quds web` CLI and `QudsPanelServer` to query
/// and control a running [QudsEdgeGateway] instance.
class QudsGatewayClient {
  QudsGatewayClient({String? registryDir})
      : catalog = QudsHostCatalog(registryDir: registryDir);

  final QudsHostCatalog catalog;

  QudsGatewayRuntimeRecord? readRecord() {
    final f = catalog.gatewayInfoFile;
    if (!f.existsSync()) return null;
    try {
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is! Map) return null;
      return QudsGatewayRuntimeRecord.fromJson(decoded.cast<String, Object?>());
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Object?>?> _request(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final rec = readRecord();
    if (rec == null || rec.controlPort <= 0) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final uri = Uri.parse('http://127.0.0.1:${rec.controlPort}$path');
      final req = await client.openUrl(method, uri);
      req.headers.set('x-quds-gateway-token', rec.controlToken);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final resp = await req.close().timeout(const Duration(seconds: 20));
      final text = await utf8.decodeStream(resp);
      final decoded =
          text.trim().isEmpty ? <String, Object?>{} : jsonDecode(text);
      if (decoded is Map) {
        return {
          'httpStatus': resp.statusCode,
          ...decoded.cast<String, Object?>(),
        };
      }
      return {'httpStatus': resp.statusCode, 'ok': resp.statusCode < 400};
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, Object?>?> status() => _request('GET', '/status');

  Future<Map<String, Object?>?> reload() => _request('POST', '/reload');

  Future<Map<String, Object?>?> stop() => _request('POST', '/stop');

  Future<Map<String, Object?>?> startSite(String name) =>
      _request('POST', '/site/start', {'name': name});

  Future<Map<String, Object?>?> stopSite(String name) =>
      _request('POST', '/site/stop', {'name': name});

  Future<Map<String, Object?>?> recycleSite(String name) =>
      _request('POST', '/site/recycle', {'name': name});

  Future<Map<String, Object?>?> recyclePool(String name) =>
      _request('POST', '/pool/recycle', {'name': name});
}

/// Multi-site Edge Gateway, Reverse Proxy, and App Pool Supervisor.
class QudsEdgeGateway {
  QudsEdgeGateway({
    QudsHostCatalog? catalog,
    QudsWebServerRegistry? registry,
    this.httpHost = '0.0.0.0',
    this.httpPort = 8080,
    this.httpsPort,
    this.tlsCertPath,
    this.tlsKeyPath,
    this.qudsCliEntrypoint,
    this.inProcessWorkers = false,
    this.workerLauncher,
    this.watchdogInterval = const Duration(seconds: 5),
    this.healthProbeTimeout = const Duration(seconds: 15),
    this.healthProbeInterval = const Duration(milliseconds: 100),
    this.onLog,
  })  : catalog =
            catalog ?? QudsHostCatalog(registryDir: registry?.registryDir),
        registry = registry ??
            QudsWebServerRegistry(registryDir: catalog?.registryDir);

  final QudsHostCatalog catalog;
  final QudsWebServerRegistry registry;
  final String httpHost;
  final int httpPort;
  final int? httpsPort;
  final String? tlsCertPath;
  final String? tlsKeyPath;
  final String? qudsCliEntrypoint;
  final bool inProcessWorkers;
  final QudsSiteWorkerLauncher? workerLauncher;
  final Duration watchdogInterval;
  final Duration healthProbeTimeout;
  final Duration healthProbeInterval;
  final void Function(String line)? onLog;

  HttpServer? _httpServer;
  HttpServer? _httpsServer;
  HttpServer? _controlServer;
  String _controlToken = '';
  DateTime? _startedAt;
  Timer? _watchdogTimer;
  bool _closed = false;

  int _totalRequests = 0;
  int _proxiedRequests = 0;
  int _vdirRequests = 0;
  int _blocked403 = 0;
  int _redirects = 0;
  int _errors503 = 0;

  final Map<String, _ActiveSiteRuntime> _runtimes = {};
  final HttpClient _proxyClient = HttpClient()
    ..autoUncompress = false
    ..idleTimeout = const Duration(seconds: 30);

  int get boundHttpPort => _httpServer?.port ?? httpPort;
  int get boundHttpsPort => _httpsServer?.port ?? (httpsPort ?? 0);
  int get boundControlPort => _controlServer?.port ?? 0;
  bool get isRunning => _httpServer != null && !_closed;

  void _log(String msg) {
    onLog?.call('[quds-gateway] $msg');
  }

  /// Starts HTTP (and optional HTTPS) listeners, loopback IPC control channel,
  /// auto-starts all enabled `autoStart` sites from [catalog], and starts the
  /// App Pool watchdog timer.
  Future<void> start() async {
    _closed = false;
    _startedAt = DateTime.now().toUtc();

    _httpServer = await HttpServer.bind(httpHost, httpPort);
    _httpServer!.listen(
      (req) => unawaited(_handleIncoming(req, isHttps: false)),
      onError: (Object e) => _log('HTTP listener error: $e'),
    );

    if (httpsPort != null &&
        tlsCertPath != null &&
        tlsCertPath!.isNotEmpty &&
        tlsKeyPath != null &&
        tlsKeyPath!.isNotEmpty) {
      final ctx = SecurityContext()
        ..useCertificateChain(tlsCertPath!)
        ..usePrivateKey(tlsKeyPath!);
      _httpsServer = await HttpServer.bindSecure(httpHost, httpsPort!, ctx);
      _httpsServer!.listen(
        (req) => unawaited(_handleIncoming(req, isHttps: true)),
        onError: (Object e) => _log('HTTPS listener error: $e'),
      );
    }

    await _startControlServer();
    await reloadConfig();

    if (watchdogInterval > Duration.zero) {
      _watchdogTimer = Timer.periodic(
        watchdogInterval,
        (_) => unawaited(runWatchdogTick()),
      );
    }

    _log(
      'Listening on http://$httpHost:$boundHttpPort'
      '${boundHttpsPort > 0 ? ' and https://$httpHost:$boundHttpsPort' : ''} '
      '(IPC 127.0.0.1:$boundControlPort)',
    );
  }

  /// Reloads `apphost.json`: stops removed/disabled sites and starts any
  /// enabled `autoStart` site that is not currently running (unless tripped in
  /// `failed` state).
  Future<void> reloadConfig() async {
    final sites = {for (final s in catalog.listSites()) s.name: s};

    // Stop sites that were removed or disabled.
    final toStop = <String>[];
    for (final name in _runtimes.keys) {
      final def = sites[name];
      if (def == null || !def.enabled) {
        toStop.add(name);
      }
    }
    for (final name in toStop) {
      await stopSite(name, persistState: sites.containsKey(name));
      if (!sites.containsKey(name)) {
        _runtimes.remove(name);
      }
    }

    // Start enabled autoStart sites.
    for (final site in sites.values) {
      final rt = _runtimes.putIfAbsent(
        site.name,
        () => _ActiveSiteRuntime(siteName: site.name, poolName: site.pool),
      );
      rt.poolName = site.pool;
      if (!site.enabled) {
        rt.state = QudsSiteState.stopped;
        continue;
      }
      if (site.autoStart &&
          rt.worker == null &&
          rt.state != QudsSiteState.failed) {
        try {
          await startSite(site.name);
        } catch (e) {
          rt.lastError = '$e';
          _log('Failed to auto-start site "${site.name}": $e');
        }
      }
    }
  }

  /// Starts (or restarts from `stopped`/`failed`) a registered site.
  Future<void> startSite(String siteName) async {
    final site = catalog.getSite(siteName);
    if (site == null) {
      throw StateError('Site "$siteName" does not exist in catalog.');
    }
    final pool = catalog.getPool(site.pool) ??
        const QudsAppPoolConfig(name: QudsAppPoolConfig.defaultPoolName);
    if (!pool.enabled) {
      throw StateError('App pool "${pool.name}" is disabled.');
    }

    final rt = _runtimes.putIfAbsent(
      site.name,
      () => _ActiveSiteRuntime(siteName: site.name, poolName: site.pool),
    );
    rt.poolName = site.pool;
    if (rt.worker != null && rt.worker!.isAlive) {
      rt.state = QudsSiteState.running;
      return;
    }

    rt.state = QudsSiteState.starting;
    rt.lastError = null;
    rt.crashTimestamps.clear();

    final port = await _allocateUpstreamPort(preferred: site.internalPort);
    final worker = await _spawnWorker(site: site, pool: pool, port: port);
    final healthy = await _waitForHealthy(worker, pool);
    if (!healthy) {
      await worker.stop(gracefulDrainMs: 500);
      rt.state = QudsSiteState.failed;
      rt.lastError = 'Health probe failed at ${pool.healthCheckPath}';
      _persistSiteState(site.name, QudsSiteState.failed);
      throw StateError(
        'Site "${site.name}" failed readiness probe at ${pool.healthCheckPath}.',
      );
    }

    rt.worker = worker;
    rt.state = QudsSiteState.running;
    rt.requestsHandled = 0;
    _persistSiteState(site.name, QudsSiteState.running);
    _log(
        'Site "${site.name}" started on loopback 127.0.0.1:${worker.port} (pool: ${pool.name})');
  }

  /// Stops a running site worker gracefully.
  Future<void> stopSite(String siteName, {bool persistState = true}) async {
    final rt = _runtimes[siteName];
    if (rt != null) {
      final old = rt.worker;
      rt.worker = null;
      rt.state = QudsSiteState.stopped;
      if (old != null) {
        final pool = catalog.getPool(rt.poolName) ??
            const QudsAppPoolConfig(name: QudsAppPoolConfig.defaultPoolName);
        await old.stop(gracefulDrainMs: pool.gracefulDrainMs);
      }
    }
    if (persistState && catalog.getSite(siteName) != null) {
      _persistSiteState(siteName, QudsSiteState.stopped);
    }
  }

  /// Performs a **Zero-Downtime Rolling Recycle** for [siteName]:
  /// 1. Starts a fresh worker on a new ephemeral loopback port.
  /// 2. Polls `pool.healthCheckPath` until HTTP 200.
  /// 3. Atomically swaps live upstream traffic to the new worker.
  /// 4. Gracefully drains and terminates the old worker.
  Future<bool> recycleSite(String siteName) async {
    final site = catalog.getSite(siteName);
    if (site == null) {
      throw StateError('Site "$siteName" does not exist in catalog.');
    }
    final pool = catalog.getPool(site.pool) ??
        const QudsAppPoolConfig(name: QudsAppPoolConfig.defaultPoolName);
    final rt = _runtimes.putIfAbsent(
      site.name,
      () => _ActiveSiteRuntime(siteName: site.name, poolName: site.pool),
    );
    if (rt.recyclingInProgress) return false;
    rt.recyclingInProgress = true;

    final oldWorker = rt.worker;
    final prevState = rt.state;
    rt.state = QudsSiteState.recycling;

    try {
      final newPort = await _allocateUpstreamPort(preferred: 0);
      final newWorker =
          await _spawnWorker(site: site, pool: pool, port: newPort);
      final healthy = await _waitForHealthy(newWorker, pool);
      if (!healthy) {
        await newWorker.stop(gracefulDrainMs: 500);
        // Keep serving traffic on the old worker if it is still alive!
        rt.state = (oldWorker != null && oldWorker.isAlive)
            ? prevState
            : QudsSiteState.failed;
        rt.lastError =
            'Rolling recycle aborted: new worker failed health check';
        return false;
      }

      // Atomic swap — zero requests dropped.
      rt.worker = newWorker;
      rt.state = QudsSiteState.running;
      rt.requestsHandled = 0;
      rt.totalRecycles++;
      rt.lastRecycleAt = DateTime.now().toUtc();
      rt.lastError = null;
      _persistSiteState(
        site.name,
        QudsSiteState.running,
        lastRecycleIso: rt.lastRecycleAt!.toIso8601String(),
      );

      // Drain and stop old worker in the background or synchronously with small grace.
      if (oldWorker != null) {
        await oldWorker.stop(gracefulDrainMs: pool.gracefulDrainMs);
      }
      _log(
        'Recycled site "${site.name}" zero-downtime '
        '(old port: ${oldWorker?.port ?? 0} -> new port: ${newWorker.port})',
      );
      return true;
    } finally {
      rt.recyclingInProgress = false;
    }
  }

  /// Recycles every active site assigned to [poolName].
  Future<List<String>> recyclePool(String poolName) async {
    final recycled = <String>[];
    for (final site in catalog.listSites()) {
      if (site.pool == poolName && site.enabled) {
        final ok = await recycleSite(site.name);
        if (ok) recycled.add(site.name);
      }
    }
    return recycled;
  }

  /// Runs a single App Pool watchdog sweep (exposed publicly so tests can
  /// deterministically verify crash recovery, Rapid-Fail Protection, and
  /// memory/time-based recycling without waiting on wall-clock timers).
  Future<void> runWatchdogTick() async {
    if (_closed) return;
    final now = DateTime.now().toUtc();

    for (final site in catalog.listSites()) {
      if (!site.enabled) continue;
      final rt = _runtimes[site.name];
      if (rt == null || rt.recyclingInProgress) continue;
      if (rt.state == QudsSiteState.stopped ||
          rt.state == QudsSiteState.failed) {
        continue;
      }

      final pool = catalog.getPool(site.pool) ??
          const QudsAppPoolConfig(name: QudsAppPoolConfig.defaultPoolName);
      final worker = rt.worker;

      // 1. Detect worker crash / unexpected exit.
      final alive =
          worker != null && worker.isAlive && await _probeOnce(worker, pool);
      if (!alive) {
        final windowStart =
            now.subtract(Duration(seconds: pool.rapidFailWindowSeconds));
        rt.crashTimestamps.removeWhere((t) => t.isBefore(windowStart));
        rt.crashTimestamps.add(now);
        rt.worker = null;

        if (rt.crashTimestamps.length >= pool.rapidFailMaxCrashes) {
          rt.state = QudsSiteState.failed;
          rt.lastError =
              'Rapid-Fail Protection tripped (${rt.crashTimestamps.length} crashes in ${pool.rapidFailWindowSeconds}s)';
          _persistSiteState(
            site.name,
            QudsSiteState.failed,
            crashTimestamps: [
              for (final t in rt.crashTimestamps) t.toIso8601String(),
            ],
          );
          _log('RAPID-FAIL tripped for site "${site.name}": ${rt.lastError}');
          continue;
        }

        if (pool.autoRestart) {
          try {
            final port =
                await _allocateUpstreamPort(preferred: site.internalPort);
            final fresh =
                await _spawnWorker(site: site, pool: pool, port: port);
            if (await _waitForHealthy(fresh, pool)) {
              rt.worker = fresh;
              rt.state = QudsSiteState.running;
              rt.totalRestarts++;
              rt.lastError = null;
              _persistSiteState(
                site.name,
                QudsSiteState.running,
                crashTimestamps: [
                  for (final t in rt.crashTimestamps) t.toIso8601String(),
                ],
              );
              _log(
                  'Auto-restarted crashed worker for site "${site.name}" on port ${fresh.port}');
            } else {
              await fresh.stop(gracefulDrainMs: 500);
            }
          } catch (e) {
            rt.lastError = 'Auto-restart failed: $e';
          }
        } else {
          rt.state = QudsSiteState.stopped;
          _persistSiteState(site.name, QudsSiteState.stopped);
        }
        continue;
      }

      // 2. Scheduled interval recycle.
      if (pool.recycleIntervalMinutes > 0) {
        final ageMinutes = now.difference(worker.startedAt).inMinutes;
        if (ageMinutes >= pool.recycleIntervalMinutes) {
          await recycleSite(site.name);
          continue;
        }
      }

      // 3. Memory ceiling recycle.
      if (pool.maxMemoryMb > 0) {
        final rss = await worker.rssMb();
        if (rss > pool.maxMemoryMb) {
          _log(
            'Site "${site.name}" RSS ${rss.toStringAsFixed(1)} MB exceeded pool ceiling ${pool.maxMemoryMb} MB; recycling...',
          );
          await recycleSite(site.name);
        }
      }
    }
  }

  /// Live runtime snapshot returned by CLI `gateway status` & Panel `/api/host/gateway`.
  Map<String, Object?> statusSnapshot() => {
        'running': isRunning,
        'pid': pid,
        'httpHost': httpHost,
        'httpPort': boundHttpPort,
        'httpsPort': boundHttpsPort,
        'controlPort': boundControlPort,
        'startedAtIso': _startedAt?.toIso8601String() ?? '',
        'uptimeSeconds': _startedAt == null
            ? 0
            : DateTime.now().toUtc().difference(_startedAt!).inSeconds,
        'stats': {
          'totalRequests': _totalRequests,
          'proxiedRequests': _proxiedRequests,
          'vdirRequests': _vdirRequests,
          'blocked403': _blocked403,
          'redirects': _redirects,
          'errors503': _errors503,
        },
        'sites': [
          for (final rt in _runtimes.values) rt.toJson(),
        ],
      };

  /// Gracefully stops the gateway, IPC control channel, and all managed workers.
  Future<void> close({bool force = false}) async {
    if (_closed) return;
    _closed = true;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;

    try {
      await _httpServer?.close(force: force);
    } catch (_) {}
    try {
      await _httpsServer?.close(force: force);
    } catch (_) {}
    try {
      await _controlServer?.close(force: true);
    } catch (_) {}

    for (final name in _runtimes.keys.toList()) {
      await stopSite(name, persistState: true);
    }
    _proxyClient.close(force: true);

    try {
      if (catalog.gatewayInfoFile.existsSync()) {
        catalog.gatewayInfoFile.deleteSync();
      }
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Request Pipeline (Host Routing -> IP Filter -> HTTPS -> Rewrite -> VDir -> Proxy)
  // ---------------------------------------------------------------------------

  Future<void> _handleIncoming(
    HttpRequest req, {
    required bool isHttps,
  }) async {
    _totalRequests++;
    try {
      final rawHostHeader = req.headers.value(HttpHeaders.hostHeader) ?? '';
      final incomingHost = _extractHostname(rawHostHeader);
      final incomingPort = isHttps ? boundHttpsPort : boundHttpPort;
      final protocol = isHttps ? 'https' : 'http';

      final site = catalog.resolveSiteForRequest(
        incomingHost: incomingHost,
        protocol: protocol,
        port: incomingPort,
      );

      if (site == null) {
        req.response.statusCode = HttpStatus.notFound;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'error': 'No Quds Web site matched host "$incomingHost".',
        }));
        await req.response.close();
        return;
      }

      // 1. IP Allow / Deny Restrictions
      final clientIp = _extractClientIp(req);
      if (!QudsSiteIpFilter.isAllowed(
        clientIp: clientIp,
        allow: site.ipAllow,
        deny: site.ipDeny,
      )) {
        _blocked403++;
        req.response.statusCode = HttpStatus.forbidden;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'error': 'Access denied by IP restriction policy.',
          'site': site.name,
        }));
        await req.response.close();
        return;
      }

      // 2. Force HTTPS 301 Redirect
      if (site.forceHttps && !isHttps) {
        _redirects++;
        final targetPort = boundHttpsPort > 0 ? boundHttpsPort : 443;
        final portSuffix = targetPort == 443 ? '' : ':$targetPort';
        final targetHost = incomingHost.isNotEmpty ? incomingHost : 'localhost';
        final query = req.uri.hasQuery ? '?${req.uri.query}' : '';
        final location = 'https://$targetHost$portSuffix${req.uri.path}$query';
        req.response.statusCode = HttpStatus.movedPermanently;
        req.response.headers.set(HttpHeaders.locationHeader, location);
        _applySiteHeaders(req.response.headers, site);
        await req.response.close();
        return;
      }

      // 3. URL Rewrite / Redirect Rules
      var effectivePath = req.uri.path;
      for (final rule in site.rewriteRules) {
        final rewritten = rule.apply(effectivePath);
        if (rewritten == null) continue;
        if (rule.type == QudsRewriteType.redirect301 ||
            rule.type == QudsRewriteType.redirect302) {
          _redirects++;
          req.response.statusCode = rule.type == QudsRewriteType.redirect301
              ? HttpStatus.movedPermanently
              : HttpStatus.found;
          final location = (!rewritten.contains('?') && req.uri.hasQuery)
              ? '$rewritten?${req.uri.query}'
              : rewritten;
          req.response.headers.set(HttpHeaders.locationHeader, location);
          _applySiteHeaders(req.response.headers, site);
          await req.response.close();
          return;
        }
        effectivePath = rewritten;
        if (rule.stopProcessing) break;
      }

      // 4. Virtual Directories (longest matching prefix first)
      if (site.virtualDirs.isNotEmpty) {
        final vdir = _matchVirtualDir(site.virtualDirs, effectivePath);
        if (vdir != null) {
          await _serveVirtualDir(req, site, vdir, effectivePath);
          return;
        }
      }

      // 5. Reverse Proxy to Site Worker
      final rt = _runtimes[site.name];
      final worker = rt?.worker;
      if (rt == null ||
          worker == null ||
          !worker.isAlive ||
          rt.state == QudsSiteState.failed ||
          rt.state == QudsSiteState.stopped) {
        _errors503++;
        req.response.statusCode = HttpStatus.serviceUnavailable;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'error':
              'Site "${site.name}" is unavailable (${rt?.state.name ?? 'stopped'}).',
          'site': site.name,
          if (rt?.lastError != null) 'reason': rt!.lastError,
        }));
        await req.response.close();
        return;
      }

      await _proxyToWorker(
        req: req,
        site: site,
        rt: rt,
        worker: worker,
        effectivePath: effectivePath,
        clientIp: clientIp,
        isHttps: isHttps,
      );
    } catch (e) {
      try {
        req.response.statusCode = HttpStatus.badGateway;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'error': 'Gateway proxy error: $e'}));
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<void> _proxyToWorker({
    required HttpRequest req,
    required QudsSiteDefinition site,
    required _ActiveSiteRuntime rt,
    required QudsSiteWorkerHandle worker,
    required String effectivePath,
    required String clientIp,
    required bool isHttps,
  }) async {
    _proxiedRequests++;
    rt.requestsHandled++;

    final query = req.uri.hasQuery ? '?${req.uri.query}' : '';

    // Bidirectional WebSocket upgrade proxy.
    if (WebSocketTransformer.isUpgradeRequest(req)) {
      await _proxyWebSocket(
        req: req,
        site: site,
        worker: worker,
        effectivePath: effectivePath,
        query: query,
        clientIp: clientIp,
        isHttps: isHttps,
      );
      return;
    }

    final upstreamUri =
        Uri.parse('http://${worker.host}:${worker.port}$effectivePath$query');

    final upReq = await _proxyClient.openUrl(req.method, upstreamUri);
    upReq.followRedirects = false;

    // Copy request headers, preserving Host & adding standard proxy headers.
    req.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower == 'connection' ||
          lower == 'keep-alive' ||
          lower == 'transfer-encoding' ||
          lower == 'upgrade') {
        return;
      }
      for (final v in values) {
        upReq.headers.add(name, v);
      }
    });
    upReq.headers.set('x-forwarded-for', clientIp);
    upReq.headers.set('x-forwarded-proto', isHttps ? 'https' : 'http');
    final origHost = req.headers.value(HttpHeaders.hostHeader);
    if (origHost != null && origHost.isNotEmpty) {
      upReq.headers.set('x-forwarded-host', origHost);
    }
    upReq.headers.set('x-quds-site', site.name);

    await upReq.addStream(req);
    final upResp = await upReq.close();

    req.response.statusCode = upResp.statusCode;
    final removeLower = {
      for (final h in site.removeHeaders) h.trim().toLowerCase(),
    };
    upResp.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower == 'transfer-encoding' ||
          lower == 'connection' ||
          lower == 'keep-alive' ||
          removeLower.contains(lower)) {
        return;
      }
      for (final v in values) {
        req.response.headers.add(name, v);
      }
    });
    _applySiteHeaders(req.response.headers, site);

    await req.response.addStream(upResp);
    await req.response.close();

    // Request-count-based automatic rolling recycle (AppPool Request Limit).
    final pool = catalog.getPool(site.pool);
    if (pool != null &&
        pool.recycleMaxRequests > 0 &&
        rt.requestsHandled >= pool.recycleMaxRequests &&
        !rt.recyclingInProgress) {
      unawaited(recycleSite(site.name));
    }
  }

  Future<void> _proxyWebSocket({
    required HttpRequest req,
    required QudsSiteDefinition site,
    required QudsSiteWorkerHandle worker,
    required String effectivePath,
    required String query,
    required String clientIp,
    required bool isHttps,
  }) async {
    final upstreamUrl =
        'ws://${worker.host}:${worker.port}$effectivePath$query';
    final wsHeaders = <String, dynamic>{
      'x-forwarded-for': clientIp,
      'x-forwarded-proto': isHttps ? 'https' : 'http',
      'x-quds-site': site.name,
    };
    final origHost = req.headers.value(HttpHeaders.hostHeader);
    if (origHost != null && origHost.isNotEmpty) {
      wsHeaders['x-forwarded-host'] = origHost;
    }
    final cookie = req.headers.value(HttpHeaders.cookieHeader);
    if (cookie != null && cookie.isNotEmpty) {
      wsHeaders['cookie'] = cookie;
    }
    final auth = req.headers.value(HttpHeaders.authorizationHeader);
    if (auth != null && auth.isNotEmpty) {
      wsHeaders['authorization'] = auth;
    }

    final upstreamWs = await WebSocket.connect(upstreamUrl, headers: wsHeaders);
    final clientWs = await WebSocketTransformer.upgrade(req);

    final c2u = clientWs.listen(
      (data) {
        if (upstreamWs.readyState == WebSocket.open) {
          upstreamWs.add(data);
        }
      },
      onDone: () => unawaited(upstreamWs.close()),
      onError: (_) => unawaited(upstreamWs.close()),
    );
    final u2c = upstreamWs.listen(
      (data) {
        if (clientWs.readyState == WebSocket.open) {
          clientWs.add(data);
        }
      },
      onDone: () => unawaited(clientWs.close()),
      onError: (_) => unawaited(clientWs.close()),
    );

    await Future.any([clientWs.done, upstreamWs.done]);
    await c2u.cancel();
    await u2c.cancel();
    try {
      await clientWs.close();
    } catch (_) {}
    try {
      await upstreamWs.close();
    } catch (_) {}
  }

  void _applySiteHeaders(HttpHeaders headers, QudsSiteDefinition site) {
    for (final h in site.removeHeaders) {
      headers.removeAll(h.trim().toLowerCase());
    }
    for (final entry in site.customHeaders.entries) {
      headers.set(entry.key, entry.value);
    }
  }

  QudsVirtualDir? _matchVirtualDir(List<QudsVirtualDir> dirs, String path) {
    QudsVirtualDir? best;
    for (final d in dirs) {
      final prefix = d.normalizedPrefix;
      final matched = path == prefix ||
          path.startsWith('$prefix/') ||
          (prefix == '/' && path.startsWith('/'));
      if (!matched) continue;
      if (best == null || prefix.length > best.normalizedPrefix.length) {
        best = d;
      }
    }
    return best;
  }

  Future<void> _serveVirtualDir(
    HttpRequest req,
    QudsSiteDefinition site,
    QudsVirtualDir vdir,
    String effectivePath,
  ) async {
    _vdirRequests++;
    final prefix = vdir.normalizedPrefix;
    var rel = effectivePath.substring(prefix.length);
    if (rel.startsWith('/')) rel = rel.substring(1);
    rel = Uri.decodeComponent(rel);

    final baseDir = Directory(vdir.physicalPath).absolute;
    if (!baseDir.existsSync()) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }

    // Strict path-traversal protection.
    final normRel = rel.replaceAll('\\', '/');
    if (normRel.split('/').contains('..')) {
      req.response.statusCode = HttpStatus.forbidden;
      req.response.write('Path traversal blocked.');
      await req.response.close();
      return;
    }

    final targetPath = normRel.isEmpty
        ? baseDir.path
        : '${baseDir.path}${Platform.pathSeparator}${normRel.replaceAll('/', Platform.pathSeparator)}';
    final absBase = baseDir.resolveSymbolicLinksSync();
    final targetType = FileSystemEntity.typeSync(targetPath);

    if (targetType == FileSystemEntityType.notFound) {
      req.response.statusCode = HttpStatus.notFound;
      _applySiteHeaders(req.response.headers, site);
      req.response.write('Not found');
      await req.response.close();
      return;
    }

    final resolvedTarget = File(targetPath).resolveSymbolicLinksSync();
    if (resolvedTarget != absBase &&
        !resolvedTarget.startsWith('$absBase${Platform.pathSeparator}')) {
      req.response.statusCode = HttpStatus.forbidden;
      req.response.write('Access denied.');
      await req.response.close();
      return;
    }

    if (targetType == FileSystemEntityType.directory) {
      final indexFile =
          File('$resolvedTarget${Platform.pathSeparator}index.html');
      if (indexFile.existsSync()) {
        await _sendStaticFile(req, site, indexFile);
        return;
      }
      if (!vdir.directoryBrowsing) {
        req.response.statusCode = HttpStatus.forbidden;
        _applySiteHeaders(req.response.headers, site);
        req.response.write('Directory browsing is disabled.');
        await req.response.close();
        return;
      }
      final entries = Directory(resolvedTarget).listSync()
        ..sort((a, b) => a.path.compareTo(b.path));
      final buf = StringBuffer()
        ..writeln('<!doctype html><html><head><meta charset="utf-8">')
        ..writeln('<title>Index of $effectivePath</title></head><body>')
        ..writeln('<h1>Index of $effectivePath</h1><ul>');
      for (final e in entries) {
        final name = e.path.split(Platform.pathSeparator).last;
        final isDir = e is Directory;
        final href = effectivePath.endsWith('/')
            ? '$effectivePath$name${isDir ? '/' : ''}'
            : '$effectivePath/$name${isDir ? '/' : ''}';
        buf.writeln('<li><a href="$href">$name${isDir ? '/' : ''}</a></li>');
      }
      buf.writeln('</ul></body></html>');
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.contentType = ContentType.html;
      _applySiteHeaders(req.response.headers, site);
      req.response.write(buf.toString());
      await req.response.close();
      return;
    }

    await _sendStaticFile(req, site, File(resolvedTarget));
  }

  Future<void> _sendStaticFile(
    HttpRequest req,
    QudsSiteDefinition site,
    File file,
  ) async {
    final stat = file.statSync();
    final etag = '"${stat.modified.microsecondsSinceEpoch}-${stat.size}"';
    if (req.headers.value(HttpHeaders.ifNoneMatchHeader) == etag) {
      req.response.statusCode = HttpStatus.notModified;
      req.response.headers.set(HttpHeaders.etagHeader, etag);
      _applySiteHeaders(req.response.headers, site);
      await req.response.close();
      return;
    }

    final bytes = await file.readAsBytes();
    req.response.statusCode = HttpStatus.ok;
    req.response.headers
        .set(HttpHeaders.contentTypeHeader, _mimeFor(file.path));
    req.response.headers.set(HttpHeaders.etagHeader, etag);
    req.response.headers.contentLength = bytes.length;
    _applySiteHeaders(req.response.headers, site);
    if (req.method.toUpperCase() != 'HEAD') {
      req.response.add(bytes);
    }
    await req.response.close();
  }

  static String _mimeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.html') || lower.endsWith('.htm')) {
      return 'text/html; charset=utf-8';
    }
    if (lower.endsWith('.css')) return 'text/css; charset=utf-8';
    if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
      return 'application/javascript; charset=utf-8';
    }
    if (lower.endsWith('.json')) return 'application/json; charset=utf-8';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.ico')) return 'image/x-icon';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.txt') || lower.endsWith('.md')) {
      return 'text/plain; charset=utf-8';
    }
    if (lower.endsWith('.wasm')) return 'application/wasm';
    return 'application/octet-stream';
  }

  // ---------------------------------------------------------------------------
  // Worker Spawning & Readiness Probes
  // ---------------------------------------------------------------------------

  Future<int> _allocateUpstreamPort({required int preferred}) async {
    if (preferred > 0 &&
        await QudsWebServerRegistry.isPortAvailable('127.0.0.1', preferred)) {
      return preferred;
    }
    final probe = await ServerSocket.bind('127.0.0.1', 0);
    final port = probe.port;
    await probe.close();
    return port;
  }

  Future<QudsSiteWorkerHandle> _spawnWorker({
    required QudsSiteDefinition site,
    required QudsAppPoolConfig pool,
    required int port,
  }) async {
    if (workerLauncher != null) {
      return workerLauncher!(site: site, pool: pool, port: port);
    }
    if (inProcessWorkers || qudsCliEntrypoint == null) {
      final server = QudsHttpServer(
        rootDir: site.rootDir,
        mode: site.mode,
        host: '127.0.0.1',
        port: port,
        workers: 1,
        trustProxy: true,
        healthEndpoints: true,
        maxMemoryMb: pool.maxMemoryMb > 0 ? pool.maxMemoryMb : null,
        gracefulShutdownMs: pool.gracefulDrainMs,
      );
      await server.start();
      return _InProcessSiteWorker(
        siteName: site.name,
        server: server,
        startedAt: DateTime.now().toUtc(),
      );
    }

    final live = await registry.spawnDetachedServer(
      projectDir: site.rootDir,
      qudsCliEntrypoint: qudsCliEntrypoint!,
      mode: site.mode,
      host: '127.0.0.1',
      port: port,
      workers: pool.workers,
      trustProxy: true,
      maxMemoryMb: pool.maxMemoryMb > 0 ? pool.maxMemoryMb : null,
    );
    return _DetachedProcessSiteWorker(
      siteName: site.name,
      registry: registry,
      record: live.record,
      startedAt: DateTime.now().toUtc(),
    );
  }

  Future<bool> _waitForHealthy(
    QudsSiteWorkerHandle worker,
    QudsAppPoolConfig pool,
  ) async {
    final deadline = DateTime.now().add(healthProbeTimeout);
    while (DateTime.now().isBefore(deadline)) {
      if (!worker.isAlive) return false;
      if (await _probeOnce(worker, pool)) return true;
      await Future<void>.delayed(healthProbeInterval);
    }
    return false;
  }

  Future<bool> _probeOnce(
    QudsSiteWorkerHandle worker,
    QudsAppPoolConfig pool,
  ) async {
    if (!worker.isAlive) return false;
    final path = pool.healthCheckPath.startsWith('/')
        ? pool.healthCheckPath
        : '/${pool.healthCheckPath}';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await client.getUrl(
        Uri.parse('http://${worker.host}:${worker.port}$path'),
      );
      final resp = await req.close().timeout(const Duration(seconds: 2));
      await resp.drain<void>();
      return resp.statusCode >= 200 && resp.statusCode < 400;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  void _persistSiteState(
    String siteName,
    QudsSiteState state, {
    String? lastRecycleIso,
    List<String>? crashTimestamps,
  }) {
    try {
      if (catalog.getSite(siteName) == null) return;
      catalog.updateSite(
        siteName,
        (s) => s.copyWith(
          state: state,
          lastRecycleIso: lastRecycleIso ?? s.lastRecycleIso,
          crashTimestamps: crashTimestamps ?? s.crashTimestamps,
        ),
      );
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Loopback IPC Control Server (`gateway.json`)
  // ---------------------------------------------------------------------------

  Future<void> _startControlServer() async {
    _controlToken = _randomToken();
    _controlServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _controlServer!.listen((req) => unawaited(_handleControlRequest(req)));

    final dir = Directory(catalog.registryDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final rec = QudsGatewayRuntimeRecord(
      pid: pid,
      httpHost: httpHost,
      httpPort: boundHttpPort,
      httpsPort: boundHttpsPort,
      controlPort: boundControlPort,
      controlToken: _controlToken,
      startedAtIso: _startedAt!.toIso8601String(),
    );
    final tmp = File('${catalog.gatewayInfoFile.path}.$pid.tmp');
    tmp.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(rec.toJson()));
    tmp.renameSync(catalog.gatewayInfoFile.path);
  }

  Future<void> _handleControlRequest(HttpRequest req) async {
    try {
      req.response.headers.contentType = ContentType.json;
      final token = req.headers.value('x-quds-gateway-token');
      if (token != _controlToken) {
        req.response.statusCode = HttpStatus.forbidden;
        req.response.write(jsonEncode({'ok': false, 'error': 'Forbidden'}));
        await req.response.close();
        return;
      }

      final path = req.uri.path;
      final method = req.method.toUpperCase();
      Map<String, Object?> body = const {};
      if (method == 'POST') {
        final raw = await utf8.decodeStream(req);
        if (raw.trim().isNotEmpty) {
          final dec = jsonDecode(raw);
          if (dec is Map) body = dec.cast<String, Object?>();
        }
      }

      if (method == 'GET' && path == '/status') {
        req.response.write(jsonEncode({'ok': true, ...statusSnapshot()}));
        await req.response.close();
        return;
      }
      if (method == 'POST' && path == '/reload') {
        await reloadConfig();
        req.response.write(jsonEncode({'ok': true, ...statusSnapshot()}));
        await req.response.close();
        return;
      }
      if (method == 'POST' && path == '/site/start') {
        final name = '${body['name'] ?? ''}'.trim();
        await startSite(name);
        req.response.write(jsonEncode({'ok': true, 'site': name}));
        await req.response.close();
        return;
      }
      if (method == 'POST' && path == '/site/stop') {
        final name = '${body['name'] ?? ''}'.trim();
        await stopSite(name);
        req.response.write(jsonEncode({'ok': true, 'site': name}));
        await req.response.close();
        return;
      }
      if (method == 'POST' && path == '/site/recycle') {
        final name = '${body['name'] ?? ''}'.trim();
        final ok = await recycleSite(name);
        req.response.write(jsonEncode({'ok': ok, 'site': name}));
        await req.response.close();
        return;
      }
      if (method == 'POST' && path == '/pool/recycle') {
        final name = '${body['name'] ?? ''}'.trim();
        final recycled = await recyclePool(name);
        req.response.write(
            jsonEncode({'ok': true, 'pool': name, 'recycled': recycled}));
        await req.response.close();
        return;
      }
      if (method == 'POST' && path == '/stop') {
        req.response.write(jsonEncode({'ok': true, 'stopping': true}));
        await req.response.close();
        unawaited(Future<void>.microtask(() => close(force: false)));
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      req.response
          .write(jsonEncode({'ok': false, 'error': 'Unknown IPC route'}));
      await req.response.close();
    } catch (e) {
      try {
        req.response.statusCode = HttpStatus.internalServerError;
        req.response.write(jsonEncode({'ok': false, 'error': '$e'}));
        await req.response.close();
      } catch (_) {}
    }
  }

  static String _extractHostname(String rawHostHeader) {
    final h = rawHostHeader.trim().toLowerCase();
    if (h.isEmpty) return '';
    if (h.startsWith('[')) {
      final close = h.indexOf(']');
      return close > 0 ? h.substring(0, close + 1) : h;
    }
    final colon = h.lastIndexOf(':');
    return colon > 0 ? h.substring(0, colon) : h;
  }

  static String _extractClientIp(HttpRequest req) {
    final xff = req.headers.value('x-forwarded-for');
    if (xff != null && xff.trim().isNotEmpty) {
      return xff.split(',').first.trim();
    }
    return req.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
  }

  static String _randomToken() {
    const hex = '0123456789abcdef';
    final rng = math.Random.secure();
    return List.generate(32, (_) => hex[rng.nextInt(16)]).join();
  }
}
