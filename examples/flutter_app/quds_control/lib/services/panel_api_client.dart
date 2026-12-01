/// Zero-Trust Ed25519-signed HTTP + SSE client for `quds web panel`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:quds/web_server.dart';

import '../models/panel_node.dart';

/// Exception thrown when a `quds web panel` API request fails.
class QudsPanelApiException implements Exception {
  const QudsPanelApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'HTTP $statusCode: $message';
}

/// Signed telemetry snapshot delivered over `/api/events/stream`.
class QudsLiveTelemetryEvent {
  const QudsLiveTelemetryEvent({
    required this.overview,
    required this.servers,
    required this.allowedRoots,
  });

  final QudsNodeOverview overview;
  final List<QudsManagedServer> servers;
  final List<String> allowedRoots;
}

/// Hardened HTTP + SSE client communicating with one or more `quds web panel`
/// nodes using RFC 8032 Ed25519 signed requests (zero password over the wire).
class QudsPanelApiClient {
  QudsPanelApiClient({
    this.timeout = const Duration(seconds: 10),
  });

  final Duration timeout;

  HttpClient _buildClient({String? pinnedCertSha256}) {
    final client = HttpClient()..connectionTimeout = timeout;
    if (pinnedCertSha256 != null && pinnedCertSha256.trim().isNotEmpty) {
      final expected = pinnedCertSha256.trim().toLowerCase();
      client.badCertificateCallback = (X509Certificate cert, String _, int __) {
        final actual = panelSha256Hex(cert.der).toLowerCase();
        return constantTimeStringEqual(actual, expected);
      };
    }
    return client;
  }

