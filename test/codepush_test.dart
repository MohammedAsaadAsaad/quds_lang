import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:quds/interpreter.dart';
import 'package:quds/web_server.dart';
import 'package:test/test.dart';

/// Helper transport wrapper that simulates an interrupted mid-stream download
/// on the first attempt, then resumes cleanly via HTTP Range on the second.
class _FlakyResumeTransport implements QudsCodePushTransport {
  _FlakyResumeTransport(this._inner, {required this.cutAtByte});

  final QudsCodePushTransport _inner;
  final int cutAtByte;
  int downloadCalls = 0;
  int lastRangeStart = 0;

  @override
  Future<QudsCodePushCheckResponse> checkUpdate({
    required String appId,
    required String channel,
    required String nativeVersion,
    required int hostApiVersion,
    required String deviceId,
    String? currentReleaseId,
    Set<String> blacklistedReleases = const {},
  }) =>
      _inner.checkUpdate(
        appId: appId,
        channel: channel,
        nativeVersion: nativeVersion,
        hostApiVersion: hostApiVersion,
        deviceId: deviceId,
        currentReleaseId: currentReleaseId,
        blacklistedReleases: blacklistedReleases,
      );

  @override
  Future<Uint8List> downloadReleaseBytes({
    required String appId,
    required String releaseId,
    int rangeStartByte = 0,
  }) async {
    downloadCalls++;
    lastRangeStart = rangeStartByte;
    final bytes = await _inner.downloadReleaseBytes(
      appId: appId,
      releaseId: releaseId,
      rangeStartByte: rangeStartByte,
    );
    if (downloadCalls == 1 && rangeStartByte == 0 && bytes.length > cutAtByte) {
      return Uint8List.sublistView(bytes, 0, cutAtByte);
    }
    return bytes;
  }

  @override
  Future<QudsCodePushDeltaPatch?> downloadDeltaPatch({
    required String appId,
    required String fromReleaseId,
    required String toReleaseId,
  }) =>
      _inner.downloadDeltaPatch(
        appId: appId,
        fromReleaseId: fromReleaseId,
        toReleaseId: toReleaseId,
      );

  @override
  Future<void> reportBootOutcome({
    required String appId,
    required String channel,
    required String releaseId,
    required String deviceId,
    required bool succeeded,
    String? errorMessage,
  }) =>
      _inner.reportBootOutcome(
        appId: appId,
        channel: channel,
        releaseId: releaseId,
        deviceId: deviceId,
        succeeded: succeeded,
        errorMessage: errorMessage,
      );
}

QudsCodePushReleaseManifest _buildSignedRelease({
  required QudsEd25519KeyPair keys,
  required String appId,
  required String releaseId,
  required String version,
  required Map<String, String> files,
  String channel = 'prod',
  String minNativeVersion = '1.0.0',
  int rolloutPercent = 100,
  int autoHaltThreshold = 2,
  QudsCodePushActivationMode mode = QudsCodePushActivationMode.onNextRestart,
}) {
  final bundle = QbcBundle.compileFromSources(
    entryPoint: 'main.quds',
    files: files,
    metadata: {'version': version},
  );
  final bytes = QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
  return QudsCodePushReleaseManifest(
    appId: appId,
    channel: channel,
    releaseId: releaseId,
    version: version,
    minNativeVersion: minNativeVersion,
    rolloutPercent: rolloutPercent,
    activationMode: mode,
    bundleSha256: qudsSha256Hex(bytes),
    bundleSizeBytes: bytes.length,
    fileHashes: bundle.computeFileHashes(),
    createdAtIso: DateTime.now().toUtc().toIso8601String(),
    autoHaltThreshold: autoHaltThreshold,
  ).sign(keys.seed);
}

Uint8List _encodeSignedBundle(
  QudsEd25519KeyPair keys,
  Map<String, String> files,
  String version,
) {
  final bundle = QbcBundle.compileFromSources(
    entryPoint: 'main.quds',
    files: files,
    metadata: {'version': version},
  );
  return QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
}

