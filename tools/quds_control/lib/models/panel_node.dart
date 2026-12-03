/// Strongly typed models for Quds Control Multi-Node management.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:quds/web_server.dart';

/// Represents a paired `quds web panel` server node managed by Quds Control.
class QudsControlNode {
  const QudsControlNode({
    required this.id,
    required this.label,
    required this.baseUrl,
    required this.deviceId,
    required this.role,
    required this.seedBase64Url,
    required this.publicKeyBase64Url,
    required this.fingerprint,
    required this.pairedAtIso,
    this.pinnedCertSha256,
  });

  final String id;
  final String label;
  final String baseUrl;
  final String deviceId;
  final String role; // viewer | operator | admin
  final String seedBase64Url;
  final String publicKeyBase64Url;
  final String fingerprint;
  final String pairedAtIso;

  /// Optional SHA-256 hex pin of a self-signed TLS certificate for this node.
  final String? pinnedCertSha256;

  Uint8List get seedBytes => decodeBase64UrlStrict(seedBase64Url);

  QudsPanelRole get parsedRole =>
      QudsPanelRole.tryParse(role) ?? QudsPanelRole.viewer;

  bool canAtLeast(QudsPanelRole requiredRole) =>
      parsedRole.canAtLeast(requiredRole);

  Uri resolve(String pathAndQuery) {
    final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleanPath =
        pathAndQuery.startsWith('/') ? pathAndQuery : '/$pathAndQuery';
    return Uri.parse('$cleanBase$cleanPath');
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'baseUrl': baseUrl,
        'deviceId': deviceId,
        'role': role,
        'seedBase64Url': seedBase64Url,
        'publicKeyBase64Url': publicKeyBase64Url,
        'fingerprint': fingerprint,
        'pairedAtIso': pairedAtIso,
        if (pinnedCertSha256 != null) 'pinnedCertSha256': pinnedCertSha256,
      };

  static QudsControlNode fromJson(Map<String, Object?> json) => QudsControlNode(
        id: '${json['id'] ?? ''}',
        label: '${json['label'] ?? 'Quds Node'}',
        baseUrl: '${json['baseUrl'] ?? ''}',
        deviceId: '${json['deviceId'] ?? ''}',
        role: '${json['role'] ?? 'viewer'}',
        seedBase64Url: '${json['seedBase64Url'] ?? ''}',
        publicKeyBase64Url: '${json['publicKeyBase64Url'] ?? ''}',
        fingerprint: '${json['fingerprint'] ?? ''}',
        pairedAtIso: '${json['pairedAtIso'] ?? ''}',
        pinnedCertSha256: json['pinnedCertSha256']?.toString(),
      );
}

/// Parsed single-use QR pairing payload produced by `POST /api/pairing/create`.
class QudsPairingPayload {
  const QudsPairingPayload({
    required this.url,
    required this.code,
    this.role,
    this.label,
  });

  final String url;
  final String code;
  final String? role;
  final String? label;

  /// Parses JSON QR payload `{v: 1, type: "quds-panel-pair", url, code, ...}`.
  static QudsPairingPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final url = '${decoded['url'] ?? ''}'.trim();
        final code = '${decoded['code'] ?? ''}'.trim();
        if (url.isNotEmpty && code.isNotEmpty) {
          return QudsPairingPayload(
            url: url,
            code: code,
            role: decoded['role']?.toString(),
            label: decoded['label']?.toString(),
          );
        }
      }
    } catch (_) {}
    return null;
  }
}

/// Represents a live or saved Quds Web server managed by a remote panel node.
class QudsManagedServer {
  const QudsManagedServer({
    required this.running,
    required this.pid,
    required this.host,
    required this.port,
    required this.uri,
    required this.rootDir,
    required this.mode,
    this.id,
    this.cacheVersion = 'v1',
    this.uptimeSeconds = 0,
    this.totalRequests = 0,
    this.cacheHits = 0,
    this.cacheMisses = 0,
    this.workers = 1,
    this.activeConnections = 0,
    this.rateLimited429 = 0,
    this.compressedResponses = 0,
    this.rssMb = 0.0,
    this.maxMemoryMb = 0,
    this.maxConcurrentRequests = 256,
    this.overloaded503 = 0,
    this.memoryShed503 = 0,
    this.production = false,
  });

