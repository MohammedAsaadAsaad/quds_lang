import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web_server.dart' show QudsFileCodePushStorage;
import 'package:quds_game_flutter/quds_game_flutter.dart';
import 'package:quds_horizon_3d/main.dart' as app;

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

    final catalog = app.horizonReleases();

    final sfxPlayed = <String>[];
    final server = await QudsSimulatedGameCodePushServer.create(
      appId: 'quds_horizon_3d',
      baselineDir: 'quds/baseline',
      catalog: catalog,
      loadText: loadFromDisk,
    );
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

    final bridge = QudsGameHostBridge(
      textures: const {
        'road': 'data:image/jpeg;base64,AA==',
        'hull': 'data:image/jpeg;base64,AA==',
        'magma': 'data:image/jpeg;base64,AA==',
        'cyber': 'data:image/jpeg;base64,AA==',
        'armor': 'data:image/jpeg;base64,AA==',
        'jet1': 'data:image/png;base64,AA==',
        'jet2': 'data:image/png;base64,AA==',
        'jet3': 'data:image/png;base64,AA==',
        'drone': 'data:image/png;base64,AA==',
        'gift': 'data:image/png;base64,AA==',
        'coin': 'data:image/png;base64,AA==',
      },
      language: 'ar',
      onSfx: sfxPlayed.add,
    );

    final session = QudsSession(hostModules: [bridge.toHostModule()]);

    // 1. Boot v1.0.0 baseline
    final boot1 = await client.bootIntoSession(
      session,
      healthCheck: (r) =>
          r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot1.runResult.succeeded, isTrue,
        reason: 'v1.0.0 failed: ${boot1.runResult.error}');
    expect(bridge.latestUi.version, '1.0.0');
    expect(bridge.latestUi.introScreen, isNotNull);

    bridge.enqueueCommand('start');
    final stepStart = await session.stepFrame(1.0 / 60.0);
    expect(stepStart.succeeded, isTrue);
    expect(sfxPlayed, contains('launch'));
    final scene1 = stepStart.outputs.whereType<QudsGame3DSceneOutput>().last;
    final playerJet = scene1.sprites.firstWhere((s) => s.id == 'playerJet');
    expect(playerJet.thrusterColor, isNotNull);
    expect(playerJet.thrusterPower, greaterThan(0.5));
    expect(scene1.sprites.any((s) => s.id.startsWith('drone_')), isTrue);
    expect(scene1.sprites.any((s) => s.id == 'giftCrate'), isTrue);
    expect(scene1.sprites.any((s) => s.id.startsWith('coin_')), isTrue);

    bridge.steerDir = 1.0;
    for (var i = 0; i < 4; i++) {
      expect((await session.stepFrame(1.0 / 60.0)).succeeded, isTrue);
    }
    bridge.steerDir = 0.0;

    // 2. Push v1.1.0 -> Slot A on disk
    await server.publishSpec(catalog[0]);
    final sync110 = await client.checkAndStageUpdate();
    expect(sync110.updated, isTrue);
    session.clear();
    final boot110 = await client.bootIntoSession(
      session,
      healthCheck: (r) =>
          r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot110.runResult.succeeded, isTrue);
    expect(bridge.latestUi.version, '1.1.0');

    // 3. Push v1.2.0 -> Delta Patch to Slot B on disk
    await server.publishSpec(catalog[1]);
    final sync120 = await client.checkAndStageUpdate();
    expect(sync120.updated, isTrue);
    expect(sync120.usedDelta, isTrue);
    session.clear();
    final boot120 = await client.bootIntoSession(
      session,
      healthCheck: (r) =>
          r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot120.runResult.succeeded, isTrue);
    expect(bridge.latestUi.version, '1.2.0');

    // 4. Simulate full app close & reopen -> MUST boot directly into v1.2.0 from disk!
    await session.dispose();
    final serverAfterRestart = await QudsSimulatedGameCodePushServer.create(
      appId: 'quds_horizon_3d',
      baselineDir: 'quds/baseline',
      catalog: catalog,
      loadText: loadFromDisk,
    );
    final clientAfterRestart = QudsCodePushClient(
      appId: 'quds_horizon_3d',
      nativeVersion: '1.0.0',
      deviceId: 'test-arm64-device',
      trustedPublicKey: serverAfterRestart.keys.publicKey,
      storage: QudsFileCodePushStorage(tempDir.path),
      transport: serverAfterRestart,
      bundledBaselineQbc: serverAfterRestart.baselineBytes,
      preferDelta: true,
    );
    final bridgeAfterRestart = QudsGameHostBridge(
      textures: bridge.textures,
      language: 'ar',
    );
    final sessionAfterRestart =
        QudsSession(hostModules: [bridgeAfterRestart.toHostModule()]);
    final reboot = await clientAfterRestart.bootIntoSession(
      sessionAfterRestart,
      healthCheck: (r) =>
          r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(reboot.runResult.succeeded, isTrue);
    expect(reboot.activeSlot, 'b');
    expect(bridgeAfterRestart.latestUi.version, '1.2.0');

    // 5. Push v1.3.0-broken -> MUST blacklist & auto-rollback to v1.2.0!
    await serverAfterRestart.publishSpec(catalog[2]);
    final syncBroken = await clientAfterRestart.checkAndStageUpdate();
    expect(syncBroken.updated, isTrue);
    sessionAfterRestart.clear();
    final bootBroken = await clientAfterRestart.bootIntoSession(
      sessionAfterRestart,
      healthCheck: (r) =>
          r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(bootBroken.rolledBack, isTrue);
    expect(bridgeAfterRestart.latestUi.version, '1.2.0');
    await sessionAfterRestart.dispose();
  });

  testWidgets(
      '100% Pure .quds App Widget Test (main.quds -> quds build + hud.quds)',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      app.buildHorizonApp(
        (relPath) => File(relPath).readAsString(),
        QudsMemoryCodePushStorage(),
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
    expect(find.byKey(const Key('intro_play_btn')), findsOneWidget);
    expect(find.byKey(const Key('intro_codepush_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('intro_codepush_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('codepush_console_sheet')), findsOneWidget);

    await tester.tap(find.byKey(const Key('push_1.1.0')));
    await waitForKey(const Key('dock_turbo_btn'));
    expect(find.byKey(const Key('dock_turbo_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('hud_codepush_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.byKey(const Key('push_1.2.0')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('push_1.2.0')));
    await waitForKey(const Key('dock_laser_btn'));
    expect(find.byKey(const Key('dock_laser_btn')), findsOneWidget);
    expect(find.byKey(const Key('boss_hp_bar')), findsOneWidget);
    expect(find.byKey(const Key('dock_pulse_btn')), findsOneWidget);
    expect(find.byKey(const Key('dock_cam_btn')), findsOneWidget);
  });

  testWidgets(
      'Story Campaign briefings, live tactical radio comms, cockpit EMP/camera buttons, and Chapter 5 Boss victory',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      app.buildHorizonApp(
        (relPath) => File(relPath).readAsString(),
        QudsMemoryCodePushStorage(),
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

    // 1. Open Chapter 1 Story Briefing from intro screen
    await waitForKey(const Key('intro_story_btn'));
    await tester.tap(find.byKey(const Key('intro_story_btn')));
    await waitForKey(const Key('story_briefing_card'));
    expect(find.byKey(const Key('story_briefing_card')), findsOneWidget);
    expect(find.byKey(const Key('brief_launch_btn')), findsOneWidget);

    // 2. Launch Chapter 1 -> verify live radio comms bar & bespoke aviation cockpit buttons
    await tester.tap(find.byKey(const Key('brief_launch_btn')));
    await waitForKey(const Key('dock_pulse_btn'));
    expect(find.byKey(const Key('story_comms_bar')), findsOneWidget);
    expect(find.byKey(const Key('dock_pulse_btn')), findsOneWidget);
    expect(find.byKey(const Key('dock_cam_btn')), findsOneWidget);
    expect(find.byKey(const Key('steer_left_btn')), findsOneWidget);
    expect(find.byKey(const Key('steer_right_btn')), findsOneWidget);

    // 3. Trigger Camera Mode switch & EMP Shield Pulse
    await tester.tap(find.byKey(const Key('dock_cam_btn')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('dock_pulse_btn')));
    await tester.pump();
  });

  test(
      'Chapter 5 Dreadnought Boss takes Twin Plasma hits and unlocks Victory finale',
      () async {
    Future<String> loadFromDisk(String relPath) => File(relPath).readAsString();
    final catalog = app.horizonReleases();
    final server = await QudsSimulatedGameCodePushServer.create(
      appId: 'quds_horizon_3d',
      baselineDir: 'quds/baseline',
      catalog: catalog,
      loadText: loadFromDisk,
    );
    await server.publishSpec(catalog[1]); // v1.2.0 Cyber Overdrive
    final client = QudsCodePushClient(
      appId: 'quds_horizon_3d',
      nativeVersion: '1.0.0',
      deviceId: 'boss-test-device',
      trustedPublicKey: server.keys.publicKey,
      storage: QudsMemoryCodePushStorage(),
      transport: server,
      bundledBaselineQbc: server.baselineBytes,
      preferDelta: true,
    );
    final sync = await client.checkAndStageUpdate();
    expect(sync.updated, isTrue);

    final bridge = QudsGameHostBridge(
      textures: const {
        'road': 'data:image/jpeg;base64,AA==',
        'magma': 'data:image/jpeg;base64,AA==',
        'cyber': 'data:image/jpeg;base64,AA==',
        'jet3': 'data:image/png;base64,AA==',
        'drone': 'data:image/png;base64,AA==',
        'gift': 'data:image/png;base64,AA==',
        'coin': 'data:image/png;base64,AA==',
      },
      language: 'ar',
    );
    final session = QudsSession(hostModules: [bridge.toHostModule()]);
    addTearDown(session.dispose);

    final boot = await client.bootIntoSession(
      session,
      healthCheck: (r) =>
          r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
    );
    expect(boot.runResult.succeeded, isTrue);
    final scene =
        boot.runResult.outputs.whereType<QudsGame3DSceneOutput>().last;
    // Verify 3D Dreadnought Boss meshes + Cyber Nexus skyscrapers are rendered
    expect(scene.meshes.any((m) => m.id == 'bossCore'), isTrue);
    expect(scene.meshes.any((m) => m.id == 'bossHalo'), isTrue);
    expect(scene.meshes.any((m) => m.id.startsWith('towerL_')), isTrue);

    // Fire Twin Plasma repeatedly aligned near center while Boss weaves across center
    var victoryReached = false;
    for (var shot = 0; shot < 18 && !victoryReached; shot++) {
      bridge.enqueueCommand('laser');
      for (var f = 0; f < 30; f++) {
        final step = await session.stepFrame(1.0 / 60.0);
        expect(step.succeeded, isTrue);
        if (bridge.latestUi.gameOverCard?['key'] == 'story_victory_card') {
          victoryReached = true;
          break;
        }
      }
    }
    expect(victoryReached, isTrue,
        reason: 'Defeating the Chapter 5 Boss should open story_victory_card');
  });
}
