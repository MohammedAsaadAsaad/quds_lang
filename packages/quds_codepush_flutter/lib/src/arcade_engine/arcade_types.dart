import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Brick type identifiers stored compactly in [Uint8List] grids for O(1) lookup
/// and zero-GC memory layout across 10,000+ bricks.
class BrickType {
  static const int empty = 0;
  static const int normal = 1;
  static const int reinforced = 2;
  static const int steel = 3;
  static const int explosive = 4;
  static const int regenerating = 5;
  static const int reward = 6;
  static const int multiplier = 7;
  static const int teleporter = 8;
  static const int moving = 9;
  static const int chain = 10;

  static bool isDestructible(int type) => type != empty && type != steel;

  static bool isRequiredForWin(int type) =>
      type != empty && type != steel && type != teleporter;

  static String label(int type) {
    switch (type) {
      case normal:
        return 'Normal';
      case reinforced:
        return 'Reinforced';
      case steel:
        return 'Steel';
      case explosive:
        return 'Explosive';
      case regenerating:
        return 'Regenerating';
      case reward:
        return 'Reward';
      case multiplier:
        return 'Multiplier';
      case teleporter:
        return 'Teleporter';
      case moving:
        return 'Moving';
      case chain:
        return 'Chain';
      default:
        return 'Empty';
    }
  }

  static int defaultHp(int type) {
    switch (type) {
      case reinforced:
        return 3;
      case steel:
        return 255;
      case teleporter:
        return 255;
      case moving:
        return 2;
      case regenerating:
        return 2;
      default:
        return 1;
    }
  }
}

/// All 13 power-up identifiers with configurable costs, durations, cooldowns,
/// and stacking rules.
class PowerUpId {
  static const String x3Balls = 'x3_balls';
  static const String plus3Balls = 'plus3_balls';
  static const String giantBall = 'giant_ball';
  static const String fireball = 'fireball';
  static const String laserPaddle = 'laser_paddle';
  static const String explosion = 'explosion';
  static const String widePaddle = 'wide_paddle';
  static const String slowMotion = 'slow_motion';
  static const String magneticPaddle = 'magnetic_paddle';
  static const String safetyFloor = 'safety_floor';
  static const String homingBall = 'homing_ball';
  static const String freeze = 'freeze';
  static const String blackHole = 'black_hole';

  static const List<String> all = [
    x3Balls,
    plus3Balls,
    giantBall,
    fireball,
    laserPaddle,
    explosion,
    widePaddle,
    slowMotion,
    magneticPaddle,
    safetyFloor,
    homingBall,
    freeze,
    blackHole,
  ];
}

class PowerUpSpec {
  const PowerUpSpec({
    required this.id,
    required this.name,
    required this.shortTag,
    required this.costStars,
    required this.durationSec,
    required this.cooldownSec,
    required this.maxStackSec,
    required this.color,
  });

  final String id;
  final String name;
  final String shortTag;
  final int costStars;
  final double durationSec;
  final double cooldownSec;
  final double maxStackSec;
  final Color color;