  /// Pairs this device with a `quds web panel` node using a single-use 90s
  /// pairing [code] (from QR or terminal) and a freshly generated Ed25519 keypair.
  Future<QudsControlNode> pairWithNode({
    required String baseUrl,
    required String code,
    required String deviceName,
    String? nodeLabel,
    String? pinnedCertSha256,
  }) async {
    final kp = generateEd25519KeyPair();
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$cleanBase/api/pairing/claim');
    final client = _buildClient(pinnedCertSha256: pinnedCertSha256);

    try {
      final req = await client.postUrl(uri).timeout(timeout);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'code': code.trim(),
        'deviceName': deviceName.trim().isEmpty
            ? 'Quds Web Control'
            : deviceName.trim(),
        'publicKeyBase64Url': kp.publicKeyBase64Url,
      }));
      final res = await req.close().timeout(timeout);
      final text = await utf8.decoder.bind(res).join().timeout(timeout);
      final data = _decodeMap(text);
      if (res.statusCode != 200) {
        throw QudsPanelApiException(
          res.statusCode,
          '${data['error'] ?? 'Pairing failed'}',
        );
      }
      final dev = (data['device'] as Map?)?.cast<String, Object?>() ?? const {};
      final deviceId = '${dev['id'] ?? ''}';
      if (deviceId.isEmpty) {
        throw const QudsPanelApiException(500, 'Missing device id in reply');
      }
      return QudsControlNode(
        id: 'node_${DateTime.now().microsecondsSinceEpoch}',
        label: (nodeLabel != null && nodeLabel.trim().isNotEmpty)
            ? nodeLabel.trim()
            : Uri.parse(cleanBase).host,
        baseUrl: cleanBase,
        deviceId: deviceId,
        role: '${dev['role'] ?? 'viewer'}',
        seedBase64Url: kp.seedBase64Url,
        publicKeyBase64Url: kp.publicKeyBase64Url,
        fingerprint: kp.fingerprint,
        pairedAtIso: DateTime.now().toUtc().toIso8601String(),
        pinnedCertSha256: pinnedCertSha256,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Pings `/api/health` on [node] to check connectivity.
  Future<bool> checkHealth(QudsControlNode node) async {
    final client = _buildClient(pinnedCertSha256: node.pinnedCertSha256);
    try {
      final req = await client
          .getUrl(node.resolve('/api/health'))
          .timeout(const Duration(seconds: 4));
      final res = await req.close().timeout(const Duration(seconds: 4));
      await res.drain<void>();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, Object?>> _signedJsonRequest(
    QudsControlNode node,
    String method,
    String pathAndQuery, {
    Object? jsonBody,
  }) async {
    final bodyBytes =
        jsonBody != null ? utf8.encode(jsonEncode(jsonBody)) : const <int>[];
    final headers = signDeviceRequestHeaders(
      deviceId: node.deviceId,
      seed: node.seedBytes,
      method: method,
      pathAndQuery: pathAndQuery,
      bodyBytes: bodyBytes,
    );

    final client = _buildClient(pinnedCertSha256: node.pinnedCertSha256);
    try {
      final req = await client
          .openUrl(method, node.resolve(pathAndQuery))
          .timeout(timeout);
      headers.forEach((k, v) => req.headers.set(k, v));
      if (jsonBody != null) {
        req.headers.contentType = ContentType.json;
        req.add(bodyBytes);
      }
      final res = await req.close().timeout(timeout);
      final text = await utf8.decoder.bind(res).join().timeout(timeout);
      final data = _decodeMap(text);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw QudsPanelApiException(
          res.statusCode,
          '${data['error'] ?? 'Request failed'}',
        );
      }
      return data;
    } finally {
      client.close(force: true);
    }
  }

  Future<QudsNodeOverview> fetchOverview(QudsControlNode node) async {
    final data = await _signedJsonRequest(node, 'GET', '/api/overview');
    return QudsNodeOverview.fromJson(data);
  }

  Future<({List<QudsManagedServer> servers, List<String> allowedRoots})>
      fetchServers(QudsControlNode node) async {
    final data = await _signedJsonRequest(node, 'GET', '/api/servers');
    final list = (data['servers'] as List?) ?? const [];
    final roots = (data['allowedRoots'] as List?) ?? const [];
    return (
      servers: [
        for (final item in list)
          if (item is Map)
            QudsManagedServer.fromJson(item.cast<String, Object?>()),
      ],
      allowedRoots: [for (final r in roots) '$r'],
    );
  }

  Future<void> startServer(
    QudsControlNode node, {
    required String rootDir,
    required int port,
    String host = '127.0.0.1',
    String mode = 'full',
    int workers = 1,
    bool production = true,
    int maxMemoryMb = 512,
  }) async {
    await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/start',
      jsonBody: {
        'rootDir': rootDir,
        'host': host,
        'port': port,
        'mode': mode,
        'workers': workers,
        'production': production,
        'maxMemoryMb': maxMemoryMb,
      },
    );
  }

  Future<void> stopServer(QudsControlNode node, String target) async {
    await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/stop',
      jsonBody: const {},
    );
  }

  Future<void> restartServer(QudsControlNode node, String target) async {
    await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/restart',
      jsonBody: const {},
    );
  }

  Future<String> bumpCache(
    QudsControlNode node,
    String target,
    String version,
  ) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/bump-cache',
      jsonBody: {'version': version},
    );
    return '${data['cacheVersion'] ?? version}';
  }

  Future<List<QudsEnvEntry>> fetchEnv(
    QudsControlNode node,
    String target,
  ) async {
    final data = await _signedJsonRequest(
      node,
      'GET',
      '/api/servers/${Uri.encodeComponent(target)}/env',
    );
    final entries = (data['entries'] as List?) ?? const [];
    return [
      for (final e in entries)
        if (e is Map) QudsEnvEntry.fromJson(e.cast<String, Object?>()),
    ];
  }

  Future<List<String>> updateEnv(
    QudsControlNode node,
    String target,
    Map<String, String> updates, {
    List<String> removeKeys = const [],
  }) async {
    final data = await _signedJsonRequest(
      node,
      'PUT',
      '/api/servers/${Uri.encodeComponent(target)}/env',
      jsonBody: {'updates': updates, 'removeKeys': removeKeys},
    );
    final changed = (data['changedKeys'] as List?) ?? const [];
    return [for (final k in changed) '$k'];
  }

  Future<QudsCreatedSiteResult> createSite(
    QudsControlNode node, {
    required String name,
    String? appName,
    String? parentRoot,
    String host = '127.0.0.1',
    int port = 8082,
    String mode = 'full',
    int workers = 1,
    bool production = true,
    int maxMemoryMb = 512,
    bool autoStart = true,
    bool overwrite = false,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/sites/create',
      jsonBody: {
        'name': name.trim(),
        if (appName != null && appName.trim().isNotEmpty)
          'appName': appName.trim(),
        if (parentRoot != null && parentRoot.trim().isNotEmpty)
          'parentRoot': parentRoot.trim(),
        'host': host,
        'port': port,
        'mode': mode,
        'workers': workers,
        'production': production,
        'maxMemoryMb': maxMemoryMb,
        'autoStart': autoStart,
        'overwrite': overwrite,
      },
    );
    return QudsCreatedSiteResult.fromJson(data);
  }

  String _signedQueryPath(
    String path,
    Map<String, String> queryParams,
  ) {
    final clean = {
      for (final e in queryParams.entries)
        if (e.value.isNotEmpty) e.key: e.value,
    };
    if (clean.isEmpty) return path;
    final uri = Uri(path: path, queryParameters: clean);
    return '${uri.path}?${uri.query}';
  }

  Future<QudsRemoteFileListing> listFiles(
    QudsControlNode node,
    String target, {
    String path = '',
  }) async {
    final pathAndQuery = _signedQueryPath(
      '/api/servers/${Uri.encodeComponent(target)}/files',
      {'path': path},
    );
    final data = await _signedJsonRequest(node, 'GET', pathAndQuery);
    return QudsRemoteFileListing.fromJson(data);
  }

  Future<QudsRemoteFileStat> statFile(
    QudsControlNode node,
    String target,
    String path,
  ) async {
    final pathAndQuery = _signedQueryPath(
      '/api/servers/${Uri.encodeComponent(target)}/files/stat',
      {'path': path},
    );
    final data = await _signedJsonRequest(node, 'GET', pathAndQuery);
    final statMap = (data['stat'] as Map?)?.cast<String, Object?>() ?? const {};
    return QudsRemoteFileStat.fromJson(statMap);
  }

  Future<QudsRemoteFileContent> readFile(
    QudsControlNode node,
    String target,
    String path, {
    bool binary = false,
  }) async {
    final pathAndQuery = _signedQueryPath(
      '/api/servers/${Uri.encodeComponent(target)}/files/read',
      {
        'path': path,
        if (binary) 'binary': 'true',
      },
    );
    final data = await _signedJsonRequest(node, 'GET', pathAndQuery);
    return QudsRemoteFileContent.fromJson(data);
  }

  Future<Map<String, Object?>> writeFile(
    QudsControlNode node,
    String target, {
    required String path,
    required String content,
    String encoding = 'utf8',
    String? expectedSha256,
    bool createOnly = false,
  }) async {
    return _signedJsonRequest(
      node,
      'PUT',
      '/api/servers/${Uri.encodeComponent(target)}/files/write',
      jsonBody: {
        'path': path,
        'content': content,
        'encoding': encoding,
        if (expectedSha256 != null && expectedSha256.isNotEmpty)
          'expectedSha256': expectedSha256,
        if (createOnly) 'createOnly': true,
      },
    );
  }

  Future<void> createDirectory(
    QudsControlNode node,
    String target,
    String path,
  ) async {
    await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/files/mkdir',
      jsonBody: {'path': path},
    );
  }

  Future<void> renameFile(
    QudsControlNode node,
    String target, {
    required String from,
    required String to,
  }) async {
    await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/files/rename',
      jsonBody: {'from': from, 'to': to},
    );
  }

  Future<void> deleteFile(
    QudsControlNode node,
    String target,
    String path, {
    bool recursive = false,
  }) async {
    final pathAndQuery = _signedQueryPath(
      '/api/servers/${Uri.encodeComponent(target)}/files',
      {
        'path': path,
        if (recursive) 'recursive': 'true',
      },
    );
    await _signedJsonRequest(node, 'DELETE', pathAndQuery);
  }

  /// Fetches live host hardware specifications & health status (`/api/host/specs`).
  Future<QudsHostSpecsInfo> fetchHostSpecs(
    QudsControlNode node, {
    bool refresh = false,
  }) async {
    final pathAndQuery =
        refresh ? '/api/host/specs?refresh=true' : '/api/host/specs';
    final data = await _signedJsonRequest(node, 'GET', pathAndQuery);
    final hostMap =
        (data['host'] as Map?)?.cast<String, Object?>() ?? const {};
    return QudsHostSpecsInfo.fromJson(hostMap);
  }

  /// Fetches the full SHA-256 sync manifest for a remote site.
  Future<QudsSyncManifest> fetchSyncManifest(
    QudsControlNode node,
    String target, {
    bool includeData = false,
  }) async {
    final pathAndQuery = _signedQueryPath(
      '/api/servers/${Uri.encodeComponent(target)}/sync/manifest',
      {if (includeData) 'includeData': 'true'},
    );
    final data = await _signedJsonRequest(node, 'GET', pathAndQuery);
    return QudsSyncManifest.fromJson(data);
  }

  /// Downloads a batch of files from the remote site.
  Future<List<Map<String, Object?>>> pullFilesBatch(
    QudsControlNode node,
    String target,
    List<String> paths, {
    bool includeData = false,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/sync/pull',
      jsonBody: {'paths': paths, 'includeData': includeData},
    );
    final list = (data['files'] as List?) ?? const [];
    return [
      for (final item in list)
        if (item is Map) item.cast<String, Object?>(),
    ];
  }

  /// Pushes a batch of local edits & deletes back to the remote site.
  Future<Map<String, Object?>> pushSyncBatch(
    QudsControlNode node,
    String target, {
    required List<Map<String, Object?>> upserts,
    List<String> deletes = const [],
    bool force = false,
    bool bumpCache = false,
    bool runStartup = false,
  }) async {
    return _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/sync/push',
      jsonBody: {
        'upserts': upserts,
        'deletes': deletes,
        'force': force,
        'bumpCache': bumpCache,
        'runStartup': runStartup,
      },
    );
  }

  /// Lists installed pub.dev packages, framework, plugins, and native libs.
  Future<QudsProjectPackagesSnapshot> fetchProjectPackages(
    QudsControlNode node,
    String target,
  ) async {
    final data = await _signedJsonRequest(
      node,
      'GET',
      '/api/servers/${Uri.encodeComponent(target)}/packages',
    );
    return QudsProjectPackagesSnapshot.fromJson(data);
  }

  /// Adds a pub.dev package to the remote project (`POST /packages/add`).
  Future<QudsProjectPackagesSnapshot> addProjectPackage(
    QudsControlNode node,
    String target, {
    required String name,
    String? version,
    bool runPubGet = true,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/packages/add',
      jsonBody: {
        'name': name.trim(),
        if (version != null && version.trim().isNotEmpty)
          'version': version.trim(),
        'runPubGet': runPubGet,
      },
    );
    return QudsProjectPackagesSnapshot.fromJson(data);
  }

  /// Updates a pub.dev package (or upgrades all when [name] is empty).
  Future<QudsProjectPackagesSnapshot> updateProjectPackage(
    QudsControlNode node,
    String target, {
    String name = '',
    String? version,
    bool runPubUpgrade = true,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/packages/update',
      jsonBody: {
        if (name.trim().isNotEmpty) 'name': name.trim(),
        if (version != null && version.trim().isNotEmpty)
          'version': version.trim(),
        'runPubUpgrade': runPubUpgrade,
      },
    );
    return QudsProjectPackagesSnapshot.fromJson(data);
  }

  /// Removes a pub.dev package from the remote project (`POST /packages/remove`).
  Future<QudsProjectPackagesSnapshot> removeProjectPackage(
    QudsControlNode node,
    String target, {
    required String name,
    bool runPubGet = true,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/packages/remove',
      jsonBody: {
        'name': name.trim(),
        'runPubGet': runPubGet,
      },
    );
    return QudsProjectPackagesSnapshot.fromJson(data);
  }

  /// Reads project startup configuration and last execution state.
  Future<QudsStartupInfo> fetchStartupStatus(
    QudsControlNode node,
    String target,
  ) async {
    final data = await _signedJsonRequest(
      node,
      'GET',
      '/api/servers/${Uri.encodeComponent(target)}/startup',
    );
    return QudsStartupInfo.fromJson(data);
  }

  /// Triggers the remote project's startup hook immediately.
  Future<QudsStartupInfo> runStartup(
    QudsControlNode node,
    String target, {
    bool force = true,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/servers/${Uri.encodeComponent(target)}/startup/run',
      jsonBody: {'force': force},
    );
    return QudsStartupInfo.fromJson(data);
  }

  /// Updates the remote project's startup configuration in `quds_web.yaml`.
  Future<QudsStartupInfo> updateStartupConfig(
    QudsControlNode node,
    String target, {
    required String mode,
    String? script,
    List<String> commands = const [],
    bool failFast = true,
    int timeoutSec = 120,
    bool resetState = false,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'PUT',
      '/api/servers/${Uri.encodeComponent(target)}/startup/config',
      jsonBody: {
        'mode': mode,
        if (script != null && script.trim().isNotEmpty)
          'script': script.trim(),
        'commands': commands,
        'failFast': failFast,
        'timeoutSec': timeoutSec,
        'resetState': resetState,
      },
    );
    return QudsStartupInfo.fromJson(data);
  }

  Future<Map<String, String>> fetchDeployTemplates(
    QudsControlNode node,
    String target,
  ) async {
    final data = await _signedJsonRequest(
      node,
      'GET',
      '/api/deploy/templates?target=${Uri.encodeQueryComponent(target)}',
    );
    return {
      'systemd': '${data['systemd'] ?? ''}',
      'caddy': '${data['caddy'] ?? ''}',
      'nginx': '${data['nginx'] ?? ''}',
    };
  }

  Future<List<Map<String, Object?>>> fetchAudit(
    QudsControlNode node, {
    int limit = 80,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'GET',
      '/api/audit?limit=$limit',
    );
    final entries = (data['entries'] as List?) ?? const [];
    return [
      for (final e in entries)
        if (e is Map) e.cast<String, Object?>(),
    ];
  }

  Future<
      ({
        String pairingCode,
        String role,
        DateTime expiresAt,
        String qrPayloadJson,
        String url,
      })> createPairingChallenge(
    QudsControlNode node, {
    required QudsPanelRole role,
    String? label,
  }) async {
    final data = await _signedJsonRequest(
      node,
      'POST',
      '/api/pairing/create',
      jsonBody: {
        'role': role.name,
        if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
      },
    );
    final code = '${data['pairingCode'] ?? ''}';
    final expiresAt = DateTime.tryParse('${data['expiresAtIso'] ?? ''}') ??
        DateTime.now().toUtc().add(const Duration(seconds: 90));
    final qrMap = (data['qrPayload'] is Map)
        ? (data['qrPayload'] as Map).cast<String, Object?>()
        : <String, Object?>{
            'v': 1,
            'type': 'quds-panel-pair',
            'url': node.baseUrl,
            'code': code,
            'role': role.name,
            if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
          };
    return (
      pairingCode: code,
      role: '${data['role'] ?? role.name}',
      expiresAt: expiresAt,
      qrPayloadJson: const JsonEncoder.withIndent('  ').convert(qrMap),
      url: '${qrMap['url'] ?? node.baseUrl}',
    );
  }

  Future<List<Map<String, Object?>>> fetchDevices(QudsControlNode node) async {
    final data = await _signedJsonRequest(node, 'GET', '/api/devices');
    final list = (data['devices'] as List?) ?? const [];
    return [
      for (final d in list)
        if (d is Map) d.cast<String, Object?>(),
    ];
  }

  Future<void> revokeDevice(QudsControlNode node, String deviceId) async {
    await _signedJsonRequest(
      node,
      'DELETE',
      '/api/devices/${Uri.encodeComponent(deviceId)}',
    );
  }

  /// Opens an Ed25519-signed Server-Sent Events stream for live node telemetry.
  Stream<QudsLiveTelemetryEvent> streamTelemetry(QudsControlNode node) {
    late final StreamController<QudsLiveTelemetryEvent> controller;
    HttpClient? client;
    var cancelled = false;

    controller = StreamController<QudsLiveTelemetryEvent>(
      onListen: () async {
        client = _buildClient(pinnedCertSha256: node.pinnedCertSha256);
        try {
          const path = '/api/events/stream';
          final headers = signDeviceRequestHeaders(
            deviceId: node.deviceId,
            seed: node.seedBytes,
            method: 'GET',
            pathAndQuery: path,
          );
          final req = await client!.getUrl(node.resolve(path)).timeout(timeout);
          headers.forEach((k, v) => req.headers.set(k, v));
          req.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
          final res = await req.close().timeout(timeout);
          if (res.statusCode != 200) {
            throw QudsPanelApiException(
                res.statusCode, 'SSE connection failed');
          }
          await for (final line
              in utf8.decoder.bind(res).transform(const LineSplitter())) {
            if (cancelled) break;
            if (!line.startsWith('data: ')) continue;
            final payload = _decodeMap(line.substring(6));
            final ovRaw =
                (payload['overview'] as Map?)?.cast<String, Object?>() ??
                    const {};
            final svRaw = (payload['servers'] as List?) ?? const [];
            final rootsRaw = (payload['allowedRoots'] as List?) ?? const [];
            controller.add(QudsLiveTelemetryEvent(
              overview: QudsNodeOverview.fromJson(ovRaw),
              servers: [
                for (final s in svRaw)
                  if (s is Map)
                    QudsManagedServer.fromJson(s.cast<String, Object?>()),
              ],
              allowedRoots: [for (final r in rootsRaw) '$r'],
            ));
          }
        } catch (err, st) {
          if (!cancelled && !controller.isClosed) {
            controller.addError(err, st);
          }
        } finally {
          client?.close(force: true);
          if (!controller.isClosed) {
            await controller.close();
          }
        }
      },
      onCancel: () {
        cancelled = true;
        client?.close(force: true);
      },
    );

    return controller.stream;
  }

  /// Opens an Ed25519-signed Server-Sent Events stream for live server logs.
  Stream<String> streamLogs(QudsControlNode node, String target) {
    late final StreamController<String> controller;
    HttpClient? client;
    var cancelled = false;

    controller = StreamController<String>(
      onListen: () async {
        client = _buildClient(pinnedCertSha256: node.pinnedCertSha256);
        try {
          final path =
              '/api/servers/${Uri.encodeComponent(target)}/logs/stream';
          final headers = signDeviceRequestHeaders(
            deviceId: node.deviceId,
            seed: node.seedBytes,
            method: 'GET',
            pathAndQuery: path,
          );
          final req = await client!.getUrl(node.resolve(path)).timeout(timeout);
          headers.forEach((k, v) => req.headers.set(k, v));
          req.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
          final res = await req.close().timeout(timeout);
          if (res.statusCode != 200) {
            throw QudsPanelApiException(res.statusCode, 'Log SSE failed');
          }
          await for (final line
              in utf8.decoder.bind(res).transform(const LineSplitter())) {
            if (cancelled) break;
            if (!line.startsWith('data: ')) continue;
            final payload = _decodeMap(line.substring(6));
            final logLine = payload['line']?.toString();
            if (logLine != null) controller.add(logLine);
          }
        } catch (err, st) {
          if (!cancelled && !controller.isClosed) {
            controller.addError(err, st);
          }
        } finally {
          client?.close(force: true);
          if (!controller.isClosed) {
            await controller.close();
          }
        }
      },
      onCancel: () {
        cancelled = true;
        client?.close(force: true);
      },
    );

    return controller.stream;
  }

  // ---------------------------------------------------------------------------
  // IIS-Equivalent AppHost, Application Pools & Edge Gateway API (`/api/host/*`)
  // ---------------------------------------------------------------------------

  Future<Map<String, Object?>> fetchHostGateway(QudsControlNode node) =>
      _signedJsonRequest(node, 'GET', '/api/host/gateway');

  Future<Map<String, Object?>> reloadHostGateway(QudsControlNode node) =>
      _signedJsonRequest(node, 'POST', '/api/host/gateway/reload');

  Future<Map<String, Object?>> fetchHostSites(QudsControlNode node) =>
      _signedJsonRequest(node, 'GET', '/api/host/sites');

  Future<Map<String, Object?>> upsertHostSite(
    QudsControlNode node,
    Map<String, Object?> siteJson,
  ) =>
      _signedJsonRequest(node, 'POST', '/api/host/sites', jsonBody: siteJson);

  Future<Map<String, Object?>> deleteHostSite(
    QudsControlNode node,
    String siteName,
  ) =>
      _signedJsonRequest(
        node,
        'DELETE',
        '/api/host/sites/${Uri.encodeComponent(siteName)}',
      );

  Future<Map<String, Object?>> hostSiteAction(
    QudsControlNode node,
    String siteName,
    String action,
  ) =>
      _signedJsonRequest(
        node,
        'POST',
        '/api/host/sites/${Uri.encodeComponent(siteName)}/$action',
      );

  Future<Map<String, Object?>> addHostSiteBinding(
    QudsControlNode node,
    String siteName,
    String spec,
  ) =>
      _signedJsonRequest(
        node,
        'POST',
        '/api/host/sites/${Uri.encodeComponent(siteName)}/bind',
        jsonBody: {'spec': spec},
      );

  Future<Map<String, Object?>> fetchHostPools(QudsControlNode node) =>
      _signedJsonRequest(node, 'GET', '/api/host/pools');

  Future<Map<String, Object?>> upsertHostPool(
    QudsControlNode node,
    Map<String, Object?> poolJson,
  ) =>
      _signedJsonRequest(node, 'POST', '/api/host/pools', jsonBody: poolJson);

  Future<Map<String, Object?>> recycleHostPool(
    QudsControlNode node,
    String poolName,
  ) =>
      _signedJsonRequest(
        node,
        'POST',
        '/api/host/pools/${Uri.encodeComponent(poolName)}/recycle',
      );

  Future<Map<String, Object?>> deleteHostPool(
    QudsControlNode node,
    String poolName,
  ) =>
      _signedJsonRequest(
        node,
        'DELETE',
        '/api/host/pools/${Uri.encodeComponent(poolName)}',
      );

  Future<Map<String, Object?>> exportHostService(
    QudsControlNode node, {
    required String target,
    int httpPort = 80,
  }) =>
      _signedJsonRequest(
        node,
        'GET',
        '/api/host/export-service?target=${Uri.encodeQueryComponent(target)}&httpPort=$httpPort',
      );

  Map<String, Object?> _decodeMap(String text) {
    if (text.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } catch (_) {}
    return {'raw': text};
  }
}
