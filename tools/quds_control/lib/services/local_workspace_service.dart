/// Local Pull → Edit & Test → Diff & Push Workspace Engine for `Quds Web Control`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import 'panel_api_client.dart';

/// Persisted sync metadata saved inside `<workspace>/.quds_sync.json`.
class LocalSyncMetadata {
  const LocalSyncMetadata({
    required this.nodeId,
    required this.targetId,
    required this.remoteRootDir,
    required this.pulledAtIso,
    required this.baselineSha256,
  });

  final String nodeId;
  final String targetId;
  final String remoteRootDir;
  final String pulledAtIso;
  final Map<String, String> baselineSha256;

  Map<String, Object?> toJson() => {
        'nodeId': nodeId,
        'targetId': targetId,
        'remoteRootDir': remoteRootDir,
        'pulledAtIso': pulledAtIso,
        'baselineSha256': baselineSha256,
      };

  static LocalSyncMetadata? tryLoad(String localDir) {
    final f = File('$localDir${Platform.pathSeparator}.quds_sync.json');
    if (!f.existsSync()) return null;
    try {
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is! Map) return null;
      final baseRaw =
          (decoded['baselineSha256'] as Map?)?.cast<String, Object?>() ??
              const {};
      return LocalSyncMetadata(
        nodeId: '${decoded['nodeId'] ?? ''}',
        targetId: '${decoded['targetId'] ?? ''}',
        remoteRootDir: '${decoded['remoteRootDir'] ?? ''}',
        pulledAtIso: '${decoded['pulledAtIso'] ?? ''}',
        baselineSha256: {
          for (final e in baseRaw.entries) e.key: '${e.value}',
        },
      );
    } catch (_) {
      return null;
    }
  }

  void save(String localDir) {
    final f = File('$localDir${Platform.pathSeparator}.quds_sync.json');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n',
      flush: true,
    );
  }
}

/// Summary of uncommitted local changes relative to the last pull/push baseline.
class LocalWorkspaceDiff {
  const LocalWorkspaceDiff({
    required this.added,
    required this.modified,
    required this.deleted,
    required this.unchangedCount,
    required this.currentSha256,
  });

  final List<String> added;
  final List<String> modified;
  final List<String> deleted;
  final int unchangedCount;
  final Map<String, String> currentSha256;

  int get totalChanges => added.length + modified.length + deleted.length;
  bool get hasChanges => totalChanges > 0;
}

/// Manages local pulled copies of remote Quds Web projects and handles
/// pull, diff calculation, conflict-safe push, and local testing.
class LocalWorkspaceService {
  LocalWorkspaceService({this.baseDirOverride});

  final String? baseDirOverride;

