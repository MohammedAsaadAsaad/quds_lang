import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'serpent_audio.dart';
import 'serpent_types.dart';

/// World feature circle (water pond, stealth vegetation, rock obstacle, hazard,
/// hidden discovery shrine, or rare DNA resource).
class WorldFeature {
  WorldFeature({
    required this.kind, // water, bush, rock, hazard, shrine, rare
    required this.x,
    required this.y,
    required this.radius,
    this.collected = false,
  });

  final String kind;
  final double x;
  final double y;
  final double radius;
  bool collected;
}

/// Rival AI Snake with continuous segmented spline body & autonomous hunting AI.
class RivalSnake {
  RivalSnake({
    required this.spec,
    required this.x,
    required this.y,
    required this.angle,
    required int initialNodes,
    required this.maxHp,
  })  : hp = maxHp,
        nodeCount = initialNodes {
    for (var i = 0; i < maxRivalNodes; i++) {
      spineX[i] = x - math.cos(angle) * i * 5.0;
      spineY[i] = y - math.sin(angle) * i * 5.0;
    }
  }

  static const int maxRivalNodes = 90;
  final SnakeSpeciesSpec spec;
  double x;
  double y;
  double angle;
  double hp;
  double maxHp;
  int nodeCount;
  bool alive = true;
  double flash = 0.0;
  double aiTimer = 0.0;
  double targetAngle = 0.0;
  final Float32List spineX = Float32List(maxRivalNodes);
  final Float32List spineY = Float32List(maxRivalNodes);
}

/// High-performance 60 FPS continuous 360-degree Serpent Survival & Evolution
/// physics engine with spline-sampled body physics (up to 1,200 spine points),
/// optional survival simulation, living wildlife ecosystem AI, 10 special
/// abilities, day-night cycle, and custom World Editor JSON support.
class SerpentWorldEngine {
  SerpentWorldEngine({
    required this.mission,
    required this.species,
    this.audio,
    this.relaxedMode = false,
    this.customSkinPrimary,
    this.customSkinSecondary,
    this.customPattern,
    this.customEyeColor,
    this.customAbility,
    this.customTrail = 'none',
    this.customWorldJson = '',
    this.evoSpeed = 0,
    this.evoHealth = 0,
    this.evoLength = 0,
    this.evoThickness = 0,
    this.evoVenom = 0,
    this.evoBite = 0,
    this.evoConstrict = 0,
    this.evoCamo = 0,
    this.evoRegen = 0,
    this.evoSwim = 0,
    this.evoResist = 0,
    this.evoSense = 0,
    this.graphicsQuality = 'high',
  }) {
    _initWorld();
  }

  static const double worldSize = 1800.0;
  static const double fixedDt = 1.0 / 60.0;
  static const int maxSpineNodes = 1200;
  static const double spineSpacing = 5.2;

  static const int maxPrey = 48;
  static const int maxPredators = 12;
  static const int maxVenomBolts = 24;
  static const int maxParticles = 600;

  SerpentMissionConfig mission;
  SnakeSpeciesSpec species;
  SerpentAudioController? audio;

  bool relaxedMode;
  int? customSkinPrimary;
  int? customSkinSecondary;
  String? customPattern;
  int? customEyeColor;
  String? customAbility;
  String customTrail;
  String customWorldJson;

  // 12 Upgradeable Evolution Traits
  int evoSpeed;
  int evoHealth;
  int evoLength;
  int evoThickness;
  int evoVenom;
  int evoBite;
  int evoConstrict;
  int evoCamo;
  int evoRegen;
  int evoSwim;
  int evoResist;
  int evoSense;
  String graphicsQuality;

  // Player Continuous Spine (zero disconnected circles!)
  final Float32List spineX = Float32List(maxSpineNodes);
  final Float32List spineY = Float32List(maxSpineNodes);
  int nodeCount = 28;
  double lengthCm = 110.0;
  double maxAllowedLengthCm = 400.0;
  double baseRadius = 8.5;

  // Player Kinematics & Controls
  double headX = worldSize * 0.5;
  double headY = worldSize * 0.5;
  double headAngle = -math.pi * 0.5;
  double steerTargetAngle = -math.pi * 0.5;
  bool hasSteerInput = false;
  bool sprinting = false;
  bool coiling = false;
  bool inWater = false;
  bool inBush = false;
  double slitherPhase = 0.0;
  double tongueTimer = 0.0;

  // Survival Metrics
  double maxHp = 120.0;
  double hp = 120.0;
  double hunger = 100.0;
  double hydration = 100.0;
  double stamina = 100.0;
  double maxEnergy = 100.0;
  double energy = 70.0;
  double bodyTempC = 28.0;
  double hurtFlash = 0.0;

  // Active Ability Timers
  double abilityTimer = 0.0;
  String activeAbilityEffect = '';
  double abilityCooldown = 0.0;

  // Camera (smooth follow + dynamic zoom out as snake grows!)
  double camX = worldSize * 0.5;
  double camY = worldSize * 0.5;
  double camZoom = 1.0;
  double shakeIntensity = 0.0;
  double shakeX = 0.0;
  double shakeY = 0.0;

  // Day-Night Cycle (0..1 -> 0.0 dawn, 0.25 noon, 0.60 sunset, 0.80 midnight)
  double dayPhase = 0.24;

  // World Features & Ecosystem Entities
  final List<WorldFeature> features = <WorldFeature>[];
  final List<RivalSnake> rivals = <RivalSnake>[];

  // Prey Pool
  final Uint8List preyActive = Uint8List(maxPrey);
  final Uint8List preySpecId = Uint8List(maxPrey);
  final Float32List preyX = Float32List(maxPrey);
  final Float32List preyY = Float32List(maxPrey);
  final Float32List preyAngle = Float32List(maxPrey);
  final Float32List preyTimer = Float32List(maxPrey);
  final Uint8List preyFleeing = Uint8List(maxPrey);

