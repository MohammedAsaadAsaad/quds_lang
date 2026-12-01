/// Pure-Dart Fault-Tolerant **Quds CodePush** OTA Client (`QudsCodePushClient`).
///
/// Runs natively on iOS, Android, Desktop, and Web with **zero JIT** and **zero
/// Flutter Engine forks**, providing:
/// - **Two-Slot Atomic A/B Switching (`slot_a` / `slot_b` / `baseline`)**
/// - **Isolated Staging Downloads + HTTP Range Resume** (interrupted downloads
///   never touch the active release!)
/// - **3-Layer Verification Before Activation**: SHA-256 + Ed25519 signature
///   against pinned public key + static [QudsBytecodeVerifier]
/// - **Compact Delta Patching** with fallback to full `.qbc` download
/// - **Crash-Loop Immunity & Automatic Instant Rollback**: pending releases
///   that fail boot or crash before [confirmBoot] roll back to `lastGoodSlot`
///   (or bundled baseline), blacklist the bad release locally, and notify the
///   server to auto-halt the rollout.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import '../interpreter/qbc_format.dart';
import '../interpreter/session.dart';
import 'codepush_protocol.dart';

/// Metadata for a single A/B slot (`'a'` or `'b'`) stored in `state.json`.
class QudsCodePushSlotInfo {
  const QudsCodePushSlotInfo({
    this.releaseId,
    this.version,
    this.sha256,
    this.status = QudsCodePushSlotStatus.empty,
    this.bootAttempts = 0,
    this.activationMode = QudsCodePushActivationMode.onNextRestart,
  });

  final String? releaseId;
  final String? version;
  final String? sha256;
  final QudsCodePushSlotStatus status;
  final int bootAttempts;
  final QudsCodePushActivationMode activationMode;

  QudsCodePushSlotInfo copyWith({
    String? releaseId,
    String? version,
    String? sha256,
    QudsCodePushSlotStatus? status,
    int? bootAttempts,
    QudsCodePushActivationMode? activationMode,
  }) =>
      QudsCodePushSlotInfo(
        releaseId: releaseId ?? this.releaseId,
        version: version ?? this.version,
        sha256: sha256 ?? this.sha256,
        status: status ?? this.status,
        bootAttempts: bootAttempts ?? this.bootAttempts,
        activationMode: activationMode ?? this.activationMode,
      );

  Map<String, Object?> toJson() => {
        'releaseId': releaseId,
        'version': version,
        'sha256': sha256,
        'status': status.name,
        'bootAttempts': bootAttempts,
        'activationMode': activationMode.name,
      };

  static QudsCodePushSlotInfo fromJson(Map<String, Object?> json) {
    final statusStr = '${json['status'] ?? 'empty'}';
    final status = QudsCodePushSlotStatus.values.firstWhere(
      (s) => s.name == statusStr,
      orElse: () => QudsCodePushSlotStatus.empty,
    );
    final modeStr = '${json['activationMode'] ?? 'onNextRestart'}';
    final mode = modeStr == QudsCodePushActivationMode.immediateHotSwap.name
        ? QudsCodePushActivationMode.immediateHotSwap
        : QudsCodePushActivationMode.onNextRestart;
    return QudsCodePushSlotInfo(
      releaseId: json['releaseId'] as String?,
      version: json['version'] as String?,
      sha256: json['sha256'] as String?,
      status: status,
      bootAttempts: (json['bootAttempts'] as num?)?.toInt() ?? 0,
      activationMode: mode,
    );
  }
}

/// Persistent A/B state persisted atomically in `state.json`.
class QudsCodePushState {
  const QudsCodePushState({
    this.activeSlot = 'baseline',
    this.lastGoodSlot = 'baseline',
    this.slotA = const QudsCodePushSlotInfo(),
    this.slotB = const QudsCodePushSlotInfo(),
    this.blacklistedReleases = const {},
  });

  final String activeSlot;
  final String lastGoodSlot;
  final QudsCodePushSlotInfo slotA;
  final QudsCodePushSlotInfo slotB;
  final Set<String> blacklistedReleases;

  QudsCodePushSlotInfo? get activeSlotInfo => switch (activeSlot) {
        'a' => slotA,
        'b' => slotB,
        _ => null,
      };

