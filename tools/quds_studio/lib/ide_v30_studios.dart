/// Quds IDE v3.0.0 — 3 Landmark Interactive Studios:
///   #3  2D Physics & Colliders Lab (powered by real `QudsPhysicsWorld` / `quds:physics`)
///   #4  Procedural Audio SFX & Waveform Synth Studio (`quds:audio` + real 16-bit PCM `.wav`)
///   #6  QHTML Live Template & Responsive Preview Studio (Mobile / Tablet / Desktop + HTML Inspector)
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart'
    show QudsPhysicsBody, QudsPhysicsPlane, QudsPhysicsSpring, QudsPhysicsWorld;

// =============================================================================
// #3 — 2D Physics & Colliders Lab (Real QudsPhysicsWorld Engine)
// =============================================================================

/// Generates clean Quds 1.2 `quds:physics` code matching the current lab world.
String generateQudsPhysicsCode(QudsPhysicsWorld world) {
  final buf = StringBuffer()
    ..writeln('use quds:physics as phys')
    ..writeln('')
    ..writeln('# Auto-generated from Quds IDE 2D Physics Lab')
    ..writeln('world = phys.world(')
    ..writeln('  id: "${world.id}",')
    ..writeln('  gy: ${world.gy.toStringAsFixed(2)},')
    ..writeln('  damping: ${world.damping.toStringAsFixed(3)},')
    ..writeln('  substeps: ${world.substeps},')
    ..writeln(')')
    ..writeln('');

  for (final p in world.planes.values) {
    buf.writeln(
      'phys.addPlane(world, id: "${p.id}", nx: ${p.nx.toStringAsFixed(2)}, ny: ${p.ny.toStringAsFixed(2)}, offset: ${p.offset.toStringAsFixed(2)}, restitution: ${p.restitution.toStringAsFixed(2)})',
    );
  }
  buf.writeln('');
  for (final b in world.bodies.values) {
    if (b.shape == 'sphere') {
      buf.writeln(
        'phys.addSphere(world, id: "${b.id}", x: ${b.x.toStringAsFixed(2)}, y: ${b.y.toStringAsFixed(2)}, radius: ${b.radius.toStringAsFixed(2)}, restitution: ${b.restitution.toStringAsFixed(2)}, fixed: ${b.isStatic})',
      );
    } else {
      buf.writeln(
        'phys.addBox(world, id: "${b.id}", x: ${b.x.toStringAsFixed(2)}, y: ${b.y.toStringAsFixed(2)}, w: ${b.w.toStringAsFixed(2)}, h: ${b.h.toStringAsFixed(2)}, restitution: ${b.restitution.toStringAsFixed(2)}, fixed: ${b.isStatic})',
      );
    }
  }
  if (world.springs.isNotEmpty) {
    buf.writeln('');
    for (final s in world.springs) {
      buf.writeln(
        'phys.addSpring(world, a: "${s.idA}", b: "${s.idB}", restLength: ${s.restLength.toStringAsFixed(2)}, stiffness: ${s.stiffness.toStringAsFixed(1)}, damping: ${s.damping.toStringAsFixed(1)})',
      );
    }
  }
  buf
    ..writeln('')
    ..writeln('for frame in 0..120:')
    ..writeln('  hits = phys.step(world, 0.016)');
  return buf.toString();
}

/// Builds a rich pre-populated 2D [QudsPhysicsWorld] with floor, angled ramp,
/// Hooke spring pendulum, and dynamic rigid bodies.
QudsPhysicsWorld createDefaultPhysicsLabWorld({
  double gravity = -9.81,
  double restitution = 0.78,
  double friction = 0.22,
}) {
  final w = QudsPhysicsWorld(
    id: 'lab_2d',
    gy: gravity,
    damping: 0.996,
    substeps: 4,
    bounds: [-7.5, 7.5, -0.5, 9.0, -2.0, 2.0],
  );

  // Floor plane (y = 0)
  w.planes['floor'] = QudsPhysicsPlane(
    id: 'floor',
    nx: 0.0,
    ny: 1.0,
    nz: 0.0,
    offset: 0.0,
    restitution: restitution,
    friction: friction,
  );
  // Angled ramp plane on left side
  const rAngle = 0.36;
  w.planes['ramp'] = QudsPhysicsPlane(
    id: 'ramp',
    nx: math.sin(rAngle),
    ny: math.cos(rAngle),
    nz: 0.0,
    offset: 1.0,
    restitution: restitution,
    friction: friction,
    tag: 'ramp',
  );

  // Fixed anchor + Hooke spring pendulum bob
  w.bodies['anchor'] = QudsPhysicsBody(
    id: 'anchor',
    shape: 'sphere',
    x: 2.8,
    y: 7.4,
    z: 0,
    radius: 0.28,
    isStatic: true,
    color: '#94A3B8',
  );
  w.bodies['pendulum'] = QudsPhysicsBody(
    id: 'pendulum',
    shape: 'sphere',
    x: 5.0,
    y: 6.1,
    z: 0,
    vx: 1.4,
    vy: -0.6,
    radius: 0.52,
    mass: 1.4,
    restitution: restitution,
    friction: friction,
    color: '#F472B6',
  );
  w.springs.add(QudsPhysicsSpring(
    idA: 'anchor',
    idB: 'pendulum',
    restLength: 2.35,
    stiffness: 42.0,
    damping: 1.2,
  ));

  // Dynamic spheres & boxes rolling down the ramp / bouncing
  w.bodies['ball_1'] = QudsPhysicsBody(
    id: 'ball_1',
    shape: 'sphere',
    x: -4.2,
    y: 5.6,
    z: 0,
    vx: 2.6,
    vy: -0.4,
    radius: 0.56,
    mass: 1.2,
    restitution: restitution,
    friction: friction,
    color: '#38BDF8',
  );
  w.bodies['ball_2'] = QudsPhysicsBody(
    id: 'ball_2',
    shape: 'sphere',
    x: -1.6,
    y: 6.4,
    z: 0,
    vx: -1.1,
    vy: -0.2,
    radius: 0.46,
    mass: 0.9,
    restitution: restitution,
    friction: friction,
    color: '#34D399',
  );
  w.bodies['crate_1'] = QudsPhysicsBody(
    id: 'crate_1',
    shape: 'box',
    x: 0.3,
    y: 3.4,
    z: 0,
    vx: 0.8,
    vy: -0.5,
    w: 1.05,
    h: 1.05,
    d: 1.0,
    mass: 2.0,
    restitution: restitution * 0.8,
    friction: friction,
    color: '#F59E0B',
  );
  return w;
}

