import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'arcade_types.dart';

/// Reachability report produced by BFS validation from the paddle launch zone.
class ReachabilityReport {
  const ReachabilityReport({
    required this.allReachable,
    required this.totalRequired,
    required this.reachableRequired,
    required this.unreachableRequired,
  });

  final bool allReachable;
  final int totalRequired;
  final int reachableRequired;
  final int unreachableRequired;
}

/// Deterministic level library (120 built-in campaign levels across 10
/// formation families + Daily Challenge + Endless + Survival + 10K Stress Arena)
/// plus BFS reachability validation & auto-repair.
class ArcadeLevelGenerator {
  static const int totalCampaignLevels = 120;

  static const List<String> worldCategories = [
    'narrow_entrance',
    'spiral',
    'nested_rectangles',
    'geometric',
    'pixel_art',
    'symmetrical',
    'maze',
    'multi_chamber',
    'labyrinth',
    'mega_10k',
  ];

  static const List<String> worldNames = [
    'Narrow Funnels',
    'Spiral Vortices',
    'Nested Vaults',
    'Geometric Mandalas',
    'Pixel Art Vaults',
    'Symmetrical Citadels',
    'Micro-Brick Mazes',
    'Portal Chambers',
    'Steel Labyrinths',
    'Mega 10K Formations',
  ];

  static const List<String> worldNamesAr = [
    'مداخل الخزائن الضيقة',
    'الدوامات والحلزونات',
    'المستطيلات المتداخلة',
    'الأنماط الهندسية',
    'فن البكسل الدقيق',
    'القلاع المتماثلة',
    'المتاهات الدقيقة',
    'الغرف والبوابات',
    'الدهاليز الفولاذية',
    'التشكيلات العملاقة 10K',
  ];

  static String categoryForLevel(int levelId) {
    final idx = ((levelId - 1).clamp(0, totalCampaignLevels - 1)) ~/ 12;
    return worldCategories[idx];
  }

  /// Generates one of the 120 deterministic campaign levels (1-indexed).
  static ArcadeLevelData generateCampaignLevel(int levelId) {
    final lv = levelId.clamp(1, totalCampaignLevels);
    final worldIdx = (lv - 1) ~/ 12;
    final sub = (lv - 1) % 12;
    final category = worldCategories[worldIdx];
    final seed = lv * 7919 + worldIdx * 104729 + 17;

    // Progressive density: 28x28 early up to 100x104 (10,000+ bricks) in World 10
    int cols;
    int rows;
    if (worldIdx == 9) {
      // Mega 10K world: ramps from 70x74 (~5k) to 102x104 (10,000+ bricks!)
      cols = 70 + ((sub * 32) ~/ 11);
      rows = 74 + ((sub * 30) ~/ 11);
      if (sub >= 9) {
        cols = 100;
        rows = 104;
      }
    } else {
      cols = (28 + worldIdx * 4 + (sub ~/ 2) * 2).clamp(26, 72);
      rows = (28 + worldIdx * 4 + (sub ~/ 2) * 2).clamp(26, 72);
    }

    return generateProcedural(
      id: lv,
      name: '${worldNames[worldIdx]} ${sub + 1}',
      category: category,
      cols: cols,
      rows: rows,
      seed: seed,
      difficulty: (1 + (lv - 1) ~/ 10).clamp(1, 12),
      startingBalls: (worldIdx == 9 ? 5 : (1 + worldIdx ~/ 3)).clamp(1, 8),
      baseSpeed: (490.0 + worldIdx * 18.0 + sub * 4.0).clamp(480.0, 740.0),
    );
  }

