/// 2D/3D particle effects emitter studio for `quds:game` and `quds:viz`.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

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
  startColor: "${studioColorToHex(p.startColor)}",
  endColor: "${studioColorToHex(p.endColor)}",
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
          studioHeaderBar(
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
                          studioCompactSlider(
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
                          studioCompactSlider(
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
                          studioCompactSlider(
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
                              '${_preset.nameEn} • ${_particles.length} active particles • ${studioColorToHex(_preset.startColor)} → ${studioColorToHex(_preset.endColor)}',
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
                  child: studioCodeSidePanel(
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
