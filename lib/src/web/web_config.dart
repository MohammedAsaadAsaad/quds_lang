/// Declarative configuration (`quds_web.yaml` + `.env` + CLI overrides)
/// for Quds Web Engine, including zero-Dart declarative native FFI library
/// specifications.
///
/// 100% pure Dart (zero `dart:io` or `dart:ffi` imports).
library;

import 'env_loader.dart';

/// Operating mode of [QudsWebEngine].
enum QudsWebMode {
  /// Full website + templates (`.qhtml`) + static files + API endpoints.
  full,

  /// Pure REST API mode: disables HTML template rendering, guarantees JSON
  /// responses and JSON error payloads (`400`/`404`/`405`/`500`).
  apiOnly,
}

/// Signature metadata for one C/Rust function exposed via declarative FFI.
///
/// Format: `"returnType(argType1, argType2, ...)"`
/// Supported types: `void`, `int32`, `int64`, `double`, `utf8`.
class QudsNativeFunctionSpec {
  const QudsNativeFunctionSpec({
    required this.name,
    required this.symbol,
    required this.returnType,
    required this.paramTypes,
  });

  final String name;
  final String symbol;
  final String returnType;
  final List<String> paramTypes;

  static QudsNativeFunctionSpec parse(String name, String rawSpec) {
    final trimmed = rawSpec.trim();
    // Optional explicit C symbol syntax: "c_sym: double(int32, int32)"
    var symbol = name;
    var sig = trimmed;
    final colonIdx = trimmed.indexOf(':');
    if (colonIdx > 0 && !trimmed.substring(0, colonIdx).contains('(')) {
      symbol = trimmed.substring(0, colonIdx).trim();
      sig = trimmed.substring(colonIdx + 1).trim();
    }

    final match = RegExp(r'^([A-Za-z0-9_]+)\s*\(([^)]*)\)$').firstMatch(sig);
    if (match == null) {
      throw FormatException(
        'Invalid native function signature for "$name": "$rawSpec". '
        'Expected format like "double(int32, int32)".',
      );
    }
    final ret = _normalizeType(match.group(1)!);
    final rawArgs = match.group(2)!.trim();
    final params = rawArgs.isEmpty
        ? const <String>[]
        : rawArgs
            .split(',')
            .map((a) => _normalizeType(a.trim()))
            .where((a) => a != 'void')
            .toList(growable: false);
    return QudsNativeFunctionSpec(
      name: name,
      symbol: symbol,
      returnType: ret,
      paramTypes: params,
    );
  }

  static String _normalizeType(String raw) {
    final t = raw.trim().toLowerCase();
    return switch (t) {
      'void' => 'void',
      'int' || 'int32' || 'i32' => 'int32',
      'int64' || 'i64' || 'long' => 'int64',
      'double' || 'f64' || 'float64' => 'double',
      'utf8' || 'string' || 'cstring' || 'char*' => 'utf8',
      _ => throw FormatException('Unsupported native FFI type "$raw".'),
    };
  }
}

/// Declarative specification for one native shared library under `native:`.
class QudsNativeLibrarySpec {
  const QudsNativeLibrarySpec({
    required this.name,
    this.defaultPath,
    this.linuxPath,
    this.macosPath,
    this.windowsPath,
    this.functions = const {},
  });

  final String name;
  final String? defaultPath;
  final String? linuxPath;
  final String? macosPath;
  final String? windowsPath;
  final Map<String, QudsNativeFunctionSpec> functions;

  String? pathForPlatform(String os) => switch (os) {
        'linux' => linuxPath ?? defaultPath,
        'macos' => macosPath ?? defaultPath,
        'windows' => windowsPath ?? defaultPath,
        _ => defaultPath ?? linuxPath ?? macosPath ?? windowsPath,
      };
}

/// Execution schedule for a project's `startup` hook.
enum QudsStartupMode {
  /// Runs automatically only once on the first server start (tracked in `.quds_web/startup_state.json`).
  once,

  /// Runs automatically on every server start.
  everyBoot,

  /// Never runs automatically on boot; runs only when triggered via CLI, Panel API, or Quds Web Control.
  manual,
}

/// Declarative project `startup:` configuration in `quds_web.yaml`.
class QudsWebStartupConfig {
  const QudsWebStartupConfig({
    this.mode = QudsStartupMode.once,
    this.script,
    this.commands = const [],
    this.failFast = true,
    this.timeoutSec = 120,
    this.explicitlyConfigured = false,
  });

  final QudsStartupMode mode;
  final String? script;
  final List<String> commands;
  final bool failFast;
  final int timeoutSec;
  final bool explicitlyConfigured;

