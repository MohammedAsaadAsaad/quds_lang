/// Pure-Dart protocol, signed manifests, semantic version checks, deterministic
/// staged rollout bucketing, and compact Delta Patching for **Quds CodePush**.
///
/// Zero `dart:io` dependencies — shared by Flutter iOS/Android/Desktop/Web
/// clients and the `qweb` CodePush server.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import '../interpreter/qbc_format.dart';

/// When a downloaded and verified CodePush release should become active.
enum QudsCodePushActivationMode {
  /// Stage silently and activate on the next clean app start (safest default).
  onNextRestart,

  /// Activate immediately via hot-swap after passing signature & bytecode checks.
  immediateHotSwap,
}

/// Lifecycle state of an A/B release slot on the client device.
enum QudsCodePushSlotStatus {
  empty,
  pending,
  confirmed,
  failed,
}

/// Semantic version helper (`major.minor.patch`) for `minNativeVersion` gating.
abstract final class QudsCodePushVersion {
  static List<int> parse(String raw) {
    final cleaned = raw.trim().split(RegExp(r'[-+]')).first;
    final parts = cleaned.split('.');
    return [
      for (var i = 0; i < 3; i++)
        i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
    ];
  }

  /// Returns `true` when [currentNative] >= [minNative].
  static bool isCompatible(String currentNative, String minNative) {
    final cur = parse(currentNative);
    final req = parse(minNative);
    for (var i = 0; i < 3; i++) {
      if (cur[i] != req[i]) return cur[i] > req[i];
    }
    return true;
  }
}

/// Deterministic staged rollout bucketing (`0..99`) using SHA-256.
abstract final class QudsCodePushRollout {
  /// Maps `(deviceId, releaseId)` deterministically to a bucket in `0..99`.
  static int bucketFor(String deviceId, String releaseId) {
    final digest = qudsSha256Bytes(utf8.encode('$deviceId::$releaseId'));
    final val = (digest[0] << 8) | digest[1];
    return val % 100;
  }

  /// Returns `true` if [deviceId] falls inside [rolloutPercent] (`0..100`).
  static bool isEligible(
    String deviceId,
    String releaseId,
    int rolloutPercent,
  ) {
    if (rolloutPercent <= 0) return false;
    if (rolloutPercent >= 100) return true;
    return bucketFor(deviceId, releaseId) < rolloutPercent;
  }
}

/// Signed release manifest published by `quds push release`.
class QudsCodePushReleaseManifest {
  const QudsCodePushReleaseManifest({
    required this.appId,
    required this.channel,
    required this.releaseId,
    required this.version,
    required this.minNativeVersion,
    this.hostApiVersion = 1,
    this.rolloutPercent = 100,
    this.mandatory = false,
    this.activationMode = QudsCodePushActivationMode.onNextRestart,
    required this.bundleSha256,
    required this.bundleSizeBytes,
    required this.fileHashes,
    required this.createdAtIso,
    this.notes = '',
    this.isRolledBack = false,
    this.isHalted = false,
    this.autoHaltThreshold = 3,
    this.manifestSignatureBase64Url = '',
    this.signerPublicKeyBase64Url = '',
  });

  final String appId;
  final String channel;
  final String releaseId;
  final String version;
  final String minNativeVersion;
  final int hostApiVersion;
  final int rolloutPercent;
  final bool mandatory;
  final QudsCodePushActivationMode activationMode;
  final String bundleSha256;
  final int bundleSizeBytes;
  final Map<String, String> fileHashes;
  final String createdAtIso;
  final String notes;
  final bool isRolledBack;
  final bool isHalted;
  final int autoHaltThreshold;
  final String manifestSignatureBase64Url;
  final String signerPublicKeyBase64Url;

