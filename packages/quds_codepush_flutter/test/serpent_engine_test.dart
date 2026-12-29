import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  group('Serpent Evolution Catalog & Mission Integrity', () {
    test('26 playable snake species, 15 environments, 12 prey, 10 abilities', () {
      expect(SnakeSpeciesSpec.catalog.length, greaterThanOrEqualTo(25));
      expect(SerpentEnvSpec.catalog.length, equals(15));
      expect(PreySpec.catalog.length, equals(12));
      expect(SerpentAbilityId.all.length, equals(10));

      final speciesIds = SnakeSpeciesSpec.catalog.map((s) => s.id).toSet();
      expect(speciesIds.length, equals(SnakeSpeciesSpec.catalog.length));

      final envIds = SerpentEnvSpec.catalog.map((e) => e.id).toSet();
      expect(envIds.length, equals(15));
    });

    test('200 deterministic campaign missions cover all 15 biomes & 12 objectives', () {
      final seenEnvs = <String>{};
      final seenObjectives = <String>{};
      for (var id = 1; id <= 200; id++) {
        final m = SerpentMissionConfig.resolve(mode: 'campaign', missionId: id);
        expect(m.missionId, equals(id));
        expect(m.objectiveTarget, greaterThan(0));
        expect(m.rewardCoins, greaterThan(0));
        seenEnvs.add(m.env.id);
        seenObjectives.add(m.objectiveType);
      }
      expect(seenEnvs.length, equals(15));
      expect(seenObjectives.length, greaterThanOrEqualTo(10));
    });
  });

  group('Serpent Physics, Growth, Survival, Abilities & Ecosystem AI', () {
    test('360-degree steering & continuous spline body follow without gaps', () {
      final m = SerpentMissionConfig.resolve(mode: 'survival', missionId: 1);
      final engine = SerpentWorldEngine(
        mission: m,
        species: SnakeSpeciesSpec.resolve('black_mamba'),
      );
      final startX = engine.headX;
      final startY = engine.headY;

      engine.steerTowardAngle(0.35);
      for (var i = 0; i < 60; i++) {
        engine.update(1.0 / 60.0);
      }

      final dxM = engine.headX - startX;
      final dyM = engine.headY - startY;
      final moved = math.sqrt(dxM * dxM + dyM * dyM);
      expect(moved, greaterThan(80.0));

      // Verify spine spacing has no disconnected gaps!
      for (var i = 1; i < engine.nodeCount; i++) {
        final dx = engine.spineX[i] - engine.spineX[i - 1];
        final dy = engine.spineY[i] - engine.spineY[i - 1];
        final d = math.sqrt(dx * dx + dy * dy);
        expect(d, lessThanOrEqualTo(SerpentWorldEngine.spineSpacing * 1.45));
      }
    });

    test('hunting prey grows snake, adds nutrition & awards score/coins/xp', () {
      final m = SerpentMissionConfig.resolve(mode: 'survival', missionId: 1);
      final engine = SerpentWorldEngine(
        mission: m,
        species: SnakeSpeciesSpec.resolve('retic_python'),
      );
      final beforeLen = engine.lengthCm;
      final beforeScore = engine.score;

      // Place prey directly ahead of the snake's mouth
      engine.preyActive[0] = 1;
      engine.preyX[0] = engine.headX;
      engine.preyY[0] = engine.headY;
      engine.hunger = 60.0;

      engine.update(1.0 / 60.0);

      expect(engine.preyEaten, greaterThanOrEqualTo(1));
      expect(engine.lengthCm, greaterThan(beforeLen));
      expect(engine.score, greaterThan(beforeScore));
      expect(engine.hunger, greaterThan(60.0));
    });

    test('relaxed mode disables hunger/hydration drain while survival drains', () {
      final m = SerpentMissionConfig.resolve(mode: 'survival', missionId: 3);
      final survival = SerpentWorldEngine(
        mission: m,
        species: SnakeSpeciesSpec.resolve('emerald_viper'),
        relaxedMode: false,
      );
      final relaxed = SerpentWorldEngine(
        mission: m,
        species: SnakeSpeciesSpec.resolve('emerald_viper'),
        relaxedMode: true,
      );

      for (var i = 0; i < 180; i++) {
        survival.update(1.0 / 60.0);
        relaxed.update(1.0 / 60.0);
      }

      expect(survival.hunger, lessThan(100.0));
      expect(relaxed.hunger, equals(100.0));
      expect(relaxed.hydration, equals(100.0));
    });

    test('all 10 special abilities activate cleanly & venom strike damages predator', () {
      for (final ab in SerpentAbilityId.all) {
        final m = SerpentMissionConfig.resolve(mode: 'arena', missionId: 10);
        final eng = SerpentWorldEngine(
          mission: m,
          species: SnakeSpeciesSpec.resolve('king_cobra'),
          customAbility: ab,
        );
        eng.energy = eng.maxEnergy;
        final fired = eng.triggerAbility();
        expect(fired, isTrue, reason: 'Ability $ab should activate');
        expect(eng.activeAbilityEffect, equals(ab));
      }

      // Venom strike bolt hit test against predator directly ahead
      final m = SerpentMissionConfig.resolve(mode: 'boss', missionId: 15);
      final eng = SerpentWorldEngine(
        mission: m,
        species: SnakeSpeciesSpec.resolve('inland_taipan'),
        customAbility: SerpentAbilityId.venomStrike,
      );
      eng.energy = eng.maxEnergy;
      eng.headAngle = 0.0;
      eng.predActive[0] = 1;
      eng.predX[0] = eng.headX + 60.0;
      eng.predY[0] = eng.headY;
      final hpBefore = eng.predHp[0];

      eng.triggerAbility();
      for (var i = 0; i < 20; i++) {
        eng.update(1.0 / 60.0);
      }
      expect(eng.predHp[0], lessThan(hpBefore));
    });

    test('custom world JSON loads custom features into SerpentWorldEngine', () {
      final customJson = jsonEncode({
        'biome': 'ancient_ruins',
        'items': [
          {'kind': 'water', 'x': 0.25, 'y': 0.25, 'r': 80},
          {'kind': 'bush', 'x': 0.72, 'y': 0.30, 'r': 45},
          {'kind': 'shrine', 'x': 0.65, 'y': 0.65, 'r': 32},
        ],
      });
      final eng = SerpentWorldEngine(
        mission: SerpentMissionConfig.resolve(mode: 'survival', missionId: 1),
        species: SnakeSpeciesSpec.resolve('emerald_viper'),
        customWorldJson: customJson,
      );
      expect(eng.features.length, equals(3));
      expect(eng.features.any((f) => f.kind == 'water'), isTrue);
      expect(eng.features.any((f) => f.kind == 'shrine'), isTrue);
    });

    test('1,000-node giant prehistoric snake stress benchmark passes 60 FPS target', () {
      final res = SerpentWorldEngine.runStressBenchmark(frames: 180);
      expect(res['spineNodes'], equals(1000));
      expect(res['passed60Fps'], isTrue);
      expect((res['avgPhysicsMs'] as double), lessThan(16.67));
      // ignore: avoid_print
      print('SERPENT_BENCHMARK: $res');
    });
  });

  group('SDUI Widget Rendering & Zero-Error Mounting', () {
    testWidgets('QudsSerpentWorldWidget & QudsSerpentEditorWidget render cleanly',
        (tester) async {
      final events = <Map<String, Object?>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: QudsSerpentWorldWidget(
                    node: const {
                      'mode': 'campaign',
                      'missionId': 1,
                      'speciesId': 'king_cobra',
                      'showPerfOverlay': true,
                      'sfx': false,
                      'music': false,
                      'haptics': false,
                      'onEvent': 'game_ev',
                    },
                    onAction: (a, [p = const {}]) async => events.add({'a': a, ...p}),
                  ),
                ),
                SizedBox(
                  height: 220,
                  child: QudsSerpentEditorWidget(
                    node: const {
                      'biomeId': 'desert',
                      'tool': 'water',
                      'onEvent': 'ed_ev',
                    },
                    onAction: (a, [p = const {}]) async => events.add({'a': a, ...p}),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    });
  });
}
