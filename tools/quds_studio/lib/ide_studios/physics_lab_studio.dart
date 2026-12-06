/// Interactive 2D rigid-body physics and colliders lab backed by QudsPhysicsWorld.
library;

import 'dart:async';
import 'dart:math' as math;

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
