import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Deterministic entry inside a `quds.lock` manifest.
class QudsLockEntry {
  const QudsLockEntry({
    required this.relativePath,
    required this.sizeBytes,
    required this.sha256,
  });

  final String relativePath;
  final int sizeBytes;
  final String sha256;

  Map<String, Object?> toJson() => {
        'path': relativePath,
        'bytes': sizeBytes,
        'sha256': sha256,
      };

  factory QudsLockEntry.fromJson(Map<String, Object?> map) => QudsLockEntry(
        relativePath: map['path'] as String,
        sizeBytes: (map['bytes'] as num).toInt(),
        sha256: map['sha256'] as String,
      );
}

/// Deterministic `quds.lock` document containing SHA-256 digests of project files.
class QudsLockfile {
  const QudsLockfile({
    required this.schemaVersion,
    required this.entries,
    required this.rootDigest,
  });

  final int schemaVersion;
  final List<QudsLockEntry> entries;
  final String rootDigest;

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': schemaVersion,
        'rootDigest': rootDigest,
        'entries': entries.map((e) => e.toJson()).toList(),
      });

  factory QudsLockfile.fromJsonString(String text) {
    final decoded = jsonDecode(text) as Map<String, Object?>;
    final rawEntries =
        (decoded['entries'] as List<Object?>).cast<Map<String, Object?>>();
    return QudsLockfile(
      schemaVersion: (decoded['schemaVersion'] as num).toInt(),
      rootDigest: decoded['rootDigest'] as String,
      entries: [for (final e in rawEntries) QudsLockEntry.fromJson(e)],
    );
  }
}

/// Generates a deterministic [QudsLockfile] hashing all `.quds`, `.qapp`, `.qpkg`,
/// and `pubspec.yaml` files under [projectRoot].
QudsLockfile generateQudsLockfile(Directory projectRoot) {
  final rootPath = projectRoot.absolute.path;
  final files = <File>[];

  void walk(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (name.startsWith('.') ||
          name == 'build' ||
          name == 'quds_gen' ||
          name == '_quds_sdk') {
        continue;
      }
      if (entity is Directory) {
        walk(entity);
      } else if (entity is File &&
          (name.endsWith('.quds') ||
              name.endsWith('.qapp') ||
              name.endsWith('.qpkg') ||
              name == 'pubspec.yaml')) {
        files.add(entity);
      }
    }
  }

  walk(projectRoot.absolute);

  final entries = <QudsLockEntry>[];
  for (final file in files) {
    var rel = file.absolute.path;
    if (rel.startsWith(rootPath)) {
      rel = rel.substring(rootPath.length);
      if (rel.startsWith('/') || rel.startsWith('\\')) rel = rel.substring(1);
    }
    rel = rel.replaceAll('\\', '/');
    final bytes = file.readAsBytesSync();
    entries.add(QudsLockEntry(
      relativePath: rel,
      sizeBytes: bytes.length,
      sha256: sha256.convert(bytes).toString(),
    ));
  }
  entries.sort((a, b) => a.relativePath.compareTo(b.relativePath));

  final rootBuf = StringBuffer();
  for (final e in entries) {
    rootBuf.writeln('${e.relativePath}:${e.sha256}');
  }
  final rootDigest = sha256.convert(utf8.encode(rootBuf.toString())).toString();

  return QudsLockfile(
    schemaVersion: 1,
    entries: entries,
    rootDigest: rootDigest,
  );
}

/// Verifies [projectRoot] against an existing [lockfile], returning a list of
/// mismatch/missing/extra file descriptions (empty list = 100% verified).
List<String> verifyQudsLockfile(Directory projectRoot, QudsLockfile lockfile) {
  final current = generateQudsLockfile(projectRoot);
  final curByPath = {for (final e in current.entries) e.relativePath: e};
  final lockByPath = {for (final e in lockfile.entries) e.relativePath: e};
  final issues = <String>[];

  for (final e in lockfile.entries) {
    final cur = curByPath[e.relativePath];
    if (cur == null) {
      issues.add('Missing locked file: ${e.relativePath}');
    } else if (cur.sha256 != e.sha256) {
      issues.add(
          'SHA-256 mismatch for ${e.relativePath} (expected ${e.sha256.substring(0, 12)}, got ${cur.sha256.substring(0, 12)})');
    }
  }
  for (final e in current.entries) {
    if (!lockByPath.containsKey(e.relativePath)) {
      issues.add('Unlocked file added: ${e.relativePath}');
    }
  }
  return issues;
}