  /// Canonical JSON payload covered by the Ed25519 manifest signature
  /// (excludes mutable server-side operational fields like `rolloutPercent` and
  /// `isRolledBack`, locking immutable identity, compatibility, and bundle hash).
  String canonicalSigningPayload() {
    final sortedHashes = Map<String, String>.fromEntries(
      fileHashes.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
    return jsonEncode({
      'appId': appId,
      'channel': channel,
      'releaseId': releaseId,
      'version': version,
      'minNativeVersion': minNativeVersion,
      'hostApiVersion': hostApiVersion,
      'mandatory': mandatory,
      'activationMode': activationMode.name,
      'bundleSha256': bundleSha256,
      'bundleSizeBytes': bundleSizeBytes,
      'fileHashes': sortedHashes,
      'createdAtIso': createdAtIso,
    });
  }

  /// Returns a copy signed with the 32-byte Ed25519 [signingSeed].
  QudsCodePushReleaseManifest sign(Uint8List signingSeed) {
    final pubKey = ed25519PublicKeyFromSeed(signingSeed);
    final sig =
        ed25519Sign(signingSeed, utf8.encode(canonicalSigningPayload()));
    return copyWith(
      manifestSignatureBase64Url: base64UrlEncode(sig).replaceAll('=', ''),
      signerPublicKeyBase64Url: base64UrlEncode(pubKey).replaceAll('=', ''),
    );
  }

  /// Verifies the manifest's Ed25519 signature against [trustedPublicKey].
  bool verifySignature(Uint8List trustedPublicKey) {
    if (manifestSignatureBase64Url.isEmpty ||
        signerPublicKeyBase64Url.isEmpty) {
      return false;
    }
    try {
      final pub = decodeBase64UrlStrict(signerPublicKeyBase64Url);
      if (!constantTimeBytesEqual(pub, trustedPublicKey)) return false;
      final sig = decodeBase64UrlStrict(manifestSignatureBase64Url);
      return ed25519Verify(pub, utf8.encode(canonicalSigningPayload()), sig);
    } catch (_) {
      return false;
    }
  }

  QudsCodePushReleaseManifest copyWith({
    int? rolloutPercent,
    bool? isRolledBack,
    bool? isHalted,
    String? manifestSignatureBase64Url,
    String? signerPublicKeyBase64Url,
  }) =>
      QudsCodePushReleaseManifest(
        appId: appId,
        channel: channel,
        releaseId: releaseId,
        version: version,
        minNativeVersion: minNativeVersion,
        hostApiVersion: hostApiVersion,
        rolloutPercent: rolloutPercent ?? this.rolloutPercent,
        mandatory: mandatory,
        activationMode: activationMode,
        bundleSha256: bundleSha256,
        bundleSizeBytes: bundleSizeBytes,
        fileHashes: fileHashes,
        createdAtIso: createdAtIso,
        notes: notes,
        isRolledBack: isRolledBack ?? this.isRolledBack,
        isHalted: isHalted ?? this.isHalted,
        autoHaltThreshold: autoHaltThreshold,
        manifestSignatureBase64Url:
            manifestSignatureBase64Url ?? this.manifestSignatureBase64Url,
        signerPublicKeyBase64Url:
            signerPublicKeyBase64Url ?? this.signerPublicKeyBase64Url,
      );

  Map<String, Object?> toJson() => {
        'appId': appId,
        'channel': channel,
        'releaseId': releaseId,
        'version': version,
        'minNativeVersion': minNativeVersion,
        'hostApiVersion': hostApiVersion,
        'rolloutPercent': rolloutPercent,
        'mandatory': mandatory,
        'activationMode': activationMode.name,
        'bundleSha256': bundleSha256,
        'bundleSizeBytes': bundleSizeBytes,
        'fileHashes': fileHashes,
        'createdAtIso': createdAtIso,
        'notes': notes,
        'isRolledBack': isRolledBack,
        'isHalted': isHalted,
        'autoHaltThreshold': autoHaltThreshold,
        'manifestSignatureBase64Url': manifestSignatureBase64Url,
        'signerPublicKeyBase64Url': signerPublicKeyBase64Url,
      };

  static QudsCodePushReleaseManifest fromJson(Map<String, Object?> json) {
    final rawHashes = json['fileHashes'];
    final hashes = <String, String>{};
    if (rawHashes is Map) {
      for (final e in rawHashes.entries) {
        hashes['${e.key}'] = '${e.value}';
      }
    }
    final modeName = '${json['activationMode'] ?? 'onNextRestart'}';
    final mode = modeName == QudsCodePushActivationMode.immediateHotSwap.name
        ? QudsCodePushActivationMode.immediateHotSwap
        : QudsCodePushActivationMode.onNextRestart;
    return QudsCodePushReleaseManifest(
      appId: '${json['appId'] ?? ''}',
      channel: '${json['channel'] ?? 'prod'}',
      releaseId: '${json['releaseId'] ?? ''}',
      version: '${json['version'] ?? '0.0.0'}',
      minNativeVersion: '${json['minNativeVersion'] ?? '0.0.0'}',
      hostApiVersion: (json['hostApiVersion'] as num?)?.toInt() ?? 1,
      rolloutPercent: (json['rolloutPercent'] as num?)?.toInt() ?? 100,
      mandatory: json['mandatory'] == true,
      activationMode: mode,
      bundleSha256: '${json['bundleSha256'] ?? ''}',
      bundleSizeBytes: (json['bundleSizeBytes'] as num?)?.toInt() ?? 0,
      fileHashes: Map.unmodifiable(hashes),
      createdAtIso: '${json['createdAtIso'] ?? ''}',
      notes: '${json['notes'] ?? ''}',
      isRolledBack: json['isRolledBack'] == true,
      isHalted: json['isHalted'] == true,
      autoHaltThreshold: (json['autoHaltThreshold'] as num?)?.toInt() ?? 3,
      manifestSignatureBase64Url: '${json['manifestSignatureBase64Url'] ?? ''}',
      signerPublicKeyBase64Url: '${json['signerPublicKeyBase64Url'] ?? ''}',
    );
  }
}

/// Compact file-level delta patch between two [QbcBundle] versions.
///
/// Only transmits added/modified files and deleted paths, slashing OTA transfer
/// size on multi-file apps. Note: when signed `.qbc` binary verification is
/// required, the server also returns the exact signed `.qbc` header/signature
/// or the client reconstructs & verifies every file's SHA-256 against the
/// Ed25519-signed [QudsCodePushReleaseManifest.fileHashes].
class QudsCodePushDeltaPatch {
  const QudsCodePushDeltaPatch({
    required this.fromReleaseId,
    required this.toReleaseId,
    required this.targetEntryPoint,
    required this.addedOrModifiedFiles,
    required this.deletedPaths,
    required this.targetMetadata,
    required this.targetFileHashes,
  });