  static const Map<String, PowerUpSpec> catalog = {
    PowerUpId.x3Balls: PowerUpSpec(
      id: PowerUpId.x3Balls,
      name: 'x3 Balls',
      shortTag: 'x3',
      costStars: 18,
      durationSec: 0,
      cooldownSec: 4.0,
      maxStackSec: 0,
      color: Color(0xFF38BDF8),
    ),
    PowerUpId.plus3Balls: PowerUpSpec(
      id: PowerUpId.plus3Balls,
      name: '+3 Balls',
      shortTag: '+3',
      costStars: 10,
      durationSec: 0,
      cooldownSec: 2.0,
      maxStackSec: 0,
      color: Color(0xFF60A5FA),
    ),
    PowerUpId.giantBall: PowerUpSpec(
      id: PowerUpId.giantBall,
      name: 'Giant Ball',
      shortTag: 'BIG',
      costStars: 14,
      durationSec: 12.0,
      cooldownSec: 2.0,
      maxStackSec: 28.0,
      color: Color(0xFFF59E0B),
    ),
    PowerUpId.fireball: PowerUpSpec(
      id: PowerUpId.fireball,
      name: 'Fireball',
      shortTag: 'FIRE',
      costStars: 22,
      durationSec: 9.0,
      cooldownSec: 3.0,
      maxStackSec: 22.0,
      color: Color(0xFFEF4444),
    ),
    PowerUpId.laserPaddle: PowerUpSpec(
      id: PowerUpId.laserPaddle,
      name: 'Laser Paddle',
      shortTag: 'LZR',
      costStars: 16,
      durationSec: 10.0,
      cooldownSec: 2.0,
      maxStackSec: 25.0,
      color: Color(0xFFEC4899),
    ),
    PowerUpId.explosion: PowerUpSpec(
      id: PowerUpId.explosion,
      name: 'Explosion',
      shortTag: 'BOOM',
      costStars: 20,
      durationSec: 0,
      cooldownSec: 3.0,
      maxStackSec: 0,
      color: Color(0xFFF97316),
    ),
    PowerUpId.widePaddle: PowerUpSpec(
      id: PowerUpId.widePaddle,
      name: 'Wide Paddle',
      shortTag: 'WIDE',
      costStars: 12,
      durationSec: 15.0,
      cooldownSec: 2.0,
      maxStackSec: 35.0,
      color: Color(0xFF10B981),
    ),
    PowerUpId.slowMotion: PowerUpSpec(
      id: PowerUpId.slowMotion,
      name: 'Slow Motion',
      shortTag: 'SLOW',
      costStars: 12,
      durationSec: 10.0,
      cooldownSec: 3.0,
      maxStackSec: 24.0,
      color: Color(0xFF06B6D4),
    ),
    PowerUpId.magneticPaddle: PowerUpSpec(
      id: PowerUpId.magneticPaddle,
      name: 'Magnetic Paddle',
      shortTag: 'MAG',
      costStars: 14,
      durationSec: 14.0,
      cooldownSec: 2.0,
      maxStackSec: 30.0,
      color: Color(0xFFA855F7),
    ),
    PowerUpId.safetyFloor: PowerUpSpec(
      id: PowerUpId.safetyFloor,
      name: 'Safety Floor',
      shortTag: 'SHLD',
      costStars: 15,
      durationSec: 16.0,
      cooldownSec: 2.0,
      maxStackSec: 36.0,
      color: Color(0xFF22C55E),
    ),
    PowerUpId.homingBall: PowerUpSpec(
      id: PowerUpId.homingBall,
      name: 'Homing Ball',
      shortTag: 'HOME',
      costStars: 18,
      durationSec: 11.0,
      cooldownSec: 3.0,
      maxStackSec: 26.0,
      color: Color(0xFFEAB308),
    ),
    PowerUpId.freeze: PowerUpSpec(
      id: PowerUpId.freeze,
      name: 'Freeze',
      shortTag: 'ICE',
      costStars: 14,
      durationSec: 12.0,
      cooldownSec: 2.5,
      maxStackSec: 28.0,
      color: Color(0xFF7DD3FC),
    ),
    PowerUpId.blackHole: PowerUpSpec(
      id: PowerUpId.blackHole,
      name: 'Black Hole',
      shortTag: 'VOID',
      costStars: 24,
      durationSec: 8.5,
      cooldownSec: 4.0,
      maxStackSec: 18.0,
      color: Color(0xFF8B5CF6),
    ),
  };
}

/// Visual theme palette for the arcade arena (5 themes: dark, light, neon,
/// retro, amoled).
class ArcadeThemePalette {
  const ArcadeThemePalette({
    required this.id,
    required this.bgTop,
    required this.bgBottom,
    required this.gridLine,
    required this.wallBorder,
    required this.paddleFill,
    required this.paddleGlow,
    required this.ballCore,
    required this.ballGlow,
    required this.hudText,
    required this.hudSub,
    required this.brickPalette,
    required this.steelColor,
    required this.explosiveColor,
    required this.regenColor,
    required this.rewardColor,
    required this.multiplierColor,
    required this.teleporterColor,
    required this.movingColor,
    required this.chainColor,
  });

  final String id;
  final Color bgTop;
  final Color bgBottom;
  final Color gridLine;
  final Color wallBorder;
  final Color paddleFill;
  final Color paddleGlow;
  final Color ballCore;
  final Color ballGlow;
  final Color hudText;
  final Color hudSub;
  final List<Color> brickPalette;
  final Color steelColor;
  final Color explosiveColor;
  final Color regenColor;
  final Color rewardColor;
  final Color multiplierColor;
  final Color teleporterColor;
  final Color movingColor;
  final Color chainColor;

