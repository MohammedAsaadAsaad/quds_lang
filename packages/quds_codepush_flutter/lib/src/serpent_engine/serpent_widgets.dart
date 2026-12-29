import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'serpent_audio.dart';
import 'serpent_physics.dart';
import 'serpent_renderer.dart';
import 'serpent_types.dart';

class _SerpentFrameNotifier extends ChangeNotifier {
  void tick() => notifyListeners();
}

/// Reusable, high-performance 60/120 FPS 2.5D Organic Serpent Simulation SDUI
/// Widget (`ui.serpentWorld`) with zero per-frame Flutter widget rebuilds.
class QudsSerpentWorldWidget extends StatefulWidget {
  const QudsSerpentWorldWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final Future<void> Function(String action, [Map<String, Object?> payload])
      onAction;

  @override
  State<QudsSerpentWorldWidget> createState() => _QudsSerpentWorldWidgetState();
}

class _QudsSerpentWorldWidgetState extends State<QudsSerpentWorldWidget>
    with SingleTickerProviderStateMixin {
  late SerpentWorldEngine _engine;
  late SerpentAudioController _audio;
  final _SerpentFrameNotifier _frameNotifier = _SerpentFrameNotifier();
  final FocusNode _focusNode = FocusNode();

  Ticker? _ticker;
  Duration _lastTick = Duration.zero;
  double _smoothFps = 60.0;
  double _smoothFrameMs = 16.6;
  double _hudSyncAccum = 0.0;

  String _loadedSessionKey = '';
  int _lastRestartNonce = 0;
  int _lastAbilityNonce = 0;
  int _lastBenchNonce = 0;
  bool _reportedEnd = false;
  Size _lastSize = const Size(420, 720);

  // Virtual thumbstick indicator for ultra-smooth 360° touch steering
  Offset? _stickOrigin;
  Offset? _stickCurrent;

  // Keyboard directional state
  bool _keyUp = false;
  bool _keyDown = false;
  bool _keyLeft = false;
  bool _keyRight = false;

  @override
  void initState() {
    super.initState();
    _audio = SerpentAudioController(
      sfxEnabled: widget.node['sfx'] != false,
      musicEnabled: widget.node['music'] == true,
      hapticsEnabled: widget.node['haptics'] != false,
    );
    _engine = _buildEngine(widget.node);
    _loadedSessionKey = _sessionKey(widget.node);
    _lastRestartNonce = _asInt(widget.node['restartNonce']) ?? 0;
    _lastAbilityNonce = _asInt(widget.node['abilityNonce']) ?? 0;
    _lastBenchNonce = _asInt(widget.node['benchmarkNonce']) ?? 0;
    _audio.syncAmbience();
    _ticker = createTicker(_onTick)..start();
  }

  String _sessionKey(Map<Object?, Object?> n) =>
      '${n['mode'] ?? 'campaign'}|${n['missionId'] ?? 1}|${n['envId'] ?? ''}|${n['seed'] ?? 20261229}|${n['sessionNonce'] ?? 1}|${(n['customWorldJson'] ?? '').toString().hashCode}';

  SerpentWorldEngine _buildEngine(Map<Object?, Object?> n) {
    final envIdStr = '${n['envId'] ?? ''}'.trim();
    final envOverride = envIdStr.isEmpty
        ? -1
        : SerpentEnvSpec.resolveById(envIdStr).index;
    final mission = SerpentMissionConfig.resolve(
      mode: '${n['mode'] ?? 'campaign'}',
      missionId: (_asInt(n['missionId']) ?? 1).clamp(1, 200),
      envOverride: envOverride,
      seed: _asInt(n['seed']) ?? 20261229,
    );
    final eng = SerpentWorldEngine(
      mission: mission,
      species: SnakeSpeciesSpec.resolve('${n['speciesId'] ?? 'emerald_viper'}'),
      audio: _audio,
      relaxedMode: n['relaxedMode'] == true,
      customSkinPrimary: _parseColorInt(n['customSkinPrimary']),
      customSkinSecondary: _parseColorInt(n['customSkinSecondary']),
      customPattern: '${n['customPattern'] ?? ''}'.trim().isEmpty
          ? null
          : '${n['customPattern']}',
      customEyeColor: _parseColorInt(n['customEyeColor']),
      customAbility: '${n['customAbility'] ?? ''}'.trim().isEmpty
          ? null
          : '${n['customAbility']}',
      customTrail: '${n['customTrail'] ?? 'none'}',
      customWorldJson: '${n['customWorldJson'] ?? ''}',
      evoSpeed: (_asInt(n['evoSpeed']) ?? 0).clamp(0, 15),
      evoHealth: (_asInt(n['evoHealth']) ?? 0).clamp(0, 15),
      evoLength: (_asInt(n['evoLength']) ?? 0).clamp(0, 15),
      evoThickness: (_asInt(n['evoThickness']) ?? 0).clamp(0, 15),
      evoVenom: (_asInt(n['evoVenom']) ?? 0).clamp(0, 15),
      evoBite: (_asInt(n['evoBite']) ?? 0).clamp(0, 15),
      evoConstrict: (_asInt(n['evoConstrict']) ?? 0).clamp(0, 15),
      evoCamo: (_asInt(n['evoCamo']) ?? 0).clamp(0, 15),
      evoRegen: (_asInt(n['evoRegen']) ?? 0).clamp(0, 15),
      evoSwim: (_asInt(n['evoSwim']) ?? 0).clamp(0, 15),
      evoResist: (_asInt(n['evoResist']) ?? 0).clamp(0, 15),
      evoSense: (_asInt(n['evoSense']) ?? 0).clamp(0, 15),
      graphicsQuality: '${n['graphicsQuality'] ?? 'high'}',
    );
    eng.paused = n['paused'] == true;
    return eng;
  }

  @override
  void didUpdateWidget(covariant QudsSerpentWorldWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final n = widget.node;
    _audio.configure(
      sfx: n['sfx'] != false,
      music: n['music'] == true,
      haptics: n['haptics'] != false,
    );

    final nextKey = _sessionKey(n);
    final restartNonce = _asInt(n['restartNonce']) ?? 0;
    if (nextKey != _loadedSessionKey || restartNonce != _lastRestartNonce) {
      _loadedSessionKey = nextKey;
      _lastRestartNonce = restartNonce;
      _reportedEnd = false;
      _engine = _buildEngine(n);
      _frameNotifier.tick();
      return;
    }

    // Live updates without resetting world
    _engine.relaxedMode = n['relaxedMode'] == true;
    _engine.graphicsQuality = '${n['graphicsQuality'] ?? 'high'}';
    _engine.paused = n['paused'] == true;
    if (n['customSkinPrimary'] != null) {
      _engine.customSkinPrimary = _parseColorInt(n['customSkinPrimary']);
    }
    if (n['customSkinSecondary'] != null) {
      _engine.customSkinSecondary = _parseColorInt(n['customSkinSecondary']);
    }
    final pat = '${n['customPattern'] ?? ''}'.trim();
    if (pat.isNotEmpty) _engine.customPattern = pat;
    if (n['customEyeColor'] != null) {
      _engine.customEyeColor = _parseColorInt(n['customEyeColor']);
    }
    final ab = '${n['customAbility'] ?? ''}'.trim();
    if (ab.isNotEmpty) _engine.customAbility = ab;
    _engine.customTrail = '${n['customTrail'] ?? _engine.customTrail}';

    final abNonce = _asInt(n['abilityNonce']) ?? 0;
    if (abNonce != _lastAbilityNonce) {
      _lastAbilityNonce = abNonce;
      _engine.triggerAbility();
    }

    final bNonce = _asInt(n['benchmarkNonce']) ?? 0;
    if (bNonce != _lastBenchNonce) {
      _lastBenchNonce = bNonce;
      final res = SerpentWorldEngine.runStressBenchmark(frames: 180);
      _emit('benchmark_done', res);
    }
  }

  void _onTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dtSec = (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    if (dtSec <= 0) return;

    final instMs = dtSec * 1000.0;
    _smoothFrameMs = _smoothFrameMs * 0.88 + instMs * 0.12;
    _smoothFps = _smoothFrameMs > 0.1 ? (1000.0 / _smoothFrameMs) : 60.0;

    // Apply keyboard directional steering if any arrow/WASD keys are held
    final kx = (_keyRight ? 1.0 : 0.0) - (_keyLeft ? 1.0 : 0.0);
    final ky = (_keyDown ? 1.0 : 0.0) - (_keyUp ? 1.0 : 0.0);
    if (kx != 0.0 || ky != 0.0) {
      _engine.steerTowardAngle(math.atan2(ky, kx));
    }

    _engine.update(dtSec);
    _frameNotifier.tick();

    if (!_reportedEnd) {
      if (_engine.victory) {
        _reportedEnd = true;
        _emit('mission_complete', _telemetry());
      } else if (_engine.defeated) {
        _reportedEnd = true;
        _emit('mission_failed', _telemetry());
      }
    }

    _hudSyncAccum += dtSec;
    if (_hudSyncAccum >= 0.35 && !_engine.paused && !_reportedEnd) {
      _hudSyncAccum = 0.0;
      _emit('hud_sync', _telemetry());
    }
  }

  Map<String, Object?> _telemetry() {
    final m = _engine.mission;
    final starRating = _engine.victory
        ? (_engine.hp >= _engine.maxHp * 0.72
            ? 3
            : (_engine.hp >= _engine.maxHp * 0.4 ? 2 : 1))
        : 0;
    return {
      'score': _engine.score,
      'lengthCm': _engine.lengthCm.round(),
      'spineNodes': _engine.nodeCount,
      'hp': _engine.hp.round(),
      'maxHp': _engine.maxHp.round(),
      'hunger': _engine.hunger.round(),
      'hydration': _engine.hydration.round(),
      'stamina': _engine.stamina.round(),
      'energy': _engine.energy.round(),
      'maxEnergy': _engine.maxEnergy.round(),
      'tempC': _engine.bodyTempC.round(),
      'inWater': _engine.inWater,
      'inBush': _engine.inBush,
      'sprinting': _engine.sprinting,
      'coiling': _engine.coiling,
      'abilityCooldown': double.parse(_engine.abilityCooldown.toStringAsFixed(1)),
      'activeAbility': _engine.activeAbilityEffect,
      'preyEaten': _engine.preyEaten,
      'stealthKills': _engine.stealthKills,
      'rivalsDefeated': _engine.rivalsDefeated,
      'bossesDefeated': _engine.bossesDefeated,
      'shrinesFound': _engine.shrinesFound,
      'raresCollected': _engine.raresCollected,
      'predatorsEscaped': _engine.predatorsEscaped,
      'progress': _engine.objectiveProgress,
      'target': m.objectiveTarget,
      'objectiveType': m.objectiveType,
      'coins': _engine.coinsEarned + (_engine.victory ? m.rewardCoins : 0),
      'evoPoints': _engine.evoEarned + (_engine.victory ? m.rewardEvo : 0),
      'gems': _engine.gemsEarned + (_engine.victory ? m.rewardGems : 0),
      'dna': _engine.dnaEarned + (_engine.victory ? m.rewardDna : 0),
      'xp': _engine.xpEarned + (_engine.victory ? (90 + m.missionId * 6) : 0),
      'starRating': starRating,
      'elapsedSec': _engine.elapsedSec.round(),
      'dayPhase': double.parse(_engine.dayPhase.toStringAsFixed(2)),
      'fps': double.parse(_smoothFps.toStringAsFixed(1)),
      'physicsMs': double.parse(_engine.lastPhysicsMs.toStringAsFixed(2)),
    };
  }

  void _emit(String event, Map<String, Object?> payload) {
    final action = '${widget.node['onEvent'] ?? ''}'.trim();
    if (action.isEmpty) return;
    widget.onAction(action, {'event': event, ...payload});
  }

  void _steerFromPoint(Offset localPos) {
    if (_stickOrigin != null) {
      final d = localPos - _stickOrigin!;
      if (d.distance > 6.0) {
        _engine.steerTowardAngle(math.atan2(d.dy, d.dx));
      }
      _stickCurrent = localPos;
    } else {
      // Fallback steer toward point relative to viewport center
      final cx = _lastSize.width * 0.5;
      final cy = _lastSize.height * 0.5;
      final dx = localPos.dx - cx;
      final dy = localPos.dy - cy;
      if (dx * dx + dy * dy > 36.0) {
        _engine.steerTowardAngle(math.atan2(dy, dx));
      }
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent ev) {
    final k = ev.logicalKey;
    final isDown = ev is KeyDownEvent || ev is KeyRepeatEvent;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyW) {
      _keyUp = isDown;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.keyS) {
      _keyDown = isDown;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyA) {
      _keyLeft = isDown;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyD) {
      _keyRight = isDown;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.shiftLeft ||
        k == LogicalKeyboardKey.shiftRight ||
        k == LogicalKeyboardKey.space) {
      _engine.sprinting = isDown;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyC) {
      _engine.coiling = isDown;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyE && ev is KeyDownEvent) {
      _engine.triggerAbility();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _audio.dispose();
    _frameNotifier.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showPerf = widget.node['showPerfOverlay'] == true;
    final showControls = widget.node['showTouchControls'] != false;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _lastSize = Size(
            constraints.maxWidth.isFinite ? constraints.maxWidth : 400,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 640,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              // 60/120 FPS Organic World Canvas + Drag-Anywhere Virtual Joystick
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (d) {
                  _focusNode.requestFocus();
                  setState(() {
                    _stickOrigin = d.localPosition;
                    _stickCurrent = d.localPosition;
                  });
                },
                onPanUpdate: (d) {
                  _steerFromPoint(d.localPosition);
                  if (_stickOrigin != null) {
                    setState(() => _stickCurrent = d.localPosition);
                  }
                },
                onPanEnd: (_) {
                  setState(() {
                    _stickOrigin = null;
                    _stickCurrent = null;
                  });
                },
                onTapDown: (d) {
                  _focusNode.requestFocus();
                  _stickOrigin = null;
                  _steerFromPoint(d.localPosition);
                },
                onDoubleTap: () => _engine.triggerAbility(),
                child: MouseRegion(
                  onHover: (ev) {
                    if (widget.node['mouseSteer'] == true) {
                      _stickOrigin = null;
                      _steerFromPoint(ev.localPosition);
                    }
                  },
                  child: ClipRect(
                    child: CustomPaint(
                      painter: SerpentWorldPainter(
                        engine: _engine,
                        showPerfOverlay: showPerf,
                        fps: _smoothFps,
                        frameMs: _smoothFrameMs,
                        repaint: _frameNotifier,
                      ),
                      size: _lastSize,
                    ),
                  ),
                ),
              ),

              // Subtle Translucent Virtual Joystick Ring while steering
              if (_stickOrigin != null && _stickCurrent != null)
                IgnorePointer(
                  child: CustomPaint(
                    painter: _JoystickOverlayPainter(
                      origin: _stickOrigin!,
                      current: _stickCurrent!,
                    ),
                    size: _lastSize,
                  ),
                ),

              // Zero-Latency Ergonomic On-Canvas Action Buttons (Sprint, Coil, Ability)
              if (showControls)
                Positioned(
                  right: 12,
                  bottom: 14,
                  child: AnimatedBuilder(
                    animation: _frameNotifier,
                    builder: (context, _) {
                      final abReady =
                          _engine.abilityCooldown <= 0.05 && _engine.energy >= 22.0;
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SerpentActionPad(
                            icon: Icons.autorenew_rounded,
                            active: _engine.coiling,
                            color: const Color(0xFF38BDF8),
                            onPressChanged: (v) => _engine.coiling = v,
                          ),
                          const SizedBox(width: 8),
                          _SerpentActionPad(
                            icon: Icons.bolt_rounded,
                            active: _engine.sprinting,
                            color: const Color(0xFFF59E0B),
                            onPressChanged: (v) => _engine.sprinting = v,
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _engine.triggerAbility(),
                            child: Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: abReady
                                      ? const [Color(0xFF10B981), Color(0xFF059669)]
                                      : const [Color(0xFF334155), Color(0xFF1E293B)],
                                ),
                                border: Border.all(
                                  color: abReady
                                      ? const Color(0xFFA7F3D0)
                                      : const Color(0xFF64748B),
                                  width: 2,
                                ),
                                boxShadow: abReady
                                    ? const [
                                        BoxShadow(
                                          color: Color(0x7710B981),
                                          blurRadius: 12,
                                        )
                                      ]
                                    : null,
                              ),
                              child: Center(
                                child: abReady
                                    ? const Icon(Icons.auto_awesome,
                                        color: Colors.white, size: 24)
                                    : Text(
                                        _engine.abilityCooldown > 0.1
                                            ? '${_engine.abilityCooldown.ceil()}s'
                                            : '${_engine.energy.round()}',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SerpentActionPad extends StatelessWidget {
  const _SerpentActionPad({
    required this.icon,
    required this.active,
    required this.color,
    required this.onPressChanged,
  });

  final IconData icon;
  final bool active;
  final Color color;
  final ValueChanged<bool> onPressChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => onPressChanged(true),
      onTapUp: (_) => onPressChanged(false),
      onTapCancel: () => onPressChanged(false),
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? color.withValues(alpha: 0.90) : const Color(0x990F172A),
          border: Border.all(
            color: active ? Colors.white : color.withValues(alpha: 0.75),
            width: 1.8,
          ),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}

class _JoystickOverlayPainter extends CustomPainter {
  _JoystickOverlayPainter({required this.origin, required this.current});

  final Offset origin;
  final Offset current;

  @override
  void paint(Canvas canvas, Size size) {
    const maxR = 46.0;
    final delta = current - origin;
    final dist = delta.distance;
    final knob = dist > maxR
        ? origin + Offset(delta.dx / dist * maxR, delta.dy / dist * maxR)
        : current;

    canvas.drawCircle(
      origin,
      maxR,
      Paint()
        ..color = const Color(0x28FFFFFF)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      origin,
      maxR,
      Paint()
        ..color = const Color(0x70A7F3D0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawCircle(
      knob,
      18.0,
      Paint()..color = const Color(0xB034D399),
    );
  }

  @override
  bool shouldRepaint(covariant _JoystickOverlayPainter oldDelegate) =>
      oldDelegate.origin != origin || oldDelegate.current != current;
}

/// Interactive 2D World & Level Editor SDUI Widget (`ui.serpentEditor`).
///
/// Allows placing & erasing Water, Vegetation, Rock Obstacles, Hazards,
/// Discovery Shrines, Rare DNA, Prey Spawns, and Predator Zones on an
/// editable biome map with Undo/Redo, Random Generation, Validation, JSON
/// Import/Export, and 1-tap Instant Playtest!
class QudsSerpentEditorWidget extends StatefulWidget {
  const QudsSerpentEditorWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final Future<void> Function(String action, [Map<String, Object?> payload])
      onAction;

  @override
  State<QudsSerpentEditorWidget> createState() =>
      _QudsSerpentEditorWidgetState();
}

class _EditorItem {
  _EditorItem({
    required this.kind,
    required this.x,
    required this.y,
    required this.r,
  });

  final String kind;
  final double x; // normalized 0..1
  final double y; // normalized 0..1
  final double r; // world radius 16..110

  Map<String, Object?> toJson() => {
        'kind': kind,
        'x': double.parse(x.toStringAsFixed(3)),
        'y': double.parse(y.toStringAsFixed(3)),
        'r': r.round(),
      };

  static _EditorItem fromJson(Map<Object?, Object?> m) => _EditorItem(
        kind: '${m['kind'] ?? 'rock'}',
        x: ((m['x'] as num?)?.toDouble() ?? 0.5).clamp(0.05, 0.95),
        y: ((m['y'] as num?)?.toDouble() ?? 0.5).clamp(0.05, 0.95),
        r: ((m['r'] as num?)?.toDouble() ?? 42.0).clamp(16.0, 120.0),
      );
}

class _QudsSerpentEditorWidgetState extends State<QudsSerpentEditorWidget> {
  final List<_EditorItem> _items = [];
  final List<List<_EditorItem>> _undo = [];
  final List<List<_EditorItem>> _redo = [];
  Size _canvasSize = const Size(360, 360);

  int _lastUndoNonce = 0;
  int _lastRedoNonce = 0;
  int _lastClearNonce = 0;
  int _lastRandomNonce = 0;
  int _lastExportNonce = 0;
  int _lastTestNonce = 0;
  int _lastImportNonce = 0;

  @override
  void initState() {
    super.initState();
    _lastUndoNonce = _asInt(widget.node['undoNonce']) ?? 0;
    _lastRedoNonce = _asInt(widget.node['redoNonce']) ?? 0;
    _lastClearNonce = _asInt(widget.node['clearNonce']) ?? 0;
    _lastRandomNonce = _asInt(widget.node['randomNonce']) ?? 0;
    _lastExportNonce = _asInt(widget.node['exportNonce']) ?? 0;
    _lastTestNonce = _asInt(widget.node['testNonce']) ?? 0;
    _lastImportNonce = _asInt(widget.node['importNonce']) ?? 0;

    final initJson = '${widget.node['initialJson'] ?? ''}'.trim();
    if (initJson.isNotEmpty && _tryImport(initJson)) {
      // loaded
    } else {
      _generateRandomWorld(notify: false);
    }
  }

  String get _biomeId => '${widget.node['biomeId'] ?? 'jungle'}';
  String get _tool => '${widget.node['tool'] ?? 'water'}';
  double get _brushR =>
      (_asDouble(widget.node['brushRadius']) ?? 48.0).clamp(18.0, 110.0);

  void _pushUndo() {
    _undo.add(_items
        .map((e) => _EditorItem(kind: e.kind, x: e.x, y: e.y, r: e.r))
        .toList());
    if (_undo.length > 40) _undo.removeAt(0);
    _redo.clear();
  }

  Map<String, Object?> _validate() {
    var hasSpawnClear = true;
    var preyCount = 0;
    var predCount = 0;
    var waterCount = 0;
    for (final it in _items) {
      if (it.kind == 'prey') preyCount++;
      if (it.kind == 'predator') predCount++;
      if (it.kind == 'water') waterCount++;
      if (it.kind == 'rock' || it.kind == 'hazard') {
        final dx = it.x - 0.5;
        final dy = it.y - 0.5;
        if (dx * dx + dy * dy < 0.08 * 0.08) {
          hasSpawnClear = false;
        }
      }
    }
    return {
      'valid': hasSpawnClear && _items.isNotEmpty,
      'spawnClear': hasSpawnClear,
      'itemCount': _items.length,
      'preyCount': preyCount,
      'predatorCount': predCount,
      'waterCount': waterCount,
    };
  }

  String _exportJson() {
    return jsonEncode({
      'biome': _biomeId,
      'items': _items.map((e) => e.toJson()).toList(),
    });
  }

  bool _tryImport(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final list = decoded['items'];
      if (list is! List) return false;
      _pushUndo();
      _items.clear();
      for (final m in list) {
        if (m is Map) _items.add(_EditorItem.fromJson(m));
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _generateRandomWorld({bool notify = true}) {
    _pushUndo();
    _items.clear();
    final rng = math.Random(DateTime.now().microsecondsSinceEpoch);
    for (var i = 0; i < 4; i++) {
      _items.add(_EditorItem(
          kind: 'water',
          x: 0.14 + rng.nextDouble() * 0.72,
          y: 0.14 + rng.nextDouble() * 0.72,
          r: 72.0 + rng.nextDouble() * 35.0));
    }
    for (var i = 0; i < 7; i++) {
      _items.add(_EditorItem(
          kind: 'bush',
          x: 0.1 + rng.nextDouble() * 0.8,
          y: 0.1 + rng.nextDouble() * 0.8,
          r: 42.0 + rng.nextDouble() * 20.0));
    }
    for (var i = 0; i < 6; i++) {
      final x = 0.1 + rng.nextDouble() * 0.8;
      final y = 0.1 + rng.nextDouble() * 0.8;
      if ((x - 0.5).abs() < 0.12 && (y - 0.5).abs() < 0.12) continue;
      _items.add(_EditorItem(kind: 'rock', x: x, y: y, r: 30.0 + rng.nextDouble() * 18.0));
    }
    for (var i = 0; i < 3; i++) {
      _items.add(_EditorItem(
          kind: 'shrine',
          x: 0.15 + rng.nextDouble() * 0.7,
          y: 0.15 + rng.nextDouble() * 0.7,
          r: 32.0));
    }
    for (var i = 0; i < 5; i++) {
      _items.add(_EditorItem(
          kind: 'prey',
          x: 0.1 + rng.nextDouble() * 0.8,
          y: 0.1 + rng.nextDouble() * 0.8,
          r: 22.0));
    }
    for (var i = 0; i < 2; i++) {
      _items.add(_EditorItem(
          kind: 'predator',
          x: i == 0 ? 0.2 : 0.8,
          y: i == 0 ? 0.22 : 0.78,
          r: 34.0));
    }
    if (notify) {
      setState(() {});
      _emit('changed');
    }
  }

  void _emit(String event) {
    final action = '${widget.node['onEvent'] ?? ''}'.trim();
    if (action.isEmpty) return;
    widget.onAction(action, {
      'event': event,
      'json': _exportJson(),
      'biomeId': _biomeId,
      ..._validate(),
    });
  }

  @override
  void didUpdateWidget(covariant QudsSerpentEditorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final n = widget.node;
    final undoN = _asInt(n['undoNonce']) ?? 0;
    if (undoN != _lastUndoNonce) {
      _lastUndoNonce = undoN;
      if (_undo.isNotEmpty) {
        _redo.add(List<_EditorItem>.from(_items));
        _items
          ..clear()
          ..addAll(_undo.removeLast());
        setState(() {});
        _emit('changed');
      }
    }
    final redoN = _asInt(n['redoNonce']) ?? 0;
    if (redoN != _lastRedoNonce) {
      _lastRedoNonce = redoN;
      if (_redo.isNotEmpty) {
        _undo.add(List<_EditorItem>.from(_items));
        _items
          ..clear()
          ..addAll(_redo.removeLast());
        setState(() {});
        _emit('changed');
      }
    }
    final clrN = _asInt(n['clearNonce']) ?? 0;
    if (clrN != _lastClearNonce) {
      _lastClearNonce = clrN;
      _pushUndo();
      _items.clear();
      setState(() {});
      _emit('changed');
    }
    final rndN = _asInt(n['randomNonce']) ?? 0;
    if (rndN != _lastRandomNonce) {
      _lastRandomNonce = rndN;
      _generateRandomWorld(notify: true);
    }
    final expN = _asInt(n['exportNonce']) ?? 0;
    if (expN != _lastExportNonce) {
      _lastExportNonce = expN;
      _emit('exported');
    }
    final tstN = _asInt(n['testNonce']) ?? 0;
    if (tstN != _lastTestNonce) {
      _lastTestNonce = tstN;
      _emit('playtest');
    }
    final impN = _asInt(n['importNonce']) ?? 0;
    if (impN != _lastImportNonce) {
      _lastImportNonce = impN;
      final s = '${n['importJson'] ?? ''}'.trim();
      if (s.isNotEmpty && _tryImport(s)) {
        setState(() {});
        _emit('changed');
      }
    }
  }

  void _applyAt(Offset pos) {
    final nx = (pos.dx / _canvasSize.width).clamp(0.05, 0.95);
    final ny = (pos.dy / _canvasSize.height).clamp(0.05, 0.95);
    if (_tool == 'eraser') {
      final before = _items.length;
      _items.removeWhere((it) {
        final dx = it.x - nx;
        final dy = it.y - ny;
        return dx * dx + dy * dy < 0.065 * 0.065;
      });
      if (_items.length != before) {
        setState(() {});
        _emit('changed');
      }
      return;
    }

    // Prevent placing solid rocks/hazards directly on snake spawn center
    if ((_tool == 'rock' || _tool == 'hazard') &&
        (nx - 0.5).abs() < 0.08 &&
        (ny - 0.5).abs() < 0.08) {
      return;
    }

    _pushUndo();
    if (_items.length >= 120) _items.removeAt(0);
    _items.add(_EditorItem(kind: _tool, x: nx, y: ny, r: _brushR));
    setState(() {});
    _emit('changed');
  }

  @override
  Widget build(BuildContext context) {
    final env = SerpentEnvSpec.resolveById(_biomeId);
    final val = _validate();

    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(
          constraints.maxWidth.isFinite ? constraints.maxWidth : 340.0,
          constraints.maxHeight.isFinite ? constraints.maxHeight : 340.0,
        );
        _canvasSize = Size(side, side);
        return Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: GestureDetector(
              onTapDown: (d) => _applyAt(d.localPosition),
              onPanUpdate: (d) {
                if (_tool == 'eraser') _applyAt(d.localPosition);
              },
              child: CustomPaint(
                size: _canvasSize,
                painter: _SerpentEditorPainter(
                  env: env,
                  items: _items,
                  spawnClear: val['spawnClear'] == true,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SerpentEditorPainter extends CustomPainter {
  _SerpentEditorPainter({
    required this.env,
    required this.items,
    required this.spawnClear,
  });

  final SerpentEnvSpec env;
  final List<_EditorItem> items;
  final bool spawnClear;

  @override
  void paint(Canvas canvas, Size size) {
    // Biome Terrain Background
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [env.groundA, env.groundB],
        ).createShader(Offset.zero & size),
    );

    // Subtle Coordinate Grid
    final gp = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1.0;
    for (var i = 1; i < 8; i++) {
      final p = size.width * i / 8;
      canvas.drawLine(Offset(p, 0), Offset(p, size.height), gp);
      canvas.drawLine(Offset(0, p), Offset(size.width, p), gp);
    }

    // World Features
    final scale = size.width / SerpentWorldEngine.worldSize;
    for (final it in items) {
      final c = Offset(it.x * size.width, it.y * size.height);
      final r = (it.r * scale).clamp(6.0, 44.0);
      final color = switch (it.kind) {
        'water' => const Color(0xCC0EA5E9),
        'bush' => const Color(0xCC22C55E),
        'rock' => const Color(0xDD78716C),
        'hazard' => const Color(0xCCEF4444),
        'shrine' => const Color(0xDD38BDF8),
        'rare' => const Color(0xDDA855F7),
        'prey' => const Color(0xDDFACC15),
        'predator' => const Color(0xDDF97316),
        _ => Colors.white70,
      };
      canvas.drawCircle(c, r, Paint()..color = color);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    }

    // Snake Spawn Point Marker (Center)
    final center = Offset(size.width * 0.5, size.height * 0.5);
    canvas.drawCircle(
      center,
      14.0,
      Paint()
        ..color = spawnClear
            ? const Color(0x4410B981)
            : const Color(0x66EF4444),
    );
    canvas.drawCircle(
      center,
      6.0,
      Paint()..color = spawnClear ? const Color(0xFF34D399) : const Color(0xFFEF4444),
    );
  }

  @override
  bool shouldRepaint(covariant _SerpentEditorPainter oldDelegate) => true;
}

int? _asInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

double? _asDouble(Object? v) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int? _parseColorInt(Object? v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is String) {
    final s = v.trim();
    if (s.isEmpty) return null;
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 6) return int.tryParse('FF$hex', radix: 16);
      if (hex.length == 8) return int.tryParse(hex, radix: 16);
    }
    if (s.startsWith('0x') || s.startsWith('0X')) {
      return int.tryParse(s.substring(2), radix: 16);
    }
    return int.tryParse(s);
  }
  return null;
}
