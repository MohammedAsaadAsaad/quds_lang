import 'dart:math' as math;
import 'dart:typed_data';

import 'space_audio.dart';
import 'space_types.dart';

/// High-performance 60/120 FPS fixed-timestep 2.5D Space Combat simulation
/// using zero-allocation typed entity pools and O(1) spatial grid partitioning.
class SpaceCombatEngine {
  SpaceCombatEngine({
    required this.mission,
    required this.ship,
    required this.primaryWeapon,
    required this.secondaryWeapon,
    this.audio,
    this.freeMovement = true,
    this.autoFire = true,
    this.shipUpgradeLvl = 0,
    this.weaponUpgradeLvl = 0,
    this.shieldUpgradeLvl = 0,
    this.armorUpgradeLvl = 0,
    this.engineUpgradeLvl = 0,
    this.energyUpgradeLvl = 0,
    this.droneUpgradeLvl = 0,
    this.specialUpgradeLvl = 0,
    this.techOffense = 0,
    this.techDefense = 0,
    this.techMobility = 0,
    this.techTactical = 0,
    this.graphicsQuality = 'high',
  }) {
    _initSession();
  }

  // Canonical simulation coordinate space (responsive scaling for portrait & landscape!)
  static const double worldW = 420.0;
  static const double worldH = 720.0;
  static const double fixedDt = 1.0 / 60.0;

  static const int maxPlayerBullets = 420;
  static const int maxEnemyBullets = 380;
  static const int maxEnemies = 96;
  static const int maxHazards = 36;
  static const int maxPickups = 48;
  static const int maxParticles = 1100;
  static const int maxBeams = 24;
  static const int maxRings = 24;
  static const int maxDrones = 6;

  // Spatial grid for O(1) enemy collision lookup
  static const int _gridCols = 12;
  static const int _gridRows = 18;
  final Int32List _gridHead = Int32List(_gridCols * _gridRows);
  final Int32List _gridNext = Int32List(maxEnemies);

  SpaceMissionConfig mission;
  SpacecraftSpec ship;
  WeaponSpec primaryWeapon;
  WeaponSpec secondaryWeapon;
  SpaceAudioController? audio;

  bool freeMovement;
  bool autoFire;
  int shipUpgradeLvl;
  int weaponUpgradeLvl;
  int shieldUpgradeLvl;
  int armorUpgradeLvl;
  int engineUpgradeLvl;
  int energyUpgradeLvl;
  int droneUpgradeLvl;
  int specialUpgradeLvl;
  int techOffense;
  int techDefense;
  int techMobility;
  int techTactical;
  String graphicsQuality;

  // Player state
  double playerX = worldW * 0.5;
  double playerY = worldH * 0.84;
  double playerTargetX = worldW * 0.5;
  double playerTargetY = worldH * 0.84;
  double playerTilt = 0.0; // -1..+1 banking angle for 2.5D hull shading
  double playerMaxHp = 120.0;
  double playerHp = 120.0;
  double playerMaxShield = 80.0;
  double playerShield = 80.0;
  double playerArmor = 15.0;
  double playerMaxEnergy = 100.0;
  double playerEnergy = 60.0;
  double playerShieldRegenDelay = 0.0;
  double playerShieldHitTimer = 0.0;
  double playerInvulnTimer = 0.0;
  double playerCloakTimer = 0.0;
  bool manualFiring = false;
  int keyDirX = 0;
  int keyDirY = 0;

  double _primaryCd = 0.0;
  double _secondaryCd = 0.0;
  double _droneCd = 0.0;

  // Active Power-Up Timers (indexed by SpacePowerUpId)
  final Float32List powerTimers = Float32List(SpacePowerUpId.count);

  // Player Bullet Pool (kind: 0=plasma/kinetic, 1=homing missile, 2=rail/pierce, 3=explosive, 4=emp, 5=gravity)
  final Uint8List pbActive = Uint8List(maxPlayerBullets);
  final Uint8List pbKind = Uint8List(maxPlayerBullets);
  final Uint8List pbPierce = Uint8List(maxPlayerBullets);
  final Float32List pbX = Float32List(maxPlayerBullets);
  final Float32List pbY = Float32List(maxPlayerBullets);
  final Float32List pbVx = Float32List(maxPlayerBullets);
  final Float32List pbVy = Float32List(maxPlayerBullets);
  final Float32List pbDmg = Float32List(maxPlayerBullets);
  final Float32List pbRadius = Float32List(maxPlayerBullets);
  final Float32List pbBlast = Float32List(maxPlayerBullets);
  final Int32List pbColor = Int32List(maxPlayerBullets);
  int _pbCursor = 0;
  int activePlayerBullets = 0;

  // Enemy Bullet Pool (kind: 0=orb, 1=lance, 2=homing missile, 3=plasma wave)
  final Uint8List ebActive = Uint8List(maxEnemyBullets);
  final Uint8List ebKind = Uint8List(maxEnemyBullets);
  final Float32List ebX = Float32List(maxEnemyBullets);
  final Float32List ebY = Float32List(maxEnemyBullets);
  final Float32List ebVx = Float32List(maxEnemyBullets);
  final Float32List ebVy = Float32List(maxEnemyBullets);
  final Float32List ebDmg = Float32List(maxEnemyBullets);
  final Float32List ebRadius = Float32List(maxEnemyBullets);
  final Int32List ebColor = Int32List(maxEnemyBullets);
  int _ebCursor = 0;
  int activeEnemyBullets = 0;

  // Enemy Pool
  final Uint8List enActive = Uint8List(maxEnemies);
  final Uint8List enSpecId = Uint8List(maxEnemies);
  final Uint8List enBehavior = Uint8List(maxEnemies);
  final Float32List enX = Float32List(maxEnemies);
  final Float32List enY = Float32List(maxEnemies);
  final Float32List enTargetX = Float32List(maxEnemies);
  final Float32List enTargetY = Float32List(maxEnemies);
  final Float32List enVx = Float32List(maxEnemies);
  final Float32List enVy = Float32List(maxEnemies);
  final Float32List enHp = Float32List(maxEnemies);
  final Float32List enMaxHp = Float32List(maxEnemies);
  final Float32List enShield = Float32List(maxEnemies);
  final Float32List enMaxShield = Float32List(maxEnemies);
  final Float32List enFireCd = Float32List(maxEnemies);
  final Float32List enAge = Float32List(maxEnemies);
  final Float32List enFlash = Float32List(maxEnemies);
  final Float32List enEmpStun = Float32List(maxEnemies);
  final Float32List enCloak = Float32List(maxEnemies);
  int activeEnemies = 0;

  // Destructible Environmental Hazards Pool (asteroids, mines, ice shards, magma rocks)
  final Uint8List hzActive = Uint8List(maxHazards);
  final Uint8List hzStyle = Uint8List(maxHazards); // 0=rock, 1=ice, 2=magma, 3=mine, 4=debris
  final Float32List hzX = Float32List(maxHazards);
  final Float32List hzY = Float32List(maxHazards);
  final Float32List hzVx = Float32List(maxHazards);
  final Float32List hzVy = Float32List(maxHazards);
  final Float32List hzRadius = Float32List(maxHazards);
  final Float32List hzHp = Float32List(maxHazards);
  final Float32List hzAngle = Float32List(maxHazards);
  final Float32List hzSpin = Float32List(maxHazards);
  final Float32List hzFlash = Float32List(maxHazards);
  int _hzCursor = 0;

  // Collectibles & Power-Up Drops Pool (kind: 0=credits, 1=crystal, 2=rareCore, 3=powerup)
  final Uint8List pkActive = Uint8List(maxPickups);
  final Uint8List pkKind = Uint8List(maxPickups);
  final Uint8List pkSubId = Uint8List(maxPickups);
  final Float32List pkX = Float32List(maxPickups);
  final Float32List pkY = Float32List(maxPickups);
  final Float32List pkVy = Float32List(maxPickups);
  int _pkCursor = 0;

  // Particle Pool (kind: 0=metallic debris shard, 1=spark streak, 2=explosion smoke/fireball, 3=thruster glow)
  final Float32List ptX = Float32List(maxParticles);
  final Float32List ptY = Float32List(maxParticles);
  final Float32List ptVx = Float32List(maxParticles);
  final Float32List ptVy = Float32List(maxParticles);
  final Float32List ptLife = Float32List(maxParticles);
  final Float32List ptMaxLife = Float32List(maxParticles);
  final Float32List ptSize = Float32List(maxParticles);
  final Float32List ptAngle = Float32List(maxParticles);
  final Float32List ptSpin = Float32List(maxParticles);
  final Uint8List ptKind = Uint8List(maxParticles);
  final Int32List ptColor = Int32List(maxParticles);
  int _ptCursor = 0;
  int activeParticles = 0;

  // Beams / Chain Lightning / Orbital Strike / Support Link Pool
  // kind: 0=laser beam, 1=chain lightning, 2=orbital strike column, 3=enemy heal/shield tether
  final Uint8List bmKind = Uint8List(maxBeams);
  final Float32List bmX1 = Float32List(maxBeams);
  final Float32List bmY1 = Float32List(maxBeams);
  final Float32List bmX2 = Float32List(maxBeams);
  final Float32List bmY2 = Float32List(maxBeams);
  final Float32List bmWidth = Float32List(maxBeams);
  final Float32List bmLife = Float32List(maxBeams);
  final Float32List bmMaxLife = Float32List(maxBeams);
  final Int32List bmColor = Int32List(maxBeams);
  int _bmCursor = 0;

  // Shockwave Rings Pool
  final Float32List rgX = Float32List(maxRings);
  final Float32List rgY = Float32List(maxRings);
  final Float32List rgRad = Float32List(maxRings);
  final Float32List rgMaxRad = Float32List(maxRings);
  final Float32List rgLife = Float32List(maxRings);
  final Int32List rgColor = Int32List(maxRings);
  int _rgCursor = 0;

