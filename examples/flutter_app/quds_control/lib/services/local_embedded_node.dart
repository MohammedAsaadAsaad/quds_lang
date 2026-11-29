/// Real on-device Quds Web Panel + in-process QudsHttpServer host for Android,
/// iOS, and Desktop.
///
/// Runs a genuine [QudsPanelServer] with [QudsPanelStore] (PBKDF2, TOTP 2FA,
/// Ed25519 device signing, RBAC, append-only audit log) managing real
/// [QudsHttpServer] + [QudsServerControlChannel] instances on `127.0.0.1`.
/// Zero simulation — every metric, HTTP response, `.env` hot-swap, cache bump,
/// and SSE log line comes directly from the real Quds Web engine.
library;

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import 'panel_api_client.dart';

class _ManagedInProcessSite {
  _ManagedInProcessSite({
    required this.server,
    required this.controlChannel,
    required this.logFile,
  });

  final QudsHttpServer server;
  final QudsServerControlChannel controlChannel;
  final String logFile;
}

/// Hosts a real local [QudsPanelServer] and real [QudsHttpServer] instances
/// directly inside the Flutter app process.
class LocalEmbeddedQudsNode {
  LocalEmbeddedQudsNode({
    this.customBaseDir,
    this.preferredPanelPort = 9090,
  });

  final String? customBaseDir;
  final int preferredPanelPort;

  QudsWebServerRegistry? _registry;
  QudsPanelStore? _store;
  QudsPanelServer? _panel;
  final Map<int, _ManagedInProcessSite> _runningSites = {};

  String? _sitesRoot;
  String? _webAdminPassword;

  bool get isRunning => _panel != null;
  Uri? get panelUri => _panel?.uri;
  String get adminUsername => 'admin';
  String? get webAdminPassword => _webAdminPassword;
  String? get sitesRoot => _sitesRoot;

  /// Starts the real local [QudsPanelServer] + two real Quds Web servers
  /// (`quds_portal` and `quds_api`), then pairs this device over genuine
  /// single-use QR challenge + RFC 8032 Ed25519 keypair.
  Future<QudsControlNode> startAndPair(QudsPanelApiClient apiClient) async {
    await stop();

    final rootPath = customBaseDir ??
        '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}local_quds_node';
    final sitesDir = Directory('$rootPath${Platform.pathSeparator}sites')
      ..createSync(recursive: true);
    _sitesRoot = sitesDir.path;
    final registryDir = Directory('$rootPath${Platform.pathSeparator}registry')
      ..createSync(recursive: true);
    final panelDataDir =
        Directory('$rootPath${Platform.pathSeparator}panel_data')
          ..createSync(recursive: true);

    final portalDir = _ensurePortalSite(sitesDir.path);
    final apiDir = _ensureApiSite(sitesDir.path);

    _registry = QudsWebServerRegistry(registryDir: registryDir.path);
    _store = QudsPanelStore(
      dataDir: panelDataDir.path,
      allowedSiteRoots: [sitesDir.path],
      pbkdf2Iterations: 40000, // Fast enough for mobile CPU while still strong
    );
    _webAdminPassword = _store!.ensureBootstrapAdmin(
          username: 'admin',
          password: 'QudsLocal!2026',
        ) ??
        'QudsLocal!2026';

    final panelPort = await QudsWebServerRegistry.findFreePort(
            '127.0.0.1', preferredPanelPort) ??
        0;
    _panel = QudsPanelServer(
      store: _store!,
      registry: _registry!,
      host: '127.0.0.1',
      port: panelPort,
      serverStarter: _startInProcessSite,
    );
    await _panel!.start();

    // Start 2 real Quds Web servers on free ports starting at 8080 & 8081.
    final p1 = await QudsWebServerRegistry.findFreePort('127.0.0.1', 8080) ?? 0;
    final s1 = await _startInProcessSite(
      rootDir: portalDir,
      host: '127.0.0.1',
      port: p1,
      mode: QudsWebMode.full,
      workers: 1,
      production: false,
      sandbox: false,
      maxMemoryMb: 512,
      maxConcurrentRequests: 256,
    );

    final p2 = await QudsWebServerRegistry.findFreePort(
          '127.0.0.1',
          s1.record.port + 1,
        ) ??
        0;
    final s2 = await _startInProcessSite(
      rootDir: apiDir,
      host: '127.0.0.1',
      port: p2,
      mode: QudsWebMode.apiOnly,
      workers: 1,
      production: false,
      sandbox: false,
      maxMemoryMb: 256,
      maxConcurrentRequests: 128,
    );

    // Send 2 real warmup HTTP requests so initial metrics & logs are live.
    await sendRealHttpBurst(s1.record.port, path: '/', count: 2);
    await sendRealHttpBurst(s2.record.port, path: '/status', count: 2);

    // Pair the Flutter client with the real local panel via Ed25519!
    final challenge = _store!.createPairingChallenge(
      role: QudsPanelRole.admin,
      createdBy: 'local-bootstrap',
      label: 'هذا الجهاز (محلي حقيقي)',
    );
    return apiClient.pairWithNode(
      baseUrl: _panel!.uri.toString(),
      code: challenge.code,
      deviceName:
          Platform.isAndroid ? 'Android On-Device' : 'Quds Control Local',
      nodeLabel: 'هذا الجهاز (محلي حقيقي)',
    );
  }

