import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_horizon_3d/codepush_simulator.dart';

void main() {
  test('Full CodePush lifecycle on real .quds game & quds:ui files', () async {
    Future<String> loadFromDisk(String relPath) => File(relPath).readAsString();

    final server = await HorizonSimulatedCodePushServer.create(loadFromDisk);
    final storage = QudsMemoryCodePushStorage();
    final client = QudsCodePushClient(
      appId: 'quds_horizon_3d',
      nativeVersion: '1.0.0',
      deviceId: 'test-arm64-device',
      trustedPublicKey: server.keys.publicKey,
      storage: storage,
      transport: server,
      bundledBaselineQbc: server.baselineBytes,
      preferDelta: true,
    );

    final bridge = HorizonHostBridge(
      textures: const {
        'road': 'data:image/jpeg;base64,AA==',
        'hull': 'data:image/jpeg;base64,AA==',
        'magma': 'data:image/jpeg;base64,AA==',
        'cyber': 'data:image/jpeg;base64,AA==',
      },
      language: 'ar',
    );

    final session = QudsSession(
      hostModules: [bridge.toHostModule()],
    );

    // 1. Boot v1.0.0 baseline from real quds/baseline/{main,hud}.quds
    final boot1 = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot1.runResult.succeeded, isTrue,
        reason: 'v1.0.0 failed: ${boot1.runResult.error}');
    expect(boot1.activeSlot, 'baseline');
    expect(bridge.latestUi.version, '1.0.0');
    expect(bridge.latestUi.maxStages, 2);
    expect(bridge.latestUi.topHud, isNotNull);
    expect(bridge.latestUi.bottomControls, isNotNull);

    // Step a few 60fps frames and verify commands work!
    bridge.enqueueCommand('right');
    final step1 = await session.stepFrame(1.0 / 60.0);
    expect(step1.succeeded, isTrue, reason: 'step1 error: ${step1.error}');
    expect(step1.outputs.whereType<QudsGame3DSceneOutput>(), isNotEmpty);

    // 2. Push v1.1.0 (Solar Storm: +Levels 3 & 4 + Gold quds:ui + Turbo & Combo)
    final spec110 = horizonOtaCatalog[0];
    await server.publishSpec(spec110);
    final sync110 = await client.checkAndStageUpdate();
    expect(sync110.updated, isTrue, reason: sync110.message);
    expect(sync110.version, '1.1.0');
    expect(sync110.stagedSlot, 'a');

    session.clear();
    final boot110 = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot110.runResult.succeeded, isTrue,
        reason: 'v1.1.0 failed: ${boot110.runResult.error}');
    expect(boot110.activeSlot, 'a');
    expect(bridge.latestUi.version, '1.1.0');
    expect(bridge.latestUi.maxStages, 4);

    // Trigger Turbo + switch to Level 4
    bridge.enqueueCommand('turbo');
    final stepTurbo = await session.stepFrame(1.0 / 60.0);
    expect(stepTurbo.succeeded, isTrue, reason: '${stepTurbo.error}');
    bridge.enqueueCommand('level:4');
    final stepLvl4 = await session.stepFrame(1.0 / 60.0);
    expect(stepLvl4.succeeded, isTrue, reason: '${stepLvl4.error}');

    // 3. Push v1.2.0 (Cyber Overdrive: +Level 5 + 3D Plasma Laser + Delta Patch!)
    final spec120 = horizonOtaCatalog[1];
    await server.publishSpec(spec120);
    final sync120 = await client.checkAndStageUpdate();
    expect(sync120.updated, isTrue, reason: sync120.message);
    expect(sync120.version, '1.2.0');
    expect(sync120.usedDelta, isTrue);
    expect(sync120.stagedSlot, 'b');

    session.clear();
    final boot120 = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot120.runResult.succeeded, isTrue,
        reason: 'v1.2.0 failed: ${boot120.runResult.error}');
    expect(boot120.activeSlot, 'b');
    expect(bridge.latestUi.version, '1.2.0');
    expect(bridge.latestUi.maxStages, 5);

    // Fire 3D Plasma Laser
    bridge.enqueueCommand('laser');
    final stepLaser = await session.stepFrame(1.0 / 60.0);
    expect(stepLaser.succeeded, isTrue, reason: '${stepLaser.error}');

    // 4. Push v1.3.0-broken -> MUST auto-rollback to v1.2.0 & blacklist!
    final specBroken = horizonOtaCatalog[2];
    await server.publishSpec(specBroken);
    final syncBroken = await client.checkAndStageUpdate();
    expect(syncBroken.updated, isTrue, reason: syncBroken.message);

    session.clear();
    final bootBroken = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(bootBroken.rolledBack, isTrue);
    expect(bootBroken.rolledBackFromReleaseId, '1.3.0-broken');
    expect(bootBroken.runResult.succeeded, isTrue,
        reason: 'Fallback failed: ${bootBroken.runResult.error}');
    expect(bridge.latestUi.version, '1.2.0');

    final stateAfterRollback = await client.loadState();
    expect(stateAfterRollback.blacklistedReleases, contains('1.3.0-broken'));
    expect(server.telemetryLog.any((l) => l.contains('[ROLLBACK]')), isTrue);
  });
}