  final bool running;
  final String? id;
  final int pid;
  final String host;
  final int port;
  final String uri;
  final String rootDir;
  final String mode;
  final String cacheVersion;
  final int uptimeSeconds;
  final int totalRequests;
  final int cacheHits;
  final int cacheMisses;
  final int workers;
  final int activeConnections;
  final int rateLimited429;
  final int compressedResponses;
  final double rssMb;
  final int maxMemoryMb;
  final int maxConcurrentRequests;
  final int overloaded503;
  final int memoryShed503;
  final bool production;

  String get targetId => port > 0 ? '$port' : (id ?? '');

  double get cacheHitPct {
    final total = cacheHits + cacheMisses;
    return total > 0 ? (cacheHits * 100.0 / total) : 0.0;
  }

  int get totalProtectionAlerts =>
      rateLimited429 + overloaded503 + memoryShed503;

  static QudsManagedServer fromJson(Map<String, Object?> j) =>
      QudsManagedServer(
        running: j['running'] == true,
        id: j['id']?.toString(),
        pid: (j['pid'] as num?)?.toInt() ?? 0,
        host: '${j['host'] ?? '127.0.0.1'}',
        port: (j['port'] as num?)?.toInt() ?? 0,
        uri: '${j['uri'] ?? ''}',
        rootDir: '${j['rootDir'] ?? ''}',
        mode: '${j['mode'] ?? 'full'}',
        cacheVersion: '${j['cacheVersion'] ?? 'v1'}',
        uptimeSeconds: (j['uptimeSeconds'] as num?)?.toInt() ?? 0,
        totalRequests: (j['totalRequests'] as num?)?.toInt() ?? 0,
        cacheHits: (j['cacheHits'] as num?)?.toInt() ?? 0,
        cacheMisses: (j['cacheMisses'] as num?)?.toInt() ?? 0,
        workers: (j['workers'] as num?)?.toInt() ?? 1,
        activeConnections: (j['activeConnections'] as num?)?.toInt() ?? 0,
        rateLimited429: (j['rateLimited429'] as num?)?.toInt() ?? 0,
        compressedResponses: (j['compressedResponses'] as num?)?.toInt() ?? 0,
        rssMb: (j['rssMb'] as num?)?.toDouble() ?? 0.0,
        maxMemoryMb: (j['maxMemoryMb'] as num?)?.toInt() ?? 0,
        maxConcurrentRequests:
            (j['maxConcurrentRequests'] as num?)?.toInt() ?? 256,
        overloaded503: (j['overloaded503'] as num?)?.toInt() ?? 0,
        memoryShed503: (j['memoryShed503'] as num?)?.toInt() ?? 0,
        production: j['production'] == true,
      );
}

/// Time-series telemetry point for overview charts.
class QudsTelemetryPoint {
  const QudsTelemetryPoint({
    required this.ts,
    required this.rssMb,
    required this.rps,
    required this.activeConnections,
  });

  final String ts;
  final double rssMb;
  final double rps;
  final int activeConnections;

  static QudsTelemetryPoint fromJson(Map<String, Object?> j) =>
      QudsTelemetryPoint(
        ts: '${j['ts'] ?? ''}',
        rssMb: (j['rssMb'] as num?)?.toDouble() ?? 0.0,
        rps: (j['rps'] as num?)?.toDouble() ?? 0.0,
        activeConnections: (j['activeConnections'] as num?)?.toInt() ?? 0,
      );
}

