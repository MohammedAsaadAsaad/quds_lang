/// Hardened Control Plane HTTP/HTTPS Server for `quds web panel` (`qweb panel`).
///
/// Serves both:
/// - The embedded strict-CSP bilingual (Arabic RTL / English LTR) web dashboard
/// - The unified Zero-Trust REST + SSE API used by both the web dashboard and
///   the Quds Control Flutter desktop/mobile app
///
/// Security guarantees:
/// - Loopback-only by default (`127.0.0.1`); refuses non-loopback binding unless
///   TLS cert/key or explicit `--behind-tls-proxy` is configured
/// - Optional IP / CIDR allowlist
/// - PBKDF2-HMAC-SHA256 passwords + RFC 6238 TOTP 2FA + exponential lockout
/// - `HttpOnly; SameSite=Strict` cookies + constant-time CSRF tokens for web
/// - RFC 8032 Ed25519 signed requests + timestamp + nonce anti-replay for devices
/// - RBAC (`viewer` / `operator` / `admin`) + append-only JSONL audit trail
/// - Canonical path traversal guard + write-only `.env` secret masking
/// - Complete isolation of internal loopback IPC `controlToken`s
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'edge_gateway.dart';
import 'host_catalog.dart';
import 'panel_crypto.dart';
import 'panel_file_service.dart';
import 'panel_host_info.dart';
import 'panel_store.dart';
import 'panel_ui.dart';
import 'project_scaffold.dart';
import 'server_manager.dart';
import 'service_exporter.dart';
import 'startup_runner.dart';
import 'web_config.dart';

/// Authenticated caller context resolved from either a web session cookie or an
/// Ed25519-signed paired device request.
class QudsPanelPrincipal {
  const QudsPanelPrincipal({
    required this.actor,
    required this.actorType,
    required this.role,
    required this.ip,
    this.session,
    this.device,
  });

  final String actor;
  final String actorType; // 'web' | 'device'
  final QudsPanelRole role;
  final String ip;
  final QudsPanelSession? session;
  final QudsPanelDevice? device;
}

/// Optional callback override for spawning a Quds Web server from the panel
/// (defaults to [QudsWebServerRegistry.spawnDetachedServer]).
typedef QudsPanelServerStarter = Future<QudsLiveServerStatus> Function({
  required String rootDir,
  required String host,
  required int port,
  required QudsWebMode mode,
  required int workers,
  required bool production,
  required bool sandbox,
  int? maxMemoryMb,
  int? maxConcurrentRequests,
});

/// Hardened control plane server for managing running Quds Web servers.
class QudsPanelServer {
  QudsPanelServer({
    required this.store,
    required this.registry,
    this.host = '127.0.0.1',
    this.port = 9090,
    this.tlsCertPath,
    this.tlsKeyPath,
    this.behindTlsProxy = false,
    List<String> allowedIps = const [],
    this.qudsCliEntrypoint,
    this.panelVersion = '0.1.0-alpha.8',
    this.serverStarter,
  }) : _ipAllowlist = QudsIpAllowlist(allowedIps);

  final QudsPanelStore store;
  final QudsWebServerRegistry registry;
  final String host;
  final int port;
  final String? tlsCertPath;
  final String? tlsKeyPath;
  final bool behindTlsProxy;
  final String? qudsCliEntrypoint;
  final String panelVersion;
  final QudsPanelServerStarter? serverStarter;

  final QudsIpAllowlist _ipAllowlist;
  final QudsHostSpecsCollector _hostSpecsCollector = QudsHostSpecsCollector();
  late final QudsHostCatalog _hostCatalog =
      QudsHostCatalog(registryDir: registry.registryDir);
  late final QudsGatewayClient _gatewayClient =
      QudsGatewayClient(registryDir: registry.registryDir);
  HttpServer? _server;
  Timer? _historyTimer;
  int _lastTotalRequests = 0;
  DateTime? _lastSampleTime;
  final List<Map<String, Object?>> _history = [];
  final Set<HttpResponse> _sseClients = {};

  static const String _sessionCookieName = 'quds_panel_sid';
  static const int _maxApiBodyBytes = 256 * 1024; // 256 KB cap
  static const int _maxFileUploadBodyBytes =
      8 * 1024 * 1024; // 8 MB JSON cap (~5 MB binary base64)

  bool get hasTls =>
      tlsCertPath != null &&
      tlsCertPath!.isNotEmpty &&
      tlsKeyPath != null &&
      tlsKeyPath!.isNotEmpty;

  bool get isSecureTransport => hasTls || behindTlsProxy;

  int get boundPort => _server?.port ?? port;

  Uri get uri {
    final scheme = hasTls ? 'https' : 'http';
    final displayHost = host == '0.0.0.0' ? '127.0.0.1' : host;
    return Uri.parse('$scheme://$displayHost:$boundPort');
  }

  static bool isLoopbackHost(String h) {
    final norm = h.trim().toLowerCase();
    return norm == '127.0.0.1' || norm == 'localhost' || norm == '::1';
  }

