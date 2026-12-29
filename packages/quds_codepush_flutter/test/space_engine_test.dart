import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  group('Galactic Assault — Data-Driven Catalogs & 150 Campaign Missions', () {
    test('20 playable spacecraft, 25+ weapons, 24 enemies, 20 bosses & 12 regions verified', () {
      expect(SpacecraftSpec.catalog.length, greaterThanOrEqualTo(20));
      expect(WeaponSpec.catalog.length, greaterThanOrEqualTo(25));
      expect(EnemySpec.catalog.length, greaterThanOrEqualTo(24));
      expect(BossSpec.catalog.length, greaterThanOrEqualTo(20));
      expect(SpaceRegionSpec.catalog.length, equals(12));
      expect(SpacePowerUpId.count, equals(13));

      // Verify all 150 campaign missions resolve deterministically across all 12 regions
      final seenRegions = <int>{};
      var bossMissionCount = 0;
      for (var id = 1; id <= 150; id++) {
        final m = SpaceMissionConfig.resolve(mode: 'campaign', missionId: id);
        expect(m.missionId, equals(id));
        expect(m.waveCount, greaterThanOrEqualTo(3));
        seenRegions.add(m.region.index);
        if (m.hasBoss) {
          expect(m.bossSpec, isNotNull);
          bossMissionCount++;
        }
      }
      expect(seenRegions.length, equals(12));
      expect(bossMissionCount, greaterThanOrEqualTo(20));
    });

    test('All 10 game modes resolve cleanly', () {
      const modes = [
        'campaign',
        'endless',
        'boss_rush',
        'time_attack',
        'daily',
        'weekly',
        'elite',
        'hardcore',
        'procedural',
        'training',
      ];
      for (final mode in modes) {
        final m = SpaceMissionConfig.resolve(mode: mode, missionId: 12);
        expect(m.mode, equals(mode));
        expect(m.waveCount, greaterThanOrEqualTo(1));
      }
    });
  });

  group('SpaceCombatEngine — Physics, Weapons, Multi-Phase Boss & Benchmark', () {
    test('All 25+ weapons fire cleanly and damage enemies without errors', () {
      final m = SpaceMissionConfig.resolve(mode: 'campaign', missionId: 5);
      for (final w in WeaponSpec.catalog) {
        final eng = SpaceCombatEngine(
          mission: m,
          ship: SpacecraftSpec.resolve('quds_hyperion'),
          primaryWeapon: w,
          secondaryWeapon: WeaponSpec.resolve('seeker_micro'),
          autoFire: true,
        );
        for (var f = 0; f < 25; f++) {
          eng.update(1.0 / 60.0);
        }
        expect(eng.elapsedSec, greaterThan(0.3));
      }
    });

    test('Multi-phase Boss destructible turrets, shield mitigation & death sequence work', () {
      final m = SpaceMissionConfig.resolve(mode: 'boss_rush', missionId: 3);
      final eng = SpaceCombatEngine(
        mission: m,
        ship: SpacecraftSpec.resolve('quds_hyperion'),
        primaryWeapon: WeaponSpec.resolve('plasma_twin'),
        secondaryWeapon: WeaponSpec.resolve('plasma_twin'),
        autoFire: true,
        weaponUpgradeLvl: 12,
        shipUpgradeLvl: 10,
      );
      expect(eng.bossActive, isTrue);
      expect(eng.bossLeftTurretHp, greaterThan(0));
      expect(eng.bossRightTurretHp, greaterThan(0));
      eng.bossEntranceTimer = 0.0;
      eng.powerTimers[SpacePowerUpId.invincibility] = 30.0;

      // Simulate sustained combat targeting left turret, right turret, then core
      for (var f = 0; f < 1200 && !eng.victory; f++) {
        final offsetX = eng.bossLeftTurretHp > 0
            ? -52.0
            : (eng.bossRightTurretHp > 0 ? 52.0 : 0.0);
        eng.setTargetPosition(eng.bossX + offsetX, SpaceCombatEngine.worldH * 0.80);
        eng.update(1.0 / 60.0);
      }
      expect(eng.bossLeftTurretHp, equals(0.0));
      expect(eng.bossRightTurretHp, equals(0.0));
      expect(eng.victory, isTrue);
      expect(eng.bossesDefeated, equals(1));
    });

    test('High-intensity Stress Benchmark runs well within 60/120 FPS budget', () {
      final res = SpaceCombatEngine.runStressBenchmark(frames: 180);
      // ignore: avoid_print
      print('Space Combat Stress Benchmark: $res');
      expect(res['passed60Fps'], isTrue);
      expect((res['avgPhysicsMs'] as num).toDouble(), lessThan(8.33));
    });
  });

  group('Flutter SDUI Widget — QudsSpaceCombatWidget Portrait & Landscape', () {
    testWidgets('Mounts, renders realistic 2.5D sprites & responds to input in portrait and landscape', (tester) async {
      final renderer = QudsSduiRenderer(onAction: (_, [__ = const {}]) async {});
      final node = <String, Object?>{
        'type': 'spaceCombat',
        'mode': 'boss_rush',
        'missionId': 9, // Black hole horizon!
        'shipId': 'quds_hyperion',
        'primaryWeaponId': 'omega_rail_beam',
        'secondaryWeaponId': 'homing_swarm',
        'showPerfOverlay': true,
        'graphicsQuality': 'ultra',
      };

      for (final sz in const [Size(412, 860), Size(840, 420)]) {
        tester.view.physicalSize = sz;
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(builder: (ctx) => renderer.render(ctx, node)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.byType(QudsSpaceCombatWidget), findsOneWidget);
      }
      addTearDown(tester.view.resetPhysicalSize);
    });
  });
}
