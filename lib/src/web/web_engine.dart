/// Core pure-Dart Quds Web Engine (`QudsWebEngine`).
///
/// Features:
/// - Surgical server-side hot-swap cache: replacing any `.quds`, `.qhtml`,
///   `lib/*.quds`, `.env`, or static file updates the next request immediately
///   without rebuilding or restarting the server.
/// - Dual routing: explicit routes in `routes.quds` + file-based routes under
///   `routes/` (or project root) with HTTP verb handlers (`onGet`, `onPost`,
///   `onPut`, `onPatch`, `onDelete`, `handle`) and auto-return JSON/text.
/// - Client-side versioned HTTP caching: `ETag`, `Cache-Control`, automatic
///   `304 Not Modified` on `If-None-Match`, `web.asset(...)` content hashes,
///   and `bumpCacheVersion(...)`.
/// - First-class `QudsWebMode.apiOnly` (pure REST API with JSON errors & CORS).
/// - Layered `.env` / `.env.local` / process environment loading with strict
///   HTTP protection and optional sandbox allowlisting.
/// - Decoupled optional extensibility via [QudsHostModule] and [QudsWebPlugin].
///
/// 100% pure Dart (zero `dart:io` or `dart:ffi` imports).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../interpreter/exceptions.dart';
import '../interpreter/host_bridge.dart';
import '../interpreter/module_loader.dart';
import '../interpreter/policy.dart';
import '../interpreter/session.dart';
import '../interpreter/values.dart';
import '../interpreter/workspace.dart';
import 'env_loader.dart';
import 'live_runtime.dart';
import 'qhtml_transpiler.dart';
import 'web_config.dart';
import 'web_module.dart';
import 'web_plugin.dart';
import 'web_router.dart';
import 'web_types.dart';

/// Cache and request counters exposed by [QudsWebEngine].
class QudsWebCacheStats {
  int totalRequests = 0;
  int cacheHits = 0;
  int cacheMisses = 0;
  int recompiles = 0;
  int notModified304 = 0;

  Map<String, int> toJson() => {
        'totalRequests': totalRequests,
        'cacheHits': cacheHits,
        'cacheMisses': cacheMisses,
        'recompiles': recompiles,
        'notModified304': notModified304,
      };
}

class _CachedTemplateEntry {
  const _CachedTemplateEntry(this.versionStamp, this.qudsSource);
  final String versionStamp;
  final String qudsSource;
}

class _CachedSourceStamp {
  const _CachedSourceStamp(this.versionStamp, this.source);
  final String versionStamp;
  final String source;
}

/// Platform-independent Quds Web request execution engine.
class QudsWebEngine {
  QudsWebEngine({
    required this.files,
    this.frameworkFiles,
    QudsWebConfig? config,
    Map<String, String> systemEnv = const {},
    List<QudsHostModule> hostModules = const [],
    List<QudsWebPlugin> plugins = const [],
    QudsSessionStore? sessionStore,
    QudsWebEventBus? eventBus,
    QudsExecutionPolicy? policy,
    this.modeOverride,
    this.hostOverride,
    this.portOverride,
    this.cacheVersionOverride,
    this.corsOverride,
    this.productionOverride,
    this.sandboxOverride,
    this.workersOverride,
    this.gzipOverride,
    this.securityHeadersOverride,
    this.rateLimitPerMinuteOverride,
    this.maxBodyBytesOverride,
    this.requestTimeoutMsOverride,
    this.trustProxyOverride,
    this.tlsCertPathOverride,
    this.tlsKeyPathOverride,
    this.healthEndpointsOverride,
    this.gracefulShutdownMsOverride,
    this.maxConcurrentRequestsOverride,
    this.backlogOverride,
    this.idleTimeoutSecOverride,
    this.maxMemoryMbOverride,
    this.maxCacheEntriesOverride,
    this.maxSessionsOverride,
    this.sessionTtlMinutesOverride,
    this.maxRateLimitIpsOverride,
    this.gzipMinBytesOverride,
    this.vmMaxStepsOverride,
    this.vmMaxCollectionLengthOverride,
    this.vmMaxStringLengthOverride,
    this.vmMaxCallDepthOverride,
    this.reactivityOverride,
  })  : _systemEnv = Map.unmodifiable(systemEnv),
        _explicitConfig = config,
        _sessionStore = sessionStore ?? QudsSessionStore(),
        eventBus = eventBus ?? QudsWebEventBus(),
        _explicitPolicy = policy {
    _hostModules.addAll(hostModules);
    for (final p in plugins) {
      _plugins.add(p);
      _hostModules.addAll(p.modules);
    }
    _refreshEnvAndConfig();
  }

  final QudsWebFileSource files;
  final QudsWebFileSource? frameworkFiles;
  final Map<String, String> _systemEnv;
  final QudsWebConfig? _explicitConfig;
  final QudsSessionStore _sessionStore;
  final QudsWebEventBus eventBus;
  final QudsExecutionPolicy? _explicitPolicy;

  final QudsWebMode? modeOverride;
  final String? hostOverride;
  final int? portOverride;
  final String? cacheVersionOverride;
  final String? corsOverride;
  final bool? productionOverride;
  final bool? sandboxOverride;
  final int? workersOverride;
  final bool? gzipOverride;
  final bool? securityHeadersOverride;
  final int? rateLimitPerMinuteOverride;
  final int? maxBodyBytesOverride;
  final int? requestTimeoutMsOverride;
  final bool? trustProxyOverride;
  final String? tlsCertPathOverride;
  final String? tlsKeyPathOverride;
  final bool? healthEndpointsOverride;
  final int? gracefulShutdownMsOverride;
  final int? maxConcurrentRequestsOverride;
  final int? backlogOverride;
  final int? idleTimeoutSecOverride;
  final int? maxMemoryMbOverride;
  final int? maxCacheEntriesOverride;
  final int? maxSessionsOverride;
  final int? sessionTtlMinutesOverride;
  final int? maxRateLimitIpsOverride;
  final int? gzipMinBytesOverride;
  final int? vmMaxStepsOverride;
  final int? vmMaxCollectionLengthOverride;
  final int? vmMaxStringLengthOverride;
  final int? vmMaxCallDepthOverride;
  final bool? reactivityOverride;

  final List<QudsHostModule> _hostModules = [];
  final List<QudsWebPlugin> _plugins = [];
  final QudsWebCacheStats stats = QudsWebCacheStats();