  /// Starts the control plane server with fail-closed network/TLS checks.
  Future<void> start() async {
    if (!isLoopbackHost(host) && !hasTls && !behindTlsProxy) {
      throw StateError(
        'Refusing to bind quds web panel to non-loopback host "$host" without TLS. '
        'Provide --tls-cert and --tls-key, pass --behind-tls-proxy (behind HTTPS Nginx/Caddy), '
        'or bind to 127.0.0.1.',
      );
    }

    // Seed allowed site roots with any already-registered Quds Web servers.
    for (final rec in registry.readRawRecords()) {
      if (rec.rootDir.isNotEmpty) {
        store.addAllowedSiteRoot(rec.rootDir);
      }
    }

    if (hasTls) {
      final ctx = SecurityContext()
        ..useCertificateChain(tlsCertPath!)
        ..usePrivateKey(tlsKeyPath!);
      _server = await HttpServer.bindSecure(host, port, ctx);
    } else {
      _server = await HttpServer.bind(host, port);
    }

    _server!.listen(_handleRequest);

    // Collect telemetry ring-buffer every 2s for overview charts.
    await _sampleTelemetry();
    _historyTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_sampleTelemetry()),
    );
  }

  Future<void> close({bool force = false}) async {
    _historyTimer?.cancel();
    _historyTimer = null;
    for (final client in _sseClients.toList()) {
      try {
        await client.close();
      } catch (_) {}
    }
    _sseClients.clear();
    await _server?.close(force: force);
    _server = null;
  }

  Future<Map<String, Object?>> _sampleTelemetry() async {
    final live = await registry.listLiveServers();
    var totalReq = 0;
    var totalHits = 0;
    var totalMisses = 0;
    var totalWorkers = 0;
    var totalActiveConn = 0;
    var totalRssMb = 0.0;
    var total429 = 0;
    var total503 = 0;
    var totalMem503 = 0;
    var totalGzip = 0;

    for (final s in live) {
      totalReq += s.totalRequests;
      totalHits += s.cacheHits;
      totalMisses += s.cacheMisses;
      totalWorkers += s.workers;
      totalActiveConn += s.activeConnections;
      totalRssMb += s.rssMb;
      total429 += s.rateLimited429;
      total503 += s.overloaded503;
      totalMem503 += s.memoryShed503;
      totalGzip += s.compressedResponses;
    }

    final now = DateTime.now().toUtc();
    var rps = 0.0;
    if (_lastSampleTime != null) {
      final dt = now.difference(_lastSampleTime!).inMilliseconds / 1000.0;
      if (dt > 0.1 && totalReq >= _lastTotalRequests) {
        rps = (totalReq - _lastTotalRequests) / dt;
      }
    }
    _lastTotalRequests = totalReq;
    _lastSampleTime = now;

    final cacheTotal = totalHits + totalMisses;
    final hitPct = cacheTotal > 0 ? (totalHits * 100.0 / cacheTotal) : 0.0;

    final point = <String, Object?>{
      'ts': now.toIso8601String(),
      'rssMb': double.parse(totalRssMb.toStringAsFixed(1)),
      'rps': double.parse(rps.toStringAsFixed(2)),
      'activeConnections': totalActiveConn,
    };
    _history.add(point);
    if (_history.length > 90) _history.removeAt(0);

    final diskProbe = store.allowedSiteRoots.isNotEmpty
        ? store.allowedSiteRoots.first
        : Directory.current.path;
    final hostSpecs =
        await _hostSpecsCollector.collect(diskProbePath: diskProbe);

    return {
      'summary': {
        'liveServers': live.length,
        'savedSites': store.listSavedSites().length,
        'totalWorkers': totalWorkers,
        'totalRequests': totalReq,
        'requestsPerSec': double.parse(rps.toStringAsFixed(2)),
        'totalRssMb': double.parse(totalRssMb.toStringAsFixed(1)),
        'activeConnections': totalActiveConn,
        'cacheHitRatePct': double.parse(hitPct.toStringAsFixed(1)),
        'compressedResponses': totalGzip,
        'rateLimited429': total429,
        'overloaded503': total503,
        'memoryShed503': totalMem503,
      },
      'host': hostSpecs.toJson(),
      'history': List<Map<String, Object?>>.from(_history),
    };
  }

  // -------------------------------------------------------------------------
  // HTTP Request Handling & Security Middleware
  // -------------------------------------------------------------------------

  String _clientIp(HttpRequest req) {
    if (behindTlsProxy) {
      final xff = req.headers.value('x-forwarded-for');
      if (xff != null && xff.trim().isNotEmpty) {
        return xff.split(',').first.trim();
      }
    }
    return req.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
  }

  void _applySecurityHeaders(HttpResponse res, {bool isApi = false}) {
    res.headers.set(
      'Content-Security-Policy',
      "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
          "img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; "
          "base-uri 'self'; form-action 'self'",
    );
    res.headers.set('X-Frame-Options', 'DENY');
    res.headers.set('X-Content-Type-Options', 'nosniff');
    res.headers.set('Referrer-Policy', 'no-referrer');
    res.headers.set(
      'Permissions-Policy',
      'camera=(), microphone=(), geolocation=()',
    );
    if (isSecureTransport) {
      res.headers.set(
        'Strict-Transport-Security',
        'max-age=31536000; includeSubDomains',
      );
    }
    if (isApi) {
      res.headers.set('Cache-Control', 'no-store');
      res.headers.set('Pragma', 'no-cache');
    }
  }

  Future<Uint8List?> _readBodyBounded(
    HttpRequest req, {
    int maxBytes = _maxApiBodyBytes,
  }) async {
    final builder = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in req) {
      total += chunk.length;
      if (total > maxBytes) {
        return null;
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<void> _sendJson(
    HttpResponse res,
    int statusCode,
    Map<String, Object?> body,
  ) async {
    _applySecurityHeaders(res, isApi: true);
    res.statusCode = statusCode;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final ip = _clientIp(req);
    final path = req.uri.path;
    final method = req.method.toUpperCase();

    try {
      // 1. IP Allowlist gate
      if (!_ipAllowlist.allows(ip)) {
        store.recordAudit(
          event: 'ip_blocked',
          actor: 'anonymous',
          actorType: 'anonymous',
          role: 'none',
          ip: ip,
          ok: false,
          target: path,
        );
        await _sendJson(req.response, 403, {'error': 'IP address not allowed'});
        return;
      }

      // 2. Static embedded dashboard assets (strict CSP, no secrets)
      if (method == 'GET' && (path == '/' || path == '/index.html')) {
        _applySecurityHeaders(req.response);
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.html;
        req.response.write(kQudsPanelIndexHtml);
        await req.response.close();
        return;
      }
      if (method == 'GET' && path == '/assets/style.css') {
        _applySecurityHeaders(req.response);
        req.response.statusCode = 200;
        req.response.headers.contentType =
            ContentType('text', 'css', charset: 'utf-8');
        req.response.write(kQudsPanelStyleCss);
        await req.response.close();
        return;
      }
      if (method == 'GET' && path == '/assets/app.js') {
        _applySecurityHeaders(req.response);
        req.response.statusCode = 200;
        req.response.headers.contentType =
            ContentType('application', 'javascript', charset: 'utf-8');
        req.response.write(kQudsPanelAppJs);
        await req.response.close();
        return;
      }

      // 3. Minimal public health endpoint (leaks zero sensitive telemetry)
      if (method == 'GET' && path == '/api/health') {
        await _sendJson(req.response, 200, {
          'ok': true,
          'service': 'quds-web-panel',
          'version': panelVersion,
          'tls': isSecureTransport,
        });
        return;
      }

      // 4. Read bounded request body for non-SSE routes
      final isSse = method == 'GET' &&
          (path == '/api/events/stream' ||
              RegExp(r'^/api/servers/[^/]+/logs/stream$').hasMatch(path));
      final isFileWrite = (method == 'PUT' &&
              RegExp(r'^/api/servers/[^/]+/files/write$').hasMatch(path)) ||
          (method == 'POST' &&
              RegExp(r'^/api/servers/[^/]+/sync/push$').hasMatch(path));
      final bodyCap = isFileWrite ? _maxFileUploadBodyBytes : _maxApiBodyBytes;
      Uint8List bodyBytes = Uint8List(0);
      if (!isSse && method != 'GET' && method != 'HEAD') {
        final read = await _readBodyBounded(req, maxBytes: bodyCap);
        if (read == null) {
          final capLabel = isFileWrite ? '8 MB' : '256 KB';
          await _sendJson(
            req.response,
            413,
            {'error': 'Request body exceeds $capLabel limit'},
          );
          return;
        }
        bodyBytes = read;
      }

      // 5. Public authentication & one-time pairing claim endpoints
      if (method == 'POST' && path == '/api/auth/login') {
        await _handleLogin(req, ip, bodyBytes);
        return;
      }
      if (method == 'POST' && path == '/api/pairing/claim') {
        await _handlePairingClaim(req, ip, bodyBytes);
        return;
      }

      // 6. Dual Zero-Trust Authentication (Ed25519 Signed Device OR Web Cookie+CSRF)
      final authResult = _authenticate(req, ip, bodyBytes);
      if (authResult.principal == null) {
        await _sendJson(
          req.response,
          authResult.statusCode,
          {'error': authResult.error ?? 'Unauthorized'},
        );
        return;
      }
      final principal = authResult.principal!;

      // 7. Authenticated routes
      if (method == 'GET' && path == '/api/auth/me') {
        final user = principal.session != null
            ? store.getUser(principal.session!.username)
            : null;
        await _sendJson(req.response, 200, {
          'ok': true,
          'actorType': principal.actorType,
          'user': user != null
              ? user.toPublicJson()
              : {
                  'username': principal.actor,
                  'role': principal.role.name,
                  'totpEnabled': false,
                },
          if (principal.session != null)
            'csrfToken': principal.session!.csrfToken,
        });
        return;
      }

      if (method == 'POST' && path == '/api/auth/logout') {
        if (principal.session != null) {
          store.revokeSession(principal.session!.id);
          _clearSessionCookie(req.response);
          store.recordAudit(
            event: 'logout',
            actor: principal.actor,
            actorType: principal.actorType,
            role: principal.role.name,
            ip: ip,
            ok: true,
          );
        }
        await _sendJson(req.response, 200, {'ok': true});
        return;
      }

      if (method == 'POST' && path == '/api/auth/revoke-all') {
        if (!_requireRole(
            principal, QudsPanelRole.admin, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        final count = store.revokeAllSessions();
        _clearSessionCookie(req.response);
        store.recordAudit(
          event: 'panic_revoke_sessions',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: true,
          detail: 'revoked=$count',
        );
        await _sendJson(
            req.response, 200, {'ok': true, 'revokedSessions': count});
        return;
      }

      if (method == 'POST' && path == '/api/auth/password') {
        await _handleChangePassword(req, principal, bodyBytes);
        return;
      }

      if (method == 'POST' && path == '/api/auth/totp/setup') {
        if (principal.session == null) {
          await _sendJson(
              req.response, 400, {'error': 'TOTP applies to web users only'});
          return;
        }
        final secret = store.beginTotpSetup(principal.session!.username);
        final uriStr = totpProvisioningUri(
          username: principal.session!.username,
          secretBase32: secret,
        );
        await _sendJson(req.response, 200, {
          'ok': true,
          'secret': secret,
          'provisioningUri': uriStr,
        });
        return;
      }

      if (method == 'POST' && path == '/api/auth/totp/enable') {
        if (principal.session == null) {
          await _sendJson(
              req.response, 400, {'error': 'TOTP applies to web users only'});
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final code = '${body['code'] ?? ''}'.trim();
        final ok = store.confirmTotpSetup(principal.session!.username, code);
        store.recordAudit(
          event: 'totp_enable',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: ok,
        );
        if (!ok) {
          await _sendJson(
              req.response, 400, {'error': 'Invalid 2FA verification code'});
          return;
        }
        await _sendJson(req.response, 200, {'ok': true, 'totpEnabled': true});
        return;
      }

      if (method == 'POST' && path == '/api/auth/totp/disable') {
        if (principal.session == null) {
          await _sendJson(
              req.response, 400, {'error': 'TOTP applies to web users only'});
          return;
        }
        store.disableTotp(principal.session!.username);
        store.recordAudit(
          event: 'totp_disable',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: true,
        );
        await _sendJson(req.response, 200, {'ok': true, 'totpEnabled': false});
        return;
      }

      // Overview, Host Hardware Specs & SSE live telemetry
      if (method == 'GET' && path == '/api/overview') {
        final overview = await _sampleTelemetry();
        await _sendJson(req.response, 200, {'ok': true, ...overview});
        return;
      }

      if (method == 'GET' && path == '/api/host/specs') {
        final refresh = req.uri.queryParameters['refresh'] == 'true' ||
            req.uri.queryParameters['refresh'] == '1';
        final diskProbe = store.allowedSiteRoots.isNotEmpty
            ? store.allowedSiteRoots.first
            : Directory.current.path;
        final specs = await _hostSpecsCollector.collect(
          diskProbePath: diskProbe,
          forceRefresh: refresh,
        );
        await _sendJson(req.response, 200, {
          'ok': true,
          'host': specs.toJson(),
        });
        return;
      }

      if (path.startsWith('/api/host/')) {
        final handled = await _handleHostAppHostRoutes(
          req,
          principal,
          method,
          path,
          ip,
          bodyBytes,
        );
        if (handled) return;
      }

      if (method == 'GET' && path == '/api/events/stream') {
        await _handleTelemetrySse(req);
        return;
      }

      // Servers list & management
      if (method == 'GET' && path == '/api/servers') {
        final servers = await _collectMergedServers();
        await _sendJson(req.response, 200, {
          'ok': true,
          'servers': servers,
          'allowedRoots': store.allowedSiteRoots,
        });
        return;
      }

      if (method == 'POST' && path == '/api/servers/start') {
        if (!_requireRole(
            principal, QudsPanelRole.operator, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        await _handleStartServer(req, principal, bodyBytes);
        return;
      }

      if (method == 'POST' && path == '/api/sites/create') {
        if (!_requireRole(
            principal, QudsPanelRole.operator, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        await _handleCreateSite(req, principal, bodyBytes);
        return;
      }

      final serverMatch =
          RegExp(r'^/api/servers/([^/]+)(?:/(.+))?$').firstMatch(path);
      if (serverMatch != null) {
        final target = Uri.decodeComponent(serverMatch.group(1)!);
        final sub = serverMatch.group(2) ?? '';
        await _handleServerSubroute(
            req, principal, method, target, sub, bodyBytes);
        return;
      }

      // Deploy templates (systemd, Caddy, Nginx)
      if (method == 'GET' && path == '/api/deploy/templates') {
        final target = req.uri.queryParameters['target'] ?? '';
        await _handleDeployTemplates(req, target);
        return;
      }

      // Devices & QR Pairing
      if (method == 'GET' && path == '/api/devices') {
        await _sendJson(req.response, 200, {
          'ok': true,
          'devices': [for (final d in store.listDevices()) d.toJson()],
        });
        return;
      }

      if (method == 'POST' && path == '/api/pairing/create') {
        if (!_requireRole(
            principal, QudsPanelRole.admin, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final role = QudsPanelRole.tryParse(body['role']?.toString()) ??
            QudsPanelRole.admin;
        final label = body['label']?.toString();
        final challenge = store.createPairingChallenge(
          role: role,
          createdBy: principal.actor,
          label: label,
        );
        store.recordAudit(
          event: 'pairing_created',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: true,
          detail: 'role=${role.name}',
        );
        final hostHeader = req.headers.value('host');
        final panelUrl = hostHeader != null && hostHeader.isNotEmpty
            ? '${isSecureTransport ? 'https' : 'http'}://$hostHeader'
            : uri.toString();
        await _sendJson(req.response, 200, {
          'ok': true,
          'pairingCode': challenge.code,
          'role': challenge.role.name,
          'expiresAtIso': challenge.expiresAt.toIso8601String(),
          'qrPayload': {
            'v': 1,
            'type': 'quds-panel-pair',
            'url': panelUrl,
            'code': challenge.code,
            'role': challenge.role.name,
            if (challenge.label != null) 'label': challenge.label,
          },
        });
        return;
      }

      final devDel = RegExp(r'^/api/devices/([^/]+)$').firstMatch(path);
      if (method == 'DELETE' && devDel != null) {
        if (!_requireRole(
            principal, QudsPanelRole.admin, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        final devId = Uri.decodeComponent(devDel.group(1)!);
        final ok = store.revokeDevice(devId);
        store.recordAudit(
          event: 'device_revoked',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: ok,
          target: devId,
        );
        await _sendJson(req.response, ok ? 200 : 404, {
          'ok': ok,
          if (!ok) 'error': 'Device not found',
        });
        return;
      }

      // Users RBAC management (Admin only)
      if (path == '/api/users' && method == 'GET') {
        if (!_requireRole(
            principal, QudsPanelRole.admin, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        await _sendJson(req.response, 200, {
          'ok': true,
          'users': [for (final u in store.listUsers()) u.toPublicJson()],
        });
        return;
      }

      if (path == '/api/users' && method == 'POST') {
        if (!_requireRole(
            principal, QudsPanelRole.admin, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final username = '${body['username'] ?? ''}'.trim();
        final password = '${body['password'] ?? ''}';
        final role = QudsPanelRole.tryParse(body['role']?.toString());
        if (role == null) {
          await _sendJson(req.response, 400, {'error': 'Invalid role'});
          return;
        }
        try {
          final created = store.createUser(
            username: username,
            password: password,
            role: role,
          );
          store.recordAudit(
            event: 'user_created',
            actor: principal.actor,
            actorType: principal.actorType,
            role: principal.role.name,
            ip: ip,
            ok: true,
            target: created.username,
            detail: 'role=${created.role.name}',
          );
          await _sendJson(req.response, 201, {
            'ok': true,
            'user': created.toPublicJson(),
          });
        } on ArgumentError catch (e) {
          await _sendJson(req.response, 400, {'error': e.message.toString()});
        } on StateError catch (e) {
          await _sendJson(req.response, 409, {'error': e.message});
        }
        return;
      }

      final userDel = RegExp(r'^/api/users/([^/]+)$').firstMatch(path);
      if (method == 'DELETE' && userDel != null) {
        if (!_requireRole(
            principal, QudsPanelRole.admin, req.response, ip, path)) {
          await req.response.close();
          return;
        }
        final targetUser = Uri.decodeComponent(userDel.group(1)!);
        try {
          final ok =
              store.deleteUser(targetUser, actorUsername: principal.actor);
          store.recordAudit(
            event: 'user_deleted',
            actor: principal.actor,
            actorType: principal.actorType,
            role: principal.role.name,
            ip: ip,
            ok: ok,
            target: targetUser,
          );
          await _sendJson(req.response, ok ? 200 : 404, {
            'ok': ok,
            if (!ok) 'error': 'User not found',
          });
        } on StateError catch (e) {
          await _sendJson(req.response, 400, {'error': e.message});
        }
        return;
      }

      // Audit log
      if (method == 'GET' && path == '/api/audit') {
        final limit =
            int.tryParse(req.uri.queryParameters['limit'] ?? '100') ?? 100;
        await _sendJson(req.response, 200, {
          'ok': true,
          'entries': store.readRecentAudit(limit: limit),
        });
        return;
      }

      await _sendJson(req.response, 404, {'error': 'Not found'});
    } catch (error) {
      try {
        await _sendJson(req.response, 500, {
          'error': 'Internal server error',
          'detail': error.toString(),
        });
      } catch (_) {}
    }
  }

  // -------------------------------------------------------------------------
  // Auth Helpers
  // -------------------------------------------------------------------------

  _AuthCheckResult _authenticate(
    HttpRequest req,
    String ip,
    Uint8List bodyBytes,
  ) {
    // Path 1: Paired Ed25519 Device Signed Request
    final deviceId = req.headers.value('x-quds-device-id');
    if (deviceId != null && deviceId.trim().isNotEmpty) {
      final tsStr = req.headers.value('x-quds-timestamp') ?? '';
      final nonce = req.headers.value('x-quds-nonce') ?? '';
      final sig = req.headers.value('x-quds-signature') ?? '';
      final ts = int.tryParse(tsStr);
      if (ts == null || nonce.isEmpty || sig.isEmpty) {
        return const _AuthCheckResult(
          statusCode: 401,
          error: 'Missing Ed25519 device signature headers',
        );
      }
      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      if ((nowSec - ts).abs() > 60) {
        return const _AuthCheckResult(
          statusCode: 401,
          error: 'Device request timestamp outside ±60s window',
        );
      }
      final device = store.getActiveDevice(deviceId.trim());
      if (device == null) {
        return const _AuthCheckResult(
          statusCode: 401,
          error: 'Unknown or revoked device',
        );
      }
      final pathAndQuery =
          req.uri.hasQuery ? '${req.uri.path}?${req.uri.query}' : req.uri.path;
      final validSig = verifyDeviceRequestSignature(
        publicKeyBase64Url: device.publicKeyBase64Url,
        method: req.method.toUpperCase(),
        pathAndQuery: pathAndQuery,
        timestampSeconds: ts,
        nonce: nonce,
        bodyBytes: bodyBytes,
        signatureBase64Url: sig,
      );
      if (!validSig) {
        store.recordAudit(
          event: 'device_sig_invalid',
          actor: device.name,
          actorType: 'device',
          role: device.role.name,
          ip: ip,
          ok: false,
          target: req.uri.path,
        );
        return const _AuthCheckResult(
          statusCode: 401,
          error: 'Invalid Ed25519 device signature',
        );
      }
      if (!store.consumeDeviceNonce(device.id, nonce)) {
        store.recordAudit(
          event: 'device_replay_blocked',
          actor: device.name,
          actorType: 'device',
          role: device.role.name,
          ip: ip,
          ok: false,
          target: req.uri.path,
        );
        return const _AuthCheckResult(
          statusCode: 401,
          error: 'Replayed device nonce rejected',
        );
      }
      store.touchDevice(device, ip);
      return _AuthCheckResult(
        principal: QudsPanelPrincipal(
          actor: device.name,
          actorType: 'device',
          role: device.role,
          ip: ip,
          device: device,
        ),
      );
    }

    // Path 2: Web Session Cookie (+ CSRF on mutating methods)
    String? sid;
    for (final c in req.cookies) {
      if (c.name == _sessionCookieName) {
        sid = c.value;
        break;
      }
    }
    final session = store.getValidSession(sid);
    if (session == null) {
      return const _AuthCheckResult(
          statusCode: 401, error: 'Not authenticated');
    }

    final m = req.method.toUpperCase();
    if (m != 'GET' && m != 'HEAD' && m != 'OPTIONS') {
      final suppliedCsrf = req.headers.value('x-quds-csrf') ?? '';
      if (!constantTimeStringEqual(suppliedCsrf, session.csrfToken)) {
        store.recordAudit(
          event: 'csrf_blocked',
          actor: session.username,
          actorType: 'web',
          role: session.role.name,
          ip: ip,
          ok: false,
          target: req.uri.path,
        );
        return const _AuthCheckResult(
          statusCode: 403,
          error: 'Invalid or missing CSRF token',
        );
      }
    }

    return _AuthCheckResult(
      principal: QudsPanelPrincipal(
        actor: session.username,
        actorType: 'web',
        role: session.role,
        ip: ip,
        session: session,
      ),
    );
  }

  bool _requireRole(
    QudsPanelPrincipal principal,
    QudsPanelRole requiredRole,
    HttpResponse res,
    String ip,
    String target,
  ) {
    if (principal.role.canAtLeast(requiredRole)) return true;
    store.recordAudit(
      event: 'rbac_denied',
      actor: principal.actor,
      actorType: principal.actorType,
      role: principal.role.name,
      ip: ip,
      ok: false,
      target: target,
      detail: 'required=${requiredRole.name}',
    );
    _applySecurityHeaders(res, isApi: true);
    res.statusCode = 403;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode({
      'error': 'Insufficient role (requires ${requiredRole.name})',
    }));
    return false;
  }

  void _setSessionCookie(HttpResponse res, String sessionId) {
    final parts = <String>[
      '$_sessionCookieName=$sessionId',
      'Path=/',
      'HttpOnly',
      'SameSite=Strict',
      if (isSecureTransport) 'Secure',
    ];
    res.headers.add(HttpHeaders.setCookieHeader, parts.join('; '));
  }

  void _clearSessionCookie(HttpResponse res) {
    final parts = <String>[
      '$_sessionCookieName=',
      'Path=/',
      'Max-Age=0',
      'HttpOnly',
      'SameSite=Strict',
      if (isSecureTransport) 'Secure',
    ];
    res.headers.add(HttpHeaders.setCookieHeader, parts.join('; '));
  }

  Future<void> _handleLogin(
    HttpRequest req,
    String ip,
    Uint8List bodyBytes,
  ) async {
    final body = _decodeJsonMap(bodyBytes);
    final username = '${body['username'] ?? ''}'.trim().toLowerCase();
    final password = '${body['password'] ?? ''}';
    final totpCode = '${body['totpCode'] ?? ''}'.trim();

    final ipLock = store.getLockoutRemaining('ip:$ip');
    final userLock = store.getLockoutRemaining('user:$ip:$username');
    final lock = ipLock ?? userLock;
    if (lock != null) {
      store.recordAudit(
        event: 'login_locked',
        actor: username.isEmpty ? 'anonymous' : username,
        actorType: 'web',
        role: 'none',
        ip: ip,
        ok: false,
        detail: 'retryAfterSec=${lock.inSeconds}',
      );
      req.response.headers.set('Retry-After', '${lock.inSeconds + 1}');
      await _sendJson(req.response, 429, {
        'error': 'Too many failed attempts. Retry in ${lock.inSeconds + 1}s.',
      });
      return;
    }

    final user = store.getUser(username);
    final validPass = user != null &&
        !user.disabled &&
        verifyPanelPassword(password, user.passwordHash);
    if (!validPass) {
      store.recordAuthFailure('ip:$ip');
      if (username.isNotEmpty) store.recordAuthFailure('user:$ip:$username');
      store.recordAudit(
        event: 'login_failed',
        actor: username.isEmpty ? 'anonymous' : username,
        actorType: 'web',
        role: 'none',
        ip: ip,
        ok: false,
      );
      await _sendJson(
        req.response,
        401,
        {'error': 'Invalid username or password'},
      );
      return;
    }

    if (user.totpEnabled && user.totpSecret != null) {
      if (totpCode.isEmpty) {
        await _sendJson(req.response, 200, {
          'ok': true,
          'requiresTotp': true,
        });
        return;
      }
      final step = verifyTotp(
        user.totpSecret!,
        totpCode,
        lastAcceptedStep: user.lastTotpStep,
      );
      if (step == null) {
        store.recordAuthFailure('ip:$ip');
        store.recordAuthFailure('user:$ip:$username');
        store.recordAudit(
          event: 'login_totp_failed',
          actor: user.username,
          actorType: 'web',
          role: user.role.name,
          ip: ip,
          ok: false,
        );
        await _sendJson(req.response, 401, {'error': 'Invalid 2FA code'});
        return;
      }
      store.markTotpStepUsed(user, step);
    }

    store.recordAuthSuccess('ip:$ip');
    store.recordAuthSuccess('user:$ip:$username');
    final session = store.createSession(
      user: user,
      ip: ip,
      userAgent: req.headers.value(HttpHeaders.userAgentHeader) ?? '',
    );
    _setSessionCookie(req.response, session.id);
    store.recordAudit(
      event: 'login_success',
      actor: user.username,
      actorType: 'web',
      role: user.role.name,
      ip: ip,
      ok: true,
    );
    await _sendJson(req.response, 200, {
      'ok': true,
      'user': user.toPublicJson(),
      'csrfToken': session.csrfToken,
    });
  }

  Future<void> _handleChangePassword(
    HttpRequest req,
    QudsPanelPrincipal principal,
    Uint8List bodyBytes,
  ) async {
    if (principal.session == null) {
      await _sendJson(
        req.response,
        400,
        {'error': 'Password change requires a web user session'},
      );
      return;
    }
    final body = _decodeJsonMap(bodyBytes);
    final current = '${body['currentPassword'] ?? ''}';
    final next = '${body['newPassword'] ?? ''}';
    final user = store.getUser(principal.session!.username);
    if (user == null || !verifyPanelPassword(current, user.passwordHash)) {
      await _sendJson(
          req.response, 401, {'error': 'Current password is incorrect'});
      return;
    }
    try {
      store.updatePassword(user.username, next);
      store.recordAudit(
        event: 'password_changed',
        actor: user.username,
        actorType: 'web',
        role: user.role.name,
        ip: principal.ip,
        ok: true,
      );
      await _sendJson(req.response, 200, {'ok': true});
    } on ArgumentError catch (e) {
      await _sendJson(req.response, 400, {'error': e.message.toString()});
    }
  }

  Future<void> _handlePairingClaim(
    HttpRequest req,
    String ip,
    Uint8List bodyBytes,
  ) async {
    final lock = store.getLockoutRemaining('pair:$ip');
    if (lock != null) {
      req.response.headers.set('Retry-After', '${lock.inSeconds + 1}');
      await _sendJson(req.response, 429, {
        'error': 'Too many pairing attempts. Retry in ${lock.inSeconds + 1}s.',
      });
      return;
    }

    final body = _decodeJsonMap(bodyBytes);
    final code = '${body['code'] ?? ''}'.trim();
    final deviceName = '${body['deviceName'] ?? 'Quds Control'}';
    final pubKey = '${body['publicKeyBase64Url'] ?? ''}'.trim();

    final device = store.claimPairing(
      code: code,
      deviceName: deviceName,
      publicKeyBase64Url: pubKey,
      ip: ip,
    );
    if (device == null) {
      store.recordAuthFailure('pair:$ip');
      store.recordAudit(
        event: 'pairing_claim_failed',
        actor: 'anonymous',
        actorType: 'anonymous',
        role: 'none',
        ip: ip,
        ok: false,
      );
      await _sendJson(
        req.response,
        401,
        {'error': 'Invalid, expired, or already-used pairing code'},
      );
      return;
    }
    store.recordAuthSuccess('pair:$ip');
    store.recordAudit(
      event: 'device_paired',
      actor: device.name,
      actorType: 'device',
      role: device.role.name,
      ip: ip,
      ok: true,
      target: device.id,
      detail: 'fp=${device.fingerprint}',
    );
    await _sendJson(req.response, 200, {
      'ok': true,
      'device': device.toJson(),
    });
  }

  // -------------------------------------------------------------------------
  // Server Management, Live .env, Logs, and SSE Streams
  // -------------------------------------------------------------------------

  Future<List<Map<String, Object?>>> _collectMergedServers() async {
    final live = await registry.listLiveServers();
    final livePorts = <int>{};
    final out = <Map<String, Object?>>[];

    for (final s in live) {
      livePorts.add(s.record.port);
      store.addAllowedSiteRoot(s.record.rootDir);
      out.add(_publicLiveServerJson(s));
    }

    for (final saved in store.listSavedSites()) {
      if (livePorts.contains(saved.port)) continue;
      out.add({
        'running': false,
        'id': saved.id,
        'name': saved.name,
        'pid': 0,
        'host': saved.host,
        'port': saved.port,
        'uri': 'http://${saved.host}:${saved.port}',
        'rootDir': saved.rootDir,
        'mode': saved.mode,
        'workers': saved.workers,
        'production': saved.production,
        'sandbox': saved.sandbox,
      });
    }
    return out;
  }

  /// Strips internal loopback IPC fields (`controlPort`, `controlToken`).
  Map<String, Object?> _publicLiveServerJson(QudsLiveServerStatus s) => {
        'running': true,
        'pid': s.record.pid,
        'host': s.record.host,
        'port': s.record.port,
        'uri': s.record.uri,
        'rootDir': s.record.rootDir,
        'mode': s.record.mode,
        'startedAtIso': s.record.startedAtIso,
        'hasLogFile': s.record.logFile != null && s.record.logFile!.isNotEmpty,
        'cacheVersion': s.cacheVersion,
        'uptimeSeconds': s.uptimeSeconds,
        'totalRequests': s.totalRequests,
        'cacheHits': s.cacheHits,
        'cacheMisses': s.cacheMisses,
        'recompiles': s.recompiles,
        'notModified304': s.notModified304,
        'workers': s.workers,
        'activeConnections': s.activeConnections,
        'rateLimited429': s.rateLimited429,
        'compressedResponses': s.compressedResponses,
        'tls': s.tls,
        'rssMb': s.rssMb,
        'maxMemoryMb': s.maxMemoryMb,
        'maxConcurrentRequests': s.maxConcurrentRequests,
        'overloaded503': s.overloaded503,
        'memoryShed503': s.memoryShed503,
      };

  Future<QudsLiveServerStatus?> _findLiveTarget(String target) async {
    final numeric = int.tryParse(target);
    if (numeric == null) return null;
    for (final s in await registry.listLiveServers()) {
      if (s.record.port == numeric || s.record.pid == numeric) {
        return s;
      }
    }
    return null;
  }

  Future<String?> _resolveSiteDirForTarget(String target) async {
    final live = await _findLiveTarget(target);
    if (live != null) {
      store.addAllowedSiteRoot(live.record.rootDir);
      return store.resolveAllowedSiteDir(live.record.rootDir);
    }
    for (final saved in store.listSavedSites()) {
      if (saved.id == target || '${saved.port}' == target) {
        return store.resolveAllowedSiteDir(saved.rootDir);
      }
    }
    return null;
  }

  Future<void> _handleStartServer(
    HttpRequest req,
    QudsPanelPrincipal principal,
    Uint8List bodyBytes,
  ) async {
    final body = _decodeJsonMap(bodyBytes);
    final rawDir = '${body['rootDir'] ?? ''}'.trim();
    final safeDir = store.resolveAllowedSiteDir(rawDir);
    if (safeDir == null) {
      store.recordAudit(
        event: 'site_path_blocked',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: false,
        target: rawDir,
      );
      await _sendJson(req.response, 403, {
        'error': 'Directory is outside allowed site roots or does not exist',
      });
      return;
    }

    final hostVal = '${body['host'] ?? '127.0.0.1'}'.trim();
    final portVal = (body['port'] as num?)?.toInt() ?? 8080;
    if (portVal < 1 || portVal > 65535) {
      await _sendJson(req.response, 400, {'error': 'Invalid port'});
      return;
    }
    final modeStr = '${body['mode'] ?? 'full'}'.trim().toLowerCase();
    final mode = modeStr == 'api' || modeStr == 'apionly'
        ? QudsWebMode.apiOnly
        : QudsWebMode.full;
    final workers = ((body['workers'] as num?)?.toInt() ?? 1).clamp(1, 64);
    final production = body['production'] == true;
    final sandbox = body['sandbox'] == true;
    final maxMem = (body['maxMemoryMb'] as num?)?.toInt();
    final maxConc = (body['maxConcurrentRequests'] as num?)?.toInt();

    final status = await _spawnSite(
      rootDir: safeDir,
      host: hostVal,
      port: portVal,
      mode: mode,
      workers: workers,
      production: production,
      sandbox: sandbox,
      maxMemoryMb: maxMem,
      maxConcurrentRequests: maxConc,
    );

    store.upsertSiteProfile(
      QudsPanelSiteProfile(
        id: 'site_${status.record.port}',
        name: Directory(safeDir)
                .uri
                .pathSegments
                .where((s) => s.isNotEmpty)
                .lastOrNull ??
            'site',
        rootDir: safeDir,
        host: status.record.host,
        port: status.record.port,
        mode: status.record.mode,
        workers: status.workers,
        production: production,
        sandbox: sandbox,
        maxMemoryMb: maxMem,
        maxConcurrentRequests: maxConc,
      ),
    );
    store.recordAudit(
      event: 'server_started',
      actor: principal.actor,
      actorType: principal.actorType,
      role: principal.role.name,
      ip: principal.ip,
      ok: true,
      target: '${status.record.host}:${status.record.port}',
      detail: 'pid=${status.record.pid}',
    );
    await _sendJson(req.response, 200, {
      'ok': true,
      'server': _publicLiveServerJson(status),
    });
  }

  Future<QudsLiveServerStatus> _spawnSite({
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
    if (serverStarter != null) {
      return serverStarter!(
        rootDir: rootDir,
        host: host,
        port: port,
        mode: mode,
        workers: workers,
        production: production,
        sandbox: sandbox,
        maxMemoryMb: maxMemoryMb,
        maxConcurrentRequests: maxConcurrentRequests,
      );
    }
    final entry = qudsCliEntrypoint ?? Platform.script.toFilePath();
    return registry.spawnDetachedServer(
      projectDir: rootDir,
      qudsCliEntrypoint: entry,
      host: host,
      port: port,
      mode: mode,
      workers: workers,
      production: production,
      sandbox: sandbox,
      maxMemoryMb: maxMemoryMb,
      maxConcurrentRequests: maxConcurrentRequests,
    );
  }

  Future<void> _handleServerSubroute(
    HttpRequest req,
    QudsPanelPrincipal principal,
    String method,
    String target,
    String sub,
    Uint8List bodyBytes,
  ) async {
    if (method == 'POST' && sub == 'stop') {
      if (!_requireRole(principal, QudsPanelRole.operator, req.response,
          principal.ip, req.uri.path)) {
        await req.response.close();
        return;
      }
      final numeric = int.tryParse(target);
      if (numeric == null) {
        await _sendJson(req.response, 400, {'error': 'Invalid port or PID'});
        return;
      }
      // Save site profile before stopping so operator can restart it from UI.
      final before = await _findLiveTarget(target);
      if (before != null) {
        store.upsertSiteProfile(
          QudsPanelSiteProfile(
            id: 'site_${before.record.port}',
            name: Directory(before.record.rootDir)
                    .uri
                    .pathSegments
                    .where((s) => s.isNotEmpty)
                    .lastOrNull ??
                'site',
            rootDir: before.record.rootDir,
            host: before.record.host,
            port: before.record.port,
            mode: before.record.mode,
            workers: before.workers,
            maxMemoryMb: before.maxMemoryMb,
            maxConcurrentRequests: before.maxConcurrentRequests,
          ),
        );
      }
      final stopped = await registry.stopByTarget(numeric);
      store.recordAudit(
        event: 'server_stopped',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: stopped != null,
        target: target,
      );
      if (stopped == null) {
        await _sendJson(
            req.response, 404, {'error': 'Running server not found'});
        return;
      }
      await _sendJson(
          req.response, 200, {'ok': true, 'stoppedPort': stopped.port});
      return;
    }

    if (method == 'POST' && sub == 'restart') {
      if (!_requireRole(principal, QudsPanelRole.operator, req.response,
          principal.ip, req.uri.path)) {
        await req.response.close();
        return;
      }
      final live = await _findLiveTarget(target);
      if (live == null) {
        await _sendJson(
            req.response, 404, {'error': 'Running server not found'});
        return;
      }
      final safeDir = store.resolveAllowedSiteDir(live.record.rootDir);
      if (safeDir == null) {
        await _sendJson(
            req.response, 403, {'error': 'Site root not permitted'});
        return;
      }
      await registry.stopByTarget(live.record.port);
      await QudsWebServerRegistry.waitForPortRelease(
          live.record.host, live.record.port);
      final restarted = await _spawnSite(
        rootDir: safeDir,
        host: live.record.host,
        port: live.record.port,
        mode: live.record.mode == 'apiOnly'
            ? QudsWebMode.apiOnly
            : QudsWebMode.full,
        workers: live.workers,
        production: false,
        sandbox: false,
        maxMemoryMb: live.maxMemoryMb,
        maxConcurrentRequests: live.maxConcurrentRequests,
      );
      store.recordAudit(
        event: 'server_restarted',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: true,
        target: '${restarted.record.port}',
        detail: 'newPid=${restarted.record.pid}',
      );
      await _sendJson(req.response, 200, {
        'ok': true,
        'server': _publicLiveServerJson(restarted),
      });
      return;
    }

    if (method == 'POST' && sub == 'bump-cache') {
      if (!_requireRole(principal, QudsPanelRole.operator, req.response,
          principal.ip, req.uri.path)) {
        await req.response.close();
        return;
      }
      final numeric = int.tryParse(target);
      final body = _decodeJsonMap(bodyBytes);
      final ver = '${body['version'] ?? ''}'.trim();
      if (numeric == null || ver.isEmpty || ver.length > 64) {
        await _sendJson(
            req.response, 400, {'error': 'Invalid target or cache version'});
        return;
      }
      final next = await registry.bumpCacheVersionByTarget(numeric, ver);
      store.recordAudit(
        event: 'cache_bumped',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: next != null,
        target: target,
        detail: 'version=$ver',
      );
      if (next == null) {
        await _sendJson(
            req.response, 404, {'error': 'Running server not found'});
        return;
      }
      await _sendJson(req.response, 200, {'ok': true, 'cacheVersion': next});
      return;
    }

    if (method == 'GET' && sub == 'logs') {
      final live = await _findLiveTarget(target);
      if (live == null || live.record.logFile == null) {
        await _sendJson(
            req.response, 200, {'ok': true, 'lines': const <String>[]});
        return;
      }
      final limit =
          (int.tryParse(req.uri.queryParameters['limit'] ?? '150') ?? 150)
              .clamp(1, 1000);
      final f = File(live.record.logFile!);
      if (!f.existsSync()) {
        await _sendJson(
            req.response, 200, {'ok': true, 'lines': const <String>[]});
        return;
      }
      final all = f.readAsLinesSync();
      final tail = all.length > limit ? all.sublist(all.length - limit) : all;
      await _sendJson(req.response, 200, {'ok': true, 'lines': tail});
      return;
    }

    if (method == 'GET' && sub == 'logs/stream') {
      await _handleLogStreamSse(req, target);
      return;
    }

    if (sub == 'env' && method == 'GET') {
      if (!_requireRole(principal, QudsPanelRole.admin, req.response,
          principal.ip, req.uri.path)) {
        await req.response.close();
        return;
      }
      final siteDir = await _resolveSiteDirForTarget(target);
      if (siteDir == null) {
        await _sendJson(req.response, 404,
            {'error': 'Site directory not found or not allowed'});
        return;
      }
      await _sendJson(req.response, 200, {
        'ok': true,
        'siteDir': siteDir,
        'entries': store.readMaskedEnvEntries(siteDir),
      });
      return;
    }

    if (sub == 'env' && method == 'PUT') {
      if (!_requireRole(principal, QudsPanelRole.admin, req.response,
          principal.ip, req.uri.path)) {
        await req.response.close();
        return;
      }
      final siteDir = await _resolveSiteDirForTarget(target);
      if (siteDir == null) {
        await _sendJson(req.response, 404,
            {'error': 'Site directory not found or not allowed'});
        return;
      }
      final body = _decodeJsonMap(bodyBytes);
      final rawUpdates = body['updates'];
      final rawRemove = body['removeKeys'];
      if (rawUpdates is! Map) {
        await _sendJson(req.response, 400, {'error': 'Missing updates map'});
        return;
      }
      final updates = <String, String>{
        for (final e in rawUpdates.entries) '${e.key}': '${e.value ?? ''}',
      };
      final removeKeys = rawRemove is List
          ? {for (final k in rawRemove) '$k'}
          : const <String>{};
      try {
        final changed =
            store.writeSafeEnvEntries(siteDir, updates, removeKeys: removeKeys);
        store.recordAudit(
          event: 'env_updated',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: true,
          target: target,
          detail: 'keys=${changed.join(",")}',
        );
        await _sendJson(req.response, 200, {
          'ok': true,
          'changedKeys': changed,
        });
      } on ArgumentError catch (e) {
        await _sendJson(req.response, 400, {'error': e.message.toString()});
      }
      return;
    }

    if (sub == 'files' || sub.startsWith('files/')) {
      await _handleServerFilesSubroute(
          req, principal, method, target, sub, bodyBytes);
      return;
    }

    if (sub == 'sync' || sub.startsWith('sync/')) {
      await _handleServerSyncSubroute(
          req, principal, method, target, sub, bodyBytes);
      return;
    }

    if (sub == 'packages' || sub.startsWith('packages/')) {
      await _handleServerPackagesSubroute(
          req, principal, method, target, sub, bodyBytes);
      return;
    }

    if (sub == 'startup' || sub.startsWith('startup/')) {
      await _handleServerStartupSubroute(
          req, principal, method, target, sub, bodyBytes);
      return;
    }

    await _sendJson(req.response, 404, {'error': 'Unknown server subroute'});
  }

  Future<void> _handleCreateSite(
    HttpRequest req,
    QudsPanelPrincipal principal,
    Uint8List bodyBytes,
  ) async {
    final body = _decodeJsonMap(bodyBytes);
    final rawName = '${body['name'] ?? ''}'.trim();
    if (!QudsPanelFileService.isValidSiteFolderName(rawName)) {
      store.recordAudit(
        event: 'site_path_blocked',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: false,
        target: rawName,
        detail: 'invalid_site_name',
      );
      await _sendJson(req.response, 400, {
        'error':
            'Invalid site folder name. Use letters, digits, ".", "_", or "-" only.',
      });
      return;
    }

    final rawParent = '${body['parentRoot'] ?? ''}'.trim();
    final parentCandidate = rawParent.isNotEmpty
        ? rawParent
        : (store.allowedSiteRoots.isNotEmpty
            ? store.allowedSiteRoots.first
            : '');
    final safeParent = store.resolveAllowedSiteDir(parentCandidate);
    if (safeParent == null) {
      store.recordAudit(
        event: 'site_path_blocked',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: false,
        target: parentCandidate,
        detail: 'parent_outside_allowed_roots',
      );
      await _sendJson(req.response, 403, {
        'error': 'Parent directory is outside allowed site roots or missing',
      });
      return;
    }

    final hostVal = '${body['host'] ?? '127.0.0.1'}'.trim();
    final portVal = (body['port'] as num?)?.toInt() ?? 8080;
    if (portVal < 1 || portVal > 65535) {
      await _sendJson(req.response, 400, {'error': 'Invalid port'});
      return;
    }
    final modeStr = '${body['mode'] ?? 'full'}'.trim().toLowerCase();
    final mode = modeStr == 'api' || modeStr == 'apionly'
        ? QudsWebMode.apiOnly
        : QudsWebMode.full;
    final appName = body['appName']?.toString();
    final overwrite = body['overwrite'] == true;
    final autoStart = body['autoStart'] == true;
    final production = body['production'] == true;
    final workers = ((body['workers'] as num?)?.toInt() ?? 1).clamp(1, 64);
    final maxMem = (body['maxMemoryMb'] as num?)?.toInt() ?? 512;

    if (overwrite &&
        !_requireRole(principal, QudsPanelRole.admin, req.response,
            principal.ip, req.uri.path)) {
      await req.response.close();
      return;
    }

    final targetPath = '$safeParent${Platform.pathSeparator}$rawName';
    if (FileSystemEntity.typeSync(targetPath, followLinks: false) ==
        FileSystemEntityType.link) {
      store.recordAudit(
        event: 'file_symlink_blocked',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: false,
        target: targetPath,
      );
      await _sendJson(
          req.response, 403, {'error': 'Target path is a symbolic link'});
      return;
    }

    final List<String> createdFiles;
    try {
      createdFiles = scaffoldQudsWebProject(
        targetPath,
        mode: mode,
        appName: appName,
        host: hostVal,
        port: portVal,
        overwrite: overwrite,
      );
    } on StateError catch (e) {
      await _sendJson(req.response, 409, {'error': e.message});
      return;
    } on ArgumentError catch (e) {
      await _sendJson(req.response, 400, {'error': e.message.toString()});
      return;
    }

    final resolvedSiteDir =
        store.resolveAllowedSiteDir(targetPath) ?? targetPath;
    final siteId =
        'site_${rawName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '_')}_$portVal';
    final profile = QudsPanelSiteProfile(
      id: siteId,
      name: (appName != null && appName.trim().isNotEmpty)
          ? appName.trim()
          : rawName,
      rootDir: resolvedSiteDir,
      host: hostVal,
      port: portVal,
      mode: mode == QudsWebMode.apiOnly ? 'apiOnly' : 'full',
      workers: workers,
      production: production,
      maxMemoryMb: maxMem,
    );
    store.upsertSiteProfile(profile);

    Map<String, Object?>? startedServer;
    if (autoStart) {
      final status = await _spawnSite(
        rootDir: resolvedSiteDir,
        host: hostVal,
        port: portVal,
        mode: mode,
        workers: workers,
        production: production,
        sandbox: false,
        maxMemoryMb: maxMem,
      );
      startedServer = _publicLiveServerJson(status);
    }

    store.recordAudit(
      event: 'site_created',
      actor: principal.actor,
      actorType: principal.actorType,
      role: principal.role.name,
      ip: principal.ip,
      ok: true,
      target: resolvedSiteDir,
      detail: 'mode=${mode.name},port=$portVal,autoStart=$autoStart',
    );

    await _sendJson(req.response, 201, {
      'ok': true,
      'site': profile.toJson(),
      'rootDir': resolvedSiteDir,
      'createdFiles': createdFiles,
      if (startedServer != null) 'server': startedServer,
    });
  }

  Future<void> _handleServerFilesSubroute(
    HttpRequest req,
    QudsPanelPrincipal principal,
    String method,
    String target,
    String sub,
    Uint8List bodyBytes,
  ) async {
    final siteDir = await _resolveSiteDirForTarget(target);
    if (siteDir == null) {
      await _sendJson(req.response, 404,
          {'error': 'Site directory not found or not allowed'});
      return;
    }

    try {
      // GET /api/servers/:target/files?path=<rel>  (viewer+)
      if (method == 'GET' && sub == 'files') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final listing =
            QudsPanelFileService.listDirectory(siteDir, relativePath: rel);
        await _sendJson(req.response, 200, {
          'ok': true,
          'siteDir': siteDir,
          ...listing,
        });
        return;
      }

      // GET /api/servers/:target/files/stat?path=<rel>  (viewer+)
      if (method == 'GET' && sub == 'files/stat') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final meta = QudsPanelFileService.statPath(siteDir, rel);
        await _sendJson(req.response, 200, {'ok': true, 'stat': meta});
        return;
      }

      // GET /api/servers/:target/files/read?path=<rel>[&binary=true]  (viewer+)
      if (method == 'GET' && sub == 'files/read') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final allowBinary =
            req.uri.queryParameters['binary']?.toLowerCase() == 'true';
        final data = QudsPanelFileService.readFile(
          siteDir,
          rel,
          allowBinary: allowBinary,
        );
        await _sendJson(req.response, 200, {'ok': true, ...data});
        return;
      }

      // PUT /api/servers/:target/files/write  (operator+)
      if (method == 'PUT' && sub == 'files/write') {
        if (!_requireRole(principal, QudsPanelRole.operator, req.response,
            principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final rel = '${body['path'] ?? ''}';
        final rawContent = body['content'];
        if (rawContent is! String) {
          await _sendJson(
              req.response, 400, {'error': 'Missing string content field'});
          return;
        }
        final encoding = '${body['encoding'] ?? 'utf8'}';
        final expectedSha256 = body['expectedSha256']?.toString();
        final createOnly = body['createOnly'] == true;
        final result = QudsPanelFileService.writeFile(
          siteDir,
          rel,
          content: rawContent,
          encoding: encoding,
          expectedSha256: expectedSha256,
          createOnly: createOnly,
        );
        store.recordAudit(
          event: 'file_written',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: true,
          target: '$target:${result['path']}',
          detail:
              'bytes=${result['sizeBytes']},sha256=${'${result['sha256']}'.substring(0, 12)}',
        );
        await _sendJson(req.response, 200, {'ok': true, ...result});
        return;
      }

      // POST /api/servers/:target/files/mkdir  (operator+)
      if (method == 'POST' && sub == 'files/mkdir') {
        if (!_requireRole(principal, QudsPanelRole.operator, req.response,
            principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final rel = '${body['path'] ?? ''}';
        final result = QudsPanelFileService.createDirectory(siteDir, rel);
        store.recordAudit(
          event: 'dir_created',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: true,
          target: '$target:${result['path']}',
        );
        await _sendJson(req.response, 201, {'ok': true, ...result});
        return;
      }

      // POST /api/servers/:target/files/rename  (operator+)
      if (method == 'POST' && sub == 'files/rename') {
        if (!_requireRole(principal, QudsPanelRole.operator, req.response,
            principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final from = '${body['from'] ?? ''}';
        final to = '${body['to'] ?? ''}';
        final result = QudsPanelFileService.renamePath(
          siteDir,
          fromRelativePath: from,
          toRelativePath: to,
        );
        store.recordAudit(
          event: 'file_renamed',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: true,
          target: '$target:${result['from']}',
          detail: 'to=${result['to']}',
        );
        await _sendJson(req.response, 200, {'ok': true, ...result});
        return;
      }

      // DELETE /api/servers/:target/files?path=<rel>[&recursive=true]
      if (method == 'DELETE' && sub == 'files') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final recursive =
            req.uri.queryParameters['recursive']?.toLowerCase() == 'true';
        final normRel = rel.trim().replaceAll('\\', '/').toLowerCase();
        final needsAdmin = recursive ||
            normRel == 'quds_web.yaml' ||
            normRel == '/quds_web.yaml';
        final minRole =
            needsAdmin ? QudsPanelRole.admin : QudsPanelRole.operator;
        if (!_requireRole(
            principal, minRole, req.response, principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final result = QudsPanelFileService.deletePath(
          siteDir,
          rel,
          recursive: recursive,
        );
        store.recordAudit(
          event: 'file_deleted',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: true,
          target: '$target:${result['path']}',
          detail: 'type=${result['type']},recursive=$recursive',
        );
        await _sendJson(req.response, 200, {'ok': true, ...result});
        return;
      }

      await _sendJson(req.response, 404, {'error': 'Unknown files subroute'});
    } on QudsPanelFileException catch (e) {
      if (e.auditEvent != null) {
        store.recordAudit(
          event: e.auditEvent!,
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: false,
          target: '$target:${req.uri.queryParameters['path'] ?? sub}',
          detail: e.message,
        );
      }
      await _sendJson(req.response, e.statusCode, {'error': e.message});
    }
  }

  Future<void> _handleServerSyncSubroute(
    HttpRequest req,
    QudsPanelPrincipal principal,
    String method,
    String target,
    String sub,
    Uint8List bodyBytes,
  ) async {
    final siteDir = await _resolveSiteDirForTarget(target);
    if (siteDir == null) {
      await _sendJson(req.response, 404,
          {'error': 'Site directory not found or not allowed'});
      return;
    }

    try {
      // GET /api/servers/:target/sync/manifest?includeData=false  (viewer+)
      if (method == 'GET' && sub == 'sync/manifest') {
        final includeData = req.uri.queryParameters['includeData'] == 'true' ||
            req.uri.queryParameters['includeData'] == '1';
        final manifest = QudsPanelFileService.buildSyncManifest(
          siteDir,
          includeDataFiles: includeData,
        );
        await _sendJson(req.response, 200, {
          'ok': true,
          'rootDir': siteDir,
          ...manifest,
        });
        return;
      }

      // POST /api/servers/:target/sync/pull  (viewer+)
      if (method == 'POST' && sub == 'sync/pull') {
        final body = _decodeJsonMap(bodyBytes);
        final rawPaths = (body['paths'] as List?) ?? const [];
        final includeData = body['includeData'] == true;
        final paths = [for (final p in rawPaths) '$p'];
        final batch = QudsPanelFileService.readFilesBatch(
          siteDir,
          paths,
          includeDataFiles: includeData,
        );
        store.recordAudit(
          event: 'sync_pulled',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: true,
          target: target,
          detail: 'files=${(batch['files'] as List).length}',
        );
        await _sendJson(req.response, 200, {'ok': true, ...batch});
        return;
      }

      // POST /api/servers/:target/sync/push  (operator+)
      if (method == 'POST' && sub == 'sync/push') {
        if (!_requireRole(principal, QudsPanelRole.operator, req.response,
            principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final rawUpserts = (body['upserts'] as List?) ?? const [];
        final rawDeletes = (body['deletes'] as List?) ?? const [];
        final force = body['force'] == true;
        final bumpCache = body['bumpCache'] == true;
        final runStartup = body['runStartup'] == true;

        final upserts = [
          for (final u in rawUpserts)
            if (u is Map) u.cast<String, Object?>(),
        ];
        final deletes = [for (final d in rawDeletes) '$d'];

        final result = QudsPanelFileService.applySyncBatch(
          siteDir,
          upserts: upserts,
          deletes: deletes,
          force: force,
          allowConfigDelete: principal.role.canAtLeast(QudsPanelRole.admin),
        );

        if (result['conflict'] == true) {
          await _sendJson(req.response, 409, {
            'ok': false,
            'error': 'One or more files changed on the server since pull',
            ...result,
          });
          return;
        }

        String? newCacheVersion;
        if (bumpCache) {
          final live = await _findLiveTarget(target);
          if (live != null) {
            final stamp = 'v${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
            await registry.bumpCacheVersionByTarget(live.record.pid, stamp);
            newCacheVersion = stamp;
          }
        }

        Map<String, Object?>? startupResult;
        if (runStartup) {
          final res = await QudsWebStartupRunner.runIfNeeded(
            siteDir,
            force: true,
            trigger: 'sync_push',
          );
          startupResult = res.toJson();
        }

        store.recordAudit(
          event: 'sync_pushed',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: true,
          target: target,
          detail:
              'upserts=${upserts.length},deletes=${deletes.length},force=$force',
        );

        await _sendJson(req.response, 200, {
          ...result,
          if (newCacheVersion != null) 'cacheVersion': newCacheVersion,
          if (startupResult != null) 'startup': startupResult,
        });
        return;
      }

      await _sendJson(req.response, 404, {'error': 'Unknown sync subroute'});
    } on QudsPanelFileException catch (e) {
      if (e.auditEvent != null) {
        store.recordAudit(
          event: e.auditEvent!,
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: false,
          target: '$target:$sub',
          detail: e.message,
        );
      }
      await _sendJson(req.response, e.statusCode, {'error': e.message});
    }
  }

  Future<void> _handleServerPackagesSubroute(
    HttpRequest req,
    QudsPanelPrincipal principal,
    String method,
    String target,
    String sub,
    Uint8List bodyBytes,
  ) async {
    final siteDir = await _resolveSiteDirForTarget(target);
    if (siteDir == null) {
      await _sendJson(req.response, 404,
          {'error': 'Site directory not found or not allowed'});
      return;
    }

    try {
      // GET /api/servers/:target/packages  (viewer+)
      if (method == 'GET' && sub == 'packages') {
        final info = QudsPanelFileService.listProjectPackages(siteDir);
        await _sendJson(req.response, 200, {'ok': true, ...info});
        return;
      }

      // POST /api/servers/:target/packages/add  (admin)
      if (method == 'POST' && sub == 'packages/add') {
        if (!_requireRole(principal, QudsPanelRole.admin, req.response,
            principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final name = '${body['name'] ?? ''}'.trim();
        final version = body['version']?.toString().trim();
        final runPubGet = body['runPubGet'] != false;

        final added = QudsPanelFileService.addOrUpdatePubPackage(
          siteDir,
          name: name,
          version: version,
        );

        String pubOutput = '';
        var pubOk = true;
        if (runPubGet) {
          final pubRes = await _runDartPub(siteDir, ['pub', 'get']);
          pubOk = pubRes.$1;
          pubOutput = pubRes.$2;
        }

        store.recordAudit(
          event: 'package_added',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: pubOk,
          target: '$target:$name',
          detail: 'version=${added['constraint']},pubGet=$runPubGet',
        );

        final latest = QudsPanelFileService.listProjectPackages(siteDir);
        await _sendJson(req.response, 200, {
          'ok': true,
          'package': added,
          'pubOk': pubOk,
          'pubOutput': pubOutput,
          ...latest,
        });
        return;
      }

      // POST /api/servers/:target/packages/update  (admin)
      if (method == 'POST' && sub == 'packages/update') {
        if (!_requireRole(principal, QudsPanelRole.admin, req.response,
            principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final name = '${body['name'] ?? ''}'.trim();
        final version = body['version']?.toString().trim();
        final runPubUpgrade = body['runPubUpgrade'] != false;

        Map<String, Object?>? updated;
        if (name.isNotEmpty && version != null && version.isNotEmpty) {
          updated = QudsPanelFileService.addOrUpdatePubPackage(
            siteDir,
            name: name,
            version: version,
          );
        }

        String pubOutput = '';
        var pubOk = true;
        if (runPubUpgrade) {
          final cmd =
              name.isNotEmpty ? ['pub', 'upgrade', name] : ['pub', 'upgrade'];
          final pubRes = await _runDartPub(siteDir, cmd);
          pubOk = pubRes.$1;
          pubOutput = pubRes.$2;
        }

        store.recordAudit(
          event: 'package_updated',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: pubOk,
          target: name.isEmpty ? target : '$target:$name',
          detail: 'version=${version ?? 'latest'},pubUpgrade=$runPubUpgrade',
        );

        final latest = QudsPanelFileService.listProjectPackages(siteDir);
        await _sendJson(req.response, 200, {
          'ok': true,
          if (updated != null) 'package': updated,
          'pubOk': pubOk,
          'pubOutput': pubOutput,
          ...latest,
        });
        return;
      }

      // POST /api/servers/:target/packages/remove  (admin)
      if (method == 'POST' && sub == 'packages/remove') {
        if (!_requireRole(principal, QudsPanelRole.admin, req.response,
            principal.ip, req.uri.path)) {
          await req.response.close();
          return;
        }
        final body = _decodeJsonMap(bodyBytes);
        final name = '${body['name'] ?? ''}'.trim();
        final runPubGet = body['runPubGet'] != false;

        final removed = QudsPanelFileService.removePubPackage(
          siteDir,
          name: name,
        );

        String pubOutput = '';
        var pubOk = true;
        if (runPubGet && removed['removed'] == true) {
          final pubRes = await _runDartPub(siteDir, ['pub', 'get']);
          pubOk = pubRes.$1;
          pubOutput = pubRes.$2;
        }

        store.recordAudit(
          event: 'package_removed',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: principal.ip,
          ok: pubOk,
          target: '$target:$name',
          detail: 'removed=${removed['removed']}',
        );

        final latest = QudsPanelFileService.listProjectPackages(siteDir);
        await _sendJson(req.response, 200, {
          'ok': true,
          'package': removed,
          'pubOk': pubOk,
          'pubOutput': pubOutput,
          ...latest,
        });
        return;
      }

      await _sendJson(
          req.response, 404, {'error': 'Unknown packages subroute'});
    } on QudsPanelFileException catch (e) {
      await _sendJson(req.response, e.statusCode, {'error': e.message});
    }
  }

  Future<(bool, String)> _runDartPub(String siteDir, List<String> args) async {
    try {
      final res = await Process.run(
        Platform.resolvedExecutable,
        args,
        workingDirectory: siteDir,
      ).timeout(const Duration(seconds: 60));
      final out = '${res.stdout}\n${res.stderr}'.trim();
      return (res.exitCode == 0, out);
    } catch (e) {
      return (false, e.toString());
    }
  }

  Future<void> _handleServerStartupSubroute(
    HttpRequest req,
    QudsPanelPrincipal principal,
    String method,
    String target,
    String sub,
    Uint8List bodyBytes,
  ) async {
    final siteDir = await _resolveSiteDirForTarget(target);
    if (siteDir == null) {
      await _sendJson(req.response, 404,
          {'error': 'Site directory not found or not allowed'});
      return;
    }

    // GET /api/servers/:target/startup  (viewer+)
    if (method == 'GET' && sub == 'startup') {
      final status = QudsWebStartupRunner.readStatus(siteDir);
      await _sendJson(req.response, 200, {'ok': true, ...status});
      return;
    }

    // POST /api/servers/:target/startup/run  (operator+)
    if (method == 'POST' && sub == 'startup/run') {
      if (!_requireRole(principal, QudsPanelRole.operator, req.response,
          principal.ip, req.uri.path)) {
        await req.response.close();
        return;
      }
      final body = _decodeJsonMap(bodyBytes);
      final force = body['force'] != false;
      final res = await QudsWebStartupRunner.runIfNeeded(
        siteDir,
        force: force,
        trigger: 'panel_api',
      );
      store.recordAudit(
        event: 'startup_triggered',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: res.ok,
        target: target,
        detail:
            'executed=${res.executed},durationMs=${res.durationMs},force=$force',
      );
      await _sendJson(req.response, res.ok ? 200 : 500, res.toJson());
      return;
    }

    // PUT /api/servers/:target/startup/config  (admin)
    if (method == 'PUT' && sub == 'startup/config') {
      if (!_requireRole(principal, QudsPanelRole.admin, req.response,
          principal.ip, req.uri.path)) {
        await req.response.close();
        return;
      }
      final body = _decodeJsonMap(bodyBytes);
      final mode = QudsWebStartupConfig.parseMode(body['mode']);
      final script = body['script']?.toString();
      final rawCmds = (body['commands'] as List?) ?? const [];
      final commands = [for (final c in rawCmds) '$c'];
      final failFast = body['failFast'] != false;
      final timeoutSec = (body['timeoutSec'] as num?)?.toInt() ?? 120;
      final resetState = body['resetState'] == true;

      final cfg = QudsWebStartupRunner.updateConfigInYaml(
        siteDir,
        mode: mode,
        script: script,
        commands: commands,
        failFast: failFast,
        timeoutSec: timeoutSec,
        resetRunState: resetState,
      );
      store.recordAudit(
        event: 'startup_config_updated',
        actor: principal.actor,
        actorType: principal.actorType,
        role: principal.role.name,
        ip: principal.ip,
        ok: true,
        target: target,
        detail: 'mode=${cfg.modeWireName},reset=$resetState',
      );
      final status = QudsWebStartupRunner.readStatus(siteDir);
      await _sendJson(req.response, 200, {'ok': true, ...status});
      return;
    }

    await _sendJson(req.response, 404, {'error': 'Unknown startup subroute'});
  }

  Future<void> _handleDeployTemplates(HttpRequest req, String target) async {
    final live = await _findLiveTarget(target);
    final portNum = live?.record.port ?? (int.tryParse(target) ?? 8080);
    final rootDir = live?.record.rootDir ?? '/var/www/quds_site';
    final serviceName = 'quds-site-$portNum';

    final systemd = '''[Unit]
Description=Quds Web Server ($serviceName)
After=network.target

[Service]
Type=simple
User=quds
Group=quds
WorkingDirectory=$rootDir
ExecStart=/usr/local/bin/qweb serve $rootDir --host 127.0.0.1 --port $portNum --prod --trust-proxy
Restart=on-failure
RestartSec=3
NoNewPrivileges=true
ProtectSystem=strict
ReadWritePaths=$rootDir

[Install]
WantedBy=multi-user.target
''';

    final caddy = '''example.com {
  encode zstd gzip
  reverse_proxy 127.0.0.1:$portNum
}
''';

    final nginx = '''server {
  listen 443 ssl http2;
  server_name example.com;

  location / {
    proxy_pass http://127.0.0.1:$portNum;
    proxy_http_version 1.1;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto \$scheme;
    proxy_set_header Upgrade \$http_upgrade;
    proxy_set_header Connection "upgrade";
  }
}
''';

    await _sendJson(req.response, 200, {
      'ok': true,
      'systemd': systemd,
      'caddy': caddy,
      'nginx': nginx,
    });
  }

  Future<void> _handleTelemetrySse(HttpRequest req) async {
    final res = req.response;
    _applySecurityHeaders(res, isApi: true);
    res.bufferOutput = false;
    res.statusCode = 200;
    res.headers
        .set(HttpHeaders.contentTypeHeader, 'text/event-stream; charset=utf-8');
    res.headers.set(HttpHeaders.connectionHeader, 'keep-alive');
    res.headers.set('X-Accel-Buffering', 'no');
    _sseClients.add(res);

    var closed = false;
    Future<void> pushSnapshot() async {
      if (closed) return;
      try {
        final overview = await _sampleTelemetry();
        final servers = await _collectMergedServers();
        final payload = jsonEncode({
          'overview': overview,
          'servers': servers,
          'allowedRoots': store.allowedSiteRoots,
        });
        res.write('data: $payload\n\n');
        await res.flush();
      } catch (_) {
        closed = true;
      }
    }

    await pushSnapshot();
    final timer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(pushSnapshot());
    });

    try {
      await res.done;
    } catch (_) {
      // Client disconnected
    } finally {
      closed = true;
      timer.cancel();
      _sseClients.remove(res);
    }
  }

  Future<void> _handleLogStreamSse(HttpRequest req, String target) async {
    final res = req.response;
    _applySecurityHeaders(res, isApi: true);
    res.bufferOutput = false;
    res.statusCode = 200;
    res.headers
        .set(HttpHeaders.contentTypeHeader, 'text/event-stream; charset=utf-8');
    res.headers.set(HttpHeaders.connectionHeader, 'keep-alive');
    res.headers.set('X-Accel-Buffering', 'no');
    _sseClients.add(res);

    final live = await _findLiveTarget(target);
    final logPath = live?.record.logFile;
    var closed = false;
    var offset = 0;

    Future<void> sendLine(String line) async {
      if (closed) return;
      try {
        res.write('data: ${jsonEncode({'line': line})}\n\n');
        await res.flush();
      } catch (_) {
        closed = true;
      }
    }

    if (logPath == null || !File(logPath).existsSync()) {
      await sendLine('[quds-panel] No log file available for target $target.');
    } else {
      final f = File(logPath);
      final initial = f.readAsLinesSync();
      offset = f.lengthSync();
      final tail =
          initial.length > 80 ? initial.sublist(initial.length - 80) : initial;
      for (final line in tail) {
        await sendLine(line);
      }
    }

    final timer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (closed || logPath == null) return;
      final f = File(logPath);
      if (!f.existsSync()) return;
      final len = f.lengthSync();
      if (len < offset) offset = 0; // Log truncated/rotated
      if (len > offset) {
        final raf = f.openSync();
        try {
          raf.setPositionSync(offset);
          final bytes = raf.readSync(len - offset);
          offset = len;
          final chunk = utf8.decode(bytes, allowMalformed: true);
          for (final line in const LineSplitter().convert(chunk)) {
            await sendLine(line);
          }
        } finally {
          raf.closeSync();
        }
      }
    });

    try {
      await res.done;
    } catch (_) {
      // Client disconnected
    } finally {
      closed = true;
      timer.cancel();
      _sseClients.remove(res);
    }
  }

  Future<bool> _handleHostAppHostRoutes(
    HttpRequest req,
    QudsPanelPrincipal principal,
    String method,
    String path,
    String ip,
    Uint8List bodyBytes,
  ) async {
    try {
      // Gateway status & reload
      if (method == 'GET' && path == '/api/host/gateway') {
        final live = await _gatewayClient.status();
        await _sendJson(req.response, 200, {
          'ok': true,
          'gateway': live ?? {'running': false},
          'catalog': _hostCatalog.toSnapshotJson(),
        });
        return true;
      }

      if (method == 'POST' && path == '/api/host/gateway/reload') {
        if (!_requireRole(
            principal, QudsPanelRole.operator, req.response, ip, path)) {
          await req.response.close();
          return true;
        }
        final res = await _gatewayClient.reload();
        store.recordAudit(
          event: 'host_gateway_reload',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: res != null,
        );
        await _sendJson(req.response, res == null ? 503 : 200, {
          'ok': res != null,
          if (res != null)
            'gateway': res
          else
            'error': 'Gateway is not running.',
        });
        return true;
      }

      // Service & XML web.config export preview
      if (method == 'GET' && path == '/api/host/export-service') {
        final target =
            (req.uri.queryParameters['target'] ?? 'systemd').toLowerCase();
        final httpPort =
            int.tryParse(req.uri.queryParameters['httpPort'] ?? '') ?? 80;
        final QudsExportedServiceFile exported;
        if (target == 'web-config' ||
            target == 'web-config-process' ||
            target == 'web-config-proxy') {
          exported = QudsServiceExporter.generateWebConfig(
            siteDir:
                req.uri.queryParameters['siteDir'] ?? Directory.current.path,
            mode: target == 'web-config-proxy'
                ? QudsWebConfigMode.reverseProxy
                : QudsWebConfigMode.managedProcess,
            upstreamPort: httpPort,
          );
        } else {
          final svcTarget = switch (target) {
            'windows' => QudsServiceTarget.windows,
            'launchd' || 'macos' => QudsServiceTarget.launchd,
            _ => QudsServiceTarget.systemd,
          };
          exported = QudsServiceExporter.generateOsService(
            target: svcTarget,
            httpPort: httpPort,
            registryDir: _hostCatalog.registryDir,
          );
        }
        await _sendJson(req.response, 200, {
          'ok': true,
          'filename': exported.filename,
          'content': exported.content,
          'installHint': exported.installHint,
        });
        return true;
      }

      // Application Pools CRUD & Recycle
      if (method == 'GET' && path == '/api/host/pools') {
        await _sendJson(req.response, 200, {
          'ok': true,
          'pools': [for (final p in _hostCatalog.listPools()) p.toJson()],
        });
        return true;
      }

      if (method == 'POST' && path == '/api/host/pools') {
        if (!_requireRole(
            principal, QudsPanelRole.operator, req.response, ip, path)) {
          await req.response.close();
          return true;
        }
        final body = _decodeJsonMap(bodyBytes);
        final pool = QudsAppPoolConfig.fromJson(body);
        final saved = _hostCatalog.upsertPool(pool);
        store.recordAudit(
          event: 'host_pool_upsert',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: true,
          detail: 'pool=${saved.name}',
        );
        await _sendJson(req.response, 200, {
          'ok': true,
          'pool': saved.toJson(),
        });
        return true;
      }

      final poolMatch =
          RegExp(r'^/api/host/pools/([^/]+)(?:/(.+))?$').firstMatch(path);
      if (poolMatch != null) {
        final poolName = Uri.decodeComponent(poolMatch.group(1)!);
        final sub = poolMatch.group(2) ?? '';
        if (method == 'POST' && sub == 'recycle') {
          if (!_requireRole(
              principal, QudsPanelRole.operator, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          final res = await _gatewayClient.recyclePool(poolName);
          store.recordAudit(
            event: 'host_pool_recycle',
            actor: principal.actor,
            actorType: principal.actorType,
            role: principal.role.name,
            ip: ip,
            ok: res != null,
            detail: 'pool=$poolName',
          );
          await _sendJson(req.response, res == null ? 503 : 200, {
            'ok': res != null,
            'pool': poolName,
            if (res != null)
              'recycled': res['recycled'] ?? const []
            else
              'error': 'Gateway is not running.',
          });
          return true;
        }
        if (method == 'DELETE' && sub.isEmpty) {
          if (!_requireRole(
              principal, QudsPanelRole.admin, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          final ok = _hostCatalog.removePool(poolName);
          store.recordAudit(
            event: 'host_pool_remove',
            actor: principal.actor,
            actorType: principal.actorType,
            role: principal.role.name,
            ip: ip,
            ok: ok,
            detail: 'pool=$poolName',
          );
          await _sendJson(req.response, ok ? 200 : 404, {
            'ok': ok,
            if (!ok) 'error': 'App pool "$poolName" not found.',
          });
          return true;
        }
      }

      // Sites CRUD, Bindings, Virtual Dirs, Rewrite Rules, Headers, IP, Lifecycle
      if (method == 'GET' && path == '/api/host/sites') {
        final gwStatus = await _gatewayClient.status();
        final liveByName = <String, Map<String, Object?>>{};
        if (gwStatus != null && gwStatus['sites'] is List) {
          for (final item in gwStatus['sites'] as List) {
            if (item is Map && item['name'] != null) {
              liveByName['${item['name']}'] = item.cast<String, Object?>();
            }
          }
        }
        final sites = [
          for (final s in _hostCatalog.listSites())
            {
              ...s.toJson(),
              if (liveByName.containsKey(s.name)) 'live': liveByName[s.name],
            },
        ];
        await _sendJson(req.response, 200, {
          'ok': true,
          'gatewayRunning': gwStatus != null && gwStatus['running'] == true,
          'sites': sites,
        });
        return true;
      }

      if (method == 'POST' && path == '/api/host/sites') {
        if (!_requireRole(
            principal, QudsPanelRole.operator, req.response, ip, path)) {
          await req.response.close();
          return true;
        }
        final body = _decodeJsonMap(bodyBytes);
        final site = QudsSiteDefinition.fromJson(body);
        if (site.name.isEmpty || site.rootDir.isEmpty) {
          await _sendJson(req.response, 400, {
            'ok': false,
            'error': 'Site "name" and "rootDir" are required.',
          });
          return true;
        }
        final saved = _hostCatalog.upsertSite(site);
        await _gatewayClient.reload();
        store.recordAudit(
          event: 'host_site_upsert',
          actor: principal.actor,
          actorType: principal.actorType,
          role: principal.role.name,
          ip: ip,
          ok: true,
          detail: 'site=${saved.name}',
        );
        await _sendJson(req.response, 200, {
          'ok': true,
          'site': saved.toJson(),
        });
        return true;
      }

      final siteMatch =
          RegExp(r'^/api/host/sites/([^/]+)(?:/(.+))?$').firstMatch(path);
      if (siteMatch != null) {
        final siteName = Uri.decodeComponent(siteMatch.group(1)!);
        final sub = siteMatch.group(2) ?? '';
        final body = _decodeJsonMap(bodyBytes);

        if (method == 'DELETE' && sub.isEmpty) {
          if (!_requireRole(
              principal, QudsPanelRole.admin, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          await _gatewayClient.stopSite(siteName);
          final removed = _hostCatalog.removeSite(siteName);
          await _gatewayClient.reload();
          store.recordAudit(
            event: 'host_site_remove',
            actor: principal.actor,
            actorType: principal.actorType,
            role: principal.role.name,
            ip: ip,
            ok: removed,
            detail: 'site=$siteName',
          );
          await _sendJson(req.response, removed ? 200 : 404, {
            'ok': removed,
            if (!removed) 'error': 'Site "$siteName" not found.',
          });
          return true;
        }

        if (method == 'POST' &&
            (sub == 'start' || sub == 'stop' || sub == 'recycle')) {
          if (!_requireRole(
              principal, QudsPanelRole.operator, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          if (_hostCatalog.getSite(siteName) == null) {
            await _sendJson(
                req.response, 404, {'ok': false, 'error': 'Site not found.'});
            return true;
          }
          Map<String, Object?>? res;
          if (sub == 'start') {
            _hostCatalog.updateSite(siteName, (s) => s.copyWith(enabled: true));
            res = await _gatewayClient.startSite(siteName);
          } else if (sub == 'stop') {
            res = await _gatewayClient.stopSite(siteName);
            _hostCatalog.updateSite(
                siteName, (s) => s.copyWith(state: QudsSiteState.stopped));
          } else {
            res = await _gatewayClient.recycleSite(siteName);
          }
          store.recordAudit(
            event: 'host_site_$sub',
            actor: principal.actor,
            actorType: principal.actorType,
            role: principal.role.name,
            ip: ip,
            ok: res != null && res['ok'] == true,
            detail: 'site=$siteName',
          );
          await _sendJson(req.response, res == null ? 503 : 200, {
            'ok': res != null && res['ok'] == true,
            'site': siteName,
            if (res == null) 'error': 'Gateway is not running.',
            if (res != null && res['error'] != null) 'error': res['error'],
          });
          return true;
        }

        if (method == 'POST' && (sub == 'bind' || sub == 'unbind')) {
          if (!_requireRole(
              principal, QudsPanelRole.operator, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          final binding = body.containsKey('spec')
              ? QudsSiteBinding.parse('${body['spec']}')
              : QudsSiteBinding.fromJson(body);
          final updated = sub == 'bind'
              ? _hostCatalog.addBinding(siteName, binding)
              : _hostCatalog.removeBinding(siteName, binding);
          await _gatewayClient.reload();
          await _sendJson(
              req.response, 200, {'ok': true, 'site': updated.toJson()});
          return true;
        }

        if (method == 'POST' && sub == 'vdir') {
          if (!_requireRole(
              principal, QudsPanelRole.operator, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          final remove = body['remove'] == true;
          final updated = remove
              ? _hostCatalog.removeVirtualDir(
                  siteName, '${body['urlPrefix'] ?? ''}')
              : _hostCatalog.addVirtualDir(
                  siteName, QudsVirtualDir.fromJson(body));
          await _sendJson(
              req.response, 200, {'ok': true, 'site': updated.toJson()});
          return true;
        }

        if (method == 'POST' && sub == 'rewrite') {
          if (!_requireRole(
              principal, QudsPanelRole.operator, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          final remove = body['remove'] == true;
          final updated = remove
              ? _hostCatalog.removeRewriteRule(
                  siteName, '${body['name'] ?? ''}')
              : _hostCatalog.addRewriteRule(
                  siteName, QudsRewriteRule.fromJson(body));
          await _sendJson(
              req.response, 200, {'ok': true, 'site': updated.toJson()});
          return true;
        }

        if (method == 'POST' && sub == 'headers') {
          if (!_requireRole(
              principal, QudsPanelRole.operator, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          final action = '${body['action'] ?? 'set'}'.toLowerCase();
          final key = '${body['name'] ?? ''}'.trim();
          final value = '${body['value'] ?? ''}';
          final updated = switch (action) {
            'unset' ||
            'remove' =>
              _hostCatalog.removeCustomHeader(siteName, key),
            'strip' => _hostCatalog.addStripHeader(siteName, key),
            _ => _hostCatalog.setHeader(siteName, key, value),
          };
          await _sendJson(
              req.response, 200, {'ok': true, 'site': updated.toJson()});
          return true;
        }

        if (method == 'POST' && sub == 'ip') {
          if (!_requireRole(
              principal, QudsPanelRole.operator, req.response, ip, path)) {
            await req.response.close();
            return true;
          }
          final allow = '${body['mode'] ?? 'allow'}'.toLowerCase() == 'allow';
          final remove = body['remove'] == true;
          final cidr = '${body['cidr'] ?? body['ip'] ?? ''}';
          final updated = remove
              ? _hostCatalog.removeIpRule(siteName,
                  cidrOrIp: cidr, allow: allow)
              : _hostCatalog.addIpRule(siteName, cidrOrIp: cidr, allow: allow);
          await _sendJson(
              req.response, 200, {'ok': true, 'site': updated.toJson()});
          return true;
        }
      }
      return false;
    } on Object catch (e) {
      await _sendJson(req.response, 400, {'ok': false, 'error': '$e'});
      return true;
    }
  }

  Map<String, Object?> _decodeJsonMap(Uint8List bytes) {
    if (bytes.isEmpty) return const {};
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map) return decoded.cast<String, Object?>();
    } catch (_) {}
    return const {};
  }
}

class _AuthCheckResult {
  const _AuthCheckResult({
    this.principal,
    this.statusCode = 200,
    this.error,
  });

  final QudsPanelPrincipal? principal;
  final int statusCode;
  final String? error;
}
