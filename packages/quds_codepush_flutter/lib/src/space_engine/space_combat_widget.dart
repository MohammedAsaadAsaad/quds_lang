import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'space_audio.dart';
import 'space_physics.dart';
import 'space_renderer.dart';
import 'space_types.dart';

class _SpaceFrameNotifier extends ChangeNotifier {
  void tick() => notifyListeners();
}

/// Reusable, high-performance 60/120 FPS 2.5D Space Combat SDUI Widget
/// (`ui.spaceCombat`) with zero per-frame Flutter widget rebuilds.
class QudsSpaceCombatWidget extends StatefulWidget {
  const QudsSpaceCombatWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final Future<void> Function(String action, [Map<String, Object?> payload])
      onAction;

  @override
  State<QudsSpaceCombatWidget> createState() => _QudsSpaceCombatWidgetState();
}

class _QudsSpaceCombatWidgetState extends State<QudsSpaceCombatWidget>
    with SingleTickerProviderStateMixin {
  late SpaceCombatEngine _engine;
  late SpaceAudioController _audio;
  final SpaceVisualCache _cache = SpaceVisualCache();
  final _SpaceFrameNotifier _frameNotifier = _SpaceFrameNotifier();
  final FocusNode _focusNode = FocusNode();

  Ticker? _ticker;
  Duration _lastTick = Duration.zero;
  double _smoothFps = 60.0;
  double _smoothFrameMs = 16.6;
  double _hudSyncAccum = 0.0;

  String _loadedSessionKey = '';
  int _lastRestartNonce = 0;
  int _lastSpecialNonce = 0;
  int _lastBenchNonce = 0;
  bool _reportedEnd = false;
  Size _lastSize = const Size(420, 720);

  @override
  void initState() {
    super.initState();
    _audio = SpaceAudioController(
      sfxEnabled: widget.node['sfx'] != false,
      musicEnabled: widget.node['music'] == true,
      hapticsEnabled: widget.node['haptics'] != false,
      masterVolume: _asDouble(widget.node['masterVolume']) ?? 1.0,
      sfxVolume: _asDouble(widget.node['sfxVolume']) ?? 0.85,
      musicVolume: _asDouble(widget.node['musicVolume']) ?? 0.65,
    );
    _engine = _buildEngine(widget.node);
    _loadedSessionKey = _sessionKey(widget.node);
    _lastRestartNonce = _asInt(widget.node['restartNonce']) ?? 0;
    _lastSpecialNonce = _asInt(widget.node['specialNonce']) ?? 0;
    _lastBenchNonce = _asInt(widget.node['benchmarkNonce']) ?? 0;
    _audio.syncBgm();
    _ticker = createTicker(_onTick)..start();
  }

  String _sessionKey(Map<Object?, Object?> n) =>
      '${n['mode'] ?? 'campaign'}|${n['missionId'] ?? 1}|${n['seed'] ?? 20261229}|${n['sessionNonce'] ?? 1}';

  SpaceCombatEngine _buildEngine(Map<Object?, Object?> n) {
    final mission = SpaceMissionConfig.resolve(
      mode: '${n['mode'] ?? 'campaign'}',
      missionId: (_asInt(n['missionId']) ?? 1).clamp(1, 150),
      seed: _asInt(n['seed']) ?? 20261229,
    );
    final eng = SpaceCombatEngine(
      mission: mission,
      ship: SpacecraftSpec.resolve('${n['shipId'] ?? 'vanguard_mk1'}'),
      primaryWeapon: WeaponSpec.resolve('${n['primaryWeaponId'] ?? 'plasma_twin'}'),
      secondaryWeapon: WeaponSpec.resolve('${n['secondaryWeaponId'] ?? 'seeker_micro'}'),
      audio: _audio,
      freeMovement: n['freeMovement'] != false,
      autoFire: n['autoFire'] != false,
      shipUpgradeLvl: (_asInt(n['shipUpgradeLvl']) ?? 0).clamp(0, 20),
      weaponUpgradeLvl: (_asInt(n['weaponUpgradeLvl']) ?? 0).clamp(0, 20),
      shieldUpgradeLvl: (_asInt(n['shieldUpgradeLvl']) ?? 0).clamp(0, 20),
      armorUpgradeLvl: (_asInt(n['armorUpgradeLvl']) ?? 0).clamp(0, 20),
      engineUpgradeLvl: (_asInt(n['engineUpgradeLvl']) ?? 0).clamp(0, 20),
      energyUpgradeLvl: (_asInt(n['energyUpgradeLvl']) ?? 0).clamp(0, 20),
      droneUpgradeLvl: (_asInt(n['droneUpgradeLvl']) ?? 0).clamp(0, 20),
      specialUpgradeLvl: (_asInt(n['specialUpgradeLvl']) ?? 0).clamp(0, 20),
      techOffense: (_asInt(n['techOffense']) ?? 0).clamp(0, 10),
      techDefense: (_asInt(n['techDefense']) ?? 0).clamp(0, 10),
      techMobility: (_asInt(n['techMobility']) ?? 0).clamp(0, 10),
      techTactical: (_asInt(n['techTactical']) ?? 0).clamp(0, 10),
      graphicsQuality: '${n['graphicsQuality'] ?? 'high'}',
    );
    eng.paused = n['paused'] == true;
    return eng;
  }

  @override
  void didUpdateWidget(covariant QudsSpaceCombatWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final n = widget.node;
    _audio.configure(
      sfx: n['sfx'] != false,
      music: n['music'] == true,
      haptics: n['haptics'] != false,
      masterVol: _asDouble(n['masterVolume']),
      sfxVol: _asDouble(n['sfxVolume']),
      musicVol: _asDouble(n['musicVolume']),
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

    // Live mid-flight configuration updates
    _engine.ship = SpacecraftSpec.resolve('${n['shipId'] ?? _engine.ship.id}');
    _engine.primaryWeapon = WeaponSpec.resolve('${n['primaryWeaponId'] ?? _engine.primaryWeapon.id}');
    _engine.secondaryWeapon = WeaponSpec.resolve('${n['secondaryWeaponId'] ?? _engine.secondaryWeapon.id}');
    _engine.freeMovement = n['freeMovement'] != false;
    _engine.autoFire = n['autoFire'] != false;
    _engine.graphicsQuality = '${n['graphicsQuality'] ?? 'high'}';
    _engine.paused = n['paused'] == true;

    final spNonce = _asInt(n['specialNonce']) ?? 0;
    if (spNonce != _lastSpecialNonce) {
      _lastSpecialNonce = spNonce;
      _engine.triggerSpecialAbility(free: _engine.mission.mode == 'training');
    }

    final bNonce = _asInt(n['benchmarkNonce']) ?? 0;
    if (bNonce != _lastBenchNonce) {
      _lastBenchNonce = bNonce;
      final res = SpaceCombatEngine.runStressBenchmark(frames: 180);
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
    return {
      'score': _engine.score,
      'credits': _engine.creditsEarned,
      'crystals': _engine.crystalsEarned,
      'rareCores': _engine.rareCoresEarned,
      'xp': _engine.mission.rewardXp + _engine.enemiesDefeated * 6,
      'enemiesDefeated': _engine.enemiesDefeated,
      'bossesDefeated': _engine.bossesDefeated,
      'wave': _engine.currentWave,
      'waveCount': _engine.mission.waveCount,
      'combo': _engine.combo,
      'maxCombo': _engine.maxCombo,
      'hp': _engine.playerHp.round(),
      'maxHp': _engine.playerMaxHp.round(),
      'shield': _engine.playerShield.round(),
      'maxShield': _engine.playerMaxShield.round(),
      'energy': _engine.playerEnergy.round(),
      'maxEnergy': _engine.playerMaxEnergy.round(),
      'starRating': _engine.computeStarRating(),
      'bossActive': _engine.bossActive,
      'bossPhase': _engine.bossPhase,
      'fps': double.parse(_smoothFps.toStringAsFixed(1)),
      'physicsMs': double.parse(_engine.lastPhysicsMs.toStringAsFixed(2)),
    };
  }

  void _emit(String event, Map<String, Object?> payload) {
    final action = '${widget.node['onEvent'] ?? ''}'.trim();
    if (action.isEmpty) return;
    widget.onAction(action, {'event': event, ...payload});
  }

  void _handlePointer(Offset localPos, {required bool offsetUp}) {
    final scale = math.min(
      _lastSize.width / SpaceCombatEngine.worldW,
      _lastSize.height / SpaceCombatEngine.worldH,
    );
    if (scale <= 0) return;
    final viewW = SpaceCombatEngine.worldW * scale;
    final viewH = SpaceCombatEngine.worldH * scale;
    final offX = (_lastSize.width - viewW) * 0.5;
    final offY = (_lastSize.height - viewH) * 0.5;
    final wx = (localPos.dx - offX) / scale;
    // Slight upward finger clearance so your thumb never hides the spacecraft!
    final wy = ((localPos.dy - offY) / scale) - (offsetUp ? 34.0 : 0.0);
    _engine.setTargetPosition(wx, wy);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent ev) {
    final k = ev.logicalKey;
    final isDown = ev is KeyDownEvent || ev is KeyRepeatEvent;
    final isUp = ev is KeyUpEvent;

    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyA) {
      if (isDown) _engine.keyDirX = -1;
      if (isUp && _engine.keyDirX == -1) _engine.keyDirX = 0;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyD) {
      if (isDown) _engine.keyDirX = 1;
      if (isUp && _engine.keyDirX == 1) _engine.keyDirX = 0;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyW) {
      if (isDown) _engine.keyDirY = -1;
      if (isUp && _engine.keyDirY == -1) _engine.keyDirY = 0;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.keyS) {
      if (isDown) _engine.keyDirY = 1;
      if (isUp && _engine.keyDirY == 1) _engine.keyDirY = 0;
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space) {
      _engine.manualFiring = isDown;
      return KeyEventResult.handled;
    }
    if ((k == LogicalKeyboardKey.shiftLeft ||
            k == LogicalKeyboardKey.shiftRight ||
            k == LogicalKeyboardKey.keyE) &&
        isDown) {
      _engine.triggerSpecialAbility();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _audio.dispose();
    _cache.dispose();
    _frameNotifier.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = _asDouble(widget.node['radius']) ?? 12.0;
    final showPerf = widget.node['showPerfOverlay'] == true;

    return Focus(
      focusNode: _focusNode,
      autofocus: false,
      onKeyEvent: _handleKey,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 420.0;
            final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 560.0;
            _lastSize = Size(w, h);
            return MouseRegion(
              onHover: (ev) {
                if (!_engine.paused) _handlePointer(ev.localPosition, offsetUp: false);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  _focusNode.requestFocus();
                  _engine.manualFiring = true;
                  _handlePointer(d.localPosition, offsetUp: true);
                },
                onTapUp: (_) => _engine.manualFiring = false,
                onDoubleTap: () => _engine.triggerSpecialAbility(),
                onPanStart: (d) {
                  _focusNode.requestFocus();
                  _engine.manualFiring = true;
                  _handlePointer(d.localPosition, offsetUp: true);
                },
                onPanUpdate: (d) => _handlePointer(d.localPosition, offsetUp: true),
                onPanEnd: (_) => _engine.manualFiring = false,
                onPanCancel: () => _engine.manualFiring = false,
                child: SizedBox(
                  width: w,
                  height: h,
                  child: CustomPaint(
                    painter: SpaceCombatPainter(
                      engine: _engine,
                      cache: _cache,
                      showPerfOverlay: showPerf,
                      fps: _smoothFps,
                      frameMs: _smoothFrameMs,
                      repaint: _frameNotifier,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static int? _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  static double? _asDouble(Object? v) {
    if (v is double) return v;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}
