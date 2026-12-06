/// Quds IDE v3.1.0 — 8 All-New Creative, Game, Math, Web & Engineering Studios:
///   #1  2D/3D Particle Effects Studio (`quds:game` / `quds:viz`)
///   #2  2D Tilemap & Level Painter (Collision Layer + Flood Fill + Export)
///   #3  Interactive Math & Formula Plotter (`quds:math` + Derivative/Integral/Roots)
///   #4  Vector Icon & SVG Studio (4-Size Live Preview + `.qapp` Icon / `ui.svg`)
///   #5  Realtime WebSocket & Event Stream Lab (`quds:web` / `quds:streams`)
///   #6  i18n & Localization Manager (AR / EN / FR Matrix + Missing Key Scanner)
///   #7  Visual State Machine Builder (Interactive Graph -> Exhaustive Quds `enum` + `match`)
///   #8  .env & Ed25519 Vault Config Manager (Env Diff + Masked Secrets + Key Generator)
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

// =============================================================================
// #1 — 2D/3D Particle Effects Studio (`quds:game` / `quds:viz`)
// =============================================================================

class QudsParticlePreset {
  const QudsParticlePreset({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.emitRate,
    required this.gravity,
    required this.speed,
    required this.spreadDeg,
    required this.lifeSec,
    required this.startColor,
    required this.endColor,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final int emitRate;
  final double gravity;
  final double speed;
  final double spreadDeg;
  final double lifeSec;
  final Color startColor;
  final Color endColor;
}

const List<QudsParticlePreset> qudsParticlePresets = [
  QudsParticlePreset(
    id: 'fire',
    nameAr: 'لهب ونار',
    nameEn: 'Blazing Fire',
    emitRate: 90,
    gravity: -120,
    speed: 115,
    spreadDeg: 42,
    lifeSec: 1.2,
    startColor: Color(0xFFFEF08A),
    endColor: Color(0xFFEF4444),
  ),
  QudsParticlePreset(
    id: 'magic',
    nameAr: 'انفجار سحري',
    nameEn: 'Arcane Burst',
    emitRate: 120,
    gravity: -20,
    speed: 145,
    spreadDeg: 360,
    lifeSec: 1.4,
    startColor: Color(0xFF38BDF8),
    endColor: Color(0xFFA855F7),
  ),
  QudsParticlePreset(
    id: 'sparks',
    nameAr: 'شرر معدني',
    nameEn: 'Metal Sparks',
    emitRate: 100,
    gravity: 260,
    speed: 185,
    spreadDeg: 110,
    lifeSec: 0.9,
    startColor: Color(0xFFFFFFFF),
    endColor: Color(0xFFF59E0B),
  ),
  QudsParticlePreset(
    id: 'smoke',
    nameAr: 'دخان كثيف',
    nameEn: 'Soft Smoke',
    emitRate: 45,
    gravity: -55,
    speed: 55,
    spreadDeg: 55,
    lifeSec: 2.2,
    startColor: Color(0xFFCBD5E1),
    endColor: Color(0xFF334155),
  ),
  QudsParticlePreset(
    id: 'rain',
    nameAr: 'مطر غزير',
    nameEn: 'Neon Rain',
    emitRate: 130,
    gravity: 340,
    speed: 160,
    spreadDeg: 14,
    lifeSec: 1.1,
    startColor: Color(0xFF7DD3FC),
    endColor: Color(0xFF0284C7),
  ),
  QudsParticlePreset(
    id: 'stars',
    nameAr: 'نجوم متلألئة',
    nameEn: 'Starfield',
    emitRate: 80,
    gravity: 0,
    speed: 95,
    spreadDeg: 360,
    lifeSec: 1.8,
    startColor: Color(0xFFFDE047),
    endColor: Color(0xFF34D399),
  ),
];

class QudsSimParticle {
  QudsSimParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.age,
    required this.maxAge,
    required this.size,
  });

  double x;
  double y;
  double vx;
  double vy;
  double age;
  double maxAge;
  double size;
}

/// Pure deterministic particle simulation step for unit testing & canvas rendering.
List<QudsSimParticle> stepQudsParticles({
  required List<QudsSimParticle> current,
  required QudsParticlePreset preset,
  required double dt,
  int seed = 42,
}) {
  final rng = math.Random(seed);
  final next = <QudsSimParticle>[];
  for (final p in current) {
    final newAge = p.age + dt;
    if (newAge >= p.maxAge) continue;
    p.vy += preset.gravity * dt;
    p.x += p.vx * dt;
    p.y += p.vy * dt;
    p.age = newAge;
    next.add(p);
  }
  final spawnCount = math.max(2, (preset.emitRate * dt).round());
  final spreadRad = preset.spreadDeg * math.pi / 180.0;
  for (var i = 0; i < spawnCount && next.length < 180; i++) {
    final angle = preset.id == 'rain'
        ? math.pi / 2 + (rng.nextDouble() - 0.5) * spreadRad
        : -math.pi / 2 + (rng.nextDouble() - 0.5) * spreadRad;
    final spd = preset.speed * (0.55 + rng.nextDouble() * 0.7);
    next.add(QudsSimParticle(
      x: preset.id == 'rain'
          ? (rng.nextDouble() - 0.5) * 260
          : (rng.nextDouble() - 0.5) * 16,
      y: preset.id == 'rain' ? -110 : 35,
      vx: math.cos(angle) * spd,
      vy: math.sin(angle) * spd,
      age: 0,
      maxAge: preset.lifeSec * (0.65 + rng.nextDouble() * 0.6),
      size: preset.id == 'smoke'
          ? 7.0 + rng.nextDouble() * 8.0
          : 2.8 + rng.nextDouble() * 4.5,
    ));
  }
  return next;
}

String _colorToHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Generates clean Quds 1.2 `quds:game` particle emitter code.
String generateQudsParticlesCode(QudsParticlePreset p) {
  return '''use quds:game as game

# Particle Effect: ${p.nameEn}
fx_${p.id} = game.particleEmitter(
  id: "${p.id}",
  rate: ${p.emitRate},
  speed: ${p.speed.toStringAsFixed(1)},
  gravity: ${p.gravity.toStringAsFixed(1)},
  spreadDeg: ${p.spreadDeg.toStringAsFixed(0)},
  lifetime: ${p.lifeSec.toStringAsFixed(2)},
  startColor: "${_colorToHex(p.startColor)}",
  endColor: "${_colorToHex(p.endColor)}",
)

game.spawnEffect(fx_${p.id}, x: 320, y: 240)
''';
}

class QudsParticleEffectsStudioWidget extends StatefulWidget {
  const QudsParticleEffectsStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsParticleEffectsStudioWidget> createState() =>
      _QudsParticleEffectsStudioWidgetState();
}