/// Aggregate node telemetry snapshot.
class QudsNodeOverview {
  const QudsNodeOverview({
    this.liveServers = 0,
    this.savedSites = 0,
    this.totalWorkers = 0,
    this.totalRequests = 0,
    this.requestsPerSec = 0.0,
    this.totalRssMb = 0.0,
    this.activeConnections = 0,
    this.cacheHitRatePct = 0.0,
    this.compressedResponses = 0,
    this.rateLimited429 = 0,
    this.overloaded503 = 0,
    this.memoryShed503 = 0,
    this.hostSpecs,
    this.history = const [],
  });

  final int liveServers;
  final int savedSites;
  final int totalWorkers;
  final int totalRequests;
  final double requestsPerSec;
  final double totalRssMb;
  final int activeConnections;
  final double cacheHitRatePct;
  final int compressedResponses;
  final int rateLimited429;
  final int overloaded503;
  final int memoryShed503;
  final QudsHostSpecsInfo? hostSpecs;
  final List<QudsTelemetryPoint> history;

  int get totalAlerts => rateLimited429 + overloaded503 + memoryShed503;

  static QudsNodeOverview fromJson(Map<String, Object?> json) {
    final s = (json['summary'] as Map?)?.cast<String, Object?>() ?? const {};
    final histRaw = (json['history'] as List?) ?? const [];
    final hostRaw = (json['host'] as Map?)?.cast<String, Object?>();
    return QudsNodeOverview(
      liveServers: (s['liveServers'] as num?)?.toInt() ?? 0,
      savedSites: (s['savedSites'] as num?)?.toInt() ?? 0,
      totalWorkers: (s['totalWorkers'] as num?)?.toInt() ?? 0,
      totalRequests: (s['totalRequests'] as num?)?.toInt() ?? 0,
      requestsPerSec: (s['requestsPerSec'] as num?)?.toDouble() ?? 0.0,
      totalRssMb: (s['totalRssMb'] as num?)?.toDouble() ?? 0.0,
      activeConnections: (s['activeConnections'] as num?)?.toInt() ?? 0,
      cacheHitRatePct: (s['cacheHitRatePct'] as num?)?.toDouble() ?? 0.0,
      compressedResponses: (s['compressedResponses'] as num?)?.toInt() ?? 0,
      rateLimited429: (s['rateLimited429'] as num?)?.toInt() ?? 0,
      overloaded503: (s['overloaded503'] as num?)?.toInt() ?? 0,
      memoryShed503: (s['memoryShed503'] as num?)?.toInt() ?? 0,
      hostSpecs: hostRaw != null ? QudsHostSpecsInfo.fromJson(hostRaw) : null,
      history: [
        for (final item in histRaw)
          if (item is Map)
            QudsTelemetryPoint.fromJson(item.cast<String, Object?>()),
      ],
    );
  }
}

/// Masked `.env` key/value entry from the panel.
class QudsEnvEntry {
  QudsEnvEntry({
    required this.key,
    required this.value,
    required this.secret,
  });

  String key;
  String value;
  final bool secret;

  static QudsEnvEntry fromJson(Map<String, Object?> j) => QudsEnvEntry(
        key: '${j['key'] ?? ''}',
        value: '${j['value'] ?? ''}',
        secret: j['secret'] == true,
      );
}

/// Entry returned by `GET /api/servers/:target/files`.
class QudsRemoteFileEntry {
  const QudsRemoteFileEntry({
    required this.name,
    required this.path,
    required this.type,
    required this.sizeBytes,
    required this.modifiedIso,
    required this.permissions,
    required this.extension,
    required this.mimeType,
    required this.isEditable,
    required this.isProtected,
  });

  final String name;
  final String path;
  final String type; // 'file' | 'dir'
  final int sizeBytes;
  final String modifiedIso;
  final String permissions;
  final String extension;
  final String mimeType;
  final bool isEditable;
  final bool isProtected;

  bool get isDir => type == 'dir';