  // Predator Pool (kind: 0=eagle, 1=owl, 2=mongoose, 3=croc, 4=panther, 5=monitor, 6=apexBoss)
  final Uint8List predActive = Uint8List(maxPredators);
  final Uint8List predKind = Uint8List(maxPredators);
  final Uint8List predState = Uint8List(maxPredators); // 0=patrol, 1=hunt, 2=flee, 3=rest
  final Float32List predX = Float32List(maxPredators);
  final Float32List predY = Float32List(maxPredators);
  final Float32List predAngle = Float32List(maxPredators);
  final Float32List predHp = Float32List(maxPredators);
  final Float32List predMaxHp = Float32List(maxPredators);
  final Float32List predTimer = Float32List(maxPredators);
  final Float32List predFlash = Float32List(maxPredators);

  // Venom Spit Projectiles Pool
  final Uint8List vbActive = Uint8List(maxVenomBolts);
  final Float32List vbX = Float32List(maxVenomBolts);
  final Float32List vbY = Float32List(maxVenomBolts);
  final Float32List vbVx = Float32List(maxVenomBolts);
  final Float32List vbVy = Float32List(maxVenomBolts);
  final Float32List vbLife = Float32List(maxVenomBolts);
  final Float32List vbDmg = Float32List(maxVenomBolts);
  int _vbCursor = 0;

  // Particles Pool (kind: 0=dust/splatter, 1=water ripple, 2=venom/aura spark, 3=leaf/shard)
  final Float32List ptX = Float32List(maxParticles);
  final Float32List ptY = Float32List(maxParticles);
  final Float32List ptVx = Float32List(maxParticles);
  final Float32List ptVy = Float32List(maxParticles);
  final Float32List ptLife = Float32List(maxParticles);
  final Float32List ptMaxLife = Float32List(maxParticles);
  final Float32List ptSize = Float32List(maxParticles);
  final Uint8List ptKind = Uint8List(maxParticles);
  final Int32List ptColor = Int32List(maxParticles);
  int _ptCursor = 0;

  // Nest Eggs (for protect_eggs mission!)
  double nestX = worldSize * 0.5;
  double nestY = worldSize * 0.5 + 90.0;
  double nestHp = 100.0;

  // Mission & Career Telemetry
  int score = 0;
  int preyEaten = 0;
  int stealthKills = 0;
  int rivalsDefeated = 0;
  int bossesDefeated = 0;
  int predatorsEscaped = 0;
  int shrinesFound = 0;
  int raresCollected = 0;
  int hazardsCrossed = 0;
  int coinsEarned = 0;
  int evoEarned = 0;
  int gemsEarned = 0;
  int dnaEarned = 0;
  int xpEarned = 0;
  double elapsedSec = 0.0;
  bool paused = false;
  bool victory = false;
  bool defeated = false;

  double _accum = 0.0;
  double lastPhysicsMs = 0.0;
  late math.Random _rng;

  String get effectiveAbility =>
      (customAbility != null && customAbility!.isNotEmpty)
          ? customAbility!
          : species.specialAbility;

  int get objectiveProgress {
    switch (mission.objectiveType) {
      case 'reach_length':
        return lengthCm.round();
      case 'eat_prey':
        return preyEaten;
      case 'survive_time':
      case 'protect_eggs':
        return elapsedSec.floor();
      case 'escape_predator':
        return predatorsEscaped;
      case 'discover_shrine':
      case 'obstacle_course':
        return shrinesFound;
      case 'collect_rare':
        return raresCollected;
      case 'defeat_rivals':
        return rivalsDefeated;
      case 'cross_hazard':
        return hazardsCrossed;
      case 'stealth_hunt':
        return stealthKills;
      case 'defeat_boss':
        return bossesDefeated;
      default:
        return preyEaten;
    }
  }

  void _initWorld() {
    _rng = math.Random(mission.seed);

    maxHp = species.health * (1.0 + evoHealth * 0.14);
    hp = maxHp;
    hunger = 100.0;
    hydration = 100.0;
    stamina = 100.0;
    maxEnergy = species.energy * (1.0 + evoSpeed * 0.05);
    energy = maxEnergy * 0.75;
    bodyTempC = 26.0;
    maxAllowedLengthCm =
        (species.maxLength * (1.0 + evoLength * 0.12)).clamp(200.0, 2200.0);
    baseRadius = (8.2 + evoThickness * 0.42 + (species.isLegendary ? 1.8 : 0.0))
        .clamp(7.5, 16.0);

    headX = worldSize * 0.5;
    headY = worldSize * 0.5;
    headAngle = -math.pi * 0.5;
    steerTargetAngle = headAngle;
    lengthCm = 110.0;
    nodeCount = 28;
    for (var i = 0; i < maxSpineNodes; i++) {
      spineX[i] = headX;
      spineY[i] = headY + i * spineSpacing;
    }

    camX = headX;
    camY = headY;
    camZoom = 1.0;

    features.clear();
    rivals.clear();
    preyActive.fillRange(0, maxPrey, 0);
    predActive.fillRange(0, maxPredators, 0);
    vbActive.fillRange(0, maxVenomBolts, 0);
    ptLife.fillRange(0, maxParticles, 0);

    // Load custom World Editor map if provided, otherwise generate biome procedurally!
    if (!_tryLoadCustomWorld()) {
      _generateBiomeWorld();
    }

    // Spawn Prey Ecosystem
    final env = mission.env;
    final pCount = env.preyDensity.clamp(12, maxPrey);
    for (var i = 0; i < pCount; i++) {
      _spawnPrey(i);
    }

    // Spawn Competing Rival AI Snakes (more in Arena mode!)
    final rivalCount = mission.mode == 'arena'
        ? 6
        : (mission.objectiveType == 'defeat_rivals' ? 5 : 3);
    for (var r = 0; r < rivalCount; r++) {
      _spawnRivalSnake(r);
    }

    // Spawn Wildlife Predators + Apex Boss if boss mission!
    final predCount = mission.mode == 'predator_survival'
        ? 9
        : (mission.mode == 'classic' ? 0 : env.predatorCount.clamp(2, 8));
    for (var p = 0; p < predCount; p++) {
      _spawnPredator(p, isBoss: false);
    }
    if (mission.objectiveType == 'defeat_boss' || mission.mode == 'boss') {
      _spawnPredator(predCount.clamp(0, maxPredators - 1), isBoss: true);
    }

    nestX = headX;
    nestY = headY + 95.0;
    nestHp = 100.0;
  }