  // Multi-Phase Boss State
  bool bossActive = false;
  bool bossDying = false;
  double bossX = worldW * 0.5;
  double bossY = -90.0;
  double bossTargetY = 122.0;
  double bossHp = 0.0;
  double bossMaxHp = 1000.0;
  double bossShield = 0.0;
  double bossMaxShield = 300.0;
  double bossLeftTurretHp = 0.0;
  double bossRightTurretHp = 0.0;
  double bossTurretMaxHp = 250.0;
  int bossPhase = 1; // 1, 2, 3
  double bossEntranceTimer = 0.0;
  double bossDeathTimer = 0.0;
  double bossAttackCd = 1.4;
  double bossReinforceCd = 7.0;
  double bossFlash = 0.0;
  double bossShieldFlash = 0.0;

  // Wave & Session Progression
  int currentWave = 0;
  double _waveDelay = 0.6;
  double _hazardTimer = 1.6;
  int score = 0;
  int creditsEarned = 0;
  int crystalsEarned = 0;
  int rareCoresEarned = 0;
  int enemiesDefeated = 0;
  int bossesDefeated = 0;
  int combo = 0;
  int maxCombo = 0;
  double _comboTimer = 0.0;
  double elapsedSec = 0.0;
  double scrollOffset = 0.0;
  bool paused = false;
  bool victory = false;
  bool defeated = false;

  // Camera shake
  double shakeIntensity = 0.0;
  double shakeX = 0.0;
  double shakeY = 0.0;

  // Timing & telemetry
  double _accum = 0.0;
  double lastPhysicsMs = 0.0;
  late math.Random _rng;

  int get activeDroneCount {
    final base = droneUpgradeLvl > 0 ? (1 + (droneUpgradeLvl ~/ 4)).clamp(1, 3) : 0;
    final fromWeapon =
        (secondaryWeapon.archetype == WeaponArchetype.drone ||
                secondaryWeapon.archetype == WeaponArchetype.turret)
            ? 2
            : 0;
    final fromPower = powerTimers[SpacePowerUpId.companionDrones] > 0 ? 2 : 0;
    final fromTech = techTactical >= 2 ? 1 : 0;
    return (base + fromWeapon + fromPower + fromTech).clamp(0, maxDrones);
  }

  void _initSession() {
    _rng = math.Random(mission.seed);

    final hpMult = 1.0 + shipUpgradeLvl * 0.12 + techDefense * 0.08;
    final shMult = 1.0 + shieldUpgradeLvl * 0.15 + techDefense * 0.10;
    final arBonus = armorUpgradeLvl * 4.0 + techDefense * 3.0;
    final enMult = 1.0 + energyUpgradeLvl * 0.12 + techTactical * 0.08;

    playerMaxHp = (ship.maxHealth * hpMult) * (mission.hardcore ? 0.65 : 1.0);
    playerHp = playerMaxHp;
    playerMaxShield = (ship.maxShield * shMult) * (mission.hardcore ? 0.70 : 1.0);
    playerShield = playerMaxShield;
    playerArmor = ship.armor + arBonus;
    playerMaxEnergy = ship.maxEnergy * enMult;
    playerEnergy = playerMaxEnergy * 0.55;

    playerX = worldW * 0.5;
    playerY = worldH * 0.84;
    playerTargetX = playerX;
    playerTargetY = playerY;
    playerTilt = 0.0;
    playerInvulnTimer = 1.2;
    playerCloakTimer = 0.0;
    playerShieldHitTimer = 0.0;

    pbActive.fillRange(0, maxPlayerBullets, 0);
    ebActive.fillRange(0, maxEnemyBullets, 0);
    enActive.fillRange(0, maxEnemies, 0);
    hzActive.fillRange(0, maxHazards, 0);
    pkActive.fillRange(0, maxPickups, 0);
    ptLife.fillRange(0, maxParticles, 0);
    bmLife.fillRange(0, maxBeams, 0);
    rgLife.fillRange(0, maxRings, 0);
    powerTimers.fillRange(0, SpacePowerUpId.count, 0);

    bossActive = false;
    bossDying = false;
    bossEntranceTimer = 0.0;
    bossDeathTimer = 0.0;

    currentWave = 0;
    _waveDelay = 0.5;
    _hazardTimer = 1.4;
    score = 0;
    creditsEarned = 0;
    crystalsEarned = 0;
    rareCoresEarned = 0;
    enemiesDefeated = 0;
    bossesDefeated = 0;
    combo = 0;
    maxCombo = 0;
    elapsedSec = 0.0;
    scrollOffset = 0.0;
    paused = false;
    victory = false;
    defeated = false;
    shakeIntensity = 0.0;

    // Immediately spawn wave 1 (or boss in Boss Rush) so combat begins crisply!
    if (mission.mode == 'boss_rush' && mission.bossSpec != null) {
      currentWave = 1;
      _spawnBoss(mission.bossSpec!);
    } else {
      _spawnNextWave();
    }
  }

  void setTargetPosition(double wx, double wy) {
    playerTargetX = wx.clamp(24.0, worldW - 24.0);
    if (freeMovement) {
      playerTargetY = wy.clamp(worldH * 0.24, worldH - 42.0);
    } else {
      playerTargetY = worldH * 0.85;
    }
  }