  static QudsRemoteFileEntry fromJson(Map<String, Object?> j) =>
      QudsRemoteFileEntry(
        name: '${j['name'] ?? ''}',
        path: '${j['path'] ?? ''}',
        type: '${j['type'] ?? 'file'}',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        modifiedIso: '${j['modifiedIso'] ?? ''}',
        permissions: '${j['permissions'] ?? ''}',
        extension: '${j['extension'] ?? ''}',
        mimeType: '${j['mimeType'] ?? ''}',
        isEditable: j['isEditable'] == true,
        isProtected: j['isProtected'] == true,
      );
}

/// Directory listing returned by `GET /api/servers/:target/files`.
class QudsRemoteFileListing {
  const QudsRemoteFileListing({
    required this.siteDir,
    required this.path,
    required this.parentPath,
    required this.entries,
    required this.totalEntries,
    required this.truncated,
  });

  final String siteDir;
  final String path;
  final String parentPath;
  final List<QudsRemoteFileEntry> entries;
  final int totalEntries;
  final bool truncated;

  static QudsRemoteFileListing fromJson(Map<String, Object?> j) {
    final raw = (j['entries'] as List?) ?? const [];
    return QudsRemoteFileListing(
      siteDir: '${j['siteDir'] ?? ''}',
      path: '${j['path'] ?? ''}',
      parentPath: '${j['parentPath'] ?? ''}',
      entries: [
        for (final item in raw)
          if (item is Map)
            QudsRemoteFileEntry.fromJson(item.cast<String, Object?>()),
      ],
      totalEntries: (j['totalEntries'] as num?)?.toInt() ?? raw.length,
      truncated: j['truncated'] == true,
    );
  }
}

/// Detailed file/folder properties returned by `GET /api/servers/:target/files/stat`.
class QudsRemoteFileStat {
  const QudsRemoteFileStat({
    required this.name,
    required this.path,
    required this.type,
    required this.sizeBytes,
    required this.modifiedIso,
    required this.changedIso,
    required this.permissions,
    required this.modeOctal,
    required this.extension,
    required this.mimeType,
    required this.isText,
    required this.isEditable,
    required this.isProtected,
    this.sha256,
    this.lineCount,
    this.childCount,
  });

  final String name;
  final String path;
  final String type;
  final int sizeBytes;
  final String modifiedIso;
  final String changedIso;
  final String permissions;
  final String modeOctal;
  final String extension;
  final String mimeType;
  final bool isText;
  final bool isEditable;
  final bool isProtected;
  final String? sha256;
  final int? lineCount;
  final int? childCount;

  bool get isDir => type == 'dir';

  static QudsRemoteFileStat fromJson(Map<String, Object?> j) =>
      QudsRemoteFileStat(
        name: '${j['name'] ?? ''}',
        path: '${j['path'] ?? ''}',
        type: '${j['type'] ?? 'file'}',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        modifiedIso: '${j['modifiedIso'] ?? ''}',
        changedIso: '${j['changedIso'] ?? ''}',
        permissions: '${j['permissions'] ?? ''}',
        modeOctal: '${j['modeOctal'] ?? ''}',
        extension: '${j['extension'] ?? ''}',
        mimeType: '${j['mimeType'] ?? ''}',
        isText: j['isText'] == true,
        isEditable: j['isEditable'] == true,
        isProtected: j['isProtected'] == true,
        sha256: j['sha256']?.toString(),
        lineCount: (j['lineCount'] as num?)?.toInt(),
        childCount: (j['childCount'] as num?)?.toInt(),
      );
}

/// File contents returned by `GET /api/servers/:target/files/read`.
class QudsRemoteFileContent {
  const QudsRemoteFileContent({
    required this.name,
    required this.path,
    required this.encoding,
    required this.content,
    required this.sizeBytes,
    required this.sha256,
    required this.modifiedIso,
    required this.mimeType,
    this.lineCount,
  });