  String? get activeReleaseId => activeSlotInfo?.releaseId;

  String get inactiveSlot => activeSlot == 'a' ? 'b' : 'a';

  QudsCodePushState copyWith({
    String? activeSlot,
    String? lastGoodSlot,
    QudsCodePushSlotInfo? slotA,
    QudsCodePushSlotInfo? slotB,
    Set<String>? blacklistedReleases,
  }) =>
      QudsCodePushState(
        activeSlot: activeSlot ?? this.activeSlot,
        lastGoodSlot: lastGoodSlot ?? this.lastGoodSlot,
        slotA: slotA ?? this.slotA,
        slotB: slotB ?? this.slotB,
        blacklistedReleases: blacklistedReleases ?? this.blacklistedReleases,
      );

  Map<String, Object?> toJson() => {
        'activeSlot': activeSlot,
        'lastGoodSlot': lastGoodSlot,
        'slotA': slotA.toJson(),
        'slotB': slotB.toJson(),
        'blacklistedReleases': blacklistedReleases.toList()..sort(),
      };

  static QudsCodePushState fromJson(Map<String, Object?> json) {
    final rawBl = json['blacklistedReleases'];
    final bl = rawBl is List ? {for (final x in rawBl) '$x'} : <String>{};
    return QudsCodePushState(
      activeSlot: '${json['activeSlot'] ?? 'baseline'}',
      lastGoodSlot: '${json['lastGoodSlot'] ?? 'baseline'}',
      slotA: json['slotA'] is Map
          ? QudsCodePushSlotInfo.fromJson(
              Map<String, Object?>.from(json['slotA']! as Map))
          : const QudsCodePushSlotInfo(),
      slotB: json['slotB'] is Map
          ? QudsCodePushSlotInfo.fromJson(
              Map<String, Object?>.from(json['slotB']! as Map))
          : const QudsCodePushSlotInfo(),
      blacklistedReleases: Set.unmodifiable(bl),
    );
  }
}

/// Outcome of [QudsCodePushClient.checkAndStageUpdate].
class QudsCodePushSyncResult {
  const QudsCodePushSyncResult({
    required this.updated,
    this.releaseId,
    this.version,
    this.usedDelta = false,
    this.stagedSlot,
    this.activationMode,
    this.resumedFromBytes = 0,
    this.message = '',
    this.error,
  });

  final bool updated;
  final String? releaseId;
  final String? version;
  final bool usedDelta;
  final String? stagedSlot;
  final QudsCodePushActivationMode? activationMode;
  final int resumedFromBytes;
  final String message;
  final Object? error;
}

/// Outcome of [QudsCodePushClient.bootIntoSession].
class QudsCodePushBootResult {
  const QudsCodePushBootResult({
    required this.runResult,
    required this.activeSlot,
    this.releaseId,
    this.rolledBack = false,
    this.rolledBackFromReleaseId,
    this.confirmed = false,
  });

  final QudsRunResult runResult;
  final String activeSlot;
  final String? releaseId;
  final bool rolledBack;
  final String? rolledBackFromReleaseId;
  final bool confirmed;
}

/// Crash-safe pure-Dart OTA client for **Quds CodePush**.
class QudsCodePushClient {
  QudsCodePushClient({
    required this.appId,
    required this.nativeVersion,
    required this.deviceId,
    required this.trustedPublicKey,
    required this.storage,
    required this.transport,
    required this.bundledBaselineQbc,
    this.channel = 'prod',
    this.hostApiVersion = 1,
    this.maxBootAttempts = 1,
    this.preferDelta = true,
  });

  final String appId;
  final String channel;
  final String nativeVersion;
  final int hostApiVersion;
  final String deviceId;
  final Uint8List trustedPublicKey;
  final QudsCodePushStorage storage;
  final QudsCodePushTransport transport;

  /// Bundled `.qbc` shipped inside the native app assets as the permanent
  /// last-resort fallback.
  final Uint8List bundledBaselineQbc;

  /// Number of unconfirmed boot attempts before auto-rollback triggers.
  final int maxBootAttempts;
  final bool preferDelta;

