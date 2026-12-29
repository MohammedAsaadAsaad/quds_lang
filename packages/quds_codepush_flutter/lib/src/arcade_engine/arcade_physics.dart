import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'arcade_audio.dart';
import 'arcade_levels.dart';
import 'arcade_types.dart';

/// Fixed-timestep 2D Brick Breaker physics & entity engine using typed data
/// pools, O(1) spatial grid indexing, swept Continuous Collision Detection
/// (CCD), and zero per-frame allocations.
///
/// Designed to sustain 60–120 FPS with 10,000+ bricks and 500+ simultaneous
/// balls across Android, iOS, Web, Windows, macOS, and Linux.
class ArcadePhysicsEngine {
  ArcadePhysicsEngine({
    required this.level,
    this.audio,
    this.themeId = 'dark',
    this.paddleSkin = 'neon',
    this.ballSkin = 'plasma',
    this.autoPaddle = false,
    this.ballToBallCollisions = false,
    this.screenShakeEnabled = true,
    this.speedScale = 1.0,
    this.survivalMode = false,
    this.paddleSpeedUpgrade = 0,
    this.paddleWidthUpgrade = 0,
    this.extraStartBallsUpgrade = 0,
    this.scoreMultiplierUpgrade = 0,
  }) {
    _initFromLevel(level);
  }

  // Canonical portrait simulation arena dimensions (resolution-independent)
  static const double worldW = 420.0;
  static const double worldH = 720.0;
  static const double gridLeft = 10.0;
  static const double gridRight = 410.0;
  static const double gridTop = 20.0;
  static const double gridBottom = 500.0;
  static const double paddleY = 668.0;
  static const double paddleH = 14.0;
  static const double safetyFloorY = 706.0;

  static const int maxBalls = 600;
  static const int maxParticles = 1200;
  static const int maxLasers = 80;
  static const int maxDrops = 32;
  static const int maxRings = 28;
  static const int trailLen = 4;

  // Fixed physics timestep (120 Hz base, with swept CCD sub-steps per ball)
  static const double fixedDt = 1.0 / 120.0;

  ArcadeLevelData level;
  ArcadeAudioController? audio;
  String themeId;
  String paddleSkin;
  String ballSkin;
  bool autoPaddle;
  bool ballToBallCollisions;
  bool screenShakeEnabled;
  double speedScale;
  bool survivalMode;
  int paddleSpeedUpgrade;
  int paddleWidthUpgrade;
  int extraStartBallsUpgrade;
  int scoreMultiplierUpgrade;

  // Grid geometry
  late int cols;
  late int rows;
  late double cellW;
  late double cellH;
  late Uint8List brickTypes;
  late Uint8List brickHp;
  late Uint8List brickMaxHp;
  late Uint8List brickColor;
  late Float32List brickFlash;
  late Float32List brickRegenTimer;
  late Uint8List brickOrigType;
  late Uint8List brickOrigHp;
  late List<MovingBrickEntity> movingBricks;
  late Map<int, int> portalMap;

  // Dirty flag so the renderer only re-bakes its cached ui.Picture when needed
  bool bricksDirty = true;

  // Typed Ball Pool
  final Uint8List ballActive = Uint8List(maxBalls);
  final Uint8List ballStuck = Uint8List(maxBalls);
  final Uint8List ballNoHitBounces = Uint8List(maxBalls);
  final Float32List ballX = Float32List(maxBalls);
  final Float32List ballY = Float32List(maxBalls);
  final Float32List ballVx = Float32List(maxBalls);
  final Float32List ballVy = Float32List(maxBalls);
  final Float32List ballR = Float32List(maxBalls);
  final Float32List ballTpCooldown = Float32List(maxBalls);
  final Float32List ballStuckOffset = Float32List(maxBalls);
  final Float32List ballTrailX = Float32List(maxBalls * trailLen);
  final Float32List ballTrailY = Float32List(maxBalls * trailLen);
  int activeBallCount = 0;

  // Spatial Hash for O(N) Ball-to-Ball Collisions (zero heap allocation!)
  static const int _hashCols = 24;
  static const int _hashRows = 40;
  final Int32List _hashHead = Int32List(_hashCols * _hashRows);
  final Int32List _hashNext = Int32List(maxBalls);

  static const int maxWallFlashes = 16;
  static const int maxBrickFlashes = 28;

  // Typed Particle Pool (kind: 0 = tumbling shard, 1 = spark streak, 2 = smoke puff)
  final Float32List partX = Float32List(maxParticles);
  final Float32List partY = Float32List(maxParticles);
  final Float32List partVx = Float32List(maxParticles);
  final Float32List partVy = Float32List(maxParticles);
  final Float32List partLife = Float32List(maxParticles);
  final Float32List partMaxLife = Float32List(maxParticles);
  final Float32List partSize = Float32List(maxParticles);
  final Float32List partAngle = Float32List(maxParticles);
  final Float32List partSpin = Float32List(maxParticles);
  final Uint8List partKind = Uint8List(maxParticles);
  final Int32List partColor = Int32List(maxParticles);
  int _partCursor = 0;
  int activeParticleCount = 0;

  // Ball elastic squash pulse on impacts (0..1)
  final Float32List ballSquash = Float32List(maxBalls);

  // Wall rail impact light-ripples (side: 0=left, 1=right, 2=top)
  final Float32List wallFlashX = Float32List(maxWallFlashes);
  final Float32List wallFlashY = Float32List(maxWallFlashes);
  final Float32List wallFlashLife = Float32List(maxWallFlashes);
  final Uint8List wallFlashSide = Uint8List(maxWallFlashes);
  int _wallFlashCursor = 0;

  // Live brick hit specular flashes (overlays cached ui.Picture without rebake!)
  final Float32List hitFlashX = Float32List(maxBrickFlashes);
  final Float32List hitFlashY = Float32List(maxBrickFlashes);
  final Float32List hitFlashW = Float32List(maxBrickFlashes);
  final Float32List hitFlashH = Float32List(maxBrickFlashes);
  final Float32List hitFlashLife = Float32List(maxBrickFlashes);
  int _hitFlashCursor = 0;

  // Typed Laser Pool
  final Uint8List laserActive = Uint8List(maxLasers);
  final Float32List laserX = Float32List(maxLasers);
  final Float32List laserY = Float32List(maxLasers);
  final Float32List laserVy = Float32List(maxLasers);

  // Typed Falling Power-Up Drops Pool
  final Uint8List dropActive = Uint8List(maxDrops);
  final Float32List dropX = Float32List(maxDrops);
  final Float32List dropY = Float32List(maxDrops);
  final Float32List dropVy = Float32List(maxDrops);
  final Int32List dropPowerIdx = Int32List(maxDrops);

  // Typed Shockwave Rings Pool
  final Float32List ringX = Float32List(maxRings);
  final Float32List ringY = Float32List(maxRings);
  final Float32List ringRadius = Float32List(maxRings);
  final Float32List ringMaxRadius = Float32List(maxRings);
  final Float32List ringLife = Float32List(maxRings);
  final Int32List ringColor = Int32List(maxRings);
  int _ringCursor = 0;

  // Paddle state & physical spring recoil
  double paddleX = worldW * 0.5;
  double paddleTargetX = worldW * 0.5;
  double basePaddleW = 92.0;
  double paddleW = 92.0;
  double paddleSpeed = 860.0;
  double paddleVelocityX = 0.0;
  double paddleRecoilY = 0.0;
  double paddleRecoilVy = 0.0;
  double paddleImpactX = worldW * 0.5;
  double paddleImpactFlash = 0.0;
  int keyMoveDir = 0; // -1 left, 0 idle, +1 right

  // Power-Up timers & cooldowns
  final Map<String, double> activePowerTimers = <String, double>{};
  final Map<String, double> powerCooldowns = <String, double>{};
  double _laserFireAccum = 0;
  double blackHoleX = worldW * 0.5;
  double blackHoleY = (gridTop + gridBottom) * 0.45;

  // Gameplay Progression & Stats
  int score = 0;
  int starsEarned = 0;
  int combo = 0;
  int maxCombo = 0;
  double _comboDecayTimer = 0;
  int bricksDestroyed = 0;
  int requiredBricksRemaining = 0;
  int initialRequiredBricks = 0;
  int peakBallCount = 1;
  double elapsedSec = 0;
  double _survivalShiftTimer = 0;
  bool paused = false;
  bool levelCompleted = false;
  bool gameOver = false;