  final Map<String, _CachedTemplateEntry> _templateCache = {};
  final Map<String, _CachedSourceStamp> _routeSourceCache = {};
  final QudsSharedCompileCache _compileCache = QudsSharedCompileCache();

  String _envStamp = '';
  String _configStamp = '';
  String _libStamp = '';
  Map<String, String> _libFilesCache = const {};
  String _fwLibStamp = '';
  Map<String, String> _frameworkLibCache = const {};
  String _explicitRoutesStamp = '';
  List<QudsExplicitRouteDef>? _cachedExplicitRoutes;
  QudsExecutionPolicy? _cachedPolicy;
  String _cachedPolicyKey = '';
  QudsWorkspace? _cachedLibWorkspace;
  String _cachedLibWorkspaceStamp = '';
  int _hostModulesVersion = 0;

  late QudsEnvStore _env;
  late QudsWebConfig _config;
  String? _manualCacheVersion;
  bool _pluginsStarted = false;

  QudsWebConfig get config => _config;
  QudsEnvStore get env => _env;

  /// Active client cache version (used in ETags and `web.asset(...)`).
  String get activeCacheVersion => _manualCacheVersion ?? _config.cacheVersion;

  /// Number of active in-memory HTTP sessions in this engine.
  int get activeSessions => _sessionStore.length;

  /// Number of compiled bytecode artifacts cached in RAM in this engine.
  int get cachedArtifacts => _compileCache.length;

  /// Reclaims cached memory aggressively when RSS approaches `maxMemoryMb`.
  void trimMemoryCaches() {
    _compileCache.clear();
    _templateCache.clear();
    _routeSourceCache.clear();
    final halfSessions = _config.maxSessions > 0
        ? (_config.maxSessions ~/ 2).clamp(1, 5000)
        : 500;
    _sessionStore.trim(keepMax: halfSessions);
  }

  /// Re-reads `.env`, `.env.local`, and `quds_web.yaml` only if their file
  /// version stamps changed on disk. Returns `true` when configuration updated.
  bool refreshConfigIfChanged() => _refreshEnvAndConfig();

  /// Registers an optional host module (database, pub package, FFI bridge).
  void registerModule(QudsHostModule module) {
    _hostModules.removeWhere((m) => m.uri == module.uri);
    _hostModules.add(module);
    _hostModulesVersion++;
  }

  /// Registers an optional [QudsWebPlugin].
  void registerPlugin(QudsWebPlugin plugin) {
    _plugins.add(plugin);
    for (final mod in plugin.modules) {
      registerModule(mod);
    }
  }

  /// Bumps the global client cache version so returning clients immediately
  /// receive fresh `200 OK` responses and updated `?v=` static asset URLs.
  void bumpCacheVersion(String newVersion) {
    _manualCacheVersion = newVersion.trim();
  }

  /// Starts all registered plugins (`onStart` hooks).
  Future<void> startPlugins() async {
    if (_pluginsStarted) return;
    _pluginsStarted = true;
    for (final p in _plugins) {
      if (p.onStart != null) {
        await p.onStart!();
      }
    }
  }

  /// Stops all registered plugins (`onStop` hooks).
  Future<void> stopPlugins() async {
    if (!_pluginsStarted) return;
    _pluginsStarted = false;
    for (final p in _plugins.reversed) {
      if (p.onStop != null) {
        await p.onStop!();
      }
    }
  }

  /// Handles a single incoming [QudsWebRequest] in complete isolation.
  Future<QudsWebResponse> handle(QudsWebRequest request) async {
    stats.totalRequests++;
    _refreshEnvAndConfig();
    _refreshLibWorkspace();

    final response = QudsWebResponse(
      contentType: _config.mode == QudsWebMode.apiOnly
          ? 'application/json; charset=utf-8'
          : 'text/html; charset=utf-8',
    );
    response.headers['x-powered-by'] = 'Quds-Web';

    // Apply CORS headers if configured
    final cors = _config.corsOrigin;
    if (cors != null && cors.isNotEmpty) {
      response.headers['access-control-allow-origin'] = cors;
      response.headers['access-control-allow-methods'] =
          'GET, POST, PUT, PATCH, DELETE, OPTIONS, HEAD';
      response.headers['access-control-allow-headers'] =
          'Content-Type, Authorization, X-CSRF-Token, If-None-Match';
      if (request.method == 'OPTIONS') {
        response.statusCode = 204;
        response.setBodyText('', contentType: 'text/plain; charset=utf-8');
        return response;
      }
    }

    // Built-in lightweight client reactivity runtime (/_quds/live.js)
    if (request.path == '/_quds/live.js' &&
        (request.method == 'GET' || request.method == 'HEAD')) {
      return _serveLiveRuntime(request, response);
    }

    // Strict HTTP protection for .env, quds_web.yaml, plugins/, native/, etc.
    if (isProtectedWebPath(request.path)) {
      return _buildNotFound(request, response);
    }

    final sessionData =
        _sessionStore.getOrCreate(request.cookies['QUDS_SESSID']);
    final hadSessionCookie = request.cookies.containsKey('QUDS_SESSID');

    try {
      // 1. Check explicit routes declared in `routes.quds` first
      if (files.exists('routes.quds')) {
        final handled = await _tryHandleExplicitRoutes(
          request,
          response,
          sessionData,
        );
        if (handled) {
          return _finalizeResponse(
            request,
            response,
            sessionData,
            hadSessionCookie,
          );
        }
      }

      // 2. Resolve file-based routes (`routes/` or root) and `public/` assets
      final match = QudsWebRouter.resolveFileRoute(
        request.path,
        files,
        _config,
      );
      if (match == null) {
        return await _buildNotFound(request, response,
            sessionData: sessionData);
      }

      if (match.kind == QudsFileMatchKind.staticAsset) {
        return _serveStaticAsset(request, response, match.filePath);
      }

      final boundReq = request.withRouteParams(match.routeParams);

      // Run `_guard.quds` chain (root -> leaf)
      for (final guardPath in match.guards) {
        final aborted = await _runGuard(
          guardPath,
          boundReq,
          response,
          sessionData,
        );
        if (aborted) {
          return _finalizeResponse(
            boundReq,
            response,
            sessionData,
            hadSessionCookie,
          );
        }
      }

      if (match.kind == QudsFileMatchKind.qudsRoute) {
        await _executeQudsRouteFile(
          match.filePath,
          boundReq,
          response,
          sessionData,
        );
      } else {
        await _executeQhtmlFile(
          match.filePath,
          boundReq,
          response,
          sessionData,
          defaultLayouts: match.layouts,
        );
      }

      return _finalizeResponse(
        boundReq,
        response,
        sessionData,
        hadSessionCookie,
      );
    } on QudsWebAbortSignal catch (abort) {
      response.statusCode = abort.statusCode;
      if (!response.hasExplicitBody && abort.jsonPayload != null) {
        response.setBodyText(
          jsonEncode(abort.jsonPayload),
          contentType: 'application/json; charset=utf-8',
        );
      } else if (!response.hasExplicitBody && abort.message != null) {
        _writeErrorPayload(response, abort.statusCode, abort.message!);
      }
      return _finalizeResponse(
          request, response, sessionData, hadSessionCookie);
    } catch (e, st) {
      return _buildServerError(request, response, e, st);
    }
  }

