/// Live Embedded Local HTTP Server & UI Console inside Quds Studio.
///
/// Runs a real `dart:io` `HttpServer` right on the user's Android phone or
/// desktop directly backed by the active [QudsWorkspace], so editing ANY
/// `.qhtml`, `.quds`, `.css`, or `.env` file in Quds Studio immediately
/// hot-swaps on the next browser refresh!
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

/// Returns true if [ws] contains a Quds Web project (`quds_web.yaml` or `app/index.qhtml`).
bool isQudsWebWorkspace(QudsWorkspace ws) {
  return ws.files.containsKey('quds_web.yaml') ||
      ws.files.containsKey('app/index.qhtml') ||
      ws.files.containsKey('routes/index.qhtml');
}

/// Live [QudsWebFileSource] reading directly from Quds Studio's active [QudsWorkspace].
class WorkspaceWebFileSource implements QudsWebFileSource {
  WorkspaceWebFileSource(this._getWorkspace);

  final QudsWorkspace Function() _getWorkspace;

  static String _norm(String p) =>
      p.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');

  @override
  bool exists(String relativePath) {
    final ws = _getWorkspace();
    final key = _norm(relativePath);
    return ws.files.containsKey(key) || ws.binaryAssets.containsKey(key);
  }

  @override
  QudsWebFileEntry? readFile(String relativePath) {
    final ws = _getWorkspace();
    final key = _norm(relativePath);
    final text = ws.files[key];
    if (text != null) {
      return QudsWebFileEntry(
        relativePath: key,
        versionStamp: 'ws:${text.length}:${fnv1aHex(text)}',
        textContent: text,
      );
    }
    final bytes = ws.binaryAssets[key];
    if (bytes != null) {
      return QudsWebFileEntry(
        relativePath: key,
        versionStamp: 'wsb:${bytes.length}:${fnv1aBytesHex(bytes)}',
        bytes: Uint8List.fromList(bytes),
      );
    }
    return null;
  }

  @override
  List<String> listFiles({String prefix = ''}) {
    final ws = _getWorkspace();
    final normPrefix = _norm(prefix);
    final keys = <String>{
      ...ws.files.keys,
      ...ws.binaryAssets.keys,
    }.where((k) {
      if (normPrefix.isEmpty) return true;
      return k == normPrefix || k.startsWith('$normPrefix/');
    }).toList()
      ..sort();
    return keys;
  }
}

/// One logged HTTP request displayed live inside Quds Studio's Web Server console.
class StudioHttpLogEntry {
  const StudioHttpLogEntry({
    required this.method,
    required this.path,
    required this.status,
    required this.elapsedMs,
    required this.timestamp,
    this.cacheTag,
  });

  final String method;
  final String path;
  final int status;
  final double elapsedMs;
  final DateTime timestamp;
  final String? cacheTag;
}

/// Stateful controller managing a real embedded local [HttpServer] inside Quds Studio.
class StudioLocalWebServerController extends ChangeNotifier {
  StudioLocalWebServerController({
    required QudsWorkspace Function() workspaceGetter,
  }) : _workspaceGetter = workspaceGetter;

  final QudsWorkspace Function() _workspaceGetter;

  HttpServer? _httpServer;
  QudsWebEngine? _engine;
  String? _activeWorkspaceName;
  String? _localUrl;
  String? _lanUrl;
  String? _lastError;
  int _cacheRev = 1;
  bool _disposed = false;
  final List<StudioHttpLogEntry> _logs = [];

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  bool get isRunning => _httpServer != null;
  String? get localUrl => _localUrl;
  String? get lanUrl => _lanUrl;
  String? get lastError => _lastError;
  String get cacheVersion => _engine?.activeCacheVersion ?? 'v$_cacheRev';
  int get totalRequests => _engine?.stats.totalRequests ?? 0;
  int get notModified304 => _engine?.stats.notModified304 ?? 0;
  List<StudioHttpLogEntry> get logs => List.unmodifiable(_logs);

  /// Extracts clickable quick-route chips dynamically from the active Quds Web
  /// workspace (`assets/site_routes.json`, `assets/clinic_config.json`, or
  /// discovered `app/*.qhtml` pages).
  List<(String, String)> get quickRoutes {
    final ws = _workspaceGetter();
    for (final cfgFile in const [
      'assets/site_routes.json',
      'assets/clinic_config.json',
    ]) {
      final raw = ws.files[cfgFile];
      if (raw == null || raw.trim().isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['routes'] is List) {
          final out = <(String, String)>[];
          for (final r in decoded['routes'] as List) {
            if (r is! Map) continue;
            final method = '${r['method'] ?? 'GET'}'.toUpperCase();
            final path = '${r['path'] ?? ''}'.trim();
            if (!method.contains('GET') || path.isEmpty || path.contains('[')) {
              continue;
            }
            final label = '${r['label'] ?? r['desc'] ?? path}'.trim();
            final shortLabel =
                label.length > 22 ? '${label.substring(0, 21)}…' : label;
            out.add((path, shortLabel));
            if (out.length >= 7) break;
          }
          if (out.isNotEmpty) return out;
        }
      } catch (_) {}
    }

