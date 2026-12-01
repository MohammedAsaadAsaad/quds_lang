/// Persistent IIS-equivalent Application Host configuration (`apphost.json`),
/// Application Pools, Named Sites, Virtual Directories, URL Rewrite / Redirect
/// rules, Custom Response Headers, and IP/CIDR access rules for Quds Web.
///
/// Shared seamlessly by:
/// - Headless `quds web` / `qweb` CLI (`site`, `pool`, `gateway`, `service`)
/// - `QudsEdgeGateway` (multi-site virtual host reverse proxy + watchdog)
/// - `QudsPanelServer` (`/api/host/*`) & Quds Control desktop/mobile app
library;

import 'dart:convert';
import 'dart:io';

import 'server_manager.dart';
import 'web_config.dart';

/// Lifecycle state of a registered site or application pool.
enum QudsSiteState {
  stopped,
  starting,
  running,
  recycling,
  failed,
}

/// Action performed by a URL rewrite rule (IIS URL Rewrite module parity).
enum QudsRewriteType {
  /// Internal path rewrite proxied transparently to the upstream site.
  rewrite,

  /// Permanent HTTP 301 redirect.
  redirect301,

  /// Temporary HTTP 302 redirect.
  redirect302,
}

/// IIS-equivalent Application Pool isolation, resource, and recycling policy.
class QudsAppPoolConfig {
  const QudsAppPoolConfig({
    required this.name,
    this.workers = 1,
    this.maxMemoryMb = 0,
    this.recycleIntervalMinutes = 0,
    this.recycleMaxRequests = 0,
    this.autoRestart = true,
    this.rapidFailMaxCrashes = 5,
    this.rapidFailWindowSeconds = 300,
    this.healthCheckPath = '/_quds/ready',
    this.gracefulDrainMs = 5000,
    this.enabled = true,
  });

  static const String defaultPoolName = 'DefaultAppPool';

  final String name;
  final int workers;

  /// Recycle threshold in MB (0 = unlimited).
  final int maxMemoryMb;

  /// Scheduled periodic recycle in minutes (0 = disabled).
  final int recycleIntervalMinutes;

  /// Recycle after handling this many requests (0 = disabled).
  final int recycleMaxRequests;

  /// Automatically respawn crashed worker processes.
  final bool autoRestart;

  /// IIS Rapid-Fail Protection: max crashes allowed within
  /// [rapidFailWindowSeconds] before tripping the pool/site to `failed` (503).
  final int rapidFailMaxCrashes;
  final int rapidFailWindowSeconds;

  /// Loopback readiness probe path queried before switching live traffic.
  final String healthCheckPath;

  /// Grace period to drain in-flight requests on the old worker during recycle.
  final int gracefulDrainMs;
  final bool enabled;

  QudsAppPoolConfig copyWith({
    String? name,
    int? workers,
    int? maxMemoryMb,
    int? recycleIntervalMinutes,
    int? recycleMaxRequests,
    bool? autoRestart,
    int? rapidFailMaxCrashes,
    int? rapidFailWindowSeconds,
    String? healthCheckPath,
    int? gracefulDrainMs,
    bool? enabled,
  }) =>
      QudsAppPoolConfig(
        name: name ?? this.name,
        workers: workers ?? this.workers,
        maxMemoryMb: maxMemoryMb ?? this.maxMemoryMb,
        recycleIntervalMinutes:
            recycleIntervalMinutes ?? this.recycleIntervalMinutes,
        recycleMaxRequests: recycleMaxRequests ?? this.recycleMaxRequests,
        autoRestart: autoRestart ?? this.autoRestart,
        rapidFailMaxCrashes: rapidFailMaxCrashes ?? this.rapidFailMaxCrashes,
        rapidFailWindowSeconds:
            rapidFailWindowSeconds ?? this.rapidFailWindowSeconds,
        healthCheckPath: healthCheckPath ?? this.healthCheckPath,
        gracefulDrainMs: gracefulDrainMs ?? this.gracefulDrainMs,
        enabled: enabled ?? this.enabled,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'workers': workers,
        'maxMemoryMb': maxMemoryMb,
        'recycleIntervalMinutes': recycleIntervalMinutes,
        'recycleMaxRequests': recycleMaxRequests,
        'autoRestart': autoRestart,
        'rapidFailMaxCrashes': rapidFailMaxCrashes,
        'rapidFailWindowSeconds': rapidFailWindowSeconds,
        'healthCheckPath': healthCheckPath,
        'gracefulDrainMs': gracefulDrainMs,
        'enabled': enabled,
      };