  final String name;
  final String path;
  final String encoding; // 'utf8' | 'base64'
  final String content;
  final int sizeBytes;
  final String sha256;
  final String modifiedIso;
  final String mimeType;
  final int? lineCount;

  static QudsRemoteFileContent fromJson(Map<String, Object?> j) =>
      QudsRemoteFileContent(
        name: '${j['name'] ?? ''}',
        path: '${j['path'] ?? ''}',
        encoding: '${j['encoding'] ?? 'utf8'}',
        content: '${j['content'] ?? ''}',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        sha256: '${j['sha256'] ?? ''}',
        modifiedIso: '${j['modifiedIso'] ?? ''}',
        mimeType: '${j['mimeType'] ?? ''}',
        lineCount: (j['lineCount'] as num?)?.toInt(),
      );
}

/// Result returned by `POST /api/sites/create`.
class QudsCreatedSiteResult {
  const QudsCreatedSiteResult({
    required this.rootDir,
    required this.createdFiles,
    required this.started,
    this.siteId,
    this.port,
  });

  final String rootDir;
  final List<String> createdFiles;
  final bool started;
  final String? siteId;
  final int? port;

  static QudsCreatedSiteResult fromJson(Map<String, Object?> j) {
    final site = (j['site'] as Map?)?.cast<String, Object?>() ?? const {};
    final files = (j['createdFiles'] as List?) ?? const [];
    return QudsCreatedSiteResult(
      rootDir: '${j['rootDir'] ?? ''}',
      createdFiles: [for (final f in files) '$f'],
      started: j['server'] is Map,
      siteId: site['id']?.toString(),
      port: (site['port'] as num?)?.toInt(),
    );
  }
}

/// Remote host machine hardware specifications & real-time health status.
class QudsHostSpecsInfo {
  const QudsHostSpecsInfo({
    required this.hostname,
    required this.os,
    required this.osPrettyName,
    required this.architecture,
    required this.cpuModel,
    required this.cpuCores,
    required this.loadAvg1m,
    required this.loadAvg5m,
    required this.loadAvg15m,
    required this.cpuUsagePct,
    required this.memTotalMb,
    required this.memUsedMb,
    required this.memAvailableMb,
    required this.memUsagePct,
    required this.diskTotalGb,
    required this.diskUsedGb,
    required this.diskFreeGb,
    required this.diskUsagePct,
    required this.uptimeSeconds,
    required this.dartVersion,
    required this.panelRssMb,
    required this.healthStatus,
    this.healthNotes = const [],
    this.sampledAtIso = '',
  });

  final String hostname;
  final String os;
  final String osPrettyName;
  final String architecture;
  final String cpuModel;
  final int cpuCores;
  final double loadAvg1m;
  final double loadAvg5m;
  final double loadAvg15m;
  final double cpuUsagePct;
  final int memTotalMb;
  final int memUsedMb;
  final int memAvailableMb;
  final double memUsagePct;
  final double diskTotalGb;
  final double diskUsedGb;
  final double diskFreeGb;
  final double diskUsagePct;
  final int uptimeSeconds;
  final String dartVersion;
  final double panelRssMb;
  final String healthStatus; // healthy | elevated | critical
  final List<String> healthNotes;
  final String sampledAtIso;