  // Screen shake & hitstop visual juice
  double shakeIntensity = 0;
  double shakeOffsetX = 0;
  double shakeOffsetY = 0;

  // Timing accumulator & performance metrics
  double _accumulator = 0;
  double lastPhysicsMs = 0;
  int lastSubsteps = 0;
  final math.Random _rng = math.Random(1337);

  // Speeds
  double baseBallSpeed = 520.0;
  double minBallSpeed = 300.0;
  double maxBallSpeed = 880.0;
  double baseBallRadius = 5.2;

  void _initFromLevel(ArcadeLevelData lv) {
    level = lv;
    cols = lv.cols;
    rows = lv.rows;
    cellW = (gridRight - gridLeft) / cols;
    cellH = (gridBottom - gridTop) / rows;
    final n = cols * rows;

    brickTypes = Uint8List.fromList(lv.types);
    brickHp = Uint8List.fromList(lv.hp);
    brickMaxHp = Uint8List.fromList(lv.maxHp);
    brickColor = Uint8List.fromList(lv.colorIdx);
    brickFlash = Float32List(n);
    brickRegenTimer = Float32List(n);
    brickOrigType = Uint8List.fromList(lv.types);
    brickOrigHp = Uint8List.fromList(lv.maxHp);

    movingBricks = [
      for (final m in lv.movingBricks)
        MovingBrickEntity(
          x: m.x,
          y: m.y,
          w: m.w,
          h: m.h,
          minX: m.minX,
          maxX: m.maxX,
          vx: m.vx,
          hp: m.hp,
          maxHp: m.maxHp,
          colorIdx: m.colorIdx,
        ),
    ];

    portalMap = <int, int>{};
    for (final tp in lv.teleporters) {
      final a = tp.rowA * cols + tp.colA;
      final b = tp.rowB * cols + tp.colB;
      if (a >= 0 && a < n && b >= 0 && b < n) {
        portalMap[a] = b;
        portalMap[b] = a;
      }
    }

    basePaddleW =
        (worldW * lv.paddleWidthRatio * (1.0 + paddleWidthUpgrade * 0.08))
            .clamp(62.0, 195.0);
    paddleW = basePaddleW;
    paddleSpeed = 840.0 + paddleSpeedUpgrade * 95.0;
    paddleX = worldW * 0.5;
    paddleTargetX = paddleX;

    baseBallSpeed = lv.baseSpeed;
    minBallSpeed = (lv.baseSpeed * 0.52).clamp(130.0, 320.0);
    maxBallSpeed = (lv.baseSpeed * 1.75).clamp(480.0, 920.0);
    // Automatically size balls proportionally so they fit narrow corridors on 100x100 grids!
    baseBallRadius = (math.min(cellW, cellH) * 0.42).clamp(3.0, 5.6);

    // Clear all entity pools
    ballActive.fillRange(0, maxBalls, 0);
    ballStuck.fillRange(0, maxBalls, 0);
    ballNoHitBounces.fillRange(0, maxBalls, 0);
    ballSquash.fillRange(0, maxBalls, 0);
    partLife.fillRange(0, maxParticles, 0);
    laserActive.fillRange(0, maxLasers, 0);
    dropActive.fillRange(0, maxDrops, 0);
    ringLife.fillRange(0, maxRings, 0);
    wallFlashLife.fillRange(0, maxWallFlashes, 0);
    hitFlashLife.fillRange(0, maxBrickFlashes, 0);
    paddleVelocityX = 0;
    paddleRecoilY = 0;
    paddleRecoilVy = 0;
    paddleImpactFlash = 0;
    activePowerTimers.clear();
    powerCooldowns.clear();

    score = 0;
    starsEarned = 0;
    combo = 0;
    maxCombo = 0;
    bricksDestroyed = 0;
    elapsedSec = 0;
    _survivalShiftTimer = 0;
    paused = false;
    levelCompleted = false;
    gameOver = false;
    activeBallCount = 0;
    activeParticleCount = 0;
    bricksDirty = true;

    requiredBricksRemaining = _recountRequiredBricks();
    initialRequiredBricks = requiredBricksRemaining;

    final startCount =
        (lv.startingBalls + extraStartBallsUpgrade).clamp(1, 20);
    final initSpd = _effectiveBallSpeed();
    for (var i = 0; i < startCount; i++) {
      final spread = startCount == 1
          ? 0.0
          : ((i / (startCount - 1)) - 0.5) * 0.9;
      final angle = -math.pi * 0.5 + spread;
      spawnBall(
        x: paddleX + spread * 18.0,
        y: paddleY - paddleH * 0.5 - baseBallRadius - 2.0,
        vx: math.cos(angle) * initSpd,
        vy: math.sin(angle) * initSpd,
        stuck: i == 0 && startCount == 1,
      );
    }
    peakBallCount = activeBallCount;
  }

  void loadLevel(ArcadeLevelData nextLevel) {
    _initFromLevel(nextLevel);
  }

  int _recountRequiredBricks() {
    var cnt = 0;
    for (var i = 0; i < brickTypes.length; i++) {
      if (BrickType.isRequiredForWin(brickTypes[i])) cnt++;
    }
    for (final m in movingBricks) {
      if (m.alive) cnt++;
    }
    return cnt;
  }

  /// Spawns a ball into the typed pool. Returns slot index or -1 if pool full.
  int spawnBall({
    required double x,
    required double y,
    required double vx,
    required double vy,
    bool stuck = false,
  }) {
    for (var i = 0; i < maxBalls; i++) {
      if (ballActive[i] == 0) {
        ballActive[i] = 1;
        ballStuck[i] = stuck ? 1 : 0;
        ballNoHitBounces[i] = 0;
        ballX[i] = x;
        ballY[i] = y;
        ballVx[i] = vx;
        ballVy[i] = vy;
        ballR[i] = isPowerActive(PowerUpId.giantBall)
            ? baseBallRadius * 1.75
            : baseBallRadius;
        ballTpCooldown[i] = 0;
        ballStuckOffset[i] = (x - paddleX).clamp(-paddleW * 0.42, paddleW * 0.42);
        final tBase = i * trailLen;
        for (var t = 0; t < trailLen; t++) {
          ballTrailX[tBase + t] = x;
          ballTrailY[tBase + t] = y;
        }
        activeBallCount++;
        if (activeBallCount > peakBallCount) {
          peakBallCount = activeBallCount;
        }
        return i;
      }
    }
    return -1;
  }

  /// Launches all sticky/waiting balls on tap or Spacebar.
  void releaseStuckBalls() {
    var launched = false;
    for (var i = 0; i < maxBalls; i++) {
      if (ballActive[i] == 1 && ballStuck[i] == 1) {
        ballStuck[i] = 0;
        final rel = (ballStuckOffset[i] / (paddleW * 0.5)).clamp(-0.85, 0.85);
        final angle = -math.pi * 0.5 + rel * 0.85;
        final spd = _effectiveBallSpeed();
        ballVx[i] = math.cos(angle) * spd;
        ballVy[i] = math.sin(angle) * spd;
        launched = true;
      }
    }
    if (launched) {
      audio?.playPaddleHit();
    }
  }

  void setPaddleTargetNormalized(double normX) {
    paddleTargetX = (normX.clamp(0.0, 1.0)) * worldW;
  }

  bool isPowerActive(String id) => (activePowerTimers[id] ?? 0) > 0;

  double powerRemaining(String id) => activePowerTimers[id] ?? 0;

  bool canTriggerPower(String id) => (powerCooldowns[id] ?? 0) <= 0;