  /// Activates the spacecraft's Special Ability when Energy is full (or forced in training).
  bool triggerSpecialAbility({bool free = false}) {
    if (paused || victory || defeated) return false;
    if (!free && playerEnergy < playerMaxEnergy * 0.99) return false;
    if (!free) playerEnergy = 0.0;

    audio?.playSpecialAbility();
    shakeIntensity = math.min(11.0, shakeIntensity + 5.5);

    switch (ship.specialId) {
      case 'aegis_dome':
        playerShield = playerMaxShield;
        powerTimers[SpacePowerUpId.invincibility] = 5.5 + specialUpgradeLvl * 0.4;
        _spawnRing(playerX, playerY, 95.0, 0xFF38BDF8);
        break;
      case 'stealth_cloak':
        playerCloakTimer = 5.5 + specialUpgradeLvl * 0.4;
        powerTimers[SpacePowerUpId.damageMult] = 6.0;
        _spawnRing(playerX, playerY, 80.0, 0xFFA855F7);
        break;
      case 'chrono_dilate':
        powerTimers[SpacePowerUpId.timeSlow] = 6.5 + specialUpgradeLvl * 0.4;
        powerTimers[SpacePowerUpId.rapidFire] = 6.5;
        _spawnRing(playerX, playerY, 150.0, 0xFF818CF8);
        break;
      case 'emp_pulse':
        _triggerAreaBlast(playerX, playerY, 320.0, 95.0 + specialUpgradeLvl * 18.0, emp: true);
        _spawnRing(playerX, playerY, 260.0, 0xFF60A5FA);
        break;
      case 'drone_swarm':
        powerTimers[SpacePowerUpId.companionDrones] = 12.0 + specialUpgradeLvl * 0.8;
        powerTimers[SpacePowerUpId.missileBarrage] = 6.0;
        _spawnRing(playerX, playerY, 90.0, 0xFF34D399);
        break;
      case 'orbital_hammer':
      case 'hyperion_apocalypse':
        final cols = ship.specialId == 'hyperion_apocalypse' ? 4 : 3;
        for (var k = 0; k < cols; k++) {
          final bx = worldW * (k + 1) / (cols + 1);
          _fireOrbitalColumn(bx, 180.0 + specialUpgradeLvl * 28.0, 0xFF00F5FF);
        }
        if (ship.specialId == 'hyperion_apocalypse') {
          powerTimers[SpacePowerUpId.superWeapon] = 7.0;
          powerTimers[SpacePowerUpId.invincibility] = 3.5;
        }
        break;
      case 'nova_detonation':
      case 'gravity_collapse':
        _triggerAreaBlast(worldW * 0.5, worldH * 0.36, 360.0, 190.0 + specialUpgradeLvl * 28.0, emp: false);
        _spawnRing(worldW * 0.5, worldH * 0.36, 260.0, 0xFFF97316);
        _spawnRing(worldW * 0.5, worldH * 0.36, 170.0, 0xFFFACC15);
        break;
      default:
        // overdrive_barrage / phase_overclock
        powerTimers[SpacePowerUpId.tripleShot] = 8.0 + specialUpgradeLvl * 0.5;
        powerTimers[SpacePowerUpId.rapidFire] = 8.0 + specialUpgradeLvl * 0.5;
        powerTimers[SpacePowerUpId.missileBarrage] = 5.0;
        _spawnRing(playerX, playerY, 105.0, 0xFF38BDF8);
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
    final timeScale = powerTimers[SpacePowerUpId.timeSlow] > 0 ? 0.48 : 1.0;
    final enemyDt = dt * timeScale;
    scrollOffset += (74.0 + engineUpgradeLvl * 3.5) * enemyDt;

    // Time Attack deadline check
    if (mission.timeLimitSec > 0 && elapsedSec >= mission.timeLimitSec) {
      defeated = true;
      audio?.playDefeat();
      return;
    }

    // Combo decay & power-up timers
    if (_comboTimer > 0) {
      _comboTimer -= dt;
      if (_comboTimer <= 0) combo = 0;
    }
    for (var i = 0; i < SpacePowerUpId.count; i++) {
      if (powerTimers[i] > 0) {
        powerTimers[i] = math.max(0.0, powerTimers[i] - dt);
      }
    }
    if (playerInvulnTimer > 0) playerInvulnTimer = math.max(0.0, playerInvulnTimer - dt);
    if (playerCloakTimer > 0) playerCloakTimer = math.max(0.0, playerCloakTimer - dt);
    if (playerShieldHitTimer > 0) playerShieldHitTimer = math.max(0.0, playerShieldHitTimer - dt * 3.4);

    // Shield & Energy regeneration
    if (playerShieldRegenDelay > 0) {
      playerShieldRegenDelay -= dt;
    } else if (playerShield < playerMaxShield) {
      final rate = (9.5 + shieldUpgradeLvl * 1.8 + techDefense * 1.5);
      playerShield = math.min(playerMaxShield, playerShield + rate * dt);
    }
    final energyRate = (7.5 + energyUpgradeLvl * 1.4 + techTactical * 1.0) *
        (powerTimers[SpacePowerUpId.energyRegen] > 0 ? 3.2 : 1.0);
    playerEnergy = math.min(playerMaxEnergy, playerEnergy + energyRate * dt);

    // 1. Player movement & banking tilt
    _updatePlayer(dt);

    // 2. Player weapons + drones + turrets
    _updatePlayerWeapons(dt);

    // 3. Wave manager & Environmental hazards
    _updateWavesAndHazards(enemyDt);

    // 4. Update enemies & spatial grid
    _updateEnemies(enemyDt);
    _rebuildEnemySpatialGrid();

    // 5. Update boss (entrance, phases, attacks, dying sequence)
    if (bossActive || bossDying) {
      _updateBoss(enemyDt);
    }

    // 6. Update bullets & O(1) spatial collisions
    _updatePlayerBullets(dt);
    _updateEnemyBullets(enemyDt);
    _updateHazards(enemyDt);

    // 7. Pickups, particles, beams, rings, shake
    _updatePickups(dt);
    _updateParticles(dt);
    _updateBeamsAndRings(dt);
    _updateShake(dt);
  }

  void _updatePlayer(double dt) {
    final speed = (ship.moveSpeed + engineUpgradeLvl * 14.0 + techMobility * 16.0);
    if (keyDirX != 0 || keyDirY != 0) {
      playerTargetX = (playerX + keyDirX * speed * dt).clamp(24.0, worldW - 24.0);
      if (freeMovement) {
        playerTargetY = (playerY + keyDirY * speed * dt).clamp(worldH * 0.24, worldH - 42.0);
      }
    }
    if (!freeMovement) {
      playerTargetY = worldH * 0.85;
    }

    final prevX = playerX;
    final lerpK = (12.0 + ship.maneuverability * 10.0) * dt;
    playerX += (playerTargetX - playerX) * lerpK.clamp(0.0, 1.0);
    playerY += (playerTargetY - playerY) * lerpK.clamp(0.0, 1.0);

    // Environmental wind / gravity drift subtle pull
    if (mission.region.hazardType == 'gravity') {
      final pull = math.sin(elapsedSec * 1.1) * 18.0 * dt;
      playerX = (playerX + pull).clamp(24.0, worldW - 24.0);
    } else if (mission.region.hazardType == 'wind') {
      final gust = math.sin(elapsedSec * 1.8) * 22.0 * dt;
      playerX = (playerX + gust).clamp(24.0, worldW - 24.0);
    }

    final vx = (playerX - prevX) / dt;
    final targetTilt = (vx / 260.0).clamp(-1.0, 1.0);
    playerTilt += (targetTilt - playerTilt) * (dt * 12.0).clamp(0.0, 1.0);

    // Subtle engine thruster exhaust plume particles
    if (graphicsQuality != 'low' && _rng.nextInt(100) < (graphicsQuality == 'ultra' ? 85 : 55)) {
      _spawnParticle(
        playerX + (_rng.nextDouble() - 0.5) * 10.0,
        playerY + 20.0,
        (_rng.nextDouble() - 0.5) * 18.0,
        110.0 + _rng.nextDouble() * 80.0,
        0.16,
        3.2,
        ship.thrusterColor.toARGB32(),
        kind: 3,
      );
    }
  }

  void _updatePlayerWeapons(double dt) {
    final firing = autoFire || manualFiring;
    final rateMult = ship.fireRateMult *
        (1.0 + weaponUpgradeLvl * 0.04 + techOffense * 0.05) *
        (powerTimers[SpacePowerUpId.rapidFire] > 0 ? 1.65 : 1.0) *
        (powerTimers[SpacePowerUpId.superWeapon] > 0 ? 1.35 : 1.0);

    _primaryCd -= dt * rateMult;
    _secondaryCd -= dt * rateMult;
    _droneCd -= dt * rateMult;

    if (firing && _primaryCd <= 0) {
      _fireWeapon(primaryWeapon, isSecondary: false);
      _primaryCd = primaryWeapon.cooldown;
    }

    if (firing && _secondaryCd <= 0) {
      if (secondaryWeapon.archetype != WeaponArchetype.drone &&
          secondaryWeapon.archetype != WeaponArchetype.turret) {
        _fireWeapon(secondaryWeapon, isSecondary: true);
      }
      if (powerTimers[SpacePowerUpId.missileBarrage] > 0) {
        _fireWeapon(WeaponSpec.resolve('seeker_micro'), isSecondary: true);
      }
      _secondaryCd = secondaryWeapon.cooldown;
    }

    // Companion Drones & Defensive Turrets auto-fire
    final drones = activeDroneCount;
    if (drones > 0 && _droneCd <= 0 && (firing || activeEnemies > 0 || bossActive)) {
      _droneCd = math.max(0.18, 0.34 - droneUpgradeLvl * 0.015);
      final dmg = (14.0 + droneUpgradeLvl * 3.0 + techTactical * 2.5) * _damageMultiplier();
      for (var d = 0; d < drones; d++) {
        final pos = dronePosition(d, drones);
        _spawnPlayerBullet(
          x: pos.$1,
          y: pos.$2 - 8,
          vx: 0,
          vy: -820,
          dmg: dmg,
          radius: 3.4,
          colorArgb: 0xFF34D399,
          kind: 0,
          pierce: 0,
          blast: 0,
        );
      }
    }
  }

  (double, double) dronePosition(int idx, int total) {
    final ang = elapsedSec * 2.6 + (idx * math.pi * 2.0 / math.max(1, total));
    final rx = 38.0 + (idx % 2) * 8.0;
    final ry = 18.0;
    return (playerX + math.cos(ang) * rx, playerY + math.sin(ang) * ry - 4.0);
  }

  double _damageMultiplier() {
    var m = ship.damageMult * (1.0 + weaponUpgradeLvl * 0.12 + techOffense * 0.09);
    if (powerTimers[SpacePowerUpId.damageMult] > 0) m *= 1.75;
    if (powerTimers[SpacePowerUpId.superWeapon] > 0) m *= 2.0;
    return m;
  }

  void _fireWeapon(WeaponSpec w, {required bool isSecondary}) {
    audio?.playWeaponFire(w.archetype);
    final isSuper = powerTimers[SpacePowerUpId.superWeapon] > 0;
    final isTriple = powerTimers[SpacePowerUpId.tripleShot] > 0;
    final dmgBase = w.damage * _damageMultiplier();
    final col = isSuper ? 0xFF00F5FF : w.color.toARGB32();

    // Special instant-beam / orbital / chain-lightning weapons
    if (w.archetype == WeaponArchetype.laser) {
      final beams = w.burstCount + (isTriple && !isSecondary ? 2 : 0);
      for (var b = 0; b < beams; b++) {
        final offset = beams == 1 ? 0.0 : ((b / (beams - 1)) - 0.5) * 26.0;
        _fireInstantLaser(playerX + offset, playerY - 22, dmgBase, w.pierce + 2, col);
      }
      return;
    }

    if (w.archetype == WeaponArchetype.chainLightning) {
      _fireChainLightning(playerX, playerY - 22, dmgBase, w.pierce + 2, col);
      return;
    }

    if (w.archetype == WeaponArchetype.orbitalStrike) {
      for (var k = 0; k < w.burstCount; k++) {
        final target = _findNearestEnemy(playerX, playerY - 120);
        final tx = target != null
            ? target.$1
            : (worldW * 0.25 + _rng.nextDouble() * worldW * 0.5);
        _fireOrbitalColumn(tx, dmgBase, col);
      }
      return;
    }

    int count = w.burstCount;
    double spread = w.spreadRad;
    if (isTriple && !isSecondary) {
      count = math.max(count + 2, 3);
      spread = math.max(spread, 0.28);
    }
    if (isSuper && !isSecondary) {
      count += 2;
      spread = math.max(spread, 0.34);
    }

    int kind = 0;
    if (w.archetype == WeaponArchetype.homingMissile ||
        w.archetype == WeaponArchetype.guidedRocket) {
      kind = 1;
    } else if (w.archetype == WeaponArchetype.railgun) {
      kind = 2;
    } else if (w.archetype == WeaponArchetype.explosive) {
      kind = 3;
    } else if (w.archetype == WeaponArchetype.emp) {
      kind = 4;
    } else if (w.archetype == WeaponArchetype.gravity) {
      kind = 5;
    }

    final rad = kind == 2
        ? 4.0
        : (kind == 3 || kind == 4 || kind == 5 ? 6.2 : 4.2);

    for (var i = 0; i < count; i++) {
      final frac = count == 1 ? 0.0 : (i / (count - 1)) - 0.5;
      final ang = -math.pi * 0.5 + frac * spread;
      final lateral = count == 1 ? 0.0 : frac * 22.0;
      _spawnPlayerBullet(
        x: playerX + lateral,
        y: playerY - 18.0,
        vx: math.cos(ang) * w.projectileSpeed,
        vy: math.sin(ang) * w.projectileSpeed,
        dmg: dmgBase,
        radius: rad,
        colorArgb: col,
        kind: kind,
        pierce: w.pierce + (isSuper ? 2 : 0),
        blast: w.blastRadius,
      );
    }
  }

  void _fireInstantLaser(double x, double y, double dmg, int maxHits, int col) {
    _spawnBeam(x, y, x, 8.0, 5.5, 0.12, col, kind: 0);
    var hits = 0;
    for (var i = 0; i < maxEnemies && hits < maxHits; i++) {
      if (enActive[i] == 0) continue;
      final spec = EnemySpec.catalog[enSpecId[i]];
      if ((enX[i] - x).abs() <= spec.radius + 9.0 && enY[i] < y) {
        _damageEnemy(i, dmg, 'beam');
        hits++;
      }
    }
    if (bossActive && !bossDying && (bossX - x).abs() <= 72.0) {
      _damageBossAt(x, bossY, dmg, 'beam');
    }
  }

  void _fireChainLightning(double startX, double startY, double dmg, int jumps, int col) {
    var cx = startX;
    var cy = startY;
    final hit = <int>{};
    for (var j = 0; j < jumps; j++) {
      var bestIdx = -1;
      var bestD = 260.0 * 260.0;
      for (var i = 0; i < maxEnemies; i++) {
        if (enActive[i] == 0 || hit.contains(i)) continue;
        final dx = enX[i] - cx;
        final dy = enY[i] - cy;
        final dSq = dx * dx + dy * dy;
        if (dSq < bestD) {
          bestD = dSq;
          bestIdx = i;
        }
      }
      if (bestIdx != -1) {
        hit.add(bestIdx);
        _spawnBeam(cx, cy, enX[bestIdx], enY[bestIdx], 3.2, 0.16, col, kind: 1);
        _damageEnemy(bestIdx, dmg * (1.0 - j * 0.12), 'ion');
        cx = enX[bestIdx];
        cy = enY[bestIdx];
      } else if (bossActive && !bossDying && j == 0) {
        _spawnBeam(cx, cy, bossX, bossY, 4.0, 0.16, col, kind: 1);
        _damageBossAt(bossX, bossY, dmg, 'ion');
        break;
      } else {
        break;
      }
    }
  }

  void _fireOrbitalColumn(double x, double dmg, int col) {
    _spawnBeam(x, 0, x, worldH, 32.0, 0.36, col, kind: 2);
    _spawnRing(x, worldH * 0.45, 76.0, col);
    shakeIntensity = math.min(10.0, shakeIntensity + 3.5);
    for (var i = 0; i < maxEnemies; i++) {
      if (enActive[i] == 0) continue;
      if ((enX[i] - x).abs() <= 46.0) {
        _damageEnemy(i, dmg, 'beam');
      }
    }
    if (bossActive && !bossDying && (bossX - x).abs() <= 84.0) {
      _damageBossAt(x, bossY, dmg, 'beam');
    }
  }

  void _updateWavesAndHazards(double dt) {
    // Environmental hazards spawning
    _hazardTimer -= dt;
    if (_hazardTimer <= 0 && !bossDying) {
      _hazardTimer = math.max(1.2, 3.0 - mission.difficultyScale * 0.35);
      _spawnEnvironmentalHazard();
    }

    if (bossActive || bossDying) return;

    if (activeEnemies <= 0) {
      _waveDelay -= dt;
      if (_waveDelay <= 0) {
        if (mission.mode != 'endless' && currentWave >= mission.waveCount) {
          if (mission.hasBoss && mission.bossSpec != null && bossesDefeated == 0) {
            _spawnBoss(mission.bossSpec!);
          } else {
            _completeMission();
          }
        } else {
          if (mission.mode == 'endless' && currentWave > 0 && currentWave % 4 == 0) {
            final bSpec = BossSpec.resolve(((currentWave ~/ 4 - 1) % 20) + 1);
            _spawnBoss(bSpec);
          } else {
            _spawnNextWave();
          }
        }
      }
    }
  }

  void _spawnNextWave() {
    currentWave++;
    _waveDelay = 1.1;

    final diff = mission.difficultyScale + (currentWave - 1) * 0.10;
    final count = (5 + currentWave + (mission.region.index ~/ 3)).clamp(5, 16);
    final formation = (currentWave + mission.missionId) % 5;

    // Pick unlocked enemy archetypes based on region & wave
    final maxRolePool = (6 + mission.region.index * 2).clamp(6, EnemySpec.catalog.length);

    for (var k = 0; k < count; k++) {
      final specIdx = _rng.nextInt(maxRolePool);
      double tx;
      double ty;
      if (formation == 0) {
        // V-Wedge formation
        final mid = (count - 1) * 0.5;
        final off = k - mid;
        tx = worldW * 0.5 + off * (310.0 / math.max(4, count));
        ty = 85.0 + off.abs() * 24.0;
      } else if (formation == 1) {
        // Sweeping Arc
        final frac = count == 1 ? 0.5 : k / (count - 1);
        final a = math.pi * (0.15 + frac * 0.70);
        tx = worldW * 0.5 - math.cos(a) * 165.0;
        ty = 72.0 + math.sin(a) * 115.0;
      } else if (formation == 2) {
        // Twin Flank columns
        final left = k.isEven;
        final row = k ~/ 2;
        tx = left ? (72.0 + (row % 2) * 42.0) : (worldW - 72.0 - (row % 2) * 42.0);
        ty = 75.0 + row * 40.0;
      } else if (formation == 3) {
        // Tactical Phalanx
        final cols = 5;
        final c = k % cols;
        final r = k ~/ cols;
        tx = 64.0 + c * 73.0;
        ty = 78.0 + r * 52.0;
      } else {
        // Spiral Stagger
        tx = 52.0 + _rng.nextDouble() * (worldW - 104.0);
        ty = 72.0 + _rng.nextDouble() * 175.0;
      }
      _spawnEnemy(
        specId: specIdx,
        startX: tx + (_rng.nextDouble() - 0.5) * 90.0,
        startY: -32.0 - k * 28.0,
        targetX: tx.clamp(34.0, worldW - 34.0),
        targetY: ty.clamp(68.0, 290.0),
        diffScale: diff,
      );
    }
  }

  void _spawnEnemy({
    required int specId,
    required double startX,
    required double startY,
    required double targetX,
    required double targetY,
    required double diffScale,
  }) {
    for (var i = 0; i < maxEnemies; i++) {
      if (enActive[i] == 0) {
        final spec = EnemySpec.catalog[specId % EnemySpec.catalog.length];
        enActive[i] = 1;
        enSpecId[i] = spec.id;
        enBehavior[i] = spec.role;
        enX[i] = startX;
        enY[i] = startY;
        enTargetX[i] = targetX;
        enTargetY[i] = targetY;
        enVx[i] = 0;
        enVy[i] = spec.speed;
        enMaxHp[i] = spec.hp * diffScale;
        enHp[i] = enMaxHp[i];
        enMaxShield[i] = spec.shield * diffScale;
        enShield[i] = enMaxShield[i];
        enFireCd[i] = 0.7 + _rng.nextDouble() * spec.fireInterval;
        enAge[i] = 0;
        enFlash[i] = 0;
        enEmpStun[i] = 0;
        enCloak[i] = 0;
        activeEnemies++;
        return;
      }
    }
  }

  void _spawnBoss(BossSpec spec) {
    bossActive = true;
    bossDying = false;
    final scale = 1.0 + (mission.elite ? 0.35 : 0.0) + (mission.hardcore ? 0.45 : 0.0);
    bossX = worldW * 0.5;
    bossY = -95.0;
    bossTargetY = 122.0;
    bossMaxHp = spec.coreHp * scale;
    bossHp = bossMaxHp;
    bossMaxShield = spec.shieldHp * scale;
    bossShield = bossMaxShield;
    bossTurretMaxHp = spec.turretHp * scale;
    bossLeftTurretHp = bossTurretMaxHp;
    bossRightTurretHp = bossTurretMaxHp;
    bossPhase = 1;
    bossEntranceTimer = 2.4;
    bossDeathTimer = 0.0;
    bossAttackCd = 1.6;
    bossReinforceCd = 7.5;
    bossFlash = 0.0;
    bossShieldFlash = 0.0;
    audio?.playBossWarning();
  }

  void _spawnEnvironmentalHazard() {
    final slot = _hzCursor;
    _hzCursor = (_hzCursor + 1) % maxHazards;
    final hType = mission.region.hazardType;
    int style = 0;
    if (hType == 'ice') {
      style = 1;
    } else if (hType == 'magma' || hType == 'meteor') {
      style = 2;
    } else if (hType == 'mines') {
      style = 3;
    } else if (hType == 'debris' || hType == 'relic_beam') {
      style = 4;
    }
    hzActive[slot] = 1;
    hzStyle[slot] = style;
    hzX[slot] = 32.0 + _rng.nextDouble() * (worldW - 64.0);
    hzY[slot] = -28.0;
    hzVx[slot] = (_rng.nextDouble() - 0.5) * 44.0;
    hzVy[slot] = 72.0 + _rng.nextDouble() * 68.0;
    hzRadius[slot] = 12.0 + _rng.nextDouble() * 11.0;
    hzHp[slot] = (32.0 + hzRadius[slot] * 1.8) * mission.difficultyScale;
    hzAngle[slot] = _rng.nextDouble() * math.pi * 2.0;
    hzSpin[slot] = (_rng.nextDouble() - 0.5) * 3.4;
    hzFlash[slot] = 0;
  }

  void _updateEnemies(double dt) {
    var count = 0;
    for (var i = 0; i < maxEnemies; i++) {
      if (enActive[i] == 0) continue;
      count++;
      final spec = EnemySpec.catalog[enSpecId[i]];
      enAge[i] += dt;
      if (enFlash[i] > 0) enFlash[i] = math.max(0.0, enFlash[i] - dt * 6.0);
      if (enEmpStun[i] > 0) {
        enEmpStun[i] = math.max(0.0, enEmpStun[i] - dt);
        continue; // Stunned by EMP!
      }

      final role = enBehavior[i];

      // Stealth cloaking oscillation
      if (role == EnemyRole.stealth) {
        final phase = math.sin(enAge[i] * 1.7 + i);
        enCloak[i] = phase > 0.25 ? 0.72 : 0.0;
      }

      // Movement AI
      if (role == EnemyRole.kamikaze && enAge[i] > 0.7) {
        final dx = playerX - enX[i];
        final dy = playerY - enY[i];
        final dist = math.sqrt(dx * dx + dy * dy);
        if (dist > 1.0) {
          enVx[i] = (dx / dist) * spec.speed;
          enVy[i] = (dy / dist) * spec.speed;
        }
        enX[i] += enVx[i] * dt;
        enY[i] += enVy[i] * dt;
      } else {
        final sway = math.sin(enAge[i] * 1.9 + i * 0.7) * 28.0;
        final gx = (enTargetX[i] + sway).clamp(26.0, worldW - 26.0);
        final gy = enTargetY[i] + math.cos(enAge[i] * 1.2 + i) * 14.0;
        enX[i] += (gx - enX[i]) * (dt * 2.4).clamp(0.0, 1.0);
        enY[i] += (gy - enY[i]) * (dt * 2.4).clamp(0.0, 1.0);

        // Occasional coordinated diving attack for fighters
        if ((role == EnemyRole.scout || role == EnemyRole.attackFighter || role == EnemyRole.alienBio) &&
            enAge[i] > 5.5 + (i % 4) * 1.6) {
          enY[i] += spec.speed * 0.85 * dt;
        }
      }

      if (enY[i] > worldH + 40) {
        enActive[i] = 0;
        count--;
        continue;
      }

      // Ramming collision with player spacecraft
      final pdx = enX[i] - playerX;
      final pdy = enY[i] - playerY;
      final hitR = spec.radius + 16.0;
      if (pdx * pdx + pdy * pdy <= hitR * hitR) {
        _damagePlayer(role == EnemyRole.kamikaze ? 34.0 : 22.0);
        _killEnemy(i);
        count--;
        continue;
      }

      // Role-specific combat & support behaviors
      enFireCd[i] -= dt;
      if (enFireCd[i] <= 0 && enY[i] > 18.0 && enY[i] < worldH * 0.78) {
        enFireCd[i] = spec.fireInterval * (0.85 + _rng.nextDouble() * 0.35);
        _enemyAct(i, spec);
      }
    }
    activeEnemies = count;
  }

  void _enemyAct(int idx, EnemySpec spec) {
    final ex = enX[idx];
    final ey = enY[idx];
    final role = spec.role;

    if (role == EnemyRole.repairShip) {
      // Repair nearest damaged ally!
      for (var j = 0; j < maxEnemies; j++) {
        if (enActive[j] == 0 || j == idx) continue;
        if (enHp[j] < enMaxHp[j]) {
          enHp[j] = math.min(enMaxHp[j], enHp[j] + enMaxHp[j] * 0.22);
          _spawnBeam(ex, ey, enX[j], enY[j], 2.5, 0.35, 0xFF4ADE80, kind: 3);
          return;
        }
      }
    } else if (role == EnemyRole.shieldGen) {
      // Project energy shields to nearby allies!
      for (var j = 0; j < maxEnemies; j++) {
        if (enActive[j] == 0 || j == idx) continue;
        if (enMaxShield[j] > 0 && enShield[j] < enMaxShield[j]) {
          enShield[j] = math.min(enMaxShield[j], enShield[j] + 40.0);
          _spawnBeam(ex, ey, enX[j], enY[j], 2.6, 0.35, 0xFF38BDF8, kind: 3);
          return;
        }
      }
    } else if (role == EnemyRole.carrier && activeEnemies < 20) {
      _spawnEnemy(
        specId: 6, // Kamikaze drone
        startX: ex,
        startY: ey + 18,
        targetX: ex + (_rng.nextDouble() - 0.5) * 80,
        targetY: ey + 80,
        diffScale: mission.difficultyScale * 0.75,
      );
      return;
    }

    // Standard aimed or spread projectiles
    final dx = playerX - ex;
    final dy = playerY - ey;
    final aim = math.atan2(dy, dx);
    final spd = (175.0 + mission.difficultyScale * 26.0).clamp(165.0, 310.0);
    final dmg = 11.0 + mission.difficultyScale * 3.5;

    if (role == EnemyRole.missileLauncher) {
      _spawnEnemyBullet(ex, ey + 14, math.cos(aim) * spd * 0.85, math.sin(aim) * spd * 0.85, dmg * 1.3, 5.2, 0xFFFB7185, kind: 2);
    } else if (role == EnemyRole.battleship || role == EnemyRole.eliteCommander) {
      for (var s = -2; s <= 2; s++) {
        final a = aim + s * 0.22;
        _spawnEnemyBullet(ex, ey + 16, math.cos(a) * spd, math.sin(a) * spd, dmg * 1.15, 4.8, spec.accentColor.toARGB32(), kind: 1);
      }
    } else if (role == EnemyRole.armored || role == EnemyRole.alienBio) {
      for (var s = -1; s <= 1; s++) {
        final a = aim + s * 0.26;
        _spawnEnemyBullet(ex, ey + 14, math.cos(a) * spd, math.sin(a) * spd, dmg, 4.4, spec.accentColor.toARGB32(), kind: 0);
      }
    } else {
      _spawnEnemyBullet(ex, ey + 12, math.cos(aim) * spd, math.sin(aim) * spd, dmg, 4.0, spec.accentColor.toARGB32(), kind: 0);
    }
  }

  void _updateBoss(double dt) {
    final spec = mission.bossSpec ?? BossSpec.resolve(1);
    if (bossFlash > 0) bossFlash = math.max(0.0, bossFlash - dt * 6.0);
    if (bossShieldFlash > 0) bossShieldFlash = math.max(0.0, bossShieldFlash - dt * 4.5);

    if (bossDying) {
      bossDeathTimer -= dt;
      shakeIntensity = math.max(shakeIntensity, 5.5);
      if (_rng.nextInt(100) < 42) {
        final ex = bossX + (_rng.nextDouble() - 0.5) * 140.0;
        final ey = bossY + (_rng.nextDouble() - 0.5) * 75.0;
        _spawnExplosionFX(ex, ey, spec.accentColor.toARGB32(), large: true);
        audio?.playEnemyExplosion(boss: true);
      }
      if (bossDeathTimer <= 0) {
        bossDying = false;
        bossActive = false;
        bossesDefeated++;
        score += 2500 + spec.id * 350;
        creditsEarned += spec.rewardCredits;
        crystalsEarned += spec.rewardCrystals;
        rareCoresEarned += 1 + (spec.id ~/ 5);
        _spawnRing(bossX, bossY, 210.0, 0xFFFACC15);
        _spawnRing(bossX, bossY, 140.0, spec.accentColor.toARGB32());
        if (mission.mode == 'endless') {
          _waveDelay = 2.0;
        } else {
          _completeMission();
        }
      }
      return;
    }

    // Cinematic entrance glide
    if (bossEntranceTimer > 0) {
      bossEntranceTimer = math.max(0.0, bossEntranceTimer - dt);
      bossY += (bossTargetY - bossY) * (dt * 2.6).clamp(0.0, 1.0);
      return;
    }

    // Phase transitions (1 -> 2 -> 3)
    final hpFrac = bossHp / bossMaxHp;
    final nextPhase = hpFrac > 0.66 ? 1 : (hpFrac > 0.33 ? 2 : 3);
    if (nextPhase != bossPhase) {
      bossPhase = nextPhase;
      bossShield = bossMaxShield * (bossPhase == 2 ? 0.55 : 0.75);
      _spawnRing(bossX, bossY, 150.0, spec.accentColor.toARGB32());
      shakeIntensity = math.min(10.0, shakeIntensity + 5.0);
      audio?.playBossWarning();
    }

    // Boss horizontal patrol weave
    final weaveSpd = 0.75 + bossPhase * 0.32;
    bossX = worldW * 0.5 + math.sin(elapsedSec * weaveSpd) * 115.0;
    bossY = bossTargetY + math.cos(elapsedSec * 1.3) * 18.0;

    // Evolving attack patterns based on phase & surviving destructible turrets
    bossAttackCd -= dt;
    if (bossAttackCd <= 0) {
      bossAttackCd = (1.35 - bossPhase * 0.24).clamp(0.55, 1.4);
      final spd = 190.0 + bossPhase * 32.0;
      final dmg = 14.0 + spec.id * 1.1;
      final col = spec.accentColor.toARGB32();

      // Left & Right Turret fire (stopped if player destroys the turrets!)
      if (bossLeftTurretHp > 0) {
        final aim = math.atan2(playerY - bossY, playerX - (bossX - 52));
        _spawnEnemyBullet(bossX - 52, bossY + 24, math.cos(aim) * spd, math.sin(aim) * spd, dmg, 4.8, col, kind: 1);
      }
      if (bossRightTurretHp > 0) {
        final aim = math.atan2(playerY - bossY, playerX - (bossX + 52));
        _spawnEnemyBullet(bossX + 52, bossY + 24, math.cos(aim) * spd, math.sin(aim) * spd, dmg, 4.8, col, kind: 1);
      }

      // Central core pattern
      if (bossPhase == 1) {
        for (var k = -2; k <= 2; k++) {
          final a = math.pi * 0.5 + k * 0.24;
          _spawnEnemyBullet(bossX, bossY + 34, math.cos(a) * spd, math.sin(a) * spd, dmg, 5.2, col, kind: 0);
        }
      } else if (bossPhase == 2) {
        final rays = 9;
        final rot = elapsedSec * 1.8;
        for (var k = 0; k < rays; k++) {
          final a = rot + k * (math.pi * 2 / rays);
          _spawnEnemyBullet(bossX, bossY + 20, math.cos(a) * spd * 0.9, math.sin(a) * spd * 0.9, dmg, 4.8, 0xFFFACC15, kind: 3);
        }
      } else {
        // Phase 3 enraged: spiral + homing missiles
        final rays = 12;
        final rot = elapsedSec * 2.6;
        for (var k = 0; k < rays; k++) {
          final a = rot + k * (math.pi * 2 / rays);
          _spawnEnemyBullet(bossX, bossY + 20, math.cos(a) * spd, math.sin(a) * spd, dmg * 1.15, 5.0, 0xFFEF4444, kind: 1);
        }
        _spawnEnemyBullet(bossX - 36, bossY + 28, -60, 140, dmg * 1.3, 5.5, 0xFFFB7185, kind: 2);
        _spawnEnemyBullet(bossX + 36, bossY + 28, 60, 140, dmg * 1.3, 5.5, 0xFFFB7185, kind: 2);
      }
    }

    // Summoned enemy reinforcements
    bossReinforceCd -= dt;
    if (bossReinforceCd <= 0 && activeEnemies < 6) {
      bossReinforceCd = 8.5 - bossPhase * 1.2;
      for (var k = 0; k < 2; k++) {
        _spawnEnemy(
          specId: (spec.id + k) % EnemySpec.catalog.length,
          startX: k == 0 ? 48.0 : worldW - 48.0,
          startY: -24.0,
          targetX: k == 0 ? 84.0 : worldW - 84.0,
          targetY: 205.0,
          diffScale: mission.difficultyScale * 0.8,
        );
      }
    }
  }

  void _rebuildEnemySpatialGrid() {
    _gridHead.fillRange(0, _gridHead.length, -1);
    const cellW = worldW / _gridCols;
    const cellH = worldH / _gridRows;
    for (var i = 0; i < maxEnemies; i++) {
      if (enActive[i] == 0) continue;
      final cx = (enX[i] / cellW).floor().clamp(0, _gridCols - 1);
      final cy = (enY[i] / cellH).floor().clamp(0, _gridRows - 1);
      final cell = cy * _gridCols + cx;
      _gridNext[i] = _gridHead[cell];
      _gridHead[cell] = i;
    }
  }

  void _updatePlayerBullets(double dt) {
    const cellW = worldW / _gridCols;
    const cellH = worldH / _gridRows;
    var count = 0;

    for (var i = 0; i < maxPlayerBullets; i++) {
      if (pbActive[i] == 0) continue;
      count++;

      // Homing missile steering
      if (pbKind[i] == 1) {
        final target = _findNearestEnemy(pbX[i], pbY[i]);
        if (target != null) {
          final dx = target.$1 - pbX[i];
          final dy = target.$2 - pbY[i];
          final d = math.sqrt(dx * dx + dy * dy);
          if (d > 2.0) {
            final spd = math.sqrt(pbVx[i] * pbVx[i] + pbVy[i] * pbVy[i]);
            pbVx[i] += (dx / d) * 1050.0 * dt;
            pbVy[i] += (dy / d) * 1050.0 * dt;
            final ns = math.sqrt(pbVx[i] * pbVx[i] + pbVy[i] * pbVy[i]);
            if (ns > 1.0) {
              pbVx[i] = (pbVx[i] / ns) * spd;
              pbVy[i] = (pbVy[i] / ns) * spd;
            }
          }
        }
      }

      // Gravity orb pulls nearby enemies inward
      if (pbKind[i] == 5) {
        for (var e = 0; e < maxEnemies; e++) {
          if (enActive[e] == 0) continue;
          final dx = pbX[i] - enX[e];
          final dy = pbY[i] - enY[e];
          final dSq = dx * dx + dy * dy;
          if (dSq > 16.0 && dSq < 95.0 * 95.0) {
            final d = math.sqrt(dSq);
            enX[e] += (dx / d) * 115.0 * dt;
            enY[e] += (dy / d) * 115.0 * dt;
          }
        }
      }

      pbX[i] += pbVx[i] * dt;
      pbY[i] += pbVy[i] * dt;

      if (pbX[i] < -20 || pbX[i] > worldW + 20 || pbY[i] < -25 || pbY[i] > worldH + 25) {
        pbActive[i] = 0;
        count--;
        continue;
      }

      var consumed = false;
      final bx = pbX[i];
      final by = pbY[i];
      final br = pbRadius[i];

      // O(1) Spatial Grid Enemy Collision
      final gx = (bx / cellW).floor().clamp(0, _gridCols - 1);
      final gy = (by / cellH).floor().clamp(0, _gridRows - 1);
      for (var oy = -1; oy <= 1 && !consumed; oy++) {
        final ny = gy + oy;
        if (ny < 0 || ny >= _gridRows) continue;
        for (var ox = -1; ox <= 1 && !consumed; ox++) {
          final nx = gx + ox;
          if (nx < 0 || nx >= _gridCols) continue;
          var eIdx = _gridHead[ny * _gridCols + nx];
          while (eIdx != -1) {
            if (enActive[eIdx] == 1) {
              final spec = EnemySpec.catalog[enSpecId[eIdx]];
              final hr = spec.radius + br;
              final dx = enX[eIdx] - bx;
              final dy = enY[eIdx] - by;
              if (dx * dx + dy * dy <= hr * hr) {
                _onPlayerBulletImpact(i, bx, by, enemyIdx: eIdx);
                if (pbPierce[i] > 0) {
                  pbPierce[i]--;
                } else {
                  pbActive[i] = 0;
                  consumed = true;
                  count--;
                  break;
                }
              }
            }
            eIdx = _gridNext[eIdx];
          }
        }
      }

      if (consumed) continue;

      // Boss component & core collision
      if (bossActive && !bossDying && bossEntranceTimer <= 0) {
        if ((bx - bossX).abs() <= 72.0 + br && (by - bossY).abs() <= 40.0 + br) {
          _onPlayerBulletImpact(i, bx, by, hitBoss: true);
          if (pbPierce[i] > 0) {
            pbPierce[i]--;
          } else {
            pbActive[i] = 0;
            count--;
            continue;
          }
        }
      }

      // Destructible Environmental Hazards collision
      for (var h = 0; h < maxHazards; h++) {
        if (hzActive[h] == 0) continue;
        final hr = hzRadius[h] + br;
        final dx = hzX[h] - bx;
        final dy = hzY[h] - by;
        if (dx * dx + dy * dy <= hr * hr) {
          hzHp[h] -= pbDmg[i];
          hzFlash[h] = 1.0;
          _spawnSparks(bx, by, 0xFFFDE047, 3);
          if (hzHp[h] <= 0) {
            hzActive[h] = 0;
            score += 65;
            _spawnExplosionFX(hzX[h], hzY[h], 0xFFF59E0B, large: false);
            _spawnPickup(hzX[h], hzY[h], kind: 0, subId: 0);
          }
          if (pbPierce[i] > 0) {
            pbPierce[i]--;
          } else {
            pbActive[i] = 0;
            count--;
          }
          break;
        }
      }
    }
    activePlayerBullets = count;
  }

  void _onPlayerBulletImpact(
    int bIdx,
    double bx,
    double by, {
    int enemyIdx = -1,
    bool hitBoss = false,
  }) {
    final kind = pbKind[bIdx];
    final dmgType = kind == 4
        ? 'emp'
        : (kind == 5
            ? 'gravity'
            : (kind == 1 || kind == 3
                ? 'explosive'
                : (kind == 2 ? 'kinetic' : 'plasma')));
    var dmg = pbDmg[bIdx];
    final isCrit = _rng.nextDouble() < (ship.critChance + techOffense * 0.03);
    if (isCrit) dmg *= 1.65;

    if (enemyIdx != -1) {
      _damageEnemy(enemyIdx, dmg, dmgType);
    } else if (hitBoss) {
      _damageBossAt(bx, by, dmg, dmgType);
    }

    final blast = pbBlast[bIdx];
    if (blast > 4.0) {
      _triggerAreaBlast(bx, by, blast, dmg * 0.65, emp: kind == 4);
      _spawnRing(bx, by, blast, pbColor[bIdx]);
    } else {
      _spawnSparks(bx, by, pbColor[bIdx], isCrit ? 5 : 2);
    }
  }

  void _triggerAreaBlast(
    double cx,
    double cy,
    double rad,
    double dmg, {
    required bool emp,
  }) {
    final rSq = rad * rad;
    for (var i = 0; i < maxEnemies; i++) {
      if (enActive[i] == 0) continue;
      final dx = enX[i] - cx;
      final dy = enY[i] - cy;
      if (dx * dx + dy * dy <= rSq) {
        if (emp) {
          enEmpStun[i] = 2.2;
          enCloak[i] = 0.0;
          enShield[i] = math.max(0.0, enShield[i] - dmg * 1.8);
        }
        _damageEnemy(i, dmg, emp ? 'emp' : 'explosive');
      }
    }
    if (bossActive && !bossDying) {
      final dx = bossX - cx;
      final dy = bossY - cy;
      if (dx * dx + dy * dy <= (rad + 58) * (rad + 58)) {
        _damageBossAt(cx, cy, dmg, emp ? 'emp' : 'explosive');
      }
    }
  }

  void _damageEnemy(int idx, double dmg, String dmgType) {
    if (enActive[idx] == 0) return;
    final spec = EnemySpec.catalog[enSpecId[idx]];
    var eff = dmg;
    if (spec.weakness == dmgType) eff *= 1.35;
    if (dmgType == 'ion' || dmgType == 'emp') {
      if (enShield[idx] > 0) eff *= 1.65;
    }

    enFlash[idx] = 1.0;
    if (enShield[idx] > 0) {
      final rem = enShield[idx] - eff;
      if (rem >= 0) {
        enShield[idx] = rem;
        audio?.playShieldHit();
        return;
      } else {
        enShield[idx] = 0;
        eff = -rem;
      }
    }

    enHp[idx] -= eff;
    if (enHp[idx] <= 0) {
      _killEnemy(idx);
    }
  }

  void _killEnemy(int idx) {
    if (enActive[idx] == 0) return;
    final spec = EnemySpec.catalog[enSpecId[idx]];
    final ex = enX[idx];
    final ey = enY[idx];
    enActive[idx] = 0;
    enemiesDefeated++;
    combo++;
    if (combo > maxCombo) maxCombo = combo;
    _comboTimer = 2.6;
    score += (spec.scoreValue * (1.0 + math.min(combo, 40) * 0.05)).round();
    playerEnergy = math.min(playerMaxEnergy, playerEnergy + 6.5);

    _spawnExplosionFX(ex, ey, spec.accentColor.toARGB32(), large: spec.radius >= 22);
    audio?.playEnemyExplosion(boss: spec.radius >= 26);

    // Loot drops: Credits, Energy Crystals, Rare Cores & 13 Power-Ups
    final roll = _rng.nextInt(100);
    if (roll < 18) {
      _spawnPickup(ex, ey, kind: 3, subId: _rng.nextInt(SpacePowerUpId.count));
    } else if (roll < 36) {
      _spawnPickup(ex, ey, kind: 1, subId: 0);
    } else if (roll < 72) {
      _spawnPickup(ex, ey, kind: 0, subId: 0);
    } else if (spec.radius >= 24 && roll < 86) {
      _spawnPickup(ex, ey, kind: 2, subId: 0);
    }
  }

  void _damageBossAt(double hx, double hy, double dmg, String dmgType) {
    if (!bossActive || bossDying) return;
    bossFlash = 1.0;

    // Destructible left & right wing turrets!
    if (bossLeftTurretHp > 0 && hx < bossX - 24.0) {
      bossLeftTurretHp -= dmg;
      if (bossLeftTurretHp <= 0) {
        bossLeftTurretHp = 0;
        score += 500;
        _spawnExplosionFX(bossX - 52, bossY + 14, 0xFFF97316, large: true);
        _spawnPickup(bossX - 52, bossY + 14, kind: 3, subId: SpacePowerUpId.damageMult);
        audio?.playEnemyExplosion(boss: true);
      }
      return;
    }
    if (bossRightTurretHp > 0 && hx > bossX + 24.0) {
      bossRightTurretHp -= dmg;
      if (bossRightTurretHp <= 0) {
        bossRightTurretHp = 0;
        score += 500;
        _spawnExplosionFX(bossX + 52, bossY + 14, 0xFFF97316, large: true);
        _spawnPickup(bossX + 52, bossY + 14, kind: 3, subId: SpacePowerUpId.shieldRestore);
        audio?.playEnemyExplosion(boss: true);
      }
      return;
    }

    // Defensive shield layer
    if (bossShield > 0) {
      final shMult = (dmgType == 'ion' || dmgType == 'emp') ? 1.7 : 1.0;
      bossShield = math.max(0.0, bossShield - dmg * shMult);
      bossShieldFlash = 1.0;
      audio?.playShieldHit();
      return;
    }

    // Central Weak Point takes 1.5x critical damage once both wing turrets are down!
    final weakBonus = (bossLeftTurretHp <= 0 && bossRightTurretHp <= 0) ? 1.5 : 1.0;
    bossHp -= dmg * weakBonus;
    if (bossHp <= 0) {
      bossHp = 0;
      bossDying = true;
      bossDeathTimer = 2.1;
      ebActive.fillRange(0, maxEnemyBullets, 0);
      audio?.playEnemyExplosion(boss: true);
    }
  }

  void _updateEnemyBullets(double dt) {
    var count = 0;
    for (var i = 0; i < maxEnemyBullets; i++) {
      if (ebActive[i] == 0) continue;
      count++;

      // Enemy homing missile tracking
      if (ebKind[i] == 2 && playerCloakTimer <= 0) {
        final dx = playerX - ebX[i];
        final dy = playerY - ebY[i];
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > 2.0 && ebY[i] < playerY) {
          ebVx[i] += (dx / d) * 260.0 * dt;
          ebVy[i] += (dy / d) * 260.0 * dt;
        }
      }

      ebX[i] += ebVx[i] * dt;
      ebY[i] += ebVy[i] * dt;

      if (ebX[i] < -20 || ebX[i] > worldW + 20 || ebY[i] < -20 || ebY[i] > worldH + 20) {
        ebActive[i] = 0;
        count--;
        continue;
      }

      final dx = ebX[i] - playerX;
      final dy = ebY[i] - playerY;
      final hr = ebRadius[i] + 12.5;
      if (dx * dx + dy * dy <= hr * hr) {
        ebActive[i] = 0;
        count--;
        _damagePlayer(ebDmg[i]);
      }
    }
    activeEnemyBullets = count;
  }