  bool get hasActions =>
      (script != null && script!.trim().isNotEmpty) || commands.isNotEmpty;

  String get modeWireName => switch (mode) {
        QudsStartupMode.once => 'once',
        QudsStartupMode.everyBoot => 'every_boot',
        QudsStartupMode.manual => 'manual',
      };

  static QudsStartupMode parseMode(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    return switch (s) {
      'every_boot' ||
      'everyboot' ||
      'always' ||
      'boot' =>
        QudsStartupMode.everyBoot,
      'manual' || 'never' || 'off' || 'disabled' => QudsStartupMode.manual,
      _ => QudsStartupMode.once,
    };
  }

  Map<String, Object?> toJson() => {
        'mode': modeWireName,
        'script': script,
        'commands': commands,
        'failFast': failFast,
        'timeoutSec': timeoutSec,
        'configured': hasActions,
      };

  static QudsWebStartupConfig parseFromYaml(Object? raw) {
    if (raw == null) return const QudsWebStartupConfig();
    if (raw is String && raw.trim().isNotEmpty) {
      final trimmed = raw.trim();
      if (trimmed.endsWith('.quds')) {
        return QudsWebStartupConfig(
          script: trimmed,
          explicitlyConfigured: true,
        );
      }
      return QudsWebStartupConfig(
        commands: [trimmed],
        explicitlyConfigured: true,
      );
    }
    if (raw is List) {
      final cmds = [
        for (final item in raw)
          if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
      ];
      return QudsWebStartupConfig(
        commands: List.unmodifiable(cmds),
        explicitlyConfigured: cmds.isNotEmpty,
      );
    }
    if (raw is! Map) return const QudsWebStartupConfig();

    final map = raw.cast<Object?, Object?>();
    final mode = parseMode(map['mode']);
    final rawScript = map['script']?.toString().trim();
    final script = (rawScript == null || rawScript.isEmpty) ? null : rawScript;

    final cmds = <String>[];
    final rawCommands = map['commands'];
    if (rawCommands is List) {
      for (final item in rawCommands) {
        final s = item?.toString().trim() ?? '';
        if (s.isNotEmpty) cmds.add(s);
      }
    } else if (rawCommands is String && rawCommands.trim().isNotEmpty) {
      cmds.add(rawCommands.trim());
    }

    final rawFailFast = map['fail_fast'] ?? map['failFast'];
    var failFast = true;
    if (rawFailFast is bool) {
      failFast = rawFailFast;
    } else if (rawFailFast != null) {
      final s = rawFailFast.toString().trim().toLowerCase();
      if (s == 'false' || s == '0' || s == 'no') failFast = false;
    }

    final rawTimeout = map['timeout_sec'] ?? map['timeoutSec'];
    final timeoutSec = (rawTimeout is int
            ? rawTimeout
            : int.tryParse(rawTimeout?.toString().trim() ?? '')) ??
        120;

    return QudsWebStartupConfig(
      mode: mode,
      script: script,
      commands: List.unmodifiable(cmds),
      failFast: failFast,
      timeoutSec: timeoutSec.clamp(5, 600),
      explicitlyConfigured: true,
    );
  }
}

/// Complete resolved configuration for a Quds Web project.
class QudsWebConfig {
  const QudsWebConfig({
    this.mode = QudsWebMode.full,
    this.host = '127.0.0.1',
    this.port = 8080,
    this.cacheVersion = 'v1',
    this.corsOrigin,
    this.production = false,
    this.sandbox = false,
    this.allowedEnv = const [],
    this.routesDir,
    this.publicDir = 'public',
    this.frameworkPath,
    this.nativeLibraries = const {},
    this.startup = const QudsWebStartupConfig(),
    this.workers = 1,
    this.gzip = true,
    this.securityHeaders = false,
    this.rateLimitPerMinute = 0,
    this.maxBodyBytes = 10 * 1024 * 1024,
    this.requestTimeoutMs = 30000,
    this.trustProxy = false,
    this.tlsCertPath,
    this.tlsKeyPath,
    this.healthEndpoints = true,
    this.gracefulShutdownMs = 5000,
    this.maxConcurrentRequests = 256,
    this.backlog = 128,
    this.idleTimeoutSec = 60,
    this.maxMemoryMb = 0,
    this.maxCacheEntries = 500,
    this.maxSessions = 10000,
    this.sessionTtlMinutes = 60,
    this.maxRateLimitIps = 4096,
    this.gzipMinBytes = 1024,
    this.vmMaxSteps = 500000,
    this.vmMaxCollectionLength = 50000,
    this.vmMaxStringLength = 2000000,
    this.vmMaxCallDepth = 128,
    this.reactivity = true,
  });