  static QudsAppPoolConfig fromJson(Map<String, Object?> json) =>
      QudsAppPoolConfig(
        name: '${json['name'] ?? defaultPoolName}',
        workers: ((json['workers'] as num?)?.toInt() ?? 1).clamp(1, 128),
        maxMemoryMb:
            ((json['maxMemoryMb'] as num?)?.toInt() ?? 0).clamp(0, 1048576),
        recycleIntervalMinutes:
            ((json['recycleIntervalMinutes'] as num?)?.toInt() ?? 0)
                .clamp(0, 525600),
        recycleMaxRequests: ((json['recycleMaxRequests'] as num?)?.toInt() ?? 0)
            .clamp(0, 1000000000),
        autoRestart: json['autoRestart'] != false,
        rapidFailMaxCrashes:
            ((json['rapidFailMaxCrashes'] as num?)?.toInt() ?? 5)
                .clamp(1, 1000),
        rapidFailWindowSeconds:
            ((json['rapidFailWindowSeconds'] as num?)?.toInt() ?? 300)
                .clamp(1, 86400),
        healthCheckPath: '${json['healthCheckPath'] ?? '/_quds/ready'}',
        gracefulDrainMs: ((json['gracefulDrainMs'] as num?)?.toInt() ?? 5000)
            .clamp(50, 120000),
        enabled: json['enabled'] != false,
      );
}

/// Host/port/protocol binding for a site (IIS Site Bindings parity).
class QudsSiteBinding {
  const QudsSiteBinding({
    this.protocol = 'http',
    required this.host,
    this.port = 80,
    this.tlsCertPath,
    this.tlsKeyPath,
  });

  /// `http` or `https`.
  final String protocol;

  /// Exact hostname (e.g. `shop.example.com`), wildcard (`*.example.com`), or
  /// catch-all (`*`).
  final String host;

  /// Public gateway port this binding listens on (e.g. 80, 443, 8080).
  final int port;
  final String? tlsCertPath;
  final String? tlsKeyPath;

  String get normalizedHost => host.trim().toLowerCase();
  String get normalizedProtocol =>
      protocol.trim().toLowerCase() == 'https' ? 'https' : 'http';

  String get key => '$normalizedProtocol://$normalizedHost:$port';

  /// Matches an incoming request `Host` header (port stripped, case-insensitive)
  /// returning a specificity score:
  /// - `3` = exact hostname match
  /// - `2` = wildcard suffix match (`*.example.com`)
  /// - `1` = catch-all (`*`)
  /// - `0` = no match
  int matchHost(String incomingHost) {
    final target = incomingHost.trim().toLowerCase();
    final pattern = normalizedHost;
    if (pattern == '*') return 1;
    if (pattern == target) return 3;
    if (pattern.startsWith('*.')) {
      final suffix = pattern.substring(1); // `.example.com`
      if (target.length > suffix.length && target.endsWith(suffix)) {
        return 2;
      }
    }
    return 0;
  }

  Map<String, Object?> toJson() => {
        'protocol': normalizedProtocol,
        'host': normalizedHost,
        'port': port,
        if (tlsCertPath != null && tlsCertPath!.isNotEmpty)
          'tlsCertPath': tlsCertPath,
        if (tlsKeyPath != null && tlsKeyPath!.isNotEmpty)
          'tlsKeyPath': tlsKeyPath,
      };

  static QudsSiteBinding fromJson(Map<String, Object?> json) => QudsSiteBinding(
        protocol: '${json['protocol'] ?? 'http'}',
        host: '${json['host'] ?? '*'}',
        port: ((json['port'] as num?)?.toInt() ?? 80).clamp(1, 65535),
        tlsCertPath: json['tlsCertPath']?.toString(),
        tlsKeyPath: json['tlsKeyPath']?.toString(),
      );