  void _updateHazards(double dt) {
    for (var i = 0; i < maxHazards; i++) {
      if (hzActive[i] == 0) continue;
      if (hzFlash[i] > 0) hzFlash[i] = math.max(0.0, hzFlash[i] - dt * 6.0);
      hzX[i] += hzVx[i] * dt;
      hzY[i] += hzVy[i] * dt;
      hzAngle[i] += hzSpin[i] * dt;

      if (hzY[i] > worldH + 40 || hzX[i] < -40 || hzX[i] > worldW + 40) {
        hzActive[i] = 0;
        continue;
      }

      final dx = hzX[i] - playerX;
      final dy = hzY[i] - playerY;
      final hr = hzRadius[i] + 13.0;
      if (dx * dx + dy * dy <= hr * hr) {
        hzActive[i] = 0;
        _spawnExplosionFX(hzX[i], hzY[i], 0xFFF97316, large: false);
        _damagePlayer(20.0);
      }
    }
  }

  void _damagePlayer(double rawDmg) {
    if (playerInvulnTimer > 0 ||
        playerCloakTimer > 0 ||
        powerTimers[SpacePowerUpId.invincibility] > 0 ||
        mission.mode == 'training') {
      return;
    }

    playerShieldRegenDelay = 3.2;
    if (playerShield > 0) {
      playerShieldHitTimer = 1.0;
      final rem = playerShield - rawDmg;
      if (rem >= 0) {
        playerShield = rem;
        audio?.playShieldHit();
        shakeIntensity = math.min(6.0, shakeIntensity + 2.2);
        return;
      } else {
        playerShield = 0;
        rawDmg = -rem;
      }
    }

    // Armor mitigation
    final mitigation = 100.0 / (100.0 + playerArmor);
    final hullDmg = rawDmg * mitigation;
    playerHp -= hullDmg;
    playerInvulnTimer = 0.45;
    shakeIntensity = math.min(10.0, shakeIntensity + 4.8);
    _spawnSparks(playerX, playerY, 0xFFEF4444, 6);
    audio?.playHullHit();

    if (playerHp <= 0) {
      playerHp = 0;
      defeated = true;
      _spawnExplosionFX(playerX, playerY, 0xFFEF4444, large: true);
      audio?.playDefeat();
    }
  }