/// Feature #3 — Interactive 2D Physics & Colliders Lab Widget.
class QudsPhysicsLabStudioWidget extends StatefulWidget {
  const QudsPhysicsLabStudioWidget({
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
  State<QudsPhysicsLabStudioWidget> createState() =>
      _QudsPhysicsLabStudioWidgetState();
}

class _QudsPhysicsLabStudioWidgetState
    extends State<QudsPhysicsLabStudioWidget> {
  late QudsPhysicsWorld _world;
  double _gravity = 9.81;
  double _restitution = 0.78;
  double _friction = 0.22;
  bool _playing = false;
  bool _showVectors = true;
  int _stepCount = 0;
  int _collisionCount = 0;
  int _spawnSeq = 3;
  final Map<String, List<Offset>> _trails = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _resetWorld(preStep: 28);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _resetWorld({int preStep = 0}) {
    _timer?.cancel();
    _playing = false;
    _stepCount = 0;
    _collisionCount = 0;
    _trails.clear();
    _world = createDefaultPhysicsLabWorld(
      gravity: -_gravity,
      restitution: _restitution,
      friction: _friction,
    );
    for (var i = 0; i < preStep; i++) {
      _advanceStep(recordTrails: true);
    }
  }

  void _advanceStep({bool recordTrails = true}) {
    _world.gy = -_gravity;
    for (final b in _world.bodies.values) {
      b.restitution = _restitution;
      b.friction = _friction;
    }
    final hits = _world.step(1.0 / 60.0);
    _stepCount++;
    _collisionCount += hits.length;
    if (recordTrails) {
      for (final b in _world.bodies.values) {
        if (b.isStatic) continue;
        final list = _trails.putIfAbsent(b.id, () => <Offset>[]);
        list.add(Offset(b.x, b.y));
        if (list.length > 26) list.removeAt(0);
      }
    }
  }

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _timer?.cancel();
    if (_playing) {
      _timer = Timer.periodic(const Duration(milliseconds: 24), (_) {
        if (!mounted) return;
        setState(() => _advanceStep());
      });
    }
  }

  void _spawnBody(String shape) {
    final idx = _spawnSeq++;
    final palette = ['#A78BFA', '#22D3EE', '#FB7185', '#FBBF24', '#4ADE80'];
    final col = palette[idx % palette.length];
    final x = ((idx * 1.9) % 7.0) - 3.5;
    setState(() {
      _world.bodies['${shape}_$idx'] = QudsPhysicsBody(
        id: '${shape}_$idx',
        shape: shape,
        x: x,
        y: 7.4,
        z: 0,
        vx: (idx.isEven ? 1 : -1) * 2.2,
        vy: -0.6,
        radius: 0.48,
        w: 0.95,
        h: 0.95,
        mass: shape == 'box' ? 1.8 : 1.1,
        restitution: _restitution,
        friction: _friction,
        color: col,
      );
      for (var i = 0; i < 14; i++) {
        _advanceStep();
      }
    });
  }

  void _impulseBurst() {
    setState(() {
      for (final b in _world.bodies.values) {
        if (b.isStatic) continue;
        b.vy += 4.8;
        b.vx += (b.x >= 0 ? 1.6 : -1.6);
      }
      for (var i = 0; i < 12; i++) {
        _advanceStep();
      }
    });
  }

  double _kineticEnergy() {
    var ke = 0.0;
    for (final b in _world.bodies.values) {
      if (b.isStatic) continue;
      ke += 0.5 * b.mass * (b.vx * b.vx + b.vy * b.vy);
    }
    return ke;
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
    final code = generateQudsPhysicsCode(_world);

    return Material(
      key: const Key('ide_physics_lab_view'),
      color: bg,
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.bubble_chart_rounded,
                    size: 18, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'مختبر الفيزياء والمحاكاة التفاعلي (quds:physics 2D)'
                        : '2D Physics & Colliders Lab (quds:physics)',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _badge(
                    'Bodies ${_world.bodies.length}', const Color(0xFF38BDF8)),
                const SizedBox(width: 5),
                _badge('KE ${_kineticEnergy().toStringAsFixed(1)} J',
                    const Color(0xFF34D399)),
                const SizedBox(width: 5),
                _badge('Hits $_collisionCount', const Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('ide_physics_insert_btn'),
                  onPressed: () => widget.onInsertCode(code),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'إدراج كود الفيزياء' : 'Insert Code',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                // Left: Physics Controls
                SizedBox(
                  width: 248,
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
                            widget.arabic
                                ? 'التحكم بالمحاكاة'
                                : 'Simulation Controls',
                            style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              FilledButton.icon(
                                key: const Key('ide_physics_play_btn'),
                                onPressed: _togglePlay,
                                style: FilledButton.styleFrom(
                                  backgroundColor: _playing
                                      ? const Color(0xFFF59E0B)
                                      : const Color(0xFF10B981),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                ),
                                icon: Icon(
                                    _playing ? Icons.pause : Icons.play_arrow,
                                    size: 15),
                                label: Text(
                                  _playing
                                      ? (widget.arabic ? 'إيقاف' : 'Pause')
                                      : (widget.arabic ? 'تشغيل' : 'Play'),
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                              OutlinedButton.icon(
                                key: const Key('ide_physics_step_btn'),
                                onPressed: () => setState(() => _advanceStep()),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                ),
                                icon: const Icon(Icons.skip_next, size: 15),
                                label: Text(widget.arabic ? 'خطوة' : 'Step',
                                    style: const TextStyle(fontSize: 11.5)),
                              ),
                              OutlinedButton.icon(
                                key: const Key('ide_physics_reset_btn'),
                                onPressed: () =>
                                    setState(() => _resetWorld(preStep: 20)),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                ),
                                icon: const Icon(Icons.refresh, size: 15),
                                label: Text(widget.arabic ? 'إعادة' : 'Reset',
                                    style: const TextStyle(fontSize: 11.5)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.arabic
                                ? 'إضافة أجسام ودفع'
                                : 'Spawn & Impulse',
                            style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ActionChip(
                                key: const Key('ide_physics_add_ball_btn'),
                                avatar: const Icon(Icons.circle,
                                    size: 13, color: Color(0xFF38BDF8)),
                                label: Text(widget.arabic ? '+ كرة' : '+ Ball',
                                    style: const TextStyle(fontSize: 11)),
                                onPressed: () => _spawnBody('sphere'),
                              ),
                              ActionChip(
                                key: const Key('ide_physics_add_box_btn'),
                                avatar: const Icon(Icons.square_rounded,
                                    size: 13, color: Color(0xFFF59E0B)),
                                label: Text(widget.arabic ? '+ مكعب' : '+ Box',
                                    style: const TextStyle(fontSize: 11)),
                                onPressed: () => _spawnBody('box'),
                              ),
                              ActionChip(
                                key: const Key('ide_physics_impulse_btn'),
                                avatar: const Icon(Icons.bolt_rounded,
                                    size: 14, color: Color(0xFFF472B6)),
                                label: Text(
                                    widget.arabic ? 'نبضة دفع' : 'Impulse',
                                    style: const TextStyle(fontSize: 11)),
                                onPressed: _impulseBurst,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _sliderRow(
                            widget.arabic ? 'الجاذبية (g)' : 'Gravity',
                            '${_gravity.toStringAsFixed(1)} m/s²',
                            _gravity,
                            0.0,
                            22.0,
                            (v) => setState(() => _gravity = v),
                            text,
                            muted,
                          ),
                          _sliderRow(
                            widget.arabic ? 'الارتداد' : 'Restitution',
                            _restitution.toStringAsFixed(2),
                            _restitution,
                            0.1,
                            0.98,
                            (v) => setState(() => _restitution = v),
                            text,
                            muted,
                          ),
                          _sliderRow(
                            widget.arabic ? 'الاحتكاك' : 'Friction',
                            _friction.toStringAsFixed(2),
                            _friction,
                            0.0,
                            0.9,
                            (v) => setState(() => _friction = v),
                            text,
                            muted,
                          ),
                          const SizedBox(height: 4),
                          FilterChip(
                            selected: _showVectors,
                            label: Text(
                              widget.arabic
                                  ? 'إظهار متجهات السرعة'
                                  : 'Velocity Vectors',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onSelected: (v) => setState(() => _showVectors = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Center: Live 2D Physics Viewport
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _PhysicsWorld2DPainter(
                              world: _world,
                              trails: _trails,
                              showVectors: _showVectors,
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
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              'QudsPhysicsWorld • Step #$_stepCount • g=-${_gravity.toStringAsFixed(1)} • 4 substeps',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                color: Color(0xFF7DD3FC),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Right: Generated quds:physics code
                Expanded(
                  flex: 3,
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
                        Text(
                          widget.arabic
                              ? 'كود quds:physics المتزامن'
                              : 'Synced quds:physics Code',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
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
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  height: 1.4,
                                  color: Color(0xFF7DD3FC),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow(
    String label,
    String val,
    double current,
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
              child: Text(label, style: TextStyle(color: text, fontSize: 11)),
            ),
            Text(val,
                style: TextStyle(
                    fontFamily: 'monospace', fontSize: 10.5, color: muted)),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: current.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        textDirection: TextDirection.ltr,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _PhysicsWorld2DPainter extends CustomPainter {
  const _PhysicsWorld2DPainter({
    required this.world,
    required this.trails,
    required this.showVectors,
  });

  final QudsPhysicsWorld world;
  final Map<String, List<Offset>> trails;
  final bool showVectors;

  Offset _toScreen(double wx, double wy, Size size) {
    // World X: -7.5..7.5, World Y: -0.5..9.0
    final sx = ((wx + 7.5) / 15.0) * size.width;
    final sy = size.height - ((wy + 0.6) / 9.8) * size.height;
    return Offset(sx, sy);
  }

  Color _parseHex(String? hex, Color fallback) {
    if (hex == null || !hex.startsWith('#') || hex.length != 7) return fallback;
    final val = int.tryParse(hex.substring(1), radix: 16);
    return val == null ? fallback : Color(0xFF000000 | val);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Grid
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B).withValues(alpha: 0.55)
      ..strokeWidth = 1;
    for (var x = -7; x <= 7; x++) {
      final a = _toScreen(x.toDouble(), -0.6, size);
      final b = _toScreen(x.toDouble(), 9.2, size);
      canvas.drawLine(a, b, gridPaint);
    }
    for (var y = 0; y <= 9; y++) {
      final a = _toScreen(-7.5, y.toDouble(), size);
      final b = _toScreen(7.5, y.toDouble(), size);
      canvas.drawLine(a, b, gridPaint);
    }

    // Floor plane (y = 0)
    final fl = _toScreen(-7.5, 0, size);
    final fr = _toScreen(7.5, 0, size);
    canvas.drawRect(
      Rect.fromLTRB(0, fl.dy, size.width, size.height),
      Paint()..color = const Color(0xFF1E293B).withValues(alpha: 0.6),
    );
    canvas.drawLine(
      fl,
      fr,
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..strokeWidth = 2.2,
    );

    // Angled ramp plane
    final ramp = world.planes['ramp'];
    if (ramp != null && ramp.ny.abs() > 0.01) {
      double rampY(double x) => (ramp.offset - ramp.nx * x) / ramp.ny;
      final r1 = _toScreen(-7.5, rampY(-7.5), size);
      final r2 = _toScreen(0.6, rampY(0.6), size);
      canvas.drawLine(
        r1,
        r2,
        Paint()
          ..color = const Color(0xFFF59E0B)
          ..strokeWidth = 3.0,
      );
    }

    // Hooke Springs (drawn as zig-zag coils!)
    final springPaint = Paint()
      ..color = const Color(0xFFF472B6)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    for (final s in world.springs) {
      final a = world.bodies[s.idA];
      final b = world.bodies[s.idB];
      if (a == null || b == null) continue;
      final pA = _toScreen(a.x, a.y, size);
      final pB = _toScreen(b.x, b.y, size);
      final delta = pB - pA;
      final len = delta.distance;
      if (len < 4) continue;
      final dir = delta / len;
      final perp = Offset(-dir.dy, dir.dx);
      final path = Path()..moveTo(pA.dx, pA.dy);
      const coils = 9;
      for (var i = 1; i < coils; i++) {
        final t = i / coils;
        final amp = (i.isOdd ? 1 : -1) * 7.0;
        final pt = pA + delta * t + perp * amp;
        path.lineTo(pt.dx, pt.dy);
      }
      path.lineTo(pB.dx, pB.dy);
      canvas.drawPath(path, springPaint);
    }

    // Motion trails
    for (final entry in trails.entries) {
      final b = world.bodies[entry.key];
      final col = _parseHex(b?.color, const Color(0xFF38BDF8));
      final pts = entry.value;
      for (var i = 1; i < pts.length; i++) {
        final alpha = (i / pts.length) * 0.45;
        canvas.drawLine(
          _toScreen(pts[i - 1].dx, pts[i - 1].dy, size),
          _toScreen(pts[i].dx, pts[i].dy, size),
          Paint()
            ..color = col.withValues(alpha: alpha)
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // Rigid bodies
    final pxPerUnit = size.width / 15.0;
    for (final b in world.bodies.values) {
      final pos = _toScreen(b.x, b.y, size);
      final col = _parseHex(b.color, const Color(0xFF38BDF8));
      if (b.shape == 'sphere') {
        final r = (b.radius * pxPerUnit).clamp(6.0, 44.0);
        canvas.drawCircle(
            pos, r + 3, Paint()..color = col.withValues(alpha: 0.2));
        canvas.drawCircle(pos, r, Paint()..color = col);
        canvas.drawCircle(
          pos - Offset(r * 0.28, r * 0.28),
          r * 0.28,
          Paint()..color = Colors.white.withValues(alpha: 0.45),
        );
      } else {
        final bw = (b.w * pxPerUnit).clamp(14.0, 68.0);
        final bh = (b.h * pxPerUnit).clamp(14.0, 68.0);
        final rect = Rect.fromCenter(center: pos, width: bw, height: bh);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()..color = col,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }

      if (showVectors && !b.isStatic && b.speed > 0.15) {
        final tip = pos + Offset(b.vx * 8.5, -b.vy * 8.5);
        canvas.drawLine(
          pos,
          tip,
          Paint()
            ..color = const Color(0xFFFEF08A)
            ..strokeWidth = 1.8
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(tip, 3.0, Paint()..color = const Color(0xFFFEF08A));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PhysicsWorld2DPainter oldDelegate) => true;
}

// =============================================================================
// #4 — Procedural Audio SFX & Waveform Synth Studio (`quds:audio` + Real WAV)
// =============================================================================

/// Configurable procedural SFX synth parameters.
class QudsSfxPreset {
  const QudsSfxPreset({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.waveform, // sine, square, saw, triangle, noise
    required this.freqHz,
    required this.slideHz,
    required this.durationMs,
    required this.attack,
    required this.decay,
    required this.sustain,
    required this.release,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String waveform;
  final double freqHz;
  final double slideHz;
  final int durationMs;
  final double attack;
  final double decay;
  final double sustain;
  final double release;
}

const List<QudsSfxPreset> qudsBuiltInSfxPresets = [
  QudsSfxPreset(
    id: 'laser',
    nameAr: 'ليزر فضائي',
    nameEn: 'Laser Zap',
    waveform: 'saw',
    freqHz: 920,
    slideHz: -680,
    durationMs: 260,
    attack: 0.04,
    decay: 0.25,
    sustain: 0.45,
    release: 0.35,
  ),
  QudsSfxPreset(
    id: 'jump',
    nameAr: 'قفزة لاعب',
    nameEn: 'Hero Jump',
    waveform: 'square',
    freqHz: 260,
    slideHz: 420,
    durationMs: 220,
    attack: 0.05,
    decay: 0.20,
    sustain: 0.65,
    release: 0.25,
  ),
  QudsSfxPreset(
    id: 'coin',
    nameAr: 'جمع عملة',
    nameEn: 'Coin Pickup',
    waveform: 'triangle',
    freqHz: 988,
    slideHz: 330,
    durationMs: 280,
    attack: 0.02,
    decay: 0.18,
    sustain: 0.55,
    release: 0.45,
  ),
  QudsSfxPreset(
    id: 'explosion',
    nameAr: 'انفجار قوي',
    nameEn: 'Explosion',
    waveform: 'noise',
    freqHz: 140,
    slideHz: -110,
    durationMs: 480,
    attack: 0.02,
    decay: 0.38,
    sustain: 0.30,
    release: 0.50,
  ),
  QudsSfxPreset(
    id: 'powerup',
    nameAr: 'تعزيز طاقة',
    nameEn: 'Power-Up',
    waveform: 'sine',
    freqHz: 440,
    slideHz: 560,
    durationMs: 360,
    attack: 0.08,
    decay: 0.15,
    sustain: 0.72,
    release: 0.30,
  ),
  QudsSfxPreset(
    id: 'chime',
    nameAr: 'تنبيه واجهة',
    nameEn: 'UI Chime',
    waveform: 'sine',
    freqHz: 740,
    slideHz: 120,
    durationMs: 200,
    attack: 0.03,
    decay: 0.22,
    sustain: 0.40,
    release: 0.55,
  ),
];

/// Synthesizes normalized mono PCM samples (`-1.0..1.0`) for the given preset.
Float32List synthesizeQudsSfxSamples({
  required String waveform,
  required double freqHz,
  required double slideHz,
  required int durationMs,
  required double attack,
  required double decay,
  required double sustain,
  required double release,
  int sampleRate = 22050,
}) {
  final n = ((sampleRate * durationMs) / 1000.0).round().clamp(128, 44100);
  final out = Float32List(n);
  var phase = 0.0;
  var lcg = 0x13579BDF;

  for (var i = 0; i < n; i++) {
    final t = i / n;
    // ADSR envelope
    double env;
    final aEnd = attack.clamp(0.01, 0.4);
    final dEnd = (aEnd + decay.clamp(0.01, 0.4)).clamp(aEnd + 0.01, 0.85);
    final rStart = (1.0 - release.clamp(0.05, 0.6)).clamp(dEnd, 0.98);
    if (t < aEnd) {
      env = t / aEnd;
    } else if (t < dEnd) {
      final dt = (t - aEnd) / (dEnd - aEnd);
      env = 1.0 - dt * (1.0 - sustain);
    } else if (t < rStart) {
      env = sustain;
    } else {
      final rt = (t - rStart) / (1.0 - rStart);
      env = sustain * (1.0 - rt);
    }

    final curFreq = (freqHz + slideHz * t).clamp(35.0, 6000.0);
    phase += (2.0 * math.pi * curFreq) / sampleRate;
    final normPhase = (phase / (2.0 * math.pi)) % 1.0;

    double osc;
    switch (waveform) {
      case 'square':
        osc = normPhase < 0.5 ? 0.85 : -0.85;
      case 'saw':
        osc = 2.0 * normPhase - 1.0;
      case 'triangle':
        osc = 1.0 - 4.0 * (normPhase - 0.5).abs();
      case 'noise':
        lcg = (lcg * 1664525 + 1013904223) & 0x7FFFFFFF;
        osc = (lcg / 0x3FFFFFFF) - 1.0;
      default:
        osc = math.sin(phase);
    }
    out[i] = (osc * env).clamp(-1.0, 1.0);
  }
  return out;
}

/// Encodes mono PCM samples into a real binary RIFF/WAVE 16-bit `.wav` file.
Uint8List encodeQudsWav16(Float32List samples, {int sampleRate = 22050}) {
  final dataLen = samples.length * 2;
  final buf = ByteData(44 + dataLen);
  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buf.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  buf.setUint32(4, 36 + dataLen, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buf.setUint32(16, 16, Endian.little);
  buf.setUint16(20, 1, Endian.little); // PCM
  buf.setUint16(22, 1, Endian.little); // Mono
  buf.setUint32(24, sampleRate, Endian.little);
  buf.setUint32(28, sampleRate * 2, Endian.little);
  buf.setUint16(32, 2, Endian.little);
  buf.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  buf.setUint32(40, dataLen, Endian.little);

  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i] * 32767.0).round().clamp(-32768, 32767);
    buf.setInt16(44 + i * 2, v, Endian.little);
  }
  return buf.buffer.asUint8List();
}

/// Generates clean Quds 1.2 `quds:audio` synth code.
String generateQudsAudioSynthCode({
  required String presetId,
  required String waveform,
  required double freqHz,
  required double slideHz,
  required int durationMs,
  required double attack,
  required double decay,
  required double sustain,
  required double release,
}) {
  return '''use quds:audio as audio

# Procedural SFX: $presetId
sfx_$presetId = audio.synth(
  wave: "$waveform",
  freq: ${freqHz.toStringAsFixed(0)},
  slide: ${slideHz.toStringAsFixed(0)},
  durationMs: $durationMs,
  adsr: [${attack.toStringAsFixed(2)}, ${decay.toStringAsFixed(2)}, ${sustain.toStringAsFixed(2)}, ${release.toStringAsFixed(2)}],
)

audio.play(sfx_$presetId, volume: 0.85)
''';
}

/// Feature #4 — Procedural Audio SFX & Waveform Synth Studio.
class QudsAudioSfxStudioWidget extends StatefulWidget {
  const QudsAudioSfxStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onExportWavBase64,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final void Function(String fileName, String base64Wav) onExportWavBase64;
  final VoidCallback onClose;

  @override
  State<QudsAudioSfxStudioWidget> createState() =>
      _QudsAudioSfxStudioWidgetState();
}

class _QudsAudioSfxStudioWidgetState extends State<QudsAudioSfxStudioWidget> {
  String _presetId = 'laser';
  String _waveform = 'saw';
  double _freqHz = 920;
  double _slideHz = -680;
  int _durationMs = 260;
  double _attack = 0.04;
  double _decay = 0.25;
  double _sustain = 0.45;
  double _release = 0.35;
  String? _exportStatus;

  void _applyPreset(QudsSfxPreset p) {
    setState(() {
      _presetId = p.id;
      _waveform = p.waveform;
      _freqHz = p.freqHz;
      _slideHz = p.slideHz;
      _durationMs = p.durationMs;
      _attack = p.attack;
      _decay = p.decay;
      _sustain = p.sustain;
      _release = p.release;
      _exportStatus = null;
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

    final samples = synthesizeQudsSfxSamples(
      waveform: _waveform,
      freqHz: _freqHz,
      slideHz: _slideHz,
      durationMs: _durationMs,
      attack: _attack,
      decay: _decay,
      sustain: _sustain,
      release: _release,
    );
    final wavBytes = encodeQudsWav16(samples);
    final code = generateQudsAudioSynthCode(
      presetId: _presetId,
      waveform: _waveform,
      freqHz: _freqHz,
      slideHz: _slideHz,
      durationMs: _durationMs,
      attack: _attack,
      decay: _decay,
      sustain: _sustain,
      release: _release,
    );

    return Material(
      key: const Key('ide_audio_sfx_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.graphic_eq_rounded,
                    size: 18, color: Color(0xFFA78BFA)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو المؤثرات الصوتية والموجات الإجرائية (quds:audio SFX)'
                        : 'Procedural SFX & Waveform Synth Studio (quds:audio)',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FilledButton.icon(
                  key: const Key('ide_audio_export_wav_btn'),
                  onPressed: () {
                    final fname = 'sfx_$_presetId.wav.b64';
                    widget.onExportWavBase64(fname, base64Encode(wavBytes));
                    setState(() {
                      _exportStatus = widget.arabic
                          ? '✓ تم توليد وتصدير WAV حقيقي (${(wavBytes.length / 1024).toStringAsFixed(1)} KB • 22.05kHz 16-bit PCM)'
                          : '✓ Exported 16-bit PCM WAV (${(wavBytes.length / 1024).toStringAsFixed(1)} KB)';
                    });
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.audio_file_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'تصدير .wav' : 'Export .wav',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  key: const Key('ide_audio_insert_code_btn'),
                  onPressed: () => widget.onInsertCode(code),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'إدراج كود الصوت' : 'Insert Code',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          if (_exportStatus != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(
                _exportStatus!,
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: Row(
              children: [
                // Left: Presets + Waveform & ADSR controls
                SizedBox(
                  width: 280,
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
                            widget.arabic
                                ? 'مؤثرات ألعاب وواجهات جاهزة'
                                : 'Game & UI SFX Presets',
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
                              for (final p in qudsBuiltInSfxPresets)
                                ChoiceChip(
                                  key: Key('ide_sfx_preset_${p.id}'),
                                  label: Text(
                                    widget.arabic ? p.nameAr : p.nameEn,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: _presetId == p.id,
                                  onSelected: (_) => _applyPreset(p),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.arabic ? 'شكل الموجة' : 'Oscillator Wave',
                            style: TextStyle(
                                color: text,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5),
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 5,
                            runSpacing: 5,
                            children: [
                              for (final wf in [
                                'sine',
                                'square',
                                'saw',
                                'triangle',
                                'noise'
                              ])
                                ChoiceChip(
                                  label: Text(wf,
                                      style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5)),
                                  selected: _waveform == wf,
                                  onSelected: (_) =>
                                      setState(() => _waveform = wf),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _synthSlider(
                              widget.arabic ? 'التردد (Hz)' : 'Frequency',
                              '${_freqHz.round()} Hz',
                              _freqHz,
                              80,
                              2000,
                              (v) => setState(() => _freqHz = v),
                              text,
                              muted),
                          _synthSlider(
                              widget.arabic ? 'انزلاق التردد' : 'Freq Slide',
                              '${_slideHz.round()} Hz',
                              _slideHz,
                              -1200,
                              1200,
                              (v) => setState(() => _slideHz = v),
                              text,
                              muted),
                          _synthSlider(
                              widget.arabic ? 'المدة (ms)' : 'Duration',
                              '$_durationMs ms',
                              _durationMs.toDouble(),
                              80,
                              800,
                              (v) => setState(() => _durationMs = v.round()),
                              text,
                              muted),
                          _synthSlider(
                              'Attack / Release',
                              '${_attack.toStringAsFixed(2)} / ${_release.toStringAsFixed(2)}',
                              _release,
                              0.05,
                              0.6,
                              (v) => setState(() => _release = v),
                              text,
                              muted),
                        ],
                      ),
                    ),
                  ),
                ),
                // Center: Oscilloscope Waveform + ADSR Visualizer
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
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
                                    ? 'عارض الموجة الصوتية ومغلف ADSR الحي'
                                    : 'Live Oscilloscope & ADSR Envelope',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '22.05 kHz • 16-bit PCM • ${(wavBytes.length / 1024).toStringAsFixed(1)} KB',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                color: Color(0xFF38BDF8),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A0F1A),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: CustomPaint(
                              painter: _WaveformOscilloscopePainter(
                                samples: samples,
                                attack: _attack,
                                decay: _decay,
                                sustain: _sustain,
                                release: _release,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _legendDot(
                                widget.arabic ? 'الموجة الصوتية' : 'PCM Wave',
                                const Color(0xFF38BDF8),
                                muted),
                            _legendDot(
                                widget.arabic ? 'مغلف ADSR' : 'ADSR Envelope',
                                const Color(0xFFA78BFA),
                                muted),
                            Text(
                              'Samples: ${samples.length}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  color: muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Right: Generated quds:audio code
                Expanded(
                  flex: 3,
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
                        Text(
                          widget.arabic
                              ? 'كود quds:audio المولّد'
                              : 'Generated quds:audio Code',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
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
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  height: 1.45,
                                  color: Color(0xFFC4B5FD),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(String label, Color color, Color muted) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 11, color: muted)),
      ],
    );
  }

  Widget _synthSlider(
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
              child: Text(label, style: TextStyle(color: text, fontSize: 11)),
            ),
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
}

class _WaveformOscilloscopePainter extends CustomPainter {
  const _WaveformOscilloscopePainter({
    required this.samples,
    required this.attack,
    required this.decay,
    required this.sustain,
    required this.release,
  });

  final Float32List samples;
  final double attack;
  final double decay;
  final double sustain;
  final double release;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    // Grid lines
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);
    canvas.drawLine(Offset(0, size.height * 0.25),
        Offset(size.width, size.height * 0.25), gridPaint);
    canvas.drawLine(Offset(0, size.height * 0.75),
        Offset(size.width, size.height * 0.75), gridPaint);

    // Waveform path
    if (samples.isNotEmpty) {
      final path = Path();
      final stride = math.max(1, samples.length ~/ 260);
      var first = true;
      for (var i = 0; i < samples.length; i += stride) {
        final x = (i / samples.length) * size.width;
        final y = midY - samples[i] * (size.height * 0.42);
        if (first) {
          path.moveTo(x, y);
          first = false;
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF38BDF8).withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF38BDF8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // ADSR Envelope Overlay
    final aX = attack.clamp(0.01, 0.4) * size.width;
    final dX = (attack + decay).clamp(0.05, 0.85) * size.width;
    final rX = (1.0 - release.clamp(0.05, 0.6)).clamp(0.1, 0.98) * size.width;
    final topY = size.height * 0.08;
    final susY = midY - sustain * (size.height * 0.42);
    final adsrPath = Path()
      ..moveTo(0, midY)
      ..lineTo(aX, topY)
      ..lineTo(dX, susY)
      ..lineTo(math.max(dX, rX), susY)
      ..lineTo(size.width, midY);

    canvas.drawPath(
      adsrPath,
      Paint()
        ..color = const Color(0xFFA78BFA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformOscilloscopePainter oldDelegate) =>
      true;
}

// =============================================================================
// #6 — QHTML Live Template & Responsive Preview Studio
// =============================================================================

/// Result of rendering a `.qhtml` template against a JSON mock context.
class QudsQhtmlRenderResult {
  const QudsQhtmlRenderResult({
    required this.renderedHtml,
    required this.title,
    required this.headings,
    required this.paragraphs,
    required this.listItems,
    required this.badges,
    required this.error,
  });

  final String renderedHtml;
  final String title;
  final List<String> headings;
  final List<String> paragraphs;
  final List<String> listItems;
  final List<String> badges;
  final String? error;
}

/// Evaluates `{{ key }}` interpolations, `{% if key %}...{% endif %}`, and
/// `{% for item in list %}...{% endfor %}` blocks in a `.qhtml` template
/// against [contextJson], returning compiled HTML + structured preview nodes.
QudsQhtmlRenderResult renderQhtmlTemplatePreview(
  String qhtmlSource,
  String contextJson,
) {
  Map<String, Object?> ctx = {};
  String? error;
  try {
    final decoded = jsonDecode(contextJson);
    if (decoded is Map<String, Object?>) {
      ctx = decoded;
    }
  } catch (e) {
    error = 'JSON Context: $e';
  }

  var out = qhtmlSource;
  // Strip optional frontmatter block `--- ... ---`
  out = out.replaceFirst(RegExp(r'^---[\s\S]*?---\s*'), '');

  // Handle {% for x in list %}...{% endfor %}
  out = out.replaceAllMapped(
    RegExp(r'\{%\s*for\s+(\w+)\s+in\s+(\w+)\s*%\}([\s\S]*?)\{%\s*endfor\s*%\}'),
    (m) {
      final itemVar = m.group(1)!;
      final listKey = m.group(2)!;
      final body = m.group(3)!;
      final listVal = ctx[listKey];
      if (listVal is! List) return '';
      final sb = StringBuffer();
      for (final elem in listVal) {
        var chunk = body;
        if (elem is Map) {
          for (final kv in elem.entries) {
            chunk = chunk.replaceAll(
              RegExp('\\{\\{\\s*$itemVar\\.${kv.key}\\s*\\}\\}'),
              '${kv.value}',
            );
          }
        }
        chunk = chunk.replaceAll(
          RegExp('\\{\\{\\s*$itemVar\\s*\\}\\}'),
          '$elem',
        );
        sb.write(chunk);
      }
      return sb.toString();
    },
  );

  // Handle {% if flag %}...{% endif %}
  out = out.replaceAllMapped(
    RegExp(r'\{%\s*if\s+(\w+)\s*%\}([\s\S]*?)\{%\s*endif\s*%\}'),
    (m) {
      final key = m.group(1)!;
      final val = ctx[key];
      final truthy = val == true ||
          (val is String && val.isNotEmpty) ||
          (val is num && val != 0);
      return truthy ? m.group(2)! : '';
    },
  );

  // Interpolate {{ key }}
  out = out.replaceAllMapped(
    RegExp(r'\{\{\s*([A-Za-z0-9_.]+)\s*\}\}'),
    (m) {
      final key = m.group(1)!;
      final val = ctx[key];
      return val == null ? m.group(0)! : '$val';
    },
  );

  String stripTags(String raw) => raw
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  final titleMatch =
      RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false)
          .firstMatch(out);
  final headings =
      RegExp(r'<h[1-3][^>]*>([\s\S]*?)</h[1-3]>', caseSensitive: false)
          .allMatches(out)
          .map((m) => stripTags(m.group(1)!))
          .where((s) => s.isNotEmpty)
          .toList();
  final paragraphs = RegExp(r'<p[^>]*>([\s\S]*?)</p>', caseSensitive: false)
      .allMatches(out)
      .map((m) => stripTags(m.group(1)!))
      .where((s) => s.isNotEmpty)
      .toList();
  final listItems = RegExp(r'<li[^>]*>([\s\S]*?)</li>', caseSensitive: false)
      .allMatches(out)
      .map((m) => stripTags(m.group(1)!))
      .where((s) => s.isNotEmpty)
      .toList();
  final badges = RegExp(
          r'<(span|button)[^>]*class="[^"]*(badge|pill|btn)[^"]*"[^>]*>([\s\S]*?)</\1>',
          caseSensitive: false)
      .allMatches(out)
      .map((m) => stripTags(m.group(3)!))
      .where((s) => s.isNotEmpty)
      .toList();

  return QudsQhtmlRenderResult(
    renderedHtml: out.trim(),
    title: titleMatch != null
        ? stripTags(titleMatch.group(1)!)
        : (headings.isNotEmpty ? headings.first : 'Quds Web QHTML'),
    headings: headings,
    paragraphs: paragraphs,
    listItems: listItems,
    badges: badges,
    error: error,
  );
}

const _defaultQhtmlTemplate = '''<section class="hero">
  <span class="badge">{{ badge }}</span>
  <h1>{{ title }}</h1>
  <p>{{ subtitle }}</p>
  {% if isLive %}
  <button class="btn">Live Server Online — {{ version }}</button>
  {% endif %}
</section>
<ul class="features">
  {% for item in items %}
  <li>{{ item.name }} — {{ item.status }}</li>
  {% endfor %}
</ul>''';

const _defaultQhtmlContext = '''{
  "appName": "بوابة قدس ويب v3.0",
  "badge": "Quds Web 1.2",
  "title": "بوابة قدس الطبية السريعة",
  "subtitle": "قالب QHTML تفاعلي مع حقن بيانات فوري ومعاينة متجاوبة لجميع الشاشات.",
  "isLive": true,
  "version": "v3.0.0",
  "items": [
    {"name": "عيادة القلب والشرايين", "status": "متاح الآن"},
    {"name": "مختبر التحاليل الذكي", "status": "نتائج فورية"},
    {"name": "حجز المواعيد الإلكتروني", "status": "24/7"}
  ]
}''';

/// Feature #6 — QHTML Live Template & Responsive Preview Studio.
class QudsQhtmlStudioWidget extends StatefulWidget {
  const QudsQhtmlStudioWidget({
    super.key,
    required this.projectFiles,
    required this.arabic,
    required this.isDark,
    required this.onSaveHtml,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final bool arabic;
  final bool isDark;
  final void Function(String fileName, String content) onSaveHtml;
  final VoidCallback onClose;

  @override
  State<QudsQhtmlStudioWidget> createState() => _QudsQhtmlStudioWidgetState();
}

class _QudsQhtmlStudioWidgetState extends State<QudsQhtmlStudioWidget> {
  late final TextEditingController _templateCtrl;
  late final TextEditingController _contextCtrl;
  String _viewport = 'desktop'; // mobile, tablet, desktop
  bool _showCompiledHtml = false;
  String? _savedBanner;

  @override
  void initState() {
    super.initState();
    String initialTpl = _defaultQhtmlTemplate;
    for (final entry in widget.projectFiles.entries) {
      final path = entry.key;
      final src = entry.value;
      if (path.endsWith('.qhtml') &&
          !path.contains('_layout') &&
          src.contains('{{') &&
          (src.contains('<h1') || src.contains('<li'))) {
        initialTpl = src;
        break;
      }
    }
    _templateCtrl = TextEditingController(text: initialTpl);
    _contextCtrl = TextEditingController(text: _defaultQhtmlContext);
  }

  @override
  void dispose() {
    _templateCtrl.dispose();
    _contextCtrl.dispose();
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

    final rendered =
        renderQhtmlTemplatePreview(_templateCtrl.text, _contextCtrl.text);

    return Material(
      key: const Key('ide_qhtml_studio_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.web_rounded,
                    size: 18, color: Color(0xFF34D399)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو قوالب الويب QHTML المتجاوب وحقن البيانات'
                        : 'QHTML Live Template & Responsive Preview Studio',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SegmentedButton<String>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: [
                    ButtonSegment(
                      value: 'mobile',
                      icon: const Icon(Icons.smartphone_rounded, size: 14),
                      label: Text(widget.arabic ? 'هاتف' : 'Mobile',
                          style: const TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: 'tablet',
                      icon: const Icon(Icons.tablet_mac_rounded, size: 14),
                      label: Text(widget.arabic ? 'تابلت' : 'Tablet',
                          style: const TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: 'desktop',
                      icon: const Icon(Icons.desktop_windows_rounded, size: 14),
                      label: Text(widget.arabic ? 'ديسكتوب' : 'Desktop',
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                  selected: {_viewport},
                  onSelectionChanged: (s) =>
                      setState(() => _viewport = s.first),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('ide_qhtml_toggle_html_btn'),
                  selected: _showCompiledHtml,
                  label: const Text('HTML', style: TextStyle(fontSize: 11)),
                  onSelected: (v) => setState(() => _showCompiledHtml = v),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  key: const Key('ide_qhtml_export_btn'),
                  onPressed: () {
                    widget.onSaveHtml('preview.html', rendered.renderedHtml);
                    setState(() => _savedBanner = widget.arabic
                        ? '✓ تم تصدير preview.html بنجاح'
                        : '✓ Exported preview.html');
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.save_alt_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'تصدير HTML' : 'Export HTML',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          if (_savedBanner != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(
                _savedBanner!,
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: Row(
              children: [
                // Left: QHTML Template + Mock JSON Context
                Expanded(
                  flex: 4,
                  child: Column(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(8, 8, 4, 4),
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
                                widget.arabic
                                    ? 'قالب QHTML ({{ expr }} و {% for %})'
                                    : 'QHTML Template Source',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: TextField(
                                  controller: _templateCtrl,
                                  textDirection: TextDirection.ltr,
                                  onChanged: (_) => setState(() {}),
                                  maxLines: null,
                                  expands: true,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    color: Color(0xFF7DD3FC),
                                  ),
                                  decoration: const InputDecoration(
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 4,
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(8, 4, 4, 8),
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
                                widget.arabic
                                    ? 'بيانات السياق التجريبية (Mock Context JSON)'
                                    : 'Mock Context Data (JSON)',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: TextField(
                                  controller: _contextCtrl,
                                  textDirection: TextDirection.ltr,
                                  onChanged: (_) => setState(() {}),
                                  maxLines: null,
                                  expands: true,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: Color(0xFFFDE68A),
                                  ),
                                  decoration: const InputDecoration(
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Right: Live Responsive Device Frame OR Compiled HTML
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(4, 8, 8, 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B111C),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: _showCompiledHtml
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.arabic
                                    ? 'كود HTML الناتج بعد التجميع (Transpiled HTML)'
                                    : 'Transpiled HTML Output',
                                style: const TextStyle(
                                    color: Color(0xFF34D399),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: SingleChildScrollView(
                                  child: SelectableText(
                                    rendered.renderedHtml,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      height: 1.5,
                                      color: Color(0xFFE2E8F0),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Center(
                            child: Container(
                              width: _viewport == 'mobile'
                                  ? 310
                                  : _viewport == 'tablet'
                                      ? 460
                                      : double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFF111827),
                                borderRadius: BorderRadius.circular(
                                    _viewport == 'mobile' ? 24 : 12),
                                border: Border.all(
                                  color: const Color(0xFF38BDF8)
                                      .withValues(alpha: 0.45),
                                  width: _viewport == 'mobile' ? 3 : 1.5,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Browser / Device bar
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E293B),
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(
                                            _viewport == 'mobile' ? 21 : 10),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.lock_rounded,
                                            size: 12, color: Color(0xFF34D399)),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            'http://localhost:8080/preview • ${_viewport.toUpperCase()}',
                                            textDirection: TextDirection.ltr,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 10.5,
                                              color: Color(0xFF94A3B8),
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (rendered.badges.isNotEmpty)
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 6,
                                              children: [
                                                for (final b in rendered.badges)
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 10,
                                                        vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                              0xFF38BDF8)
                                                          .withValues(
                                                              alpha: 0.16),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              999),
                                                      border: Border.all(
                                                          color: const Color(
                                                              0xFF38BDF8)),
                                                    ),
                                                    child: Text(
                                                      b,
                                                      style: const TextStyle(
                                                        color:
                                                            Color(0xFF7DD3FC),
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          const SizedBox(height: 10),
                                          for (final h in rendered.headings)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 6),
                                              child: Text(
                                                h,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 20,
                                                ),
                                              ),
                                            ),
                                          for (final p in rendered.paragraphs)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 12),
                                              child: Text(
                                                p,
                                                style: const TextStyle(
                                                  color: Color(0xFF94A3B8),
                                                  fontSize: 13,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ),
                                          for (final item in rendered.listItems)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                  bottom: 8),
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF1E293B),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                    color: const Color(
                                                        0xFF334155)),
                                              ),
                                              child: Row(
                                                children: [
                                                  const Icon(
                                                    Icons.check_circle_rounded,
                                                    size: 15,
                                                    color: Color(0xFF34D399),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      item,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w600,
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
                                ],
                              ),
                            ),
                          ),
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