  bool _tryLoadCustomWorld() {
    if (customWorldJson.trim().isEmpty) return false;
    try {
      final decoded = jsonDecode(customWorldJson);
      if (decoded is! Map) return false;
      final items = decoded['items'];
      if (items is! List || items.isEmpty) return false;
      for (final raw in items) {
        if (raw is! Map) continue;
        final kind = '${raw['kind'] ?? 'rock'}';
        final nx = ((raw['x'] as num?)?.toDouble() ?? 0.5).clamp(0.05, 0.95);
        final ny = ((raw['y'] as num?)?.toDouble() ?? 0.5).clamp(0.05, 0.95);
        final rad = ((raw['r'] as num?)?.toDouble() ?? 34.0).clamp(14.0, 130.0);
        if (kind == 'predator') {
          for (var p = 0; p < maxPredators; p++) {
            if (predActive[p] == 0) {
              _spawnPredator(p, isBoss: false, x: nx * worldSize, y: ny * worldSize);
              break;
            }
          }
        } else if (kind == 'prey') {
          for (var k = 0; k < maxPrey; k++) {
            if (preyActive[k] == 0) {
              _spawnPrey(k, x: nx * worldSize, y: ny * worldSize);
              break;
            }
          }
        } else {
          features.add(WorldFeature(
            kind: kind,
            x: nx * worldSize,
            y: ny * worldSize,
            radius: rad,
          ));
        }
      }
      return features.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void _generateBiomeWorld() {
    final env = mission.env;
    bool farFromSpawn(double x, double y, double minDist) {
      final dx = x - headX;
      final dy = y - headY;
      return dx * dx + dy * dy > minDist * minDist;
    }

    // Water ponds & river pools
    for (var i = 0; i < env.waterCount; i++) {
      features.add(WorldFeature(
        kind: 'water',
        x: 160.0 + _rng.nextDouble() * (worldSize - 320.0),
        y: 160.0 + _rng.nextDouble() * (worldSize - 320.0),
        radius: 75.0 + _rng.nextDouble() * 75.0,
      ));
    }
    // Swaying Stealth Vegetation Bushes
    for (var i = 0; i < env.bushCount; i++) {
      features.add(WorldFeature(
        kind: 'bush',
        x: 100.0 + _rng.nextDouble() * (worldSize - 200.0),
        y: 100.0 + _rng.nextDouble() * (worldSize - 200.0),
        radius: 34.0 + _rng.nextDouble() * 34.0,
      ));
    }
    // Solid Rock / Ruin Obstacles (kept clear of spawn point!)
    for (var i = 0; i < env.rockCount; i++) {
      final x = 110.0 + _rng.nextDouble() * (worldSize - 220.0);
      final y = 110.0 + _rng.nextDouble() * (worldSize - 220.0);
      if (!farFromSpawn(x, y, 130.0)) continue;
      features.add(WorldFeature(
        kind: 'rock',
        x: x,
        y: y,
        radius: 22.0 + _rng.nextDouble() * 26.0,
      ));
    }
    // Hazard zones (lava vents / poison bogs / thorn pits)
    for (var i = 0; i < 6; i++) {
      final x = 140.0 + _rng.nextDouble() * (worldSize - 280.0);
      final y = 140.0 + _rng.nextDouble() * (worldSize - 280.0);
      if (!farFromSpawn(x, y, 170.0)) continue;
      features.add(WorldFeature(kind: 'hazard', x: x, y: y, radius: 38.0 + _rng.nextDouble() * 24.0));
    }
    // Hidden Discovery Shrines / Waypoint Rings
    for (var i = 0; i < 5; i++) {
      final a = i * (math.pi * 2 / 5) + 0.4;
      final dist = 340.0 + _rng.nextDouble() * 360.0;
      features.add(WorldFeature(
        kind: 'shrine',
        x: (headX + math.cos(a) * dist).clamp(130.0, worldSize - 130.0),
        y: (headY + math.sin(a) * dist).clamp(130.0, worldSize - 130.0),
        radius: 30.0,
      ));
    }
    // Rare DNA & Gem Crystals
    for (var i = 0; i < 8; i++) {
      features.add(WorldFeature(
        kind: 'rare',
        x: 130.0 + _rng.nextDouble() * (worldSize - 260.0),
        y: 130.0 + _rng.nextDouble() * (worldSize - 260.0),
        radius: 16.0,
      ));
    }
  }

  void _spawnPrey(int slot, {double? x, double? y}) {
    preyActive[slot] = 1;
    final specIdx = _rng.nextInt(PreySpec.catalog.length);
    preySpecId[slot] = specIdx;
    preyX[slot] = x ?? (90.0 + _rng.nextDouble() * (worldSize - 180.0));
    preyY[slot] = y ?? (90.0 + _rng.nextDouble() * (worldSize - 180.0));
    preyAngle[slot] = _rng.nextDouble() * math.pi * 2.0;
    preyTimer[slot] = 1.0 + _rng.nextDouble() * 3.0;
    preyFleeing[slot] = 0;
  }

  void _spawnRivalSnake(int idx) {
    final spec = SnakeSpeciesSpec.catalog[(idx * 3 + mission.missionId) % SnakeSpeciesSpec.catalog.length];
    final ang = idx * 1.45;
    final rx = (headX + math.cos(ang) * 380.0).clamp(160.0, worldSize - 160.0);
    final ry = (headY + math.sin(ang) * 380.0).clamp(160.0, worldSize - 160.0);
    rivals.add(RivalSnake(
      spec: spec,
      x: rx,
      y: ry,
      angle: _rng.nextDouble() * math.pi * 2.0,
      initialNodes: 20 + (idx % 3) * 8,
      maxHp: 65.0 + idx * 18.0,
    ));
  }

  void _spawnPredator(int slot, {required bool isBoss, double? x, double? y}) {
    predActive[slot] = 1;
    predKind[slot] = isBoss ? PredatorKind.apexBoss : _rng.nextInt(6);
    predState[slot] = 0;
    final a = slot * 1.1;
    predX[slot] = x ?? (headX + math.cos(a) * (isBoss ? 320.0 : 460.0)).clamp(120.0, worldSize - 120.0);
    predY[slot] = y ?? (headY + math.sin(a) * (isBoss ? 320.0 : 460.0)).clamp(120.0, worldSize - 120.0);
    predAngle[slot] = _rng.nextDouble() * math.pi * 2.0;
    predMaxHp[slot] = isBoss ? (260.0 + mission.missionId * 3.0) : (85.0 + predKind[slot] * 18.0);
    predHp[slot] = predMaxHp[slot];
    predTimer[slot] = 2.0;
    predFlash[slot] = 0;
  }

  void steerTowardAngle(double angle) {
    steerTargetAngle = angle;
    hasSteerInput = true;
  }

  /// Activates the snake's configured Special Ability (one of 10 unique skills!).
  bool triggerAbility() {
    if (paused || victory || defeated) return false;
    if (abilityCooldown > 0 || energy < 22.0) return false;
    energy = math.max(0.0, energy - 26.0);
    abilityCooldown = 4.2;
    activeAbilityEffect = effectiveAbility;
    abilityTimer = 5.5;
    audio?.playAbility();

    switch (activeAbilityEffect) {
      case SerpentAbilityId.venomStrike:
        // Fire 3 piercing venom darts ahead!
        final dmg = (36.0 + species.venom * 0.65 + evoVenom * 9.0);
        for (var k = -1; k <= 1; k++) {
          final a = headAngle + k * 0.16;
          _spawnVenomBolt(headX, headY, math.cos(a) * 440.0, math.sin(a) * 440.0, dmg);
        }
        audio?.playVenomStrike();
        abilityTimer = 1.6;
        break;
      case SerpentAbilityId.constriction:
        // Crushing constriction shockwave damaging nearby predators & rivals!
        final dmg = 52.0 + species.constriction * 0.8 + evoConstrict * 10.0;
        _applyAoEDamage(headX, headY, 125.0, dmg);
        shakeIntensity = math.min(8.0, shakeIntensity + 4.0);
        break;
      case SerpentAbilityId.regeneration:
        hp = math.min(maxHp, hp + maxHp * 0.32);
        hunger = math.min(100.0, hunger + 18.0);
        hydration = math.min(100.0, hydration + 18.0);
        break;
      case SerpentAbilityId.intimidation:
        // Frightens nearby predators into fleeing!
        for (var i = 0; i < maxPredators; i++) {
          if (predActive[i] == 0) continue;
          final dx = predX[i] - headX;
          final dy = predY[i] - headY;
          if (dx * dx + dy * dy < 260.0 * 260.0) {
            predState[i] = 2; // Flee!
            predTimer[i] = 4.5;
            predatorsEscaped++;
          }
        }
        break;
      default:
        break;
    }
    return true;
  }

  void update(double dtSec) {
    if (paused || victory || defeated) return;
    final sw = Stopwatch()..start();

    final clamped = dtSec.clamp(0.0, 0.05);
    _accum += clamped;
    var steps = 0;
    while (_accum >= fixedDt && steps < 4) {
      _step(fixedDt);
      _accum -= fixedDt;
      steps++;
    }

    sw.stop();
    lastPhysicsMs = sw.elapsedMicroseconds / 1000.0;
  }

  void _step(double dt) {
    elapsedSec += dt;
    dayPhase = (dayPhase + dt * 0.008) % 1.0; // Full day-night cycle ~125s
    tongueTimer = (tongueTimer + dt) % 2.4;

    if (hurtFlash > 0) hurtFlash = math.max(0.0, hurtFlash - dt * 4.0);
    if (abilityCooldown > 0) abilityCooldown = math.max(0.0, abilityCooldown - dt);
    if (abilityTimer > 0) {
      abilityTimer = math.max(0.0, abilityTimer - dt);
      if (abilityTimer <= 0) activeAbilityEffect = '';
    }

    if (mission.timeLimitSec > 0 && elapsedSec >= mission.timeLimitSec) {
      defeated = true;
      audio?.playDefeat();
      return;
    }

    // 1. Check Environment Immersion (Water, Stealth Bushes, Hazards, Shrines, Rares)
    _updateEnvironmentInteraction(dt);

    // 2. Survival Simulation (Hunger, Hydration, Temp, Stamina, Resting Recovery)
    _updateSurvival(dt);

    // 3. Smooth 360-Degree Snake Movement & Continuous Spline Spine Following
    _updatePlayerSnake(dt);

    // 4. Ecosystem Simulation: Prey, Rival AI Snakes, Predators & Venom Bolts
    _updatePrey(dt);
    _updateRivals(dt);
    _updatePredators(dt);
    _updateVenomBolts(dt);
    _updateParticles(dt);

    // 5. Smooth Dynamic-Zoom Camera & Screen Shake
    _updateCamera(dt);

    // 6. Check Mission Objective Completion
    if (mission.mode != 'endless' &&
        mission.mode != 'survival' &&
        objectiveProgress >= mission.objectiveTarget &&
        !victory) {
      victory = true;
      coinsEarned += mission.rewardCoins;
      evoEarned += mission.rewardEvo;
      gemsEarned += mission.rewardGems;
      dnaEarned += mission.rewardDna;
      xpEarned += 140 + mission.missionId * 6;
      audio?.playVictory();
    }
  }

  void _updateEnvironmentInteraction(double dt) {
    inWater = false;
    inBush = false;
    for (final f in features) {
      final dx = headX - f.x;
      final dy = headY - f.y;
      final dSq = dx * dx + dy * dy;
      final r = f.radius;

      if (f.kind == 'water' && dSq < r * r) {
        inWater = true;
        hydration = math.min(100.0, hydration + 24.0 * dt);
        if (_rng.nextInt(100) < 18) {
          _spawnParticle(headX, headY, 0, 0, 0.55, baseRadius * 1.4, 0xFF7DD3FC, kind: 1);
        }
      } else if (f.kind == 'bush' && dSq < r * r) {
        inBush = true;
      } else if (f.kind == 'rock') {
        final minD = r + baseRadius;
        if (dSq < minD * minD && dSq > 0.01) {
          final d = math.sqrt(dSq);
          headX = f.x + (dx / d) * minD;
          headY = f.y + (dy / d) * minD;
        }
      } else if (f.kind == 'hazard' && dSq < r * r) {
        if (!f.collected) {
          f.collected = true;
          hazardsCrossed++;
        }
        if (!relaxedMode && activeAbilityEffect != SerpentAbilityId.scaleArmor) {
          final resist = (species.envResist + evoResist * 0.04).clamp(0.1, 0.92);
          _damagePlayer(14.0 * (1.0 - resist) * dt, playSound: false);
        }
      } else if (f.kind == 'shrine' && !f.collected && dSq < (r + baseRadius) * (r + baseRadius)) {
        f.collected = true;
        shrinesFound++;
        score += 300;
        coinsEarned += 45;
        evoEarned += 3;
        audio?.playAbility();
      } else if (f.kind == 'rare' && !f.collected && dSq < (r + baseRadius + 8) * (r + baseRadius + 8)) {
        f.collected = true;
        raresCollected++;
        score += 220;
        gemsEarned += 2;
        dnaEarned += 3;
        evoEarned += 2;
        audio?.playEat();
      }
    }
  }

  void _updateSurvival(double dt) {
    energy = math.min(maxEnergy, energy + (8.0 + evoRegen * 1.2) * dt);
    final regenRate = (coiling ? 5.5 : 1.2) + evoRegen * 1.4 +
        (activeAbilityEffect == SerpentAbilityId.regeneration ? 16.0 : 0.0);
    if (hp < maxHp && (relaxedMode || hunger > 25.0)) {
      hp = math.min(maxHp, hp + regenRate * dt);
    }

    if (sprinting && !coiling && stamina > 0) {
      stamina = math.max(0.0, stamina - 26.0 * dt);
      if (stamina <= 0.5) sprinting = false;
    } else {
      stamina = math.min(100.0, stamina + (coiling ? 26.0 : 15.0) * dt);
    }

    if (relaxedMode) {
      hunger = 100.0;
      hydration = 100.0;
      bodyTempC = 26.0;
      return;
    }

    hunger = math.max(0.0, hunger - (sprinting ? 1.5 : 0.65) * dt);
    hydration = math.max(0.0, hydration - (mission.env.ambientTempC > 36 ? 1.35 : 0.55) * dt);

    // Environmental temperature drift (cools at night or inside water!)
    final isNight = dayPhase > 0.68 || dayPhase < 0.08;
    final targetTemp = mission.env.ambientTempC - (isNight ? 9.0 : 0.0) - (inWater ? 8.0 : 0.0);
    bodyTempC += (targetTemp - bodyTempC) * (dt * 0.12);

    if (hunger <= 0.1 || hydration <= 0.1) {
      _damagePlayer(3.5 * dt, playSound: false);
    }
  }

  void _updatePlayerSnake(double dt) {
    final agility = 4.6 + species.agility * 3.8;
    if (hasSteerInput) {
      var diff = steerTargetAngle - headAngle;
      while (diff > math.pi) {
        diff -= math.pi * 2.0;
      }
      while (diff < -math.pi) {
        diff += math.pi * 2.0;
      }
      final maxTurn = agility * dt * (coiling ? 1.5 : 1.0);
      headAngle += diff.clamp(-maxTurn, maxTurn);
    }

    var spd = species.speed * (1.0 + evoSpeed * 0.05);
    if (sprinting && stamina > 1.0) spd *= 1.58;
    if (activeAbilityEffect == SerpentAbilityId.rapidSurge) spd *= 1.65;
    if (coiling) spd *= 0.25;
    if (inWater) {
      final swimFactor = (0.78 + evoSwim * 0.05 +
              (species.family == 'aquatic' || activeAbilityEffect == SerpentAbilityId.hydroDive ? 0.42 : 0.0))
          .clamp(0.75, 1.38);
      spd *= swimFactor;
    }

    // Natural sinusoidal lateral slithering undulation
    slitherPhase += dt * (spd * 0.055);
    final slitherOffset = coiling ? 0.0 : math.sin(slitherPhase) * 0.18;
    final moveAng = headAngle + slitherOffset;

    headX = (headX + math.cos(moveAng) * spd * dt).clamp(24.0, worldSize - 24.0);
    headY = (headY + math.sin(moveAng) * spd * dt).clamp(24.0, worldSize - 24.0);

    // Update continuous spine chain with fixed arc-length constraint (ZERO gaps!)
    spineX[0] = headX;
    spineY[0] = headY;
    final targetNodes = ((lengthCm / 3.8).round()).clamp(18, maxSpineNodes);
    if (targetNodes > nodeCount) {
      for (var i = nodeCount; i < targetNodes; i++) {
        spineX[i] = spineX[nodeCount - 1];
        spineY[i] = spineY[nodeCount - 1];
      }
      nodeCount = targetNodes;
    }

    final spacing = coiling ? spineSpacing * 0.62 : spineSpacing;
    for (var i = 1; i < nodeCount; i++) {
      final px = spineX[i - 1];
      final py = spineY[i - 1];
      final dx = spineX[i] - px;
      final dy = spineY[i] - py;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist > 0.001) {
        final ratio = spacing / dist;
        spineX[i] = px + dx * ratio;
        spineY[i] = py + dy * ratio;
      }
    }

    // Classic mode self-collision check (disabled in Open-World Survival/Relaxed!)
    if (mission.mode == 'classic' && nodeCount > 26 && !coiling) {
      for (var i = 18; i < nodeCount; i += 2) {
        final dx = headX - spineX[i];
        final dy = headY - spineY[i];
        if (dx * dx + dy * dy < (baseRadius * 1.15) * (baseRadius * 1.15)) {
          _damagePlayer(25.0, playSound: true);
          break;
        }
      }
    }

    // Legendary / custom trail sparkles
    if ((species.isLegendary || customTrail != 'none') && _rng.nextInt(100) < 35) {
      final trailCol = customTrail == 'fire'
          ? 0xFFF97316
          : (customTrail == 'frost' ? 0xFF38BDF8 : 0xFFFACC15);
      _spawnParticle(headX, headY, (_rng.nextDouble() - 0.5) * 24, (_rng.nextDouble() - 0.5) * 24, 0.45, 3.5, trailCol, kind: 2);
    }
  }

  void _updatePrey(double dt) {
    final stealthy = inBush || activeAbilityEffect == SerpentAbilityId.camouflage;
    final detectDist = stealthy ? 58.0 : 145.0;
    final detectSq = detectDist * detectDist;

    for (var i = 0; i < maxPrey; i++) {
      if (preyActive[i] == 0) continue;
      final spec = PreySpec.catalog[preySpecId[i]];
      final dx = preyX[i] - headX;
      final dy = preyY[i] - headY;
      final dSq = dx * dx + dy * dy;

      // Consumed by player snake!
      final eatR = baseRadius + spec.radius + 7.0;
      if (dSq <= eatR * eatR) {
        _consumePrey(i, spec, wasStealth: stealthy);
        continue;
      }

      if (spec.speed > 0) {
        if (dSq < detectSq) {
          preyFleeing[i] = 1;
          preyAngle[i] = math.atan2(dy, dx);
        } else {
          preyFleeing[i] = 0;
          preyTimer[i] -= dt;
          if (preyTimer[i] <= 0) {
            preyTimer[i] = 1.4 + _rng.nextDouble() * 2.5;
            preyAngle[i] += (_rng.nextDouble() - 0.5) * 1.8;
          }
        }
        final spd = preyFleeing[i] == 1 ? spec.speed * 1.35 : spec.speed * 0.55;
        preyX[i] = (preyX[i] + math.cos(preyAngle[i]) * spd * dt).clamp(40.0, worldSize - 40.0);
        preyY[i] = (preyY[i] + math.sin(preyAngle[i]) * spd * dt).clamp(40.0, worldSize - 40.0);
      }
    }
  }

  void _consumePrey(int slot, PreySpec spec, {required bool wasStealth}) {
    preyEaten++;
    if (wasStealth) stealthKills++;
    lengthCm = math.min(maxAllowedLengthCm, lengthCm + spec.growth);
    hunger = math.min(100.0, hunger + spec.nutrition);
    energy = math.min(maxEnergy, energy + 12.0);
    hp = math.min(maxHp, hp + 5.0);
    score += spec.xp * (wasStealth ? 2 : 1);
    xpEarned += spec.xp;
    coinsEarned += 4 + (spec.id ~/ 2);
    if (spec.id >= 10) {
      dnaEarned += 2;
      evoEarned += 2;
    }
    audio?.playEat();
    for (var k = 0; k < 5; k++) {
      final a = _rng.nextDouble() * math.pi * 2;
      _spawnParticle(preyX[slot], preyY[slot], math.cos(a) * 65, math.sin(a) * 65, 0.35, 3.2, spec.color.toARGB32(), kind: 0);
    }
    // Respawn fresh ecosystem prey elsewhere
    _spawnPrey(slot);
  }

  void _updateRivals(double dt) {
    final biteDmg = 26.0 + species.bite * 0.7 + evoBite * 6.0;
    for (final r in rivals) {
      if (!r.alive) continue;
      if (r.flash > 0) r.flash = math.max(0.0, r.flash - dt * 5.0);
      r.aiTimer -= dt;
      if (r.aiTimer <= 0) {
        r.aiTimer = 0.8 + _rng.nextDouble() * 1.4;
        // Hunt player if nearby, otherwise roam for food
        final dx = headX - r.x;
        final dy = headY - r.y;
        if (dx * dx + dy * dy < 340.0 * 340.0 && activeAbilityEffect != SerpentAbilityId.camouflage) {
          r.targetAngle = math.atan2(dy, dx);
        } else {
          r.targetAngle = r.angle + (_rng.nextDouble() - 0.5) * 1.6;
        }
      }

      var diff = r.targetAngle - r.angle;
      while (diff > math.pi) {
        diff -= math.pi * 2;
      }
      while (diff < -math.pi) {
        diff += math.pi * 2;
      }
      r.angle += diff.clamp(-3.2 * dt, 3.2 * dt);

      final spd = r.spec.speed * 0.72;
      r.x = (r.x + math.cos(r.angle) * spd * dt).clamp(45.0, worldSize - 45.0);
      r.y = (r.y + math.sin(r.angle) * spd * dt).clamp(45.0, worldSize - 45.0);

      r.spineX[0] = r.x;
      r.spineY[0] = r.y;
      for (var i = 1; i < r.nodeCount; i++) {
        final dx = r.spineX[i] - r.spineX[i - 1];
        final dy = r.spineY[i] - r.spineY[i - 1];
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > 0.001) {
          final sc = 5.0 / d;
          r.spineX[i] = r.spineX[i - 1] + dx * sc;
          r.spineY[i] = r.spineY[i - 1] + dy * sc;
        }
      }

      // Combat interaction: player head strikes rival head or body!
      final dx = headX - r.x;
      final dy = headY - r.y;
      if (dx * dx + dy * dy < 26.0 * 26.0) {
        r.hp -= biteDmg * dt * 3.8;
        r.flash = 1.0;
        if (!sprinting && activeAbilityEffect != SerpentAbilityId.scaleArmor) {
          _damagePlayer(14.0 * dt, playSound: false);
        }
        if (r.hp <= 0) {
          _killRival(r);
        }
      }
    }
  }