  static ArcadeThemePalette resolve(String name) {
    switch (name.toLowerCase()) {
      case 'light':
        return const ArcadeThemePalette(
          id: 'light',
          bgTop: Color(0xFFF3F6FB),
          bgBottom: Color(0xFFE5ECF6),
          gridLine: Color(0x140F172A),
          wallBorder: Color(0xFF94A3B8),
          paddleFill: Color(0xFF0F172A),
          paddleGlow: Color(0xFF2563EB),
          ballCore: Color(0xFF0284C7),
          ballGlow: Color(0xFF38BDF8),
          hudText: Color(0xFF0F172A),
          hudSub: Color(0xFF475569),
          brickPalette: [
            Color(0xFFEF4444),
            Color(0xFFF97316),
            Color(0xFFEAB308),
            Color(0xFF10B981),
            Color(0xFF06B6D4),
            Color(0xFF3B82F6),
            Color(0xFF8B5CF6),
            Color(0xFFEC4899),
          ],
          steelColor: Color(0xFF64748B),
          explosiveColor: Color(0xFFDC2626),
          regenColor: Color(0xFF059669),
          rewardColor: Color(0xFFD97706),
          multiplierColor: Color(0xFF2563EB),
          teleporterColor: Color(0xFF7C3AED),
          movingColor: Color(0xFF0891B2),
          chainColor: Color(0xFFCA8A04),
        );
      case 'neon':
        return const ArcadeThemePalette(
          id: 'neon',
          bgTop: Color(0xFF090418),
          bgBottom: Color(0xFF14072E),
          gridLine: Color(0x1E00F5FF),
          wallBorder: Color(0xFF00F5FF),
          paddleFill: Color(0xFF00F5FF),
          paddleGlow: Color(0xFFFF00E5),
          ballCore: Color(0xFFFFFFFF),
          ballGlow: Color(0xFF00F5FF),
          hudText: Color(0xFFF8FAFC),
          hudSub: Color(0xFFA5B4FC),
          brickPalette: [
            Color(0xFFFF2A85),
            Color(0xFFFF6B00),
            Color(0xFFFFE600),
            Color(0xFF00FF94),
            Color(0xFF00F0FF),
            Color(0xFF5E7CFF),
            Color(0xFFB64BFF),
            Color(0xFFFF4FD8),
          ],
          steelColor: Color(0xFF475569),
          explosiveColor: Color(0xFFFF2E4C),
          regenColor: Color(0xFF00FF87),
          rewardColor: Color(0xFFFFD700),
          multiplierColor: Color(0xFF00E5FF),
          teleporterColor: Color(0xFFD946EF),
          movingColor: Color(0xFF38BDF8),
          chainColor: Color(0xFFFACC15),
        );
      case 'retro':
        return const ArcadeThemePalette(
          id: 'retro',
          bgTop: Color(0xFF1A1423),
          bgBottom: Color(0xFF251A30),
          gridLine: Color(0x1AFFE066),
          wallBorder: Color(0xFFE09F3E),
          paddleFill: Color(0xFFFFE066),
          paddleGlow: Color(0xFFFF6B35),
          ballCore: Color(0xFFFFF8D6),
          ballGlow: Color(0xFFFFB703),
          hudText: Color(0xFFFFF3B0),
          hudSub: Color(0xFFD4A373),
          brickPalette: [
            Color(0xFFE63946),
            Color(0xFFF4A261),
            Color(0xFFE9C46A),
            Color(0xFF2A9D8F),
            Color(0xFF4CC9F0),
            Color(0xFF4361EE),
            Color(0xFF9B5DE5),
            Color(0xFFF15BB5),
          ],
          steelColor: Color(0xFF7B7F8C),
          explosiveColor: Color(0xFFD62828),
          regenColor: Color(0xFF52B788),
          rewardColor: Color(0xFFFFB703),
          multiplierColor: Color(0xFF4CC9F0),
          teleporterColor: Color(0xFFB5179E),
          movingColor: Color(0xFF4895EF),
          chainColor: Color(0xFFF9C74F),
        );
      case 'amoled':
        return const ArcadeThemePalette(
          id: 'amoled',
          bgTop: Color(0xFF000000),
          bgBottom: Color(0xFF000000),
          gridLine: Color(0x14FFFFFF),
          wallBorder: Color(0xFF1E293B),
          paddleFill: Color(0xFF38BDF8),
          paddleGlow: Color(0xFF0EA5E9),
          ballCore: Color(0xFFFFFFFF),
          ballGlow: Color(0xFF38BDF8),
          hudText: Color(0xFFFFFFFF),
          hudSub: Color(0xFF94A3B8),
          brickPalette: [
            Color(0xFFFF3B5C),
            Color(0xFFFF8C42),
            Color(0xFFFFD166),
            Color(0xFF06D6A0),
            Color(0xFF118AB2),
            Color(0xFF3A86FF),
            Color(0xFF9D4EDD),
            Color(0xFFFF4D9E),
          ],
          steelColor: Color(0xFF334155),
          explosiveColor: Color(0xFFFF3B30),
          regenColor: Color(0xFF30D158),
          rewardColor: Color(0xFFFFD60A),
          multiplierColor: Color(0xFF64D2FF),
          teleporterColor: Color(0xFFBF5AF2),
          movingColor: Color(0xFF5AC8FA),
          chainColor: Color(0xFFFFCC00),
        );
      default: // 'dark'
        return const ArcadeThemePalette(
          id: 'dark',
          bgTop: Color(0xFF0A1020),
          bgBottom: Color(0xFF0F172A),
          gridLine: Color(0x1438BDF8),
          wallBorder: Color(0xFF334155),
          paddleFill: Color(0xFF38BDF8),
          paddleGlow: Color(0xFF0EA5E9),
          ballCore: Color(0xFFFFFFFF),
          ballGlow: Color(0xFF7DD3FC),
          hudText: Color(0xFFF8FAFC),
          hudSub: Color(0xFF94A3B8),
          brickPalette: [
            Color(0xFFF43F5E),
            Color(0xFFFB923C),
            Color(0xFFFACC15),
            Color(0xFF34D399),
            Color(0xFF22D3EE),
            Color(0xFF60A5FA),
            Color(0xFFA78BFA),
            Color(0xFFF472B6),
          ],
          steelColor: Color(0xFF64748B),
          explosiveColor: Color(0xFFEF4444),
          regenColor: Color(0xFF10B981),
          rewardColor: Color(0xFFFBBF24),
          multiplierColor: Color(0xFF38BDF8),
          teleporterColor: Color(0xFFC084FC),
          movingColor: Color(0xFF06B6D4),
          chainColor: Color(0xFFFDE047),
        );
    }
  }
}