  final String fromReleaseId;
  final String toReleaseId;
  final String targetEntryPoint;
  final Map<String, String> addedOrModifiedFiles;
  final List<String> deletedPaths;
  final Map<String, Object?> targetMetadata;
  final Map<String, String> targetFileHashes;

  /// Computes a minimal delta patch transforming [base] into [target].
  static QudsCodePushDeltaPatch compute({
    required String fromReleaseId,
    required String toReleaseId,
    required QbcBundle base,
    required QbcBundle target,
  }) {
    final baseHashes = base.computeFileHashes();
    final targetHashes = target.computeFileHashes();
    final changed = <String, String>{};
    for (final entry in target.files.entries) {
      if (baseHashes[entry.key] != targetHashes[entry.key]) {
        changed[entry.key] = entry.value;
      }
    }
    final deleted = <String>[
      for (final p in base.files.keys)
        if (!target.files.containsKey(p)) p,
    ]..sort();

    return QudsCodePushDeltaPatch(
      fromReleaseId: fromReleaseId,
      toReleaseId: toReleaseId,
      targetEntryPoint: target.entryPoint,
      addedOrModifiedFiles: Map.unmodifiable(changed),
      deletedPaths: List.unmodifiable(deleted),
      targetMetadata: target.metadata,
      targetFileHashes: Map.unmodifiable(targetHashes),
    );
  }