  void _killRival(RivalSnake r) {
    if (!r.alive) return;
    r.alive = false;
    rivalsDefeated++;
    score += 420;
    coinsEarned += 45;
    dnaEarned += 3;
    evoEarned += 3;
    lengthCm = math.min(maxAllowedLengthCm, lengthCm + 26.0);
    audio?.playPredatorKill();
    for (var k = 0; k < 10; k++) {
      final a = _rng.nextDouble() * math.pi * 2;
      _spawnParticle(r.x, r.y, math.cos(a) * 110, math.sin(a) * 110, 0.5, 4.5, r.spec.primaryColor.toARGB32(), kind: 3);
    }
  }

  void _updatePredators(double dt) {
    final hidden = inBush || activeAbilityEffect == SerpentAbilityId.camouflage;
    final biteDmg = 28.0 + species.bite * 0.75 + evoBite * 6.5;

    for (var i = 0; i < maxPredators; i++) {
      if (predActive[i] == 0) continue;
      if (predFlash[i] > 0) predFlash[i] = math.max(0.0, predFlash[i] - dt * 5.0);
      final k = predKind[i];
      final isBoss = k == PredatorKind.apexBoss;
      final dx = headX - predX[i];
      final dy = headY - predY[i];
      final dSq = dx * dx + dy * dy;
      final huntR = isBoss ? 520.0 : (hidden ? 85.0 : 280.0);

      if (predState[i] == 2) {
        // Fleeing after intimidation!
        predTimer[i] -= dt;
        predAngle[i] = math.atan2(-dy, -dx);
        if (predTimer[i] <= 0) predState[i] = 0;
      } else if (dSq < huntR * huntR) {
        predState[i] = 1; // Hunting
        predAngle[i] = math.atan2(dy, dx);
      } else {
        if (predState[i] == 1) {
          predatorsEscaped++;
        }
        predState[i] = 0; // Patrol
        predTimer[i] -= dt;
        if (predTimer[i] <= 0) {
          predTimer[i] = 1.8 + _rng.nextDouble() * 2.5;
          predAngle[i] += (_rng.nextDouble() - 0.5) * 1.4;
        }
      }

      final baseSpd = isBoss ? 128.0 : (k <= 1 ? 148.0 : 108.0);
      final spd = predState[i] == 1 ? baseSpd : baseSpd * 0.55;
      predX[i] = (predX[i] + math.cos(predAngle[i]) * spd * dt).clamp(40.0, worldSize - 40.0);
      predY[i] = (predY[i] + math.sin(predAngle[i]) * spd * dt).clamp(40.0, worldSize - 40.0);

      final hitR = isBoss ? 38.0 : 22.0;
      if (dSq <= (hitR + baseRadius) * (hitR + baseRadius)) {
        // Player strikes back when sprinting/coiling/larger, predator bites player!
        predHp[i] -= biteDmg * dt * 2.6;
        predFlash[i] = 1.0;
        final dmgToPlayer = (isBoss ? 28.0 : 16.0) *
            (activeAbilityEffect == SerpentAbilityId.scaleArmor ? 0.25 : 1.0);
        _damagePlayer(dmgToPlayer * dt, playSound: true);

        if (predHp[i] <= 0) {
          _killPredator(i, isBoss: isBoss);
        }
      }
    }
  }