    // Fallback: discover static GET pages from app/*.qhtml
    final discovered = <(String, String)>[('/', 'الرئيسية /')];
    for (final key in ws.files.keys.toList()..sort()) {
      if (!key.startsWith('app/') || !key.endsWith('.qhtml')) continue;
      final base = key.substring(4, key.length - 6);
      if (base == 'index' ||
          base.startsWith('_') ||
          base == '404' ||
          base.contains('[')) {
        continue;
      }
      final route = '/${base.replaceAll('/index', '')}';
      discovered.add((route, route));
      if (discovered.length >= 6) break;
    }
    return discovered;
  }

  /// Ensures the running engine is bound to the currently active workspace.
  /// If the user switched to a different Quds Web site project, cleanly
  /// rebuilds the engine and in-memory store without dropping the HTTP port.
  Future<void> syncWorkspaceIfNeeded() async {
    final ws = _workspaceGetter();
    if (_httpServer == null) return;
    if (_activeWorkspaceName == ws.name && _engine != null) return;
    final oldEngine = _engine;
    _activeWorkspaceName = ws.name;
    _cacheRev = 1;
    _logs.clear();
    final source = WorkspaceWebFileSource(_workspaceGetter);
    final nextEngine = QudsWebEngine(
      files: source,
      hostModules: [
        _buildStudioStoreModule(),
        _buildPureDartCryptoModule(),
      ],
    );
    await nextEngine.startPlugins();
    _engine = nextEngine;
    unawaited(oldEngine?.stopPlugins());
    unawaited(_prewarmEngine(nextEngine));
    _safeNotify();
  }

  Future<bool> start({int preferredPort = 8787}) async {
    if (kIsWeb) {
      _lastError =
          'Local HTTP server requires Android, Linux, macOS, or Windows.';
      _safeNotify();
      return false;
    }
    if (_httpServer != null) {
      await syncWorkspaceIfNeeded();
      return true;
    }

    try {
      _lastError = null;
      _cacheRev = 1;
      _activeWorkspaceName = _workspaceGetter().name;
      final source = WorkspaceWebFileSource(_workspaceGetter);
      _engine = QudsWebEngine(
        files: source,
        hostModules: [
          _buildStudioStoreModule(),
          _buildPureDartCryptoModule(),
        ],
      );
      await _engine!.startPlugins();

      HttpServer bound;
      try {
        bound = await HttpServer.bind(InternetAddress.anyIPv4, preferredPort);
      } catch (_) {
        bound = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      }
      _httpServer = bound;
      _localUrl = 'http://127.0.0.1:${bound.port}';
      _lanUrl = await _detectLanUrl(bound.port);

      bound.listen(
        (ioReq) {
          runZonedGuarded(
            () => _handleRequest(ioReq),
            (err, _) {
              try {
                ioReq.response.statusCode = 500;
                ioReq.response.write('Internal Server Error: $err');
                ioReq.response.close();
              } catch (_) {}
            },
          );
        },
        onError: (_) {},
      );

      unawaited(_setAndroidForegroundService(running: true, url: _localUrl!));
      unawaited(_prewarmEngine(_engine!));

      _safeNotify();
      return true;
    } catch (e) {
      _lastError = '$e';
      await stop();
      _safeNotify();
      return false;
    }
  }

  Future<void> stop() async {
    final s = _httpServer;
    final eng = _engine;
    _httpServer = null;
    _engine = null;
    _activeWorkspaceName = null;
    _localUrl = null;
    _lanUrl = null;
    _safeNotify();
    unawaited(_setAndroidForegroundService(running: false));
    await s?.close(force: true);
    await eng?.stopPlugins();
  }

  static Future<void> _setAndroidForegroundService({
    required bool running,
    String url = '',
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      const ch = MethodChannel('quds_studio/browser');
      if (running) {
        await ch.invokeMethod<bool>('startForegroundServer', {'url': url});
      } else {
        await ch.invokeMethod<bool>('stopForegroundServer');
      }
    } catch (_) {
      // Safe fallback in unit tests or unsupported environments.
    }
  }

  Future<void> _prewarmEngine(QudsWebEngine engine) async {
    // Pre-compile routes.quds, lib/*.quds, _layout.qhtml, and top site pages
    // once in the background so browser taps hit compiled bytecode immediately.
    final warmPaths = <String>{
      '/',
      for (final r in quickRoutes.take(4)) r.$1,
    };
    for (final p in warmPaths) {
      if (_engine != engine || _disposed) return;
      try {
        await engine.handle(QudsWebRequest(method: 'GET', path: p));
      } catch (_) {}
    }
  }

  void bumpCacheVersion() {
    _cacheRev++;
    _engine?.bumpCacheVersion('v$_cacheRev');
    _safeNotify();
  }

  void clearLogs() {
    _logs.clear();
    _safeNotify();
  }

  int _activeConnections = 0;

  Future<void> _handleRequest(HttpRequest ioReq) async {
    final engine = _engine;
    if (engine == null) {
      ioReq.response.statusCode = 503;
      await ioReq.response.close();
      return;
    }
    _activeConnections++;
    final sw = Stopwatch()..start();
    try {
      engine.refreshConfigIfChanged();
      final cfg = engine.config;

      // Built-in /_quds/health & /_quds/metrics probes (never shed).
      if (cfg.healthEndpoints &&
          (ioReq.uri.path == '/_quds/health' ||
              ioReq.uri.path == '/_quds/metrics')) {
        final rssMb = double.parse(
          (ProcessInfo.currentRss / (1024 * 1024)).toStringAsFixed(1),
        );
        final payload = utf8.encode(jsonEncode(
          ioReq.uri.path == '/_quds/health'
              ? {
                  'status': 'ok',
                  'cacheVersion': engine.activeCacheVersion,
                  'rssMb': rssMb,
                }
              : {
                  'totalRequests': engine.stats.totalRequests,
                  'activeConnections': _activeConnections,
                  'maxConcurrentRequests': cfg.maxConcurrentRequests,
                  'rssMb': rssMb,
                  'maxMemoryMb': cfg.maxMemoryMb,
                  'activeSessions': engine.activeSessions,
                  'cachedArtifacts': engine.cachedArtifacts,
                  'notModified304': engine.stats.notModified304,
                },
        ));
        ioReq.response.bufferOutput = true;
        ioReq.response.statusCode = 200;
        ioReq.response.headers.contentType = ContentType.json;
        ioReq.response.contentLength = payload.length;
        ioReq.response.add(payload);
        await ioReq.response.close();
        return;
      }

      // Concurrency Backpressure Guard (QUDS_MAX_CONCURRENT_REQUESTS)
      if (cfg.maxConcurrentRequests > 0 &&
          _activeConnections > cfg.maxConcurrentRequests) {
        final body = utf8.encode(jsonEncode({
          'error': 'Server Busy — Max Concurrent Requests Reached',
          'status': 503,
          'maxConcurrentRequests': cfg.maxConcurrentRequests,
        }));
        ioReq.response.bufferOutput = true;
        ioReq.response.statusCode = 503;
        ioReq.response.headers.set('retry-after', '1');
        ioReq.response.headers.set('x-quds-overload', 'concurrency');
        ioReq.response.headers.contentType = ContentType.json;
        ioReq.response.contentLength = body.length;
        ioReq.response.add(body);
        await ioReq.response.close();
        return;
      }

      // Live RSS Memory Guard (QUDS_MAX_MEMORY_MB)
      if (cfg.maxMemoryMb > 0) {
        final limitBytes = cfg.maxMemoryMb * 1024 * 1024;
        if (ProcessInfo.currentRss > limitBytes) {
          engine.trimMemoryCaches();
          final rssAfter = ProcessInfo.currentRss;
          if (rssAfter > limitBytes) {
            final body = utf8.encode(jsonEncode({
              'error': 'Server Memory Ceiling Reached',
              'status': 503,
              'rssMb':
                  double.parse((rssAfter / (1024 * 1024)).toStringAsFixed(1)),
              'maxMemoryMb': cfg.maxMemoryMb,
            }));
            ioReq.response.bufferOutput = true;
            ioReq.response.statusCode = 503;
            ioReq.response.headers.set('retry-after', '2');
            ioReq.response.headers.set('x-quds-overload', 'memory');
            ioReq.response.headers.contentType = ContentType.json;
            ioReq.response.contentLength = body.length;
            ioReq.response.add(body);
            await ioReq.response.close();
            return;
          }
        }
      }

      // Instant 204 for /favicon.ico when no custom favicon exists so browsers
      // never waste a full SSR 404 render cycle on every navigation.
      if (ioReq.uri.path == '/favicon.ico' &&
          !engine.files.exists('public/favicon.ico')) {
        ioReq.response.statusCode = 204;
        ioReq.response.headers.set('cache-control', 'public, max-age=86400');
        await ioReq.response.close();
        return;
      }

      final methodUpper = ioReq.method.toUpperCase();
      Uint8List bodyBytes;
      if ((methodUpper == 'GET' || methodUpper == 'HEAD') &&
          ioReq.contentLength <= 0) {
        bodyBytes = Uint8List(0);
      } else {
        final maxBody = cfg.maxBodyBytes;
        final builder = BytesBuilder(copy: false);
        var received = 0;
        var tooLarge = false;
        await for (final chunk in ioReq) {
          received += chunk.length;
          if (received > maxBody) {
            tooLarge = true;
            break;
          }
          builder.add(chunk);
        }
        if (tooLarge) {
          final body = utf8.encode(jsonEncode({
            'error': 'Payload Too Large',
            'status': 413,
            'maxBodyBytes': maxBody,
          }));
          ioReq.response.bufferOutput = true;
          ioReq.response.statusCode = 413;
          ioReq.response.headers.contentType = ContentType.json;
          ioReq.response.contentLength = body.length;
          ioReq.response.add(body);
          await ioReq.response.close();
          return;
        }
        bodyBytes = builder.takeBytes();
      }
      final rawBody =
          bodyBytes.isEmpty ? '' : utf8.decode(bodyBytes, allowMalformed: true);
      final headers = <String, String>{};
      ioReq.headers.forEach((k, v) => headers[k.toLowerCase()] = v.join(', '));

      final webReq = QudsWebRequest(
        method: ioReq.method,
        path: ioReq.uri.path,
        queryParams: ioReq.uri.queryParameters,
        headers: headers,
        rawBody: rawBody,
        bodyBytes: bodyBytes,
        remoteAddress:
            ioReq.connectionInfo?.remoteAddress.address ?? '127.0.0.1',
      );
      final webRes = await engine
          .handle(webReq)
          .timeout(Duration(milliseconds: cfg.requestTimeoutMs));
      sw.stop();

      ioReq.response.bufferOutput = true;
      ioReq.response.statusCode = webRes.statusCode;
      if (cfg.securityHeaders) {
        ioReq.response.headers.set('x-content-type-options', 'nosniff');
        ioReq.response.headers.set('x-frame-options', 'SAMEORIGIN');
        ioReq.response.headers
            .set('referrer-policy', 'strict-origin-when-cross-origin');
      }
      if (webRes.statusCode != 304 && webRes.statusCode != 204) {
        ioReq.response.headers
            .set(HttpHeaders.contentTypeHeader, webRes.contentType);
      }
      for (final e in webRes.headers.entries) {
        ioReq.response.headers.set(e.key, e.value);
      }
      for (final c in webRes.setCookies) {
        ioReq.response.headers
            .add(HttpHeaders.setCookieHeader, c.toSetCookieHeader());
      }
      if (webRes.statusCode != 304 &&
          webRes.statusCode != 204 &&
          methodUpper != 'HEAD') {
        var bodyOut = webRes.buildBodyBytes();
        final acceptEnc = (headers['accept-encoding'] ?? '').toLowerCase();
        final ctLower = webRes.contentType.toLowerCase();
        final compressible = ctLower.startsWith('text/') ||
            ctLower.contains('application/json') ||
            ctLower.contains('application/javascript') ||
            ctLower.contains('image/svg+xml');
        if (cfg.gzip &&
            compressible &&
            acceptEnc.contains('gzip') &&
            bodyOut.length >= cfg.gzipMinBytes) {
          bodyOut = Uint8List.fromList(gzip.encode(bodyOut));
          ioReq.response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
          ioReq.response.headers.set(HttpHeaders.varyHeader, 'Accept-Encoding');
        }
        ioReq.response.contentLength = bodyOut.length;
        ioReq.response.add(bodyOut);
      }
      await ioReq.response.close();

      _logs.insert(
        0,
        StudioHttpLogEntry(
          method: ioReq.method,
          path: ioReq.uri.path,
          status: webRes.statusCode,
          elapsedMs: sw.elapsedMicroseconds / 1000.0,
          timestamp: DateTime.now(),
          cacheTag: webRes.headers['x-quds-cache'],
        ),
      );
      if (_logs.length > 25) _logs.removeLast();
      _safeNotify();
    } on TimeoutException {
      try {
        ioReq.response.statusCode = 504;
        ioReq.response.write('Gateway Timeout');
        await ioReq.response.close();
      } catch (_) {}
    } catch (e) {
      try {
        ioReq.response.statusCode = 500;
        ioReq.response.write('Internal Server Error: $e');
        await ioReq.response.close();
      } catch (_) {}
    } finally {
      _activeConnections = _activeConnections > 0 ? _activeConnections - 1 : 0;
    }
  }

  static Future<String?> _detectLanUrl(int port) async {
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !addr.address.startsWith('169.254.')) {
            return 'http://${addr.address}:$port';
          }
        }
      }
    } catch (_) {}
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    super.dispose();
  }
}

