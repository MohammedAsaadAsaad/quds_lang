import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'arcade_audio.dart';
import 'arcade_levels.dart';
import 'arcade_physics.dart';
import 'arcade_renderer.dart';
import 'arcade_types.dart';

class _FrameNotifier extends ChangeNotifier {
  void tick() => notifyListeners();
}

/// Reusable, high-performance 60/120 FPS 2D Grid-Arcade SDUI Widget (`ui.gridArcade`).
///
/// Zero per-frame Flutter widget rebuilds: all physics & batched canvas
/// rendering execute directly via a Flutter [Ticker] + [CustomPainter] repaint
/// listener, emitting only lightweight milestone & throttled HUD callbacks back
/// to the host Quds app.
class QudsGridArcadeWidget extends StatefulWidget {
  const QudsGridArcadeWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final Future<void> Function(String action, [Map<String, Object?> payload])
      onAction;

  @override
  State<QudsGridArcadeWidget> createState() => _QudsGridArcadeWidgetState();
}

class _QudsGridArcadeWidgetState extends State<QudsGridArcadeWidget>
    with SingleTickerProviderStateMixin {
  late ArcadePhysicsEngine _engine;
  late ArcadeAudioController _audio;
  final ArcadeBrickLayerCache _brickCache = ArcadeBrickLayerCache();
  final _FrameNotifier _frameNotifier = _FrameNotifier();
  final FocusNode _focusNode = FocusNode();

  Ticker? _ticker;
  Duration _lastTick = Duration.zero;
  double _smoothFps = 60.0;
  double _smoothFrameMs = 16.6;
  double _hudSyncAccum = 0.0;

  String _loadedSessionKey = '';
  int _lastPowerNonce = 0;
  int _lastRestartNonce = 0;
  int _lastStressNonce = 0;
  int _lastBenchNonce = 0;
  bool _reportedEndState = false;
  Size _lastCanvasSize = const Size(420, 720);

  @override
  void initState() {
    super.initState();
    _audio = ArcadeAudioController(
      sfxEnabled: widget.node['sfx'] != false,
      musicEnabled: widget.node['music'] == true,
      hapticsEnabled: widget.node['haptics'] != false,
    );
    _engine = _buildEngineFromNode(widget.node);
    _loadedSessionKey = _sessionKey(widget.node);
    _lastPowerNonce = _asInt(widget.node['powerUpNonce']) ?? 0;
    _lastRestartNonce = _asInt(widget.node['restartNonce']) ?? 0;
    _lastStressNonce = _asInt(widget.node['stressSpawnNonce']) ?? 0;
    _lastBenchNonce = _asInt(widget.node['benchmarkNonce']) ?? 0;
    _audio.syncBgm();

    _ticker = createTicker(_onTick)..start();
  }

  String _sessionKey(Map<Object?, Object?> n) =>
      '${n['mode'] ?? 'campaign'}|${n['levelId'] ?? 1}|${n['seed'] ?? 0}|${n['customLevelJson'] ?? ''}|${n['sessionNonce'] ?? 0}';

  ArcadeLevelData _resolveLevel(Map<Object?, Object?> n) {
    final mode = '${n['mode'] ?? 'campaign'}'.toLowerCase();
    final levelId = (_asInt(n['levelId']) ?? 1).clamp(1, 120);
    final seed = _asInt(n['seed']) ?? 20261229;
    final customJson = '${n['customLevelJson'] ?? ''}'.trim();
    if (mode == 'custom' && customJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(customJson);
        if (decoded is Map) {
          return ArcadeLevelGenerator.validateAndRepairReachability(
                    ArcadeLevelData.fromJson(decoded),
                    repair: false,
                  ).totalRequired >
                  0
              ? ArcadeLevelData.fromJson(decoded)
              : ArcadeLevelGenerator.generateCampaignLevel(1);
        }
      } catch (_) {}
    }
    switch (mode) {
      case 'stress10k':
        return ArcadeLevelGenerator.generateStress10KLevel(seed: seed);
      case 'daily':
        return ArcadeLevelGenerator.generateDailyChallenge(seed);
      case 'endless':
        return ArcadeLevelGenerator.generateEndlessWave(levelId);
      case 'survival':
        return ArcadeLevelGenerator.generateSurvivalLevel(seed);
      default:
        return ArcadeLevelGenerator.generateCampaignLevel(levelId);
    }
  }

  ArcadePhysicsEngine _buildEngineFromNode(Map<Object?, Object?> n) {
    final lv = _resolveLevel(n);
    final eng = ArcadePhysicsEngine(
      level: lv,
      audio: _audio,
      themeId: '${n['theme'] ?? 'dark'}',
      paddleSkin: '${n['paddleSkin'] ?? 'neon'}',
      ballSkin: '${n['ballSkin'] ?? 'plasma'}',
      autoPaddle: n['autoPaddle'] == true,
      ballToBallCollisions: n['ballToBall'] == true,
      screenShakeEnabled: n['screenShake'] != false,
      speedScale: (_asDouble(n['speedScale']) ?? 1.0).clamp(0.55, 1.6),
      survivalMode: '${n['mode'] ?? ''}'.toLowerCase() == 'survival',
      paddleSpeedUpgrade: (_asInt(n['paddleSpeedLvl']) ?? 0).clamp(0, 10),
      paddleWidthUpgrade: (_asInt(n['paddleWidthLvl']) ?? 0).clamp(0, 10),
      extraStartBallsUpgrade: (_asInt(n['startBallsLvl']) ?? 0).clamp(0, 10),
      scoreMultiplierUpgrade: (_asInt(n['scoreMultLvl']) ?? 0).clamp(0, 10),
    );
    eng.paused = n['paused'] == true;
    return eng;
  }

  @override
  void didUpdateWidget(covariant QudsGridArcadeWidget oldWidget) {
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
      _reportedEndState = false;
      _brickCache.invalidate();
      _engine = _buildEngineFromNode(n);
      _frameNotifier.tick();
      return;
    }

    // Live reactive config updates without restarting level!
    final nextTheme = '${n['theme'] ?? 'dark'}';
    if (_engine.themeId != nextTheme) {
      _engine.themeId = nextTheme;
      _brickCache.invalidate();
    }
    _engine.paddleSkin = '${n['paddleSkin'] ?? 'neon'}';
    _engine.ballSkin = '${n['ballSkin'] ?? 'plasma'}';
    _engine.autoPaddle = n['autoPaddle'] == true;
    _engine.ballToBallCollisions = n['ballToBall'] == true;
    _engine.screenShakeEnabled = n['screenShake'] != false;
    _engine.speedScale = (_asDouble(n['speedScale']) ?? 1.0).clamp(0.55, 1.6);
    _engine.paused = n['paused'] == true;

    // Power-up activation command from HUD dock
    final pNonce = _asInt(n['powerUpNonce']) ?? 0;
    if (pNonce != _lastPowerNonce) {
      _lastPowerNonce = pNonce;
      final pId = '${n['powerUpCmd'] ?? ''}'.trim();
      if (pId.isNotEmpty) {
        _engine.activatePowerUp(pId, bypassCooldown: true);
      }
    }

    // Stress-test instant 500-ball swarm command
    final sNonce = _asInt(n['stressSpawnNonce']) ?? 0;
    if (sNonce != _lastStressNonce) {
      _lastStressNonce = sNonce;
      _engine.releaseStuckBalls();
      final target = (_asInt(n['stressBallTarget']) ?? 500).clamp(10, 580);
      final rng = math.Random();
      while (_engine.activeBallCount < target) {
        final a = -math.pi * (0.2 + rng.nextDouble() * 0.6);
        _engine.spawnBall(
          x: 24.0 + rng.nextDouble() * (ArcadePhysicsEngine.worldW - 48.0),
          y: ArcadePhysicsEngine.gridBottom + 18.0 + rng.nextDouble() * 110.0,
          vx: math.cos(a) * _engine.baseBallSpeed,
          vy: math.sin(a) * _engine.baseBallSpeed,
        );
      }
    }

    // Real-device synchronous physics benchmark command
    final bNonce = _asInt(n['benchmarkNonce']) ?? 0;
    if (bNonce != _lastBenchNonce) {
      _lastBenchNonce = bNonce;
      final res = ArcadePhysicsEngine.runStressBenchmark(targetBalls: 500, frames: 120);
      _emitEvent('benchmark_done', res);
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

    // Check Win / Game Over milestone once
    if (!_reportedEndState) {
      if (_engine.levelCompleted) {
        _reportedEndState = true;
        _emitEvent('level_complete', _buildTelemetryPayload());
      } else if (_engine.gameOver) {
        _reportedEndState = true;
        _emitEvent('game_over', _buildTelemetryPayload());
      }
    }

    // Throttled HUD sync every 450ms (keeps Quds isolate completely idle at 60/120fps!)
    _hudSyncAccum += dtSec;
    if (_hudSyncAccum >= 0.45 && !_engine.paused && !_reportedEndState) {
      _hudSyncAccum = 0.0;
      _emitEvent('hud_sync', _buildTelemetryPayload());
    }
  }

  Map<String, Object?> _buildTelemetryPayload() {
    return {
      'score': _engine.score,
      'starsEarned': _engine.starsEarned,
      'starRating': _engine.computeStarRating(),
      'combo': _engine.combo,
      'maxCombo': _engine.maxCombo,
      'bricksDestroyed': _engine.bricksDestroyed,
      'bricksRemaining': _engine.requiredBricksRemaining,
      'initialBricks': _engine.initialRequiredBricks,
      'activeBalls': _engine.activeBallCount,
      'peakBalls': _engine.peakBallCount,
      'elapsedSec': _engine.elapsedSec.round(),
      'fps': double.parse(_smoothFps.toStringAsFixed(1)),
      'physicsMs': double.parse(_engine.lastPhysicsMs.toStringAsFixed(2)),
      'activePowers': _engine.activePowerTimers.keys.join(','),
    };
  }

  void _emitEvent(String kind, Map<String, Object?> data) {
    final actionName = '${widget.node['onEvent'] ?? ''}'.trim();
    if (actionName.isEmpty) return;
    widget.onAction(actionName, {'event': kind, ...data});
  }

  void _handlePointer(Offset localPos) {
    if (_engine.paused || _lastCanvasSize.width <= 0) return;
    final scale = math.min(
      _lastCanvasSize.width / ArcadePhysicsEngine.worldW,
      _lastCanvasSize.height / ArcadePhysicsEngine.worldH,
    );
    final viewW = ArcadePhysicsEngine.worldW * scale;
    final offX = (_lastCanvasSize.width - viewW) * 0.5;
    final normX = ((localPos.dx - offX) / viewW).clamp(0.0, 1.0);
    _engine.setPaddleTargetNormalized(normX);
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _brickCache.dispose();
    _audio.dispose();
    _frameNotifier.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showPerf = widget.node['showPerfOverlay'] == true;
    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (ev) {
        final key = ev.logicalKey;
        if (ev is KeyDownEvent) {
          if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) {
            _engine.keyMoveDir = -1;
          } else if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyD) {
            _engine.keyMoveDir = 1;
          } else if (key == LogicalKeyboardKey.space) {
            _engine.releaseStuckBalls();
          } else if (key == LogicalKeyboardKey.keyP || key == LogicalKeyboardKey.escape) {
            _emitEvent('pause_toggle', _buildTelemetryPayload());
          }
        } else if (ev is KeyUpEvent) {
          if ((key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) &&
              _engine.keyMoveDir == -1) {
            _engine.keyMoveDir = 0;
          } else if ((key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyD) &&
              _engine.keyMoveDir == 1) {
            _engine.keyMoveDir = 0;
          }
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 420.0;
          final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 560.0;
          _lastCanvasSize = Size(w, h);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              _focusNode.requestFocus();
              _handlePointer(e.localPosition);
              _engine.releaseStuckBalls();
            },
            onPointerMove: (e) => _handlePointer(e.localPosition),
            onPointerHover: (e) {
              if (widget.node['mouseFollow'] != false) {
                _handlePointer(e.localPosition);
              }
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                (_asDouble(widget.node['radius']) ?? 14.0),
              ),
              child: CustomPaint(
                size: Size(w, h),
                painter: ArcadeArenaPainter(
                  engine: _engine,
                  brickCache: _brickCache,
                  showPerfOverlay: showPerf,
                  fps: _smoothFps,
                  frameMs: _smoothFrameMs,
                  repaint: _frameNotifier,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

int? _asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
double? _asDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