  /// Parses compact CLI binding notation:
  /// - `shop.local` -> `http://shop.local:80`
  /// - `shop.local:8080` -> `http://shop.local:8080`
  /// - `https://shop.local:443` -> `https://shop.local:443`
  /// - `*:8080` -> `http://*:8080`
  static QudsSiteBinding parse(
    String spec, {
    int defaultHttpPort = 80,
    int defaultHttpsPort = 443,
    String? tlsCertPath,
    String? tlsKeyPath,
  }) {
    var raw = spec.trim();
    if (raw.isEmpty) {
      throw ArgumentError('Binding specification cannot be empty.');
    }
    var proto = 'http';
    if (raw.toLowerCase().startsWith('https://')) {
      proto = 'https';
      raw = raw.substring(8);
    } else if (raw.toLowerCase().startsWith('http://')) {
      proto = 'http';
      raw = raw.substring(7);
    }
    // Strip any trailing slash/path.
    final slash = raw.indexOf('/');
    if (slash >= 0) raw = raw.substring(0, slash);

    var host = raw;
    var port = proto == 'https' ? defaultHttpsPort : defaultHttpPort;
    final colon = raw.lastIndexOf(':');
    if (colon > 0 && !raw.endsWith(']')) {
      final parsedPort = int.tryParse(raw.substring(colon + 1));
      if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
        throw ArgumentError('Invalid port in binding "$spec".');
      }
      host = raw.substring(0, colon);
      port = parsedPort;
    }
    host = host.trim().toLowerCase();
    if (host.isEmpty) {
      throw ArgumentError('Missing host in binding "$spec".');
    }
    return QudsSiteBinding(
      protocol: proto,
      host: host,
      port: port,
      tlsCertPath: tlsCertPath,
      tlsKeyPath: tlsKeyPath,
    );
  }
}

/// IIS-equivalent Virtual Directory mapping a URL prefix directly to a
/// physical directory on disk (with optional directory browsing).
class QudsVirtualDir {
  const QudsVirtualDir({
    required this.urlPrefix,
    required this.physicalPath,
    this.directoryBrowsing = false,
  });

  final String urlPrefix;
  final String physicalPath;
  final bool directoryBrowsing;