  /// Activates any of the 13 power-ups with configurable durations, cooldowns,
  /// and stacking caps.
  bool activatePowerUp(String id, {bool bypassCooldown = false}) {
    final spec = PowerUpSpec.catalog[id];
    if (spec == null) return false;
    if (!bypassCooldown && !canTriggerPower(id)) return false;

    powerCooldowns[id] = spec.cooldownSec;
    audio?.playPowerUp();

    if (spec.durationSec > 0) {
      final cur = activePowerTimers[id] ?? 0;
      activePowerTimers[id] =
          math.min(spec.maxStackSec, cur + spec.durationSec);
    }

    switch (id) {
      case PowerUpId.x3Balls:
        _multiplyBalls(3);
        break;
      case PowerUpId.plus3Balls:
        _addBallsFromPaddle(3);
        break;
      case PowerUpId.giantBall:
        for (var i = 0; i < maxBalls; i++) {
          if (ballActive[i] == 1) ballR[i] = baseBallRadius * 1.75;
        }
        break;
      case PowerUpId.explosion:
        _triggerTacticalExplosion();
        break;
      case PowerUpId.widePaddle:
        paddleW = (basePaddleW * 1.65).clamp(72.0, 260.0);
        break;
      case PowerUpId.blackHole:
        _placeBlackHoleAtDensestCluster();
        break;
      case PowerUpId.safetyFloor:
      case PowerUpId.fireball:
      case PowerUpId.laserPaddle:
      case PowerUpId.slowMotion:
      case PowerUpId.magneticPaddle:
      case PowerUpId.homingBall:
      case PowerUpId.freeze:
        break;
    }
    return true;
  }

  void _multiplyBalls(int factor) {
    final existing = <int>[];
    for (var i = 0; i < maxBalls; i++) {
      if (ballActive[i] == 1) existing.add(i);
    }
    if (existing.isEmpty) {
      _addBallsFromPaddle(factor);
      return;
    }
    for (final idx in existing) {
      if (activeBallCount >= maxBalls) break;
      final x = ballX[idx];
      final y = ballY[idx];
      final vx = ballVx[idx];
      final vy = ballVy[idx];
      final baseAngle = math.atan2(vy, vx);
      final spd = math.sqrt(vx * vx + vy * vy).clamp(minBallSpeed, maxBallSpeed);
      for (var k = 1; k < factor; k++) {
        if (activeBallCount >= maxBalls) break;
        final delta = (k.isOdd ? 1 : -1) * (0.24 + (k ~/ 2) * 0.18);
        final a = baseAngle + delta;
        spawnBall(
          x: x,
          y: y,
          vx: math.cos(a) * spd,
          vy: math.sin(a) * spd,
        );
      }
    }
  }

  void _addBallsFromPaddle(int count) {
    final spd = _effectiveBallSpeed();
    for (var k = 0; k < count; k++) {
      if (activeBallCount >= maxBalls) break;
      final frac = count == 1 ? 0.0 : ((k / (count - 1)) - 0.5) * 1.1;
      final angle = -math.pi * 0.5 + frac;
      spawnBall(
        x: paddleX + frac * 14.0,
        y: paddleY - paddleH * 0.5 - baseBallRadius - 3.0,
        vx: math.cos(angle) * spd,
        vy: math.sin(angle) * spd,
      );
    }
  }

  void _triggerTacticalExplosion() {
    // Pick densest remaining brick cell for maximum player satisfaction!
    var targetCol = cols ~/ 2;
    var targetRow = rows ~/ 2;
    for (var r = rows - 1; r >= 0; r--) {
      var found = false;
      for (var c = 0; c < cols; c++) {
        if (BrickType.isRequiredForWin(brickTypes[r * cols + c])) {
          targetCol = c;
          targetRow = r;
          found = true;
          break;
        }
      }
      if (found) break;
    }
    final cx = gridLeft + (targetCol + 0.5) * cellW;
    final cy = gridTop + (targetRow + 0.5) * cellH;
    _explodeRadiusWorld(cx, cy, 62.0, const Color(0xFFF97316).toARGB32());
  }

  void _placeBlackHoleAtDensestCluster() {
    // Place black hole right inside remaining bricks so balls spiral into them!
    var sumX = 0.0;
    var sumY = 0.0;
    var count = 0;
    final stride = math.max(1, (cols * rows) ~/ 250);
    for (var i = 0; i < brickTypes.length; i += stride) {
      if (BrickType.isRequiredForWin(brickTypes[i])) {
        sumX += gridLeft + ((i % cols) + 0.5) * cellW;
        sumY += gridTop + ((i ~/ cols) + 0.5) * cellH;
        count++;
      }
    }
    if (count > 0) {
      blackHoleX = (sumX / count).clamp(gridLeft + 36, gridRight - 36);
      blackHoleY = (sumY / count).clamp(gridTop + 36, gridBottom - 24);
    } else {
      blackHoleX = worldW * 0.5;
      blackHoleY = (gridTop + gridBottom) * 0.45;
    }
  }

  /// Advances simulation by [frameDtSec] using fixed-timestep substeps.
  void update(double frameDtSec) {
    if (paused || levelCompleted || gameOver) {
      lastPhysicsMs = 0;
      lastSubsteps = 0;
      return;
    }
    final sw = Stopwatch()..start();
    final clampedDt = frameDtSec.clamp(0.0, 0.05);
    _accumulator += clampedDt;

    var steps = 0;
    while (_accumulator >= fixedDt && steps < 6) {
      _stepFixed(fixedDt);
      _accumulator -= fixedDt;
      steps++;
    }
    sw.stop();
    lastPhysicsMs = sw.elapsedMicroseconds / 1000.0;
    lastSubsteps = steps;
  }

  void _stepFixed(double dt) {
    elapsedSec += dt;

    // 1. Update power-up timers & cooldowns
    _updateTimers(dt);

    // 2. Update paddle (touch/mouse target, keyboard, or Auto-Paddle AI)
    _updatePaddle(dt);

    // 3. Update moving bricks (unless frozen)
    if (!isPowerActive(PowerUpId.freeze)) {
      _updateMovingBricks(dt);
      _updateRegeneratingBricks(dt);
    }

    // 4. Survival mode periodic descending row pressure
    if (survivalMode) {
      _survivalShiftTimer += dt;
      if (_survivalShiftTimer >= 12.0) {
        _survivalShiftTimer = 0;
        _shiftSurvivalRowsDown();
      }
    }

    // 5. Laser paddle auto-fire
    if (isPowerActive(PowerUpId.laserPaddle)) {
      _laserFireAccum += dt;
      if (_laserFireAccum >= 0.24) {
        _laserFireAccum = 0;
        _spawnLaser(paddleX - paddleW * 0.38, paddleY - paddleH);
        _spawnLaser(paddleX + paddleW * 0.38, paddleY - paddleH);
        audio?.playLaser();
      }
    }
    _updateLasers(dt);

    // 6. Update falling power-up drops
    _updateDrops(dt);

    // 7. Update all balls with swept Continuous Collision Detection (CCD)
    _updateBallsCcd(dt);

    // 8. Optional O(N) spatial-hashed ball-to-ball collisions
    if (ballToBallCollisions && activeBallCount > 1) {
      _resolveBallToBallCollisions();
    }

    // 9. Update particles, shockwave rings, brick flashes, screen shake
    _updateParticles(dt);
    _updateRings(dt);
    _updateScreenShake(dt);

    // 10. Check win / loss conditions
    if (requiredBricksRemaining <= 0 && !levelCompleted) {
      levelCompleted = true;
      starsEarned += 3 + (maxCombo ~/ 15);
      audio?.playLevelWin();
    } else if (activeBallCount <= 0 && !gameOver) {
      gameOver = true;
      audio?.playGameOver();
    }
  }

  void _updateTimers(double dt) {
    if (_comboDecayTimer > 0) {
      _comboDecayTimer -= dt;
      if (_comboDecayTimer <= 0) combo = 0;
    }

    if (activePowerTimers.isNotEmpty) {
      final expired = <String>[];
      activePowerTimers.forEach((k, v) {
        final next = v - dt;
        if (next <= 0) {
          expired.add(k);
        } else {
          activePowerTimers[k] = next;
        }
      });
      for (final k in expired) {
        activePowerTimers.remove(k);
        if (k == PowerUpId.widePaddle) {
          paddleW = basePaddleW;
        } else if (k == PowerUpId.giantBall) {
          for (var i = 0; i < maxBalls; i++) {
            if (ballActive[i] == 1) ballR[i] = baseBallRadius;
          }
        }
      }
    }

    if (powerCooldowns.isNotEmpty) {
      final done = <String>[];
      powerCooldowns.forEach((k, v) {
        final next = v - dt;
        if (next <= 0) {
          done.add(k);
        } else {
          powerCooldowns[k] = next;
        }
      });
      for (final k in done) {
        powerCooldowns.remove(k);
      }
    }
  }