  void _killPredator(int idx, {required bool isBoss}) {
    predActive[idx] = 0;
    if (isBoss) bossesDefeated++;
    score += isBoss ? 1800 : 380;
    coinsEarned += isBoss ? 200 : 38;
    evoEarned += isBoss ? 12 : 3;
    dnaEarned += isBoss ? 8 : 2;
    lengthCm = math.min(maxAllowedLengthCm, lengthCm + (isBoss ? 48.0 : 22.0));
    shakeIntensity = math.min(9.0, shakeIntensity + (isBoss ? 6.0 : 3.0));
    audio?.playPredatorKill();
    for (var k = 0; k < (isBoss ? 22 : 10); k++) {
      final a = _rng.nextDouble() * math.pi * 2;
      _spawnParticle(predX[idx], predY[idx], math.cos(a) * 140, math.sin(a) * 140, 0.55, 5.2, 0xFFF97316, kind: 3);
    }
  }

  void _applyAoEDamage(double cx, double cy, double rad, double dmg) {
    final rSq = rad * rad;
    for (final r in rivals) {
      if (!r.alive) continue;
      final dx = r.x - cx;
      final dy = r.y - cy;
      if (dx * dx + dy * dy <= rSq) {
        r.hp -= dmg;
        r.flash = 1.0;
        if (r.hp <= 0) _killRival(r);
      }
    }
    for (var i = 0; i < maxPredators; i++) {
      if (predActive[i] == 0) continue;
      final dx = predX[i] - cx;
      final dy = predY[i] - cy;
      if (dx * dx + dy * dy <= rSq) {
        predHp[i] -= dmg;
        predFlash[i] = 1.0;
        if (predHp[i] <= 0) _killPredator(i, isBoss: predKind[i] == PredatorKind.apexBoss);
      }
    }
  }

