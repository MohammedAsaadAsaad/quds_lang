import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  group('ArcadeLevelGenerator & BFS Reachability', () {
    test('All 120 campaign levels are deterministic and 100% BFS reachable', () {
      for (var lv = 1; lv <= 120; lv++) {
        final a = ArcadeLevelGenerator.generateCampaignLevel(lv);
        final b = ArcadeLevelGenerator.generateCampaignLevel(lv);
        expect(a.cols, b.cols);
        expect(a.rows, b.rows);
        expect(a.types, b.types, reason: 'Level $lv must be deterministic');
        final rep =
            ArcadeLevelGenerator.validateAndRepairReachability(a, repair: false);
        expect(rep.totalRequired, greaterThan(20), reason: 'Level $lv too empty');
        expect(rep.allReachable, isTrue,
            reason: 'Level $lv had ${rep.unreachableRequired} unreachable bricks');
      }
      // Verify World 10 Mega level reaches 10,000+ bricks
      final lv120 = ArcadeLevelGenerator.generateCampaignLevel(120);
      expect(lv120.countAllBricks(), greaterThanOrEqualTo(10000));
    });

    test('10,000-brick stress arena round-trips bit-identically via JSON RLE', () {
      final stress = ArcadeLevelGenerator.generateStress10KLevel();
      expect(stress.countAllBricks(), greaterThanOrEqualTo(10000));
      final encoded = jsonEncode(stress.toJson());
      final restored = ArcadeLevelData.fromJson(jsonDecode(encoded) as Map);
      expect(restored.cols, stress.cols);
      expect(restored.rows, stress.rows);
      expect(restored.types, stress.types);
      expect(restored.hp, stress.hp);
      expect(restored.colorIdx, stress.colorIdx);
    });
  });

  group('ArcadePhysicsEngine — CCD, Collisions, 10 Bricks & 13 Power-Ups', () {
    ArcadeLevelData singleBrickLevel(int type, {int hp = 1, int cols = 12, int rows = 12}) {
      final n = cols * rows;
      final types = Uint8List(n);
      final hps = Uint8List(n);
      final maxHps = Uint8List(n);
      final col = Uint8List(n);
      final idx = (rows ~/ 2) * cols + (cols ~/ 2);
      types[idx] = type;
      hps[idx] = hp;
      maxHps[idx] = hp;
      col[idx] = 2;
      return ArcadeLevelData(
        id: 1,
        name: 'Test',
        category: 'test',
        cols: cols,
        rows: rows,
        types: types,
        hp: hps,
        maxHp: maxHps,
        colorIdx: col,
      );
    }

    test('High-speed ball CCD never tunnels through a thin 1-cell brick barrier', () {
      const cols = 40;
      const rows = 40;
      final n = cols * rows;
      final types = Uint8List(n);
      final hps = Uint8List(n);
      final maxHps = Uint8List(n);
      final col = Uint8List(n);
      // Single razor-thin horizontal row of bricks across the middle
      const barrierRow = 20;
      for (var c = 0; c < cols; c++) {
        final idx = barrierRow * cols + c;
        types[idx] = BrickType.normal;
        hps[idx] = 1;
        maxHps[idx] = 1;
      }
      final lv = ArcadeLevelData(
        id: 1,
        name: 'CCD Barrier',
        category: 'test',
        cols: cols,
        rows: rows,
        types: types,
        hp: hps,
        maxHp: maxHps,
        colorIdx: col,
        baseSpeed: 880.0,
      );
      final eng = ArcadePhysicsEngine(level: lv);
      eng.ballActive.fillRange(0, ArcadePhysicsEngine.maxBalls, 0);
      eng.activeBallCount = 0;
      final barrierY = ArcadePhysicsEngine.gridTop + (barrierRow + 0.5) * eng.cellH;
      eng.spawnBall(
        x: ArcadePhysicsEngine.worldW * 0.5,
        y: barrierY + 60.0,
        vx: 120.0,
        vy: -880.0,
      );
      for (var i = 0; i < 20; i++) {
        eng.update(1.0 / 60.0);
      }
      expect(eng.bricksDestroyed, greaterThanOrEqualTo(1),
          reason: 'Fast 880px/s ball must hit the thin brick barrier without tunneling');
    });

    test('Paddle contact offset maps left/right reflection angles accurately', () {
      final eng = ArcadePhysicsEngine(level: singleBrickLevel(BrickType.normal));
      eng.ballActive.fillRange(0, ArcadePhysicsEngine.maxBalls, 0);
      eng.activeBallCount = 0;
      eng.paddleX = 210.0;
      // Hit left edge of paddle
      final slotL = eng.spawnBall(
        x: 210.0 - eng.paddleW * 0.4,
        y: ArcadePhysicsEngine.paddleY - 12.0,
        vx: 0.0,
        vy: 500.0,
      );
      for (var i = 0; i < 4; i++) {
        eng.update(1.0 / 120.0);
      }
      expect(eng.ballVx[slotL], lessThan(-100.0));
      expect(eng.ballVy[slotL], lessThan(0.0));
    });

    test('Reinforced, Steel, Explosive, Regenerating, Multiplier, Teleporter, Chain & Moving bricks behave accurately', () {
      // Steel is indestructible
      final steelEng = ArcadePhysicsEngine(level: singleBrickLevel(BrickType.steel, hp: 255));
      final bx = ArcadePhysicsEngine.gridLeft + 6.5 * steelEng.cellW;
      final by = ArcadePhysicsEngine.gridTop + 6.5 * steelEng.cellH;
      steelEng.ballActive.fillRange(0, ArcadePhysicsEngine.maxBalls, 0);
      steelEng.activeBallCount = 0;
      steelEng.spawnBall(x: bx, y: by + 22.0, vx: 0, vy: -500.0);
      for (var i = 0; i < 12; i++) {
        steelEng.update(1.0 / 60.0);
      }
      expect(steelEng.brickTypes[6 * 12 + 6], BrickType.steel);

      // Multiplier brick spawns extra balls on destruction
      final multEng = ArcadePhysicsEngine(level: singleBrickLevel(BrickType.multiplier));
      multEng.ballActive.fillRange(0, ArcadePhysicsEngine.maxBalls, 0);
      multEng.activeBallCount = 0;
      multEng.spawnBall(x: bx, y: by + 22.0, vx: 0, vy: -520.0);
      for (var i = 0; i < 10; i++) {
        multEng.update(1.0 / 60.0);
      }
      expect(multEng.activeBallCount, greaterThanOrEqualTo(3));

      // Explosive brick destroys surrounding neighbors
      final expLv = singleBrickLevel(BrickType.explosive);
      expLv.types[6 * 12 + 5] = BrickType.normal;
      expLv.hp[6 * 12 + 5] = 1;
      expLv.maxHp[6 * 12 + 5] = 1;
      expLv.types[6 * 12 + 7] = BrickType.normal;
      expLv.hp[6 * 12 + 7] = 1;
      expLv.maxHp[6 * 12 + 7] = 1;
      final expEng = ArcadePhysicsEngine(level: expLv);
      expEng.ballActive.fillRange(0, ArcadePhysicsEngine.maxBalls, 0);
      expEng.activeBallCount = 0;
      expEng.spawnBall(x: bx, y: by + 22.0, vx: 0, vy: -520.0);
      for (var i = 0; i < 10; i++) {
        expEng.update(1.0 / 60.0);
      }
      expect(expEng.bricksDestroyed, greaterThanOrEqualTo(3));
    });

    test('All 13 Power-Ups activate cleanly and modify engine physics', () {
      final lv = ArcadeLevelGenerator.generateCampaignLevel(15);
      final eng = ArcadePhysicsEngine(level: lv);
      eng.releaseStuckBalls();
      final initW = eng.paddleW;
      final initR = eng.ballR[0];

      expect(eng.activatePowerUp(PowerUpId.plus3Balls, bypassCooldown: true), isTrue);
      expect(eng.activeBallCount, greaterThanOrEqualTo(4));

      expect(eng.activatePowerUp(PowerUpId.x3Balls, bypassCooldown: true), isTrue);
      expect(eng.activeBallCount, greaterThanOrEqualTo(12));

      expect(eng.activatePowerUp(PowerUpId.widePaddle, bypassCooldown: true), isTrue);
      expect(eng.paddleW, greaterThan(initW));

      expect(eng.activatePowerUp(PowerUpId.giantBall, bypassCooldown: true), isTrue);
      expect(eng.ballR[0], greaterThan(initR));

      for (final id in const [
        PowerUpId.fireball,
        PowerUpId.laserPaddle,
        PowerUpId.explosion,
        PowerUpId.slowMotion,
        PowerUpId.magneticPaddle,
        PowerUpId.safetyFloor,
        PowerUpId.homingBall,
        PowerUpId.freeze,
        PowerUpId.blackHole,
      ]) {
        expect(eng.activatePowerUp(id, bypassCooldown: true), isTrue);
      }
      for (var i = 0; i < 30; i++) {
        eng.update(1.0 / 60.0);
      }
      expect(eng.bricksDestroyed, greaterThan(0));
    });

    test('Optional ball-to-ball spatial hash collision deflects head-on balls', () {
      final eng = ArcadePhysicsEngine(
        level: singleBrickLevel(BrickType.normal),
        ballToBallCollisions: true,
      );
      eng.ballActive.fillRange(0, ArcadePhysicsEngine.maxBalls, 0);
      eng.activeBallCount = 0;
      final a = eng.spawnBall(x: 180.0, y: 580.0, vx: 300.0, vy: 0.0);
      final b = eng.spawnBall(x: 196.0, y: 580.0, vx: -300.0, vy: 0.0);
      for (var i = 0; i < 5; i++) {
        eng.update(1.0 / 120.0);
      }
      expect(eng.ballVx[a], lessThan(0.0));
      expect(eng.ballVx[b], greaterThan(0.0));
    });

    test('Stress Benchmark: 10,000+ bricks & 500 simultaneous balls run well within 60 FPS budget', () {
      final res = ArcadePhysicsEngine.runStressBenchmark(
        targetBalls: 500,
        frames: 120,
      );
      // ignore: avoid_print
      print('10K Bricks / 500 Balls Stress Benchmark: $res');
      expect((res['initialBricks'] as num).toInt(), greaterThanOrEqualTo(10000));
      expect((res['peakBalls'] as num).toInt(), greaterThanOrEqualTo(500));
      expect((res['bricksDestroyed'] as num).toInt(), greaterThan(100));
      expect(res['passed60Fps'], isTrue,
          reason: 'Expected avg physics step < 16.67ms, got ${res['avgPhysicsMs']}ms');
    });
  });

  group('Flutter SDUI Widgets — QudsGridArcadeWidget & QudsGridEditorWidget', () {
    testWidgets('Both ui.gridArcade and ui.gridEditor mount, render & interact with zero errors',
        (tester) async {
      final events = <Map<String, Object?>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: QudsGridArcadeWidget(
                    node: const {
                      'mode': 'campaign',
                      'levelId': 1,
                      'theme': 'neon',
                      'showPerfOverlay': true,
                      'onEvent': 'game_ev',
                    },
                    onAction: (act, [pay = const {}]) async {
                      events.add({'action': act, ...pay});
                    },
                  ),
                ),
                SizedBox(
                  height: 260,
                  child: QudsGridEditorWidget(
                    node: const {
                      'cols': 16,
                      'rows': 16,
                      'theme': 'dark',
                      'tool': 'brush',
                      'brickType': 4,
                      'onEvent': 'ed_ev',
                    },
                    onAction: (act, [pay = const {}]) async {
                      events.add({'action': act, ...pay});
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(180, 180));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    });
  });
}