  /// Applies this patch onto [base] and verifies every resulting file's SHA-256
  /// against [expectedSignedFileHashes] from the Ed25519-signed manifest.
  QbcBundle applyTo(
    QbcBundle base, {
    required Map<String, String> expectedSignedFileHashes,
  }) {
    final nextFiles = Map<String, String>.from(base.files);
    for (final path in deletedPaths) {
      nextFiles.remove(path);
    }
    nextFiles.addAll(addedOrModifiedFiles);

    final rebuilt = QbcBundle.compileFromSources(
      entryPoint: targetEntryPoint,
      files: nextFiles,
      metadata: targetMetadata,
    );
    final actualHashes = rebuilt.computeFileHashes();
    if (actualHashes.length != expectedSignedFileHashes.length) {
      throw const QbcException(
        'QBC03',
        'Delta patch file count does not match signed release manifest.',
      );
    }
    for (final entry in expectedSignedFileHashes.entries) {
      if (actualHashes[entry.key] != entry.value) {
        throw QbcException(
          'QBC03',
          'Delta patch hash mismatch for `${entry.key}`.',
        );
      }
    }
    return rebuilt;
  }

  Map<String, Object?> toJson() => {
        'fromReleaseId': fromReleaseId,
        'toReleaseId': toReleaseId,
        'targetEntryPoint': targetEntryPoint,
        'addedOrModifiedFiles': addedOrModifiedFiles,
        'deletedPaths': deletedPaths,
        'targetMetadata': targetMetadata,
        'targetFileHashes': targetFileHashes,
      };

  static QudsCodePushDeltaPatch fromJson(Map<String, Object?> json) {
    final rawChanged = json['addedOrModifiedFiles'];
    final changed = <String, String>{};
    if (rawChanged is Map) {
      for (final e in rawChanged.entries) {
        changed['${e.key}'] = '${e.value}';
      }
    }
    final rawHashes = json['targetFileHashes'];
    final hashes = <String, String>{};
    if (rawHashes is Map) {
      for (final e in rawHashes.entries) {
        hashes['${e.key}'] = '${e.value}';
      }
    }
    final rawMeta = json['targetMetadata'];
    final meta = rawMeta is Map
        ? Map<String, Object?>.from(rawMeta)
        : const <String, Object?>{};
    final rawDeleted = json['deletedPaths'];
    final deleted = rawDeleted is List
        ? [for (final d in rawDeleted) '$d']
        : const <String>[];
    return QudsCodePushDeltaPatch(
      fromReleaseId: '${json['fromReleaseId'] ?? ''}',
      toReleaseId: '${json['toReleaseId'] ?? ''}',
      targetEntryPoint: '${json['targetEntryPoint'] ?? 'main.quds'}',
      addedOrModifiedFiles: Map.unmodifiable(changed),
      deletedPaths: List.unmodifiable(deleted),
      targetMetadata: Map.unmodifiable(meta),
      targetFileHashes: Map.unmodifiable(hashes),
    );
  }
}

/// Response returned by `GET /api/codepush/check`.
class QudsCodePushCheckResponse {
  const QudsCodePushCheckResponse({
    required this.updateAvailable,
    this.manifest,
    this.downloadPath,
    this.deltaPath,
    this.reason = '',
  });

  final bool updateAvailable;
  final QudsCodePushReleaseManifest? manifest;
  final String? downloadPath;
  final String? deltaPath;
  final String reason;

  Map<String, Object?> toJson() => {
        'updateAvailable': updateAvailable,
        if (manifest != null) 'manifest': manifest!.toJson(),
        if (downloadPath != null) 'downloadPath': downloadPath,
        if (deltaPath != null) 'deltaPath': deltaPath,
        'reason': reason,
      };