/// Moving brick entity traveling along a linear patrol segment.
class MovingBrickEntity {
  MovingBrickEntity({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.minX,
    required this.maxX,
    required this.vx,
    required this.hp,
    required this.maxHp,
    required this.colorIdx,
  });

  double x;
  double y;
  final double w;
  final double h;
  final double minX;
  final double maxX;
  double vx;
  int hp;
  final int maxHp;
  final int colorIdx;
  bool alive = true;
  double flashTimer = 0;
}

/// Teleporter portal pair linking grid indices [a] and [b].
class TeleporterPair {
  const TeleporterPair({
    required this.colA,
    required this.rowA,
    required this.colB,
    required this.rowB,
    required this.pairIndex,
  });

  final int colA;
  final int rowA;
  final int colB;
  final int rowB;
  final int pairIndex;
}

/// Structured, engine-independent level definition supporting JSON import/export
/// and compact grids up to 10,000+ bricks.
class ArcadeLevelData {
  ArcadeLevelData({
    required this.id,
    required this.name,
    required this.category,
    required this.cols,
    required this.rows,
    required this.types,
    required this.hp,
    required this.maxHp,
    required this.colorIdx,
    this.seed = 0,
    this.startingBalls = 1,
    this.paddleWidthRatio = 0.22,
    this.baseSpeed = 520.0,
    this.teleporters = const [],
    this.movingBricks = const [],
    this.difficulty = 1,
  });

  final int id;
  final String name;
  final String category;
  final int cols;
  final int rows;
  final Uint8List types;
  final Uint8List hp;
  final Uint8List maxHp;
  final Uint8List colorIdx;
  final int seed;
  final int startingBalls;
  final double paddleWidthRatio;
  final double baseSpeed;
  final List<TeleporterPair> teleporters;
  final List<MovingBrickEntity> movingBricks;
  final int difficulty;

  int get totalCells => cols * rows;

  int countRequiredBricks() {
    var count = 0;
    for (var i = 0; i < types.length; i++) {
      if (BrickType.isRequiredForWin(types[i])) count++;
    }
    for (final m in movingBricks) {
      if (m.alive) count++;
    }
    return count;
  }

  int countAllBricks() {
    var count = 0;
    for (var i = 0; i < types.length; i++) {
      if (types[i] != BrickType.empty) count++;
    }
    return count + movingBricks.length;
  }

  /// Compact RLE-encoded JSON representation for fast storage, editor export,
  /// and sharing of even 10,000-brick levels in a few kilobytes.
  Map<String, Object?> toJson() {
    final runs = <String>[];
    var i = 0;
    final n = types.length;
    while (i < n) {
      final t = types[i];
      final h = hp[i];
      final c = colorIdx[i];
      var count = 1;
      while (i + count < n &&
          types[i + count] == t &&
          hp[i + count] == h &&
          colorIdx[i + count] == c) {
        count++;
      }
      if (t == 0) {
        runs.add('0:$count');
      } else {
        runs.add('$t.$h.$c:$count');
      }
      i += count;
    }
    return {
      'id': id,
      'name': name,
      'category': category,
      'cols': cols,
      'rows': rows,
      'seed': seed,
      'startingBalls': startingBalls,
      'paddleWidthRatio': paddleWidthRatio,
      'baseSpeed': baseSpeed,
      'difficulty': difficulty,
      'rle': runs.join(','),
      if (teleporters.isNotEmpty)
        'teleporters': [
          for (final tp in teleporters)
            [tp.colA, tp.rowA, tp.colB, tp.rowB, tp.pairIndex],
        ],
    };
  }