  bool _refreshEnvAndConfig() {
    final envEntry = files.readFile('.env');
    final envLocalEntry = files.readFile('.env.local');
    final cfgEntry =
        files.readFile('quds_web.yaml') ?? files.readFile('quds_web.yml');

    final newEnvStamp =
        '${envEntry?.versionStamp ?? ''}|${envLocalEntry?.versionStamp ?? ''}';
    final newCfgStamp = cfgEntry?.versionStamp ?? '';

    if (newEnvStamp == _envStamp &&
        newCfgStamp == _configStamp &&
        _envStamp.isNotEmpty) {
      return false;
    }

    final dotEnv = envEntry != null
        ? QudsEnvLoader.parse(envEntry.text, baseEnv: _systemEnv)
        : const <String, String>{};
    final dotEnvLocal = envLocalEntry != null
        ? QudsEnvLoader.parse(
            envLocalEntry.text,
            baseEnv: {..._systemEnv, ...dotEnv},
          )
        : const <String, String>{};

    final rawEnv = QudsEnvStore(
      dotEnv: dotEnv,
      dotEnvLocal: dotEnvLocal,
      systemEnv: _systemEnv,
    );

    if (_explicitConfig != null) {
      _config = _explicitConfig;
    } else {
      _config = QudsWebConfig.resolve(
        yamlSource: cfgEntry?.text,
        env: rawEnv,
        modeOverride: modeOverride,
        hostOverride: hostOverride,
        portOverride: portOverride,
        cacheVersionOverride: cacheVersionOverride,
        corsOverride: corsOverride,
        productionOverride: productionOverride,
        sandboxOverride: sandboxOverride,
        workersOverride: workersOverride,
        gzipOverride: gzipOverride,
        securityHeadersOverride: securityHeadersOverride,
        rateLimitPerMinuteOverride: rateLimitPerMinuteOverride,
        maxBodyBytesOverride: maxBodyBytesOverride,
        requestTimeoutMsOverride: requestTimeoutMsOverride,
        trustProxyOverride: trustProxyOverride,
        tlsCertPathOverride: tlsCertPathOverride,
        tlsKeyPathOverride: tlsKeyPathOverride,
        healthEndpointsOverride: healthEndpointsOverride,
        gracefulShutdownMsOverride: gracefulShutdownMsOverride,
        maxConcurrentRequestsOverride: maxConcurrentRequestsOverride,
        backlogOverride: backlogOverride,
        idleTimeoutSecOverride: idleTimeoutSecOverride,
        maxMemoryMbOverride: maxMemoryMbOverride,
        maxCacheEntriesOverride: maxCacheEntriesOverride,
        maxSessionsOverride: maxSessionsOverride,
        sessionTtlMinutesOverride: sessionTtlMinutesOverride,
        maxRateLimitIpsOverride: maxRateLimitIpsOverride,
        gzipMinBytesOverride: gzipMinBytesOverride,
        vmMaxStepsOverride: vmMaxStepsOverride,
        vmMaxCollectionLengthOverride: vmMaxCollectionLengthOverride,
        vmMaxStringLengthOverride: vmMaxStringLengthOverride,
        vmMaxCallDepthOverride: vmMaxCallDepthOverride,
        reactivityOverride: reactivityOverride,
      );
    }

    final allowedSet = _config.allowedEnv.isNotEmpty
        ? _config.allowedEnv.toSet()
        : (_config.sandbox ? const <String>{} : null);

    _env = QudsEnvStore(
      dotEnv: dotEnv,
      dotEnvLocal: dotEnvLocal,
      systemEnv: _systemEnv,
      allowedVars: allowedSet,
    );

    // Apply live memory/cache/session bounds from .env or quds_web.yaml.
    _compileCache.maxEntries = _config.maxCacheEntries;
    _compileCache.trimToLimit();
    _trimBoundedMap(_templateCache, _config.maxCacheEntries);
    _trimBoundedMap(_routeSourceCache, _config.maxCacheEntries);
    _sessionStore.configure(
      ttl: Duration(minutes: _config.sessionTtlMinutes),
      maxSessions: _config.maxSessions,
    );

    _envStamp = newEnvStamp.isEmpty ? '<none>' : newEnvStamp;
    _configStamp = newCfgStamp;
    return true;
  }

  static void _trimBoundedMap<K, V>(Map<K, V> map, int maxEntries) {
    if (maxEntries <= 0) return;
    while (map.length > maxEntries) {
      map.remove(map.keys.first);
    }
  }