  Future<QudsLiveServerStatus> _startInProcessSite({
    required String rootDir,
    required String host,
    required int port,
    required QudsWebMode mode,
    required int workers,
    required bool production,
    required bool sandbox,
    int? maxMemoryMb,
    int? maxConcurrentRequests,
  }) async {
    final logsDir = _registry!.logsDir;
    if (!logsDir.existsSync()) logsDir.createSync(recursive: true);
    final logPath =
        '${logsDir.path}${Platform.pathSeparator}site_${DateTime.now().millisecondsSinceEpoch}.log';
    File(logPath).writeAsStringSync(
      '[INFO] Starting real QudsHttpServer ($rootDir) mode=${mode.name}\n',
    );

    final server = QudsHttpServer(
      rootDir: rootDir,
      host: host,
      port: port,
      mode: mode,
      workers: 1, // Single-isolate in-process worker for mobile safety
      production: production,
      sandbox: sandbox,
      gzip: true,
      maxMemoryMb: maxMemoryMb,
      maxConcurrentRequests: maxConcurrentRequests,
      logRequests: true,
      logFile: logPath,
    );
    await server.start();

    late final QudsServerControlChannel channel;
    channel = QudsServerControlChannel(
      server: server,
      registry: _registry!,
      logFile: logPath,
      onShutdownRequested: () async {
        _runningSites.remove(server.port);
        await server.close(force: false);
      },
    );
    final rec = await channel.start();
    _runningSites[server.port] = _ManagedInProcessSite(
      server: server,
      controlChannel: channel,
      logFile: logPath,
    );

    final status = await _registry!.pingServer(rec);
    if (status == null) {
      throw StateError('Failed to verify live IPC for started local server');
    }
    return status;
  }

  /// Sends [count] real HTTP GET requests to a running local Quds Web server
  /// (reusing a single session cookie so sessions stay tidy).
  Future<({int succeeded, int failed, double avgMs})> sendRealHttpBurst(
    int port, {
    String path = '/',
    int count = 10,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    var ok = 0;
    var fail = 0;
    final sw = Stopwatch()..start();
    List<Cookie> cookies = const [];

    try {
      for (var i = 0; i < count; i++) {
        try {
          final uri = Uri.parse('http://127.0.0.1:$port$path');
          final req = await client.getUrl(uri);
          for (final c in cookies) {
            req.cookies.add(c);
          }
          final res = await req.close();
          if (res.cookies.isNotEmpty) cookies = res.cookies;
          await res.drain<void>();
          if (res.statusCode >= 200 && res.statusCode < 400) {
            ok++;
          } else {
            fail++;
          }
        } catch (_) {
          fail++;
        }
      }
    } finally {
      sw.stop();
      client.close(force: true);
    }
    final avg = count > 0 ? sw.elapsedMilliseconds / count : 0.0;
    return (succeeded: ok, failed: fail, avgMs: avg);
  }

  /// Stops the local embedded panel and all in-process Quds Web servers cleanly.
  Future<void> stop() async {
    for (final handle in _runningSites.values.toList()) {
      try {
        await handle.controlChannel.close();
        await handle.server.close(force: true);
      } catch (_) {}
    }
    _runningSites.clear();
    await _panel?.close(force: true);
    _panel = null;
  }

  String _ensurePortalSite(String sitesRoot) {
    final sep = Platform.pathSeparator;
    final dir = Directory('$sitesRoot${sep}quds_portal');
    final appDir = Directory('${dir.path}${sep}app')
      ..createSync(recursive: true);
    final envFile = File('${dir.path}$sep.env');
    if (!envFile.existsSync()) {
      envFile.writeAsStringSync('''
APP_NAME=Quds On-Device Portal
APP_SECRET=local_portal_secret_987654
DB_PASSWORD=local_db_pass_123456
QUDS_WEB_MAX_MEMORY_MB=512
QUDS_WEB_MAX_CONCURRENT_REQUESTS=256
QUDS_WEB_CACHE_VERSION=v1
''');
    }
    final indexFile = File('${appDir.path}${sep}index.qhtml');
    if (!indexFile.existsSync()) {
      indexFile.writeAsStringSync('''
---
title = "بوابة قدس المحلية الحقيقية"
engine = "Quds Web Engine (On-Device)"
---
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head><meta charset="utf-8"><title>{{ title }}</title></head>
<body style="font-family:sans-serif;background:#0b101b;color:#e2e8f0;padding:28px">
  <h1>{{ title }}</h1>
  <p>يعمل هذا الموقع فعلياً عبر محرك <strong>{{ engine }}</strong> مباشرة على جهازك!</p>
</body>
</html>
''');
    }
    return dir.path;
  }

  String _ensureApiSite(String sitesRoot) {
    final sep = Platform.pathSeparator;
    final dir = Directory('$sitesRoot${sep}quds_api');
    final appDir = Directory('${dir.path}${sep}app')
      ..createSync(recursive: true);
    final envFile = File('${dir.path}$sep.env');
    if (!envFile.existsSync()) {
      envFile.writeAsStringSync('''
API_NAME=Quds On-Device REST API
API_SECRET_TOKEN=local_api_secret_554433
QUDS_WEB_MAX_MEMORY_MB=256
QUDS_WEB_MAX_CONCURRENT_REQUESTS=128
QUDS_WEB_CACHE_VERSION=api-v1
''');
    }
    final statusFile = File('${appDir.path}${sep}status.quds');
    if (!statusFile.existsSync()) {
      statusFile.writeAsStringSync('''
import "quds:web" as web

handle(req) -> web.Response:
  return web.json({
    "ok": true,
    "service": "quds_on_device_api",
    "method": req.method,
    "path": req.path
  })
''');
    }
    return dir.path;
  }
}