class _QudsParticleEffectsStudioWidgetState
    extends State<QudsParticleEffectsStudioWidget> {
  QudsParticlePreset _preset = qudsParticlePresets.first;
  late double _gravity;
  late double _speed;
  late int _emitRate;
  List<QudsSimParticle> _particles = [];
  bool _playing = false;
  int _tick = 0;
  Timer? _timer;

  QudsParticlePreset get _effectivePreset => QudsParticlePreset(
        id: _preset.id,
        nameAr: _preset.nameAr,
        nameEn: _preset.nameEn,
        emitRate: _emitRate,
        gravity: _gravity,
        speed: _speed,
        spreadDeg: _preset.spreadDeg,
        lifeSec: _preset.lifeSec,
        startColor: _preset.startColor,
        endColor: _preset.endColor,
      );

  @override
  void initState() {
    super.initState();
    _selectPreset(qudsParticlePresets[1]); // Arcane Burst looks vibrant!
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _selectPreset(QudsParticlePreset p) {
    _preset = p;
    _gravity = p.gravity;
    _speed = p.speed;
    _emitRate = p.emitRate;
    _particles = [];
    for (var i = 0; i < 34; i++) {
      _particles = stepQudsParticles(
        current: _particles,
        preset: _effectivePreset,
        dt: 0.03,
        seed: 100 + i * 17,
      );
    }
  }

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _timer?.cancel();
    if (_playing) {
      _timer = Timer.periodic(const Duration(milliseconds: 30), (_) {
        if (!mounted) return;
        setState(() {
          _tick++;
          _particles = stepQudsParticles(
            current: _particles,
            preset: _effectivePreset,
            dt: 0.03,
            seed: 500 + _tick * 13,
          );
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);
    final code = generateQudsParticlesCode(_effectivePreset);

    return Material(
      key: const Key('ide_particles_studio_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.auto_awesome_rounded,
            accent: const Color(0xFFA855F7),
            title: widget.arabic
                ? 'استوديو الجسيمات والمؤثرات البصرية (quds:game Particles)'
                : '2D/3D Particle Effects Studio (quds:game)',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilledButton.icon(
                key: const Key('ide_particles_play_btn'),
                onPressed: _togglePlay,
                style: FilledButton.styleFrom(
                  backgroundColor: _playing
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF10B981),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: Icon(_playing ? Icons.pause : Icons.play_arrow, size: 15),
                label: Text(
                  _playing
                      ? (widget.arabic ? 'إيقاف' : 'Pause')
                      : (widget.arabic ? 'تشغيل' : 'Play'),
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_particles_insert_btn'),
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF9333EA),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'إدراج كود المؤثر' : 'Insert Effect',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Controls
                SizedBox(
                  width: 260,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.arabic ? 'مؤثرات جاهزة' : 'Effect Presets',
                            style: TextStyle(
                                color: text,
                                fontWeight: FontWeight.w700,
                                fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final p in qudsParticlePresets)
                                ChoiceChip(
                                  key: Key('ide_particle_preset_${p.id}'),
                                  label: Text(
                                    widget.arabic ? p.nameAr : p.nameEn,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: _preset.id == p.id,
                                  onSelected: (_) =>
                                      setState(() => _selectPreset(p)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _compactSlider(
                            context,
                            widget.arabic ? 'معدل الانبعاث' : 'Emit Rate',
                            '$_emitRate /s',
                            _emitRate.toDouble(),
                            15,
                            180,
                            (v) => setState(() => _emitRate = v.round()),
                            text,
                            muted,
                          ),
                          _compactSlider(
                            context,
                            widget.arabic ? 'السرعة' : 'Speed',
                            '${_speed.round()} px/s',
                            _speed,
                            20,
                            260,
                            (v) => setState(() => _speed = v),
                            text,
                            muted,
                          ),
                          _compactSlider(
                            context,
                            widget.arabic ? 'الجاذبية' : 'Gravity',
                            '${_gravity.round()}',
                            _gravity,
                            -220,
                            360,
                            (v) => setState(() => _gravity = v),
                            text,
                            muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Live Canvas
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF070B14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _ParticlesCanvasPainter(
                              particles: _particles,
                              preset: _effectivePreset,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              '${_preset.nameEn} • ${_particles.length} active particles • ${_colorToHex(_preset.startColor)} → ${_colorToHex(_preset.endColor)}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                color: Color(0xFFE9D5FF),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Code
                Expanded(
                  flex: 3,
                  child: _codeSidePanel(
                    title: widget.arabic
                        ? 'كود quds:game المولّد'
                        : 'Generated quds:game Code',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFFD8B4FE),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ParticlesCanvasPainter extends CustomPainter {
  const _ParticlesCanvasPainter({
    required this.particles,
    required this.preset,
  });

  final List<QudsSimParticle> particles;
  final QudsParticlePreset preset;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // Subtle radial glow at emitter origin
    final origin = center + Offset(0, preset.id == 'rain' ? -90 : 35);
    canvas.drawCircle(
      origin,
      48,
      Paint()..color = preset.startColor.withValues(alpha: 0.10),
    );

    for (final p in particles) {
      final t = (p.age / p.maxAge).clamp(0.0, 1.0);
      final color = Color.lerp(preset.startColor, preset.endColor, t)!;
      final alpha = (1.0 - t).clamp(0.05, 1.0);
      final pos = center + Offset(p.x, p.y);
      final r = p.size * (1.0 - t * 0.45);
      canvas.drawCircle(
        pos,
        r * 2.1,
        Paint()..color = color.withValues(alpha: alpha * 0.22),
      );
      canvas.drawCircle(
        pos,
        r,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlesCanvasPainter oldDelegate) => true;
}

// =============================================================================
// #2 — 2D Tilemap & Level Painter (Collision Layer + Flood Fill + Export)
// =============================================================================

enum QudsTileKind {
  empty(0, 'فراغ', 'Empty', Color(0xFF0F172A), false),
  ground(1, 'أرضية', 'Ground', Color(0xFF10B981), true),
  brick(2, 'جدار', 'Brick', Color(0xFFD97706), true),
  water(3, 'ماء', 'Water', Color(0xFF0284C7), false),
  spike(4, 'فخ', 'Spike', Color(0xFFEF4444), true),
  coin(5, 'كنز', 'Coin', Color(0xFFFACC15), false),
  spawn(6, 'البداية', 'Spawn', Color(0xFF38BDF8), false),
  portal(7, 'البوابة', 'Portal', Color(0xFFA855F7), false);

  const QudsTileKind(
    this.code,
    this.labelAr,
    this.labelEn,
    this.color,
    this.solid,
  );

  final int code;
  final String labelAr;
  final String labelEn;
  final Color color;
  final bool solid;
}

/// Creates a rich playable 12×8 starter level grid.
List<List<QudsTileKind>> createDefaultTilemap() {
  const rows = 8;
  const cols = 12;
  final grid = List.generate(
    rows,
    (_) => List.filled(cols, QudsTileKind.empty),
  );
  // Floor
  for (var c = 0; c < cols; c++) {
    grid[7][c] = (c == 5 || c == 6) ? QudsTileKind.water : QudsTileKind.ground;
  }
  // Platforms
  for (var c = 2; c <= 4; c++) {
    grid[5][c] = QudsTileKind.brick;
  }
  for (var c = 7; c <= 10; c++) {
    grid[4][c] = QudsTileKind.brick;
  }
  // Collectibles, hazards, spawn & portal
  grid[6][1] = QudsTileKind.spawn;
  grid[4][3] = QudsTileKind.coin;
  grid[3][8] = QudsTileKind.coin;
  grid[3][9] = QudsTileKind.coin;
  grid[6][8] = QudsTileKind.spike;
  grid[3][10] = QudsTileKind.portal;
  return grid;
}

/// Flood-fills contiguous matching tiles starting at `(r, c)`.
void floodFillTilemap(
  List<List<QudsTileKind>> grid,
  int r,
  int c,
  QudsTileKind replacement,
) {
  if (grid.isEmpty ||
      r < 0 ||
      r >= grid.length ||
      c < 0 ||
      c >= grid[0].length) {
    return;
  }
  final target = grid[r][c];
  if (target == replacement) return;
  final stack = <(int, int)>[(r, c)];
  while (stack.isNotEmpty) {
    final (cr, cc) = stack.removeLast();
    if (cr < 0 || cr >= grid.length || cc < 0 || cc >= grid[0].length) continue;
    if (grid[cr][cc] != target) continue;
    grid[cr][cc] = replacement;
    stack.addAll([(cr + 1, cc), (cr - 1, cc), (cr, cc + 1), (cr, cc - 1)]);
  }
}

/// Exports the tilemap + collision mask into clean Quds 1.2 `quds:game` code.
String generateQudsTilemapCode(List<List<QudsTileKind>> grid) {
  final buf = StringBuffer()
    ..writeln('use quds:game as game')
    ..writeln('')
    ..writeln('# Level Tilemap (${grid[0].length}x${grid.length})')
    ..writeln('levelGrid = [');
  for (final row in grid) {
    buf.writeln('  [${row.map((t) => t.code).join(', ')}],');
  }
  buf
    ..writeln(']')
    ..writeln('')
    ..writeln(
        'tilemap = game.tilemap(grid: levelGrid, tileSize: 32, solidIds: [1, 2, 4])');
  return buf.toString();
}

class QudsTilemapEditorWidget extends StatefulWidget {
  const QudsTilemapEditorWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsTilemapEditorWidget> createState() =>
      _QudsTilemapEditorWidgetState();
}

class _QudsTilemapEditorWidgetState extends State<QudsTilemapEditorWidget> {
  late List<List<QudsTileKind>> _grid;
  QudsTileKind _brush = QudsTileKind.brick;
  bool _floodMode = false;
  bool _showCollision = true;

  @override
  void initState() {
    super.initState();
    _grid = createDefaultTilemap();
  }

  void _paintCell(int r, int c) {
    setState(() {
      if (_floodMode) {
        floodFillTilemap(_grid, r, c, _brush);
      } else {
        _grid[r][c] = _brush;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);
    final code = generateQudsTilemapCode(_grid);

    return Material(
      key: const Key('ide_tilemap_editor_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.grid_on_rounded,
            accent: const Color(0xFF10B981),
            title: widget.arabic
                ? 'محرر الخرائط والمستويات الشبكية (2D Tilemap Painter)'
                : '2D Tilemap & Level Painter',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilterChip(
                selected: _showCollision,
                label: Text(widget.arabic ? 'طبقة التصادم' : 'Collision',
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _showCollision = v),
              ),
              const SizedBox(width: 5),
              FilterChip(
                selected: _floodMode,
                label: Text(widget.arabic ? 'أداة الملء' : 'Flood Fill',
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _floodMode = v),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_tilemap_insert_btn'),
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'تصدير المستوى .quds' : 'Export .quds',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Palette sidebar
                SizedBox(
                  width: 175,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: ListView(
                      children: [
                        Text(
                          widget.arabic ? 'لوحة العناصر' : 'Tile Palette',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        for (final tile in QudsTileKind.values)
                          InkWell(
                            onTap: () => setState(() => _brush = tile),
                            borderRadius: BorderRadius.circular(7),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: _brush == tile
                                    ? tile.color.withValues(alpha: 0.22)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: _brush == tile ? tile.color : border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: tile.color,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      widget.arabic
                                          ? tile.labelAr
                                          : tile.labelEn,
                                      style: TextStyle(
                                          color: text,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Text(
                                    '${tile.code}',
                                    style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10.5,
                                        color: muted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Interactive Grid Canvas
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        for (var r = 0; r < _grid.length; r++)
                          Expanded(
                            child: Row(
                              children: [
                                for (var c = 0; c < _grid[r].length; c++)
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () => _paintCell(r, c),
                                      child: Container(
                                        margin: const EdgeInsets.all(1.5),
                                        decoration: BoxDecoration(
                                          color:
                                              _grid[r][c] == QudsTileKind.empty
                                                  ? const Color(0xFF111827)
                                                  : _grid[r][c].color,
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          border: Border.all(
                                            color: _showCollision &&
                                                    _grid[r][c].solid
                                                ? const Color(0xFFEF4444)
                                                : const Color(0xFF1E293B),
                                            width: _showCollision &&
                                                    _grid[r][c].solid
                                                ? 1.6
                                                : 0.7,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: _tileGlyph(_grid[r][c]),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Synced Quds code
                Expanded(
                  flex: 3,
                  child: _codeSidePanel(
                    title: widget.arabic
                        ? 'مصفوفة المستوى المولّدة'
                        : 'Generated Level Matrix',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF6EE7B7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _tileGlyph(QudsTileKind k) {
    switch (k) {
      case QudsTileKind.coin:
        return const Icon(Icons.star_rounded, size: 14, color: Colors.black87);
      case QudsTileKind.spawn:
        return const Icon(Icons.person_pin_circle_rounded,
            size: 14, color: Colors.white);
      case QudsTileKind.portal:
        return const Icon(Icons.cyclone_rounded, size: 14, color: Colors.white);
      case QudsTileKind.spike:
        return const Icon(Icons.change_history_rounded,
            size: 14, color: Colors.white);
      default:
        return null;
    }
  }
}

// =============================================================================
// #3 — Interactive Math & Formula Plotter (`quds:math` + Derivative/Integral)
// =============================================================================

/// Evaluates common mathematical expressions in `x`, `a`, `b` (`+ - * / ^`,
/// `sin`, `cos`, `tan`, `sqrt`, `abs`, `exp`, `ln`, `pi`).
double evaluateMathExpression(String expr, double x, double a, double b) {
  final s = expr.replaceAll(' ', '');
  var pos = 0;

  late double Function() parseExpr;

  double parseFactor() {
    if (pos < s.length && s[pos] == '-') {
      pos++;
      return -parseFactor();
    }
    if (pos < s.length && s[pos] == '+') {
      pos++;
      return parseFactor();
    }
    if (pos < s.length && s[pos] == '(') {
      pos++;
      final val = parseExpr();
      if (pos < s.length && s[pos] == ')') pos++;
      return val;
    }
    // Identifier / function
    if (pos < s.length && RegExp(r'[A-Za-z]').hasMatch(s[pos])) {
      final start = pos;
      while (pos < s.length && RegExp(r'[A-Za-z0-9_]').hasMatch(s[pos])) {
        pos++;
      }
      final name = s.substring(start, pos);
      if (pos < s.length && s[pos] == '(') {
        pos++;
        final arg = parseExpr();
        if (pos < s.length && s[pos] == ')') pos++;
        switch (name) {
          case 'sin':
            return math.sin(arg);
          case 'cos':
            return math.cos(arg);
          case 'tan':
            return math.tan(arg);
          case 'sqrt':
            return arg < 0 ? double.nan : math.sqrt(arg);
          case 'abs':
            return arg.abs();
          case 'exp':
            return math.exp(arg);
          case 'ln':
            return arg <= 0 ? double.nan : math.log(arg);
          default:
            return arg;
        }
      }
      switch (name) {
        case 'x':
          return x;
        case 'a':
          return a;
        case 'b':
          return b;
        case 'pi':
          return math.pi;
        case 'e':
          return math.e;
        default:
          return 0.0;
      }
    }
    // Number
    final start = pos;
    while (pos < s.length && RegExp(r'[0-9.]').hasMatch(s[pos])) {
      pos++;
    }
    if (start == pos) return 0.0;
    return double.tryParse(s.substring(start, pos)) ?? 0.0;
  }

  double parsePower() {
    var base = parseFactor();
    if (pos < s.length && s[pos] == '^') {
      pos++;
      final exp = parsePower();
      base = math.pow(base, exp).toDouble();
    }
    return base;
  }

  double parseTerm() {
    var val = parsePower();
    while (pos < s.length && (s[pos] == '*' || s[pos] == '/')) {
      final op = s[pos++];
      final rhs = parsePower();
      val = op == '*' ? val * rhs : (rhs == 0 ? double.nan : val / rhs);
    }
    return val;
  }

  parseExpr = () {
    var val = parseTerm();
    while (pos < s.length && (s[pos] == '+' || s[pos] == '-')) {
      final op = s[pos++];
      final rhs = parseTerm();
      val = op == '+' ? val + rhs : val - rhs;
    }
    return val;
  };

  try {
    return parseExpr();
  } catch (_) {
    return double.nan;
  }
}

/// Numerical definite integral via Simpson/Trapezoid rule over `[xMin, xMax]`.
double computeNumericalIntegral(
  String expr,
  double a,
  double b, {
  double xMin = -3.14,
  double xMax = 3.14,
  int steps = 200,
}) {
  final h = (xMax - xMin) / steps;
  var sum = 0.0;
  for (var i = 0; i <= steps; i++) {
    final x = xMin + i * h;
    final y = evaluateMathExpression(expr, x, a, b);
    if (!y.isFinite) continue;
    final w = (i == 0 || i == steps) ? 0.5 : 1.0;
    sum += w * y;
  }
  return sum * h;
}

/// Finds approximate real roots of `expr(x) = 0` in `[xMin, xMax]`.
List<double> findNumericalRoots(
  String expr,
  double a,
  double b, {
  double xMin = -6.0,
  double xMax = 6.0,
}) {
  final roots = <double>[];
  const steps = 240;
  final dx = (xMax - xMin) / steps;
  var prevX = xMin;
  var prevY = evaluateMathExpression(expr, prevX, a, b);
  for (var i = 1; i <= steps; i++) {
    final cx = xMin + i * dx;
    final cy = evaluateMathExpression(expr, cx, a, b);
    if (prevY.isFinite &&
        cy.isFinite &&
        prevY * cy <= 0 &&
        (cy - prevY).abs() > 1e-9) {
      final root = prevX - prevY * (cx - prevX) / (cy - prevY);
      if (roots.isEmpty || (root - roots.last).abs() > 0.12) {
        roots.add(root);
      }
    }
    prevX = cx;
    prevY = cy;
  }
  return roots;
}

String generateQudsMathPlotCode(String expr, double a, double b) {
  return '''use quds:math as math
use quds:viz as viz

a = ${a.toStringAsFixed(2)}
b = ${b.toStringAsFixed(2)}
f(x: double) -> double => $expr

xs = [for i in -60..60: i * 0.1]
ys = [for x in xs: f(x)]
viz.lineChart(title: "f(x) = $expr", x: xs, y: ys)
''';
}

class QudsMathPlotterStudioWidget extends StatefulWidget {
  const QudsMathPlotterStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsMathPlotterStudioWidget> createState() =>
      _QudsMathPlotterStudioWidgetState();
}

class _QudsMathPlotterStudioWidgetState
    extends State<QudsMathPlotterStudioWidget> {
  late final TextEditingController _exprCtrl;
  double _a = 2.0;
  double _b = 1.5;
  bool _showDerivative = true;

  @override
  void initState() {
    super.initState();
    _exprCtrl = TextEditingController(text: 'a*sin(b*x)*cos(0.5*x)');
  }

  @override
  void dispose() {
    _exprCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final expr =
        _exprCtrl.text.trim().isEmpty ? 'sin(x)' : _exprCtrl.text.trim();
    final integral =
        computeNumericalIntegral(expr, _a, _b, xMin: 0, xMax: math.pi);
    final roots = findNumericalRoots(expr, _a, _b);
    final code = generateQudsMathPlotCode(expr, _a, _b);

    return Material(
      key: const Key('ide_math_plotter_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.functions_rounded,
            accent: const Color(0xFF38BDF8),
            title: widget.arabic
                ? 'مختبر المعادلات والرسوم الرياضية (quds:math Plotter)'
                : 'Interactive Math & Formula Plotter (quds:math)',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilterChip(
                selected: _showDerivative,
                label: Text(widget.arabic ? "المشتقة f'(x)" : "f'(x)",
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _showDerivative = v),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_math_insert_btn'),
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'إدراج كود الرسم' : 'Insert Plot',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Formula & Sliders
                SizedBox(
                  width: 265,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _exprCtrl,
                            textDirection: TextDirection.ltr,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: Color(0xFF38BDF8),
                            ),
                            decoration: const InputDecoration(
                              labelText: 'f(x)',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 5,
                            runSpacing: 5,
                            children: [
                              for (final p in [
                                'a*sin(b*x)*cos(0.5*x)',
                                'a*x^2 - b',
                                'exp(-0.2*x^2)*cos(b*x)',
                                'a*sin(b*x)',
                              ])
                                ActionChip(
                                  label: Text(p,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10)),
                                  onPressed: () =>
                                      setState(() => _exprCtrl.text = p),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _compactSlider(
                            context,
                            'Parameter a',
                            _a.toStringAsFixed(2),
                            _a,
                            -4.0,
                            4.0,
                            (v) => setState(() => _a = v),
                            text,
                            muted,
                          ),
                          _compactSlider(
                            context,
                            'Parameter b',
                            _b.toStringAsFixed(2),
                            _b,
                            0.2,
                            4.0,
                            (v) => setState(() => _b = v),
                            text,
                            muted,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '∫₀^π f(x) dx = ${integral.toStringAsFixed(3)}',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: Color(0xFF34D399)),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Roots (${roots.length}): ${roots.take(4).map((r) => r.toStringAsFixed(2)).join(', ')}',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10.5,
                                      color: Color(0xFFFBBF24)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Live Cartesian Graph
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: CustomPaint(
                      painter: _MathPlotCanvasPainter(
                        expr: expr,
                        a: _a,
                        b: _b,
                        showDerivative: _showDerivative,
                        roots: roots,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                // Code
                Expanded(
                  flex: 3,
                  child: _codeSidePanel(
                    title: widget.arabic
                        ? 'كود quds:math وquds:viz'
                        : 'Generated quds:math Code',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF7DD3FC),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MathPlotCanvasPainter extends CustomPainter {
  const _MathPlotCanvasPainter({
    required this.expr,
    required this.a,
    required this.b,
    required this.showDerivative,
    required this.roots,
  });

  final String expr;
  final double a;
  final double b;
  final bool showDerivative;
  final List<double> roots;

  Offset _toScreen(double wx, double wy, Size size) {
    final sx = ((wx + 6.0) / 12.0) * size.width;
    final sy = size.height / 2 - (wy / 4.0) * (size.height / 2);
    return Offset(sx, sy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1;
    for (var x = -6; x <= 6; x++) {
      final p = _toScreen(x.toDouble(), 0, size);
      canvas.drawLine(Offset(p.dx, 0), Offset(p.dx, size.height), grid);
    }
    for (var y = -4; y <= 4; y++) {
      final p = _toScreen(0, y.toDouble(), size);
      canvas.drawLine(Offset(0, p.dy), Offset(size.width, p.dy), grid);
    }
    // Axes
    final axis = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 1.6;
    canvas.drawLine(
        Offset(0, size.height / 2), Offset(size.width, size.height / 2), axis);
    canvas.drawLine(
        Offset(size.width / 2, 0), Offset(size.width / 2, size.height), axis);

    // Shaded integral [0, pi]
    final fillPath = Path();
    final zeroPt = _toScreen(0, 0, size);
    fillPath.moveTo(zeroPt.dx, zeroPt.dy);
    for (var i = 0; i <= 60; i++) {
      final x = (i / 60.0) * math.pi;
      final y = evaluateMathExpression(expr, x, a, b);
      if (y.isFinite) {
        final pt = _toScreen(x, y.clamp(-4.2, 4.2), size);
        fillPath.lineTo(pt.dx, pt.dy);
      }
    }
    final piPt = _toScreen(math.pi, 0, size);
    fillPath
      ..lineTo(piPt.dx, piPt.dy)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.18),
    );

    // f'(x) derivative curve
    if (showDerivative) {
      final dPath = Path();
      var first = true;
      for (var i = 0; i <= 240; i++) {
        final x = -6.0 + (i / 240.0) * 12.0;
        const h = 0.01;
        final dy = (evaluateMathExpression(expr, x + h, a, b) -
                evaluateMathExpression(expr, x - h, a, b)) /
            (2 * h);
        if (!dy.isFinite || dy.abs() > 4.5) {
          first = true;
          continue;
        }
        final pt = _toScreen(x, dy, size);
        if (first) {
          dPath.moveTo(pt.dx, pt.dy);
          first = false;
        } else {
          dPath.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        dPath,
        Paint()
          ..color = const Color(0xFFF472B6).withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // f(x) primary curve
    final fPath = Path();
    var first = true;
    for (var i = 0; i <= 260; i++) {
      final x = -6.0 + (i / 260.0) * 12.0;
      final y = evaluateMathExpression(expr, x, a, b);
      if (!y.isFinite || y.abs() > 4.5) {
        first = true;
        continue;
      }
      final pt = _toScreen(x, y, size);
      if (first) {
        fPath.moveTo(pt.dx, pt.dy);
        first = false;
      } else {
        fPath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      fPath,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.drawPath(
      fPath,
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Highlight real roots
    for (final r in roots) {
      final pt = _toScreen(r, 0, size);
      canvas.drawCircle(pt, 4.5, Paint()..color = const Color(0xFFFBBF24));
    }
  }

  @override
  bool shouldRepaint(covariant _MathPlotCanvasPainter oldDelegate) => true;
}

// =============================================================================
// #4 — Vector Icon & SVG Studio (4-Size Live Preview + `.qapp` Icon / `ui.svg`)
// =============================================================================

/// Builds a crisp self-contained SVG string for a customizable icon badge.
String buildCustomQudsSvg({
  required String shape, // shield, rocket, spark, diamond
  required String bgStartHex,
  required String bgEndHex,
  required String fgHex,
  required double cornerRadius,
  required double strokeWidth,
}) {
  final innerPath = switch (shape) {
    'rocket' =>
      '<path d="M64 24 C78 36 84 56 80 78 L64 92 L48 78 C44 56 50 36 64 24 Z" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
    'spark' =>
      '<path d="M64 22 L74 54 L106 64 L74 74 L64 106 L54 74 L22 64 L54 54 Z" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
    'diamond' =>
      '<polygon points="64,22 102,64 64,106 26,64" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
    _ =>
      '<path d="M64 22 L96 36 V64 C96 86 82 99 64 106 C46 99 32 86 32 64 V36 Z" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
  };
  return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="128" height="128">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="$bgStartHex"/>
      <stop offset="100%" stop-color="$bgEndHex"/>
    </linearGradient>
  </defs>
  <rect x="4" y="4" width="120" height="120" rx="${cornerRadius.round()}" fill="url(#g)"/>
  $innerPath
</svg>''';
}

class QudsVectorSvgStudioWidget extends StatefulWidget {
  const QudsVectorSvgStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onSaveSvg,
    required this.onInsertUiSvg,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onSaveSvg;
  final ValueChanged<String> onInsertUiSvg;
  final VoidCallback onClose;

  @override
  State<QudsVectorSvgStudioWidget> createState() =>
      _QudsVectorSvgStudioWidgetState();
}

class _QudsVectorSvgStudioWidgetState extends State<QudsVectorSvgStudioWidget> {
  String _shape = 'spark';
  Color _bgStart = const Color(0xFF0EA5E9);
  Color _bgEnd = const Color(0xFF7C3AED);
  final Color _fg = const Color(0xFFFFFFFF);
  double _radius = 28;
  double _stroke = 6;
  String? _savedNote;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final svg = buildCustomQudsSvg(
      shape: _shape,
      bgStartHex: _colorToHex(_bgStart),
      bgEndHex: _colorToHex(_bgEnd),
      fgHex: _colorToHex(_fg),
      cornerRadius: _radius,
      strokeWidth: _stroke,
    );

    return Material(
      key: const Key('ide_svg_studio_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.draw_rounded,
            accent: const Color(0xFF38BDF8),
            title: widget.arabic
                ? 'استوديو الأيقونات المتجهة وملفات SVG (.qapp Icon Studio)'
                : 'Vector Icon & SVG Studio',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilledButton.icon(
                key: const Key('ide_svg_save_btn'),
                onPressed: () {
                  widget.onSaveSvg(svg);
                  setState(() => _savedNote = widget.arabic
                      ? '✓ تم حفظ assets/app_icon.svg بنجاح'
                      : '✓ Saved assets/app_icon.svg');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.save_alt_rounded, size: 14),
                label: Text(widget.arabic ? 'حفظ icon.svg' : 'Save SVG',
                    style: const TextStyle(fontSize: 11.5)),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: () => widget.onInsertUiSvg(
                    'ui.svg(path: "assets/app_icon.svg", size: 64)\n'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.code_rounded, size: 14),
                label: const Text('ui.svg()', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          if (_savedNote != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(_savedNote!,
                  style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: Row(
              children: [
                // Controls
                SizedBox(
                  width: 245,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.arabic ? 'الشكل المتجه' : 'Vector Glyph',
                              style: TextStyle(
                                  color: text,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final s in [
                                ('spark', 'Spark'),
                                ('shield', 'Shield'),
                                ('rocket', 'Rocket'),
                                ('diamond', 'Diamond'),
                              ])
                                ChoiceChip(
                                  label: Text(s.$2,
                                      style: const TextStyle(fontSize: 11)),
                                  selected: _shape == s.$1,
                                  onSelected: (_) =>
                                      setState(() => _shape = s.$1),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                              widget.arabic ? 'تدرج الألوان' : 'Gradient Theme',
                              style: TextStyle(
                                  color: text,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final pair in [
                                (
                                  const Color(0xFF0EA5E9),
                                  const Color(0xFF7C3AED)
                                ),
                                (
                                  const Color(0xFF10B981),
                                  const Color(0xFF0284C7)
                                ),
                                (
                                  const Color(0xFFF59E0B),
                                  const Color(0xFFEF4444)
                                ),
                                (
                                  const Color(0xFFEC4899),
                                  const Color(0xFF6366F1)
                                ),
                              ])
                                InkWell(
                                  onTap: () => setState(() {
                                    _bgStart = pair.$1;
                                    _bgEnd = pair.$2;
                                  }),
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                          colors: [pair.$1, pair.$2]),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.white54),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _compactSlider(
                            context,
                            widget.arabic ? 'انحناء الزوايا' : 'Corner Radius',
                            '${_radius.round()} px',
                            _radius,
                            4,
                            56,
                            (v) => setState(() => _radius = v),
                            text,
                            muted,
                          ),
                          _compactSlider(
                            context,
                            widget.arabic ? 'سماكة الخط' : 'Stroke Width',
                            '${_stroke.toStringAsFixed(1)} px',
                            _stroke,
                            2,
                            12,
                            (v) => setState(() => _stroke = v),
                            text,
                            muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // 4-size live preview stage
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          widget.arabic
                              ? 'معاينة فورية بـ 4 مقاسات (128 / 64 / 32 / 16px)'
                              : 'Multi-Size Live Preview (128 / 64 / 32 / 16px)',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 22,
                          runSpacing: 16,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final sz in [128.0, 64.0, 32.0, 16.0])
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: sz,
                                    height: sz,
                                    child: CustomPaint(
                                      painter: _VectorBadgePreviewPainter(
                                        shape: _shape,
                                        bgStart: _bgStart,
                                        bgEnd: _bgEnd,
                                        fg: _fg,
                                        radiusRatio: _radius / 128.0,
                                        strokeRatio: _stroke / 128.0,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text('${sz.round()}px',
                                      style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5,
                                          color: muted)),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Raw SVG
                Expanded(
                  flex: 4,
                  child: _codeSidePanel(
                    title: widget.arabic ? 'كود SVG الحي' : 'Live SVG Markup',
                    code: svg,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF7DD3FC),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VectorBadgePreviewPainter extends CustomPainter {
  const _VectorBadgePreviewPainter({
    required this.shape,
    required this.bgStart,
    required this.bgEnd,
    required this.fg,
    required this.radiusRatio,
    required this.strokeRatio,
  });

  final String shape;
  final Color bgStart;
  final Color bgEnd;
  final Color fg;
  final double radiusRatio;
  final double strokeRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.width * radiusRatio),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bgStart, bgEnd],
        ).createShader(rect),
    );
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * strokeRatio).clamp(1.2, 10.0)
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    if (shape == 'spark') {
      path
        ..moveTo(w * 0.5, h * 0.17)
        ..lineTo(w * 0.58, h * 0.42)
        ..lineTo(w * 0.83, h * 0.5)
        ..lineTo(w * 0.58, h * 0.58)
        ..lineTo(w * 0.5, h * 0.83)
        ..lineTo(w * 0.42, h * 0.58)
        ..lineTo(w * 0.17, h * 0.5)
        ..lineTo(w * 0.42, h * 0.42)
        ..close();
    } else if (shape == 'diamond') {
      path
        ..moveTo(w * 0.5, h * 0.17)
        ..lineTo(w * 0.8, h * 0.5)
        ..lineTo(w * 0.5, h * 0.83)
        ..lineTo(w * 0.2, h * 0.5)
        ..close();
    } else if (shape == 'rocket') {
      path
        ..moveTo(w * 0.5, h * 0.18)
        ..quadraticBezierTo(w * 0.68, h * 0.36, w * 0.62, h * 0.62)
        ..lineTo(w * 0.5, h * 0.74)
        ..lineTo(w * 0.38, h * 0.62)
        ..quadraticBezierTo(w * 0.32, h * 0.36, w * 0.5, h * 0.18)
        ..close();
    } else {
      path
        ..moveTo(w * 0.5, h * 0.18)
        ..lineTo(w * 0.76, h * 0.29)
        ..lineTo(w * 0.76, h * 0.52)
        ..quadraticBezierTo(w * 0.76, h * 0.75, w * 0.5, h * 0.83)
        ..quadraticBezierTo(w * 0.24, h * 0.75, w * 0.24, h * 0.52)
        ..lineTo(w * 0.24, h * 0.29)
        ..close();
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _VectorBadgePreviewPainter oldDelegate) => true;
}

// =============================================================================
// #5 — Realtime WebSocket & Event Stream Lab (`quds:web` / `quds:streams`)
// =============================================================================

class QudsWsEventFrame {
  const QudsWsEventFrame({
    required this.dir, // in, out, sys
    required this.time,
    required this.payload,
    required this.latencyMs,
  });

  final String dir;
  final String time;
  final String payload;
  final int latencyMs;
}

/// Generates clean Quds 1.2 `quds:streams` realtime WebSocket client code.
String generateQudsWsStreamCode(String url, String channel) {
  return '''use quds:streams as streams

# Realtime WebSocket Subscription
ws = streams.websocket("$url", channel: "$channel")

for msg in ws.messages():
  print("WS Event:", msg)
''';
}

class QudsWebSocketLabStudioWidget extends StatefulWidget {
  const QudsWebSocketLabStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsWebSocketLabStudioWidget> createState() =>
      _QudsWebSocketLabStudioWidgetState();
}

class _QudsWebSocketLabStudioWidgetState
    extends State<QudsWebSocketLabStudioWidget> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _msgCtrl;
  bool _connected = true;
  int _latencyMs = 11;
  final List<QudsWsEventFrame> _frames = [
    const QudsWsEventFrame(
      dir: 'sys',
      time: '10:42:01',
      payload:
          '{"event":"connected","hub":"quds_realtime_hub","protocol":"ws-v2"}',
      latencyMs: 9,
    ),
    const QudsWsEventFrame(
      dir: 'in',
      time: '10:42:02',
      payload:
          '{"channel":"orders","type":"order.created","id":"ORD-8821","total":240.5}',
      latencyMs: 11,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: 'ws://localhost:8080/ws/realtime');
    _msgCtrl = TextEditingController(
      text: '{"channel":"orders","action":"ping","client":"quds_ide_v3.1"}',
    );
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || !_connected) return;
    setState(() {
      _latencyMs = 8 + (_frames.length * 3) % 14;
      _frames.insert(
        0,
        QudsWsEventFrame(
          dir: 'out',
          time: '10:42:0${(_frames.length + 2) % 10}',
          payload: text,
          latencyMs: 0,
        ),
      );
      _frames.insert(
        0,
        QudsWsEventFrame(
          dir: 'in',
          time: '10:42:0${(_frames.length + 2) % 10}',
          payload: '{"ack":true,"echo":$text,"latencyMs":$_latencyMs}',
          latencyMs: _latencyMs,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);
    final code = generateQudsWsStreamCode(_urlCtrl.text, 'orders');

    return Material(
      key: const Key('ide_ws_lab_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.sensors_rounded,
            accent: const Color(0xFF22D3EE),
            title: widget.arabic
                ? 'مختبر الـ WebSocket والبث اللحظي (Realtime Hub & Streams)'
                : 'Realtime WebSocket & Event Stream Lab',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (_connected
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444))
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _connected ? 'ONLINE • ${_latencyMs}ms' : 'DISCONNECTED',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: _connected
                        ? const Color(0xFF34D399)
                        : const Color(0xFFF87171),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0891B2),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'إدراج كود البث' : 'Insert Stream',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Connection + Stream Log
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _urlCtrl,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    color: Color(0xFF22D3EE)),
                                decoration: const InputDecoration(
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () =>
                                  setState(() => _connected = !_connected),
                              style: FilledButton.styleFrom(
                                backgroundColor: _connected
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF10B981),
                              ),
                              child: Text(
                                _connected
                                    ? (widget.arabic ? 'قطع' : 'Disconnect')
                                    : (widget.arabic ? 'اتصال' : 'Connect'),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _msgCtrl,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    color: text),
                                decoration: InputDecoration(
                                  labelText: widget.arabic
                                      ? 'رسالة JSON للإرسال'
                                      : 'JSON Frame Payload',
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              key: const Key('ide_ws_send_btn'),
                              onPressed: _sendMessage,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                              ),
                              icon: const Icon(Icons.send_rounded, size: 14),
                              label: Text(widget.arabic ? 'إرسال' : 'Send',
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: ListView.builder(
                            itemCount: _frames.length,
                            itemBuilder: (ctx, i) {
                              final f = _frames[i];
                              final c = f.dir == 'in'
                                  ? const Color(0xFF34D399)
                                  : f.dir == 'out'
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFFFBBF24);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: c.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: c.withValues(alpha: 0.35)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: c,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        f.dir.toUpperCase(),
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.black,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        f.payload,
                                        textDirection: TextDirection.ltr,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          color: text,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (f.latencyMs > 0)
                                      Text(
                                        '${f.latencyMs}ms',
                                        style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10,
                                            color: c),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Synced code
                Expanded(
                  flex: 3,
                  child: _codeSidePanel(
                    title: widget.arabic
                        ? 'كود quds:streams المولّد'
                        : 'Generated quds:streams Code',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF67E8F9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// #6 — i18n & Localization Manager (AR / EN / FR Matrix + Missing Key Scanner)
// =============================================================================

class QudsI18nEntry {
  QudsI18nEntry({
    required this.key,
    required this.ar,
    required this.en,
    required this.fr,
  });

  final String key;
  String ar;
  String en;
  String fr;

  bool get hasMissing =>
      ar.trim().isEmpty || en.trim().isEmpty || fr.trim().isEmpty;
}

/// Exports one locale map (`ar` / `en` / `fr`) as pretty-printed JSON.
String exportI18nLocaleJson(List<QudsI18nEntry> entries, String locale) {
  final map = <String, String>{};
  for (final e in entries) {
    map[e.key] = locale == 'ar' ? e.ar : (locale == 'fr' ? e.fr : e.en);
  }
  return const JsonEncoder.withIndent('  ').convert(map);
}

class QudsI18nManagerStudioWidget extends StatefulWidget {
  const QudsI18nManagerStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onExportLocale,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final void Function(String fileName, String json) onExportLocale;
  final VoidCallback onClose;

  @override
  State<QudsI18nManagerStudioWidget> createState() =>
      _QudsI18nManagerStudioWidgetState();
}

class _QudsI18nManagerStudioWidgetState
    extends State<QudsI18nManagerStudioWidget> {
  final List<QudsI18nEntry> _entries = [
    QudsI18nEntry(
      key: 'app.title',
      ar: 'بوابة قدس الذكية',
      en: 'Quds Smart Portal',
      fr: 'Portail Intelligent Quds',
    ),
    QudsI18nEntry(
      key: 'auth.login',
      ar: 'تسجيل الدخول',
      en: 'Sign In',
      fr: 'Connexion',
    ),
    QudsI18nEntry(
      key: 'dashboard.welcome',
      ar: 'مرحباً بك في لوحة التحكم',
      en: 'Welcome to Dashboard',
      fr: 'Bienvenue sur le tableau',
    ),
    QudsI18nEntry(
      key: 'invoice.pay_now',
      ar: 'ادفع الفاتورة الآن',
      en: 'Pay Invoice Now',
      fr: '',
    ),
    QudsI18nEntry(
      key: 'settings.theme',
      ar: 'المظهر واللغة',
      en: 'Theme & Language',
      fr: 'Thème et Langue',
    ),
  ];
  bool _missingOnly = false;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final totalCells = _entries.length * 3;
    final filledCells = _entries.fold<int>(
      0,
      (acc, e) =>
          acc +
          (e.ar.isNotEmpty ? 1 : 0) +
          (e.en.isNotEmpty ? 1 : 0) +
          (e.fr.isNotEmpty ? 1 : 0),
    );
    final pct =
        totalCells == 0 ? 100 : ((filledCells * 100) / totalCells).round();
    final visible =
        _missingOnly ? _entries.where((e) => e.hasMissing).toList() : _entries;

    return Material(
      key: const Key('ide_i18n_studio_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.translate_rounded,
            accent: const Color(0xFFF59E0B),
            title: widget.arabic
                ? 'استوديو الترجمة وتعدد اللغات (i18n AR / EN / FR — اكتمال $pct%)'
                : 'i18n & Localization Manager ($pct% complete)',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilterChip(
                selected: _missingOnly,
                label: Text(widget.arabic ? 'الناقصة فقط' : 'Missing Only',
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _missingOnly = v),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_i18n_export_btn'),
                onPressed: () {
                  widget.onExportLocale(
                    'locales/ar.json',
                    exportI18nLocaleJson(_entries, 'ar'),
                  );
                  setState(() => _status = widget.arabic
                      ? '✓ تم تصدير locales/ar.json بنجاح (${_entries.length} مفتاح)'
                      : '✓ Exported locales/ar.json (${_entries.length} keys)');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.download_rounded, size: 14),
                label: Text(
                    widget.arabic ? 'تصدير locales/*.json' : 'Export JSON',
                    style: const TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          if (_status != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(_status!,
                  style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      _colHead('Key', 2, muted),
                      _colHead('العربية (AR)', 3, const Color(0xFF38BDF8)),
                      _colHead('English (EN)', 3, const Color(0xFF34D399)),
                      _colHead('Français (FR)', 3, const Color(0xFFA78BFA)),
                      _colHead(widget.arabic ? 'الحالة' : 'Status', 1, muted),
                    ],
                  ),
                  Divider(color: border),
                  Expanded(
                    child: ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (ctx, i) {
                        final e = visible[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 9),
                          decoration: BoxDecoration(
                            color: e.hasMissing
                                ? const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.09)
                                : Colors.black.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: e.hasMissing
                                  ? const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.45)
                                  : border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: Text(e.key,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11.5,
                                        color: Color(0xFF7DD3FC))),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(e.ar,
                                    style:
                                        TextStyle(color: text, fontSize: 12)),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(e.en,
                                    textDirection: TextDirection.ltr,
                                    style:
                                        TextStyle(color: text, fontSize: 12)),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  e.fr.isEmpty ? '⚠ Missing FR' : e.fr,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    color: e.fr.isEmpty
                                        ? const Color(0xFFFBBF24)
                                        : text,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 1,
                                child: Icon(
                                  e.hasMissing
                                      ? Icons.warning_amber_rounded
                                      : Icons.check_circle_rounded,
                                  size: 16,
                                  color: e.hasMissing
                                      ? const Color(0xFFFBBF24)
                                      : const Color(0xFF34D399),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _colHead(String label, int flex, Color color) => Expanded(
        flex: flex,
        child: Text(label,
            style: TextStyle(
                color: color, fontWeight: FontWeight.w800, fontSize: 11.5)),
      );
}

// =============================================================================
// #7 — Visual State Machine Builder -> Exhaustive Quds `enum` + `match`
// =============================================================================

class QudsFsmNode {
  const QudsFsmNode({
    required this.id,
    required this.label,
    required this.nx,
    required this.ny,
    required this.color,
    this.isInitial = false,
  });

  final String id;
  final String label;
  final double nx; // 0..1
  final double ny; // 0..1
  final Color color;
  final bool isInitial;
}

class QudsFsmEdge {
  const QudsFsmEdge({
    required this.from,
    required this.to,
    required this.event,
  });

  final String from;
  final String to;
  final String event;
}

/// Generates clean exhaustive Quds 1.2 `enum` + `match` transition function.
String generateQudsFsmMatchCode(
  String name,
  List<QudsFsmNode> nodes,
  List<QudsFsmEdge> edges,
) {
  final buf = StringBuffer()
    ..writeln('# Auto-generated Exhaustive State Machine: $name')
    ..writeln('enum ${name}State:')
    ..writeln('  ${nodes.map((n) => n.id).join(', ')}')
    ..writeln('')
    ..writeln('nextState(cur: ${name}State, event: String) -> ${name}State:')
    ..writeln('  match cur:');
  for (final n in nodes) {
    final outgoing = edges.where((e) => e.from == n.id).toList();
    if (outgoing.isEmpty) {
      buf.writeln('    ${name}State.${n.id} => ${name}State.${n.id}');
    } else {
      final first = outgoing.first;
      buf.writeln(
        '    ${name}State.${n.id} => if event == "${first.event}": ${name}State.${first.to} else: ${name}State.${n.id}',
      );
    }
  }
  return buf.toString();
}

class QudsStateMachineStudioWidget extends StatefulWidget {
  const QudsStateMachineStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsStateMachineStudioWidget> createState() =>
      _QudsStateMachineStudioWidgetState();
}

class _QudsStateMachineStudioWidgetState
    extends State<QudsStateMachineStudioWidget> {
  String _preset = 'player';
  String _activeState = 'idle';

  List<QudsFsmNode> get _nodes => _preset == 'player'
      ? const [
          QudsFsmNode(
              id: 'idle',
              label: 'Idle',
              nx: 0.2,
              ny: 0.32,
              color: Color(0xFF38BDF8),
              isInitial: true),
          QudsFsmNode(
              id: 'run',
              label: 'Run',
              nx: 0.55,
              ny: 0.22,
              color: Color(0xFF34D399)),
          QudsFsmNode(
              id: 'jump',
              label: 'Jump',
              nx: 0.82,
              ny: 0.55,
              color: Color(0xFFF59E0B)),
          QudsFsmNode(
              id: 'attack',
              label: 'Attack',
              nx: 0.35,
              ny: 0.74,
              color: Color(0xFFF472B6)),
        ]
      : const [
          QudsFsmNode(
              id: 'pending',
              label: 'Pending',
              nx: 0.18,
              ny: 0.5,
              color: Color(0xFFF59E0B),
              isInitial: true),
          QudsFsmNode(
              id: 'paid',
              label: 'Paid',
              nx: 0.45,
              ny: 0.3,
              color: Color(0xFF38BDF8)),
          QudsFsmNode(
              id: 'shipped',
              label: 'Shipped',
              nx: 0.72,
              ny: 0.5,
              color: Color(0xFFA855F7)),
          QudsFsmNode(
              id: 'delivered',
              label: 'Delivered',
              nx: 0.86,
              ny: 0.75,
              color: Color(0xFF10B981)),
        ];

  List<QudsFsmEdge> get _edges => _preset == 'player'
      ? const [
          QudsFsmEdge(from: 'idle', to: 'run', event: 'move'),
          QudsFsmEdge(from: 'run', to: 'jump', event: 'jump'),
          QudsFsmEdge(from: 'jump', to: 'idle', event: 'land'),
          QudsFsmEdge(from: 'idle', to: 'attack', event: 'strike'),
          QudsFsmEdge(from: 'attack', to: 'idle', event: 'done'),
        ]
      : const [
          QudsFsmEdge(from: 'pending', to: 'paid', event: 'pay'),
          QudsFsmEdge(from: 'paid', to: 'shipped', event: 'dispatch'),
          QudsFsmEdge(from: 'shipped', to: 'delivered', event: 'confirm'),
        ];

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);
    final name = _preset == 'player' ? 'Player' : 'Order';
    final code = generateQudsFsmMatchCode(name, _nodes, _edges);

    return Material(
      key: const Key('ide_fsm_studio_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.account_tree_rounded,
            accent: const Color(0xFFF472B6),
            title: widget.arabic
                ? 'معماري آلة الحالات ومخطط التدفق (Visual State Machine)'
                : 'Visual State Machine & Flowchart Builder',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              ChoiceChip(
                label: Text(widget.arabic ? 'حالات اللاعب' : 'Player FSM',
                    style: const TextStyle(fontSize: 11)),
                selected: _preset == 'player',
                onSelected: (_) => setState(() {
                  _preset = 'player';
                  _activeState = 'idle';
                }),
              ),
              const SizedBox(width: 5),
              ChoiceChip(
                label: Text(widget.arabic ? 'دورة الطلب' : 'Order FSM',
                    style: const TextStyle(fontSize: 11)),
                selected: _preset == 'order',
                onSelected: (_) => setState(() {
                  _preset = 'order';
                  _activeState = 'pending';
                }),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_fsm_insert_btn'),
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFEC4899),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'توليد enum + match' : 'Insert Quds FSM',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Interactive Graph Viewport
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: CustomPaint(
                            painter: _FsmGraphPainter(
                              nodes: _nodes,
                              edges: _edges,
                              activeId: _activeState,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: border)),
                          ),
                          child: Row(
                            children: [
                              Text(
                                widget.arabic
                                    ? 'محاكاة الانتقال:'
                                    : 'Simulate State:',
                                style: TextStyle(color: muted, fontSize: 11.5),
                              ),
                              const SizedBox(width: 8),
                              for (final n in _nodes)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(n.label,
                                        style: const TextStyle(fontSize: 11)),
                                    selected: _activeState == n.id,
                                    onSelected: (_) =>
                                        setState(() => _activeState = n.id),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Generated enum + match
                Expanded(
                  flex: 4,
                  child: _codeSidePanel(
                    title: widget.arabic
                        ? 'كود Quds 1.2 (enum + match)'
                        : 'Generated Quds 1.2 FSM Code',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFFF9A8D4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FsmGraphPainter extends CustomPainter {
  const _FsmGraphPainter({
    required this.nodes,
    required this.edges,
    required this.activeId,
  });

  final List<QudsFsmNode> nodes;
  final List<QudsFsmEdge> edges;
  final String activeId;

  @override
  void paint(Canvas canvas, Size size) {
    final map = {for (final n in nodes) n.id: n};
    // Edges
    for (final e in edges) {
      final a = map[e.from];
      final b = map[e.to];
      if (a == null || b == null) continue;
      final p1 = Offset(a.nx * size.width, a.ny * size.height);
      final p2 = Offset(b.nx * size.width, b.ny * size.height);
      final active = a.id == activeId;
      final paint = Paint()
        ..color = active ? const Color(0xFFF472B6) : const Color(0xFF475569)
        ..strokeWidth = active ? 2.4 : 1.5;
      canvas.drawLine(p1, p2, paint);
      final mid = (p1 + p2) / 2;
      final tp = TextPainter(
        text: TextSpan(
          text: e.event,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            color: active ? const Color(0xFFF9A8D4) : const Color(0xFF94A3B8),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: mid, width: tp.width + 10, height: tp.height + 4),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFF0F172A),
      );
      tp.paint(canvas, mid - Offset(tp.width / 2, tp.height / 2));
    }

    // Nodes
    for (final n in nodes) {
      final c = Offset(n.nx * size.width, n.ny * size.height);
      final isSel = n.id == activeId;
      final rect = Rect.fromCenter(center: c, width: 104, height: 42);
      if (isSel) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.inflate(5), const Radius.circular(14)),
          Paint()..color = n.color.withValues(alpha: 0.24),
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        Paint()..color = const Color(0xFF161D2A),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        Paint()
          ..color = n.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSel ? 2.6 : 1.5,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: n.isInitial ? '● ${n.label}' : n.label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w800,
            fontSize: 12,
            color: isSel ? Colors.white : n.color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _FsmGraphPainter oldDelegate) => true;
}

// =============================================================================
// #8 — .env & Ed25519 Vault Config Manager
// =============================================================================

/// Parses a `.env` file into ordered key-value pairs.
Map<String, String> parseDotEnvText(String raw) {
  final out = <String, String>{};
  for (final line in raw.split('\n')) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('#') || !t.contains('=')) continue;
    final idx = t.indexOf('=');
    final k = t.substring(0, idx).trim();
    final v = t.substring(idx + 1).trim();
    if (k.isNotEmpty) out[k] = v;
  }
  return out;
}

/// Generates a cryptographically-styled random hex secret key.
String generateSecureHexSecret({int bytes = 24, int? seed}) {
  final rng = seed != null ? math.Random(seed) : math.Random.secure();
  final sb = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    sb.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

/// Generates Quds 1.2 safe environment reading code.
String generateQudsEnvCode(Map<String, String> vars) {
  final buf = StringBuffer()
    ..writeln('use quds:vault as vault')
    ..writeln('')
    ..writeln('# Typed Environment Configuration');
  for (final k in vars.keys) {
    final camel = k.toLowerCase();
    buf.writeln('$camel = req.env("$k", "")');
  }
  return buf.toString();
}

class QudsEnvVaultManagerWidget extends StatefulWidget {
  const QudsEnvVaultManagerWidget({
    super.key,
    required this.projectFiles,
    required this.arabic,
    required this.isDark,
    required this.onSaveEnv,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onSaveEnv;
  final VoidCallback onClose;

  @override
  State<QudsEnvVaultManagerWidget> createState() =>
      _QudsEnvVaultManagerWidgetState();
}

class _QudsEnvVaultManagerWidgetState extends State<QudsEnvVaultManagerWidget> {
  String _envProfile = 'dev';
  bool _revealSecrets = false;
  late Map<String, String> _vars;
  late Map<String, String> _exampleVars;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    final rawEnv = widget.projectFiles['.env'] ??
        'APP_NAME=Quds App\nPORT=8080\nJWT_SECRET=dev_secret_key_9f8a7b6c\n';
    final rawExample = widget.projectFiles['.env.example'] ??
        'APP_NAME=Quds App\nPORT=8080\nJWT_SECRET=replace_me\nED25519_PUBLIC_KEY=replace_me\n';
    _vars = parseDotEnvText(rawEnv);
    _exampleVars = parseDotEnvText(rawExample);
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final missing =
        _exampleVars.keys.where((k) => !_vars.containsKey(k)).toList();
    final code = generateQudsEnvCode(_vars);

    return Material(
      key: const Key('ide_env_vault_view'),
      color: bg,
      child: Column(
        children: [
          _studioHeader(
            icon: Icons.vpn_key_rounded,
            accent: const Color(0xFF34D399),
            title: widget.arabic
                ? 'مدير متغيرات البيئة ومولّد مفاتيح Ed25519 (.env Vault)'
                : '.env & Ed25519 Vault Config Manager',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              SegmentedButton<String>(
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                segments: const [
                  ButtonSegment(
                      value: 'dev',
                      label: Text('dev', style: TextStyle(fontSize: 10.5))),
                  ButtonSegment(
                      value: 'staging',
                      label: Text('staging', style: TextStyle(fontSize: 10.5))),
                  ButtonSegment(
                      value: 'prod',
                      label: Text('prod', style: TextStyle(fontSize: 10.5))),
                ],
                selected: {_envProfile},
                onSelectionChanged: (s) =>
                    setState(() => _envProfile = s.first),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_env_gen_key_btn'),
                onPressed: () {
                  setState(() {
                    _vars['JWT_SECRET'] = generateSecureHexSecret(bytes: 20);
                    _vars['ED25519_PUBLIC_KEY'] =
                        'ed25519_${generateSecureHexSecret(bytes: 16)}';
                    _statusMsg = widget.arabic
                        ? '✓ تم توليد مفاتيح JWT_SECRET وEd25519 آمنة'
                        : '✓ Generated fresh JWT_SECRET & Ed25519 key';
                  });
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF8B5CF6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.key_rounded, size: 14),
                label: Text(widget.arabic ? 'توليد مفتاح آمن' : 'Gen Key',
                    style: const TextStyle(fontSize: 11.5)),
              ),
              const SizedBox(width: 5),
              FilledButton.icon(
                onPressed: () {
                  final out = _vars.entries
                      .map((e) => '${e.key}=${e.value}')
                      .join('\n');
                  widget.onSaveEnv('$out\n');
                  setState(() => _statusMsg = widget.arabic
                      ? '✓ تم حفظ ملف .env ($_envProfile)'
                      : '✓ Saved .env ($_envProfile)');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.save_rounded, size: 14),
                label: Text(widget.arabic ? 'حفظ .env' : 'Save .env',
                    style: const TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          if (_statusMsg != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(_statusMsg!,
                  style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: Row(
              children: [
                // Variables list
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.arabic
                                    ? 'متغيرات البيئة (${_vars.length}) — بيئة $_envProfile'
                                    : 'Environment Variables (${_vars.length}) — $_envProfile',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                              ),
                            ),
                            FilterChip(
                              selected: _revealSecrets,
                              label: Text(
                                _revealSecrets
                                    ? (widget.arabic ? 'إخفاء القيم' : 'Hide')
                                    : (widget.arabic
                                        ? 'إظهار القيم'
                                        : 'Reveal'),
                                style: const TextStyle(fontSize: 11),
                              ),
                              onSelected: (v) =>
                                  setState(() => _revealSecrets = v),
                            ),
                          ],
                        ),
                        if (missing.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.45)),
                            ),
                            child: Text(
                              '⚠ ${widget.arabic ? 'مفاتيح ناقصة من .env.example:' : 'Missing from .env.example:'} ${missing.join(', ')}',
                              style: const TextStyle(
                                  color: Color(0xFFFBBF24), fontSize: 11.5),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView(
                            children: [
                              for (final entry in _vars.entries)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: border),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: Text(
                                          entry.key,
                                          textDirection: TextDirection.ltr,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w700,
                                            fontSize: 11.5,
                                            color: Color(0xFF34D399),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 4,
                                        child: Text(
                                          (!_revealSecrets &&
                                                  (entry.key
                                                          .contains('SECRET') ||
                                                      entry.key
                                                          .contains('KEY') ||
                                                      entry.key
                                                          .contains('PASS')))
                                              ? '••••••••••••••••'
                                              : entry.value,
                                          textDirection: TextDirection.ltr,
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11.5,
                                            color: text,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Generated Quds read code
                Expanded(
                  flex: 4,
                  child: _codeSidePanel(
                    title: widget.arabic
                        ? 'كود القراءة الآمنة (req.env / quds:vault)'
                        : 'Generated Safe Env Reader',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF6EE7B7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Shared Compact Helpers
// =============================================================================

Widget _studioHeader({
  required IconData icon,
  required Color accent,
  required String title,
  required Color panel,
  required Color border,
  required Color text,
  required Color muted,
  required VoidCallback onClose,
  required List<Widget> actions,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: panel,
      border: Border(bottom: BorderSide(color: border)),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: text,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ...actions,
        const SizedBox(width: 4),
        IconButton(
          onPressed: onClose,
          icon: Icon(Icons.close, size: 17, color: muted),
        ),
      ],
    ),
  );
}

Widget _codeSidePanel({
  required String title,
  required String code,
  required Color panel,
  required Color border,
  required Color text,
  required Color codeColor,
}) {
  return Container(
    margin: const EdgeInsets.all(8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: text,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                code,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  height: 1.45,
                  color: codeColor,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _compactSlider(
  BuildContext context,
  String label,
  String val,
  double cur,
  double min,
  double max,
  ValueChanged<double> onChanged,
  Color text,
  Color muted,
) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
              child: Text(label, style: TextStyle(color: text, fontSize: 11))),
          Text(val,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontFamily: 'monospace', fontSize: 10.5, color: muted)),
        ],
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 2.5,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
        ),
        child: Slider(
          value: cur.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ),
    ],
  );
}