  void _refreshLibWorkspace() {
    final libPaths = files
        .listFiles(prefix: 'lib')
        .where((p) => p.endsWith('.quds'))
        .toList();
    if (libPaths.isEmpty) {
      _libStamp = '';
      _libFilesCache = const {};
    } else {
      final stamps = StringBuffer();
      final map = <String, String>{};
      for (final p in libPaths) {
        final entry = files.readFile(p);
        if (entry != null) {
          stamps
            ..write(p)
            ..write('=')
            ..write(entry.versionStamp)
            ..write(';');
          map[p] = entry.text;
        }
      }
      final combined = stamps.toString();
      if (combined != _libStamp) {
        _libStamp = combined;
        _libFilesCache = Map.unmodifiable(map);
      }
    }

    final fwStamps = StringBuffer();
    final fwMap = <String, String>{};
    if (frameworkFiles != null) {
      for (final p in frameworkFiles!.listFiles(prefix: 'lib')) {
        if (!p.endsWith('.quds')) continue;
        final entry = frameworkFiles!.readFile(p);
        if (entry != null) {
          final aliasKey = 'framework/${p.substring(4)}';
          fwStamps
            ..write(aliasKey)
            ..write('=')
            ..write(entry.versionStamp)
            ..write(';');
          fwMap[aliasKey] = entry.text;
        }
      }
    }
    for (final p in files.listFiles(prefix: 'framework/lib')) {
      if (!p.endsWith('.quds')) continue;
      final entry = files.readFile(p);
      if (entry != null) {
        final aliasKey = 'framework/${p.substring('framework/lib/'.length)}';
        fwStamps
          ..write(aliasKey)
          ..write('=')
          ..write(entry.versionStamp)
          ..write(';');
        fwMap[aliasKey] = entry.text;
      }
    }
    final fwCombined = fwStamps.toString();
    if (fwCombined != _fwLibStamp) {
      _fwLibStamp = fwCombined;
      _frameworkLibCache = Map.unmodifiable(fwMap);
    }
  }

  QudsExecutionPolicy _buildPolicy() {
    if (_explicitPolicy != null) return _explicitPolicy;
    final key =
        '$_envStamp|$_configStamp|$_libStamp|$_fwLibStamp|$_hostModulesVersion';
    if (_cachedPolicy != null && _cachedPolicyKey == key) {
      return _cachedPolicy!;
    }
    final base = _config.sandbox
        ? QudsExecutionPolicy.strictSandbox()
        : QudsExecutionPolicy.scientific();

    final allowedLibs = <String>{
      ...?base.allowedLibraries,
      'quds:web',
      for (final m in _hostModules) m.uri,
      ..._libFilesCache.keys,
      ..._frameworkLibCache.keys,
    };

    final caps = <QudsCapability>[
      ...base.capabilities,
      if (_config.sandbox && _config.allowedEnv.isNotEmpty)
        QudsCapability.systemEnv(allowedVars: _config.allowedEnv),
    ];

    final built = base.copyWith(
      allowImports: true,
      allowedLibraries: allowedLibs,
      capabilities: caps,
      maxSteps: _config.vmMaxSteps,
      maxCollectionLength: _config.vmMaxCollectionLength,
      maxStringLength: _config.vmMaxStringLength,
      maxCallDepth: _config.vmMaxCallDepth,
      timeout: Duration(milliseconds: _config.requestTimeoutMs),
      importResolver: (uri) {
        final direct = _libFilesCache[uri] ?? _frameworkLibCache[uri];
        if (direct != null) {
          return QudsImportProvideSource(direct, fileName: uri);
        }
        return const QudsImportAllow();
      },
    );
    _cachedPolicy = built;
    _cachedPolicyKey = key;
    return built;
  }

  QudsWorkspace? _getLibWorkspace() {
    if (_libFilesCache.isEmpty) return null;
    if (_cachedLibWorkspace != null && _cachedLibWorkspaceStamp == _libStamp) {
      return _cachedLibWorkspace;
    }
    _cachedLibWorkspaceStamp = _libStamp;
    _cachedLibWorkspace = QudsWorkspace(
      name: 'quds_web_app',
      entryPoint: '__entry.quds',
      files: {
        '__entry.quds': '',
        ..._libFilesCache,
      },
    );
    return _cachedLibWorkspace;
  }

  QudsSession _createRequestSession({
    required QudsWebRequest request,
    required QudsWebResponse response,
    required QudsWebSessionData sessionData,
    required List<Object> capturedOutputs,
    QudsWebRouteRegistry? routeRegistry,
    String slotContent = '',
    Map<String, Object?> templateData = const {},
  }) {
    final session = QudsSession(
      policy: _buildPolicy(),
      allowTopLevelRebind: true,
      sharedCompileCache: _compileCache,
    );
    session.events.listen((event) {
      if (event is QudsOutputEvent) {
        capturedOutputs.add(event.output);
      }
    });

    final libWs = _getLibWorkspace();
    if (libWs != null) {
      session.attachWorkspace(libWs);
    }

    final webMod = buildQudsWebModule(
      request: request,
      response: response,
      env: _env,
      sessionData: sessionData,
      cacheVersion: activeCacheVersion,
      sessionOutputs: capturedOutputs,
      routeRegistry: routeRegistry,
      assetResolver: _resolveVersionedAssetUrl,
      includeRenderer: (tplPath, data) => _renderTemplateFragment(
        tplPath,
        request,
        response,
        sessionData,
        data: data,
      ),
      slotContent: slotContent,
      templateData: templateData,
      enforceEnvCapability: _config.sandbox,
      eventBus: eventBus,
    );
    session.registerHostModule(webMod);
    for (final mod in _hostModules) {
      session.registerHostModule(mod);
    }
    return session;
  }

  String _resolveVersionedAssetUrl(String rawAssetPath) {
    final normalized =
        rawAssetPath.startsWith('/') ? rawAssetPath : '/$rawAssetPath';
    final filePath =
        QudsWebRouter.resolvePublicAssetFile(normalized, files, _config);
    if (filePath == null) {
      return '$normalized?v=$activeCacheVersion';
    }
    final entry = files.readFile(filePath);
    if (entry == null) {
      return '$normalized?v=$activeCacheVersion';
    }
    final digest =
        fnv1aHex('$activeCacheVersion:${fnv1aBytesHex(entry.rawBytes)}')
            .substring(0, 8);
    return '$normalized?v=$digest';
  }

  ({String source, bool cacheHit}) _getCachedQudsSource(String filePath) {
    final entry = files.readFile(filePath);
    if (entry == null) {
      throw StateError('Route file not found: $filePath');
    }
    final cached = _routeSourceCache[filePath];
    if (cached != null && cached.versionStamp == entry.versionStamp) {
      stats.cacheHits++;
      return (source: cached.source, cacheHit: true);
    }
    stats.cacheMisses++;
    if (cached != null) stats.recompiles++;
    final text = entry.text;
    _routeSourceCache.remove(filePath);
    _routeSourceCache[filePath] = _CachedSourceStamp(entry.versionStamp, text);
    _trimBoundedMap(_routeSourceCache, _config.maxCacheEntries);
    return (source: text, cacheHit: false);
  }

