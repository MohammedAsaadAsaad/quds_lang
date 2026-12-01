import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web_server.dart' show QudsFileCodePushStorage;
import 'package:quds_horizon_3d/codepush_simulator.dart';
import 'package:quds_horizon_3d/main.dart';

void main() {
  test(
      'Full CodePush lifecycle, SFX, smooth hold-steering & disk persistence across app restart',
      () async {
    Future<String> loadFromDisk(String relPath) => File(relPath).readAsString();
    final tempDir = await Directory.systemTemp.createTemp('horizon_ota_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final sfxPlayed = <String>[];
    final server = await HorizonSimulatedCodePushServer.create(loadFromDisk);
    final storage = QudsFileCodePushStorage(tempDir.path);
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
        'armor': 'data:image/jpeg;base64,AA==',
      },
      language: 'ar',
      onSfx: sfxPlayed.add,
    );

    final session = QudsSession(hostModules: [bridge.toHostModule()]);

    // 1. Boot v1.0.0 baseline -> cinematic intro menu rendered 100% via quds:ui
    final boot1 = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot1.runResult.succeeded, isTrue,
        reason: 'v1.0.0 failed: ${boot1.runResult.error}');
    expect(boot1.activeSlot, 'baseline');
    expect(bridge.latestUi.version, '1.0.0');
    expect(bridge.latestUi.introScreen, isNotNull);

    // Launch into gameplay -> triggers 'launch' SFX + smooth hold steering!
    bridge.enqueueCommand('start');
    final stepStart = await session.stepFrame(1.0 / 60.0);
    expect(stepStart.succeeded, isTrue, reason: '${stepStart.error}');
    expect(sfxPlayed, contains('launch'));
    expect(bridge.latestUi.introScreen, isNull);

    bridge.steerDir = 1.0;
    for (var i = 0; i < 6; i++) {
      final stepHold = await session.stepFrame(1.0 / 60.0);
      expect(stepHold.succeeded, isTrue, reason: '${stepHold.error}');
    }
    bridge.steerDir = 0.0;

    // 2. Push v1.1.0 (Solar Storm) -> Slot A on disk!
    await server.publishSpec(horizonOtaCatalog[0]);
    final sync110 = await client.checkAndStageUpdate();
    expect(sync110.updated, isTrue, reason: sync110.message);
    expect(sync110.stagedSlot, 'a');

    session.clear();
    final boot110 = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot110.runResult.succeeded, isTrue,
        reason: 'v1.1.0 failed: ${boot110.runResult.error}');
    expect(bridge.latestUi.version, '1.1.0');

    bridge.enqueueCommand('turbo');
    final stepTurbo = await session.stepFrame(1.0 / 60.0);
    expect(stepTurbo.succeeded, isTrue, reason: '${stepTurbo.error}');
    expect(sfxPlayed, contains('turbo'));

    // 3. Push v1.2.0 (Cyber Overdrive) -> Delta Patch to Slot B on disk!
    await server.publishSpec(horizonOtaCatalog[1]);
    final sync120 = await client.checkAndStageUpdate();
    expect(sync120.updated, isTrue, reason: sync120.message);
    expect(sync120.usedDelta, isTrue);
    expect(sync120.stagedSlot, 'b');

    session.clear();
    final boot120 = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot120.runResult.succeeded, isTrue,
        reason: 'v1.2.0 failed: ${boot120.runResult.error}');
    expect(bridge.latestUi.version, '1.2.0');

    bridge.enqueueCommand('laser');
    final stepLaser = await session.stepFrame(1.0 / 60.0);
    expect(stepLaser.succeeded, isTrue, reason: '${stepLaser.error}');
    expect(sfxPlayed, contains('laser'));

    // 4. SIMULATE FULL APP CLOSE & REOPEN! Fresh server/client/session on SAME disk dir!
    await session.dispose();
    final serverAfterRestart =
        await HorizonSimulatedCodePushServer.create(loadFromDisk);
    final storageAfterRestart = QudsFileCodePushStorage(tempDir.path);
    final clientAfterRestart = QudsCodePushClient(
      appId: 'quds_horizon_3d',
      nativeVersion: '1.0.0',
      deviceId: 'test-arm64-device',
      trustedPublicKey: serverAfterRestart.keys.publicKey,
      storage: storageAfterRestart,
      transport: serverAfterRestart,
      bundledBaselineQbc: serverAfterRestart.baselineBytes,
      preferDelta: true,
    );
    final bridgeAfterRestart = HorizonHostBridge(
      textures: bridge.textures,
      language: 'ar',
    );
    final sessionAfterRestart =
        QudsSession(hostModules: [bridgeAfterRestart.toHostModule()]);

    final reboot = await clientAfterRestart.bootIntoSession(
      sessionAfterRestart,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(reboot.runResult.succeeded, isTrue,
        reason: 'Persisted boot failed: ${reboot.runResult.error}');
    expect(reboot.activeSlot, 'b');
    expect(bridgeAfterRestart.latestUi.version, '1.2.0');

    // 5. Push v1.3.0-broken after restart -> MUST blacklist & auto-rollback to v1.2.0!
    await serverAfterRestart.publishSpec(horizonOtaCatalog[2]);
    final syncBroken = await clientAfterRestart.checkAndStageUpdate();
    expect(syncBroken.updated, isTrue, reason: syncBroken.message);

    sessionAfterRestart.clear();
    final bootBroken = await clientAfterRestart.bootIntoSession(
      sessionAfterRestart,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(bootBroken.rolledBack, isTrue);
    expect(bootBroken.rolledBackFromReleaseId, '1.3.0-broken');
    expect(bridgeAfterRestart.latestUi.version, '1.2.0');
    await sessionAfterRestart.dispose();
  });

  testWidgets(
      '100% Pure quds:ui Widget Test: Intro screen, CodePush modal & live v1.1/v1.2 upgrades',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      QudsHorizon3DApp(
        assetTextLoader: (relPath) => File(relPath).readAsString(),
        storageOverride: QudsMemoryCodePushStorage(),
      ),
    );

    Future<void> waitForKey(Key key) async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        if (find.byKey(key).evaluate().isNotEmpty) return;
      }
    }

    await waitForKey(const Key('intro_play_btn'));
    expect(find.textContaining('Boot Error'), findsNothing);
    expect(find.byKey(const Key('intro_play_btn')), findsOneWidget);
    expect(find.byKey(const Key('intro_codepush_btn')), findsOneWidget);

    // Tap CodePush Upgrade button from 100% pure quds:ui Intro Screen
    await tester.tap(find.byKey(const Key('intro_codepush_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('codepush_console_sheet')), findsOneWidget);
    expect(find.byKey(const Key('push_1.1.0')), findsOneWidget);

    // Push v1.1.0 -> Live swap into Level 3 with pure quds:ui Turbo button!
    await tester.tap(find.byKey(const Key('push_1.1.0')));
    await waitForKey(const Key('dock_turbo_btn'));
    expect(find.byKey(const Key('dock_turbo_btn')), findsOneWidget);
    expect(find.byKey(const Key('hud_codepush_btn')), findsOneWidget);

    // Open CodePush Console from in-game pure quds:ui HUD & push v1.2.0!
    await tester.tap(find.byKey(const Key('hud_codepush_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('codepush_console_sheet')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('push_1.2.0')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('push_1.2.0')));
    await waitForKey(const Key('dock_laser_btn'));
    expect(find.byKey(const Key('dock_laser_btn')), findsOneWidget);
  });
}