  void _updatePickups(double dt) {
    final magnetRad = powerTimers[SpacePowerUpId.magnet] > 0
        ? 420.0
        : (85.0 + techMobility * 22.0);
    final magSq = magnetRad * magnetRad;

    for (var i = 0; i < maxPickups; i++) {
      if (pkActive[i] == 0) continue;
      final dx = playerX - pkX[i];
      final dy = playerY - pkY[i];
      final dSq = dx * dx + dy * dy;
      if (dSq < magSq && dSq > 1.0) {
        final d = math.sqrt(dSq);
        pkX[i] += (dx / d) * 340.0 * dt;
        pkY[i] += (dy / d) * 340.0 * dt;
      } else {
        pkY[i] += pkVy[i] * dt;
      }

      if (pkY[i] > worldH + 25) {
        pkActive[i] = 0;
        continue;
      }

      if (dSq <= 26.0 * 26.0) {
        final k = pkKind[i];
        final sub = pkSubId[i];
        pkActive[i] = 0;
        audio?.playPowerUp();
        if (k == 0) {
          creditsEarned += 15 + mission.region.index * 4;
          score += 50;
        } else if (k == 1) {
          crystalsEarned += 1;
          score += 120;
        } else if (k == 2) {
          rareCoresEarned += 1;
          score += 300;
        } else {
          _applyPowerUp(sub);
        }
      }
    }
  }