  final QudsWebMode mode;
  final String host;
  final int port;
  final String cacheVersion;
  final String? corsOrigin;
  final bool production;
  final bool sandbox;
  final List<String> allowedEnv;
  final String? routesDir;
  final String publicDir;
  final String? frameworkPath;
  final Map<String, QudsNativeLibrarySpec> nativeLibraries;
  final QudsWebStartupConfig startup;

  /// Number of parallel worker isolates (`0` = auto-detect CPU cores, `1` = single isolate).
  final int workers;

  /// Enable automatic gzip compression for compressible responses >= [gzipMinBytes].
  final bool gzip;

  /// Emit strict HTTP security headers (`nosniff`, `X-Frame-Options`, `Referrer-Policy`, etc.).
  final bool securityHeaders;

  /// Max requests per minute per client IP (`0` = unlimited).
  final int rateLimitPerMinute;

  /// Max incoming HTTP request body size in bytes (`413 Payload Too Large` above limit).
  final int maxBodyBytes;

  /// Per-request execution timeout in milliseconds (`504 Gateway Timeout` on expiry).
  final int requestTimeoutMs;

  /// Whether lightweight client-side partial reactivity (`/_quds/live.js`) is
  /// auto-injected on HTML responses by default (`true`). Set `reactivity: false`
  /// in `quds_web.yaml`, `QUDS_REACTIVITY=false` in `.env`, or `res.reactivity(false)`
  /// per page to stay 100% pure SSR with zero client runtime script.
  final bool reactivity;

  /// Trust `X-Forwarded-For` / `X-Real-IP` headers from reverse proxies (Nginx/Caddy/Cloudflare).
  final bool trustProxy;

  /// Optional PEM certificate chain file path to serve HTTPS natively.
  final String? tlsCertPath;

  /// Optional PEM private key file path to serve HTTPS natively.
  final String? tlsKeyPath;

  /// Expose built-in `/_quds/health`, `/_quds/ready`, and `/_quds/metrics` endpoints.
  final bool healthEndpoints;

  /// Maximum time in milliseconds to drain in-flight requests on graceful shutdown.
  final int gracefulShutdownMs;

  /// Maximum concurrent in-flight HTTP requests across the server (`0` = unlimited; excess gets `503`).
  final int maxConcurrentRequests;

  /// OS TCP socket listen backlog queue length.
  final int backlog;

  /// Idle keep-alive HTTP connection timeout in seconds.
  final int idleTimeoutSec;

  /// Soft RSS memory limit in megabytes (`0` = unlimited). Above limit, server trims caches and sheds load (`503`).
  final int maxMemoryMb;

  /// Maximum compiled bytecode/template cache entries retained in RAM per worker.
  final int maxCacheEntries;

  /// Maximum active in-memory HTTP sessions retained per worker (LRU evicted).
  final int maxSessions;

  /// Idle HTTP session expiration time in minutes.
  final int sessionTtlMinutes;

  /// Maximum distinct client IPs tracked by the rate limiter per worker.
  final int maxRateLimitIps;

  /// Minimum uncompressed response body size in bytes to apply gzip compression.
  final int gzipMinBytes;

  /// Per-request Quds VM instruction step budget.
  final int vmMaxSteps;

  /// Per-request Quds VM maximum list/map length (bounds per-request RAM).
  final int vmMaxCollectionLength;

  /// Per-request Quds VM maximum string length in characters.
  final int vmMaxStringLength;

  /// Per-request Quds VM maximum recursion/call stack depth.
  final int vmMaxCallDepth;

  bool get hasTls =>
      tlsCertPath != null &&
      tlsCertPath!.isNotEmpty &&
      tlsKeyPath != null &&
      tlsKeyPath!.isNotEmpty;

