/// Real `dart:io` HTTP server (`QudsHttpServer`) and filesystem-backed
/// [DirectoryWebFileSource] powering `quds serve`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../interpreter/host_bridge.dart';
import 'ffi_loader.dart';
import 'web_config.dart';
import 'web_engine.dart';
import 'web_plugin.dart';
import 'web_types.dart';

/// Filesystem-backed [QudsWebFileSource] with fast mtime+size version stamps
/// enabling surgical hot-swap whenever any single file changes on disk.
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

/// Real `dart:io` HTTP server wrapping [QudsWebEngine], automatic `.env` /
/// `quds_web.yaml` loading, declarative `native:` FFI libraries, and optional
/// `QudsWebPlugin` / `QudsHostModule` extensions.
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
    List<QudsHostModule> hostModules = const [],
    List<QudsWebPlugin> plugins = const [],
    this.logRequests = false,
    this.logFile,
  })  : rootDir = Directory(rootDir).absolute.path,
        fileSource = DirectoryWebFileSource(rootDir),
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
        ) {
    // Automatically load any declarative native FFI libraries from quds_web.yaml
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
  }

  final String rootDir;
  final DirectoryWebFileSource fileSource;
  final QudsWebEngine engine;
  final bool logRequests;
  final String? logFile;

  HttpServer? _server;

  bool get isRunning => _server != null;
  int get port => _server?.port ?? engine.config.port;
  String get host => _server?.address.host ?? engine.config.host;
  Uri get uri => Uri.parse('http://$host:$port');

  void registerModule(QudsHostModule module) => engine.registerModule(module);
  void registerPlugin(QudsWebPlugin plugin) => engine.registerPlugin(plugin);
  void bumpCacheVersion(String version) => engine.bumpCacheVersion(version);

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
    final bindHost = host ?? engine.config.host;
    final bindPort = port ?? engine.config.port;
    _server = await HttpServer.bind(bindHost, bindPort);
    _server!.listen(
      (ioReq) {
        runZonedGuarded(
          () => _handleIoRequest(ioReq),
          (error, stack) {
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
        _writeLog('[FAULT-ISOLATED] HTTP stream error: $err');
      },
    );
  }

  Future<void> close({bool force = false}) async {
    await _server?.close(force: force);
    _server = null;
    await engine.stopPlugins();
  }

  Future<void> _handleIoRequest(HttpRequest ioReq) async {
    final sw = Stopwatch()..start();
    try {
      final bodyBytes = await _readAllBytes(ioReq);
      final rawBody =
          bodyBytes.isEmpty ? '' : utf8.decode(bodyBytes, allowMalformed: true);

      final headers = <String, String>{};
      ioReq.headers.forEach((name, values) {
        headers[name.toLowerCase()] = values.join(', ');
      });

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

      final webRes = await engine.handle(webReq);
      sw.stop();

      ioReq.response.bufferOutput = true;
      ioReq.response.statusCode = webRes.statusCode;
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
        final bodyOut = webRes.buildBodyBytes();
        ioReq.response.contentLength = bodyOut.length;
        ioReq.response.add(bodyOut);
      }
      await ioReq.response.close();

      if (logRequests) {
        final ms = (sw.elapsedMicroseconds / 1000).toStringAsFixed(1);
        final cacheTag = webRes.headers['x-quds-cache'];
        final suffix = cacheTag != null ? ' [CACHE:$cacheTag]' : '';
        _writeLog(
          '  ${ioReq.method.padRight(6)} ${ioReq.uri.path} '
          '-> ${webRes.statusCode} (${ms}ms)$suffix',
        );
      }
    } catch (e) {
      _writeLog('[FAULT-ISOLATED] Request error: $e');
      try {
        ioReq.response.statusCode = 500;
        ioReq.response.write('Internal Server Error: $e');
        await ioReq.response.close();
      } catch (_) {}
    }
  }

  static Future<Uint8List> _readAllBytes(HttpRequest req) async {
    final m = req.method.toUpperCase();
    if ((m == 'GET' || m == 'HEAD') && req.contentLength <= 0) {
      return Uint8List(0);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in req) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static DirectoryWebFileSource? _resolveFrameworkSource(String rootDir) {
    final files = DirectoryWebFileSource(rootDir);
    final cfgEntry =
        files.readFile('quds_web.yaml') ?? files.readFile('quds_web.yml');
    final cfg = QudsWebConfig.resolve(yamlSource: cfgEntry?.text);
    final fwRaw = cfg.frameworkPath;
    if (fwRaw == null || fwRaw.isEmpty) {
      final localFw = Directory(
          '${Directory(rootDir).absolute.path}${Platform.pathSeparator}framework');
      return localFw.existsSync() ? DirectoryWebFileSource(localFw.path) : null;
    }
    final fwDir = Directory(fwRaw).isAbsolute
        ? Directory(fwRaw)
        : Directory(
            '${Directory(rootDir).absolute.path}${Platform.pathSeparator}$fwRaw',
          );
    if (!fwDir.existsSync()) return null;
    return DirectoryWebFileSource(fwDir.path);
  }
}