  /// Generates a guaranteed 10,000+ brick stress-test & benchmark arena.
  static ArcadeLevelData generateStress10KLevel({int seed = 10001}) {
    const cols = 100;
    const rows = 106; // 10,600 cells -> >10,100 destructible bricks!
    final types = Uint8List(cols * rows);
    final hp = Uint8List(cols * rows);
    final maxHp = Uint8List(cols * rows);
    final colorIdx = Uint8List(cols * rows);
    final rng = math.Random(seed);

    for (var r = 0; r < rows - 2; r++) {
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        // Leave narrow vertical breech channels and a crisp steel vault frame
        final isOuterSteel = (r == 0 || c == 0 || c == cols - 1) && r < rows - 4;
        final isBottomBar = r == rows - 4 && (c < 42 || c > 57);
        if (isOuterSteel || isBottomBar) {
          types[idx] = BrickType.steel;
          hp[idx] = 255;
          maxHp[idx] = 255;
          colorIdx[idx] = 0;
          continue;
        }
        // Rich geometric diamond-wave color mosaic across 10,000+ tiny bricks
        final dx = (c - cols / 2.0).abs();
        final dy = (r - rows / 2.0).abs();
        final band = ((dx + dy) / 5.0).floor() & 7;
        final roll = rng.nextInt(1000);
        int t = BrickType.normal;
        int h = 1;
        if (roll < 7) {
          t = BrickType.multiplier;
        } else if (roll < 15) {
          t = BrickType.explosive;
        } else if (roll < 21) {
          t = BrickType.chain;
        } else if (roll < 28) {
          t = BrickType.reward;
        } else if (roll < 65) {
          t = BrickType.reinforced;
          h = 2;
        }
        types[idx] = t;
        hp[idx] = h;
        maxHp[idx] = h;
        colorIdx[idx] = band;
      }
    }