  QudsWebConfig copyWith({
    QudsWebMode? mode,
    String? host,
    int? port,
    String? cacheVersion,
    String? corsOrigin,
    bool clearCors = false,
    bool? production,
    bool? sandbox,
    List<String>? allowedEnv,
    String? routesDir,
    String? publicDir,
    String? frameworkPath,
    Map<String, QudsNativeLibrarySpec>? nativeLibraries,
    QudsWebStartupConfig? startup,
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
  }) =>
      QudsWebConfig(
        mode: mode ?? this.mode,
        host: host ?? this.host,
        port: port ?? this.port,
        cacheVersion: cacheVersion ?? this.cacheVersion,
        corsOrigin: clearCors ? null : (corsOrigin ?? this.corsOrigin),
        production: production ?? this.production,
        sandbox: sandbox ?? this.sandbox,
        allowedEnv: allowedEnv ?? this.allowedEnv,
        routesDir: routesDir ?? this.routesDir,
        publicDir: publicDir ?? this.publicDir,
        frameworkPath: frameworkPath ?? this.frameworkPath,
        nativeLibraries: nativeLibraries ?? this.nativeLibraries,
        startup: startup ?? this.startup,
        workers: workers ?? this.workers,
        gzip: gzip ?? this.gzip,
        securityHeaders: securityHeaders ?? this.securityHeaders,
        rateLimitPerMinute: rateLimitPerMinute ?? this.rateLimitPerMinute,
        maxBodyBytes: maxBodyBytes ?? this.maxBodyBytes,
        requestTimeoutMs: requestTimeoutMs ?? this.requestTimeoutMs,
        trustProxy: trustProxy ?? this.trustProxy,
        tlsCertPath: tlsCertPath ?? this.tlsCertPath,
        tlsKeyPath: tlsKeyPath ?? this.tlsKeyPath,
        healthEndpoints: healthEndpoints ?? this.healthEndpoints,
        gracefulShutdownMs: gracefulShutdownMs ?? this.gracefulShutdownMs,
        maxConcurrentRequests:
            maxConcurrentRequests ?? this.maxConcurrentRequests,
        backlog: backlog ?? this.backlog,
        idleTimeoutSec: idleTimeoutSec ?? this.idleTimeoutSec,
        maxMemoryMb: maxMemoryMb ?? this.maxMemoryMb,
        maxCacheEntries: maxCacheEntries ?? this.maxCacheEntries,
        maxSessions: maxSessions ?? this.maxSessions,
        sessionTtlMinutes: sessionTtlMinutes ?? this.sessionTtlMinutes,
        maxRateLimitIps: maxRateLimitIps ?? this.maxRateLimitIps,
        gzipMinBytes: gzipMinBytes ?? this.gzipMinBytes,
        vmMaxSteps: vmMaxSteps ?? this.vmMaxSteps,
        vmMaxCollectionLength:
            vmMaxCollectionLength ?? this.vmMaxCollectionLength,
        vmMaxStringLength: vmMaxStringLength ?? this.vmMaxStringLength,
        vmMaxCallDepth: vmMaxCallDepth ?? this.vmMaxCallDepth,
        reactivity: reactivity ?? this.reactivity,
      );