/// Opens [url] in the system browser (Android native Intent via MethodChannel,
/// or desktop launcher on Linux/macOS/Windows).
Future<bool> openLocalUrlInBrowser(String url) async {
  if (kIsWeb) return false;
  if (Platform.isAndroid) {
    try {
      const ch = MethodChannel('quds_studio/browser');
      final ok = await ch.invokeMethod<bool>('openUrl', {'url': url});
      return ok == true;
    } catch (_) {
      return false;
    }
  }
  try {
    if (Platform.isLinux) {
      await Process.start('xdg-open', [url], mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isMacOS) {
      await Process.start('open', [url], mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isWindows) {
      try {
        await Process.start(
          'rundll32.exe',
          ['url.dll,FileProtocolHandler', url],
          mode: ProcessStartMode.detached,
        );
        return true;
      } catch (_) {
        await Process.start(
          'explorer.exe',
          [url],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
    }
  } catch (_) {}
  return false;
}

/// Interactive Studio UI Card controlling the embedded local Quds Web Server.
class QudsStudioWebServerCard extends StatelessWidget {
  const QudsStudioWebServerCard({
    super.key,
    required this.controller,
    required this.isArabic,
    required this.isDark,
  });

  final StudioLocalWebServerController controller;
  final bool isArabic;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final running = controller.isRunning;
        final url = controller.localUrl;
        final lanUrl = controller.lanUrl;
        final bg = isDark ? const Color(0xFF0C1527) : Colors.white;
        final surface2 =
            isDark ? const Color(0xFF13203A) : const Color(0xFFF1F5F9);
        final border =
            isDark ? const Color(0xFF1E3A5F) : const Color(0xFFCBD5E1);
        final fg = isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
        final muted = fg.withValues(alpha: 0.68);
        final accent =
            running ? const Color(0xFF10B981) : const Color(0xFF38BDF8);

        Future<void> openOrCopy(String targetUrl) async {
          final opened = await openLocalUrlInBrowser(targetUrl);
          if (!opened) {
            await Clipboard.setData(ClipboardData(text: targetUrl));
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  opened
                      ? (isArabic
                          ? 'تم فتح الرابط في المتصفح: $targetUrl'
                          : 'Opened in browser: $targetUrl')
                      : (isArabic
                          ? 'تم نسخ الرابط: $targetUrl — الصقه في المتصفح'
                          : 'Copied URL: $targetUrl — paste in your browser'),
                ),
                duration: const Duration(seconds: 3),
              ),
            );
          }
        }

        final quickRoutes = controller.quickRoutes;

        return Container(
          key: const Key('quds_studio_web_server_card'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: running ? accent.withValues(alpha: 0.55) : border,
              width: running ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: running
                          ? const Color(0xFF10B981)
                          : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isArabic
                          ? 'خادم Quds Web المحلي على جهازك'
                          : 'Local Quds Web Server (On-Device)',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: fg,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      running
                          ? (isArabic ? 'يعمل الآن' : 'LIVE')
                          : (isArabic ? 'متوقف' : 'STOPPED'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                isArabic
                    ? 'عدّل أي ملف داخل مجلد app/ أو public/css/ في المحرّر ثم حدّث المتصفح — ينعكس التعديل فوراً بدون إعادة بناء!'
                    : 'Edit any file in app/ or public/css/ in the editor and refresh your browser for instant live hot-swap!',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              if (controller.lastError != null) ...[
                const SizedBox(height: 8),
                Text(
                  controller.lastError!,
                  style: const TextStyle(
                    color: Color(0xFFF43F5E),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (running && url != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: surface2,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => openOrCopy(url),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    url,
                                    key: const Key('quds_web_local_url_text'),
                                    style: const TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF38BDF8),
                                      decoration: TextDecoration.underline,
                                      decorationColor: Color(0xFF38BDF8),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 15,
                                  color: Color(0xFF38BDF8),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (lanUrl != null) ...[
                        const SizedBox(height: 4),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            'Wi-Fi LAN: $lanUrl',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                              color: muted,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            key: const Key('btn_open_local_web_browser'),
                            onPressed: () => openOrCopy(url),
                            icon: const Icon(Icons.open_in_browser_rounded,
                                size: 18),
                            label: Text(isArabic
                                ? 'فتح الموقع في المتصفح'
                                : 'Open in Browser'),
                          ),
                          FilledButton.tonalIcon(
                            key: const Key('btn_copy_local_web_url'),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: url));
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(isArabic
                                        ? 'تم نسخ الرابط: $url'
                                        : 'Copied: $url'),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: Text(isArabic ? 'نسخ الرابط' : 'Copy URL'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btn_bump_web_cache'),
                            onPressed: controller.bumpCacheVersion,
                            icon: const Icon(Icons.cached_rounded, size: 16),
                            label: Text(
                              '${isArabic ? 'كاش' : 'Cache'}: ${controller.cacheVersion}',
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btn_stop_local_web_server'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFF43F5E),
                            ),
                            onPressed: controller.stop,
                            icon:
                                const Icon(Icons.stop_circle_rounded, size: 16),
                            label: Text(isArabic ? 'إيقاف' : 'Stop'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final route in quickRoutes)
                      ActionChip(
                        avatar: const Icon(Icons.link_rounded, size: 14),
                        label: Text(route.$2,
                            style: const TextStyle(fontSize: 11.5)),
                        onPressed: () => openOrCopy('$url${route.$1}'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      isArabic
                          ? 'سجل الطلبات الحية (${controller.totalRequests}) · 304: ${controller.notModified304}'
                          : 'Live Requests (${controller.totalRequests}) · 304: ${controller.notModified304}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: muted,
                      ),
                    ),
                    const Spacer(),
                    if (controller.logs.isNotEmpty)
                      TextButton(
                        onPressed: controller.clearLogs,
                        child: Text(isArabic ? 'مسح' : 'Clear',
                            style: const TextStyle(fontSize: 11)),
                      ),
                  ],
                ),
                if (controller.logs.isEmpty)
                  Text(
                    isArabic
                        ? 'بانتظار أول زيارة من متصفح الجوال...'
                        : 'Waiting for first browser request...',
                    style: TextStyle(fontSize: 11.5, color: muted),
                  )
                else
                  Container(
                    constraints: const BoxConstraints(maxHeight: 130),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF060B16)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: controller.logs.length,
                      itemBuilder: (_, idx) {
                        final e = controller.logs[idx];
                        final stCol = e.status >= 500
                            ? const Color(0xFFF43F5E)
                            : e.status == 304
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFF10B981);
                        return Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '${e.method.padRight(4)} ${e.path} -> ${e.status} '
                            '(${e.elapsedMs.toStringAsFixed(1)}ms)'
                            '${e.cacheTag != null ? ' [${e.cacheTag}]' : ''}',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              color: stCol,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ] else
                FilledButton.icon(
                  key: const Key('btn_start_local_web_server'),
                  onPressed: controller.start,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(isArabic
                      ? 'تشغيل خادم الموقع المحلي وإصدار رابط للجوال'
                      : 'Start Local Web Server'),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Built-in In-Memory Clinical Store & Pure-Dart SHA-256 / HMAC-SHA256 Modules
// ---------------------------------------------------------------------------

QudsHostModule _buildStudioStoreModule() {
  final collections = <String, List<Map<String, Object?>>>{};
  final colNextId = <String, int>{};
  final kv = <String, Object?>{};

  List<Map<String, Object?>> colOf(String name) =>
      collections.putIfAbsent(name, () => <Map<String, Object?>>[]);

  Map<String, Object?> cloneMap(Map raw) =>
      {for (final e in raw.entries) '${e.key}': e.value};

  final patients = <Map<String, Object?>>[
    {
      'id': 101,
      'name': 'خالد منصور',
      'age': 58,
      'department': 'العناية القلبية CCU',
      'bed': 'CCU-01',
      'hr': 124,
      'spo2': 90,
      'bp': 92,
      'dia': 58,
      'weight': 82.0,
      'height': 174.0,
      'gfr': 54,
      'status': 'active',
      'complaint': 'ألم صدري ضاغط وتسارع نبض',
      'notes': <String>['تخطيط ECG فوري + أكسجين 4L/min'],
    },
    {
      'id': 102,
      'name': 'سارة العلي',
      'age': 34,
      'department': 'الطوارئ التنفسية',
      'bed': 'ER-04',
      'hr': 112,
      'spo2': 91,
      'bp': 114,
      'dia': 72,
      'weight': 64.0,
      'height': 163.0,
      'gfr': 92,
      'status': 'active',
      'complaint': 'ضيق تنفس حاد وصفير صدري',
      'notes': <String>['جلسة تبخير سالبوتامول أولى'],
    },
    {
      'id': 103,
      'name': 'عمر الحسن',
      'age': 27,
      'department': 'العيادة الباطنية',
      'bed': 'WARD-12',
      'hr': 76,
      'spo2': 99,
      'bp': 120,
      'dia': 78,
      'weight': 74.0,
      'height': 178.0,
      'gfr': 105,
      'status': 'active',
      'complaint': 'مراجعة روتينية بعد التعافي',
      'notes': <String>['المؤشرات مستقرة'],
    },
    {
      'id': 104,
      'name': 'فاطمة الزهراء',
      'age': 66,
      'department': 'العناية المركزة ICU',
      'bed': 'ICU-02',
      'hr': 118,
      'spo2': 93,
      'bp': 96,
      'dia': 60,
      'weight': 71.0,
      'height': 160.0,
      'gfr': 36,
      'status': 'active',
      'complaint': 'اشتباه إنتان مع قصور كلوي متوسط',
      'notes': <String>['تفعيل Sepsis-6 وتعديل الجرعة الكلوية'],
    },
  ];
  final prescriptions = <Map<String, Object?>>[
    {
      'rxId': 'RX-9001',
      'patientId': 104,
      'patientName': 'فاطمة الزهراء',
      'drug': 'Vancomycin IV',
      'baseDoseMg': 1000,
      'gfr': 36,
      'adjustedDoseMg': 500,
      'frequency': 'كل 12 ساعة',
      'doctor': 'د. أحمد الشامي',
      'signature': _hmacSha256Hex('studio-med-key', '104:Vancomycin IV:500'),
    },
  ];
  var nextId = 105;
  var nextRx = 9002;

  Map<String, Object?> clonePt(Map<String, Object?> p) => {
        ...p,
        'notes': List<String>.from(
            (p['notes'] as List? ?? const []).map((e) => '$e')),
      };

  return QudsHostModule.builder('host:store')
      .function(
          'allPatients', (p, n, c) => [for (final x in patients) clonePt(x)])
      .function('searchPatients', (p, n, c) {
        final q = (p.isNotEmpty ? '${p[0]}' : '').trim().toLowerCase();
        final st = (p.length > 1 ? '${p[1]}' : 'all').trim().toLowerCase();
        return [
          for (final x in patients)
            if ((st == 'all' ||
                    st.isEmpty ||
                    '${x['status']}'.toLowerCase() == st) &&
                (q.isEmpty ||
                    '${x['name']}'.toLowerCase().contains(q) ||
                    '${x['department']}'.toLowerCase().contains(q) ||
                    '${x['bed']}'.toLowerCase().contains(q) ||
                    '${x['complaint']}'.toLowerCase().contains(q)))
              clonePt(x),
        ];
      })
      .function('findPatient', (p, n, c) {
        final id = p.isNotEmpty ? int.tryParse('${p[0]}') : null;
        if (id == null) return null;
        for (final x in patients) {
          if (x['id'] == id) return clonePt(x);
        }
        return null;
      })
      .function('addPatient', (p, n, c) {
        final m = p.isNotEmpty && p[0] is Map ? p[0] as Map : const {};
        final id = nextId++;
        final rec = <String, Object?>{
          'id': id,
          'name': '${m['name'] ?? ''}',
          'age': int.tryParse('${m['age']}') ?? 40,
          'department': '${m['department'] ?? 'الطوارئ العامة'}',
          'bed': '${m['bed'] ?? 'ER-$id'}',
          'hr': int.tryParse('${m['hr']}') ?? 84,
          'spo2': int.tryParse('${m['spo2']}') ?? 97,
          'bp': int.tryParse('${m['bp']}') ?? 118,
          'dia': int.tryParse('${m['dia']}') ?? 76,
          'weight': double.tryParse('${m['weight']}') ?? 75.0,
          'height': double.tryParse('${m['height']}') ?? 170.0,
          'gfr': int.tryParse('${m['gfr']}') ?? 85,
          'status': 'active',
          'complaint': '${m['complaint'] ?? 'فحص سريري عام'}',
          'notes': <String>['تم إنشاء الملف السريري من المتصفح'],
        };
        patients.insert(0, rec);
        return clonePt(rec);
      })
      .function('updateVitals', (p, n, c) {
        final id = p.isNotEmpty ? int.tryParse('${p[0]}') : null;
        final m = p.length > 1 && p[1] is Map ? p[1] as Map : const {};
        for (final x in patients) {
          if (x['id'] == id) {
            if (m['hr'] != null) {
              x['hr'] = int.tryParse('${m['hr']}') ?? x['hr'];
            }
            if (m['spo2'] != null) {
              x['spo2'] = int.tryParse('${m['spo2']}') ?? x['spo2'];
            }
            if (m['bp'] != null) {
              x['bp'] = int.tryParse('${m['bp']}') ?? x['bp'];
            }
            if (m['dia'] != null) {
              x['dia'] = int.tryParse('${m['dia']}') ?? x['dia'];
            }
            if (m['gfr'] != null) {
              x['gfr'] = int.tryParse('${m['gfr']}') ?? x['gfr'];
            }
            final note = '${m['note'] ?? ''}'.trim();
            if (note.isNotEmpty) (x['notes'] as List).insert(0, note);
            return clonePt(x);
          }
        }
        return null;
      })
      .function('toggleDischarge', (p, n, c) {
        final id = p.isNotEmpty ? int.tryParse('${p[0]}') : null;
        for (final x in patients) {
          if (x['id'] == id) {
            x['status'] = x['status'] == 'active' ? 'discharged' : 'active';
            return clonePt(x);
          }
        }
        return null;
      })
      .function(
          'allPrescriptions',
          (p, n, c) =>
              [for (final rx in prescriptions) Map<String, Object?>.from(rx)])
      .function('prescriptionsFor', (p, n, c) {
        final id = p.isNotEmpty ? int.tryParse('${p[0]}') : null;
        return [
          for (final rx in prescriptions)
            if (rx['patientId'] == id) Map<String, Object?>.from(rx),
        ];
      })
      .function('addPrescription', (p, n, c) {
        final m = p.isNotEmpty && p[0] is Map ? p[0] as Map : const {};
        final rx = <String, Object?>{
          'rxId': 'RX-${nextRx++}',
          'patientId': int.tryParse('${m['patientId']}') ?? 0,
          'patientName': '${m['patientName'] ?? ''}',
          'drug': '${m['drug'] ?? ''}',
          'baseDoseMg': int.tryParse('${m['baseDoseMg']}') ?? 500,
          'gfr': int.tryParse('${m['gfr']}') ?? 90,
          'adjustedDoseMg': int.tryParse('${m['adjustedDoseMg']}') ?? 500,
          'frequency': '${m['frequency'] ?? 'كل 12 ساعة'}',
          'doctor': '${m['doctor'] ?? 'الطبيب المناوب'}',
          'signature': '${m['signature'] ?? ''}',
        };
        prescriptions.insert(0, rx);
        return Map<String, Object?>.from(rx);
      })
      .function('wardStats', (p, n, c) {
        var active = 0;
        final byDept = <String, int>{};
        for (final x in patients) {
          if (x['status'] == 'active') {
            active++;
            final d = '${x['department']}';
            byDept[d] = (byDept[d] ?? 0) + 1;
          }
        }
        return {
          'total': patients.length,
          'active': active,
          'capacity': 12,
          'prescriptionsCount': prescriptions.length,
          'departments': [
            for (final e in byDept.entries)
              {'name': e.key, 'occupied': e.value, 'beds': 4},
          ],
        };
      })
      .function('colSeed', (p, n, c) {
        final col = p.isNotEmpty ? '${p[0]}' : 'default';
        final list = colOf(col);
        if (list.isEmpty && p.length > 1 && p[1] is List) {
          var maxId = colNextId[col] ?? 100;
          for (final item in p[1] as List) {
            if (item is Map) {
              final m = cloneMap(item);
              final existingId = int.tryParse('${m['id']}');
              if (existingId != null && existingId >= maxId) {
                maxId = existingId + 1;
              }
              list.add(m);
            }
          }
          colNextId[col] = maxId;
        }
        return [for (final m in list) Map<String, Object?>.from(m)];
      })
      .function('colList', (p, n, c) {
        final col = p.isNotEmpty ? '${p[0]}' : 'default';
        return [for (final m in colOf(col)) Map<String, Object?>.from(m)];
      })
      .function('colFind', (p, n, c) {
        final col = p.isNotEmpty ? '${p[0]}' : 'default';
        final target = p.length > 1 ? '${p[1]}' : '';
        for (final m in colOf(col)) {
          if ('${m['id']}' == target ||
              '${m['slug']}' == target ||
              '${m['code']}' == target) {
            return Map<String, Object?>.from(m);
          }
        }
        return null;
      })
      .function('colAdd', (p, n, c) {
        final col = p.isNotEmpty ? '${p[0]}' : 'default';
        final raw = p.length > 1 && p[1] is Map ? p[1] as Map : const {};
        final m = cloneMap(raw);
        if (!m.containsKey('id') || m['id'] == null) {
          final next = (colNextId[col] ?? 100) + 1;
          colNextId[col] = next;
          m['id'] = next;
        }
        colOf(col).insert(0, m);
        return Map<String, Object?>.from(m);
      })
      .function('colUpdate', (p, n, c) {
        final col = p.isNotEmpty ? '${p[0]}' : 'default';
        final target = p.length > 1 ? '${p[1]}' : '';
        final patch = p.length > 2 && p[2] is Map ? p[2] as Map : const {};
        for (final m in colOf(col)) {
          if ('${m['id']}' == target ||
              '${m['slug']}' == target ||
              '${m['code']}' == target) {
            patch.forEach((k, v) => m['$k'] = v);
            return Map<String, Object?>.from(m);
          }
        }
        return null;
      })
      .function('colDelete', (p, n, c) {
        final col = p.isNotEmpty ? '${p[0]}' : 'default';
        final target = p.length > 1 ? '${p[1]}' : '';
        final list = colOf(col);
        final before = list.length;
        list.removeWhere((m) =>
            '${m['id']}' == target ||
            '${m['slug']}' == target ||
            '${m['code']}' == target);
        return list.length < before;
      })
      .function('colClear', (p, n, c) {
        final col = p.isNotEmpty ? '${p[0]}' : 'default';
        colOf(col).clear();
        return true;
      })
      .function('kvGet', (p, n, c) {
        final key = p.isNotEmpty ? '${p[0]}' : '';
        final fallback = p.length > 1 ? p[1] : null;
        return kv.containsKey(key) ? kv[key] : fallback;
      })
      .function('kvSet', (p, n, c) {
        final key = p.isNotEmpty ? '${p[0]}' : '';
        final val = p.length > 1 ? p[1] : null;
        kv[key] = val;
        return val;
      })
      .function('kvInc', (p, n, c) {
        final key = p.isNotEmpty ? '${p[0]}' : '';
        final delta = p.length > 1 ? (int.tryParse('${p[1]}') ?? 1) : 1;
        final cur = int.tryParse('${kv[key] ?? 0}') ?? 0;
        final next = cur + delta;
        kv[key] = next;
        return next;
      })
      .build();
}

QudsHostModule _buildPureDartCryptoModule() {
  return QudsHostModule.builder('host:crypto')
      .function(
          'sha256', (p, n, c) => _sha256Hex(p.isNotEmpty ? '${p[0]}' : ''))
      .function('hmacSha256', (p, n, c) {
    final key = p.isNotEmpty ? '${p[0]}' : '';
    final msg = p.length > 1 ? '${p[1]}' : '';
    return _hmacSha256Hex(key, msg);
  }).build();
}

// Compact RFC 6234 Pure-Dart SHA-256 + HMAC-SHA256 (zero external pub deps).
String _sha256Hex(String input) =>
    _bytesToHex(_sha256Bytes(utf8.encode(input)));

String _hmacSha256Hex(String key, String msg) {
  List<int> k = utf8.encode(key);
  if (k.length > 64) k = _sha256Bytes(k);
  final keyBlock = Uint8List(64)..setRange(0, k.length, k);
  final oPad = Uint8List(64);
  final iPad = Uint8List(64);
  for (var i = 0; i < 64; i++) {
    oPad[i] = keyBlock[i] ^ 0x5c;
    iPad[i] = keyBlock[i] ^ 0x36;
  }
  final inner = _sha256Bytes([...iPad, ...utf8.encode(msg)]);
  return _bytesToHex(_sha256Bytes([...oPad, ...inner]));
}

String _bytesToHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> _sha256Bytes(List<int> data) {
  const k = [
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];
  final bitLen = data.length * 8;
  final padded = <int>[...data, 0x80];
  while ((padded.length % 64) != 56) {
    padded.add(0);
  }
  for (var shift = 56; shift >= 0; shift -= 8) {
    padded.add((bitLen >> shift) & 0xff);
  }

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  int rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;
  final w = List<int>.filled(64, 0);

  for (var offset = 0; offset < padded.length; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final j = offset + i * 4;
      w[i] = ((padded[j] << 24) |
              (padded[j + 1] << 16) |
              (padded[j + 2] << 8) |
              padded[j + 3]) &
          0xffffffff;
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final t1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & 0xffffffff;
      h = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
    h5 = (h5 + f) & 0xffffffff;
    h6 = (h6 + g) & 0xffffffff;
    h7 = (h7 + h) & 0xffffffff;
  }

  final out = <int>[];
  for (final word in [h0, h1, h2, h3, h4, h5, h6, h7]) {
    out
      ..add((word >> 24) & 0xff)
      ..add((word >> 16) & 0xff)
      ..add((word >> 8) & 0xff)
      ..add(word & 0xff);
  }
  return out;
}

/// Public builder for the `host:store` module used by standalone Quds apps.
QudsHostModule buildStudioStoreHostModule() => _buildStudioStoreModule();

/// Public builder for the `host:crypto` module used by standalone Quds apps.
QudsHostModule buildStudioCryptoHostModule() => _buildPureDartCryptoModule();