  ({String qudsSource, bool cacheHit}) _getCachedQhtmlSource(String filePath) {
    QudsWebFileEntry? entry;
    if (filePath.startsWith('@framework/')) {
      final sub = filePath.substring('@framework/'.length);
      entry = frameworkFiles?.readFile(sub) ?? files.readFile('framework/$sub');
    } else {
      entry = files.readFile(filePath);
    }
    if (entry == null) {
      throw StateError('Template file not found: $filePath');
    }
    final cached = _templateCache[filePath];
    if (cached != null && cached.versionStamp == entry.versionStamp) {
      stats.cacheHits++;
      return (qudsSource: cached.qudsSource, cacheHit: true);
    }
    stats.cacheMisses++;
    if (cached != null) stats.recompiles++;
    final transpiled = QudsQhtmlTranspiler.transpile(
      entry.text,
      filePath: filePath,
    );
    _templateCache.remove(filePath);
    _templateCache[filePath] =
        _CachedTemplateEntry(entry.versionStamp, transpiled.qudsSource);
    _trimBoundedMap(_templateCache, _config.maxCacheEntries);
    return (qudsSource: transpiled.qudsSource, cacheHit: false);
  }

  Future<bool> _tryHandleExplicitRoutes(
    QudsWebRequest request,
    QudsWebResponse response,
    QudsWebSessionData sessionData,
  ) async {
    final entry = files.readFile('routes.quds');
    if (entry == null) return false;

    // Discover & cache explicit route patterns ONCE per routes.quds versionStamp!
    // Unmatched pages (/, /patients, /css/portal.css, ...) then skip routes.quds
    // in <0.01ms without spinning up any QudsSession.
    if (_cachedExplicitRoutes == null ||
        _explicitRoutesStamp != entry.versionStamp) {
      final cached = _getCachedQudsSource('routes.quds');
      final registry = QudsWebRouteRegistry();
      final outputs = <Object>[];
      final probeSession = _createRequestSession(
        request: request,
        response: response,
        sessionData: sessionData,
        capturedOutputs: outputs,
        routeRegistry: registry,
      );
      try {
        final initRes = await probeSession.run(
          cached.source,
          file: 'routes.quds',
          resetVizQuota: false,
        );
        if (!initRes.succeeded) {
          if (initRes.error is QudsWebAbortSignal) {
            throw initRes.error!;
          }
          throw StateError('Error in routes.quds: ${initRes.error}');
        }
        _cachedExplicitRoutes = List.unmodifiable(registry.routes);
        _explicitRoutesStamp = entry.versionStamp;
      } finally {
        await probeSession.dispose();
      }
    }

    int routeSpecificity(String pattern) {
      final segs = pattern.split('/').where((s) => s.isNotEmpty);
      var score = 0;
      for (final s in segs) {
        if (s.startsWith('*') || s.startsWith('[...')) {
          score += 10;
        } else if (s.startsWith(':') ||
            (s.startsWith('[') && s.endsWith(']'))) {
          score += 50;
        } else {
          score += 100;
        }
      }
      return score;
    }

    final pathMatches = <({
      QudsExplicitRouteDef def,
      Map<String, String> params,
      int score,
    })>[];
    for (final def in _cachedExplicitRoutes!) {
      final params = def.matchPath(request.path);
      if (params == null) continue;
      pathMatches.add((
        def: def,
        params: params,
        score: routeSpecificity(def.pattern),
      ));
    }

    QudsExplicitRouteDef? matchedRoute;
    Map<String, String>? matchedParams;
    final allowedMethodsForBestPath = <String>{};

    if (pathMatches.isNotEmpty) {
      pathMatches.sort((a, b) => b.score.compareTo(a.score));
      final bestScore = pathMatches.first.score;
      for (final m in pathMatches) {
        if (m.score < bestScore) break;
        if (m.def.method == '*') {
          matchedRoute ??= m.def;
          matchedParams ??= m.params;
        } else {
          allowedMethodsForBestPath.add(m.def.method);
          if (m.def.method == request.method && matchedRoute == null) {
            matchedRoute = m.def;
            matchedParams = m.params;
          }
        }
      }
    }

    if (matchedRoute == null) {
      if (allowedMethodsForBestPath.isNotEmpty) {
        final allowList = allowedMethodsForBestPath.toList()..sort();
        response.statusCode = 405;
        response.headers['allow'] = allowList.join(', ');
        _writeErrorPayload(
          response,
          405,
          'Method ${request.method} not allowed for ${request.path}. Allowed: ${allowList.join(', ')}',
        );
        return true;
      }
      return false;
    }

    final cached = _getCachedQudsSource('routes.quds');
    final boundReq = request.withRouteParams(matchedParams ?? const {});
    final execRegistry = QudsWebRouteRegistry();
    final execOutputs = <Object>[];
    final execSession = _createRequestSession(
      request: boundReq,
      response: response,
      sessionData: sessionData,
      capturedOutputs: execOutputs,
      routeRegistry: execRegistry,
    );

    try {
      final loadRes = await execSession.run(
        cached.source,
        file: 'routes.quds',
        resetVizQuota: false,
      );
      if (!loadRes.succeeded) {
        if (loadRes.error is QudsWebAbortSignal) throw loadRes.error!;
        throw StateError('Error in routes.quds: ${loadRes.error}');
      }

      // Find the corresponding handler in execRegistry
      QudsExplicitRouteDef? liveRoute;
      for (final def in execRegistry.routes) {
        if (def.pattern == matchedRoute.pattern &&
            (def.method == boundReq.method || def.method == '*')) {
          liveRoute = def;
          break;
        }
      }
      if (liveRoute == null) return false;

      response.headers['x-quds-cache'] = cached.cacheHit ? 'HIT' : 'MISS';

      final webMod = buildQudsWebModule(
        request: boundReq,
        response: response,
        env: _env,
        sessionData: sessionData,
        cacheVersion: activeCacheVersion,
        sessionOutputs: execOutputs,
        assetResolver: _resolveVersionedAssetUrl,
        includeRenderer: (tplPath, data) => _renderTemplateFragment(
          tplPath,
          boundReq,
          response,
          sessionData,
          data: data,
        ),
        enforceEnvCapability: _config.sandbox,
        eventBus: eventBus,
      );

      execSession.setVariable('__web_handler', liveRoute.handler);
      execSession.setVariable('__web_req', webMod.exports['req']);
      execSession.setVariable('__web_res', webMod.exports['res']);

      final callRes = await execSession.run(
        '__web_handler(__web_req, __web_res)',
        file: 'routes.quds::${liveRoute.method} ${liveRoute.pattern}',
        resetVizQuota: false,
      );
      execOutputs.addAll(callRes.outputs);

      if (!callRes.succeeded) {
        if (callRes.error is QudsWebAbortSignal) {
          throw callRes.error!;
        }
        if (response.aborted) return true;
        throw StateError('${callRes.error}');
      }

      _applyAutoReturn(callRes.value, response);
      return true;
    } finally {
      await execSession.dispose();
    }
  }