  void _spawnVenomBolt(double x, double y, double vx, double vy, double dmg) {
    final s = _vbCursor;
    _vbCursor = (_vbCursor + 1) % maxVenomBolts;
    vbActive[s] = 1;
    vbX[s] = x;
    vbY[s] = y;
    vbVx[s] = vx;
    vbVy[s] = vy;
    vbLife[s] = 0.85;
    vbDmg[s] = dmg;
  }

  void _updateVenomBolts(double dt) {
    for (var i = 0; i < maxVenomBolts; i++) {
      if (vbActive[i] == 0) continue;
      vbLife[i] -= dt;
      if (vbLife[i] <= 0) {
        vbActive[i] = 0;
        continue;
      }
      vbX[i] += vbVx[i] * dt;
      vbY[i] += vbVy[i] * dt;

      for (final r in rivals) {
        if (!r.alive) continue;
        final dx = r.x - vbX[i];
        final dy = r.y - vbY[i];
        if (dx * dx + dy * dy < 24.0 * 24.0) {
          r.hp -= vbDmg[i];
          r.flash = 1.0;
          vbActive[i] = 0;
          if (r.hp <= 0) _killRival(r);
          break;
        }
      }
      if (vbActive[i] == 0) continue;

      for (var p = 0; p < maxPredators; p++) {
        if (predActive[p] == 0) continue;
        final dx = predX[p] - vbX[i];
        final dy = predY[p] - vbY[i];
        final hitR = predKind[p] == PredatorKind.apexBoss ? 40.0 : 24.0;
        if (dx * dx + dy * dy < hitR * hitR) {
          predHp[p] -= vbDmg[i];
          predFlash[p] = 1.0;
          vbActive[i] = 0;
          if (predHp[p] <= 0) _killPredator(p, isBoss: predKind[p] == PredatorKind.apexBoss);
          break;
        }
      }
    }
  }