  /// Parses `quds_web.yaml` (if present) and layers `.env` defaults on top.
  static QudsWebConfig resolve({
    String? yamlSource,
    QudsEnvStore? env,
    QudsWebMode? modeOverride,
    String? hostOverride,
    int? portOverride,
    String? cacheVersionOverride,
    String? corsOverride,
    bool? productionOverride,
    bool? sandboxOverride,
    int? workersOverride,
    bool? gzipOverride,
    bool? securityHeadersOverride,
    int? rateLimitPerMinuteOverride,
    int? maxBodyBytesOverride,
    int? requestTimeoutMsOverride,
    bool? trustProxyOverride,
    String? tlsCertPathOverride,
    String? tlsKeyPathOverride,
    bool? healthEndpointsOverride,
    int? gracefulShutdownMsOverride,
    int? maxConcurrentRequestsOverride,
    int? backlogOverride,
    int? idleTimeoutSecOverride,
    int? maxMemoryMbOverride,
    int? maxCacheEntriesOverride,
    int? maxSessionsOverride,
    int? sessionTtlMinutesOverride,
    int? maxRateLimitIpsOverride,
    int? gzipMinBytesOverride,
    int? vmMaxStepsOverride,
    int? vmMaxCollectionLengthOverride,
    int? vmMaxStringLengthOverride,
    int? vmMaxCallDepthOverride,
    bool? reactivityOverride,
  }) {
    final yaml =
        yamlSource != null ? _parseSimpleYaml(yamlSource) : <String, Object?>{};

    QudsWebMode parseMode(Object? raw) {
      final s = raw?.toString().trim().toLowerCase();
      if (s == 'api' || s == 'apionly' || s == 'api_only' || s == 'rest') {
        return QudsWebMode.apiOnly;
      }
      return QudsWebMode.full;
    }

    bool parseBool(Object? raw, bool fallback) {
      if (raw is bool) return raw;
      final s = raw?.toString().trim().toLowerCase();
      if (s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'false' || s == '0' || s == 'no') return false;
      return fallback;
    }

    int parseInt(Object? raw, int fallback) {
      if (raw is int) return raw;
      return int.tryParse(raw?.toString().trim() ?? '') ?? fallback;
    }

    int parseWorkers(Object? raw, int fallback) {
      final s = raw?.toString().trim().toLowerCase();
      if (s == 'auto') return 0;
      return parseInt(raw, fallback);
    }

    // Parse native: libraries section
    final nativeSpecs = parseNativeLibrariesFromYaml(yaml['native']);
    final startupConfig = QudsWebStartupConfig.parseFromYaml(yaml['startup']);

    final allowedEnv = <String>[
      if (yaml['allowed_env'] is List)
        for (final item in (yaml['allowed_env'] as List)) '$item',
    ];
    final envAllowedRaw = env?.getInternal('QUDS_ALLOWED_ENV');
    if (envAllowedRaw != null && envAllowedRaw.trim().isNotEmpty) {
      for (final part in envAllowedRaw.split(',')) {
        final k = part.trim();
        if (k.isNotEmpty && !allowedEnv.contains(k)) allowedEnv.add(k);
      }
    }

    // Precedence: CLI override > .env / process env > quds_web.yaml > defaults
    final mode = modeOverride ??
        (env?.getInternal('QUDS_MODE') != null
            ? parseMode(env!.getInternal('QUDS_MODE'))
            : (yaml.containsKey('mode')
                ? parseMode(yaml['mode'])
                : QudsWebMode.full));

    final host = hostOverride ??
        env?.getInternal('QUDS_HOST') ??
        yaml['host']?.toString() ??
        '127.0.0.1';

    final port = portOverride ??
        (env?.getInternal('QUDS_PORT') != null
            ? parseInt(env!.getInternal('QUDS_PORT'), 8080)
            : parseInt(yaml['port'], 8080));

    final cacheVersion = cacheVersionOverride ??
        env?.getInternal('QUDS_CACHE_VERSION') ??
        yaml['cache_version']?.toString() ??
        'v1';

    final corsOrigin = corsOverride ??
        env?.getInternal('QUDS_CORS') ??
        yaml['cors']?.toString();

    final production = productionOverride ??
        (env?.getInternal('QUDS_PROD') != null
            ? parseBool(env!.getInternal('QUDS_PROD'), false)
            : parseBool(yaml['production'], false));

    final sandbox = sandboxOverride ??
        (env?.getInternal('QUDS_SANDBOX') != null
            ? parseBool(env!.getInternal('QUDS_SANDBOX'), false)
            : parseBool(yaml['sandbox'], false));

    final frameworkPath =
        env?.getInternal('QUDS_FRAMEWORK') ?? yaml['framework']?.toString();

    final workers = workersOverride ??
        (env?.getInternal('QUDS_WORKERS') != null
            ? parseWorkers(env!.getInternal('QUDS_WORKERS'), 1)
            : parseWorkers(yaml['workers'], 1));

    final gzip = gzipOverride ??
        (env?.getInternal('QUDS_GZIP') != null
            ? parseBool(env!.getInternal('QUDS_GZIP'), true)
            : parseBool(yaml['gzip'], true));

    final securityHeaders = securityHeadersOverride ??
        (env?.getInternal('QUDS_SECURITY_HEADERS') != null
            ? parseBool(env!.getInternal('QUDS_SECURITY_HEADERS'), production)
            : parseBool(yaml['security_headers'], production));

    final rateLimitPerMinute = rateLimitPerMinuteOverride ??
        (env?.getInternal('QUDS_RATE_LIMIT') != null
            ? parseInt(env!.getInternal('QUDS_RATE_LIMIT'), 0)
            : parseInt(yaml['rate_limit'], 0));

    final maxBodyMbDefault = parseInt(yaml['max_body_mb'], 10);
    final maxBodyBytes = maxBodyBytesOverride ??
        (env?.getInternal('QUDS_MAX_BODY_MB') != null
            ? parseInt(env!.getInternal('QUDS_MAX_BODY_MB'), maxBodyMbDefault) *
                1024 *
                1024
            : maxBodyMbDefault * 1024 * 1024);

    final requestTimeoutEnv = env?.getInternal('QUDS_REQUEST_TIMEOUT_MS') ??
        env?.getInternal('QUDS_TIMEOUT_MS');
    final requestTimeoutMs = requestTimeoutMsOverride ??
        (requestTimeoutEnv != null
            ? parseInt(requestTimeoutEnv, 30000)
            : parseInt(yaml['request_timeout_ms'], 30000));

    final trustProxy = trustProxyOverride ??
        (env?.getInternal('QUDS_TRUST_PROXY') != null
            ? parseBool(env!.getInternal('QUDS_TRUST_PROXY'), false)
            : parseBool(yaml['trust_proxy'], false));

    final tlsCertPath = tlsCertPathOverride ??
        env?.getInternal('QUDS_TLS_CERT') ??
        yaml['tls_cert']?.toString();

    final tlsKeyPath = tlsKeyPathOverride ??
        env?.getInternal('QUDS_TLS_KEY') ??
        yaml['tls_key']?.toString();

    final healthEndpoints = healthEndpointsOverride ??
        (env?.getInternal('QUDS_HEALTH_ENDPOINTS') != null
            ? parseBool(env!.getInternal('QUDS_HEALTH_ENDPOINTS'), true)
            : parseBool(yaml['health_endpoints'], true));

    final gracefulShutdownMs = gracefulShutdownMsOverride ??
        (env?.getInternal('QUDS_GRACEFUL_SHUTDOWN_MS') != null
            ? parseInt(env!.getInternal('QUDS_GRACEFUL_SHUTDOWN_MS'), 5000)
            : parseInt(yaml['graceful_shutdown_ms'], 5000));

    final maxConcEnv = env?.getInternal('QUDS_MAX_CONCURRENT_REQUESTS') ??
        env?.getInternal('QUDS_MAX_CONCURRENT');
    final maxConcurrentRequests = maxConcurrentRequestsOverride ??
        (maxConcEnv != null
            ? parseInt(maxConcEnv, 256)
            : parseInt(yaml['max_concurrent_requests'], 256));

    final backlog = backlogOverride ??
        (env?.getInternal('QUDS_BACKLOG') != null
            ? parseInt(env!.getInternal('QUDS_BACKLOG'), 128)
            : parseInt(yaml['backlog'], 128));

    final idleTimeoutSec = idleTimeoutSecOverride ??
        (env?.getInternal('QUDS_IDLE_TIMEOUT_SEC') != null
            ? parseInt(env!.getInternal('QUDS_IDLE_TIMEOUT_SEC'), 60)
            : parseInt(yaml['idle_timeout_sec'], 60));

    final maxMemoryMb = maxMemoryMbOverride ??
        (env?.getInternal('QUDS_MAX_MEMORY_MB') != null
            ? parseInt(env!.getInternal('QUDS_MAX_MEMORY_MB'), 0)
            : parseInt(yaml['max_memory_mb'], 0));

    final maxCacheEntries = maxCacheEntriesOverride ??
        (env?.getInternal('QUDS_MAX_CACHE_ENTRIES') != null
            ? parseInt(env!.getInternal('QUDS_MAX_CACHE_ENTRIES'), 500)
            : parseInt(yaml['max_cache_entries'], 500));

    final maxSessions = maxSessionsOverride ??
        (env?.getInternal('QUDS_MAX_SESSIONS') != null
            ? parseInt(env!.getInternal('QUDS_MAX_SESSIONS'), 10000)
            : parseInt(yaml['max_sessions'], 10000));

    final sessionTtlMinutes = sessionTtlMinutesOverride ??
        (env?.getInternal('QUDS_SESSION_TTL_MIN') != null
            ? parseInt(env!.getInternal('QUDS_SESSION_TTL_MIN'), 60)
            : parseInt(yaml['session_ttl_minutes'], 60));

    final maxRateLimitIps = maxRateLimitIpsOverride ??
        (env?.getInternal('QUDS_MAX_RATE_LIMIT_IPS') != null
            ? parseInt(env!.getInternal('QUDS_MAX_RATE_LIMIT_IPS'), 4096)
            : parseInt(yaml['max_rate_limit_ips'], 4096));

    final gzipMinBytes = gzipMinBytesOverride ??
        (env?.getInternal('QUDS_GZIP_MIN_BYTES') != null
            ? parseInt(env!.getInternal('QUDS_GZIP_MIN_BYTES'), 1024)
            : parseInt(yaml['gzip_min_bytes'], 1024));

    final vmMaxSteps = vmMaxStepsOverride ??
        (env?.getInternal('QUDS_VM_MAX_STEPS') != null
            ? parseInt(env!.getInternal('QUDS_VM_MAX_STEPS'), 500000)
            : parseInt(yaml['vm_max_steps'], 500000));

    final vmMaxCollectionLength = vmMaxCollectionLengthOverride ??
        (env?.getInternal('QUDS_VM_MAX_COLLECTION') != null
            ? parseInt(env!.getInternal('QUDS_VM_MAX_COLLECTION'), 50000)
            : parseInt(yaml['vm_max_collection'], 50000));

    final vmMaxStringLength = vmMaxStringLengthOverride ??
        (env?.getInternal('QUDS_VM_MAX_STRING') != null
            ? parseInt(env!.getInternal('QUDS_VM_MAX_STRING'), 2000000)
            : parseInt(yaml['vm_max_string'], 2000000));

    final vmMaxCallDepth = vmMaxCallDepthOverride ??
        (env?.getInternal('QUDS_VM_MAX_CALL_DEPTH') != null
            ? parseInt(env!.getInternal('QUDS_VM_MAX_CALL_DEPTH'), 128)
            : parseInt(yaml['vm_max_call_depth'], 128));

    final reactivity = reactivityOverride ??
        (env?.getInternal('QUDS_REACTIVITY') != null
            ? parseBool(env!.getInternal('QUDS_REACTIVITY'), true)
            : parseBool(yaml['reactivity'], true));

    return QudsWebConfig(
      mode: mode,
      host: host,
      port: port,
      cacheVersion: cacheVersion,
      corsOrigin: (corsOrigin == null || corsOrigin.trim().isEmpty)
          ? null
          : corsOrigin.trim(),
      production: production,
      sandbox: sandbox,
      allowedEnv: List.unmodifiable(allowedEnv),
      routesDir: (yaml['app_dir'] ?? yaml['routes_dir'])?.toString(),
      publicDir: yaml['public_dir']?.toString() ?? 'public',
      frameworkPath: (frameworkPath == null || frameworkPath.trim().isEmpty)
          ? null
          : frameworkPath.trim(),
      nativeLibraries: Map.unmodifiable(nativeSpecs),
      startup: startupConfig,
      workers: workers < 0 ? 0 : workers,
      gzip: gzip,
      securityHeaders: securityHeaders,
      rateLimitPerMinute: rateLimitPerMinute < 0 ? 0 : rateLimitPerMinute,
      maxBodyBytes: maxBodyBytes <= 0 ? 10 * 1024 * 1024 : maxBodyBytes,
      requestTimeoutMs: requestTimeoutMs <= 0 ? 30000 : requestTimeoutMs,
      trustProxy: trustProxy,
      tlsCertPath: (tlsCertPath == null || tlsCertPath.trim().isEmpty)
          ? null
          : tlsCertPath.trim(),
      tlsKeyPath: (tlsKeyPath == null || tlsKeyPath.trim().isEmpty)
          ? null
          : tlsKeyPath.trim(),
      healthEndpoints: healthEndpoints,
      gracefulShutdownMs: gracefulShutdownMs < 0 ? 0 : gracefulShutdownMs,
      maxConcurrentRequests:
          maxConcurrentRequests < 0 ? 0 : maxConcurrentRequests,
      backlog: backlog <= 0 ? 128 : backlog,
      idleTimeoutSec: idleTimeoutSec <= 0 ? 60 : idleTimeoutSec,
      maxMemoryMb: maxMemoryMb < 0 ? 0 : maxMemoryMb,
      maxCacheEntries: maxCacheEntries < 0 ? 0 : maxCacheEntries,
      maxSessions: maxSessions < 0 ? 0 : maxSessions,
      sessionTtlMinutes: sessionTtlMinutes <= 0 ? 60 : sessionTtlMinutes,
      maxRateLimitIps: maxRateLimitIps <= 0 ? 4096 : maxRateLimitIps,
      gzipMinBytes: gzipMinBytes < 0 ? 0 : gzipMinBytes,
      vmMaxSteps: vmMaxSteps <= 0 ? 500000 : vmMaxSteps,
      vmMaxCollectionLength:
          vmMaxCollectionLength <= 0 ? 50000 : vmMaxCollectionLength,
      vmMaxStringLength: vmMaxStringLength <= 0 ? 2000000 : vmMaxStringLength,
      vmMaxCallDepth: vmMaxCallDepth <= 0 ? 128 : vmMaxCallDepth,
      reactivity: reactivity,
    );
  }
}