  void _applyPowerUp(int id) {
    score += 150;
    switch (id) {
      case SpacePowerUpId.shieldRestore:
        playerShield = playerMaxShield;
        _spawnRing(playerX, playerY, 64.0, 0xFF22D3EE);
        break;
      case SpacePowerUpId.healthRestore:
        playerHp = math.min(playerMaxHp, playerHp + playerMaxHp * 0.35);
        _spawnRing(playerX, playerY, 64.0, 0xFF22C55E);
        break;
      case SpacePowerUpId.areaNova:
        _triggerAreaBlast(playerX, playerY, 310.0, 140.0, emp: false);
        _spawnRing(playerX, playerY, 240.0, 0xFFEC4899);
        break;
      case SpacePowerUpId.energyRegen:
        playerEnergy = playerMaxEnergy;
        powerTimers[id] = 9.0;
        break;
      default:
        powerTimers[id] = math.min(18.0, powerTimers[id] + 9.0);
        _spawnRing(playerX, playerY, 55.0, SpacePowerUpId.colors[id % 13].toARGB32());
        break;
    }
  }

  void _completeMission() {
    victory = true;
    creditsEarned += mission.rewardCredits;
    crystalsEarned += mission.rewardCrystals;
    audio?.playVictory();
  }

  int computeStarRating() {
    if (!victory) return 0;
    final hpRatio = playerHp / math.max(1.0, playerMaxHp);
    if (hpRatio >= 0.72) return 3;
    if (hpRatio >= 0.38) return 2;
    return 1;
  }