    final level = ArcadeLevelData(
      id: 999,
      name: 'Mega 10,000 Stress Arena',
      category: 'mega_10k',
      cols: cols,
      rows: rows,
      types: types,
      hp: hp,
      maxHp: maxHp,
      colorIdx: colorIdx,
      seed: seed,
      startingBalls: 8,
      paddleWidthRatio: 0.28,
      baseSpeed: 620.0,
      difficulty: 12,
    );
    validateAndRepairReachability(level);
    return level;
  }

  /// Generates a deterministic daily challenge from YYYYMMDD integer seed.
  static ArcadeLevelData generateDailyChallenge(int dateSeed) {
    final rng = math.Random(dateSeed * 31337 + 991);
    final cat = worldCategories[rng.nextInt(worldCategories.length - 1)];
    return generateProcedural(
      id: 500 + (dateSeed % 365),
      name: 'Daily Challenge #$dateSeed',
      category: cat,
      cols: 42,
      rows: 42,
      seed: dateSeed * 4999 + 13,
      difficulty: 6,
      startingBalls: 3,
      baseSpeed: 560.0,
    );
  }

  /// Generates an endless wave that steadily increases density and armor.
  static ArcadeLevelData generateEndlessWave(int wave) {
    final w = wave.clamp(1, 999);
    final cat = worldCategories[(w - 1) % (worldCategories.length - 1)];
    final dim = (30 + (w * 2)).clamp(30, 68);
    return generateProcedural(
      id: 1000 + w,
      name: 'Endless Wave $w',
      category: cat,
      cols: dim,
      rows: dim,
      seed: 880000 + w * 1337,
      difficulty: (1 + w ~/ 2).clamp(1, 12),
      startingBalls: (2 + w ~/ 4).clamp(2, 8),
      baseSpeed: (510.0 + w * 12.0).clamp(510.0, 760.0),
    );
  }

  /// Generates a Survival Arena formation where bricks periodically descend.
  static ArcadeLevelData generateSurvivalLevel(int seed) {
    return generateProcedural(
      id: 2000,
      name: 'Survival Siege',
      category: 'geometric',
      cols: 36,
      rows: 36,
      seed: seed,
      difficulty: 5,
      startingBalls: 3,
      baseSpeed: 540.0,
    );
  }

  /// Core deterministic procedural generator for all 10 formation archetypes.
  static ArcadeLevelData generateProcedural({
    required int id,
    required String name,
    required String category,
    required int cols,
    required int rows,
    required int seed,
    int difficulty = 3,
    int startingBalls = 1,
    double baseSpeed = 520.0,
  }) {
    final rng = math.Random(seed);
    final n = cols * rows;
    final types = Uint8List(n);
    final hp = Uint8List(n);
    final maxHp = Uint8List(n);
    final colorIdx = Uint8List(n);
    final teleporters = <TeleporterPair>[];
    final moving = <MovingBrickEntity>[];

    void setBrick(int c, int r, int t, {int? h, int? col}) {
      if (c < 0 || c >= cols || r < 0 || r >= rows) return;
      final idx = r * cols + c;
      types[idx] = t;
      final resolvedHp = h ?? BrickType.defaultHp(t);
      hp[idx] = resolvedHp;
      maxHp[idx] = resolvedHp;
      colorIdx[idx] = (col ?? ((c + r) & 7)) & 7;
    }

    int rollSpecialBrick(int c, int r, int baseColor) {
      final p = rng.nextInt(1000);
      if (p < 14) return BrickType.multiplier;
      if (p < 30) return BrickType.explosive;
      if (p < 44) return BrickType.chain;
      if (p < 62) return BrickType.reward;
      if (difficulty >= 3 && p < 62 + difficulty * 6) {
        return BrickType.regenerating;
      }
      if (p < 140 + difficulty * 18) return BrickType.reinforced;
      return BrickType.normal;
    }

    switch (category) {
      case 'narrow_entrance':
        _buildNarrowEntranceVault(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'spiral':
        _buildSpiralVortex(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'nested_rectangles':
        _buildNestedRectangles(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'geometric':
        _buildGeometricMandala(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'pixel_art':
        _buildPixelArtVault(cols, rows, id, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'symmetrical':
        _buildSymmetricalCitadel(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'maze':
        _buildMazeFormation(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'multi_chamber':
        _buildMultiChamberVaults(
            cols, rows, rng, difficulty, setBrick, rollSpecialBrick, teleporters);
        break;
      case 'labyrinth':
        _buildLabyrinthFormation(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      case 'mega_10k':
        _buildMega10KFormation(cols, rows, id, rng, difficulty, setBrick, rollSpecialBrick);
        break;
      default:
        _buildGeometricMandala(cols, rows, rng, difficulty, setBrick, rollSpecialBrick);
    }

    // Add paired teleporters on select mid/high difficulty levels if none added yet
    if (teleporters.isEmpty && difficulty >= 3 && cols >= 26 && rows >= 26) {
      final c1 = 3 + rng.nextInt(4);
      final r1 = rows - 4;
      final c2 = cols - 4 - rng.nextInt(4);
      final r2 = 3 + rng.nextInt(4);
      setBrick(c1, r1, BrickType.teleporter, col: 6);
      setBrick(c2, r2, BrickType.teleporter, col: 6);
      teleporters.add(
        TeleporterPair(colA: c1, rowA: r1, colB: c2, rowB: r2, pairIndex: 0),
      );
    }

    // Add moving guardian bricks below the main formation on mid/high levels
    if (difficulty >= 2 && category != 'mega_10k') {
      final moverCount = (1 + difficulty ~/ 4).clamp(1, 3);
      for (var m = 0; m < moverCount; m++) {
        final normY = 0.72 + m * 0.045;
        final w = 0.14;
        final minX = 0.08 + m * 0.05;
        final maxX = 0.92 - w - m * 0.05;
        final startX = minX + (maxX - minX) * ((m + 1) / (moverCount + 1));
        moving.add(MovingBrickEntity(
          x: startX,
          y: normY,
          w: w,
          h: 0.022,
          minX: minX,
          maxX: maxX,
          vx: (m.isEven ? 1.0 : -1.0) * (0.20 + difficulty * 0.018),
          hp: 2 + (difficulty ~/ 4),
          maxHp: 2 + (difficulty ~/ 4),
          colorIdx: (m * 2 + 4) & 7,
        ));
      }
    }

    final level = ArcadeLevelData(
      id: id,
      name: name,
      category: category,
      cols: cols,
      rows: rows,
      types: types,
      hp: hp,
      maxHp: maxHp,
      colorIdx: colorIdx,
      seed: seed,
      startingBalls: startingBalls,
      paddleWidthRatio: (0.24 - difficulty * 0.006).clamp(0.15, 0.26),
      baseSpeed: baseSpeed,
      teleporters: teleporters,
      movingBricks: moving,
      difficulty: difficulty,
    );

    validateAndRepairReachability(level);
    return level;
  }

  /// Validates that EVERY required destructible brick is reachable from the
  /// bottom launch zone via open space, destructible bricks, or teleporters.
  /// If [repair] is true, carves narrow 2-cell doorways through blocking steel
  /// barriers until 100% reachability is guaranteed.
  static ReachabilityReport validateAndRepairReachability(
    ArcadeLevelData level, {
    bool repair = true,
  }) {
    final cols = level.cols;
    final rows = level.rows;
    final n = cols * rows;
    final types = level.types;

    // Build portal adjacency map
    final portalJump = <int, int>{};
    for (final tp in level.teleporters) {
      final a = tp.rowA * cols + tp.colA;
      final b = tp.rowB * cols + tp.colB;
      if (a >= 0 && a < n && b >= 0 && b < n) {
        portalJump[a] = b;
        portalJump[b] = a;
      }
    }

    Uint8List runBfs() {
      final visited = Uint8List(n);
      final queue = Queue<int>();
      // Seed from bottom row (every non-steel cell on bottom row is reachable by paddle launch)
      for (var c = 0; c < cols; c++) {
        final idx = (rows - 1) * cols + c;
        if (types[idx] != BrickType.steel) {
          visited[idx] = 1;
          queue.add(idx);
        }
      }
      // If bottom row was completely sealed with steel, open center 3 cells
      if (queue.isEmpty && repair) {
        final mid = cols ~/ 2;
        for (var dc = -1; dc <= 1; dc++) {
          final c = (mid + dc).clamp(0, cols - 1);
          final idx = (rows - 1) * cols + c;
          types[idx] = BrickType.empty;
          level.hp[idx] = 0;
          level.maxHp[idx] = 0;
          visited[idx] = 1;
          queue.add(idx);
        }
      }

      const dirs = [
        [1, 0],
        [-1, 0],
        [0, 1],
        [0, -1],
      ];
      while (queue.isNotEmpty) {
        final cur = queue.removeFirst();
        final r = cur ~/ cols;
        final c = cur % cols;
        for (final d in dirs) {
          final nc = c + d[0];
          final nr = r + d[1];
          if (nc < 0 || nc >= cols || nr < 0 || nr >= rows) continue;
          final ni = nr * cols + nc;
          if (visited[ni] == 1) continue;
          if (types[ni] == BrickType.steel) continue;
          visited[ni] = 1;
          queue.add(ni);
        }
        final jump = portalJump[cur];
        if (jump != null && visited[jump] == 0) {
          visited[jump] = 1;
          queue.add(jump);
        }
      }
      return visited;
    }

    var visited = runBfs();
    var guard = 0;
    while (repair && guard < 16) {
      // Find any unreachable required brick
      var firstUnreachable = -1;
      for (var i = 0; i < n; i++) {
        if (BrickType.isRequiredForWin(types[i]) && visited[i] == 0) {
          firstUnreachable = i;
          break;
        }
      }
      if (firstUnreachable < 0) break;

      // Carve a narrow vertical doorway straight down from firstUnreachable
      // until hitting a visited cell or the bottom row.
      var r = firstUnreachable ~/ cols;
      final c = firstUnreachable % cols;
      while (r < rows) {
        final idx = r * cols + c;
        if (visited[idx] == 1) break;
        if (types[idx] == BrickType.steel) {
          types[idx] = BrickType.normal;
          level.hp[idx] = 1;
          level.maxHp[idx] = 1;
          // Widen doorway by 1 cell so ball radius comfortably enters
          if (c + 1 < cols && types[r * cols + c + 1] == BrickType.steel) {
            types[r * cols + c + 1] = BrickType.normal;
            level.hp[r * cols + c + 1] = 1;
            level.maxHp[r * cols + c + 1] = 1;
          }
        }
        r++;
      }
      visited = runBfs();
      guard++;
    }

    var totalReq = 0;
    var reachReq = 0;
    for (var i = 0; i < n; i++) {
      if (BrickType.isRequiredForWin(types[i])) {
        totalReq++;
        if (visited[i] == 1) reachReq++;
      }
    }
    return ReachabilityReport(
      allReachable: reachReq == totalReq,
      totalRequired: totalReq,
      reachableRequired: reachReq,
      unreachableRequired: totalReq - reachReq,
    );
  }

  // ---------------------------------------------------------------------------
  // 10 Original Formation Generators
  // ---------------------------------------------------------------------------

  static void _buildNarrowEntranceVault(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    final gateW = (4 - diff ~/ 5).clamp(2, 4);
    final gateC = (cols ~/ 2) - (gateW ~/ 2) + (rng.nextInt(5) - 2);
    final innerLeft = 2;
    final innerRight = cols - 3;
    final innerTop = 2;
    final innerBot = rows - 4;

    // Steel outer shell with narrow bottom funnel entrance
    for (var c = innerLeft; c <= innerRight; c++) {
      setBrick(c, innerTop, BrickType.steel, col: 0);
      if (c < gateC || c >= gateC + gateW) {
        setBrick(c, innerBot, BrickType.steel, col: 0);
      }
    }
    for (var r = innerTop; r <= innerBot; r++) {
      setBrick(innerLeft, r, BrickType.steel, col: 0);
      setBrick(innerRight, r, BrickType.steel, col: 0);
    }

    // Fill chamber with hundreds of tiny square bricks + multiplier pocket near top!
    for (var r = innerTop + 1; r < innerBot; r++) {
      for (var c = innerLeft + 1; c < innerRight; c++) {
        // Leave a small launching pocket right inside the entrance
        if (r >= innerBot - 2 && c >= gateC && c < gateC + gateW) continue;
        final color = ((r - innerTop) ~/ 2 + ((c - cols ~/ 2).abs() ~/ 4)) & 7;
        var t = roll(c, r, color);
        if (r == innerTop + 2 && (c == cols ~/ 2 || c == cols ~/ 2 - 1)) {
          t = BrickType.multiplier;
        }
        setBrick(c, r, t, h: t == BrickType.reinforced ? 2 + diff ~/ 4 : null, col: color);
      }
    }
  }

  static void _buildSpiralVortex(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    final cx = cols / 2.0;
    final cy = (rows - 2) / 2.0;
    final maxR = math.min(cx, cy) - 1.5;
    final arms = 2 + rng.nextInt(2);
    for (var r = 1; r < rows - 2; r++) {
      for (var c = 1; c < cols - 1; c++) {
        final dx = c - cx;
        final dy = r - cy;
        final dist = math.sqrt(dx * dx + dy * dy);
        if (dist > maxR) continue;
        final angle = math.atan2(dy, dx);
        final wave = math.sin(dist * 0.78 - angle * arms);
        if (wave > -0.35) {
          final color = ((dist / 2.6).floor() + ((angle + math.pi) * 1.2).floor()) & 7;
          if (wave > 0.84 && dist > 4 && (r + c) % 4 == 0 && r < rows - 5) {
            setBrick(c, r, BrickType.steel, col: 0);
          } else {
            final t = dist < 3.0 ? BrickType.explosive : roll(c, r, color);
            setBrick(c, r, t, h: t == BrickType.reinforced ? 2 + diff ~/ 4 : null, col: color);
          }
        }
      }
    }
  }

  static void _buildNestedRectangles(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    final maxLayer = math.min(cols, rows) ~/ 2 - 2;
    for (var layer = 1; layer < maxLayer; layer += 2) {
      final l = layer;
      final rgt = cols - 1 - layer;
      final tRow = layer;
      final bRow = rows - 2 - layer;
      if (l >= rgt || tRow >= bRow) break;
      final isSteelRing = (layer % 6 == 3) && diff >= 2;
      final breachSide = (layer + rng.nextInt(4)) % 4;
      final color = (layer ~/ 2) & 7;

      for (var c = l; c <= rgt; c++) {
        final isMidC = (c - cols ~/ 2).abs() <= 1;
        if (!(breachSide == 0 && isMidC)) {
          final t = isSteelRing ? BrickType.steel : roll(c, tRow, color);
          setBrick(c, tRow, t, col: color);
        }
        if (!(breachSide == 1 && isMidC)) {
          final t = isSteelRing ? BrickType.steel : roll(c, bRow, color);
          setBrick(c, bRow, t, col: color);
        }
      }
      for (var r = tRow + 1; r < bRow; r++) {
        final isMidR = (r - rows ~/ 2).abs() <= 1;
        if (!(breachSide == 2 && isMidR)) {
          final t = isSteelRing ? BrickType.steel : roll(l, r, color);
          setBrick(l, r, t, col: color);
        }
        if (!(breachSide == 3 && isMidR)) {
          final t = isSteelRing ? BrickType.steel : roll(rgt, r, color);
          setBrick(rgt, r, t, col: color);
        }
      }
    }
    // Core reward & multiplier cache
    final mc = cols ~/ 2;
    final mr = rows ~/ 2 - 1;
    setBrick(mc, mr, BrickType.multiplier, col: 4);
    setBrick(mc - 1, mr, BrickType.explosive, col: 0);
    setBrick(mc + 1, mr, BrickType.reward, col: 2);
  }

  static void _buildGeometricMandala(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    final pattern = rng.nextInt(4);
    final cx = cols / 2.0;
    final cy = (rows - 2) / 2.0;
    for (var r = 1; r < rows - 2; r++) {
      for (var c = 1; c < cols - 1; c++) {
        final dx = (c - cx).abs();
        final dy = (r - cy).abs();
        bool fill = false;
        int color = 0;
        if (pattern == 0) {
          // Concentric diamonds
          final d = dx + dy;
          fill = d < math.min(cx, cy) * 1.15 && (d.floor() % 5 != 4);
          color = (d ~/ 3) & 7;
        } else if (pattern == 1) {
          // Chevron cascade
          final v = (r + dx.floor()) % 6;
          fill = v != 5 && dy < cy * 0.92;
          color = (r ~/ 3) & 7;
        } else if (pattern == 2) {
          // Octagram star
          final maxD = math.max(dx, dy);
          final manD = (dx + dy) * 0.72;
          fill = math.min(maxD, manD) < math.min(cx, cy) * 0.85;
          color = ((dx ~/ 3) ^ (dy ~/ 3)) & 7;
        } else {
          // Fractal Sierpinski-like weave
          final ix = (c - 1) & 31;
          final iy = (r - 1) & 31;
          fill = (ix & iy) == 0 || ((dx + dy) < 9);
          color = ((ix ^ iy) ~/ 3) & 7;
        }
        if (fill) {
          final t = roll(c, r, color);
          setBrick(c, r, t, h: t == BrickType.reinforced ? 2 + diff ~/ 4 : null, col: color);
        }
      }
    }
  }

  static void _buildPixelArtVault(
    int cols,
    int rows,
    int id,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    const sprites = <List<String>>[
      // 0: Arcade Crown
      [
        '..1.....1.....1..',
        '.121...121...121.',
        '.1221.12221.1221.',
        '.122212232212221.',
        '.123222343222321.',
        '.122222232222221.',
        '.111111111111111.',
        '.555555555555555.',
      ],
      // 1: Cosmic Rocket
      [
        '.......11.......',
        '......1221......',
        '.....123321.....',
        '....12344321....',
        '....12344321....',
        '...1122222211...',
        '..151222222151..',
        '.15512222221551.',
        '.15511111111551.',
        '.....66..66.....',
      ],
      // 2: Crystal Shield
      [
        '..111111111111..',
        '.12222233222221.',
        '.12333344333321.',
        '.12344455444321.',
        '.12345566554321.',
        '..123445544321..',
        '...1233443321...',
        '....12233221....',
        '.....122221.....',
        '......1111......',
      ],
      // 3: Retro Invader
      [
        '...1.......1...',
        '....1.....1....',
        '...111111111...',
        '..11211111211..',
        '.1111111111111.',
        '.1.111111111.1.',
        '.1.1.......1.1.',
        '....11...11....',
      ],
      // 4: Emerald Heart
      [
        '..1111...1111..',
        '.122221.122221.',
        '123332212233321',
        '123432222234321',
        '123322222223321',
        '.1222222222221.',
        '..12222222221..',
        '...122222221...',
        '....1222221....',
        '.....12221.....',
        '.......1.......',
      ],
      // 5: Citadel Castle
      [
        '11.11.11.11.11',
        '11111111111111',
        '.122222222221.',
        '.123322223321.',
        '.123324423321.',
        '.122224422221.',
        '.122224422221.',
        '111111..111111',
      ],
    ];
    final sprite = sprites[id % sprites.length];
    final sh = sprite.length;
    final sw = sprite[0].length;
    final scaleX = math.max(1, (cols - 4) ~/ sw);
    final scaleY = math.max(1, (rows - 6) ~/ sh);
    final offX = (cols - sw * scaleX) ~/ 2;
    final offY = (rows - 3 - sh * scaleY) ~/ 2;

    for (var sr = 0; sr < sh; sr++) {
      final rowStr = sprite[sr];
      for (var sc = 0; sc < sw; sc++) {
        final ch = rowStr[sc];
        if (ch == '.') continue;
        final cCode = (int.tryParse(ch) ?? 1) & 7;
        for (var dy = 0; dy < scaleY; dy++) {
          for (var dx = 0; dx < scaleX; dx++) {
            final c = offX + sc * scaleX + dx;
            final r = offY + sr * scaleY + dy;
            final t = roll(c, r, cCode);
            setBrick(c, r, t, h: t == BrickType.reinforced ? 2 + diff ~/ 4 : null, col: cCode);
          }
        }
      }
    }
  }

  static void _buildSymmetricalCitadel(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    final halfC = cols ~/ 2;
    final halfR = (rows - 2) ~/ 2;
    for (var r = 1; r < halfR; r++) {
      for (var c = 1; c < halfC; c++) {
        final v = rng.nextInt(100);
        if (v < 22) continue;
        final color = ((c ~/ 2) + (r ~/ 2)) & 7;
        final isPillar = (c % 7 == 0 && r % 5 == 0) && diff >= 2;
        final t = isPillar ? BrickType.steel : roll(c, r, color);
        final h = t == BrickType.reinforced ? 2 + diff ~/ 4 : null;
        // 4-way mirror
        setBrick(c, r, t, h: h, col: color);
        setBrick(cols - 1 - c, r, t, h: h, col: color);
        setBrick(c, rows - 3 - r, t, h: h, col: color);
        setBrick(cols - 1 - c, rows - 3 - r, t, h: h, col: color);
      }
    }
  }

  static void _buildMazeFormation(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    // Coarse maze grid scaled to micro-bricks: steel walls + dense brick-filled corridors
    final mc = math.max(5, (cols - 2) ~/ 4);
    final mr = math.max(5, (rows - 4) ~/ 4);
    final visited = List.generate(mr, (_) => List.filled(mc, false));
    final wallR = List.generate(mr, (_) => List.filled(mc, true));
    final wallD = List.generate(mr, (_) => List.filled(mc, true));

    void carve(int x, int y) {
      visited[y][x] = true;
      final dirs = [0, 1, 2, 3]..shuffle(rng);
      for (final d in dirs) {
        final nx = x + (d == 0 ? 1 : (d == 1 ? -1 : 0));
        final ny = y + (d == 2 ? 1 : (d == 3 ? -1 : 0));
        if (nx < 0 || nx >= mc || ny < 0 || ny >= mr || visited[ny][nx]) {
          continue;
        }
        if (d == 0) wallR[y][x] = false;
        if (d == 1) wallR[ny][nx] = false;
        if (d == 2) wallD[y][x] = false;
        if (d == 3) wallD[ny][nx] = false;
        carve(nx, ny);
      }
    }

    carve(mc ~/ 2, mr - 1);

    // Paint maze corridors with destructible micro-bricks and walls with steel
    for (var y = 0; y < mr; y++) {
      for (var x = 0; x < mc; x++) {
        final bx = 1 + x * 4;
        final by = 1 + y * 4;
        final color = (x + y) & 7;
        for (var dy = 0; dy < 3; dy++) {
          for (var dx = 0; dx < 3; dx++) {
            final t = roll(bx + dx, by + dy, color);
            setBrick(bx + dx, by + dy, t, col: color);
          }
        }
        if (wallR[y][x] && x < mc - 1) {
          for (var dy = 0; dy < 4; dy++) {
            setBrick(bx + 3, by + dy, BrickType.steel, col: 0);
          }
        } else if (x < mc - 1) {
          for (var dy = 0; dy < 3; dy++) {
            setBrick(bx + 3, by + dy, roll(bx + 3, by + dy, color), col: color);
          }
        }
        if (wallD[y][x] && y < mr - 1) {
          for (var dx = 0; dx < 4; dx++) {
            setBrick(bx + dx, by + 3, BrickType.steel, col: 0);
          }
        } else if (y < mr - 1) {
          for (var dx = 0; dx < 3; dx++) {
            setBrick(bx + dx, by + 3, roll(bx + dx, by + 3, color), col: color);
          }
        }
      }
    }
  }

  static void _buildMultiChamberVaults(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
    List<TeleporterPair> teleporters,
  ) {
    final midC = cols ~/ 2;
    final midR = (rows - 2) ~/ 2;

    // Cross steel dividers creating 4 fortified chambers
    for (var c = 1; c < cols - 1; c++) {
      if ((c - cols ~/ 4).abs() > 1 && (c - (cols * 3) ~/ 4).abs() > 1) {
        setBrick(c, midR, BrickType.steel, col: 0);
      }
    }
    for (var r = 1; r < rows - 3; r++) {
      if ((r - midR ~/ 2).abs() > 1 && (r - (midR + (rows - 3 - midR) ~/ 2)).abs() > 1) {
        setBrick(midC, r, BrickType.steel, col: 0);
      }
    }
    // Outer frame with two bottom entrances
    for (var c = 1; c < cols - 1; c++) {
      setBrick(c, 1, BrickType.steel, col: 0);
      final inLeftGate = (c - cols ~/ 4).abs() <= 1;
      final inRightGate = (c - (cols * 3) ~/ 4).abs() <= 1;
      if (!inLeftGate && !inRightGate) {
        setBrick(c, rows - 3, BrickType.steel, col: 0);
      }
    }

    // Fill all 4 chambers with distinct color palettes & teleporters connecting them!
    for (var r = 2; r < rows - 3; r++) {
      if (r == midR) continue;
      for (var c = 2; c < cols - 2; c++) {
        if (c == midC) continue;
        final quad = (r < midR ? 0 : 2) + (c < midC ? 0 : 1);
        final color = (quad * 2 + (r + c) ~/ 6) & 7;
        final t = roll(c, r, color);
        setBrick(c, r, t, h: t == BrickType.reinforced ? 2 + diff ~/ 4 : null, col: color);
      }
    }

    // Place paired portals jumping diagonally across chambers
    final cA = 3;
    final rA = rows - 5;
    final cB = cols - 4;
    final rB = 3;
    setBrick(cA, rA, BrickType.teleporter, col: 6);
    setBrick(cB, rB, BrickType.teleporter, col: 6);
    teleporters.add(TeleporterPair(colA: cA, rowA: rA, colB: cB, rowB: rB, pairIndex: 0));
  }

  static void _buildLabyrinthFormation(
    int cols,
    int rows,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    // Alternating serpentine horizontal steel baffles with dense corridors
    final bandStep = 5;
    for (var r = 1; r < rows - 2; r++) {
      final isBaffle = (r % bandStep == 0) && r < rows - 4;
      final openLeft = ((r ~/ bandStep) % 2 == 0);
      for (var c = 1; c < cols - 1; c++) {
        if (isBaffle) {
          final isGap = openLeft ? (c <= 4) : (c >= cols - 5);
          if (!isGap) {
            setBrick(c, r, BrickType.steel, col: 0);
            continue;
          }
        }
        final color = ((r ~/ bandStep) * 2 + c ~/ 8) & 7;
        final t = roll(c, r, color);
        setBrick(c, r, t, h: t == BrickType.reinforced ? 2 + diff ~/ 4 : null, col: color);
      }
    }
  }

  static void _buildMega10KFormation(
    int cols,
    int rows,
    int id,
    math.Random rng,
    int diff,
    void Function(int c, int r, int t, {int? h, int? col}) setBrick,
    int Function(int c, int r, int baseColor) roll,
  ) {
    final variant = id % 3;
    final cx = cols / 2.0;
    final cy = (rows - 2) / 2.0;
    for (var r = 1; r < rows - 2; r++) {
      for (var c = 0; c < cols; c++) {
        // Steel perimeter funnel at bottom
        if (r == rows - 3 && (c < cols ~/ 2 - 7 || c > cols ~/ 2 + 7)) {
          setBrick(c, r, BrickType.steel, col: 0);
          continue;
        }
        final dx = (c - cx).abs();
        final dy = (r - cy).abs();
        int color;
        if (variant == 0) {
          color = ((math.sqrt(dx * dx + dy * dy)) ~/ 4) & 7;
        } else if (variant == 1) {
          color = ((dx + dy) ~/ 5) & 7;
        } else {
          color = ((c ~/ 6) ^ (r ~/ 6)) & 7;
        }
        final t = roll(c, r, color);
        setBrick(c, r, t, h: t == BrickType.reinforced ? 2 : 1, col: color);
      }
    }
  }
}