void main() {
  group('Milestone 1 — Quds CodePush OTA (A/B Slots, Resume, Delta, Rollback)',
      () {
    test(
        'End-to-end signed OTA publish, interrupted download HTTP Range resume, A/B atomic swap, and compact Delta patch',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_cp_e2e_');
      final server = QudsCodePushServer(
        dataDir: '${tmp.path}/server',
        adminToken: 'secret-token',
      );
      final uri = await server.start(port: 0);
      final httpTransport = QudsHttpCodePushTransport(baseUri: uri);

      try {
        final keys = generateEd25519KeyPair();
        final baselineBytes = _encodeSignedBundle(
            keys,
            {
              'main.quds': '"baseline-v1.0"',
            },
            '1.0.0');

        // Publish v1.1 (multi-file bundle).
        final v11Files = {
          'pricing.quds': '''
discount(price: double) -> double:
  return price * 0.90
''',
          'main.quds': '''
use ./pricing.quds show discount
finalPrice = discount(100.0)
"v1.1:{finalPrice.toStringAsFixed(1)}"
''',
        };
        final v11Bytes = _encodeSignedBundle(keys, v11Files, '1.1.0');
        final v11Manifest = _buildSignedRelease(
          keys: keys,
          appId: 'shop_app',
          releaseId: 'rel_110',
          version: '1.1.0',
          files: v11Files,
        );
        server.publishRelease(manifest: v11Manifest, qbcBytes: v11Bytes);

        final storage = QudsFileCodePushStorage('${tmp.path}/device');
        final flaky = _FlakyResumeTransport(httpTransport, cutAtByte: 180);
        final client = QudsCodePushClient(
          appId: 'shop_app',
          nativeVersion: '1.2.0',
          deviceId: 'device-001',
          trustedPublicKey: keys.publicKey,
          storage: storage,
          transport: flaky,
          bundledBaselineQbc: baselineBytes,
        );

        // 1. Initial boot runs bundled baseline cleanly.
        final s0 = QudsSession();
        final boot0 = await client.bootIntoSession(s0);
        expect(boot0.activeSlot, 'baseline');
        expect(boot0.runResult.value, 'baseline-v1.0');
        await s0.dispose();

        // 2. First sync gets interrupted mid-download at byte 180 -> active slot UNTOUCHED!
        final sync1 = await client.checkAndStageUpdate();
        expect(sync1.updated, isFalse);
        expect(sync1.message, contains('interrupted'));
        expect((await client.loadState()).activeSlot, 'baseline');

        // 3. Second sync resumes via HTTP Range from byte 180 and completes!
        final sync2 = await client.checkAndStageUpdate();
        expect(sync2.updated, isTrue,
            reason: '${sync2.message} ${sync2.error}');
        expect(sync2.resumedFromBytes, 180);
        expect(flaky.lastRangeStart, 180);
        expect(sync2.stagedSlot, 'a');

        // 4. Boot activates v1.1 from Slot A and confirms it!
        final s1 = QudsSession();
        final boot1 = await client.bootIntoSession(s1);
        expect(boot1.activeSlot, 'a');
        expect(boot1.releaseId, 'rel_110');
        expect(boot1.confirmed, isTrue);
        expect(boot1.runResult.succeeded, isTrue);
        expect(boot1.runResult.value, 'v1.1:90.0');
        await s1.dispose();

        // 5. Publish v1.2 changing ONLY pricing.quds -> client applies compact Delta Patch into Slot B!
        final v12Files = {
          'pricing.quds': '''
discount(price: double) -> double:
  return price * 0.75
''',
          'main.quds': v11Files['main.quds']!,
        };
        final v12Bytes = _encodeSignedBundle(keys, v12Files, '1.2.0');
        final v12Manifest = _buildSignedRelease(
          keys: keys,
          appId: 'shop_app',
          releaseId: 'rel_120',
          version: '1.2.0',
          files: v12Files,
        );
        server.publishRelease(manifest: v12Manifest, qbcBytes: v12Bytes);

        final sync3 = await client.checkAndStageUpdate();
        expect(sync3.updated, isTrue,
            reason: '${sync3.message} ${sync3.error}');
        expect(sync3.usedDelta, isTrue);
        expect(sync3.stagedSlot, 'b');

        final s2 = QudsSession();
        final boot2 = await client.bootIntoSession(s2);
        expect(boot2.activeSlot, 'b');
        expect(boot2.releaseId, 'rel_120');
        expect(boot2.runResult.value, 'v1.1:75.0');
        await s2.dispose();
      } finally {
        httpTransport.close();
        await server.close(force: true);
        tmp.deleteSync(recursive: true);
      }
    });

    test(
        'Faulty release triggers instant automatic rollback, local blacklisting (zero crash-loop), and server Auto-Halt Rollout',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_cp_rb_');
      final server = QudsCodePushServer(dataDir: '${tmp.path}/server');
      final uri = await server.start(port: 0);
      final httpTransport = QudsHttpCodePushTransport(baseUri: uri);

      try {
        final keys = generateEd25519KeyPair();
        final baselineBytes = _encodeSignedBundle(
            keys,
            {
              'main.quds': '"safe-baseline"',
            },
            '1.0.0');

        // Publish good release v1.1
        final goodFiles = {'main.quds': '"healthy-v1.1"'};
        server.publishRelease(
          manifest: _buildSignedRelease(
            keys: keys,
            appId: 'bank_app',
            releaseId: 'rel_good',
            version: '1.1.0',
            files: goodFiles,
          ),
          qbcBytes: _encodeSignedBundle(keys, goodFiles, '1.1.0'),
        );

        final client1 = QudsCodePushClient(
          appId: 'bank_app',
          nativeVersion: '2.0.0',
          deviceId: 'dev-A',
          trustedPublicKey: keys.publicKey,
          storage: QudsFileCodePushStorage('${tmp.path}/devA'),
          transport: httpTransport,
          bundledBaselineQbc: baselineBytes,
        );
        expect((await client1.checkAndStageUpdate()).updated, isTrue);
        final sGood = QudsSession();
        final bootGood = await client1.bootIntoSession(sGood);
        expect(bootGood.runResult.value, 'healthy-v1.1');
        expect(bootGood.confirmed, isTrue);
        await sGood.dispose();

        // Publish broken release v1.2 that throws at runtime (autoHaltThreshold: 2).
        final badFiles = {'main.quds': 'throw "Null crash in checkout!"'};
        server.publishRelease(
          manifest: _buildSignedRelease(
            keys: keys,
            appId: 'bank_app',
            releaseId: 'rel_bad',
            version: '1.2.0',
            files: badFiles,
            autoHaltThreshold: 2,
          ),
          qbcBytes: _encodeSignedBundle(keys, badFiles, '1.2.0'),
        );

        // Device A stages rel_bad, boots -> immediately auto-rolls back to healthy-v1.1!
        expect((await client1.checkAndStageUpdate()).updated, isTrue);
        final sBad = QudsSession();
        final bootAfterBad = await client1.bootIntoSession(sBad);
        expect(bootAfterBad.rolledBack, isTrue);
        expect(bootAfterBad.rolledBackFromReleaseId, 'rel_bad');
        expect(bootAfterBad.runResult.succeeded, isTrue);
        expect(bootAfterBad.runResult.value, 'healthy-v1.1');
        await sBad.dispose();

        // Device A blacklisted rel_bad -> re-checking does NOT re-download rel_bad!
        final recheck = await client1.checkAndStageUpdate();
        expect(recheck.updated, isFalse);

        // Simulate hard crash before confirmBoot() on Device B (autoConfirm: false, never confirmed).
        final client2 = QudsCodePushClient(
          appId: 'bank_app',
          nativeVersion: '2.0.0',
          deviceId: 'dev-B',
          trustedPublicKey: keys.publicKey,
          storage: QudsMemoryCodePushStorage(),
          transport: httpTransport,
          bundledBaselineQbc: baselineBytes,
        );
        expect((await client2.checkAndStageUpdate()).updated, isTrue);
        final sBad2 = QudsSession();
        final bootBad2 = await client2.bootIntoSession(sBad2);
        expect(bootBad2.rolledBack, isTrue);
        expect(bootBad2.runResult.value, 'safe-baseline');
        await sBad2.dispose();

        // After 2 boot failures (threshold=2), server AUTO-HALTED rel_bad -> Device C skips rel_bad and gets rel_good!
        final client3 = QudsCodePushClient(
          appId: 'bank_app',
          nativeVersion: '2.0.0',
          deviceId: 'dev-C',
          trustedPublicKey: keys.publicKey,
          storage: QudsMemoryCodePushStorage(),
          transport: httpTransport,
          bundledBaselineQbc: baselineBytes,
        );
        final syncC = await client3.checkAndStageUpdate();
        expect(syncC.updated, isTrue);
        expect(syncC.releaseId, 'rel_good');
      } finally {
        httpTransport.close();
        await server.close(force: true);
        tmp.deleteSync(recursive: true);
      }
    });

    test(
        'Enforces minNativeVersion ABI gating, deterministic staged rollout %, and rejects untrusted Ed25519 signers',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_cp_sec_');
      final server = QudsCodePushServer(dataDir: '${tmp.path}/server');
      final uri = await server.start(port: 0);
      final httpTransport = QudsHttpCodePushTransport(baseUri: uri);

      try {
        final trustedKeys = generateEd25519KeyPair();
        final attackerKeys = generateEd25519KeyPair();
        final baseline =
            _encodeSignedBundle(trustedKeys, {'main.quds': '"base"'}, '1.0.0');

        // 1. Release requiring nativeVersion 2.0.0 must be skipped by a 1.5.0 device.
        final v2Files = {'main.quds': '"needs-v2-native"'};
        server.publishRelease(
          manifest: _buildSignedRelease(
            keys: trustedKeys,
            appId: 'abi_app',
            releaseId: 'rel_v2',
            version: '2.0.0',
            minNativeVersion: '2.0.0',
            files: v2Files,
          ),
          qbcBytes: _encodeSignedBundle(trustedKeys, v2Files, '2.0.0'),
        );
        final oldDevice = QudsCodePushClient(
          appId: 'abi_app',
          nativeVersion: '1.5.0',
          deviceId: 'old-phone',
          trustedPublicKey: trustedKeys.publicKey,
          storage: QudsMemoryCodePushStorage(),
          transport: httpTransport,
          bundledBaselineQbc: baseline,
        );
        expect((await oldDevice.checkAndStageUpdate()).updated, isFalse);

        // 2. Attacker publishes release signed with wrong Ed25519 key -> client REJECTS!
        final evilFiles = {'main.quds': 'return "pwned"'};
        server.publishRelease(
          manifest: _buildSignedRelease(
            keys: attackerKeys,
            appId: 'sec_app',
            releaseId: 'rel_evil',
            version: '9.9.9',
            files: evilFiles,
          ),
          qbcBytes: _encodeSignedBundle(attackerKeys, evilFiles, '9.9.9'),
        );
        final victim = QudsCodePushClient(
          appId: 'sec_app',
          nativeVersion: '2.0.0',
          deviceId: 'victim-phone',
          trustedPublicKey: trustedKeys.publicKey,
          storage: QudsMemoryCodePushStorage(),
          transport: httpTransport,
          bundledBaselineQbc: baseline,
        );
        final evilSync = await victim.checkAndStageUpdate();
        expect(evilSync.updated, isFalse);
        expect(evilSync.error, isA<QbcException>());

        // 3. Deterministic rollout bucketing distributes ~50% across 100 devices consistently.
        var eligible = 0;
        for (var i = 0; i < 100; i++) {
          final ok = QudsCodePushRollout.isEligible('user-$i', 'rel-50', 50);
          expect(ok, QudsCodePushRollout.isEligible('user-$i', 'rel-50', 50));
          if (ok) eligible++;
        }
        expect(eligible, inInclusiveRange(30, 70));

        // 4. Verify status JSON endpoint responds cleanly.
        final http = HttpClient();
        final req =
            await http.getUrl(uri.resolve('/api/codepush/status/abi_app'));
        final res = await req.close();
        final body = jsonDecode(await utf8.decoder.bind(res).join()) as Map;
        expect(res.statusCode, 200);
        expect(body['appId'], 'abi_app');
        http.close(force: true);
      } finally {
        httpTransport.close();
        await server.close(force: true);
        tmp.deleteSync(recursive: true);
      }
    });

    test(
      'Zero-config CLI: quds.yaml auto-fills `quds push bundle` & `quds push release --version 1.0.1` with quds:ui',
      () async {
        final tmp = Directory.systemTemp.createTempSync('quds_cp_zero_cfg_');
        final projDir = Directory('${tmp.path}/my_shop')..createSync();
        final server = QudsCodePushServer(
          dataDir: '${tmp.path}/server_data',
          adminToken: 'tok-zero',
        );
        final uri = await server.start(port: 0);
        try {
          final keys = generateEd25519KeyPair();
          Directory('${projDir.path}/.quds_secrets').createSync();
          File('${projDir.path}/.quds_secrets/codepush.key')
              .writeAsStringSync('${keys.seedBase64Url}\n');
          File('${projDir.path}/.quds_secrets/codepush.pub')
              .writeAsStringSync('${keys.publicKeyBase64Url}\n');
          Directory('${projDir.path}/ota').createSync();
          File('${projDir.path}/ota/app.quds').writeAsStringSync('''
use quds:ui as ui

render(data: Map) -> Map:
  return ui.page(
    title: "Zero-Config Shop",
    body: ui.text("Hello OTA"),
  )
''');
          File('${projDir.path}/quds.yaml').writeAsStringSync('''
language: 1.2
name: my_shop
codepush:
  app: my_shop
  channel: prod
  server: $uri
  ota_dir: ota
  entry: app.quds
  baseline: assets/ota/baseline.qbc
  sign_key: .quds_secrets/codepush.key
  pub_key: .quds_secrets/codepush.pub
''');

          final qudsBin = File('bin/quds.dart').absolute.path;

          // 1. Zero-flag `quds push bundle` builds signed assets/ota/baseline.qbc!
          final bundleRes = await Process.run(
            Platform.resolvedExecutable,
            [qudsBin, 'push', 'bundle'],
            workingDirectory: projDir.path,
          );
          expect(bundleRes.exitCode, 0, reason: '${bundleRes.stderr}');
          final baselineFile = File('${projDir.path}/assets/ota/baseline.qbc');
          expect(baselineFile.existsSync(), isTrue);

          // 2. Zero-config `quds push release --version 1.0.1` auto-reads quds.yaml!
          final releaseRes = await Process.run(
            Platform.resolvedExecutable,
            [
              qudsBin,
              'push',
              'release',
              '--version',
              '1.0.1',
              '--token',
              'tok-zero'
            ],
            workingDirectory: projDir.path,
          );
          expect(releaseRes.exitCode, 0, reason: '${releaseRes.stderr}');
          final published = jsonDecode(releaseRes.stdout as String) as Map;
          expect(published['published'], isTrue);
          expect((published['manifest'] as Map)['version'], '1.0.1');

          // 3. Verify bundled .qbc boots cleanly and renders quds:ui tree!
          final session = QudsSession();
          final runRes = await session.runQbc(
            baselineFile.readAsBytesSync(),
            trustedPublicKey: keys.publicKey,
            requireSignature: true,
          );
          expect(runRes.succeeded, isTrue, reason: '${runRes.error}');
          session.setVariable('__d', <Object?, Object?>{});
          final uiRes = await session.run('render(__d)');
          expect(uiRes.succeeded, isTrue, reason: '${uiRes.error}');
          expect((uiRes.value as Map)['title'], 'Zero-Config Shop');
          await session.dispose();
        } finally {
          await server.close(force: true);
          tmp.deleteSync(recursive: true);
        }
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );
  });
}
