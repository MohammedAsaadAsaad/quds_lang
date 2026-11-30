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
  final List<QudsTelemetryPoint> history;

  int get totalAlerts => rateLimited429 + overloaded503 + memoryShed503;

  static QudsNodeOverview fromJson(Map<String, Object?> json) {
    final s = (json['summary'] as Map?)?.cast<String, Object?>() ?? const {};
    final histRaw = (json['history'] as List?) ?? const [];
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