/// Parses a `native:` YAML map into typed [QudsNativeLibrarySpec] entries.
Map<String, QudsNativeLibrarySpec> parseNativeLibrariesFromYaml(
  Object? rawNative,
) {
  final nativeSpecs = <String, QudsNativeLibrarySpec>{};
  if (rawNative is! Map<String, Object?>) return nativeSpecs;

  for (final entry in rawNative.entries) {
    final name = entry.key;
    final body = entry.value;
    if (body is! Map<String, Object?>) continue;
    String? defPath;
    String? linuxPath;
    String? macosPath;
    String? winPath;
    final libVal = body['library'];
    if (libVal is String) {
      defPath = libVal;
    } else if (libVal is Map<String, Object?>) {
      defPath = libVal['default']?.toString();
      linuxPath = libVal['linux']?.toString();
      macosPath = libVal['macos']?.toString();
      winPath = libVal['windows']?.toString();
    }
    final funcs = <String, QudsNativeFunctionSpec>{};
    final rawFuncs = body['functions'];
    if (rawFuncs is Map<String, Object?>) {
      for (final fn in rawFuncs.entries) {
        if (fn.value != null) {
          funcs[fn.key] = QudsNativeFunctionSpec.parse(fn.key, '${fn.value}');
        }
      }
    }
    nativeSpecs[name] = QudsNativeLibrarySpec(
      name: name,
      defaultPath: defPath,
      linuxPath: linuxPath,
      macosPath: macosPath,
      windowsPath: winPath,
      functions: Map.unmodifiable(funcs),
    );
  }
  return nativeSpecs;
}