  static QudsHostSpecsInfo fromJson(Map<String, Object?> j) {
    final notesRaw = (j['healthNotes'] as List?) ?? const [];
    return QudsHostSpecsInfo(
      hostname: '${j['hostname'] ?? 'unknown'}',
      os: '${j['os'] ?? ''}',
      osPrettyName: '${j['osPrettyName'] ?? j['os'] ?? 'Server'}',
      architecture: '${j['architecture'] ?? ''}',
      cpuModel: '${j['cpuModel'] ?? ''}',
      cpuCores: (j['cpuCores'] as num?)?.toInt() ?? 1,
      loadAvg1m: (j['loadAvg1m'] as num?)?.toDouble() ?? 0,
      loadAvg5m: (j['loadAvg5m'] as num?)?.toDouble() ?? 0,
      loadAvg15m: (j['loadAvg15m'] as num?)?.toDouble() ?? 0,
      cpuUsagePct: (j['cpuUsagePct'] as num?)?.toDouble() ?? 0,
      memTotalMb: (j['memTotalMb'] as num?)?.toInt() ?? 0,
      memUsedMb: (j['memUsedMb'] as num?)?.toInt() ?? 0,
      memAvailableMb: (j['memAvailableMb'] as num?)?.toInt() ?? 0,
      memUsagePct: (j['memUsagePct'] as num?)?.toDouble() ?? 0,
      diskTotalGb: (j['diskTotalGb'] as num?)?.toDouble() ?? 0,
      diskUsedGb: (j['diskUsedGb'] as num?)?.toDouble() ?? 0,
      diskFreeGb: (j['diskFreeGb'] as num?)?.toDouble() ?? 0,
      diskUsagePct: (j['diskUsagePct'] as num?)?.toDouble() ?? 0,
      uptimeSeconds: (j['uptimeSeconds'] as num?)?.toInt() ?? 0,
      dartVersion: '${j['dartVersion'] ?? ''}',
      panelRssMb: (j['panelRssMb'] as num?)?.toDouble() ?? 0,
      healthStatus: '${j['healthStatus'] ?? 'healthy'}',
      healthNotes: [for (final n in notesRaw) '$n'],
      sampledAtIso: '${j['sampledAtIso'] ?? ''}',
    );
  }
}

/// One Dart/pub.dev dependency inside a project's `pubspec.yaml`.
class QudsProjectPackageInfo {
  const QudsProjectPackageInfo({
    required this.name,
    required this.constraint,
    this.resolvedVersion,
    this.isCore = false,
  });

  final String name;
  final String constraint;
  final String? resolvedVersion;
  final bool isCore;

  static QudsProjectPackageInfo fromJson(Map<String, Object?> j) =>
      QudsProjectPackageInfo(
        name: '${j['name'] ?? ''}',
        constraint: '${j['constraint'] ?? 'any'}',
        resolvedVersion: j['resolvedVersion']?.toString(),
        isCore: j['isCore'] == true,
      );
}

/// Complete snapshot of project packages, active framework, plugins & native libs.
class QudsProjectPackagesSnapshot {
  const QudsProjectPackagesSnapshot({
    this.hasPubspec = false,
    this.dependencies = const [],
    this.framework,
    this.plugins = const [],
    this.nativeLibraries = const [],
    this.pubOk = true,
    this.pubOutput = '',
  });

  final bool hasPubspec;
  final List<QudsProjectPackageInfo> dependencies;
  final String? framework;
  final List<String> plugins;
  final List<String> nativeLibraries;
  final bool pubOk;
  final String pubOutput;

  static QudsProjectPackagesSnapshot fromJson(Map<String, Object?> j) {
    final depsRaw = (j['dependencies'] as List?) ?? const [];
    final pluginsRaw = (j['plugins'] as List?) ?? const [];
    final nativeRaw = (j['nativeLibraries'] as List?) ?? const [];
    return QudsProjectPackagesSnapshot(
      hasPubspec: j['hasPubspec'] == true,
      dependencies: [
        for (final d in depsRaw)
          if (d is Map)
            QudsProjectPackageInfo.fromJson(d.cast<String, Object?>()),
      ],
      framework: j['framework']?.toString(),
      plugins: [for (final p in pluginsRaw) '$p'],
      nativeLibraries: [for (final n in nativeRaw) '$n'],
      pubOk: j['pubOk'] != false,
      pubOutput: '${j['pubOutput'] ?? ''}',
    );
  }
}