  static QudsCodePushCheckResponse fromJson(Map<String, Object?> json) =>
      QudsCodePushCheckResponse(
        updateAvailable: json['updateAvailable'] == true,
        manifest: json['manifest'] is Map
            ? QudsCodePushReleaseManifest.fromJson(
                Map<String, Object?>.from(json['manifest']! as Map),
              )
            : null,
        downloadPath: json['downloadPath'] as String?,
        deltaPath: json['deltaPath'] as String?,
        reason: '${json['reason'] ?? ''}',
      );
}

/// Persistent storage contract for A/B CodePush slots, staging downloads, and
/// crash-safe atomic state metadata.
abstract class QudsCodePushStorage {
  Future<String?> readStateJson();

  /// Must atomically replace state metadata (e.g. write `.tmp` + rename).
  Future<void> writeStateJsonAtomic(String jsonText);

  /// Reads raw `.qbc` bytes from slot (`'a'` or `'b'`).
  Future<Uint8List?> readSlotBytes(String slot);

  /// Atomically writes verified `.qbc` bytes to inactive slot (`'a'` or `'b'`).
  Future<void> writeSlotBytesAtomic(String slot, Uint8List bytes);

  /// Reads partial staging bytes for [releaseId] (enables download resume).
  Future<Uint8List?> readStagingBytes(String releaseId);

  /// Appends or writes staging bytes for [releaseId].
  Future<void> writeStagingBytes(String releaseId, Uint8List bytes);

  /// Deletes temporary staging bytes for [releaseId].
  Future<void> clearStaging(String releaseId);
}

/// In-memory [QudsCodePushStorage] for Flutter Web, unit tests, and ephemeral hosts.
class QudsMemoryCodePushStorage implements QudsCodePushStorage {
  String? _state;
  final Map<String, Uint8List> _slots = {};
  final Map<String, Uint8List> _staging = {};

  @override
  Future<String?> readStateJson() async => _state;

  @override
  Future<void> writeStateJsonAtomic(String jsonText) async {
    _state = jsonText;
  }

  @override
  Future<Uint8List?> readSlotBytes(String slot) async => _slots[slot];

  @override
  Future<void> writeSlotBytesAtomic(String slot, Uint8List bytes) async {
    _slots[slot] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> readStagingBytes(String releaseId) async =>
      _staging[releaseId];

  @override
  Future<void> writeStagingBytes(String releaseId, Uint8List bytes) async {
    _staging[releaseId] = Uint8List.fromList(bytes);
  }

  @override
  Future<void> clearStaging(String releaseId) async {
    _staging.remove(releaseId);
  }
}

/// Network transport contract for checking, downloading (with Range resume),
/// and reporting CodePush boot telemetry.
abstract class QudsCodePushTransport {
  Future<QudsCodePushCheckResponse> checkUpdate({
    required String appId,
    required String channel,
    required String nativeVersion,
    required int hostApiVersion,
    required String deviceId,
    String? currentReleaseId,
    Set<String> blacklistedReleases = const {},
  });

  /// Downloads release bytes starting at [rangeStartByte] (supports interrupted
  /// download resume!).
  Future<Uint8List> downloadReleaseBytes({
    required String appId,
    required String releaseId,
    int rangeStartByte = 0,
  });

  /// Optional compact delta patch download from [fromReleaseId] to [toReleaseId].
  Future<QudsCodePushDeltaPatch?> downloadDeltaPatch({
    required String appId,
    required String fromReleaseId,
    required String toReleaseId,
  });

  /// Reports boot outcome so the server can auto-halt faulty rollouts.
  Future<void> reportBootOutcome({
    required String appId,
    required String channel,
    required String releaseId,
    required String deviceId,
    required bool succeeded,
    String? errorMessage,
  });
}