  Future<bool> _runGuard(
    String guardPath,
    QudsWebRequest request,
    QudsWebResponse response,
    QudsWebSessionData sessionData,
  ) async {
    final cached = _getCachedQudsSource(guardPath);
    final outputs = <Object>[];
    final session = _createRequestSession(
      request: request,
      response: response,
      sessionData: sessionData,
      capturedOutputs: outputs,
    );
    try {
      final res = await session.run(
        cached.source,
        file: guardPath,
        resetVizQuota: false,
      );
      if (!res.succeeded) {
        if (res.error is QudsWebAbortSignal) {
          throw res.error!;
        }
        if (response.aborted) return true;
        throw StateError('Guard error in $guardPath: ${res.error}');
      }
      // Invoke `onRequest(req, res)`, `middleware(req, res)`, or `guard(req, res)` if defined.
      String? hookName;
      for (final candidate in const ['onRequest', 'middleware', 'guard']) {
        if (session.getVariable(candidate) is QudsCallable) {
          hookName = candidate;
          break;
        }
      }
      if (hookName != null) {
        final webMod = buildQudsWebModule(
          request: request,
          response: response,
          env: _env,
          sessionData: sessionData,
          cacheVersion: activeCacheVersion,
          sessionOutputs: outputs,
          assetResolver: _resolveVersionedAssetUrl,
          enforceEnvCapability: _config.sandbox,
          eventBus: eventBus,
        );
        session.setVariable('__web_req', webMod.exports['req']);
        session.setVariable('__web_res', webMod.exports['res']);
        final callRes = await session.run(
          '$hookName(__web_req, __web_res)',
          file: '$guardPath::$hookName',
          resetVizQuota: false,
        );
        if (!callRes.succeeded) {
          if (callRes.error is QudsWebAbortSignal) throw callRes.error!;
          if (response.aborted) return true;
          throw StateError(
              'Middleware/guard error in $guardPath: ${callRes.error}');
        }
        if (callRes.value == false) {
          if (!response.hasExplicitBody) {
            response.statusCode = 403;
            _writeErrorPayload(response, 403, 'Forbidden by route guard.');
          }
          return true;
        }
      }
      return response.aborted;
    } finally {
      await session.dispose();
    }
  }

  Future<void> _executeQudsRouteFile(
    String filePath,
    QudsWebRequest request,
    QudsWebResponse response,
    QudsWebSessionData sessionData,
  ) async {
    final cached = _getCachedQudsSource(filePath);
    response.headers['x-quds-cache'] = cached.cacheHit ? 'HIT' : 'MISS';

    final outputs = <Object>[];
    final session = _createRequestSession(
      request: request,
      response: response,
      sessionData: sessionData,
      capturedOutputs: outputs,
    );

    try {
      final initRes = await session.run(
        cached.source,
        file: filePath,
        resetVizQuota: false,
      );
      outputs.addAll(initRes.outputs);
      if (!initRes.succeeded) {
        if (initRes.error is QudsWebAbortSignal) throw initRes.error!;
        if (response.aborted) return;
        throw StateError('Error in $filePath: ${initRes.error}');
      }

      const verbMap = {
        'GET': 'onGet',
        'POST': 'onPost',
        'PUT': 'onPut',
        'PATCH': 'onPatch',
        'DELETE': 'onDelete',
        'HEAD': 'onHead',
        'OPTIONS': 'onOptions',
      };

      final definedVerbs = <String, String>{};
      for (final e in verbMap.entries) {
        final v = session.getVariable(e.value);
        if (v is QudsCallable) {
          definedVerbs[e.key] = e.value;
        }
      }
      final fallbackHandle = session.getVariable('handle');

      if (definedVerbs.isNotEmpty || fallbackHandle is QudsCallable) {
        final targetFnName = definedVerbs[request.method] ??
            (request.method == 'HEAD' ? definedVerbs['GET'] : null) ??
            (fallbackHandle is QudsCallable ? 'handle' : null);

        if (targetFnName == null) {
          final allowed = definedVerbs.keys.toList()..sort();
          response.statusCode = 405;
          response.headers['allow'] = allowed.join(', ');
          _writeErrorPayload(
            response,
            405,
            'Method ${request.method} not allowed for ${request.path}. Allowed: ${allowed.join(', ')}',
          );
          return;
        }

        final webMod = buildQudsWebModule(
          request: request,
          response: response,
          env: _env,
          sessionData: sessionData,
          cacheVersion: activeCacheVersion,
          sessionOutputs: outputs,
          assetResolver: _resolveVersionedAssetUrl,
          includeRenderer: (tplPath, data) => _renderTemplateFragment(
            tplPath,
            request,
            response,
            sessionData,
            data: data,
          ),
          enforceEnvCapability: _config.sandbox,
          eventBus: eventBus,
        );
        session.setVariable('__web_req', webMod.exports['req']);
        session.setVariable('__web_res', webMod.exports['res']);

        final callRes = await session.run(
          '$targetFnName(__web_req, __web_res)',
          file: '$filePath::$targetFnName',
          resetVizQuota: false,
        );
        outputs.addAll(callRes.outputs);
        if (!callRes.succeeded) {
          if (callRes.error is QudsWebAbortSignal) throw callRes.error!;
          if (response.aborted) return;
          throw StateError(
              'Error in $filePath::$targetFnName: ${callRes.error}');
        }
        _applyAutoReturn(callRes.value, response);
      } else {
        _applyAutoReturn(initRes.value, response);
      }
    } finally {
      await session.dispose();
    }
  }