  static ArcadeLevelData fromJson(Map<Object?, Object?> map) {
    final id = (map['id'] as num?)?.toInt() ?? 0;
    final name = '${map['name'] ?? 'Custom Level'}';
    final category = '${map['category'] ?? 'custom'}';
    final cols = ((map['cols'] as num?)?.toInt() ?? 24).clamp(6, 140);
    final rows = ((map['rows'] as num?)?.toInt() ?? 24).clamp(6, 140);
    final n = cols * rows;
    final types = Uint8List(n);
    final hp = Uint8List(n);
    final maxHp = Uint8List(n);
    final colorIdx = Uint8List(n);

    final rle = '${map['rle'] ?? ''}';
    if (rle.isNotEmpty) {
      var cursor = 0;
      for (final token in rle.split(',')) {
        if (token.isEmpty || cursor >= n) continue;
        final parts = token.split(':');
        final count = parts.length > 1 ? (int.tryParse(parts[1]) ?? 1) : 1;
        final spec = parts[0].split('.');
        final t = int.tryParse(spec[0]) ?? 0;
        final h = spec.length > 1
            ? (int.tryParse(spec[1]) ?? BrickType.defaultHp(t))
            : BrickType.defaultHp(t);
        final c = spec.length > 2 ? (int.tryParse(spec[2]) ?? 0) : 0;
        final end = (cursor + count).clamp(0, n);
        if (t != 0) {
          for (var k = cursor; k < end; k++) {
            types[k] = t;
            hp[k] = h;
            maxHp[k] = h;
            colorIdx[k] = c & 7;
          }
        }
        cursor = end;
      }
    }

    final tps = <TeleporterPair>[];
    final rawTps = map['teleporters'];
    if (rawTps is List) {
      for (final item in rawTps) {
        if (item is List && item.length >= 4) {
          tps.add(TeleporterPair(
            colA: (item[0] as num).toInt(),
            rowA: (item[1] as num).toInt(),
            colB: (item[2] as num).toInt(),
            rowB: (item[3] as num).toInt(),
            pairIndex: item.length > 4 ? (item[4] as num).toInt() : tps.length,
          ));
        }
      }
    } else {
      // Auto-pair any teleporter cells placed in the editor
      final portalCells = <int>[];
      for (var idx = 0; idx < n; idx++) {
        if (types[idx] == BrickType.teleporter) portalCells.add(idx);
      }
      for (var p = 0; p + 1 < portalCells.length; p += 2) {
        final a = portalCells[p];
        final b = portalCells[p + 1];
        tps.add(TeleporterPair(
          colA: a % cols,
          rowA: a ~/ cols,
          colB: b % cols,
          rowB: b ~/ cols,
          pairIndex: p ~/ 2,
        ));
      }
    }

    return ArcadeLevelData(
      id: id,
      name: name,
      category: category,
      cols: cols,
      rows: rows,
      types: types,
      hp: hp,
      maxHp: maxHp,
      colorIdx: colorIdx,
      seed: (map['seed'] as num?)?.toInt() ?? 0,
      startingBalls: ((map['startingBalls'] as num?)?.toInt() ?? 1).clamp(1, 50),
      paddleWidthRatio:
          ((map['paddleWidthRatio'] as num?)?.toDouble() ?? 0.22).clamp(0.10, 0.45),
      baseSpeed: ((map['baseSpeed'] as num?)?.toDouble() ?? 520.0).clamp(260.0, 920.0),
      difficulty: (map['difficulty'] as num?)?.toInt() ?? 1,
      teleporters: tps,
    );
  }
}

/// Real-time performance telemetry & benchmark metrics.
class ArcadePerfSnapshot {
  const ArcadePerfSnapshot({
    required this.fps,
    required this.frameMs,
    required this.physicsMs,
    required this.activeBalls,
    required this.remainingBricks,
    required this.activeParticles,
    required this.substepsPerFrame,
  });

  final double fps;
  final double frameMs;
  final double physicsMs;
  final int activeBalls;
  final int remainingBricks;
  final int activeParticles;
  final int substepsPerFrame;
}