  String get normalizedPrefix {
    var p = urlPrefix.trim().replaceAll('\\', '/');
    if (!p.startsWith('/')) p = '/$p';
    while (p.length > 1 && p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  Map<String, Object?> toJson() => {
        'urlPrefix': normalizedPrefix,
        'physicalPath': physicalPath,
        'directoryBrowsing': directoryBrowsing,
      };

  static QudsVirtualDir fromJson(Map<String, Object?> json) => QudsVirtualDir(
        urlPrefix: '${json['urlPrefix'] ?? '/'}',
        physicalPath: '${json['physicalPath'] ?? ''}',
        directoryBrowsing: json['directoryBrowsing'] == true,
      );
}

/// IIS URL Rewrite / Redirect rule evaluated in declaration order.
class QudsRewriteRule {
  const QudsRewriteRule({
    required this.name,
    required this.pattern,
    required this.target,
    this.type = QudsRewriteType.rewrite,
    this.stopProcessing = true,
  });

  final String name;
  final String pattern;
  final String target;
  final QudsRewriteType type;
  final bool stopProcessing;

  /// Applies this rule to [path], returning the rewritten path/URL if matched,
  /// or `null` if [pattern] did not match. Supports `$1`..`$9` capture groups.
  String? apply(String path) {
    final re = RegExp(pattern);
    final match = re.firstMatch(path);
    if (match == null) return null;
    var out = target;
    for (var i = match.groupCount; i >= 1; i--) {
      out = out.replaceAll('\$$i', match.group(i) ?? '');
    }
    out = out.replaceAll(r'$0', match.group(0) ?? '');
    return out;
  }

  Map<String, Object?> toJson() => {
        'name': name,
        'pattern': pattern,
        'target': target,
        'type': type.name,
        'stopProcessing': stopProcessing,
      };

  static QudsRewriteRule fromJson(Map<String, Object?> json) {
    final rawType = '${json['type'] ?? 'rewrite'}'.toLowerCase();
    final type = switch (rawType) {
      'redirect301' || '301' => QudsRewriteType.redirect301,
      'redirect302' || '302' => QudsRewriteType.redirect302,
      _ => QudsRewriteType.rewrite,
    };
    return QudsRewriteRule(
      name: '${json['name'] ?? 'rule'}',
      pattern: '${json['pattern'] ?? ''}',
      target: '${json['target'] ?? ''}',
      type: type,
      stopProcessing: json['stopProcessing'] != false,
    );
  }
}

/// Persisted definition of a named site hosted under Quds Web AppHost.
class QudsSiteDefinition {
  const QudsSiteDefinition({
    required this.name,
    required this.rootDir,
    this.pool = QudsAppPoolConfig.defaultPoolName,
    this.mode = QudsWebMode.full,
    this.bindings = const [],
    this.internalPort = 0,
    this.autoStart = true,
    this.enabled = true,
    this.forceHttps = false,
    this.virtualDirs = const [],
    this.rewriteRules = const [],
    this.customHeaders = const {},
    this.removeHeaders = const [],
    this.ipAllow = const [],
    this.ipDeny = const [],
    this.env = const {},
    this.state = QudsSiteState.stopped,
    this.crashTimestamps = const [],
    this.lastRecycleIso,
    this.createdAtIso,
  });

  final String name;
  final String rootDir;
  final String pool;
  final QudsWebMode mode;
  final List<QudsSiteBinding> bindings;

  /// Optional preferred loopback upstream port (`0` = auto-assigned ephemeral).
  final int internalPort;
  final bool autoStart;
  final bool enabled;
  final bool forceHttps;
  final List<QudsVirtualDir> virtualDirs;
  final List<QudsRewriteRule> rewriteRules;
  final Map<String, String> customHeaders;
  final List<String> removeHeaders;
  final List<String> ipAllow;
  final List<String> ipDeny;
  final Map<String, String> env;
  final QudsSiteState state;
  final List<String> crashTimestamps;
  final String? lastRecycleIso;
  final String? createdAtIso;

  QudsSiteDefinition copyWith({
    String? name,
    String? rootDir,
    String? pool,
    QudsWebMode? mode,
    List<QudsSiteBinding>? bindings,
    int? internalPort,
    bool? autoStart,
    bool? enabled,
    bool? forceHttps,
    List<QudsVirtualDir>? virtualDirs,
    List<QudsRewriteRule>? rewriteRules,
    Map<String, String>? customHeaders,
    List<String>? removeHeaders,
    List<String>? ipAllow,
    List<String>? ipDeny,
    Map<String, String>? env,
    QudsSiteState? state,
    List<String>? crashTimestamps,
    String? lastRecycleIso,
    String? createdAtIso,
  }) =>
      QudsSiteDefinition(
        name: name ?? this.name,
        rootDir: rootDir ?? this.rootDir,
        pool: pool ?? this.pool,
        mode: mode ?? this.mode,
        bindings: bindings ?? this.bindings,
        internalPort: internalPort ?? this.internalPort,
        autoStart: autoStart ?? this.autoStart,
        enabled: enabled ?? this.enabled,
        forceHttps: forceHttps ?? this.forceHttps,
        virtualDirs: virtualDirs ?? this.virtualDirs,
        rewriteRules: rewriteRules ?? this.rewriteRules,
        customHeaders: customHeaders ?? this.customHeaders,
        removeHeaders: removeHeaders ?? this.removeHeaders,
        ipAllow: ipAllow ?? this.ipAllow,
        ipDeny: ipDeny ?? this.ipDeny,
        env: env ?? this.env,
        state: state ?? this.state,
        crashTimestamps: crashTimestamps ?? this.crashTimestamps,
        lastRecycleIso: lastRecycleIso ?? this.lastRecycleIso,
        createdAtIso: createdAtIso ?? this.createdAtIso,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'rootDir': rootDir,
        'pool': pool,
        'mode': mode == QudsWebMode.apiOnly ? 'api' : 'full',
        'bindings': [for (final b in bindings) b.toJson()],
        'internalPort': internalPort,
        'autoStart': autoStart,
        'enabled': enabled,
        'forceHttps': forceHttps,
        'virtualDirs': [for (final v in virtualDirs) v.toJson()],
        'rewriteRules': [for (final r in rewriteRules) r.toJson()],
        'customHeaders': customHeaders,
        'removeHeaders': removeHeaders,
        'ipAllow': ipAllow,
        'ipDeny': ipDeny,
        'env': env,
        'state': state.name,
        'crashTimestamps': crashTimestamps,
        if (lastRecycleIso != null) 'lastRecycleIso': lastRecycleIso,
        if (createdAtIso != null) 'createdAtIso': createdAtIso,
      };

  static QudsSiteDefinition fromJson(Map<String, Object?> json) {
    final rawMode = '${json['mode'] ?? 'full'}'.toLowerCase();
    final mode = rawMode == 'api' || rawMode == 'apionly'
        ? QudsWebMode.apiOnly
        : QudsWebMode.full;

    final rawState = '${json['state'] ?? 'stopped'}'.toLowerCase();
    final state = QudsSiteState.values.firstWhere(
      (s) => s.name == rawState,
      orElse: () => QudsSiteState.stopped,
    );

    final bindingsRaw = json['bindings'];
    final bindings = <QudsSiteBinding>[
      if (bindingsRaw is List)
        for (final item in bindingsRaw)
          if (item is Map)
            QudsSiteBinding.fromJson(item.cast<String, Object?>()),
    ];

    final vdirsRaw = json['virtualDirs'];
    final virtualDirs = <QudsVirtualDir>[
      if (vdirsRaw is List)
        for (final item in vdirsRaw)
          if (item is Map)
            QudsVirtualDir.fromJson(item.cast<String, Object?>()),
    ];

    final rulesRaw = json['rewriteRules'];
    final rewriteRules = <QudsRewriteRule>[
      if (rulesRaw is List)
        for (final item in rulesRaw)
          if (item is Map)
            QudsRewriteRule.fromJson(item.cast<String, Object?>()),
    ];

    Map<String, String> parseStringMap(Object? raw) {
      if (raw is! Map) return const {};
      return {
        for (final e in raw.entries) '${e.key}': '${e.value ?? ''}',
      };
    }

    List<String> parseStringList(Object? raw) {
      if (raw is! List) return const [];
      return [for (final e in raw) '$e'];
    }

    return QudsSiteDefinition(
      name: '${json['name'] ?? ''}',
      rootDir: '${json['rootDir'] ?? ''}',
      pool: '${json['pool'] ?? QudsAppPoolConfig.defaultPoolName}',
      mode: mode,
      bindings: bindings,
      internalPort:
          ((json['internalPort'] as num?)?.toInt() ?? 0).clamp(0, 65535),
      autoStart: json['autoStart'] != false,
      enabled: json['enabled'] != false,
      forceHttps: json['forceHttps'] == true,
      virtualDirs: virtualDirs,
      rewriteRules: rewriteRules,
      customHeaders: parseStringMap(json['customHeaders']),
      removeHeaders: parseStringList(json['removeHeaders']),
      ipAllow: parseStringList(json['ipAllow']),
      ipDeny: parseStringList(json['ipDeny']),
      env: parseStringMap(json['env']),
      state: state,
      crashTimestamps: parseStringList(json['crashTimestamps']),
      lastRecycleIso: json['lastRecycleIso']?.toString(),
      createdAtIso: json['createdAtIso']?.toString(),
    );
  }
}

/// Evaluates IP allow/deny rules supporting exact IPv4/IPv6 addresses and
/// IPv4 CIDR blocks (e.g. `10.0.0.0/8`, `192.168.1.0/24`).
class QudsSiteIpFilter {
  const QudsSiteIpFilter._();

  static bool isAllowed({
    required String clientIp,
    required List<String> allow,
    required List<String> deny,
  }) {
    final ip = _normalizeIp(clientIp);
    for (final rule in deny) {
      if (matches(ip, rule)) return false;
    }
    if (allow.isEmpty) return true;
    for (final rule in allow) {
      if (matches(ip, rule)) return true;
    }
    return false;
  }

  static bool matches(String clientIp, String rule) {
    final normIp = _normalizeIp(clientIp);
    final normRule = rule.trim().toLowerCase();
    if (normRule.isEmpty) return false;
    if (normRule == '*' || normRule == '0.0.0.0/0') return true;
    if (!normRule.contains('/')) {
      return normIp == _normalizeIp(normRule);
    }
    final parts = normRule.split('/');
    if (parts.length != 2) return false;
    final prefixLen = int.tryParse(parts[1]);
    if (prefixLen == null || prefixLen < 0 || prefixLen > 32) return false;
    final ipInt = _parseIpv4(normIp);
    final netInt = _parseIpv4(_normalizeIp(parts[0]));
    if (ipInt == null || netInt == null) return false;
    if (prefixLen == 0) return true;
    final mask = (0xFFFFFFFF << (32 - prefixLen)) & 0xFFFFFFFF;
    return (ipInt & mask) == (netInt & mask);
  }

  static String _normalizeIp(String raw) {
    var ip = raw.trim().toLowerCase();
    if (ip.startsWith('::ffff:')) {
      ip = ip.substring(7);
    }
    if (ip == 'localhost') return '127.0.0.1';
    return ip;
  }

  static int? _parseIpv4(String ip) {
    final octets = ip.split('.');
    if (octets.length != 4) return null;
    var val = 0;
    for (final o in octets) {
      final n = int.tryParse(o);
      if (n == null || n < 0 || n > 255) return null;
      val = (val << 8) | n;
    }
    return val;
  }
}

/// Atomic file-backed persistence store for `apphost.json` (Application Pools +
/// Named Sites) in the Quds Web registry directory.
class QudsHostCatalog {
  QudsHostCatalog({String? registryDir})
      : registryDir = registryDir ?? QudsWebServerRegistry().registryDir;

  final String registryDir;

  static final RegExp _validNameRe =
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$');

  File get catalogFile =>
      File('$registryDir${Platform.pathSeparator}apphost.json');

  File get gatewayInfoFile =>
      File('$registryDir${Platform.pathSeparator}gateway.json');

  static void validateName(String name, {String label = 'Name'}) {
    if (!_validNameRe.hasMatch(name.trim())) {
      throw ArgumentError(
        '$label "$name" is invalid. Use 1-64 ASCII letters, digits, ".", "_", or "-".',
      );
    }
  }

  /// Loads pools and sites from disk, always ensuring [QudsAppPoolConfig.defaultPoolName] exists.
  ({
    Map<String, QudsAppPoolConfig> pools,
    Map<String, QudsSiteDefinition> sites,
  }) _load() {
    final pools = <String, QudsAppPoolConfig>{
      QudsAppPoolConfig.defaultPoolName:
          const QudsAppPoolConfig(name: QudsAppPoolConfig.defaultPoolName),
    };
    final sites = <String, QudsSiteDefinition>{};

    final f = catalogFile;
    if (!f.existsSync()) {
      return (pools: pools, sites: sites);
    }
    try {
      final raw = f.readAsStringSync().trim();
      if (raw.isEmpty) return (pools: pools, sites: sites);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return (pools: pools, sites: sites);

      final rawPools = decoded['pools'];
      if (rawPools is List) {
        for (final item in rawPools) {
          if (item is Map) {
            final pool =
                QudsAppPoolConfig.fromJson(item.cast<String, Object?>());
            if (pool.name.isNotEmpty) {
              pools[pool.name] = pool;
            }
          }
        }
      }

      final rawSites = decoded['sites'];
      if (rawSites is List) {
        for (final item in rawSites) {
          if (item is Map) {
            final site =
                QudsSiteDefinition.fromJson(item.cast<String, Object?>());
            if (site.name.isNotEmpty) {
              sites[site.name] = site;
            }
          }
        }
      }
    } catch (_) {
      // Return safe defaults if catalog JSON is empty or corrupt.
    }
    return (pools: pools, sites: sites);
  }

  void _save(
    Map<String, QudsAppPoolConfig> pools,
    Map<String, QudsSiteDefinition> sites,
  ) {
    final dir = Directory(registryDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final sortedPools = pools.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final sortedSites = sites.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    final payload = {
      'schemaVersion': 1,
      'updatedAtIso': DateTime.now().toUtc().toIso8601String(),
      'pools': [for (final p in sortedPools) p.toJson()],
      'sites': [for (final s in sortedSites) s.toJson()],
    };

    final tmp = File(
      '${catalogFile.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    tmp.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));
    tmp.renameSync(catalogFile.path);
  }

  // ---------------------------------------------------------------------------
  // Application Pool CRUD
  // ---------------------------------------------------------------------------

  List<QudsAppPoolConfig> listPools() {
    final list = _load().pools.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  QudsAppPoolConfig? getPool(String name) => _load().pools[name];

  QudsAppPoolConfig upsertPool(QudsAppPoolConfig pool) {
    validateName(pool.name, label: 'App pool name');
    final data = _load();
    data.pools[pool.name] = pool;
    _save(data.pools, data.sites);
    return pool;
  }

  bool removePool(String name) {
    if (name == QudsAppPoolConfig.defaultPoolName) {
      throw StateError(
        'Cannot remove built-in "${QudsAppPoolConfig.defaultPoolName}".',
      );
    }
    final data = _load();
    if (!data.pools.containsKey(name)) return false;
    final inUse = data.sites.values.where((s) => s.pool == name).toList();
    if (inUse.isNotEmpty) {
      final names = inUse.map((s) => s.name).join(', ');
      throw StateError(
        'Cannot remove app pool "$name" because it is used by site(s): $names.',
      );
    }
    data.pools.remove(name);
    _save(data.pools, data.sites);
    return true;
  }

  // ---------------------------------------------------------------------------
  // Site CRUD & Sub-configuration Helpers
  // ---------------------------------------------------------------------------

  List<QudsSiteDefinition> listSites() {
    final list = _load().sites.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  QudsSiteDefinition? getSite(String name) => _load().sites[name];

  QudsSiteDefinition upsertSite(QudsSiteDefinition site) {
    validateName(site.name, label: 'Site name');
    final data = _load();
    if (!data.pools.containsKey(site.pool)) {
      data.pools[site.pool] = QudsAppPoolConfig(name: site.pool);
    }
    final normalized = site.copyWith(
      rootDir: Directory(site.rootDir).absolute.path,
      createdAtIso:
          site.createdAtIso ?? DateTime.now().toUtc().toIso8601String(),
    );
    data.sites[normalized.name] = normalized;
    _save(data.pools, data.sites);
    return normalized;
  }

  bool removeSite(String name) {
    final data = _load();
    final removed = data.sites.remove(name) != null;
    if (removed) {
      _save(data.pools, data.sites);
    }
    return removed;
  }

  QudsSiteDefinition updateSite(
    String name,
    QudsSiteDefinition Function(QudsSiteDefinition current) updater,
  ) {
    final data = _load();
    final current = data.sites[name];
    if (current == null) {
      throw StateError('Site "$name" does not exist.');
    }
    final next = updater(current);
    if (!data.pools.containsKey(next.pool)) {
      data.pools[next.pool] = QudsAppPoolConfig(name: next.pool);
    }
    data.sites[name] = next;
    _save(data.pools, data.sites);
    return next;
  }

  QudsSiteDefinition addBinding(String siteName, QudsSiteBinding binding) {
    return updateSite(siteName, (s) {
      final list = [
        for (final b in s.bindings)
          if (b.key != binding.key) b,
        binding,
      ];
      return s.copyWith(bindings: list);
    });
  }

  QudsSiteDefinition removeBinding(String siteName, QudsSiteBinding binding) {
    return updateSite(siteName, (s) {
      final list = [
        for (final b in s.bindings)
          if (b.key != binding.key) b,
      ];
      return s.copyWith(bindings: list);
    });
  }

  QudsSiteDefinition addVirtualDir(String siteName, QudsVirtualDir vdir) {
    final normalized = QudsVirtualDir(
      urlPrefix: vdir.normalizedPrefix,
      physicalPath: Directory(vdir.physicalPath).absolute.path,
      directoryBrowsing: vdir.directoryBrowsing,
    );
    return updateSite(siteName, (s) {
      final list = [
        for (final v in s.virtualDirs)
          if (v.normalizedPrefix != normalized.normalizedPrefix) v,
        normalized,
      ];
      return s.copyWith(virtualDirs: list);
    });
  }

  QudsSiteDefinition removeVirtualDir(String siteName, String urlPrefix) {
    final norm =
        QudsVirtualDir(urlPrefix: urlPrefix, physicalPath: '').normalizedPrefix;
    return updateSite(siteName, (s) {
      final list = [
        for (final v in s.virtualDirs)
          if (v.normalizedPrefix != norm) v,
      ];
      return s.copyWith(virtualDirs: list);
    });
  }

  QudsSiteDefinition addRewriteRule(String siteName, QudsRewriteRule rule) {
    // Validate regex eagerly so bad rules fail fast at configuration time.
    RegExp(rule.pattern);
    return updateSite(siteName, (s) {
      final list = [
        for (final r in s.rewriteRules)
          if (r.name != rule.name) r,
        rule,
      ];
      return s.copyWith(rewriteRules: list);
    });
  }

  QudsSiteDefinition removeRewriteRule(String siteName, String ruleName) {
    return updateSite(siteName, (s) {
      final list = [
        for (final r in s.rewriteRules)
          if (r.name != ruleName) r,
      ];
      return s.copyWith(rewriteRules: list);
    });
  }

  QudsSiteDefinition setHeader(String siteName, String key, String value) {
    final k = key.trim();
    if (k.isEmpty) throw ArgumentError('Header name cannot be empty.');
    return updateSite(siteName, (s) {
      final next = Map<String, String>.from(s.customHeaders)..[k] = value;
      return s.copyWith(customHeaders: next);
    });
  }

  QudsSiteDefinition removeCustomHeader(String siteName, String key) {
    final lower = key.trim().toLowerCase();
    return updateSite(siteName, (s) {
      final next = Map<String, String>.from(s.customHeaders)
        ..removeWhere((k, _) => k.toLowerCase() == lower);
      return s.copyWith(customHeaders: next);
    });
  }

  QudsSiteDefinition addStripHeader(String siteName, String headerName) {
    final h = headerName.trim();
    if (h.isEmpty) throw ArgumentError('Header name cannot be empty.');
    return updateSite(siteName, (s) {
      final lower = h.toLowerCase();
      final next = [
        for (final x in s.removeHeaders)
          if (x.toLowerCase() != lower) x,
        h,
      ];
      return s.copyWith(removeHeaders: next);
    });
  }

  QudsSiteDefinition addIpRule(
    String siteName, {
    required String cidrOrIp,
    required bool allow,
  }) {
    final v = cidrOrIp.trim();
    if (v.isEmpty) throw ArgumentError('IP/CIDR rule cannot be empty.');
    return updateSite(siteName, (s) {
      if (allow) {
        final next = {...s.ipAllow, v}.toList();
        return s.copyWith(ipAllow: next);
      } else {
        final next = {...s.ipDeny, v}.toList();
        return s.copyWith(ipDeny: next);
      }
    });
  }

  QudsSiteDefinition removeIpRule(
    String siteName, {
    required String cidrOrIp,
    required bool allow,
  }) {
    final v = cidrOrIp.trim();
    return updateSite(siteName, (s) {
      if (allow) {
        return s.copyWith(ipAllow: s.ipAllow.where((e) => e != v).toList());
      } else {
        return s.copyWith(ipDeny: s.ipDeny.where((e) => e != v).toList());
      }
    });
  }

  /// Resolves the best matching enabled site for [incomingHost] and [protocol]
  /// (optional [port] preference; exact > `*.domain` > `*`).
  QudsSiteDefinition? resolveSiteForRequest({
    required String incomingHost,
    required String protocol,
    int? port,
  }) {
    final normProto = protocol.toLowerCase() == 'https' ? 'https' : 'http';
    QudsSiteDefinition? bestSite;
    var bestScore = 0;

    for (final site in listSites()) {
      if (!site.enabled) continue;
      for (final b in site.bindings) {
        // Match protocol, or allow HTTP request to match HTTPS binding if
        // forceHttps is enabled so we can issue a 301 redirect.
        final protoOk = b.normalizedProtocol == normProto ||
            (site.forceHttps &&
                normProto == 'http' &&
                b.normalizedProtocol == 'https');
        if (!protoOk) continue;

        final hostScore = b.matchHost(incomingHost);
        if (hostScore == 0) continue;

        var totalScore = hostScore * 10;
        if (port != null && b.port == port) {
          totalScore += 5;
        }
        if (totalScore > bestScore) {
          bestScore = totalScore;
          bestSite = site;
        }
      }
    }
    return bestSite;
  }

  /// Full JSON snapshot for CLI `--json` and Control Panel `/api/host/*`.
  Map<String, Object?> toSnapshotJson() => {
        'registryDir': registryDir,
        'catalogPath': catalogFile.path,
        'pools': [for (final p in listPools()) p.toJson()],
        'sites': [for (final s in listSites()) s.toJson()],
      };
}
