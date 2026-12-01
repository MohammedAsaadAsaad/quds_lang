import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_horizon_3d/codepush_simulator.dart';
import 'package:quds_horizon_3d/main.dart';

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

    // 1. Boot v1.0.0 baseline -> starts cleanly in cinematic intro menu mode!
    final boot1 = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot1.runResult.succeeded, isTrue,
        reason: 'v1.0.0 failed: ${boot1.runResult.error}');
    expect(boot1.activeSlot, 'baseline');
    expect(bridge.latestUi.version, '1.0.0');
    expect(bridge.latestUi.maxStages, 2);
    expect(bridge.latestUi.introScreen, isNotNull);

    // Launch into gameplay via 'start' command
    bridge.enqueueCommand('start');
    final stepStart = await session.stepFrame(1.0 / 60.0);
    expect(stepStart.succeeded, isTrue, reason: '${stepStart.error}');
    expect(bridge.latestUi.introScreen, isNull);
    expect(bridge.latestUi.topHud, isNotNull);
    expect(bridge.latestUi.bottomControls, isNotNull);

    // Steer right
    bridge.enqueueCommand('right');
    final stepSteer = await session.stepFrame(1.0 / 60.0);
    expect(stepSteer.succeeded, isTrue, reason: '${stepSteer.error}');

    // 2. Push v1.1.0 (Solar Storm: +Levels 3 & 4 + Gold quds:ui + Turbo & Combo)
    await server.publishSpec(horizonOtaCatalog[0]);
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
    expect(bridge.latestUi.version, '1.1.0');
    expect(bridge.latestUi.maxStages, 4);

    bridge.enqueueCommand('turbo');
    final stepTurbo = await session.stepFrame(1.0 / 60.0);
    expect(stepTurbo.succeeded, isTrue, reason: '${stepTurbo.error}');

    // 3. Push v1.2.0 (Cyber Overdrive: +Level 5 + 3D Plasma Laser + Delta Patch!)
    await server.publishSpec(horizonOtaCatalog[1]);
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
    expect(bridge.latestUi.version, '1.2.0');
    expect(bridge.latestUi.maxStages, 5);

    bridge.enqueueCommand('laser');
    final stepLaser = await session.stepFrame(1.0 / 60.0);
    expect(stepLaser.succeeded, isTrue, reason: '${stepLaser.error}');

    // 4. Push v1.3.0-broken -> MUST auto-rollback to v1.2.0 & blacklist!
    await server.publishSpec(horizonOtaCatalog[2]);
    final syncBroken = await client.checkAndStageUpdate();
    expect(syncBroken.updated, isTrue, reason: syncBroken.message);

    session.clear();
    final bootBroken = await client.bootIntoSession(
      session,
      healthCheck: (r) => r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(bootBroken.rolledBack, isTrue);
    expect(bootBroken.rolledBackFromReleaseId, '1.3.0-broken');
    expect(bootBroken.runResult.succeeded, isTrue);
    expect(bridge.latestUi.version, '1.2.0');

    final stateAfterRollback = await client.loadState();
    expect(stateAfterRollback.blacklistedReleases, contains('1.3.0-broken'));
  });

  testWidgets('UI Widget Test: Intro screen, CodePush button opens modal, live upgrade works',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      QudsHorizon3DApp(
        assetTextLoader: (relPath) => File(relPath).readAsString(),
      ),
    );

    // Wait for async asset loading & Quds baseline boot inside runAsync
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      if (find.byKey(const Key('intro_play_btn')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.textContaining('Boot Error'), findsNothing);

    // 1. Intro Screen MUST be visible with both Launch & CodePush Upgrade buttons!
    expect(find.byKey(const Key('intro_play_btn')), findsOneWidget);
    expect(find.byKey(const Key('intro_codepush_btn')), findsOneWidget);

    // 2. Tap CodePush Upgrade button from Intro -> Console Sheet MUST open!
    await tester.tap(find.byKey(const Key('intro_codepush_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('codepush_console_sheet')), findsOneWidget);
    expect(find.byKey(const Key('push_1.1.0')), findsOneWidget);

    Future<void> waitForKey(Key key) async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        if (find.byKey(key).evaluate().isNotEmpty) return;
      }
    }

    // 3. Tap Push v1.1.0 -> Live hot-swap into Level 3 with Turbo button!
    await tester.tap(find.byKey(const Key('push_1.1.0')));
    await waitForKey(const Key('dock_turbo_btn'));
    expect(find.byKey(const Key('dock_turbo_btn')), findsOneWidget);
    expect(find.byKey(const Key('hud_codepush_btn')), findsOneWidget);

    // 4. Open CodePush Console FROM IN-GAME HUD & push v1.2.0 -> Laser button appears!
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