  void _damagePlayer(double dmg, {required bool playSound}) {
    if (victory || defeated || relaxedMode && mission.mode == 'classic') return;
    if (relaxedMode) dmg *= 0.45;
    hp -= dmg;
    hurtFlash = 1.0;
    if (playSound) {
      audio?.playHurt();
      shakeIntensity = math.min(7.0, shakeIntensity + 2.5);
    }
    if (hp <= 0) {
      hp = 0;
      defeated = true;
      audio?.playDefeat();
    }
  }

  void _spawnParticle(
    double x,
    double y,
    double vx,
    double vy,
    double life,
    double size,
    int colorArgb, {
    required int kind,
  }) {
    final s = _ptCursor;
    _ptCursor = (_ptCursor + 1) % maxParticles;
    ptX[s] = x;
    ptY[s] = y;
    ptVx[s] = vx;
    ptVy[s] = vy;
    ptLife[s] = life;
    ptMaxLife[s] = life;
    ptSize[s] = size;
    ptKind[s] = kind;
    ptColor[s] = colorArgb;
  }

  void _updateParticles(double dt) {
    for (var i = 0; i < maxParticles; i++) {
      if (ptLife[i] <= 0) continue;
      ptLife[i] -= dt;
      ptX[i] += ptVx[i] * dt;
      ptY[i] += ptVy[i] * dt;
    }
  }