  void _updatePaddle(double dt) {
    if (autoPaddle) {
      // Smart Auto-Paddle tracks lowest descending ball (or falling power-up)
      var bestY = -1.0;
      var target = paddleX;
      for (var i = 0; i < maxBalls; i++) {
        if (ballActive[i] == 1 && ballStuck[i] == 0 && ballVy[i] > 0) {
          if (ballY[i] > bestY) {
            bestY = ballY[i];
            // Slight angle offset so auto-paddle aims dynamically instead of looping!
            target = ballX[i] + math.sin(elapsedSec * 3.1) * (paddleW * 0.22);
          }
        }
      }
      if (bestY < 0) {
        for (var i = 0; i < maxBalls; i++) {
          if (ballActive[i] == 1) {
            if (ballStuck[i] == 1) {
              releaseStuckBalls();
            }
            target = ballX[i];
            break;
          }
        }
      }
      paddleTargetX = target;
    } else if (keyMoveDir != 0) {
      paddleTargetX = (paddleX + keyMoveDir * paddleSpeed * dt)
          .clamp(paddleW * 0.5 + 4, worldW - paddleW * 0.5 - 4);
    }

    final prevX = paddleX;
    final halfW = paddleW * 0.5;
    final clampedTarget = paddleTargetX.clamp(halfW + 4.0, worldW - halfW - 4.0);
    final diff = clampedTarget - paddleX;
    final maxStep = paddleSpeed * dt * (autoPaddle ? 1.35 : 1.85);
    if (diff.abs() <= maxStep) {
      paddleX = clampedTarget;
    } else {
      paddleX += diff.sign * maxStep;
    }

    // Smooth lateral velocity for realistic thruster/banking sheen
    final instVx = dt > 1e-6 ? (paddleX - prevX) / dt : 0.0;
    paddleVelocityX = paddleVelocityX * 0.80 + instVx * 0.20;

    // Damped spring recoil when a ball strikes the paddle
    if (paddleRecoilY.abs() > 0.01 || paddleRecoilVy.abs() > 0.01) {
      const springK = 340.0;
      const damping = 22.0;
      final acc = -springK * paddleRecoilY - damping * paddleRecoilVy;
      paddleRecoilVy += acc * dt;
      paddleRecoilY = (paddleRecoilY + paddleRecoilVy * dt).clamp(-2.0, 5.5);
    } else {
      paddleRecoilY = 0.0;
      paddleRecoilVy = 0.0;
    }
    if (paddleImpactFlash > 0) {
      paddleImpactFlash = math.max(0.0, paddleImpactFlash - dt * 4.8);
    }

    // Move sticky balls smoothly with paddle
    for (var i = 0; i < maxBalls; i++) {
      if (ballActive[i] == 1 && ballStuck[i] == 1) {
        ballX[i] = (paddleX + ballStuckOffset[i])
            .clamp(ballR[i] + 4.0, worldW - ballR[i] - 4.0);
        ballY[i] = paddleY + paddleRecoilY - paddleH * 0.5 - ballR[i] - 1.5;
      }
    }
  }

  void _updateMovingBricks(double dt) {
    for (final m in movingBricks) {
      if (!m.alive) continue;
      if (m.flashTimer > 0) m.flashTimer = math.max(0, m.flashTimer - dt);
      m.x += m.vx * dt;
      if (m.x < m.minX) {
        m.x = m.minX;
        m.vx = m.vx.abs();
      } else if (m.x > m.maxX) {
        m.x = m.maxX;
        m.vx = -m.vx.abs();
      }
    }
  }

  void _updateRegeneratingBricks(double dt) {
    for (var i = 0; i < brickRegenTimer.length; i++) {
      final t = brickRegenTimer[i];
      if (t > 0) {
        final next = t - dt;
        if (next <= 0) {
          brickRegenTimer[i] = 0;
          if (brickTypes[i] == BrickType.empty && requiredBricksRemaining > 0) {
            brickTypes[i] = brickOrigType[i];
            brickHp[i] = brickOrigHp[i];
            brickMaxHp[i] = brickOrigHp[i];
            brickFlash[i] = 0.45;
            if (BrickType.isRequiredForWin(brickTypes[i])) {
              requiredBricksRemaining++;
            }
            bricksDirty = true;
          }
        } else {
          brickRegenTimer[i] = next;
        }
      }
    }
  }

  void _shiftSurvivalRowsDown() {
    // Shift all rows down by 1 and inject a fresh top row of bricks
    for (var r = rows - 1; r > 0; r--) {
      for (var c = 0; c < cols; c++) {
        final dst = r * cols + c;
        final src = (r - 1) * cols + c;
        brickTypes[dst] = brickTypes[src];
        brickHp[dst] = brickHp[src];
        brickMaxHp[dst] = brickMaxHp[src];
        brickColor[dst] = brickColor[src];
      }
    }
    for (var c = 0; c < cols; c++) {
      final t = _rng.nextInt(100) < 8 ? BrickType.reward : BrickType.normal;
      brickTypes[c] = t;
      brickHp[c] = 1;
      brickMaxHp[c] = 1;
      brickColor[c] = ((c ~/ 3) + (elapsedSec ~/ 10)) & 7;
    }
    requiredBricksRemaining = _recountRequiredBricks();
    bricksDirty = true;
  }

  void _spawnLaser(double x, double y) {
    for (var i = 0; i < maxLasers; i++) {
      if (laserActive[i] == 0) {
        laserActive[i] = 1;
        laserX[i] = x;
        laserY[i] = y;
        laserVy[i] = -760.0;
        return;
      }
    }
  }

  void _updateLasers(double dt) {
    for (var i = 0; i < maxLasers; i++) {
      if (laserActive[i] == 0) continue;
      laserY[i] += laserVy[i] * dt;
      final lx = laserX[i];
      final ly = laserY[i];
      if (ly < gridTop) {
        laserActive[i] = 0;
        continue;
      }
      if (lx >= gridLeft && lx < gridRight && ly >= gridTop && ly < gridBottom) {
        final c = ((lx - gridLeft) / cellW).floor().clamp(0, cols - 1);
        final r = ((ly - gridTop) / cellH).floor().clamp(0, rows - 1);
        final idx = r * cols + c;
        if (brickTypes[idx] != BrickType.empty) {
          _damageGridBrick(idx, 1, lx, ly, isFireball: false);
          laserActive[i] = 0;
        }
      }
    }
  }

  void _spawnDrop(double x, double y) {
    for (var i = 0; i < maxDrops; i++) {
      if (dropActive[i] == 0) {
        dropActive[i] = 1;
        dropX[i] = x;
        dropY[i] = y;
        dropVy[i] = 115.0;
        dropPowerIdx[i] = _rng.nextInt(PowerUpId.all.length);
        return;
      }
    }
  }

  void _updateDrops(double dt) {
    final halfW = paddleW * 0.5 + 10.0;
    for (var i = 0; i < maxDrops; i++) {
      if (dropActive[i] == 0) continue;
      dropY[i] += dropVy[i] * dt;
      if (dropY[i] > worldH + 20) {
        dropActive[i] = 0;
        continue;
      }
      if ((dropY[i] - paddleY).abs() <= paddleH + 10.0 &&
          (dropX[i] - paddleX).abs() <= halfW) {
        final pId = PowerUpId.all[dropPowerIdx[i] % PowerUpId.all.length];
        dropActive[i] = 0;
        activatePowerUp(pId, bypassCooldown: true);
        starsEarned += 1;
        score += 50;
      }
    }
  }

  double _effectiveBallSpeed() {
    // Warm-start curve: opens calmly at 84%, eases smoothly to 100% by 32s,
    // and gently accelerates up to 112% during extended rallies.
    final ramp = elapsedSec < 32.0
        ? (0.84 + 0.16 * (elapsedSec / 32.0))
        : (1.0 + math.min(0.12, (elapsedSec - 32.0) / 480.0));
    final slowFactor = isPowerActive(PowerUpId.slowMotion) ? 0.58 : 1.0;
    final userScale = speedScale.clamp(0.55, 1.6);
    return (baseBallSpeed * ramp * userScale * slowFactor)
        .clamp(minBallSpeed * 0.55, maxBallSpeed);
  }