/// Minimal pure-Dart indentation YAML parser for `quds_web.yaml` & `framework.yaml`
/// (supports nested maps, string lists, inline comments, and quoted scalars).
Map<String, Object?> parseQudsSimpleYaml(String source) =>
    _parseSimpleYaml(source);

Map<String, Object?> _parseSimpleYaml(String source) {
  final root = <String, Object?>{};
  final stack = <(int, Object)>[(-1, root)];
  final lines = source.replaceAll('\r\n', '\n').split('\n');

  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    final indent = raw.length - raw.trimLeft().length;
    while (stack.length > 1 && indent <= stack.last.$1) {
      stack.removeLast();
    }

    if (trimmed.startsWith('- ')) {
      final itemVal = _parseYamlScalar(_stripYamlComment(trimmed.substring(2)));
      final parent = stack.last.$2;
      if (parent is List<Object?>) {
        parent.add(itemVal);
      }
      continue;
    }

    final colon = trimmed.indexOf(':');
    if (colon <= 0) continue;

    final key = trimmed.substring(0, colon).trim();
    final rest = _stripYamlComment(trimmed.substring(colon + 1)).trim();
    final parent = stack.last.$2;
    if (parent is! Map<String, Object?>) continue;

    if (rest.isEmpty) {
      // Peek ahead to determine whether the nested block is a list or a map.
      var isList = false;
      for (var j = i + 1; j < lines.length; j++) {
        final nextTrim = lines[j].trim();
        if (nextTrim.isEmpty || nextTrim.startsWith('#')) continue;
        final nextIndent = lines[j].length - lines[j].trimLeft().length;
        if (nextIndent > indent && nextTrim.startsWith('- ')) {
          isList = true;
        }
        break;
      }
      if (isList) {
        final list = <Object?>[];
        parent[key] = list;
        stack.add((indent, list));
      } else {
        final map = <String, Object?>{};
        parent[key] = map;
        stack.add((indent, map));
      }
    } else if (rest.startsWith('[') && rest.endsWith(']')) {
      final inner = rest.substring(1, rest.length - 1).trim();
      parent[key] = inner.isEmpty
          ? <Object?>[]
          : inner.split(',').map((s) => _parseYamlScalar(s.trim())).toList();
    } else {
      parent[key] = _parseYamlScalar(rest);
    }
  }
  return root;
}

String _stripYamlComment(String raw) {
  var inSingle = false;
  var inDouble = false;
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (ch == "'" && !inDouble) {
      inSingle = !inSingle;
    } else if (ch == '"' && !inSingle) {
      inDouble = !inDouble;
    } else if (ch == '#' && !inSingle && !inDouble) {
      if (i == 0 || raw[i - 1] == ' ' || raw[i - 1] == '\t') {
        return raw.substring(0, i);
      }
    }
  }
  return raw;
}

Object _parseYamlScalar(String raw) {
  final s = raw.trim();
  if (s.length >= 2 &&
      ((s.startsWith('"') && s.endsWith('"')) ||
          (s.startsWith("'") && s.endsWith("'")))) {
    return s.substring(1, s.length - 1);
  }
  final lower = s.toLowerCase();
  if (lower == 'true') return true;
  if (lower == 'false') return false;
  final asInt = int.tryParse(s);
  if (asInt != null) return asInt;
  final asDouble = double.tryParse(s);
  if (asDouble != null) return asDouble;
  return s;
}