  (double, double)? _findNearestEnemy(double x, double y) {
    var bestSq = double.infinity;
    var bx = 0.0;
    var by = 0.0;
    var found = false;
    for (var i = 0; i < maxEnemies; i++) {
      if (enActive[i] == 0) continue;
      final dx = enX[i] - x;
      final dy = enY[i] - y;
      final dSq = dx * dx + dy * dy;
      if (dSq < bestSq) {
        bestSq = dSq;
        bx = enX[i];
        by = enY[i];
        found = true;
      }
    }
    if (!found && bossActive && !bossDying) {
      return (bossX, bossY);
    }
    return found ? (bx, by) : null;
  }

  void _spawnPlayerBullet({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double dmg,
    required double radius,
    required int colorArgb,
    required int kind,
    required int pierce,
    required double blast,
  }) {
    final s = _pbCursor;
    _pbCursor = (_pbCursor + 1) % maxPlayerBullets;
    pbActive[s] = 1;
    pbKind[s] = kind;
    pbPierce[s] = pierce;
    pbX[s] = x;
    pbY[s] = y;
    pbVx[s] = vx;
    pbVy[s] = vy;
    pbDmg[s] = dmg;
    pbRadius[s] = radius;
    pbBlast[s] = blast;
    pbColor[s] = colorArgb;
  }