  /// Loads persisted A/B state (falling back safely to baseline if corrupted).
  Future<QudsCodePushState> loadState() async {
    final raw = await storage.readStateJson();
    if (raw == null || raw.trim().isEmpty) return const QudsCodePushState();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return QudsCodePushState.fromJson(Map<String, Object?>.from(decoded));
      }
    } catch (_) {
      // Corrupt state file falls back cleanly to bundled baseline.
    }
    return const QudsCodePushState();
  }

  Future<void> _saveState(QudsCodePushState state) =>
      storage.writeStateJsonAtomic(jsonEncode(state.toJson()));

  /// Checks for a compatible, signed update, downloads it into isolated staging
  /// (resuming partial transfers automatically), verifies SHA-256 + Ed25519 +
  /// static bytecode, writes to the inactive A/B slot, and atomically flips the
  /// slot pointer as `pending`.
  Future<QudsCodePushSyncResult> checkAndStageUpdate() async {
    final state = await loadState();
    final check = await transport.checkUpdate(
      appId: appId,
      channel: channel,
      nativeVersion: nativeVersion,
      hostApiVersion: hostApiVersion,
      deviceId: deviceId,
      currentReleaseId: state.activeReleaseId,
      blacklistedReleases: state.blacklistedReleases,
    );

    if (!check.updateAvailable || check.manifest == null) {
      return QudsCodePushSyncResult(
        updated: false,
        message: check.reason.isEmpty ? 'Already up to date.' : check.reason,
      );
    }

    final manifest = check.manifest!;
    if (state.blacklistedReleases.contains(manifest.releaseId)) {
      return QudsCodePushSyncResult(
        updated: false,
        message: 'Release ${manifest.releaseId} is locally blacklisted.',
      );
    }
    if (manifest.releaseId == state.activeReleaseId) {
      return const QudsCodePushSyncResult(
        updated: false,
        message: 'Release is already active.',
      );
    }
    if (!QudsCodePushVersion.isCompatible(
        nativeVersion, manifest.minNativeVersion)) {
      return QudsCodePushSyncResult(
        updated: false,
        message:
            'Incompatible nativeVersion ($nativeVersion < ${manifest.minNativeVersion}).',
      );
    }
    if (manifest.hostApiVersion > hostApiVersion) {
      return QudsCodePushSyncResult(
        updated: false,
        message:
            'Requires hostApiVersion ${manifest.hostApiVersion} (device has $hostApiVersion).',
      );
    }

    // 1. Verify Ed25519 signature on the Release Manifest FIRST!
    if (!manifest.verifySignature(trustedPublicKey)) {
      return QudsCodePushSyncResult(
        updated: false,
        error: const QbcException(
          'QBC04',
          'CodePush release manifest Ed25519 signature verification failed.',
        ),
        message: 'Rejected untrusted release manifest.',
      );
    }

    // 2. Try compact Delta Patch if we have a confirmed bundle on disk and delta is offered.
    if (preferDelta &&
        check.deltaPath != null &&
        state.activeReleaseId != null &&
        (state.activeSlot == 'a' || state.activeSlot == 'b')) {
      try {
        final curBytes = await storage.readSlotBytes(state.activeSlot);
        if (curBytes != null &&
            QbcCodec.peekKind(curBytes) == QbcPayloadKind.workspaceBundle) {
          final curBundle = QbcCodec.decodeBundle(
            curBytes,
            verifyEmbeddedBytecode: false,
          ).bundle;
          final patch = await transport.downloadDeltaPatch(
            appId: appId,
            fromReleaseId: state.activeReleaseId!,
            toReleaseId: manifest.releaseId,
          );
          if (patch != null) {
            final rebuilt = patch.applyTo(
              curBundle,
              expectedSignedFileHashes: manifest.fileHashes,
            );
            // Re-encode locally (already cryptographically verified via signed
            // manifest fileHashes + QudsBytecodeVerifier!).
            final verifiedBytes = QbcCodec.encodeBundle(
              rebuilt,
              verifyEmbeddedBytecode: true,
            );
            final targetSlot = state.inactiveSlot;
            await storage.writeSlotBytesAtomic(targetSlot, verifiedBytes);
            await _activateSlotPending(
              state: state,
              targetSlot: targetSlot,
              manifest: manifest,
              storedSha256: qudsSha256Hex(verifiedBytes),
            );
            return QudsCodePushSyncResult(
              updated: true,
              releaseId: manifest.releaseId,
              version: manifest.version,
              usedDelta: true,
              stagedSlot: targetSlot,
              activationMode: manifest.activationMode,
              message:
                  'Delta patch applied (${patch.addedOrModifiedFiles.length} changed files).',
            );
          }
        }
      } catch (_) {
        // Any delta issue falls back seamlessly to full signed .qbc download.
      }
    }

    // 3. Full signed .qbc download into isolated staging with Range resume!
    final partial = await storage.readStagingBytes(manifest.releaseId);
    final resumeOffset = partial?.length ?? 0;
    try {
      final chunk = await transport.downloadReleaseBytes(
        appId: appId,
        releaseId: manifest.releaseId,
        rangeStartByte: resumeOffset,
      );
      final combined = resumeOffset > 0
          ? (BytesBuilder(copy: false)
                ..add(partial!)
                ..add(chunk))
              .toBytes()
          : chunk;

      // Persist partial progress immediately in case transfer was truncated!
      if (manifest.bundleSizeBytes > 0 &&
          combined.length < manifest.bundleSizeBytes) {
        await storage.writeStagingBytes(manifest.releaseId, combined);
        return QudsCodePushSyncResult(
          updated: false,
          resumedFromBytes: resumeOffset,
          message:
              'Download interrupted at ${combined.length}/${manifest.bundleSizeBytes} bytes (staged for resume).',
          error: const QbcException('QBC02', 'Incomplete download staged.'),
        );
      }

      // 4. Three-layer cryptographic & static verification before touching slots!
      final actualEnvelopeSha = qudsSha256Hex(combined);
      if (manifest.bundleSha256.isNotEmpty &&
          !constantTimeStringEqual(actualEnvelopeSha, manifest.bundleSha256)) {
        await storage.clearStaging(manifest.releaseId);
        return const QudsCodePushSyncResult(
          updated: false,
          error: QbcException(
            'QBC03',
            'Downloaded .qbc SHA-256 does not match signed release manifest.',
          ),
          message: 'Rejected corrupted download.',
        );
      }

      final kind = QbcCodec.peekKind(combined);
      if (kind == QbcPayloadKind.tier1Program) {
        QbcCodec.decodeProgram(
          combined,
          trustedPublicKey: trustedPublicKey,
          requireSignature: true,
          verifyBytecode: true,
        );
      } else {
        QbcCodec.decodeBundle(
          combined,
          trustedPublicKey: trustedPublicKey,
          requireSignature: true,
          verifyEmbeddedBytecode: true,
        );
      }

      // 5. Commit atomically to inactive slot and flip pointer as `pending`.
      final targetSlot = state.inactiveSlot;
      await storage.writeSlotBytesAtomic(targetSlot, combined);
      await storage.clearStaging(manifest.releaseId);
      await _activateSlotPending(
        state: state,
        targetSlot: targetSlot,
        manifest: manifest,
        storedSha256: actualEnvelopeSha,
      );

      return QudsCodePushSyncResult(
        updated: true,
        releaseId: manifest.releaseId,
        version: manifest.version,
        usedDelta: false,
        stagedSlot: targetSlot,
        activationMode: manifest.activationMode,
        resumedFromBytes: resumeOffset,
        message:
            'Release ${manifest.version} verified and staged in slot $targetSlot.',
      );
    } catch (err) {
      return QudsCodePushSyncResult(
        updated: false,
        resumedFromBytes: resumeOffset,
        error: err,
        message: 'Failed to stage release ${manifest.releaseId}: $err',
      );
    }
  }

  Future<void> _activateSlotPending({
    required QudsCodePushState state,
    required String targetSlot,
    required QudsCodePushReleaseManifest manifest,
    required String storedSha256,
  }) async {
    final prevSlotInfo = state.activeSlotInfo;
    final nextLastGood = (state.activeSlot == 'baseline' ||
            prevSlotInfo?.status == QudsCodePushSlotStatus.confirmed)
        ? state.activeSlot
        : state.lastGoodSlot;

    final newInfo = QudsCodePushSlotInfo(
      releaseId: manifest.releaseId,
      version: manifest.version,
      sha256: storedSha256,
      status: QudsCodePushSlotStatus.pending,
      bootAttempts: 0,
      activationMode: manifest.activationMode,
    );
    final nextState = state.copyWith(
      activeSlot: targetSlot,
      lastGoodSlot: nextLastGood,
      slotA: targetSlot == 'a' ? newInfo : state.slotA,
      slotB: targetSlot == 'b' ? newInfo : state.slotB,
    );
    await _saveState(nextState);
  }

  /// Marks the currently active `pending` slot as `confirmed` and notifies the
  /// server. Call this manually if you pass `autoConfirm: false` to
  /// [bootIntoSession] (e.g. after the first Flutter UI frame renders).
  Future<void> confirmBoot() async {
    final state = await loadState();
    final info = state.activeSlotInfo;
    if (info == null || info.status == QudsCodePushSlotStatus.confirmed) return;

    final confirmedInfo =
        info.copyWith(status: QudsCodePushSlotStatus.confirmed);
    final next = state.copyWith(
      lastGoodSlot: state.activeSlot,
      slotA: state.activeSlot == 'a' ? confirmedInfo : state.slotA,
      slotB: state.activeSlot == 'b' ? confirmedInfo : state.slotB,
    );
    await _saveState(next);

    if (info.releaseId != null) {
      try {
        await transport.reportBootOutcome(
          appId: appId,
          channel: channel,
          releaseId: info.releaseId!,
          deviceId: deviceId,
          succeeded: true,
        );
      } catch (_) {
        // Telemetry failure never breaks app startup.
      }
    }
  }

  /// Boots the active CodePush release (or bundled baseline) into [session],
  /// with full crash-loop protection and instant automatic rollback.
  ///
  /// - If the active slot is `pending` and already exhausted [maxBootAttempts]
  ///   (e.g. previous launch crashed before [confirmBoot]), rolls back
  ///   immediately to `lastGoodSlot` / `baseline`, blacklists the broken release,
  ///   and reports the failure to the server.
  /// - If execution throws, exceeds policy budgets, or fails [healthCheck],
  ///   immediately rolls back and boots the healthy fallback so startup succeeds.
  Future<QudsCodePushBootResult> bootIntoSession(
    QudsSession session, {
    bool autoConfirm = true,
    bool Function(QudsRunResult result)? healthCheck,
  }) async {
    var state = await loadState();
    var rolledBack = false;
    String? rolledBackFrom;

    // Detect prior hard crash before confirmBoot()!
    final preInfo = state.activeSlotInfo;
    if (preInfo != null &&
        preInfo.status == QudsCodePushSlotStatus.pending &&
        preInfo.bootAttempts >= maxBootAttempts) {
      rolledBack = true;
      rolledBackFrom = preInfo.releaseId;
      state = await _rollbackState(
        state,
        reason: 'Previous launch crashed before confirmBoot().',
      );
    }

    // Increment bootAttempts BEFORE executing untrusted pending release!
    final curInfo = state.activeSlotInfo;
    if (curInfo != null && curInfo.status == QudsCodePushSlotStatus.pending) {
      final bumped = curInfo.copyWith(bootAttempts: curInfo.bootAttempts + 1);
      state = state.copyWith(
        slotA: state.activeSlot == 'a' ? bumped : state.slotA,
        slotB: state.activeSlot == 'b' ? bumped : state.slotB,
      );
      await _saveState(state);
    }

    final activeBytes = await _readActiveBytes(state);
    final bool isDeltaRebuilt = curInfo != null &&
        activeBytes != null &&
        !_isSignedEnvelope(activeBytes);
    final runRes = activeBytes != null
        ? await session.runQbc(
            activeBytes,
            trustedPublicKey: isDeltaRebuilt ? null : trustedPublicKey,
            requireSignature: !isDeltaRebuilt && state.activeSlot != 'baseline',
            verifyBytecode: true,
          )
        : QudsRunResult(
            succeeded: false,
            error: const QbcException('QBC02', 'Missing active slot bytes.'),
          );

    final healthy =
        runRes.succeeded && (healthCheck == null || healthCheck(runRes));

    if (healthy) {
      if (autoConfirm &&
          state.activeSlotInfo?.status == QudsCodePushSlotStatus.pending) {
        await confirmBoot();
        return QudsCodePushBootResult(
          runResult: runRes,
          activeSlot: state.activeSlot,
          releaseId: state.activeReleaseId,
          rolledBack: rolledBack,
          rolledBackFromReleaseId: rolledBackFrom,
          confirmed: true,
        );
      }
      return QudsCodePushBootResult(
        runResult: runRes,
        activeSlot: state.activeSlot,
        releaseId: state.activeReleaseId,
        rolledBack: rolledBack,
        rolledBackFromReleaseId: rolledBackFrom,
        confirmed: state.activeSlot == 'baseline' ||
            state.activeSlotInfo?.status == QudsCodePushSlotStatus.confirmed,
      );
    }

    // Active release failed boot/healthCheck -> instant rollback & healthy boot!
    if (state.activeSlot != 'baseline') {
      final badId = state.activeReleaseId;
      state = await _rollbackState(
        state,
        reason: '${runRes.error ?? "Health check returned false."}',
      );
      final fallbackBytes = await _readActiveBytes(state) ?? bundledBaselineQbc;
      session.clear();
      final fbSigned = _isSignedEnvelope(fallbackBytes);
      final fallbackRes = await session.runQbc(
        fallbackBytes,
        trustedPublicKey: fbSigned ? trustedPublicKey : null,
        requireSignature: false,
        verifyBytecode: true,
      );
      return QudsCodePushBootResult(
        runResult: fallbackRes,
        activeSlot: state.activeSlot,
        releaseId: state.activeReleaseId,
        rolledBack: true,
        rolledBackFromReleaseId: badId,
        confirmed: true,
      );
    }

    return QudsCodePushBootResult(
      runResult: runRes,
      activeSlot: 'baseline',
      rolledBack: rolledBack,
      rolledBackFromReleaseId: rolledBackFrom,
      confirmed: false,
    );
  }

  bool _isSignedEnvelope(Uint8List bytes) =>
      bytes.length >= 140 && (bytes[7] & 0x01) != 0;

  Future<Uint8List?> _readActiveBytes(QudsCodePushState state) async {
    if (state.activeSlot == 'a' || state.activeSlot == 'b') {
      final bytes = await storage.readSlotBytes(state.activeSlot);
      final expectedSha = state.activeSlotInfo?.sha256;
      if (bytes != null &&
          (expectedSha == null ||
              expectedSha.isEmpty ||
              constantTimeStringEqual(qudsSha256Hex(bytes), expectedSha))) {
        return bytes;
      }
      return null;
    }
    return bundledBaselineQbc;
  }

  /// Immediately rolls back the currently active OTA release to `lastGoodSlot`
  /// (or `baseline`), blacklists the faulty release locally, and reports the
  /// rollback telemetry to the server.
  ///
  /// Useful for Flutter UI ErrorBoundaries when a screen fails during render
  /// or user interaction after initial boot.
  Future<QudsCodePushState> rollbackActiveRelease({
    required String reason,
  }) async {
    final state = await loadState();
    if (state.activeSlot == 'baseline') return state;
    return _rollbackState(state, reason: reason);
  }

  Future<QudsCodePushState> _rollbackState(
    QudsCodePushState state, {
    required String reason,
  }) async {
    final badSlot = state.activeSlot;
    final badInfo = state.activeSlotInfo;
    final badId = badInfo?.releaseId;
    final nextBlacklist = <String>{
      ...state.blacklistedReleases,
      if (badId != null) badId,
    };
    final failedInfo =
        badInfo?.copyWith(status: QudsCodePushSlotStatus.failed) ??
            const QudsCodePushSlotInfo(status: QudsCodePushSlotStatus.failed);
    final fallbackSlot =
        state.lastGoodSlot == badSlot ? 'baseline' : state.lastGoodSlot;

    final nextState = state.copyWith(
      activeSlot: fallbackSlot,
      slotA: badSlot == 'a' ? failedInfo : state.slotA,
      slotB: badSlot == 'b' ? failedInfo : state.slotB,
      blacklistedReleases: Set.unmodifiable(nextBlacklist),
    );
    await _saveState(nextState);

    if (badId != null) {
      try {
        await transport.reportBootOutcome(
          appId: appId,
          channel: channel,
          releaseId: badId,
          deviceId: deviceId,
          succeeded: false,
          errorMessage: reason,
        );
      } catch (_) {}
    }
    return nextState;
  }
}