  Future<void> _executeQhtmlFile(
    String filePath,
    QudsWebRequest request,
    QudsWebResponse response,
    QudsWebSessionData sessionData, {
    List<String> defaultLayouts = const [],
  }) async {
    final cached = _getCachedQhtmlSource(filePath);
    response.headers['x-quds-cache'] = cached.cacheHit ? 'HIT' : 'MISS';

    final outputs = <Object>[];
    final session = _createRequestSession(
      request: request,
      response: response,
      sessionData: sessionData,
      capturedOutputs: outputs,
    );

    try {
      final res = await session.run(
        cached.qudsSource,
        file: filePath,
        resetVizQuota: false,
      );
      outputs.addAll(res.outputs);
      if (!res.succeeded) {
        if (res.error is QudsWebAbortSignal) throw res.error!;
        if (response.aborted) return;
        throw StateError('Template error in $filePath: ${res.error}');
      }
    } finally {
      await session.dispose();
    }

    if (response.aborted) return;

    // Skip outer layout wrapping when:
    // - explicitly disabled via `web.layout("none")` / `web.layout("")`
    // - client requested a layout-free partial fragment (`X-Quds-Fragment: 1`)
    if (response.layoutPath == 'none' ||
        response.layoutPath == '' ||
        request.isFragmentOnly) {
      return;
    }

    final layoutsToApply = response.layoutPath != null
        ? [_resolveTemplatePath(response.layoutPath!)]
        : defaultLayouts;

    var currentHtml = response.bodyText;
    for (final layoutFile in layoutsToApply) {
      if (!files.exists(layoutFile)) continue;
      currentHtml = await _renderTemplateFragment(
        layoutFile,
        request,
        response,
        sessionData,
        slotContent: currentHtml,
        data: response.layoutData,
      );
    }

    if (layoutsToApply.isNotEmpty) {
      response.setBodyText(
        currentHtml,
        contentType: 'text/html; charset=utf-8',
      );
    }
  }

  Future<String> _renderTemplateFragment(
    String rawPath,
    QudsWebRequest request,
    QudsWebResponse parentResponse,
    QudsWebSessionData sessionData, {
    String slotContent = '',
    Map<String, Object?> data = const {},
  }) async {
    final resolved = _resolveTemplatePath(rawPath);
    final cached = _getCachedQhtmlSource(resolved);
    final fragRes = QudsWebResponse();
    final outputs = <Object>[];
    final session = _createRequestSession(
      request: request,
      response: fragRes,
      sessionData: sessionData,
      capturedOutputs: outputs,
      slotContent: slotContent,
      templateData: data,
    );
    try {
      for (final e in data.entries) {
        session.setVariable(e.key, e.value);
      }
      final runRes = await session.run(
        cached.qudsSource,
        file: resolved,
        resetVizQuota: false,
      );
      if (!runRes.succeeded) {
        if (runRes.error is QudsWebAbortSignal) throw runRes.error!;
        throw StateError('Template error in $resolved: ${runRes.error}');
      }
      // Propagate any headers/cache/reactivity directives set inside layout
      parentResponse.headers.addAll(fragRes.headers);
      if (fragRes.cacheDirective != null &&
          parentResponse.cacheDirective == null) {
        parentResponse.cacheDirective = fragRes.cacheDirective;
      }
      if (fragRes.reactivityOverride != null &&
          parentResponse.reactivityOverride == null) {
        parentResponse.reactivityOverride = fragRes.reactivityOverride;
      }
      return fragRes.bodyText;
    } finally {
      await session.dispose();
    }
  }

  String _resolveTemplatePath(String rawPath) {
    if (rawPath.startsWith('@framework/')) return rawPath;
    final clean = rawPath.replaceFirst(RegExp(r'^/+'), '');
    if (files.exists(clean)) return clean;
    if (files.exists('app/$clean')) return 'app/$clean';
    if (files.exists('routes/$clean')) return 'routes/$clean';
    if (files.exists('templates/$clean')) return 'templates/$clean';
    if (frameworkFiles != null && frameworkFiles!.exists(clean)) {
      return '@framework/$clean';
    }
    return clean;
  }

  QudsWebResponse _serveLiveRuntime(
    QudsWebRequest request,
    QudsWebResponse response,
  ) {
    final bytes = Uint8List.fromList(utf8.encode(qudsLiveRuntimeJs));
    final hash = fnv1aBytesHex(bytes);
    final etag = 'W/"$activeCacheVersion-live-$hash"';
    response.etag = etag;
    response.headers['etag'] = etag;
    response.headers['x-quds-cache-version'] = activeCacheVersion;
    response.headers['cache-control'] = 'public, max-age=31536000, immutable';
    if (_matchesIfNoneMatch(request, etag)) {
      stats.notModified304++;
      response.statusCode = 304;
      response.binaryBody = Uint8List(0);
      response.bodyBuffer.clear();
      return response;
    }
    response.setBodyBytes(
      request.method == 'HEAD' ? Uint8List(0) : bytes,
      contentType: 'application/javascript; charset=utf-8',
    );
    return response;
  }

  QudsWebResponse _serveStaticAsset(
    QudsWebRequest request,
    QudsWebResponse response,
    String filePath,
  ) {
    final entry = files.readFile(filePath);
    if (entry == null) {
      response.statusCode = 404;
      _writeErrorPayload(response, 404, 'Not Found');
      return response;
    }
    final bytes = entry.rawBytes;
    final hash = fnv1aBytesHex(bytes);
    final etag = 'W/"$activeCacheVersion-$hash"';
    final hasVersionQuery = request.queryParams.containsKey('v') &&
        (request.queryParams['v']?.isNotEmpty ?? false);

    response.etag = etag;
    response.headers['etag'] = etag;
    response.headers['x-quds-cache-version'] = activeCacheVersion;
    response.headers['cache-control'] = hasVersionQuery
        ? 'public, max-age=31536000, immutable'
        : 'public, max-age=300';

    if (_matchesIfNoneMatch(request, etag)) {
      stats.notModified304++;
      response.statusCode = 304;
      response.binaryBody = Uint8List(0);
      response.bodyBuffer.clear();
      return response;
    }

    response.setBodyBytes(
      bytes,
      contentType: QudsWebRouter.mimeTypeFor(filePath),
    );
    return response;
  }