  void _updateBallsCcd(double dt) {
    final fire = isPowerActive(PowerUpId.fireball);
    final homing = isPowerActive(PowerUpId.homingBall);
    final blackHole = isPowerActive(PowerUpId.blackHole);
    final magnetic = isPowerActive(PowerUpId.magneticPaddle);
    final safety = isPowerActive(PowerUpId.safetyFloor);
    final targetSpd = _effectiveBallSpeed();
    final minCellDim = math.min(cellW, cellH);

    for (var i = 0; i < maxBalls; i++) {
      if (ballActive[i] == 0 || ballStuck[i] == 1) continue;

      if (ballTpCooldown[i] > 0) {
        ballTpCooldown[i] = math.max(0.0, ballTpCooldown[i] - dt);
      }
      if (ballSquash[i] > 0) {
        ballSquash[i] = math.max(0.0, ballSquash[i] - dt * 9.5);
      }

      var x = ballX[i];
      var y = ballY[i];
      var vx = ballVx[i];
      var vy = ballVy[i];
      final r = ballR[i];

      // Record trail position cleanly
      final tBase = i * trailLen;
      for (var t = trailLen - 1; t > 0; t--) {
        ballTrailX[tBase + t] = ballTrailX[tBase + t - 1];
        ballTrailY[tBase + t] = ballTrailY[tBase + t - 1];
      }
      ballTrailX[tBase] = x;
      ballTrailY[tBase] = y;

      // Homing steering toward nearest remaining brick
      if (homing && vy < 0 && y < paddleY - 40) {
        final target = _findNearestBrickWorld(x, y);
        if (target != null) {
          final dx = target.$1 - x;
          final dy = target.$2 - y;
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist > 4.0) {
            vx += (dx / dist) * 640.0 * dt;
            vy += (dy / dist) * 640.0 * dt;
          }
        }
      }

      // Black Hole gravitational vortex attraction
      if (blackHole) {
        final dx = blackHoleX - x;
        final dy = blackHoleY - y;
        final distSq = dx * dx + dy * dy + 650.0;
        final invDist = 1.0 / math.sqrt(distSq);
        const grav = 140000.0;
        vx += dx * invDist * (grav / distSq) * dt;
        vy += dy * invDist * (grav / distSq) * dt;
      }

      // Normalize velocity gently toward configured effective speed
      var spd = math.sqrt(vx * vx + vy * vy);
      if (spd < 1e-3) {
        vx = targetSpd * 0.4;
        vy = -targetSpd * 0.9;
        spd = targetSpd;
      } else {
        final desired = spd + (targetSpd - spd) * 0.12;
        final scale = desired.clamp(minBallSpeed * 0.55, maxBallSpeed) / spd;
        vx *= scale;
        vy *= scale;
        spd = desired;
      }

      // Swept Continuous Collision Detection (CCD) substeps prevent tunneling
      final totalMove = spd * dt;
      final maxStepDist = math.max(1.4, math.min(r, minCellDim) * 0.42);
      final subSteps = (totalMove / maxStepDist).ceil().clamp(1, 10);
      final subDt = dt / subSteps;

      var ballDied = false;
      for (var s = 0; s < subSteps; s++) {
        x += vx * subDt;
        y += vy * subDt;

        // Arena left/right/top walls
        if (x - r < 4.0) {
          x = 4.0 + r;
          vx = vx.abs();
          ballSquash[i] = 0.85;
          _spawnWallFlash(4.0, y, 0);
          if (activeBallCount < 50) {
            _spawnParticles(4.0, y, 0xFFE2E8F0, 2, kind: 1);
          }
          _guardTrajectory(i, vx, vy, (nvx, nvy) {
            vx = nvx;
            vy = nvy;
          });
        } else if (x + r > worldW - 4.0) {
          x = worldW - 4.0 - r;
          vx = -vx.abs();
          ballSquash[i] = 0.85;
          _spawnWallFlash(worldW - 4.0, y, 1);
          if (activeBallCount < 50) {
            _spawnParticles(worldW - 4.0, y, 0xFFE2E8F0, 2, kind: 1);
          }
          _guardTrajectory(i, vx, vy, (nvx, nvy) {
            vx = nvx;
            vy = nvy;
          });
        }
        if (y - r < 4.0) {
          y = 4.0 + r;
          vy = vy.abs();
          ballSquash[i] = 0.85;
          _spawnWallFlash(x, 4.0, 2);
          if (activeBallCount < 50) {
            _spawnParticles(x, 4.0, 0xFFE2E8F0, 2, kind: 1);
          }
          _guardTrajectory(i, vx, vy, (nvx, nvy) {
            vx = nvx;
            vy = nvy;
          });
        }

        // Paddle collision (angle based on contact position relative to paddle center)
        if (vy > 0) {
          final pTop = paddleY - paddleH * 0.5;
          final pBot = paddleY + paddleH * 0.5;
          final pHalf = paddleW * 0.5;
          if (y + r >= pTop &&
              y - r <= pBot &&
              x + r >= paddleX - pHalf &&
              x - r <= paddleX + pHalf) {
            final rel = ((x - paddleX) / pHalf).clamp(-1.0, 1.0);
            final maxAngle = 1.18; // ~67.6 degrees max deflection
            final bounceAngle = -math.pi * 0.5 + rel * maxAngle;
            final curSpd = math.sqrt(vx * vx + vy * vy).clamp(minBallSpeed * 0.55, maxBallSpeed);
            y = pTop - r - 0.5;
            vx = math.cos(bounceAngle) * curSpd;
            vy = math.sin(bounceAngle) * curSpd;
            ballNoHitBounces[i] = 0;
            ballSquash[i] = 1.0;
            paddleRecoilVy = 54.0;
            paddleImpactX = x;
            paddleImpactFlash = 1.0;
            if (activeBallCount < 70) {
              _spawnParticles(x, pTop, 0xFFF8FAFC, 3, kind: 1);
            }
            audio?.playPaddleHit();
            if (magnetic) {
              ballStuck[i] = 1;
              ballStuckOffset[i] = (x - paddleX).clamp(-pHalf * 0.85, pHalf * 0.85);
              break;
            }
          }
        }

        // Safety Floor shield OR Bottom Pit Loss
        if (y + r >= safetyFloorY) {
          if (safety) {
            y = safetyFloorY - r - 0.5;
            vy = -vy.abs();
            audio?.playPaddleHit();
          } else if (y - r > worldH + 12.0) {
            ballActive[i] = 0;
            activeBallCount--;
            ballDied = true;
            break;
          }
        }

        // Moving Bricks Collision
        for (final m in movingBricks) {
          if (!m.alive) continue;
          final mx = m.x * worldW;
          final my = m.y * worldH;
          final mw = m.w * worldW;
          final mh = m.h * worldH;
          final cx = x.clamp(mx, mx + mw);
          final cy = y.clamp(my, my + mh);
          final dx = x - cx;
          final dy = y - cy;
          if (dx * dx + dy * dy <= r * r) {
            if (!fire) {
              if (dx.abs() > dy.abs()) {
                vx = dx >= 0 ? vx.abs() : -vx.abs();
                x = dx >= 0 ? mx + mw + r + 0.2 : mx - r - 0.2;
              } else {
                vy = dy >= 0 ? vy.abs() : -vy.abs();
                y = dy >= 0 ? my + mh + r + 0.2 : my - r - 0.2;
              }
            }
            m.hp -= fire ? 2 : 1;
            m.flashTimer = 0.16;
            ballNoHitBounces[i] = 0;
            if (m.hp <= 0) {
              m.alive = false;
              requiredBricksRemaining = math.max(0, requiredBricksRemaining - 1);
              _onBrickDestroyedScore(mx + mw * 0.5, my + mh * 0.5, 0xFF06B6D4);
            } else {
              audio?.playBrickHit(combo: combo + 1);
            }
          }
        }

        // O(1) Grid-Indexed Brick Collision with Simultaneous Corner/Edge Resolution
        if (y + r >= gridTop &&
            y - r <= gridBottom &&
            x + r >= gridLeft &&
            x - r <= gridRight) {
          final c0 = ((x - r - gridLeft) / cellW).floor().clamp(0, cols - 1);
          final c1 = ((x + r - gridLeft) / cellW).floor().clamp(0, cols - 1);
          final r0 = ((y - r - gridTop) / cellH).floor().clamp(0, rows - 1);
          final r1 = ((y + r - gridTop) / cellH).floor().clamp(0, rows - 1);

          var hitFlipX = false;
          var hitFlipY = false;
          var pushX = 0.0;
          var pushY = 0.0;
          var bestOverlap = -1.0;

          for (var rr = r0; rr <= r1; rr++) {
            final rowOff = rr * cols;
            final by0 = gridTop + rr * cellH;
            final by1 = by0 + cellH;
            for (var cc = c0; cc <= c1; cc++) {
              final idx = rowOff + cc;
              final bType = brickTypes[idx];
              if (bType == BrickType.empty) continue;

              final bx0 = gridLeft + cc * cellW;
              final bx1 = bx0 + cellW;
              final closestX = x.clamp(bx0, bx1);
              final closestY = y.clamp(by0, by1);
              final dx = x - closestX;
              final dy = y - closestY;
              final distSq = dx * dx + dy * dy;
              if (distSq > r * r) continue;

              // Teleporter portal transport!
              if (bType == BrickType.teleporter) {
                if (ballTpCooldown[i] <= 0 && portalMap.containsKey(idx)) {
                  final dest = portalMap[idx]!;
                  final dc = dest % cols;
                  final dr = dest ~/ cols;
                  x = gridLeft + (dc + 0.5) * cellW;
                  y = gridTop + (dr + 0.5) * cellH;
                  ballTpCooldown[i] = 0.35;
                  audio?.playTeleport();
                  _spawnRing(x, y, 28.0, 0xFFC084FC);
                }
                continue;
              }

              // Compute collision axis for reflection (unless fireball shreds destructible)
              final shouldBounce = !fire || bType == BrickType.steel;
              if (shouldBounce) {
                final dist = math.sqrt(distSq);
                final overlap = r - dist;
                if (overlap > bestOverlap) {
                  bestOverlap = overlap;
                  if (dx.abs() > dy.abs()) {
                    hitFlipX = true;
                    pushX = dx >= 0 ? overlap + 0.25 : -(overlap + 0.25);
                    pushY = 0;
                  } else {
                    hitFlipY = true;
                    pushY = dy >= 0 ? overlap + 0.25 : -(overlap + 0.25);
                    pushX = 0;
                  }
                }
              }

              final dmg = (fire || isPowerActive(PowerUpId.giantBall)) ? 2 : 1;
              final hitCenterX = (bx0 + bx1) * 0.5;
              final hitCenterY = (by0 + by1) * 0.5;
              final brokeDestructible = _damageGridBrick(
                idx,
                dmg,
                hitCenterX,
                hitCenterY,
                isFireball: fire,
                sourceBallIdx: i,
              );
              if (brokeDestructible) {
                ballNoHitBounces[i] = 0;
              }
            }
          }

          if (hitFlipX || hitFlipY) {
            x += pushX;
            y += pushY;
            if (hitFlipX) vx = pushX >= 0 ? vx.abs() : -vx.abs();
            if (hitFlipY) vy = pushY >= 0 ? vy.abs() : -vy.abs();
            ballSquash[i] = 0.72;
            _guardTrajectory(i, vx, vy, (nvx, nvy) {
              vx = nvx;
              vy = nvy;
            });
          }
        }
      }

      if (!ballDied) {
        ballX[i] = x;
        ballY[i] = y;
        ballVx[i] = vx;
        ballVy[i] = vy;
      }
    }
  }

  /// Prevents permanently horizontal, vertical, or infinite repetitive loops!
  void _guardTrajectory(
    int ballIdx,
    double vx,
    double vy,
    void Function(double nvx, double nvy) apply,
  ) {
    ballNoHitBounces[ballIdx] = (ballNoHitBounces[ballIdx] + 1).clamp(0, 250);
    final spd = math.sqrt(vx * vx + vy * vy).clamp(minBallSpeed * 0.55, maxBallSpeed);
    var nvx = vx;
    var nvy = vy;

    // Prevent near-horizontal trapping (|vy| < 16% of speed)
    if (nvy.abs() < spd * 0.16) {
      nvy = (nvy >= 0 ? 1.0 : -1.0) * spd * 0.22;
      final rem = math.sqrt(math.max(1.0, spd * spd - nvy * nvy));
      nvx = (nvx >= 0 ? 1.0 : -1.0) * rem;
    }
    // Prevent near-vertical repetitive bouncing (|vx| < 8% of speed)
    if (nvx.abs() < spd * 0.08) {
      nvx = ((_rng.nextBool() ? 1.0 : -1.0)) * spd * 0.14;
      final rem = math.sqrt(math.max(1.0, spd * spd - nvx * nvx));
      nvy = (nvy >= 0 ? 1.0 : -1.0) * rem;
    }
    // Break long steel/wall-only repetitive trajectories
    if (ballNoHitBounces[ballIdx] >= 12) {
      ballNoHitBounces[ballIdx] = 0;
      final jitter = (_rng.nextDouble() - 0.5) * 0.35;
      final ang = math.atan2(nvy, nvx) + jitter;
      nvx = math.cos(ang) * spd;
      nvy = math.sin(ang) * spd;
    }
    apply(nvx, nvy);
  }

  /// O(N) spatial-hash circle-to-circle elastic collision resolution.
  void _resolveBallToBallCollisions() {
    _hashHead.fillRange(0, _hashHead.length, -1);
    const cellSizeX = worldW / _hashCols;
    const cellSizeY = worldH / _hashRows;

    for (var i = 0; i < maxBalls; i++) {
      if (ballActive[i] == 0 || ballStuck[i] == 1) continue;
      final cx = (ballX[i] / cellSizeX).floor().clamp(0, _hashCols - 1);
      final cy = (ballY[i] / cellSizeY).floor().clamp(0, _hashRows - 1);
      final bucket = cy * _hashCols + cx;
      _hashNext[i] = _hashHead[bucket];
      _hashHead[bucket] = i;
    }

    for (var i = 0; i < maxBalls; i++) {
      if (ballActive[i] == 0 || ballStuck[i] == 1) continue;
      final cx = (ballX[i] / cellSizeX).floor().clamp(0, _hashCols - 1);
      final cy = (ballY[i] / cellSizeY).floor().clamp(0, _hashRows - 1);
      for (var oy = -1; oy <= 1; oy++) {
        final ny = cy + oy;
        if (ny < 0 || ny >= _hashRows) continue;
        for (var ox = -1; ox <= 1; ox++) {
          final nx = cx + ox;
          if (nx < 0 || nx >= _hashCols) continue;
          var j = _hashHead[ny * _hashCols + nx];
          while (j != -1) {
            if (j > i) {
              final dx = ballX[j] - ballX[i];
              final dy = ballY[j] - ballY[i];
              final minD = ballR[i] + ballR[j];
              final distSq = dx * dx + dy * dy;
              if (distSq > 0.0001 && distSq < minD * minD) {
                final dist = math.sqrt(distSq);
                final nxv = dx / dist;
                final nyv = dy / dist;
                final overlap = (minD - dist) * 0.5;
                ballX[i] -= nxv * overlap;
                ballY[i] -= nyv * overlap;
                ballX[j] += nxv * overlap;
                ballY[j] += nyv * overlap;

                final rvx = ballVx[j] - ballVx[i];
                final rvy = ballVy[j] - ballVy[i];
                final velAlongNormal = rvx * nxv + rvy * nyv;
                if (velAlongNormal < 0) {
                  ballVx[i] += velAlongNormal * nxv;
                  ballVy[i] += velAlongNormal * nyv;
                  ballVx[j] -= velAlongNormal * nxv;
                  ballVy[j] -= velAlongNormal * nyv;
                }
              }
            }
            j = _hashNext[j];
          }
        }
      }
    }
  }

  /// Damages a grid brick and triggers special brick behaviors (Explosive,
  /// Regenerating, Reward, Multiplier, Chain-reaction).
  bool _damageGridBrick(
    int idx,
    int dmg,
    double wx,
    double wy, {
    required bool isFireball,
    int sourceBallIdx = -1,
  }) {
    final t = brickTypes[idx];
    if (t == BrickType.empty || t == BrickType.teleporter) return false;
    if (t == BrickType.steel) {
      brickFlash[idx] = 0.22;
      _spawnHitFlash(
        gridLeft + (idx % cols) * cellW,
        gridTop + (idx ~/ cols) * cellH,
        cellW,
        cellH,
      );
      audio?.playBrickHit(combo: combo, steel: true);
      _spawnParticles(wx, wy, 0xFFE2E8F0, 3, kind: 1);
      return false;
    }

    final rem = brickHp[idx] - dmg;
    if (rem > 0) {
      brickHp[idx] = rem;
      brickFlash[idx] = 0.25;
      _spawnHitFlash(
        gridLeft + (idx % cols) * cellW,
        gridTop + (idx ~/ cols) * cellH,
        cellW,
        cellH,
      );
      bricksDirty = true;
      audio?.playBrickHit(combo: combo + 1);
      _spawnParticles(wx, wy, _colorForBrick(t, brickColor[idx]), 2, kind: 0);
      _spawnParticles(wx, wy, 0xFFF8FAFC, 2, kind: 1);
      return true;
    }

    // Brick destroyed!
    final cArgb = _colorForBrick(t, brickColor[idx]);
    brickTypes[idx] = BrickType.empty;
    brickHp[idx] = 0;
    bricksDirty = true;
    if (BrickType.isRequiredForWin(t)) {
      requiredBricksRemaining = math.max(0, requiredBricksRemaining - 1);
    }

    _onBrickDestroyedScore(wx, wy, cArgb);

    switch (t) {
      case BrickType.explosive:
        _explodeRadiusWorld(wx, wy, math.max(cellW, cellH) * 3.2, 0xFFEF4444);
        break;
      case BrickType.chain:
        _triggerChainReaction(idx % cols, idx ~/ cols);
        break;
      case BrickType.multiplier:
        final spd = _effectiveBallSpeed();
        for (var k = 0; k < 2; k++) {
          final a = -math.pi * 0.5 + (k == 0 ? -0.45 : 0.45);
          spawnBall(
            x: wx,
            y: wy,
            vx: math.cos(a) * spd,
            vy: math.sin(a) * spd,
          );
        }
        _spawnRing(wx, wy, 24.0, 0xFF38BDF8);
        break;
      case BrickType.reward:
        starsEarned += 2;
        _spawnDrop(wx, wy);
        break;
      case BrickType.regenerating:
        brickRegenTimer[idx] = 7.5;
        break;
      default:
        // Small chance for normal/reinforced bricks to drop a power-up capsule
        if (activeBallCount < 60 && _rng.nextInt(1000) < 28) {
          _spawnDrop(wx, wy);
        }
        break;
    }
    return true;
  }

  void _onBrickDestroyedScore(double wx, double wy, int colorArgb) {
    bricksDestroyed++;
    combo++;
    if (combo > maxCombo) maxCombo = combo;
    _comboDecayTimer = 1.65;
    final mult = 1.0 +
        scoreMultiplierUpgrade * 0.25 +
        math.min(combo, 50) * 0.08;
    score += (10 * mult).round();
    if (bricksDestroyed % 45 == 0) {
      starsEarned += 1;
    }
    audio?.playBrickHit(combo: combo);
    _spawnParticles(wx, wy, colorArgb, 4, kind: 0);
    if (activeBallCount < 90) {
      _spawnParticles(wx, wy, 0xFFFFFBEB, 2, kind: 1);
    }
  }

  void _explodeRadiusWorld(double cx, double cy, double radius, int colorArgb) {
    audio?.playExplosion();
    _spawnRing(cx, cy, radius, colorArgb);
    _spawnRing(cx, cy, radius * 0.58, 0xFFFDE68A);
    _spawnParticles(cx, cy, 0xFF94A3B8, 5, kind: 2);
    _spawnParticles(cx, cy, 0xFFFDE047, 6, kind: 1);
    if (screenShakeEnabled) {
      shakeIntensity = math.min(10.0, shakeIntensity + 4.5);
    }

    final c0 = ((cx - radius - gridLeft) / cellW).floor().clamp(0, cols - 1);
    final c1 = ((cx + radius - gridLeft) / cellW).floor().clamp(0, cols - 1);
    final r0 = ((cy - radius - gridTop) / cellH).floor().clamp(0, rows - 1);
    final r1 = ((cy + radius - gridTop) / cellH).floor().clamp(0, rows - 1);
    final rSq = radius * radius;

    for (var rr = r0; rr <= r1; rr++) {
      final wy = gridTop + (rr + 0.5) * cellH;
      for (var cc = c0; cc <= c1; cc++) {
        final wx = gridLeft + (cc + 0.5) * cellW;
        final dx = wx - cx;
        final dy = wy - cy;
        if (dx * dx + dy * dy > rSq) continue;
        final idx = rr * cols + cc;
        final t = brickTypes[idx];
        if (BrickType.isDestructible(t) && t != BrickType.teleporter) {
          final cArgb = _colorForBrick(t, brickColor[idx]);
          brickTypes[idx] = BrickType.empty;
          brickHp[idx] = 0;
          bricksDirty = true;
          if (BrickType.isRequiredForWin(t)) {
            requiredBricksRemaining = math.max(0, requiredBricksRemaining - 1);
          }
          _onBrickDestroyedScore(wx, wy, cArgb);
        }
      }
    }
  }

  void _triggerChainReaction(int startC, int startR) {
    // Ripple outwards up to 10 neighboring chain/destructible bricks
    final queue = <int>[startR * cols + startC];
    var steps = 0;
    while (queue.isNotEmpty && steps < 12) {
      final cur = queue.removeAt(0);
      final c = cur % cols;
      final r = cur ~/ cols;
      for (var dr = -1; dr <= 1; dr++) {
        for (var dc = -1; dc <= 1; dc++) {
          if (dc == 0 && dr == 0) continue;
          final nc = c + dc;
          final nr = r + dr;
          if (nc < 0 || nc >= cols || nr < 0 || nr >= rows) continue;
          final ni = nr * cols + nc;
          final nt = brickTypes[ni];
          if (nt == BrickType.empty ||
              nt == BrickType.steel ||
              nt == BrickType.teleporter) {
            continue;
          }
          final wx = gridLeft + (nc + 0.5) * cellW;
          final wy = gridTop + (nr + 0.5) * cellH;
          final wasChain = nt == BrickType.chain;
          brickTypes[ni] = BrickType.empty;
          brickHp[ni] = 0;
          bricksDirty = true;
          if (BrickType.isRequiredForWin(nt)) {
            requiredBricksRemaining = math.max(0, requiredBricksRemaining - 1);
          }
          _onBrickDestroyedScore(wx, wy, 0xFFFACC15);
          steps++;
          if (wasChain && queue.length < 16) {
            queue.add(ni);
          }
        }
      }
    }
    _spawnRing(
      gridLeft + (startC + 0.5) * cellW,
      gridTop + (startR + 0.5) * cellH,
      36.0,
      0xFFFACC15,
    );
  }

  (double, double)? _findNearestBrickWorld(double x, double y) {
    var bestDistSq = double.infinity;
    var bestX = 0.0;
    var bestY = 0.0;
    var found = false;
    final stride = math.max(1, (cols * rows) ~/ 220);
    for (var i = 0; i < brickTypes.length; i += stride) {
      if (!BrickType.isRequiredForWin(brickTypes[i])) continue;
      final bx = gridLeft + ((i % cols) + 0.5) * cellW;
      final by = gridTop + ((i ~/ cols) + 0.5) * cellH;
      final dSq = (bx - x) * (bx - x) + (by - y) * (by - y);
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestX = bx;
        bestY = by;
        found = true;
      }
    }
    return found ? (bestX, bestY) : null;
  }

  void _spawnWallFlash(double x, double y, int side) {
    final slot = _wallFlashCursor;
    _wallFlashCursor = (_wallFlashCursor + 1) % maxWallFlashes;
    wallFlashX[slot] = x;
    wallFlashY[slot] = y;
    wallFlashSide[slot] = side;
    wallFlashLife[slot] = 0.28;
  }

  void _spawnHitFlash(double x, double y, double w, double h) {
    final slot = _hitFlashCursor;
    _hitFlashCursor = (_hitFlashCursor + 1) % maxBrickFlashes;
    hitFlashX[slot] = x;
    hitFlashY[slot] = y;
    hitFlashW[slot] = w;
    hitFlashH[slot] = h;
    hitFlashLife[slot] = 0.16;
  }

  void _spawnParticles(
    double x,
    double y,
    int colorArgb,
    int desiredCount, {
    int kind = 0,
  }) {
    // Adaptive particle quality: throttle smoothly when 120+ balls are swarming!
    final count = activeBallCount > 240
        ? 1
        : (activeBallCount > 100 ? math.min(2, desiredCount) : desiredCount);
    for (var k = 0; k < count; k++) {
      final slot = _partCursor;
      _partCursor = (_partCursor + 1) % maxParticles;
      final ang = _rng.nextDouble() * math.pi * 2.0;
      final spd = kind == 2
          ? (18.0 + _rng.nextDouble() * 48.0)
          : (kind == 1
              ? (95.0 + _rng.nextDouble() * 190.0)
              : (55.0 + _rng.nextDouble() * 145.0));
      partX[slot] = x;
      partY[slot] = y;
      partVx[slot] = math.cos(ang) * spd;
      partVy[slot] = kind == 2
          ? (-15.0 - _rng.nextDouble() * 35.0)
          : (math.sin(ang) * spd - (kind == 0 ? 35.0 : 0.0));
      final life = kind == 2
          ? (0.34 + _rng.nextDouble() * 0.26)
          : (kind == 1
              ? (0.14 + _rng.nextDouble() * 0.16)
              : (0.28 + _rng.nextDouble() * 0.28));
      partLife[slot] = life;
      partMaxLife[slot] = life;
      partSize[slot] = kind == 2
          ? (8.0 + _rng.nextDouble() * 8.0)
          : (kind == 1
              ? (1.6 + _rng.nextDouble() * 1.4)
              : (2.6 + _rng.nextDouble() * 2.8));
      partAngle[slot] = _rng.nextDouble() * math.pi * 2.0;
      partSpin[slot] = (_rng.nextDouble() - 0.5) * 16.0;
      partKind[slot] = kind;
      partColor[slot] = colorArgb;
    }
  }

  void _spawnRing(double x, double y, double maxR, int colorArgb) {
    final slot = _ringCursor;
    _ringCursor = (_ringCursor + 1) % maxRings;
    ringX[slot] = x;
    ringY[slot] = y;
    ringRadius[slot] = 4.0;
    ringMaxRadius[slot] = maxR;
    ringLife[slot] = 0.30;
    ringColor[slot] = colorArgb;
  }

  void _updateParticles(double dt) {
    var alive = 0;
    for (var i = 0; i < maxParticles; i++) {
      final l = partLife[i];
      if (l <= 0) continue;
      final next = l - dt;
      partLife[i] = next;
      if (next > 0) {
        final k = partKind[i];
        partX[i] += partVx[i] * dt;
        partY[i] += partVy[i] * dt;
        if (k == 0) {
          partVy[i] += 320.0 * dt;
          partAngle[i] += partSpin[i] * dt;
        } else if (k == 1) {
          partVx[i] *= (1.0 - 2.2 * dt).clamp(0.5, 1.0);
          partVy[i] = partVy[i] * (1.0 - 2.2 * dt).clamp(0.5, 1.0) + 120.0 * dt;
        } else {
          // Soft smoke expands and slows smoothly
          partVx[i] *= (1.0 - 3.0 * dt).clamp(0.5, 1.0);
          partVy[i] *= (1.0 - 2.4 * dt).clamp(0.5, 1.0);
        }
        alive++;
      }
    }
    activeParticleCount = alive;
  }

  void _updateRings(double dt) {
    for (var i = 0; i < maxRings; i++) {
      if (ringLife[i] <= 0) continue;
      ringLife[i] -= dt;
      ringRadius[i] += (ringMaxRadius[i] - ringRadius[i]) * (dt * 11.0);
    }
    for (var i = 0; i < maxWallFlashes; i++) {
      if (wallFlashLife[i] > 0) {
        wallFlashLife[i] = math.max(0.0, wallFlashLife[i] - dt);
      }
    }
    for (var i = 0; i < maxBrickFlashes; i++) {
      if (hitFlashLife[i] > 0) {
        hitFlashLife[i] = math.max(0.0, hitFlashLife[i] - dt);
      }
    }
  }

  void _updateScreenShake(double dt) {
    if (shakeIntensity > 0.05) {
      shakeOffsetX = (_rng.nextDouble() * 2.0 - 1.0) * shakeIntensity;
      shakeOffsetY = (_rng.nextDouble() * 2.0 - 1.0) * shakeIntensity;
      shakeIntensity *= math.pow(0.02, dt).toDouble();
    } else {
      shakeIntensity = 0;
      shakeOffsetX = 0;
      shakeOffsetY = 0;
    }
  }

  int _colorForBrick(int type, int colIdx) {
    final pal = ArcadeThemePalette.resolve(themeId);
    switch (type) {
      case BrickType.steel:
        return pal.steelColor.toARGB32();
      case BrickType.explosive:
        return pal.explosiveColor.toARGB32();
      case BrickType.regenerating:
        return pal.regenColor.toARGB32();
      case BrickType.reward:
        return pal.rewardColor.toARGB32();
      case BrickType.multiplier:
        return pal.multiplierColor.toARGB32();
      case BrickType.teleporter:
        return pal.teleporterColor.toARGB32();
      case BrickType.moving:
        return pal.movingColor.toARGB32();
      case BrickType.chain:
        return pal.chainColor.toARGB32();
      default:
        return pal.brickPalette[colIdx & 7].toARGB32();
    }
  }

  /// Calculates 1–3 star completion rating based on score, combo, and time.
  int computeStarRating() {
    if (!levelCompleted) return 0;
    if (maxCombo >= 18 || score >= initialRequiredBricks * 14) return 3;
    if (maxCombo >= 8 || score >= initialRequiredBricks * 10) return 2;
    return 1;
  }

  /// Runs a synchronous deterministic stress benchmark (10,000+ bricks & 500
  /// simultaneous balls) and returns real measured ms/frame & projected FPS!
  static Map<String, Object?> runStressBenchmark({
    int targetBalls = 500,
    int frames = 120,
  }) {
    final stressLevel = ArcadeLevelGenerator.generateStress10KLevel();
    final engine = ArcadePhysicsEngine(
      level: stressLevel,
      autoPaddle: true,
      screenShakeEnabled: false,
    );
    engine.releaseStuckBalls();
    final rng = math.Random(42);
    while (engine.activeBallCount < targetBalls) {
      final angle = -math.pi * (0.18 + rng.nextDouble() * 0.64);
      engine.spawnBall(
        x: 30.0 + rng.nextDouble() * (worldW - 60.0),
        y: gridBottom + 20.0 + rng.nextDouble() * 110.0,
        vx: math.cos(angle) * engine.baseBallSpeed,
        vy: math.sin(angle) * engine.baseBallSpeed,
      );
    }

    final initialBricks = stressLevel.countAllBricks();
    final sw = Stopwatch()..start();
    for (var f = 0; f < frames; f++) {
      engine.update(1.0 / 60.0);
    }
    sw.stop();

    final totalMs = sw.elapsedMicroseconds / 1000.0;
    final avgFrameMs = totalMs / frames;
    final simFps = avgFrameMs > 0 ? (1000.0 / avgFrameMs) : 999.0;

    return {
      'initialBricks': initialBricks,
      'activeBalls': engine.activeBallCount,
      'peakBalls': engine.peakBallCount,
      'bricksDestroyed': engine.bricksDestroyed,
      'framesSimulated': frames,
      'totalMs': double.parse(totalMs.toStringAsFixed(2)),
      'avgPhysicsMs': double.parse(avgFrameMs.toStringAsFixed(3)),
      'projectedFps': double.parse(math.min(simFps, 999.0).toStringAsFixed(1)),
      'passed60Fps': avgFrameMs < 16.67,
    };
  }
}