  Future<Directory> _resolveBaseDir() async {
    if (baseDirOverride != null && baseDirOverride!.isNotEmpty) {
      final d = Directory(baseDirOverride!);
      if (!d.existsSync()) d.createSync(recursive: true);
      return d;
    }
    final support = await getApplicationSupportDirectory();
    final d = Directory(
      '${support.path}${Platform.pathSeparator}quds_web_workspaces',
    );
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  String _slug(String raw) {
    final clean = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return clean.isEmpty ? 'site' : clean;
  }

  Future<String> workspacePathFor(
    QudsControlNode node,
    QudsManagedServer server,
  ) async {
    final base = await _resolveBaseDir();
    final siteName = server.rootDir
            .split(RegExp(r'[/\\]'))
            .where((p) => p.isNotEmpty)
            .lastOrNull ??
        'site_${server.targetId}';
    final folder =
        '${_slug(node.label)}__${_slug(siteName)}_${server.targetId}';
    return '${base.path}${Platform.pathSeparator}$folder';
  }

  Future<bool> hasLocalWorkspace(
    QudsControlNode node,
    QudsManagedServer server,
  ) async {
    final dir = await workspacePathFor(node, server);
    return LocalSyncMetadata.tryLoad(dir) != null;
  }

  /// Pulls the entire remote site into the local workspace in batches.
  Future<({String localDir, int fileCount, LocalSyncMetadata meta})>
      pullFromRemote({
    required QudsControlNode node,
    required QudsManagedServer server,
    required QudsPanelApiClient apiClient,
    bool includeData = false,
    void Function(int done, int total)? onProgress,
  }) async {
    final localDir = await workspacePathFor(node, server);
    final dir = Directory(localDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final manifest = await apiClient.fetchSyncManifest(
      node,
      server.targetId,
      includeData: includeData,
    );

    final baseline = <String, String>{};
    final allPaths = [for (final f in manifest.files) f.path];
    var done = 0;

    // Pull in batches of 40 files so even big sites download in 1-3 requests.
    const batchSize = 40;
    for (var i = 0; i < allPaths.length; i += batchSize) {
      final chunk = allPaths.sublist(
        i,
        (i + batchSize).clamp(0, allPaths.length),
      );
      final batch = await apiClient.pullFilesBatch(
        node,
        server.targetId,
        chunk,
        includeData: includeData,
      );
      for (final fileMap in batch) {
        final rel = '${fileMap['path'] ?? ''}'.trim();
        if (rel.isEmpty) continue;
        final enc = '${fileMap['encoding'] ?? 'utf8'}';
        final content = '${fileMap['content'] ?? ''}';
        final sha = '${fileMap['sha256'] ?? ''}';
        final target = File(
          '$localDir${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}',
        );
        target.parent.createSync(recursive: true);
        if (enc == 'base64') {
          target.writeAsBytesSync(base64Decode(content), flush: true);
        } else {
          target.writeAsStringSync(content, flush: true);
        }
        baseline[rel] = sha;
        done++;
        onProgress?.call(done, allPaths.length);
      }
    }

    // Remove local stale files that no longer exist on the remote server.
    final localNow = _scanLocalFiles(localDir);
    for (final existingRel in localNow.keys) {
      if (!baseline.containsKey(existingRel)) {
        final f = File(
          '$localDir${Platform.pathSeparator}${existingRel.replaceAll('/', Platform.pathSeparator)}',
        );
        if (f.existsSync()) f.deleteSync();
      }
    }

    final meta = LocalSyncMetadata(
      nodeId: node.id,
      targetId: server.targetId,
      remoteRootDir: manifest.rootDir,
      pulledAtIso: DateTime.now().toUtc().toIso8601String(),
      baselineSha256: baseline,
    );
    meta.save(localDir);
    return (localDir: localDir, fileCount: baseline.length, meta: meta);
  }

  /// Scans local files and computes Added / Modified / Deleted diff vs baseline.
  LocalWorkspaceDiff computeDiff(String localDir) {
    final meta = LocalSyncMetadata.tryLoad(localDir);
    final baseline = meta?.baselineSha256 ?? const <String, String>{};
    final current = _scanLocalFiles(localDir);

    final added = <String>[];
    final modified = <String>[];
    final deleted = <String>[];
    var unchanged = 0;

    for (final e in current.entries) {
      final baseSha = baseline[e.key];
      if (baseSha == null) {
        added.add(e.key);
      } else if (baseSha != e.value) {
        modified.add(e.key);
      } else {
        unchanged++;
      }
    }
    for (final basePath in baseline.keys) {
      if (!current.containsKey(basePath)) {
        deleted.add(basePath);
      }
    }

    added.sort();
    modified.sort();
    deleted.sort();

    return LocalWorkspaceDiff(
      added: added,
      modified: modified,
      deleted: deleted,
      unchangedCount: unchanged,
      currentSha256: current,
    );
  }

  /// Pushes selected local changes back to the remote server and updates
  /// `.quds_sync.json` baseline on success.
  Future<Map<String, Object?>> pushToRemote({
    required QudsControlNode node,
    required QudsManagedServer server,
    required QudsPanelApiClient apiClient,
    required String localDir,
    Set<String>? selectedPaths,
    bool force = false,
    bool bumpCache = true,
    bool runStartup = false,
  }) async {
    final meta = LocalSyncMetadata.tryLoad(localDir);
    final baseline = Map<String, String>.from(
      meta?.baselineSha256 ?? const <String, String>{},
    );
    final diff = computeDiff(localDir);

    final upserts = <Map<String, Object?>>[];
    final deletes = <String>[];

    bool shouldInclude(String p) =>
        selectedPaths == null || selectedPaths.contains(p);

    for (final p in [...diff.added, ...diff.modified]) {
      if (!shouldInclude(p)) continue;
      final f = File(
        '$localDir${Platform.pathSeparator}${p.replaceAll('/', Platform.pathSeparator)}',
      );
      if (!f.existsSync()) continue;
      final bytes = f.readAsBytesSync();
      String encoding = 'utf8';
      String content;
      try {
        if (bytes.contains(0)) throw const FormatException('binary');
        content = utf8.decode(bytes, allowMalformed: false);
      } catch (_) {
        encoding = 'base64';
        content = base64Encode(bytes);
      }
      final baseSha = baseline[p];
      upserts.add({
        'path': p,
        'content': content,
        'encoding': encoding,
        if (baseSha != null && !force) 'expectedSha256': baseSha,
      });
    }

    for (final p in diff.deleted) {
      if (shouldInclude(p)) deletes.add(p);
    }

    final result = await apiClient.pushSyncBatch(
      node,
      server.targetId,
      upserts: upserts,
      deletes: deletes,
      force: force,
      bumpCache: bumpCache,
      runStartup: runStartup,
    );

    // Update baseline SHA-256 map with pushed files
    final written = (result['written'] as List?) ?? const [];
    for (final item in written) {
      if (item is Map) {
        final p = '${item['path'] ?? ''}';
        final sha = '${item['sha256'] ?? ''}';
        if (p.isNotEmpty && sha.isNotEmpty) baseline[p] = sha;
      }
    }
    final deleted = (result['deleted'] as List?) ?? const [];
    for (final d in deleted) {
      baseline.remove('$d');
    }

    LocalSyncMetadata(
      nodeId: node.id,
      targetId: server.targetId,
      remoteRootDir: meta?.remoteRootDir ?? server.rootDir,
      pulledAtIso: DateTime.now().toUtc().toIso8601String(),
      baselineSha256: baseline,
    ).save(localDir);

    return result;
  }

  Map<String, String> _scanLocalFiles(String localDir) {
    final root = Directory(localDir);
    if (!root.existsSync()) return const {};
    final out = <String, String>{};
    final rootPath = root.absolute.path;

    for (final entity in root.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final abs = entity.absolute.path;
      if (!abs.startsWith('$rootPath${Platform.pathSeparator}')) continue;
      final rel = abs
          .substring(rootPath.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      if (QudsPanelFileService.isSyncExcludedPath(rel,
          includeDataFiles: false)) {
        continue;
      }
      final bytes = entity.readAsBytesSync();
      out[rel] = panelSha256Hex(bytes);
    }
    return out;
  }
}