  void _updateCamera(double dt) {
    camX += (headX - camX) * (dt * 7.5).clamp(0.0, 1.0);
    camY += (headY - camY) * (dt * 7.5).clamp(0.0, 1.0);
    // Dynamic zoom out as the snake grows huge!
    final desiredZoom = (1.12 - (lengthCm - 100.0) / 1400.0).clamp(0.64, 1.12);
    camZoom += (desiredZoom - camZoom) * (dt * 2.5).clamp(0.0, 1.0);

    if (shakeIntensity > 0.08) {
      shakeX = (_rng.nextDouble() * 2 - 1) * shakeIntensity;
      shakeY = (_rng.nextDouble() * 2 - 1) * shakeIntensity;
      shakeIntensity *= math.pow(0.03, dt).toDouble();
    } else {
      shakeIntensity = 0;
      shakeX = 0;
      shakeY = 0;
    }
  }

  /// Stress benchmark: 1,000-node giant prehistoric snake + 48 prey + 6 rival
  /// segmented snakes + 8 wildlife predators simulated for 180 frames.
  static Map<String, Object?> runStressBenchmark({int frames = 180}) {
    final mission = SerpentMissionConfig.resolve(mode: 'arena', missionId: 150);
    final engine = SerpentWorldEngine(
      mission: mission,
      species: SnakeSpeciesSpec.resolve('celestial_leviathan'),
      evoLength: 10,
      evoSpeed: 10,
    );
    engine.lengthCm = 3800.0;
    engine.maxAllowedLengthCm = 4600.0;
    engine.nodeCount = 1000;
    for (var i = 0; i < 1000; i++) {
      engine.spineX[i] = engine.headX - i * 1.5;
      engine.spineY[i] = engine.headY + math.sin(i * 0.1) * 8.0;
    }

    final sw = Stopwatch()..start();
    for (var f = 0; f < frames; f++) {
      engine.steerTowardAngle(f * 0.04);
      engine.update(1.0 / 60.0);
    }
    sw.stop();

    final totalMs = sw.elapsedMicroseconds / 1000.0;
    final avgMs = totalMs / frames;
    final projFps = avgMs > 0 ? math.min(999.0, 1000.0 / avgMs) : 999.0;
    return {
      'spineNodes': engine.nodeCount,
      'frames': frames,
      'avgPhysicsMs': double.parse(avgMs.toStringAsFixed(3)),
      'projectedFps': double.parse(projFps.toStringAsFixed(1)),
      'passed60Fps': avgMs < 16.67,
    };
  }
}