  QudsWebResponse _finalizeResponse(
    QudsWebRequest request,
    QudsWebResponse response,
    QudsWebSessionData sessionData,
    bool hadSessionCookie,
  ) {
    if (sessionData.dirty && !hadSessionCookie) {
      response.setCookies.add(QudsWebCookie(
        name: 'QUDS_SESSID',
        value: sessionData.id,
        httpOnly: true,
        sameSite: 'Lax',
      ));
    }

    // Opt-out client reactivity injection (default: config.reactivity = true).
    // Disabled cleanly via `reactivity: false`, `QUDS_REACTIVITY=false`,
    // `res.reactivity(false)`, apiOnly mode, or partial/SSE/WS requests.
    final effectiveReactivity =
        response.reactivityOverride ?? _config.reactivity;
    if (effectiveReactivity &&
        _config.mode != QudsWebMode.apiOnly &&
        response.statusCode == 200 &&
        response.realtimeSpec == null &&
        !request.isPartial &&
        response.binaryBody == null &&
        response.contentType.toLowerCase().contains('text/html')) {
      final html = response.bodyText;
      final injected =
          injectQudsLiveScript(html, cacheVersion: activeCacheVersion);
      if (injected != html) {
        response.setBodyText(injected, contentType: response.contentType);
      }
    }

    // Apply client-side versioned HTTP caching (ETag + Cache-Control + 304)
    final directive = response.cacheDirective;
    final effectiveVersion = directive?.version ?? activeCacheVersion;
    response.headers['x-quds-cache-version'] = effectiveVersion;

    if (directive != null) {
      response.headers['cache-control'] = directive.toHeaderValue();
    }

    final cacheableMethod = request.method == 'GET' || request.method == 'HEAD';
    final shouldEtag = cacheableMethod &&
        response.statusCode == 200 &&
        (directive == null || !directive.noStore) &&
        (directive != null || response.etag != null);

    if (shouldEtag) {
      final bodyBytes = response.buildBodyBytes();
      final computedTag =
          response.etag ?? 'W/"$effectiveVersion-${fnv1aBytesHex(bodyBytes)}"';
      final normalizedTag =
          (computedTag.startsWith('"') || computedTag.startsWith('W/"'))
              ? computedTag
              : '"$effectiveVersion-$computedTag"';
      response.etag = normalizedTag;
      response.headers['etag'] = normalizedTag;

      if (_matchesIfNoneMatch(request, normalizedTag)) {
        stats.notModified304++;
        response.statusCode = 304;
        response.binaryBody = Uint8List(0);
        response.bodyBuffer.clear();
      }
    }

    if (request.method == 'HEAD') {
      response.binaryBody = Uint8List(0);
      response.bodyBuffer.clear();
    }

    return response;
  }

  bool _matchesIfNoneMatch(QudsWebRequest request, String etag) {
    final inm = request.header('if-none-match');
    if (inm == null || inm.trim().isEmpty) return false;
    final cleanTarget = etag.replaceFirst(RegExp(r'^W/'), '').trim();
    for (final part in inm.split(',')) {
      final candidate = part.trim();
      if (candidate == '*') return true;
      if (candidate == etag) return true;
      if (candidate.replaceFirst(RegExp(r'^W/'), '').trim() == cleanTarget) {
        return true;
      }
    }
    return false;
  }

  void _applyAutoReturn(Object? value, QudsWebResponse response) {
    if (response.hasExplicitBody || response.aborted || value == null) return;
    if (value is Map || value is List) {
      response.setBodyText(
        jsonEncode(_jsonSafeValue(value)),
        contentType: 'application/json; charset=utf-8',
      );
      return;
    }
    if (value is String) {
      final isHtml = _config.mode != QudsWebMode.apiOnly &&
          (value.trimLeft().startsWith('<'));
      response.setBodyText(
        value,
        contentType:
            isHtml ? 'text/html; charset=utf-8' : 'text/plain; charset=utf-8',
      );
      return;
    }
    response.setBodyText(
      jsonEncode(_jsonSafeValue(value)),
      contentType: 'application/json; charset=utf-8',
    );
  }

  Future<QudsWebResponse> _buildNotFound(
    QudsWebRequest request,
    QudsWebResponse response, {
    QudsWebSessionData? sessionData,
  }) async {
    response.statusCode = 404;
    if (_config.mode != QudsWebMode.apiOnly && !request.isJson) {
      final custom404 = files.exists('app/404.qhtml')
          ? 'app/404.qhtml'
          : (files.exists('routes/404.qhtml')
              ? 'routes/404.qhtml'
              : (files.exists('404.qhtml') ? '404.qhtml' : null));
      if (custom404 != null && sessionData != null) {
        try {
          await _executeQhtmlFile(custom404, request, response, sessionData);
          return response;
        } catch (_) {
          // Fall through to default 404
        }
      }
    }
    _writeErrorPayload(response, 404, 'Not Found: ${request.path}');
    return response;
  }

  QudsWebResponse _buildServerError(
    QudsWebRequest request,
    QudsWebResponse response,
    Object error,
    StackTrace stackTrace,
  ) {
    response.statusCode = 500;
    final isPolicy = error is QudsPolicyViolationException;
    final detail = _config.production
        ? 'Internal Server Error'
        : (isPolicy ? 'Sandbox policy violation: $error' : '$error');
    _writeErrorPayload(response, 500, detail);
    return response;
  }

  void _writeErrorPayload(
    QudsWebResponse response,
    int status,
    String message,
  ) {
    if (_config.mode == QudsWebMode.apiOnly ||
        response.contentType.contains('application/json')) {
      response.setBodyText(
        jsonEncode({'error': message, 'status': status}),
        contentType: 'application/json; charset=utf-8',
      );
    } else {
      response.setBodyText(
        '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"/>'
        '<title>$status</title><style>body{font-family:system-ui,sans-serif;'
        'background:#0b1120;color:#e2e8f0;padding:40px;line-height:1.6}'
        '.box{max-width:640px;margin:0 auto;background:#111c33;border:1px solid #1e293b;'
        'border-radius:14px;padding:24px}h1{margin:0 0 8px;color:#f43f5e}'
        'pre{white-space:pre-wrap;color:#cbd5e1;font-size:13px}</style></head>'
        '<body><div class="box"><h1>HTTP $status</h1>'
        '<pre>${escapeHtml(message)}</pre></div></body></html>',
        contentType: 'text/html; charset=utf-8',
      );
    }
  }
}

Object? _jsonSafeValue(Object? value) {
  if (value == null || value is bool || value is num || value is String) {
    return value;
  }
  if (value is List) return [for (final v in value) _jsonSafeValue(v)];
  if (value is Map) {
    return {for (final e in value.entries) '${e.key}': _jsonSafeValue(e.value)};
  }
  if (value is QudsInstance) {
    return {
      for (final e in value.fields.entries) e.key: _jsonSafeValue(e.value),
    };
  }
  return value.toString();
}