  void _spawnEnemyBullet(
    double x,
    double y,
    double vx,
    double vy,
    double dmg,
    double radius,
    int colorArgb, {
    required int kind,
  }) {
    final s = _ebCursor;
    _ebCursor = (_ebCursor + 1) % maxEnemyBullets;
    ebActive[s] = 1;
    ebKind[s] = kind;
    ebX[s] = x;
    ebY[s] = y;
    ebVx[s] = vx;
    ebVy[s] = vy;
    ebDmg[s] = dmg;
    ebRadius[s] = radius;
    ebColor[s] = colorArgb;
  }

  void _spawnPickup(double x, double y, {required int kind, required int subId}) {
    final s = _pkCursor;
    _pkCursor = (_pkCursor + 1) % maxPickups;
    pkActive[s] = 1;
    pkKind[s] = kind;
    pkSubId[s] = subId;
    pkX[s] = x;
    pkY[s] = y;
    pkVy[s] = 72.0;
  }

  void _spawnBeam(
    double x1,
    double y1,
    double x2,
    double y2,
    double width,
    double life,
    int colorArgb, {
    required int kind,
  }) {
    final s = _bmCursor;
    _bmCursor = (_bmCursor + 1) % maxBeams;
    bmKind[s] = kind;
    bmX1[s] = x1;
    bmY1[s] = y1;
    bmX2[s] = x2;
    bmY2[s] = y2;
    bmWidth[s] = width;
    bmLife[s] = life;
    bmMaxLife[s] = life;
    bmColor[s] = colorArgb;
  }

  void _spawnRing(double x, double y, double maxRad, int colorArgb) {
    final s = _rgCursor;
    _rgCursor = (_rgCursor + 1) % maxRings;
    rgX[s] = x;
    rgY[s] = y;
    rgRad[s] = 6.0;
    rgMaxRad[s] = maxRad;
    rgLife[s] = 0.36;
    rgColor[s] = colorArgb;
  }

  void _spawnSparks(double x, double y, int colorArgb, int count) {
    final cap = graphicsQuality == 'low' ? 1 : count;
    for (var k = 0; k < cap; k++) {
      final a = _rng.nextDouble() * math.pi * 2.0;
      final spd = 90.0 + _rng.nextDouble() * 180.0;
      _spawnParticle(x, y, math.cos(a) * spd, math.sin(a) * spd, 0.22, 2.2, colorArgb, kind: 1);
    }
  }

  void _spawnExplosionFX(double x, double y, int accentArgb, {required bool large}) {
    final scale = graphicsQuality == 'low' ? 0.45 : (graphicsQuality == 'medium' ? 0.75 : 1.0);
    final shards = ((large ? 14 : 7) * scale).round().clamp(2, 18);
    final smoke = ((large ? 8 : 4) * scale).round().clamp(1, 10);
    _spawnRing(x, y, large ? 72.0 : 34.0, accentArgb);
    if (large) {
      _spawnRing(x, y, 42.0, 0xFFFEF08A);
      shakeIntensity = math.min(9.5, shakeIntensity + 3.2);
    }
    for (var k = 0; k < shards; k++) {
      final a = _rng.nextDouble() * math.pi * 2.0;
      final spd = (large ? 80.0 : 55.0) + _rng.nextDouble() * (large ? 190.0 : 120.0);
      _spawnParticle(
        x,
        y,
        math.cos(a) * spd,
        math.sin(a) * spd,
        0.38 + _rng.nextDouble() * 0.32,
        large ? 4.8 : 3.2,
        k.isEven ? accentArgb : 0xFFCBD5E1,
        kind: 0,
      );
    }
    for (var k = 0; k < smoke; k++) {
      final a = _rng.nextDouble() * math.pi * 2.0;
      final spd = 16.0 + _rng.nextDouble() * 54.0;
      _spawnParticle(
        x,
        y,
        math.cos(a) * spd,
        math.sin(a) * spd,
        0.42 + _rng.nextDouble() * 0.30,
        large ? 15.0 : 9.5,
        k.isEven ? 0xFFF97316 : 0xFF64748B,
        kind: 2,
      );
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
    ptAngle[s] = _rng.nextDouble() * math.pi * 2.0;
    ptSpin[s] = (_rng.nextDouble() - 0.5) * 14.0;
    ptKind[s] = kind;
    ptColor[s] = colorArgb;
  }

  void _updateParticles(double dt) {
    var alive = 0;
    for (var i = 0; i < maxParticles; i++) {
      final l = ptLife[i];
      if (l <= 0) continue;
      final nl = l - dt;
      ptLife[i] = nl;
      if (nl > 0) {
        ptX[i] += ptVx[i] * dt;
        ptY[i] += ptVy[i] * dt;
        final k = ptKind[i];
        if (k == 0) {
          ptAngle[i] += ptSpin[i] * dt;
          ptVx[i] *= 0.97;
          ptVy[i] *= 0.97;
        } else if (k == 2) {
          ptVx[i] *= 0.94;
          ptVy[i] *= 0.94;
        }
        alive++;
      }
    }
    activeParticles = alive;
  }

  void _updateBeamsAndRings(double dt) {
    for (var i = 0; i < maxBeams; i++) {
      if (bmLife[i] > 0) bmLife[i] = math.max(0.0, bmLife[i] - dt);
    }
    for (var i = 0; i < maxRings; i++) {
      if (rgLife[i] > 0) {
        rgLife[i] = math.max(0.0, rgLife[i] - dt);
        rgRad[i] += (rgMaxRad[i] - rgRad[i]) * (dt * 10.5);
      }
    }
  }

  void _updateShake(double dt) {
    if (shakeIntensity > 0.08) {
      shakeX = (_rng.nextDouble() * 2.0 - 1.0) * shakeIntensity;
      shakeY = (_rng.nextDouble() * 2.0 - 1.0) * shakeIntensity;
      shakeIntensity *= math.pow(0.02, dt).toDouble();
    } else {
      shakeIntensity = 0;
      shakeX = 0;
      shakeY = 0;
    }
  }

  /// Deterministic high-intensity space combat stress benchmark (60 enemies,
  /// active boss, 250+ bullets, full spatial grid & particle simulation).
  static Map<String, Object?> runStressBenchmark({int frames = 180}) {
    final mission = SpaceMissionConfig.resolve(mode: 'boss_rush', missionId: 20);
    final engine = SpaceCombatEngine(
      mission: mission,
      ship: SpacecraftSpec.resolve('quds_hyperion'),
      primaryWeapon: WeaponSpec.resolve('omega_rail_beam'),
      secondaryWeapon: WeaponSpec.resolve('homing_swarm'),
      autoFire: true,
      droneUpgradeLvl: 10,
      weaponUpgradeLvl: 10,
    );
    engine.bossEntranceTimer = 0.0;
    engine.powerTimers[SpacePowerUpId.tripleShot] = 10.0;
    engine.powerTimers[SpacePowerUpId.rapidFire] = 10.0;
    engine.powerTimers[SpacePowerUpId.invincibility] = 10.0;
    for (var k = 0; k < 48; k++) {
      engine._spawnEnemy(
        specId: k % EnemySpec.catalog.length,
        startX: 30.0 + (k % 12) * 32.0,
        startY: 50.0 + (k ~/ 12) * 44.0,
        targetX: 30.0 + (k % 12) * 32.0,
        targetY: 70.0 + (k ~/ 12) * 44.0,
        diffScale: 2.0,
      );
    }

    final sw = Stopwatch()..start();
    var peakBullets = 0;
    var peakParticles = 0;
    for (var f = 0; f < frames; f++) {
      engine.setTargetPosition(
        worldW * 0.5 + math.sin(f * 0.08) * 140.0,
        worldH * 0.82,
      );
      engine.update(1.0 / 60.0);
      final totB = engine.activePlayerBullets + engine.activeEnemyBullets;
      if (totB > peakBullets) peakBullets = totB;
      if (engine.activeParticles > peakParticles) peakParticles = engine.activeParticles;
    }
    sw.stop();

    final totalMs = sw.elapsedMicroseconds / 1000.0;
    final avgMs = totalMs / frames;
    final projFps = avgMs > 0 ? math.min(999.0, 1000.0 / avgMs) : 999.0;
    return {
      'frames': frames,
      'peakBullets': peakBullets,
      'peakParticles': peakParticles,
      'enemiesDefeated': engine.enemiesDefeated,
      'avgPhysicsMs': double.parse(avgMs.toStringAsFixed(3)),
      'projectedFps': double.parse(projFps.toStringAsFixed(1)),
      'passed60Fps': avgMs < 16.67,
    };
  }
}