/// Project `startup` hook configuration and execution state.
class QudsStartupInfo {
  const QudsStartupInfo({
    this.configured = false,
    this.scriptExists = false,
    this.mode = 'once',
    this.script,
    this.commands = const [],
    this.failFast = true,
    this.timeoutSec = 120,
    this.hasRun = false,
    this.runCount = 0,
    this.lastRunAtIso,
    this.lastTrigger,
    this.lastOk,
    this.lastDurationMs,
    this.lastOutput = '',
    this.lastError,
  });

  final bool configured;
  final bool scriptExists;
  final String mode; // once | every_boot | manual
  final String? script;
  final List<String> commands;
  final bool failFast;
  final int timeoutSec;
  final bool hasRun;
  final int runCount;
  final String? lastRunAtIso;
  final String? lastTrigger;
  final bool? lastOk;
  final int? lastDurationMs;
  final String lastOutput;
  final String? lastError;

  static QudsStartupInfo fromJson(Map<String, Object?> j) {
    final cfg = (j['config'] as Map?)?.cast<String, Object?>() ?? const {};
    final st = (j['state'] as Map?)?.cast<String, Object?>() ?? const {};
    final cmdsRaw = (cfg['commands'] as List?) ?? const [];
    return QudsStartupInfo(
      configured: j['configured'] == true || cfg['configured'] == true,
      scriptExists: j['scriptExists'] == true,
      mode: '${cfg['mode'] ?? 'once'}',
      script: cfg['script']?.toString(),
      commands: [for (final c in cmdsRaw) '$c'],
      failFast: cfg['failFast'] != false,
      timeoutSec: (cfg['timeoutSec'] as num?)?.toInt() ?? 120,
      hasRun: st['hasRun'] == true,
      runCount: (st['runCount'] as num?)?.toInt() ?? 0,
      lastRunAtIso: st['lastRunAtIso']?.toString(),
      lastTrigger: st['lastTrigger']?.toString(),
      lastOk: st['lastOk'] is bool ? st['lastOk'] as bool : null,
      lastDurationMs: (st['lastDurationMs'] as num?)?.toInt(),
      lastOutput: '${st['lastOutput'] ?? j['output'] ?? ''}',
      lastError: st['lastError']?.toString() ?? j['error']?.toString(),
    );
  }
}

/// One file entry in a remote sync manifest (`GET /sync/manifest`).
class QudsSyncManifestEntry {
  const QudsSyncManifestEntry({
    required this.path,
    required this.sizeBytes,
    required this.sha256,
    required this.modifiedIso,
    required this.isBinary,
  });

  final String path;
  final int sizeBytes;
  final String sha256;
  final String modifiedIso;
  final bool isBinary;

  static QudsSyncManifestEntry fromJson(Map<String, Object?> j) =>
      QudsSyncManifestEntry(
        path: '${j['path'] ?? ''}',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        sha256: '${j['sha256'] ?? ''}',
        modifiedIso: '${j['modifiedIso'] ?? ''}',
        isBinary: j['isBinary'] == true,
      );
}

/// Complete remote sync manifest snapshot.
class QudsSyncManifest {
  const QudsSyncManifest({
    required this.rootDir,
    required this.files,
    required this.totalFiles,
    required this.totalBytes,
    required this.generatedAtIso,
  });

  final String rootDir;
  final List<QudsSyncManifestEntry> files;
  final int totalFiles;
  final int totalBytes;
  final String generatedAtIso;

  static QudsSyncManifest fromJson(Map<String, Object?> j) {
    final raw = (j['files'] as List?) ?? const [];
    return QudsSyncManifest(
      rootDir: '${j['rootDir'] ?? ''}',
      files: [
        for (final f in raw)
          if (f is Map)
            QudsSyncManifestEntry.fromJson(f.cast<String, Object?>()),
      ],
      totalFiles: (j['totalFiles'] as num?)?.toInt() ?? raw.length,
      totalBytes: (j['totalBytes'] as num?)?.toInt() ?? 0,
      generatedAtIso: '${j['generatedAtIso'] ?? ''}',
    );
  }
}
