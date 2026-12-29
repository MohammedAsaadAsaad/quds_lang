import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:quds/interpreter.dart'
    show
        QudsModel3DData,
        computeSmoothVertexNormals,
        parseGlbBase64Model3D,
        parseGlbModel3D,
        parseMtlColors,
        parseObjModel3D;

import 'sdui_renderer.dart';

/// Parses a hex or named color string into a Flutter [Color].
Color? _parseHexColor(Object? raw) {
  if (raw == null) return null;
  if (raw is int) return Color(raw);
  final s = '$raw'.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('#')) {
    final hex = s.substring(1);
    if (hex.length == 6) {
      final v = int.tryParse('FF$hex', radix: 16);
      if (v != null) return Color(v);
    } else if (hex.length == 8) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) return Color(v);
    }
  }
  return switch (s.toLowerCase()) {
    'blue' => const Color(0xFF2563EB),
    'red' => const Color(0xFFDC2626),
    'green' => const Color(0xFF16A34A),
    'teal' => const Color(0xFF0D9488),
    'amber' || 'orange' => const Color(0xFFD97706),
    'purple' || 'violet' => const Color(0xFF7C3AED),
    'pink' => const Color(0xFFDB2777),
    'slate' || 'grey' || 'gray' => const Color(0xFF64748B),
    'white' => Colors.white,
    'black' => Colors.black,
    'transparent' => Colors.transparent,
    _ => null,
  };
}

double? _toDouble(Object? raw) {
  if (raw is num) {
    final d = raw.toDouble();
    return d.isFinite ? d : null;
  }
  if (raw is String) {
    final d = double.tryParse(raw.trim());
    return (d != null && d.isFinite) ? d : null;
  }
  return null;
}

String _formatTick(double v) {
  if (v.abs() < 1e-10) return '0';
  final av = v.abs();
  if (av >= 10000 || av < 0.001) {
    return v.toStringAsExponential(1);
  }
  if ((v - v.roundToDouble()).abs() < 1e-6) {
    return v.round().toString();
  }
  final s = v.toStringAsFixed(av < 1 ? 2 : 1);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

double _niceStep(double span, int targetTicks) {
  if (!span.isFinite || span <= 0) return 1.0;
  final raw = span / math.max(1, targetTicks);
  final exp = (math.log(raw) / math.ln10).floor();
  final mag = math.pow(10.0, exp).toDouble();
  final norm = raw / mag;
  final nice = norm < 1.5
      ? 1.0
      : norm < 3.0
          ? 2.0
          : norm < 7.0
              ? 5.0
              : 10.0;
  return nice * mag;
}

// ============================================================================
// 1. General-Purpose Interactive 2D World-Coordinate Vector Canvas (`ui.canvas`)
// ============================================================================

/// Generic 2D vector canvas widget supporting world-coordinate geometric
/// primitives (`polyline`, `line`, `polygon`, `rect`, `circle`, `text`),
/// adaptive grid & axes, smooth 60fps drag-pan, pinch & scroll-wheel zoom,
/// crosshair inspection, and debounced viewport callbacks.
class QudsInteractiveCanvasWidget extends StatefulWidget {
  const QudsInteractiveCanvasWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final QudsSduiActionDispatcher onAction;

  @override
  State<QudsInteractiveCanvasWidget> createState() =>
      _QudsInteractiveCanvasWidgetState();
}

class _QudsInteractiveCanvasWidgetState
    extends State<QudsInteractiveCanvasWidget>
    with SingleTickerProviderStateMixin {
  late double _xMin;
  late double _xMax;
  late double _yMin;
  late double _yMax;
  late double _initialXMin;
  late double _initialXMax;
  late double _initialYMin;
  late double _initialYMax;

  bool _traceMode = false;
  Offset? _tracePixel;

  double _gestureStartXMin = -10;
  double _gestureStartXMax = 10;
  double _gestureStartYMin = -6;
  double _gestureStartYMax = 6;
  Offset _gestureStartFocal = Offset.zero;

  Timer? _viewportDebounce;
  Size _lastSize = const Size(360, 320);

  late final ValueNotifier<double> _animTimeNotifier;
  Ticker? _animTicker;
  Duration _lastTickElapsed = Duration.zero;

  bool _hasAnimatedShapes(Map<Object?, Object?> node) {
    if (node['animate'] == true) return true;
    final raw = node['shapes'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final k = '${item['kind'] ?? item['type'] ?? ''}';
          if (k == 'flow' && item['active'] != false) return true;
        }
      }
    }
    return false;
  }

  void _syncAnimTicker() {
    final shouldRun =
        _hasAnimatedShapes(widget.node) && widget.node['playing'] != false;
    if (shouldRun) {
      _animTicker ??= createTicker((elapsed) {
        final dt = _lastTickElapsed == Duration.zero
            ? 0.016
            : (elapsed - _lastTickElapsed).inMicroseconds / 1e6;
        _lastTickElapsed = elapsed;
        final clampedDt = dt.clamp(0.0, 0.1);
        final scale = (_toDouble(widget.node['timeScale']) ?? 1.0).clamp(
          0.0,
          8.0,
        );
        _animTimeNotifier.value += clampedDt * scale;
      });
      if (!_animTicker!.isActive) {
        _lastTickElapsed = Duration.zero;
        _animTicker!.start();
      }
    } else {
      if (_animTicker != null && _animTicker!.isActive) {
        _animTicker!.stop();
      }
      _lastTickElapsed = Duration.zero;
    }
  }

  int _lastDragMs = 0;

  @override
  void initState() {
    super.initState();
    _animTimeNotifier = ValueNotifier<double>(0.0);
    _syncBoundsFromNode(force: true);
    _syncAnimTicker();
  }

  @override
  void didUpdateWidget(covariant QudsInteractiveCanvasWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nxMin = _toDouble(widget.node['xMin']) ?? -10.0;
    final nxMax = _toDouble(widget.node['xMax']) ?? 10.0;
    final nyMin = _toDouble(widget.node['yMin']) ?? -6.0;
    final nyMax = _toDouble(widget.node['yMax']) ?? 6.0;
    final oxMin = _toDouble(oldWidget.node['xMin']) ?? -10.0;
    final oxMax = _toDouble(oldWidget.node['xMax']) ?? 10.0;
    final oyMin = _toDouble(oldWidget.node['yMin']) ?? -6.0;
    final oyMax = _toDouble(oldWidget.node['yMax']) ?? 6.0;
    // Update local viewport when the host app explicitly changes bounds.
    if ((nxMin - oxMin).abs() > 1e-6 ||
        (nxMax - oxMax).abs() > 1e-6 ||
        (nyMin - oyMin).abs() > 1e-6 ||
        (nyMax - oyMax).abs() > 1e-6) {
      if ((nxMin - _xMin).abs() > 1e-3 ||
          (nxMax - _xMax).abs() > 1e-3 ||
          (nyMin - _yMin).abs() > 1e-3 ||
          (nyMax - _yMax).abs() > 1e-3) {
        _syncBoundsFromNode(force: true);
      }
    }
    _syncAnimTicker();
  }

  void _syncBoundsFromNode({bool force = false}) {
    final xMin = _toDouble(widget.node['xMin']) ?? -10.0;
    final xMax = _toDouble(widget.node['xMax']) ?? 10.0;
    final yMin = _toDouble(widget.node['yMin']) ?? -6.0;
    final yMax = _toDouble(widget.node['yMax']) ?? 6.0;
    if (force) {
      _xMin = xMin < xMax ? xMin : -10.0;
      _xMax = xMax > xMin ? xMax : 10.0;
      _yMin = yMin < yMax ? yMin : -6.0;
      _yMax = yMax > yMin ? yMax : 6.0;
      _initialXMin = _xMin;
      _initialXMax = _xMax;
      _initialYMin = _yMin;
      _initialYMax = _yMax;
    }
  }

  @override
  void dispose() {
    _viewportDebounce?.cancel();
    _animTicker?.dispose();
    _animTimeNotifier.dispose();
    super.dispose();
  }

  void _scheduleViewportCallback({bool immediate = false}) {
    final action = widget.node['onViewportChange'] as String?;
    if (action == null || action.isEmpty) return;
    _viewportDebounce?.cancel();
    void fire() {
      if (!mounted) return;
      final base = widget.node['payload'] is Map
          ? <String, Object?>{
              for (final e in (widget.node['payload'] as Map).entries)
                '${e.key}': e.value,
            }
          : <String, Object?>{};
      widget.onAction(action, {
        ...base,
        'xMin': _xMin,
        'xMax': _xMax,
        'yMin': _yMin,
        'yMax': _yMax,
      });
    }

    if (immediate) {
      fire();
    } else {
      _viewportDebounce = Timer(const Duration(milliseconds: 280), fire);
    }
  }

  void _zoomAt(double factor, Offset focalPixel) {
    final w = math.max(1.0, _lastSize.width);
    final h = math.max(1.0, _lastSize.height);
    final fx = (focalPixel.dx / w).clamp(0.0, 1.0);
    final fy = (focalPixel.dy / h).clamp(0.0, 1.0);

    final wx = _xMin + fx * (_xMax - _xMin);
    final wy = _yMax - fy * (_yMax - _yMin);

    final newW = ((_xMax - _xMin) * factor).clamp(1e-4, 1e6);
    final newH = ((_yMax - _yMin) * factor).clamp(1e-4, 1e6);

    setState(() {
      _xMin = wx - fx * newW;
      _xMax = _xMin + newW;
      _yMax = wy + fy * newH;
      _yMin = _yMax - newH;
    });
    _scheduleViewportCallback();
  }

  void _resetViewport() {
    setState(() {
      _xMin = _initialXMin;
      _xMax = _initialXMax;
      _yMin = _initialYMin;
      _yMax = _initialYMax;
      _tracePixel = null;
    });
    _scheduleViewportCallback(immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final height =
        (_toDouble(widget.node['height']) ?? 340.0).clamp(160.0, 900.0);
    final interactive = widget.node['interactive'] != false;
    final showControls = widget.node['showControls'] != false;
    final showBounds = widget.node['showBounds'] is bool
        ? widget.node['showBounds'] == true
        : showControls;
    final lockAspect =
        widget.node['lockAspect'] == true || widget.node['square'] == true;
    final allowTrace = widget.node['allowTrace'] != false;
    final showGrid = widget.node['showGrid'] != false;
    final showAxes = widget.node['showAxes'] != false;

    final bgColor = _parseHexColor(widget.node['bg']) ??
        (isDark ? const Color(0xFF0E1525) : const Color(0xFFFFFFFF));
    final gridColor = _parseHexColor(widget.node['gridColor']);
    final borderColor =
        isDark ? const Color(0xFF233044) : const Color(0xFFDCE4F0);

    final rawShapes = widget.node['shapes'] is List
        ? widget.node['shapes'] as List
        : const <Object?>[];
    final rawLegend = widget.node['legend'] is List
        ? widget.node['legend'] as List
        : const <Object?>[];

    final spanX = (_xMax - _xMin).abs();
    final spanY = (_yMax - _yMin).abs();
    final lockedRatio =
        (spanX > 1e-6 && spanY > 1e-6) ? (spanX / spanY).clamp(0.25, 4.0) : 1.0;

    Widget buildInnerViewport() => LayoutBuilder(
          builder: (ctx, constraints) {
            _lastSize = Size(
              math.max(1.0, constraints.maxWidth),
              math.max(1.0, constraints.maxHeight),
            );
            Widget canvasLayer = CustomPaint(
              size: _lastSize,
              painter: _Quds2DCanvasPainter(
                xMin: _xMin,
                xMax: _xMax,
                yMin: _yMin,
                yMax: _yMax,
                shapes: rawShapes,
                showGrid: showGrid,
                showAxes: showAxes,
                isDark: isDark,
                gridColor: gridColor,
                tracePixel: _traceMode ? _tracePixel : null,
                animTime: _animTimeNotifier,
              ),
            );

            if (interactive) {
              canvasLayer = Listener(
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    final factor = event.scrollDelta.dy > 0 ? 1.15 : 0.87;
                    _zoomAt(factor, event.localPosition);
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    if (_traceMode) {
                      setState(() => _tracePixel = details.localPosition);
                    }
                    final onTap = widget.node['onTap'] as String?;
                    if (onTap != null && onTap.isNotEmpty) {
                      final wx = _xMin +
                          (details.localPosition.dx / _lastSize.width) *
                              (_xMax - _xMin);
                      final wy = _yMax -
                          (details.localPosition.dy / _lastSize.height) *
                              (_yMax - _yMin);
                      widget.onAction(onTap, {'x': wx, 'y': wy});
                    }
                  },
                  onDoubleTapDown: (details) {
                    _zoomAt(0.62, details.localPosition);
                  },
                  onScaleStart: (details) {
                    if (_traceMode && details.pointerCount == 1) {
                      setState(() => _tracePixel = details.localFocalPoint);
                      return;
                    }
                    _gestureStartXMin = _xMin;
                    _gestureStartXMax = _xMax;
                    _gestureStartYMin = _yMin;
                    _gestureStartYMax = _yMax;
                    _gestureStartFocal = details.localFocalPoint;
                  },
                  onScaleUpdate: (details) {
                    if (_traceMode && details.pointerCount == 1) {
                      setState(() => _tracePixel = details.localFocalPoint);
                      return;
                    }
                    final w = math.max(1.0, _lastSize.width);
                    final h = math.max(1.0, _lastSize.height);
                    final startSpanX = _gestureStartXMax - _gestureStartXMin;
                    final startSpanY = _gestureStartYMax - _gestureStartYMin;
                    final invScale = (1.0 / details.scale).clamp(0.15, 6.0);
                    final newSpanX = (startSpanX * invScale).clamp(1e-4, 1e6);
                    final newSpanY = (startSpanY * invScale).clamp(1e-4, 1e6);

                    final startFx = (_gestureStartFocal.dx / w).clamp(0.0, 1.0);
                    final startFy = (_gestureStartFocal.dy / h).clamp(0.0, 1.0);
                    final anchorWx = _gestureStartXMin + startFx * startSpanX;
                    final anchorWy = _gestureStartYMax - startFy * startSpanY;

                    final curFx =
                        (details.localFocalPoint.dx / w).clamp(-1.0, 2.0);
                    final curFy =
                        (details.localFocalPoint.dy / h).clamp(-1.0, 2.0);

                    setState(() {
                      _xMin = anchorWx - curFx * newSpanX;
                      _xMax = _xMin + newSpanX;
                      _yMax = anchorWy + curFy * newSpanY;
                      _yMin = _yMax - newSpanY;
                    });
                  },
                  onScaleEnd: (_) {
                    if (!_traceMode) {
                      _scheduleViewportCallback();
                    }
                  },
                  child: canvasLayer,
                ),
              );
            } else {
              final onTap = widget.node['onTap'] as String?;
              final onDrag = widget.node['onDrag'] as String?;
              if ((onTap != null && onTap.isNotEmpty) ||
                  (onDrag != null && onDrag.isNotEmpty)) {
                void emitWorld(String action, Offset pos, String phase) {
                  final w = math.max(1.0, _lastSize.width);
                  final h = math.max(1.0, _lastSize.height);
                  final wx = _xMin + (pos.dx / w).clamp(0.0, 1.0) * (_xMax - _xMin);
                  final wy = _yMax - (pos.dy / h).clamp(0.0, 1.0) * (_yMax - _yMin);
                  widget.onAction(action, {'x': wx, 'y': wy, 'phase': phase});
                }

                canvasLayer = GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (onTap != null && onTap.isNotEmpty)
                      ? (d) => emitWorld(onTap, d.localPosition, 'tap')
                      : null,
                  onPanDown: (onDrag != null && onDrag.isNotEmpty)
                      ? (d) {
                          _lastDragMs = DateTime.now().millisecondsSinceEpoch;
                          emitWorld(onDrag, d.localPosition, 'down');
                        }
                      : null,
                  onPanUpdate: (onDrag != null && onDrag.isNotEmpty)
                      ? (d) {
                          final now = DateTime.now().millisecondsSinceEpoch;
                          if (now - _lastDragMs >= 16) {
                            _lastDragMs = now;
                            emitWorld(onDrag, d.localPosition, 'move');
                          }
                        }
                      : null,
                  onPanEnd: (onDrag != null && onDrag.isNotEmpty)
                      ? (_) => widget.onAction(onDrag, {'phase': 'up'})
                      : null,
                  onPanCancel: (onDrag != null && onDrag.isNotEmpty)
                      ? () => widget.onAction(onDrag, {'phase': 'up'})
                      : null,
                  child: canvasLayer,
                );
              }
            }

            return Stack(
              children: [
                Positioned.fill(child: canvasLayer),
                if (rawLegend.isNotEmpty)
                  Positioned(
                    top: 10,
                    left: 10,
                    right: showControls ? 160 : 10,
                    child: IgnorePointer(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final item in rawLegend)
                            if (item is Map)
                              _LegendPill(
                                label: '${item['label'] ?? ''}',
                                color: _parseHexColor(item['color']) ??
                                    const Color(0xFF2563EB),
                                isDark: isDark,
                              ),
                        ],
                      ),
                    ),
                  ),
                if (showControls && interactive)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: _FloatingToolbar(
                      isDark: isDark,
                      children: [
                        _MiniToolBtn(
                          icon: Icons.add_rounded,
                          tooltip: 'Zoom in',
                          isDark: isDark,
                          onTap: () => _zoomAt(
                            0.72,
                            Offset(_lastSize.width / 2, _lastSize.height / 2),
                          ),
                        ),
                        _MiniToolBtn(
                          icon: Icons.remove_rounded,
                          tooltip: 'Zoom out',
                          isDark: isDark,
                          onTap: () => _zoomAt(
                            1.38,
                            Offset(_lastSize.width / 2, _lastSize.height / 2),
                          ),
                        ),
                        if (allowTrace)
                          _MiniToolBtn(
                            icon: Icons.gps_fixed_rounded,
                            tooltip: 'Trace',
                            isDark: isDark,
                            active: _traceMode,
                            onTap: () => setState(() {
                              _traceMode = !_traceMode;
                              if (!_traceMode) _tracePixel = null;
                            }),
                          ),
                        _MiniToolBtn(
                          icon: Icons.center_focus_strong_rounded,
                          tooltip: 'Reset view',
                          isDark: isDark,
                          onTap: _resetViewport,
                        ),
                      ],
                    ),
                  ),
                if (showBounds)
                  Positioned(
                    bottom: 8,
                    left: 10,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.black : Colors.white)
                              .withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'X:[${_formatTick(_xMin)}, ${_formatTick(_xMax)}]  Y:[${_formatTick(_yMin)}, ${_formatTick(_yMax)}]',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );

    final showFrame =
        widget.node['border'] != false && !lockAspect && bgColor.a > 0.01;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: showFrame ? Border.all(color: borderColor, width: 1.2) : null,
        boxShadow: showFrame
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: lockAspect
            ? Center(
                child: AspectRatio(
                  aspectRatio: lockedRatio,
                  child: buildInnerViewport(),
                ),
              )
            : buildInnerViewport(),
      ),
    );
  }
}

class _Quds2DCanvasPainter extends CustomPainter {
  _Quds2DCanvasPainter({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.shapes,
    required this.showGrid,
    required this.showAxes,
    required this.isDark,
    this.gridColor,
    required this.tracePixel,
    required this.animTime,
  }) : super(repaint: animTime);

  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;
  final List<Object?> shapes;
  final bool showGrid;
  final bool showAxes;
  final bool isDark;
  final Color? gridColor;
  final Offset? tracePixel;
  final ValueListenable<double> animTime;

  double _toPxX(double wx, Size size) =>
      ((wx - xMin) / (xMax - xMin)) * size.width;
  double _toPxY(double wy, Size size) =>
      ((yMax - wy) / (yMax - yMin)) * size.height;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;
    final spanX = xMax - xMin;
    final spanY = yMax - yMin;
    if (spanX <= 0 || spanY <= 0) return;

    final stepX = _niceStep(spanX, (size.width / 72).round().clamp(4, 12));
    final stepY = _niceStep(spanY, (size.height / 58).round().clamp(4, 10));

    if (showGrid) {
      final baseMajor = gridColor ??
          (isDark ? const Color(0xFF24344D) : const Color(0xFFE2E8F0));
      final baseMinor = gridColor != null
          ? gridColor!.withValues(alpha: 0.45)
          : (isDark ? const Color(0xFF1A2538) : const Color(0xFFF1F5F9));
      final minorPaint = Paint()
        ..color = baseMinor
        ..strokeWidth = 0.8;
      final majorPaint = Paint()
        ..color = baseMajor
        ..strokeWidth = 1.1;

      final minorX = stepX / 2.0;
      var x = (xMin / minorX).floor() * minorX;
      while (x <= xMax + minorX) {
        final px = _toPxX(x, size);
        final isMajor = ((x / stepX) - (x / stepX).round()).abs() < 1e-4;
        canvas.drawLine(
          Offset(px, 0),
          Offset(px, size.height),
          isMajor ? majorPaint : minorPaint,
        );
        x += minorX;
      }

      final minorY = stepY / 2.0;
      var y = (yMin / minorY).floor() * minorY;
      while (y <= yMax + minorY) {
        final py = _toPxY(y, size);
        final isMajor = ((y / stepY) - (y / stepY).round()).abs() < 1e-4;
        canvas.drawLine(
          Offset(0, py),
          Offset(size.width, py),
          isMajor ? majorPaint : minorPaint,
        );
        y += minorY;
      }
    }

    if (showAxes) {
      final axisPaint = Paint()
        ..color = isDark ? const Color(0xFF64748B) : const Color(0xFF475569)
        ..strokeWidth = 1.6;
      final zeroX = _toPxX(0, size);
      final zeroY = _toPxY(0, size);

      if (zeroY >= 0 && zeroY <= size.height) {
        canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), axisPaint);
      }
      if (zeroX >= 0 && zeroX <= size.width) {
        canvas.drawLine(
            Offset(zeroX, 0), Offset(zeroX, size.height), axisPaint);
      }

      final labelStyle = TextStyle(
        fontFamily: 'Cairo',
        fontFamilyFallback: const ['JetBrainsMono'],
        fontSize: 10,
        fontWeight: FontWeight.w500,
        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      );
      final tickAxisY = zeroY.clamp(14.0, size.height - 20.0);
      final tickAxisX = zeroX.clamp(8.0, size.width - 42.0);

      var tx = (xMin / stepX).ceil() * stepX;
      while (tx <= xMax) {
        if (tx.abs() > stepX * 1e-4) {
          final px = _toPxX(tx, size);
          if (px > 18 && px < size.width - 18) {
            final tp = TextPainter(
              text: TextSpan(text: _formatTick(tx), style: labelStyle),
              textDirection: TextDirection.ltr,
            )..layout();
            tp.paint(canvas, Offset(px - tp.width / 2, tickAxisY + 3));
          }
        }
        tx += stepX;
      }

      var ty = (yMin / stepY).ceil() * stepY;
      while (ty <= yMax) {
        if (ty.abs() > stepY * 1e-4) {
          final py = _toPxY(ty, size);
          if (py > 12 && py < size.height - 16) {
            final tp = TextPainter(
              text: TextSpan(text: _formatTick(ty), style: labelStyle),
              textDirection: TextDirection.ltr,
            )..layout();
            tp.paint(canvas, Offset(tickAxisX + 4, py - tp.height / 2));
          }
        }
        ty += stepY;
      }
    }

    // Draw generic 2D geometric shapes
    final traceHits = <(String, Color, double, double, Offset)>[];
    final traceWorldX = tracePixel != null
        ? xMin + (tracePixel!.dx / size.width) * spanX
        : null;

    for (final raw in shapes) {
      if (raw is! Map) continue;
      final kind = '${raw['kind'] ?? raw['type'] ?? 'polyline'}';
      final color = _parseHexColor(raw['color']) ?? const Color(0xFF2563EB);
      final fill = _parseHexColor(raw['fill']);
      final rawStrokeWidth = _toDouble(raw['strokeWidth']);
      final strokeWidth = (rawStrokeWidth ?? 2.2).clamp(0.0, 16.0);
      final drawStroke = rawStrokeWidth == null || rawStrokeWidth > 0.01;

      switch (kind) {
        case 'polyline':
          final pts = raw['points'];
          if (pts is! List || pts.isEmpty) break;
          final smooth = raw['smooth'] != false;
          final glow = raw['glow'] == true;
          final paint = Paint()
            ..color = color
            ..strokeWidth = strokeWidth
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true;

          final segments = <List<Offset>>[];
          var currentSeg = <Offset>[];
          double? prevY;
          Offset? bestTracePx;
          double? bestTraceWy;
          double bestDx = double.infinity;

          for (final p in pts) {
            if (p is! List || p.length < 2) {
              if (currentSeg.isNotEmpty) {
                segments.add(currentSeg);
                currentSeg = <Offset>[];
              }
              prevY = null;
              continue;
            }
            final wx = _toDouble(p[0]);
            final wy = _toDouble(p[1]);
            if (wx == null || wy == null) {
              if (currentSeg.isNotEmpty) {
                segments.add(currentSeg);
                currentSeg = <Offset>[];
              }
              prevY = null;
              continue;
            }
            // Break stroke across huge vertical asymptote jumps.
            if (prevY != null && (wy - prevY).abs() > spanY * 1.8) {
              if (currentSeg.isNotEmpty) {
                segments.add(currentSeg);
                currentSeg = <Offset>[];
              }
            }
            final px = _toPxX(wx, size);
            final py = _toPxY(wy, size);
            currentSeg.add(Offset(px, py));
            prevY = wy;

            if (traceWorldX != null) {
              final dx = (wx - traceWorldX).abs();
              if (dx < bestDx) {
                bestDx = dx;
                bestTracePx = Offset(px, py);
                bestTraceWy = wy;
              }
            }
          }
          if (currentSeg.isNotEmpty) {
            segments.add(currentSeg);
          }

          for (final seg in segments) {
            if (seg.length < 2) continue;
            final path = _buildSmooth2DPath(seg, smooth: smooth);
            if (fill != null) {
              final baselineY = _toPxY(0.0, size).clamp(0.0, size.height);
              final fillPath = Path.from(path)
                ..lineTo(seg.last.dx, baselineY)
                ..lineTo(seg.first.dx, baselineY)
                ..close();
              canvas.drawPath(
                fillPath,
                Paint()
                  ..isAntiAlias = true
                  ..shader = ui.Gradient.linear(
                    Offset(0, 0),
                    Offset(0, size.height),
                    [
                      fill.withValues(alpha: 0.28),
                      fill.withValues(alpha: 0.03),
                    ],
                  ),
              );
            }
            if (glow) {
              canvas.drawPath(
                path,
                Paint()
                  ..color = color.withValues(alpha: 0.22)
                  ..strokeWidth = strokeWidth * 2.5
                  ..style = PaintingStyle.stroke
                  ..strokeCap = StrokeCap.round
                  ..strokeJoin = StrokeJoin.round
                  ..isAntiAlias = true,
              );
            }
            canvas.drawPath(path, paint);
          }
          if (bestTracePx != null &&
              bestTraceWy != null &&
              bestTracePx.dy >= -20 &&
              bestTracePx.dy <= size.height + 20) {
            final lbl = '${raw['label'] ?? ''}';
            traceHits.add((
              lbl.isEmpty ? 'y' : lbl,
              color,
              traceWorldX!,
              bestTraceWy,
              bestTracePx,
            ));
          }

        case 'line':
          final x1 = _toDouble(raw['x1']);
          final y1 = _toDouble(raw['y1']);
          final x2 = _toDouble(raw['x2']);
          final y2 = _toDouble(raw['y2']);
          if (x1 != null && y1 != null && x2 != null && y2 != null) {
            final a = Offset(_toPxX(x1, size), _toPxY(y1, size));
            final b = Offset(_toPxX(x2, size), _toPxY(y2, size));
            if (raw['glow'] == true) {
              canvas.drawLine(
                a,
                b,
                Paint()
                  ..color = color.withValues(alpha: 0.28)
                  ..strokeWidth = strokeWidth * 2.8
                  ..strokeCap = StrokeCap.round
                  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0)
                  ..isAntiAlias = true,
              );
            }
            final lp = Paint()
              ..color = color
              ..strokeWidth = strokeWidth
              ..strokeCap = StrokeCap.round
              ..isAntiAlias = true;
            if (raw['dashed'] == true) {
              final total = (b - a).distance;
              if (total > 1e-3) {
                final dir = (b - a) / total;
                var d = 0.0;
                while (d < total) {
                  final end = math.min(d + 7.0, total);
                  canvas.drawLine(a + dir * d, a + dir * end, lp);
                  d += 12.0;
                }
              }
            } else {
              canvas.drawLine(a, b, lp);
            }
          }

        case 'arrow':
          final x1 = _toDouble(raw['x1']);
          final y1 = _toDouble(raw['y1']);
          final x2 = _toDouble(raw['x2']);
          final y2 = _toDouble(raw['y2']);
          if (x1 != null && y1 != null && x2 != null && y2 != null) {
            final a = Offset(_toPxX(x1, size), _toPxY(y1, size));
            final b = Offset(_toPxX(x2, size), _toPxY(y2, size));
            final delta = b - a;
            final dist = delta.distance;
            if (dist > 1.0) {
              final headSize = (_toDouble(raw['headSize']) ?? 8.0)
                  .clamp(4.0, math.min(20.0, dist * 0.6))
                  .toDouble();
              final dir = delta / dist;
              final perp = Offset(-dir.dy, dir.dx);
              final shaftEnd = b - dir * (headSize * 0.7);
              if (raw['glow'] == true) {
                canvas.drawLine(
                  a,
                  shaftEnd,
                  Paint()
                    ..color = color.withValues(alpha: 0.30)
                    ..strokeWidth = strokeWidth * 2.6
                    ..strokeCap = StrokeCap.round
                    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0)
                    ..isAntiAlias = true,
                );
              }
              canvas.drawLine(
                a,
                shaftEnd,
                Paint()
                  ..color = color
                  ..strokeWidth = strokeWidth
                  ..strokeCap = StrokeCap.round
                  ..isAntiAlias = true,
              );
              final headPath = Path()
                ..moveTo(b.dx, b.dy)
                ..lineTo(
                  (b - dir * headSize + perp * (headSize * 0.48)).dx,
                  (b - dir * headSize + perp * (headSize * 0.48)).dy,
                )
                ..lineTo(
                  (b - dir * headSize - perp * (headSize * 0.48)).dx,
                  (b - dir * headSize - perp * (headSize * 0.48)).dy,
                )
                ..close();
              canvas.drawPath(
                headPath,
                Paint()
                  ..color = color
                  ..style = PaintingStyle.fill
                  ..isAntiAlias = true,
              );
            }
          }

        case 'flow':
          _paintFlowShape(canvas, size, raw, color);

        case 'badge':
          final bx = _toDouble(raw['x']);
          final by = _toDouble(raw['y']);
          final bTxt = '${raw['text'] ?? ''}';
          if (bx != null && by != null && bTxt.isNotEmpty) {
            _paintBadgePill(
              canvas,
              Offset(_toPxX(bx, size), _toPxY(by, size)),
              bTxt,
              textColor: color,
              bgColor: _parseHexColor(raw['bg']) ?? const Color(0xFF0F172A),
              borderColor: _parseHexColor(raw['borderColor']) ??
                  color.withValues(alpha: 0.72),
              fontSize: _toDouble(raw['size']) ?? 11.0,
              radius: _toDouble(raw['radius']) ?? 6.0,
              px: _toDouble(raw['px']) ?? 7.0,
              py: _toDouble(raw['py']) ?? 3.0,
              bold: raw['bold'] != false,
              align: '${raw['align'] ?? 'center'}',
            );
          }

        case 'polygon':
          final pts = raw['points'];
          if (pts is! List || pts.length < 2) break;
          final path = Path();
          var first = true;
          for (final p in pts) {
            if (p is! List || p.length < 2) continue;
            final wx = _toDouble(p[0]);
            final wy = _toDouble(p[1]);
            if (wx == null || wy == null) continue;
            final px = _toPxX(wx, size);
            final py = _toPxY(wy, size);
            if (first) {
              path.moveTo(px, py);
              first = false;
            } else {
              path.lineTo(px, py);
            }
          }
          path.close();
          if (fill != null) {
            canvas.drawPath(
              path,
              Paint()
                ..color = fill
                ..style = PaintingStyle.fill
                ..isAntiAlias = true,
            );
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..strokeWidth = strokeWidth
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..isAntiAlias = true,
          );

        case 'rect':
          final rx = _toDouble(raw['x']);
          final ry = _toDouble(raw['y']);
          final rw = _toDouble(raw['width']);
          final rh = _toDouble(raw['height']);
          if (rx != null && ry != null && rw != null && rh != null) {
            final r = Rect.fromPoints(
              Offset(_toPxX(rx, size), _toPxY(ry, size)),
              Offset(_toPxX(rx + rw, size), _toPxY(ry + rh, size)),
            );
            final corner = (_toDouble(raw['radius']) ?? 0.0).clamp(0.0, 48.0);
            final strokeP = Paint()
              ..color = color
              ..strokeWidth = strokeWidth
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..isAntiAlias = true;
            if (corner > 0.1) {
              final rr = RRect.fromRectAndRadius(r, Radius.circular(corner));
              if (fill != null) {
                canvas.drawRRect(
                  rr,
                  Paint()
                    ..color = fill
                    ..isAntiAlias = true,
                );
              }
              if (drawStroke) {
                canvas.drawRRect(rr, strokeP);
              }
            } else {
              if (fill != null) {
                canvas.drawRect(
                  r,
                  Paint()
                    ..color = fill
                    ..isAntiAlias = true,
                );
              }
              if (drawStroke) {
                canvas.drawRect(r, strokeP);
              }
            }
          }

        case 'circle':
          final cx = _toDouble(raw['cx'] ?? raw['x']);
          final cy = _toDouble(raw['cy'] ?? raw['y']);
          if (cx != null && cy != null) {
            final pixelR = _toDouble(raw['pixelRadius']);
            final worldR = _toDouble(raw['radius'] ?? raw['r']) ?? 0.2;
            final radiusPx =
                pixelR ?? (worldR / spanX * size.width).clamp(1.2, 240.0);
            final center = Offset(_toPxX(cx, size), _toPxY(cy, size));
            if (raw['glow'] == true) {
              final gR = _toDouble(raw['glowRadius']) ?? (radiusPx * 2.8);
              canvas.drawCircle(
                center,
                gR,
                Paint()
                  ..color = (fill ?? color).withValues(alpha: 0.34)
                  ..maskFilter = MaskFilter.blur(BlurStyle.normal, gR * 0.45)
                  ..isAntiAlias = true,
              );
            }
            if (fill != null) {
              canvas.drawCircle(
                center,
                radiusPx,
                Paint()
                  ..color = fill
                  ..isAntiAlias = true,
              );
            }
            if (drawStroke) {
              canvas.drawCircle(
                center,
                radiusPx,
                Paint()
                  ..color = color
                  ..strokeWidth = strokeWidth
                  ..style = PaintingStyle.stroke
                  ..isAntiAlias = true,
              );
            }
          }

        case 'ellipse':
          final cx = _toDouble(raw['cx'] ?? raw['x']);
          final cy = _toDouble(raw['cy'] ?? raw['y']);
          final rxW = _toDouble(raw['rx'] ?? raw['radiusX']);
          final ryW = _toDouble(raw['ry'] ?? raw['radiusY']);
          if (cx != null && cy != null && rxW != null && ryW != null) {
            final center = Offset(_toPxX(cx, size), _toPxY(cy, size));
            final rxPx = (rxW / spanX * size.width).abs().clamp(1.0, 500.0);
            final ryPx = (ryW / spanY * size.height).abs().clamp(1.0, 500.0);
            final rect = Rect.fromCenter(
              center: center,
              width: rxPx * 2,
              height: ryPx * 2,
            );
            if (fill != null) {
              canvas.drawOval(
                rect,
                Paint()
                  ..color = fill
                  ..isAntiAlias = true,
              );
            }
            canvas.drawOval(
              rect,
              Paint()
                ..color = color
                ..strokeWidth = strokeWidth
                ..style = PaintingStyle.stroke
                ..isAntiAlias = true,
            );
          }

        case 'arc':
          final cx = _toDouble(raw['cx'] ?? raw['x']);
          final cy = _toDouble(raw['cy'] ?? raw['y']);
          final worldR = _toDouble(raw['radius'] ?? raw['r']) ?? 1.0;
          final startA = _toDouble(raw['startAngle']) ?? 0.0;
          final sweepA = _toDouble(raw['sweepAngle']) ?? math.pi;
          if (cx != null && cy != null) {
            final center = Offset(_toPxX(cx, size), _toPxY(cy, size));
            final radiusPx = (worldR / spanX * size.width).clamp(2.0, 320.0);
            canvas.drawArc(
              Rect.fromCircle(center: center, radius: radiusPx),
              -startA,
              -sweepA,
              false,
              Paint()
                ..color = color
                ..strokeWidth = strokeWidth
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round
                ..isAntiAlias = true,
            );
          }

        case 'text':
        case 'label':
          final tx = _toDouble(raw['x']);
          final ty = _toDouble(raw['y']);
          final txt = '${raw['text'] ?? ''}';
          if (tx != null && ty != null && txt.isNotEmpty) {
            final align = '${raw['align'] ?? 'left'}'.toLowerCase();
            final bold = raw['bold'] != false;
            final tp = TextPainter(
              text: TextSpan(
                text: txt,
                style: TextStyle(
                  color: color,
                  fontSize: _toDouble(raw['size']) ?? 11.5,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout();
            var px = _toPxX(tx, size);
            var py = _toPxY(ty, size);
            if (align == 'center') {
              px -= tp.width * 0.5;
              py -= tp.height * 0.5;
            } else if (align == 'right') {
              px -= tp.width;
              py -= tp.height * 0.5;
            }
            tp.paint(canvas, Offset(px, py));
          }
      }
    }

    // Draw interactive trace crosshair & snapped curve readouts
    if (tracePixel != null && traceWorldX != null) {
      final crossPaint = Paint()
        ..color = (isDark ? Colors.white : const Color(0xFF0F172A))
            .withValues(alpha: 0.35)
        ..strokeWidth = 1.1;
      canvas.drawLine(
        Offset(tracePixel!.dx, 0),
        Offset(tracePixel!.dx, size.height),
        crossPaint,
      );
      for (final hit in traceHits) {
        canvas.drawCircle(
          hit.$5,
          5.5,
          Paint()..color = isDark ? const Color(0xFF0F172A) : Colors.white,
        );
        canvas.drawCircle(hit.$5, 4.0, Paint()..color = hit.$2);
      }

      final lines = <String>[
        'x = ${_formatTick(traceWorldX)}',
        for (final hit in traceHits.take(5))
          '${hit.$1}: ${_formatTick(hit.$4)}',
      ];
      final tp = TextPainter(
        text: TextSpan(
          text: lines.join('\n'),
          style: TextStyle(
            fontSize: 10.5,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final boxW = tp.width + 16;
      final boxH = tp.height + 12;
      final bx = (tracePixel!.dx + 12 + boxW > size.width)
          ? math.max(8.0, tracePixel!.dx - 12 - boxW)
          : tracePixel!.dx + 12;
      final by = math.max(
          44.0, math.min(size.height - boxH - 28, tracePixel!.dy - boxH / 2));
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(bx, by, boxW, boxH),
        const Radius.circular(10),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = (isDark ? const Color(0xFF1E293B) : Colors.white)
              .withValues(alpha: 0.94),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      tp.paint(canvas, Offset(bx + 8, by + 6));
    }
  }

  void _paintFlowShape(
    Canvas canvas,
    Size size,
    Map<Object?, Object?> raw,
    Color color,
  ) {
    if (raw['active'] == false) return;
    final ptsRaw = raw['points'];
    if (ptsRaw is! List || ptsRaw.length < 2) return;
    final screenPts = <Offset>[];
    for (final p in ptsRaw) {
      if (p is! List || p.length < 2) continue;
      final wx = _toDouble(p[0]);
      final wy = _toDouble(p[1]);
      if (wx == null || wy == null) continue;
      screenPts.add(Offset(_toPxX(wx, size), _toPxY(wy, size)));
    }
    if (screenPts.length < 2) return;

    // Arc-length table for constant-velocity motion along multi-segment paths.
    final cumLen = <double>[0.0];
    var totalLen = 0.0;
    for (var i = 1; i < screenPts.length; i++) {
      totalLen += (screenPts[i] - screenPts[i - 1]).distance;
      cumLen.add(totalLen);
    }
    if (totalLen < 1.0) return;

    Offset sampleAt(double u) {
      final target = u.clamp(0.0, 1.0) * totalLen;
      for (var i = 1; i < cumLen.length; i++) {
        if (target <= cumLen[i] || i == cumLen.length - 1) {
          final segLen = math.max(1e-6, cumLen[i] - cumLen[i - 1]);
          final localT = ((target - cumLen[i - 1]) / segLen).clamp(0.0, 1.0);
          return Offset.lerp(screenPts[i - 1], screenPts[i], localT)!;
        }
      }
      return screenPts.last;
    }

    final speed = _toDouble(raw['speed']) ?? 1.0;
    final count = ((_toDouble(raw['count']) ?? 2).round()).clamp(1, 24);
    final radius = (_toDouble(raw['radius']) ?? 5.0).clamp(2.0, 18.0);
    final glow = raw['glow'] != false;
    final glowRadius =
        (_toDouble(raw['glowRadius']) ?? (radius * 2.9)).clamp(4.0, 42.0);
    final trail = raw['trail'] != false;
    final trailLength =
        (_toDouble(raw['trailLength']) ?? 0.14).clamp(0.02, 0.45);
    final phase = _toDouble(raw['phase']) ?? 0.0;
    final coreColor = _parseHexColor(raw['coreColor']) ?? Colors.white;
    final t = animTime.value;
    // Normalize speed so speed=1.0 traverses ~120px/sec cleanly across path lengths.
    final cycleRate = (speed * 72.0) / math.max(48.0, totalLen);

    Offset? badgeAnchor;
    for (var i = 0; i < count; i++) {
      final rawU = (phase + i / count + t * cycleRate) % 1.0;
      final u = rawU < 0 ? rawU + 1.0 : rawU;
      final pos = sampleAt(u);
      if (i == 0) badgeAnchor = pos;

      if (trail && speed.abs() > 1e-4) {
        final dirSign = speed >= 0 ? -1.0 : 1.0;
        const steps = 6;
        for (var s = steps; s >= 1; s--) {
          final frac = s / steps;
          final tu = u + dirSign * trailLength * frac;
          if (tu < 0.0 || tu > 1.0) continue;
          final tp = sampleAt(tu);
          final alpha = (1.0 - frac) * 0.34;
          final tr = radius * (1.0 - frac * 0.55);
          canvas.drawCircle(
            tp,
            tr,
            Paint()
              ..color = color.withValues(alpha: alpha)
              ..isAntiAlias = true,
          );
        }
      }

      if (glow) {
        canvas.drawCircle(
          pos,
          glowRadius,
          Paint()
            ..color = color.withValues(alpha: 0.28)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowRadius * 0.48)
            ..isAntiAlias = true,
        );
        canvas.drawCircle(
          pos,
          radius * 1.55,
          Paint()
            ..color = color.withValues(alpha: 0.48)
            ..isAntiAlias = true,
        );
      }

      canvas.drawCircle(
        pos,
        radius,
        Paint()
          ..color = color
          ..isAntiAlias = true,
      );
      canvas.drawCircle(
        pos,
        radius * 0.48,
        Paint()
          ..color = coreColor
          ..isAntiAlias = true,
      );
    }

    final badgeText = raw['badge'] is String ? (raw['badge'] as String) : '';
    if (badgeText.isNotEmpty && badgeAnchor != null) {
      final ox = _toDouble(raw['badgeOffsetX']) ?? 0.0;
      final oy = _toDouble(raw['badgeOffsetY']) ?? -22.0;
      _paintBadgePill(
        canvas,
        Offset(
          (badgeAnchor.dx + ox).clamp(26.0, size.width - 26.0),
          (badgeAnchor.dy + oy).clamp(16.0, size.height - 16.0),
        ),
        badgeText,
        textColor: Colors.white,
        bgColor: _parseHexColor(raw['badgeBg']) ?? const Color(0xE60F172A),
        borderColor: _parseHexColor(raw['badgeBorder']) ?? color,
        fontSize: 10.5,
        radius: 6.0,
        px: 6.5,
        py: 2.5,
        bold: true,
        align: 'center',
      );
    }
  }

  void _paintBadgePill(
    Canvas canvas,
    Offset anchor,
    String text, {
    required Color textColor,
    required Color bgColor,
    required Color borderColor,
    required double fontSize,
    required double radius,
    required double px,
    required double py,
    required bool bold,
    required String align,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: textColor,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width + px * 2;
    final h = tp.height + py * 2;
    double left;
    switch (align.toLowerCase()) {
      case 'left':
        left = anchor.dx;
      case 'right':
        left = anchor.dx - w;
      default:
        left = anchor.dx - w * 0.5;
    }
    final top = anchor.dy - h * 0.5;
    final rr = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, w, h),
      Radius.circular(radius),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = bgColor
        ..isAntiAlias = true,
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..isAntiAlias = true,
    );
    tp.paint(canvas, Offset(left + px, top + py));
  }

  @override
  bool shouldRepaint(covariant _Quds2DCanvasPainter oldDelegate) => true;
}

/// Builds a silky-smooth vector [Path] through screen-space points [pts].
///
/// - When X coordinates are strictly increasing (e.g. mathematical functions
///   `y = f(x)` and time-series charts), applies **Fritsch-Carlson Monotone
/// Builds a C1-smooth Centripetal Catmull-Rom (`alpha = 0.5`) cubic Bezier path
/// passing through all [pts], preserving smooth rounded peaks on analytic
/// functions while clamping monotonic-X bounds and guarding flat plateaus.
Path _buildSmooth2DPath(List<Offset> pts, {bool smooth = true}) {
  final path = Path();
  if (pts.isEmpty) return path;
  path.moveTo(pts.first.dx, pts.first.dy);
  final n = pts.length;
  if (!smooth || n < 3) {
    for (var i = 1; i < n; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    return path;
  }

  var monotonicX = true;
  for (var i = 1; i < n; i++) {
    if (pts[i].dx <= pts[i - 1].dx + 1e-6) {
      monotonicX = false;
      break;
    }
  }

  for (var i = 0; i < n - 1; i++) {
    final p0 = i > 0 ? pts[i - 1] : pts[i] + (pts[i] - pts[i + 1]);
    final p1 = pts[i];
    final p2 = pts[i + 1];
    final p3 = i + 2 < n ? pts[i + 2] : pts[i + 1] + (pts[i + 1] - pts[i]);

    final d01 = math.sqrt(math.max(1e-6, (p1 - p0).distance));
    final d12 = math.sqrt(math.max(1e-6, (p2 - p1).distance));
    final d23 = math.sqrt(math.max(1e-6, (p3 - p2).distance));

    final t1 = ((p1 - p0) / d01 - (p2 - p0) / (d01 + d12) + (p2 - p1) / d12) *
        (d12 / 3.0);
    final t2 = ((p2 - p1) / d12 - (p3 - p1) / (d12 + d23) + (p3 - p2) / d23) *
        (d12 / 3.0);

    var cp1 = p1 + t1;
    var cp2 = p2 - t2;

    if (monotonicX) {
      final c1x = cp1.dx.clamp(p1.dx, p2.dx);
      final c2x = cp2.dx.clamp(p1.dx, p2.dx);
      var c1y = cp1.dy;
      var c2y = cp2.dy;
      final flatSeg = (p2.dy - p1.dy).abs() < 1e-3;
      if (flatSeg &&
          ((p1.dy - p0.dy).abs() < 1e-3 || (p3.dy - p2.dy).abs() < 1e-3)) {
        c1y = p1.dy;
        c2y = p2.dy;
      }
      cp1 = Offset(c1x, c1y);
      cp2 = Offset(c2x, c2y);
    }

    path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
  }
  return path;
}

// ============================================================================
// 2. General-Purpose Interactive 3D Mesh & .obj/.glb Viewport (`ui.viewport3d`)
// ============================================================================

/// Generic interactive 3D viewport widget rendering arbitrary 3D quad-grid
/// meshes, 3D line segments, and 3D labels with 60fps 360-degree drag orbit,
/// pinch & scroll-wheel zoom, Painter's-algorithm depth sorting, Lambert
/// directional lighting, height colormaps, wireframe toggle, and auto-spin.
class QudsInteractiveViewport3DWidget extends StatefulWidget {
  const QudsInteractiveViewport3DWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final QudsSduiActionDispatcher onAction;

  @override
  State<QudsInteractiveViewport3DWidget> createState() =>
      _QudsInteractiveViewport3DWidgetState();
}

class _QudsInteractiveViewport3DWidgetState
    extends State<QudsInteractiveViewport3DWidget>
    with SingleTickerProviderStateMixin {
  late double _yaw;
  late double _pitch;
  late double _zoom;
  late bool _wireframe;
  late bool _autoSpin;

  late double _initYaw;
  late double _initPitch;
  late double _initZoom;

  double _startYaw = 0;
  double _startPitch = 0;
  double _startZoom = 1;
  Offset _startFocal = Offset.zero;

  late final AnimationController _spinController;
  final Map<String, ui.Image> _decodedTextures = <String, ui.Image>{};
  final Set<String> _decodingTextures = <String>{};

  @override
  void initState() {
    super.initState();
    _initYaw = _toDouble(widget.node['yaw']) ?? 0.68;
    _initPitch = _toDouble(widget.node['pitch']) ?? 0.50;
    _initZoom = (_toDouble(widget.node['zoom']) ?? 1.0).clamp(0.45, 3.0);
    _yaw = _initYaw;
    _pitch = _initPitch;
    _zoom = _initZoom;
    _wireframe = widget.node['wireframe'] == true;
    _autoSpin = widget.node['autoSpin'] == true;

    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..addListener(() {
        if (_autoSpin && mounted) {
          setState(() {
            _yaw = (_yaw + 0.012) % (math.pi * 2);
          });
        }
      });
    if (_autoSpin) _spinController.repeat();
    _syncTextures();
  }

  @override
  void didUpdateWidget(covariant QudsInteractiveViewport3DWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.node['wireframe'] != oldWidget.node['wireframe'] &&
        widget.node['wireframe'] is bool) {
      _wireframe = widget.node['wireframe'] == true;
    }
    if (widget.node['autoSpin'] != oldWidget.node['autoSpin'] &&
        widget.node['autoSpin'] is bool) {
      _setAutoSpin(widget.node['autoSpin'] == true);
    }
    _syncTextures();
  }

  void _syncTextures() {
    final activeKeys = <String>{};
    void collect(Object? raw) {
      if (raw is String && raw.isNotEmpty) {
        activeKeys.add(raw);
      }
    }

    collect(widget.node['texture']);
    final meshes = widget.node['meshes'];
    if (meshes is List) {
      for (final m in meshes) {
        if (m is Map) collect(m['texture']);
      }
    }
    final models = widget.node['models'];
    if (models is List) {
      for (final m in models) {
        if (m is Map) collect(m['texture']);
      }
    }

    // Evict stale textures if cache grows past 16 entries.
    if (_decodedTextures.length > 16) {
      final stale =
          _decodedTextures.keys.where((k) => !activeKeys.contains(k)).toList();
      for (final k in stale) {
        _decodedTextures.remove(k)?.dispose();
      }
    }

    for (final uri in activeKeys) {
      if (_decodedTextures.containsKey(uri) ||
          _decodingTextures.contains(uri)) {
        continue;
      }
      final bytes = _decodeTextureBytes(uri);
      if (bytes == null || bytes.isEmpty) continue;
      _decodingTextures.add(uri);
      ui.decodeImageFromList(bytes, (ui.Image img) {
        _decodingTextures.remove(uri);
        if (!mounted) {
          img.dispose();
          return;
        }
        setState(() {
          _decodedTextures[uri]?.dispose();
          _decodedTextures[uri] = img;
        });
      });
    }
  }

  static Uint8List? _decodeTextureBytes(String uri) {
    try {
      final commaIdx = uri.indexOf('base64,');
      final b64 = commaIdx >= 0 ? uri.substring(commaIdx + 7) : uri;
      final cleaned = b64.trim();
      if (cleaned.isEmpty) return null;
      return base64Decode(cleaned);
    } catch (_) {
      return null;
    }
  }

  void _setAutoSpin(bool enabled) {
    setState(() => _autoSpin = enabled);
    if (enabled) {
      _spinController.repeat();
    } else {
      _spinController.stop();
    }
  }

  @override
  void dispose() {
    _spinController.dispose();
    for (final img in _decodedTextures.values) {
      img.dispose();
    }
    _decodedTextures.clear();
    super.dispose();
  }

  void _emitCameraChange() {
    final action = widget.node['onCameraChange'] as String?;
    if (action == null || action.isEmpty) return;
    widget.onAction(action, {'yaw': _yaw, 'pitch': _pitch, 'zoom': _zoom});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final height =
        (_toDouble(widget.node['height']) ?? 360.0).clamp(180.0, 900.0);
    final interactive = widget.node['interactive'] != false;
    final showControls = widget.node['showControls'] != false;
    final showAxes = widget.node['showAxes'] != false;
    final showBox = widget.node['showBox'] != false;
    final smoothShading = widget.node['smooth'] != false;
    final defaultTextureKey = widget.node['texture'] is String &&
            (widget.node['texture'] as String).isNotEmpty
        ? widget.node['texture'] as String
        : null;

    final bgColor = _parseHexColor(widget.node['bg']) ??
        (isDark ? const Color(0xFF0C1322) : const Color(0xFFF8FAFC));
    final borderColor =
        isDark ? const Color(0xFF233044) : const Color(0xFFDCE4F0);

    final meshes = widget.node['meshes'] is List
        ? widget.node['meshes'] as List
        : const <Object?>[];
    final rawModels = <Object?>[
      if (widget.node['models'] is List) ...(widget.node['models'] as List),
      if (widget.node['obj'] is String &&
          (widget.node['obj'] as String).trim().isNotEmpty)
        <String, Object?>{
          'kind': 'model3d',
          'obj': widget.node['obj'],
          if (widget.node['mtl'] is String) 'mtl': widget.node['mtl'],
          if (defaultTextureKey != null) 'texture': defaultTextureKey,
          'color': widget.node['color'] ?? '#38BDF8',
          'smooth': smoothShading,
        },
    ];
    final lines = widget.node['lines'] is List
        ? widget.node['lines'] as List
        : const <Object?>[];
    final labels = widget.node['labels'] is List
        ? widget.node['labels'] as List
        : const <Object?>[];
    final bounds =
        widget.node['bounds'] is Map ? widget.node['bounds'] as Map : null;
    final rawLegend = widget.node['legend'] is List
        ? widget.node['legend'] as List
        : const <Object?>[];

    Widget paintLayer = CustomPaint(
      size: Size.infinite,
      painter: _Quds3DViewportPainter(
        yaw: _yaw,
        pitch: _pitch,
        zoom: _zoom,
        wireframe: _wireframe,
        showAxes: showAxes,
        showBox: showBox,
        smoothShading: smoothShading,
        isDark: isDark,
        meshes: meshes,
        models: rawModels,
        lines: lines,
        labels: labels,
        bounds: bounds,
        decodedTextures: _decodedTextures,
        defaultTextureKey: defaultTextureKey,
      ),
    );

    if (interactive) {
      paintLayer = Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            final factor = event.scrollDelta.dy > 0 ? 0.90 : 1.11;
            setState(() => _zoom = (_zoom * factor).clamp(0.45, 3.2));
            _emitCameraChange();
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (details) {
            _startYaw = _yaw;
            _startPitch = _pitch;
            _startZoom = _zoom;
            _startFocal = details.localFocalPoint;
          },
          onScaleUpdate: (details) {
            final delta = details.localFocalPoint - _startFocal;
            setState(() {
              _yaw = _startYaw + delta.dx * 0.011;
              _pitch = (_startPitch + delta.dy * 0.010).clamp(-1.45, 1.45);
              if (details.pointerCount >= 2 ||
                  (details.scale - 1.0).abs() > 0.01) {
                _zoom = (_startZoom * details.scale).clamp(0.45, 3.2);
              }
            });
          },
          onScaleEnd: (_) => _emitCameraChange(),
          child: paintLayer,
        ),
      );
    }

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Positioned.fill(child: paintLayer),
            if (rawLegend.isNotEmpty)
              Positioned(
                top: 10,
                left: 10,
                right: showControls ? 190 : 10,
                child: IgnorePointer(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final item in rawLegend)
                        if (item is Map)
                          _LegendPill(
                            label: '${item['label'] ?? ''}',
                            color: _parseHexColor(item['color']) ??
                                const Color(0xFF2563EB),
                            isDark: isDark,
                          ),
                    ],
                  ),
                ),
              ),
            if (showControls && interactive)
              Positioned(
                top: 10,
                right: 10,
                child: _FloatingToolbar(
                  isDark: isDark,
                  children: [
                    _MiniToolBtn(
                      icon: Icons.add_rounded,
                      tooltip: 'Zoom in',
                      isDark: isDark,
                      onTap: () => setState(
                        () => _zoom = (_zoom * 1.18).clamp(0.45, 3.2),
                      ),
                    ),
                    _MiniToolBtn(
                      icon: Icons.remove_rounded,
                      tooltip: 'Zoom out',
                      isDark: isDark,
                      onTap: () => setState(
                        () => _zoom = (_zoom * 0.84).clamp(0.45, 3.2),
                      ),
                    ),
                    _MiniToolBtn(
                      icon: Icons.grid_4x4_rounded,
                      tooltip: 'Wireframe',
                      isDark: isDark,
                      active: _wireframe,
                      onTap: () => setState(() => _wireframe = !_wireframe),
                    ),
                    _MiniToolBtn(
                      icon: Icons.threesixty_rounded,
                      tooltip: 'Auto-orbit',
                      isDark: isDark,
                      active: _autoSpin,
                      onTap: () => _setAutoSpin(!_autoSpin),
                    ),
                    _MiniToolBtn(
                      icon: Icons.center_focus_strong_rounded,
                      tooltip: 'Reset camera',
                      isDark: isDark,
                      onTap: () => setState(() {
                        _yaw = _initYaw;
                        _pitch = _initPitch;
                        _zoom = _initZoom;
                      }),
                    ),
                  ],
                ),
              ),
            Positioned(
              bottom: 8,
              left: 10,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.black : Colors.white)
                        .withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '360° Drag · Pinch/Scroll Zoom  (${(_yaw * 180 / math.pi).round()}°, ${(_pitch * 180 / math.pi).round()}°)',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Vec3 {
  const _Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  _Vec3 operator +(_Vec3 o) => _Vec3(x + o.x, y + o.y, z + o.z);
  _Vec3 operator -(_Vec3 o) => _Vec3(x - o.x, y - o.y, z - o.z);
  _Vec3 operator *(double s) => _Vec3(x * s, y * s, z * s);
  _Vec3 cross(_Vec3 o) =>
      _Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double dot(_Vec3 o) => x * o.x + y * o.y + z * o.z;
  double get length => math.sqrt(x * x + y * y + z * z);
  _Vec3 normalized() {
    final l = length;
    return l > 1e-6 ? _Vec3(x / l, y / l, z / l) : const _Vec3(0, 0, 1);
  }
}

class _RenderTri3D {
  const _RenderTri3D({
    required this.p0,
    required this.p1,
    required this.p2,
    required this.c0,
    required this.c1,
    required this.c2,
    required this.depth,
    this.wireColor,
    this.uv0,
    this.uv1,
    this.uv2,
    this.textureKey,
  });

  final Offset p0;
  final Offset p1;
  final Offset p2;
  final Color c0;
  final Color c1;
  final Color c2;
  final double depth;
  final Color? wireColor;
  final Offset? uv0;
  final Offset? uv1;
  final Offset? uv2;
  final String? textureKey;
}

final Map<String, QudsModel3DData> _viewport3dModelCache =
    <String, QudsModel3DData>{};

QudsModel3DData? _resolveViewportModel3D(Map<Object?, Object?> raw) {
  final normalize = raw['normalize'] != false;
  if (raw['vertices'] is List && raw['indices'] is List) {
    final vs = <double>[
      for (final v in (raw['vertices'] as List)) _toDouble(v) ?? 0.0,
    ];
    final idxs = <int>[
      for (final i in (raw['indices'] as List)) (i as num).toInt(),
    ];
    List<double>? ns;
    if (raw['normals'] is List &&
        (raw['normals'] as List).length == vs.length) {
      ns = <double>[
        for (final v in (raw['normals'] as List)) _toDouble(v) ?? 0.0,
      ];
    } else {
      ns = computeSmoothVertexNormals(vs, idxs);
    }
    List<double>? uvs;
    if (raw['uvs'] is List &&
        (raw['uvs'] as List).length == (vs.length ~/ 3) * 2) {
      uvs = <double>[
        for (final v in (raw['uvs'] as List)) _toDouble(v) ?? 0.0,
      ];
    }
    return QudsModel3DData(vertices: vs, indices: idxs, normals: ns, uvs: uvs);
  }
  if (raw['obj'] is String) {
    final objStr = raw['obj'] as String;
    final mtlStr = raw['mtl'] is String ? raw['mtl'] as String : null;
    final key = 'obj:${objStr.hashCode}:${mtlStr.hashCode}:$normalize';
    final cached = _viewport3dModelCache[key];
    if (cached != null) return cached;
    try {
      final parsed = parseObjModel3D(
        objStr,
        normalize: normalize,
        mtlColors: mtlStr != null ? parseMtlColors(mtlStr) : const {},
      );
      if (_viewport3dModelCache.length >= 24) {
        _viewport3dModelCache.remove(_viewport3dModelCache.keys.first);
      }
      _viewport3dModelCache[key] = parsed;
      return parsed;
    } catch (_) {
      return null;
    }
  }
  final glbRaw = raw['glb'];
  if (glbRaw is Uint8List || glbRaw is List) {
    try {
      final bytes = glbRaw is Uint8List
          ? glbRaw
          : Uint8List.fromList([
              for (final b in (glbRaw as List)) (b as num).toInt() & 0xFF,
            ]);
      return parseGlbModel3D(bytes, normalize: normalize);
    } catch (_) {
      return null;
    }
  }
  if (glbRaw is String && glbRaw.isNotEmpty) {
    final key = 'glb:${glbRaw.hashCode}:$normalize';
    final cached = _viewport3dModelCache[key];
    if (cached != null) return cached;
    try {
      final parsed = parseGlbBase64Model3D(glbRaw, normalize: normalize);
      if (_viewport3dModelCache.length >= 24) {
        _viewport3dModelCache.remove(_viewport3dModelCache.keys.first);
      }
      _viewport3dModelCache[key] = parsed;
      return parsed;
    } catch (_) {
      return null;
    }
  }
  return null;
}

class _Quds3DViewportPainter extends CustomPainter {
  const _Quds3DViewportPainter({
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.wireframe,
    required this.showAxes,
    required this.showBox,
    required this.smoothShading,
    required this.isDark,
    required this.meshes,
    required this.models,
    required this.lines,
    required this.labels,
    required this.bounds,
    this.decodedTextures = const <String, ui.Image>{},
    this.defaultTextureKey,
  });

  final double yaw;
  final double pitch;
  final double zoom;
  final bool wireframe;
  final bool showAxes;
  final bool showBox;
  final bool smoothShading;
  final bool isDark;
  final List<Object?> meshes;
  final List<Object?> models;
  final List<Object?> lines;
  final List<Object?> labels;
  final Map<Object?, Object?>? bounds;
  final Map<String, ui.Image> decodedTextures;
  final String? defaultTextureKey;

  static _Vec3 _parseVec3(Object? raw, _Vec3 fallback) {
    if (raw is num) {
      final d = raw.toDouble();
      return _Vec3(d, d, d);
    }
    if (raw is List && raw.length >= 3) {
      return _Vec3(
        _toDouble(raw[0]) ?? fallback.x,
        _toDouble(raw[1]) ?? fallback.y,
        _toDouble(raw[2]) ?? fallback.z,
      );
    }
    return fallback;
  }

  static _Vec3 _rotateEuler(_Vec3 v, _Vec3 rot) {
    var x = v.x, y = v.y, z = v.z;
    if (rot.x != 0) {
      final c = math.cos(rot.x), s = math.sin(rot.x);
      final ny = y * c - z * s;
      final nz = y * s + z * c;
      y = ny;
      z = nz;
    }
    if (rot.y != 0) {
      final c = math.cos(rot.y), s = math.sin(rot.y);
      final nx = x * c + z * s;
      final nz = -x * s + z * c;
      x = nx;
      z = nz;
    }
    if (rot.z != 0) {
      final c = math.cos(rot.z), s = math.sin(rot.z);
      final nx = x * c - y * s;
      final ny = x * s + y * c;
      x = nx;
      y = ny;
    }
    return _Vec3(x, y, z);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;

    // 1. Parse all grid surfaces & .obj/.glb models and compute bounding box.
    double xMin = _toDouble(bounds?['xMin']) ?? double.infinity;
    double xMax = _toDouble(bounds?['xMax']) ?? double.negativeInfinity;
    double yMin = _toDouble(bounds?['yMin']) ?? double.infinity;
    double yMax = _toDouble(bounds?['yMax']) ?? double.negativeInfinity;
    double zMin = _toDouble(bounds?['zMin']) ?? double.infinity;
    double zMax = _toDouble(bounds?['zMax']) ?? double.negativeInfinity;

    void expandBounds(_Vec3 v) {
      if (v.x < xMin) xMin = v.x;
      if (v.x > xMax) xMax = v.x;
      if (v.y < yMin) yMin = v.y;
      if (v.y > yMax) yMax = v.y;
      if (v.z < zMin) zMin = v.z;
      if (v.z > zMax) zMax = v.z;
    }

    final parsedGrids =
        <(List<List<_Vec3?>>, Color, String, double, Color?, bool, String?)>[];
    final combinedModels = <Object?>[...models];

    for (final raw in meshes) {
      if (raw is! Map) continue;
      if (raw['kind'] == 'model3d' ||
          raw['type'] == 'model3d' ||
          raw['obj'] != null ||
          raw['glb'] != null ||
          (raw['vertices'] is List && raw['indices'] is List)) {
        combinedModels.add(raw);
        continue;
      }
      final rowsRaw = raw['rows'];
      if (rowsRaw is! List || rowsRaw.length < 2) continue;
      final grid = <List<_Vec3?>>[];
      for (final rowRaw in rowsRaw) {
        if (rowRaw is! List) continue;
        final row = <_Vec3?>[];
        for (final ptRaw in rowRaw) {
          if (ptRaw is List && ptRaw.length >= 3) {
            final vx = _toDouble(ptRaw[0]);
            final vy = _toDouble(ptRaw[1]);
            final vz = _toDouble(ptRaw[2]);
            if (vx != null && vy != null && vz != null) {
              final v = _Vec3(vx, vy, vz);
              row.add(v);
              expandBounds(v);
              continue;
            }
          }
          row.add(null);
        }
        grid.add(row);
      }
      final gridTex =
          raw['texture'] is String && (raw['texture'] as String).isNotEmpty
              ? raw['texture'] as String
              : defaultTextureKey;
      parsedGrids.add((
        grid,
        _parseHexColor(raw['color']) ?? const Color(0xFF2563EB),
        '${raw['palette'] ?? 'tinted'}',
        (_toDouble(raw['opacity']) ?? 0.92).clamp(0.15, 1.0),
        _parseHexColor(raw['wireColor']),
        raw['smooth'] != false && smoothShading,
        gridTex,
      ));
    }

    final parsedModels = <(
      List<_Vec3>,
      List<_Vec3>,
      List<int>,
      List<String>?,
      Color,
      double,
      Color?,
      bool,
      List<double>,
      String?,
    )>[];

    for (final raw in combinedModels) {
      if (raw is! Map) continue;
      final model = _resolveViewportModel3D(raw);
      if (model == null || model.triangleCount == 0) continue;

      final pos = _parseVec3(raw['pos'], const _Vec3(0, 0, 0));
      final rot = _parseVec3(raw['rot'], const _Vec3(0, 0, 0));
      final sc = _parseVec3(raw['scale'], const _Vec3(1, 1, 1));
      final baseCol = _parseHexColor(raw['color']) ?? const Color(0xFF38BDF8);
      final opacity = (_toDouble(raw['opacity']) ?? 1.0).clamp(0.1, 1.0);
      final wireCol = _parseHexColor(raw['wireColor']);
      final useSmooth = raw['smooth'] != false && smoothShading;
      final modelTex =
          raw['texture'] is String && (raw['texture'] as String).isNotEmpty
              ? raw['texture'] as String
              : defaultTextureKey;

      final vCount = model.vertexCount;
      final xformedVerts = List<_Vec3>.generate(vCount, (i) {
        // Convert standard Y-up OBJ/GLB coordinates into viewport Z-up cleanly
        final lv = _Vec3(
          model.vertices[i * 3] * sc.x,
          -model.vertices[i * 3 + 2] * sc.z,
          model.vertices[i * 3 + 1] * sc.y,
        );
        final rv = _rotateEuler(lv, rot) + pos;
        expandBounds(rv);
        return rv;
      });

      final rawNormals = model.normals;
      final xformedNormals = List<_Vec3>.generate(vCount, (i) {
        if (rawNormals != null && i * 3 + 2 < rawNormals.length) {
          final ln = _Vec3(
            rawNormals[i * 3],
            -rawNormals[i * 3 + 2],
            rawNormals[i * 3 + 1],
          );
          return _rotateEuler(ln, rot).normalized();
        }
        return const _Vec3(0, 0, 1);
      });

      // Use explicit .obj/.glb `vt` UVs if available, otherwise compute smooth
      // spherical UV coordinates from the model's local geometry.
      final List<double> resolvedUvs;
      final rawUvs = model.uvs;
      if (rawUvs != null && rawUvs.length >= vCount * 2) {
        resolvedUvs = rawUvs;
      } else {
        resolvedUvs = List<double>.filled(vCount * 2, 0.0);
        for (var i = 0; i < vCount; i++) {
          final mx = model.vertices[i * 3];
          final my = model.vertices[i * 3 + 1];
          final mz = model.vertices[i * 3 + 2];
          final r = math.max(1e-6, math.sqrt(mx * mx + my * my + mz * mz));
          resolvedUvs[i * 2] = 0.5 + math.atan2(mx, mz) / (2.0 * math.pi);
          resolvedUvs[i * 2 + 1] =
              0.5 + math.asin((my / r).clamp(-1.0, 1.0)) / math.pi;
        }
      }

      parsedModels.add((
        xformedVerts,
        xformedNormals,
        model.indices,
        model.faceColors,
        baseCol,
        opacity,
        wireCol,
        useSmooth,
        resolvedUvs,
        modelTex,
      ));
    }

    if (!xMin.isFinite || xMax <= xMin) {
      xMin = -1.5;
      xMax = 1.5;
    }
    if (!yMin.isFinite || yMax <= yMin) {
      yMin = -1.5;
      yMax = 1.5;
    }
    if (!zMin.isFinite || zMax <= zMin) {
      zMin = -1.5;
      zMax = 1.5;
    }
    if ((zMax - zMin).abs() < 1e-4) {
      zMin -= 1.0;
      zMax += 1.0;
    }

    final cx = (xMin + xMax) / 2.0;
    final cy = (yMin + yMax) / 2.0;
    final cz = (zMin + zMax) / 2.0;
    // Uniform aspect ratio when displaying .obj/.glb models so proportions never stretch!
    final spanX = xMax - xMin;
    final spanY = yMax - yMin;
    final spanZ = zMax - zMin;
    final double sx, sy, sz;
    if (parsedModels.isNotEmpty && parsedGrids.isEmpty) {
      final uniformSpan =
          math.max(1e-4, math.max(spanX, math.max(spanY, spanZ)));
      final u = 2.15 / uniformSpan;
      sx = u;
      sy = u;
      sz = u;
    } else {
      sx = 2.0 / spanX;
      sy = 2.0 / spanY;
      sz = 1.55 / spanZ;
    }

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);

    final center = Offset(size.width / 2.0, size.height / 2.0 + 6);
    final scale = math.min(size.width, size.height) * 0.35 * zoom;
    const camDist = 4.8;

    _Vec3 toCamera(_Vec3 w) {
      final nx = (w.x - cx) * sx;
      final ny = (w.y - cy) * sy;
      final nz = (w.z - cz) * sz;
      final rx = nx * cosY - ny * sinY;
      final ry = nx * sinY + ny * cosY;
      final camY = nz * cosP - ry * sinP;
      final camZ = ry * cosP + nz * sinP;
      return _Vec3(rx, camY, camZ);
    }

    _Vec3 normalToCamera(_Vec3 n) {
      final rx = n.x * cosY - n.y * sinY;
      final ry = n.x * sinY + n.y * cosY;
      final camY = n.z * cosP - ry * sinP;
      final camZ = ry * cosP + n.z * sinP;
      return _Vec3(rx, camY, camZ).normalized();
    }

    Offset project(_Vec3 cam) {
      final persp = camDist / math.max(0.8, camDist - cam.z);
      return Offset(
        center.dx + cam.x * scale * persp,
        center.dy - cam.y * scale * persp,
      );
    }

    // Key light + subtle cool fill light + Blinn-Phong specular highlight
    final keyLight = const _Vec3(0.45, 0.72, 0.54).normalized();
    final fillLight = const _Vec3(-0.58, -0.25, 0.42).normalized();
    final halfVec = (keyLight + const _Vec3(0, 0, 1)).normalized();

    Color shadeVertex(Color base, _Vec3 camN, double opacity) {
      final nDotL = camN.dot(keyLight).abs();
      final fill = camN.dot(fillLight).abs() * 0.22;
      final hemi = 0.24 + 0.14 * (camN.y * 0.5 + 0.5);
      final diff = (hemi + 0.68 * nDotL + fill).clamp(0.24, 1.15);
      final nDotH = camN.dot(halfVec).abs();
      final spec = math.pow(nDotH, 24).toDouble() * 0.34;
      return Color.fromARGB(
        (opacity * 255).round().clamp(24, 255),
        ((base.r * 255.0) * diff + spec * 255.0).round().clamp(0, 255),
        ((base.g * 255.0) * diff + spec * 255.0).round().clamp(0, 255),
        ((base.b * 255.0) * diff + spec * 255.0).round().clamp(0, 255),
      );
    }

    // 2. Optional wireframe bounding box
    if (showBox) {
      final corners = [
        _Vec3(xMin, yMin, zMin),
        _Vec3(xMax, yMin, zMin),
        _Vec3(xMax, yMax, zMin),
        _Vec3(xMin, yMax, zMin),
        _Vec3(xMin, yMin, zMax),
        _Vec3(xMax, yMin, zMax),
        _Vec3(xMax, yMax, zMax),
        _Vec3(xMin, yMax, zMax),
      ].map((v) => project(toCamera(v))).toList();
      final boxPaint = Paint()
        ..color = (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1))
            .withValues(alpha: 0.62)
        ..strokeWidth = 1.0
        ..isAntiAlias = true;
      const edges = [
        [0, 1],
        [1, 2],
        [2, 3],
        [3, 0],
        [4, 5],
        [5, 6],
        [6, 7],
        [7, 4],
        [0, 4],
        [1, 5],
        [2, 6],
        [3, 7],
      ];
      for (final e in edges) {
        canvas.drawLine(corners[e[0]], corners[e[1]], boxPaint);
      }
    }

    // 3. Optional X, Y, Z coordinate axes
    if (showAxes) {
      void drawAxis(_Vec3 a, _Vec3 b, Color c, String label) {
        final pa = project(toCamera(a));
        final pb = project(toCamera(b));
        canvas.drawLine(
          pa,
          pb,
          Paint()
            ..color = c
            ..strokeWidth = 1.8
            ..strokeCap = StrokeCap.round
            ..isAntiAlias = true,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontFamilyFallback: const ['JetBrainsMono'],
              color: c,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, pb + const Offset(4, -7));
      }

      final ox = 0.0.clamp(xMin, xMax);
      final oy = 0.0.clamp(yMin, yMax);
      final oz = 0.0.clamp(zMin, zMax);
      drawAxis(_Vec3(xMin, oy, oz), _Vec3(xMax, oy, oz),
          const Color(0xFFEF4444), 'X');
      drawAxis(_Vec3(ox, yMin, oz), _Vec3(ox, yMax, oz),
          const Color(0xFF10B981), 'Y');
      drawAxis(_Vec3(ox, oy, zMin), _Vec3(ox, oy, zMax),
          const Color(0xFF2563EB), 'Z');
    }

    // 4. Collect smooth triangles across ALL quad-grid surfaces and .obj/.glb models
    final tris = <_RenderTri3D>[];

    for (final m in parsedGrids) {
      final grid = m.$1;
      final baseColor = m.$2;
      final palette = m.$3;
      final opacity = m.$4;
      final customWire = m.$5;
      final useSmooth = m.$6;
      final texKey = m.$7;
      final texImg = texKey != null ? decodedTextures[texKey] : null;
      final texW = texImg?.width.toDouble() ?? 0.0;
      final texH = texImg?.height.toDouble() ?? 0.0;

      final rows = grid.length;
      final camGrid = <List<_Vec3?>>[
        for (final row in grid)
          [for (final v in row) v != null ? toCamera(v) : null],
      ];
      final projGrid = <List<Offset?>>[
        for (final row in camGrid)
          [for (final v in row) v != null ? project(v) : null],
      ];
      // Precompute smooth averaged vertex normals across the surface grid
      final vNormals = <List<_Vec3>>[
        for (var r = 0; r < rows; r++)
          List<_Vec3>.generate(camGrid[r].length, (c) {
            final cur = camGrid[r][c];
            if (cur == null) return const _Vec3(0, 0, 1);
            final left = (c > 0 ? camGrid[r][c - 1] : null) ?? cur;
            final right =
                (c + 1 < camGrid[r].length ? camGrid[r][c + 1] : null) ?? cur;
            final up = (r > 0 && c < camGrid[r - 1].length
                    ? camGrid[r - 1][c]
                    : null) ??
                cur;
            final down = (r + 1 < rows && c < camGrid[r + 1].length
                    ? camGrid[r + 1][c]
                    : null) ??
                cur;
            return (right - left).cross(down - up).normalized();
          }),
      ];

      final denomR = math.max(1, rows - 1);
      for (var r = 0; r < rows - 1; r++) {
        final cols = math.min(camGrid[r].length, camGrid[r + 1].length);
        final denomC = math.max(1, cols - 1);
        for (var c = 0; c < cols - 1; c++) {
          final w0 = grid[r][c];
          final w1 = grid[r][c + 1];
          final w2 = grid[r + 1][c + 1];
          final w3 = grid[r + 1][c];
          final c0 = camGrid[r][c];
          final c1 = camGrid[r][c + 1];
          final c2 = camGrid[r + 1][c + 1];
          final c3 = camGrid[r + 1][c];
          if (w0 == null ||
              w1 == null ||
              w2 == null ||
              w3 == null ||
              c0 == null ||
              c1 == null ||
              c2 == null ||
              c3 == null) {
            continue;
          }

          final p0 = projGrid[r][c]!;
          final p1 = projGrid[r][c + 1]!;
          final p2 = projGrid[r + 1][c + 1]!;
          final p3 = projGrid[r + 1][c]!;

          final Color col0, col1, col2, col3;
          if (texImg != null) {
            col0 = Colors.white;
            col1 = Colors.white;
            col2 = Colors.white;
            col3 = Colors.white;
          } else {
            col0 = _samplePalette(
              palette,
              baseColor,
              ((w0.z - zMin) / (zMax - zMin)).clamp(0.0, 1.0),
            );
            col1 = _samplePalette(
              palette,
              baseColor,
              ((w1.z - zMin) / (zMax - zMin)).clamp(0.0, 1.0),
            );
            col2 = _samplePalette(
              palette,
              baseColor,
              ((w2.z - zMin) / (zMax - zMin)).clamp(0.0, 1.0),
            );
            col3 = _samplePalette(
              palette,
              baseColor,
              ((w3.z - zMin) / (zMax - zMin)).clamp(0.0, 1.0),
            );
          }

          final Color l0, l1, l2, l3;
          if (useSmooth) {
            l0 = shadeVertex(col0, vNormals[r][c], opacity);
            l1 = shadeVertex(col1, vNormals[r][c + 1], opacity);
            l2 = shadeVertex(col2, vNormals[r + 1][c + 1], opacity);
            l3 = shadeVertex(col3, vNormals[r + 1][c], opacity);
          } else {
            final fn = (c1 - c0).cross(c3 - c0).normalized();
            final avgCol = texImg != null
                ? Colors.white
                : _samplePalette(
                    palette,
                    baseColor,
                    ((((w0.z + w1.z + w2.z + w3.z) * 0.25) - zMin) /
                            (zMax - zMin))
                        .clamp(0.0, 1.0),
                  );
            final flat = shadeVertex(avgCol, fn, opacity);
            l0 = flat;
            l1 = flat;
            l2 = flat;
            l3 = flat;
          }

          Offset? uv0, uv1, uv2, uv3;
          if (texImg != null) {
            final uA = (c / denomC) * texW;
            final uB = ((c + 1) / denomC) * texW;
            final vA = (r / denomR) * texH;
            final vB = ((r + 1) / denomR) * texH;
            uv0 = Offset(uA, vA);
            uv1 = Offset(uB, vA);
            uv2 = Offset(uB, vB);
            uv3 = Offset(uA, vB);
          }

          final wireCol = wireframe
              ? (customWire ?? baseColor)
              : customWire?.withValues(alpha: 0.35);

          tris.add(_RenderTri3D(
            p0: p0,
            p1: p1,
            p2: p2,
            c0: l0,
            c1: l1,
            c2: l2,
            depth: (c0.z + c1.z + c2.z) / 3.0,
            wireColor: wireCol,
            uv0: uv0,
            uv1: uv1,
            uv2: uv2,
            textureKey: texImg != null ? texKey : null,
          ));
          tris.add(_RenderTri3D(
            p0: p0,
            p1: p2,
            p2: p3,
            c0: l0,
            c1: l2,
            c2: l3,
            depth: (c0.z + c2.z + c3.z) / 3.0,
            wireColor: wireCol,
            uv0: uv0,
            uv1: uv2,
            uv2: uv3,
            textureKey: texImg != null ? texKey : null,
          ));
        }
      }
    }

    // Add Wavefront .obj / .glb triangle models (with optional GPU UV textures)
    for (final mdl in parsedModels) {
      final verts = mdl.$1;
      final norms = mdl.$2;
      final idxs = mdl.$3;
      final faceCols = mdl.$4;
      final baseColor = mdl.$5;
      final opacity = mdl.$6;
      final customWire = mdl.$7;
      final useSmooth = mdl.$8;
      final uvs = mdl.$9;
      final texKey = mdl.$10;
      final texImg = texKey != null ? decodedTextures[texKey] : null;
      final texW = texImg?.width.toDouble() ?? 0.0;
      final texH = texImg?.height.toDouble() ?? 0.0;

      final camVerts =
          List<_Vec3>.generate(verts.length, (i) => toCamera(verts[i]));
      final projVerts =
          List<Offset>.generate(verts.length, (i) => project(camVerts[i]));
      final camNorms =
          List<_Vec3>.generate(norms.length, (i) => normalToCamera(norms[i]));

      final triCount = idxs.length ~/ 3;
      for (var t = 0; t < triCount; t++) {
        final a = idxs[t * 3];
        final b = idxs[t * 3 + 1];
        final c = idxs[t * 3 + 2];
        if (a < 0 ||
            b < 0 ||
            c < 0 ||
            a >= verts.length ||
            b >= verts.length ||
            c >= verts.length) {
          continue;
        }
        final fColHex =
            (faceCols != null && t < faceCols.length && faceCols[t].isNotEmpty)
                ? faceCols[t]
                : null;
        final col = texImg != null
            ? Colors.white
            : (fColHex != null
                ? (_parseHexColor(fColHex) ?? baseColor)
                : baseColor);

        final Color l0, l1, l2;
        if (useSmooth) {
          l0 = shadeVertex(col, camNorms[a], opacity);
          l1 = shadeVertex(col, camNorms[b], opacity);
          l2 = shadeVertex(col, camNorms[c], opacity);
        } else {
          final fn = (camVerts[b] - camVerts[a])
              .cross(camVerts[c] - camVerts[a])
              .normalized();
          final flat = shadeVertex(col, fn, opacity);
          l0 = flat;
          l1 = flat;
          l2 = flat;
        }

        Offset? uv0, uv1, uv2;
        if (texImg != null) {
          uv0 = Offset(uvs[a * 2] * texW, (1.0 - uvs[a * 2 + 1]) * texH);
          uv1 = Offset(uvs[b * 2] * texW, (1.0 - uvs[b * 2 + 1]) * texH);
          uv2 = Offset(uvs[c * 2] * texW, (1.0 - uvs[c * 2 + 1]) * texH);
        }

        tris.add(_RenderTri3D(
          p0: projVerts[a],
          p1: projVerts[b],
          p2: projVerts[c],
          c0: l0,
          c1: l1,
          c2: l2,
          depth: (camVerts[a].z + camVerts[b].z + camVerts[c].z) / 3.0,
          wireColor: wireframe ? (customWire ?? baseColor) : customWire,
          uv0: uv0,
          uv1: uv1,
          uv2: uv2,
          textureKey: texImg != null ? texKey : null,
        ));
      }
    }

    // Painter's algorithm: far -> near
    tris.sort((a, b) => a.depth.compareTo(b.depth));

    if (!wireframe && tris.isNotEmpty) {
      // Hardware-accelerated GPU Gouraud + UV ImageShader drawVertices batches
      final shaderCache = <String, Paint>{};
      int start = 0;
      while (start < tris.length) {
        final batchKey = tris[start].textureKey;
        final batchImg = batchKey != null ? decodedTextures[batchKey] : null;
        int end = start + 1;
        while (end < tris.length && tris[end].textureKey == batchKey) {
          end++;
        }
        final count = end - start;
        final posList = Float32List(count * 6);
        final colList = Int32List(count * 3);
        final uvList = batchImg != null ? Float32List(count * 6) : null;
        for (var i = 0; i < count; i++) {
          final t = tris[start + i];
          final pi = i * 6;
          posList[pi] = t.p0.dx;
          posList[pi + 1] = t.p0.dy;
          posList[pi + 2] = t.p1.dx;
          posList[pi + 3] = t.p1.dy;
          posList[pi + 4] = t.p2.dx;
          posList[pi + 5] = t.p2.dy;
          final ci = i * 3;
          colList[ci] = t.c0.toARGB32();
          colList[ci + 1] = t.c1.toARGB32();
          colList[ci + 2] = t.c2.toARGB32();
          if (uvList != null) {
            final u0 = t.uv0 ?? Offset.zero;
            final u1 = t.uv1 ?? Offset.zero;
            final u2 = t.uv2 ?? Offset.zero;
            uvList[pi] = u0.dx;
            uvList[pi + 1] = u0.dy;
            uvList[pi + 2] = u1.dx;
            uvList[pi + 3] = u1.dy;
            uvList[pi + 4] = u2.dx;
            uvList[pi + 5] = u2.dy;
          }
        }
        if (batchImg != null && uvList != null && batchKey != null) {
          final paint = shaderCache.putIfAbsent(
            batchKey,
            () => Paint()
              ..shader = ui.ImageShader(
                batchImg,
                TileMode.repeated,
                TileMode.repeated,
                Matrix4.identity().storage,
                filterQuality: FilterQuality.medium,
              )
              ..isAntiAlias = true,
          );
          final gpuVerts = ui.Vertices.raw(
            ui.VertexMode.triangles,
            posList,
            textureCoordinates: uvList,
            colors: colList,
          );
          canvas.drawVertices(gpuVerts, BlendMode.modulate, paint);
        } else {
          final gpuVerts = ui.Vertices.raw(
            ui.VertexMode.triangles,
            posList,
            colors: colList,
          );
          canvas.drawVertices(
            gpuVerts,
            BlendMode.dst,
            Paint()..isAntiAlias = true,
          );
        }
        start = end;
      }
    }

    if (wireframe || tris.any((t) => t.wireColor != null)) {
      final wirePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = wireframe ? 1.05 : 0.55
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;
      for (final t in tris) {
        final wc = t.wireColor;
        if (wc == null) continue;
        final path = Path()
          ..moveTo(t.p0.dx, t.p0.dy)
          ..lineTo(t.p1.dx, t.p1.dy)
          ..lineTo(t.p2.dx, t.p2.dy)
          ..close();
        wirePaint.color = wc;
        canvas.drawPath(path, wirePaint);
      }
    }

    // 5. Generic 3D line segments
    for (final raw in lines) {
      if (raw is! Map) continue;
      final a = raw['from'];
      final b = raw['to'];
      if (a is! List || b is! List || a.length < 3 || b.length < 3) continue;
      final ax = _toDouble(a[0]);
      final ay = _toDouble(a[1]);
      final az = _toDouble(a[2]);
      final bx = _toDouble(b[0]);
      final by = _toDouble(b[1]);
      final bz = _toDouble(b[2]);
      if (ax == null ||
          ay == null ||
          az == null ||
          bx == null ||
          by == null ||
          bz == null) {
        continue;
      }
      canvas.drawLine(
        project(toCamera(_Vec3(ax, ay, az))),
        project(toCamera(_Vec3(bx, by, bz))),
        Paint()
          ..color = _parseHexColor(raw['color']) ?? const Color(0xFF475569)
          ..strokeWidth = _toDouble(raw['strokeWidth']) ?? 1.6,
      );
    }

    // 6. Generic 3D labels
    for (final raw in labels) {
      if (raw is! Map) continue;
      final pos = raw['pos'];
      final txt = '${raw['text'] ?? ''}';
      if (pos is! List || pos.length < 3 || txt.isEmpty) continue;
      final px = _toDouble(pos[0]);
      final py = _toDouble(pos[1]);
      final pz = _toDouble(pos[2]);
      if (px == null || py == null || pz == null) continue;
      final pt = project(toCamera(_Vec3(px, py, pz)));
      final tp = TextPainter(
        text: TextSpan(
          text: txt,
          style: TextStyle(
            color: _parseHexColor(raw['color']) ??
                (isDark ? Colors.white : const Color(0xFF1E293B)),
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pt);
    }
  }

  static Color _samplePalette(String palette, Color base, double t) {
    switch (palette) {
      case 'viridis':
        return _ramp(const [
          Color(0xFF440154),
          Color(0xFF3B528B),
          Color(0xFF21918C),
          Color(0xFF5EC962),
          Color(0xFFFDE725),
        ], t);
      case 'sunset':
        return _ramp(const [
          Color(0xFF311068),
          Color(0xFF8C2981),
          Color(0xFFDE4968),
          Color(0xFFFE9F6D),
          Color(0xFFFCFDBF),
        ], t);
      case 'ocean':
        return _ramp(const [
          Color(0xFF0F172A),
          Color(0xFF1D4ED8),
          Color(0xFF0284C7),
          Color(0xFF06B6D4),
          Color(0xFF99F6E4),
        ], t);
      case 'emerald':
        return _ramp(const [
          Color(0xFF064E3B),
          Color(0xFF059669),
          Color(0xFF10B981),
          Color(0xFF34D399),
          Color(0xFFA7F3D0),
        ], t);
      case 'solid':
        return base;
      default:
        // Height-tinted variation of base color so multiple surfaces stay visually distinct!
        final hsl = HSLColor.fromColor(base);
        final lightness = (hsl.lightness * 0.65 + t * 0.36).clamp(0.22, 0.82);
        final hue = (hsl.hue + (t - 0.5) * 28.0) % 360.0;
        return hsl
            .withHue(hue < 0 ? hue + 360 : hue)
            .withLightness(lightness)
            .toColor();
    }
  }

  static Color _ramp(List<Color> stops, double t) {
    final clamped = t.clamp(0.0, 1.0);
    final scaled = clamped * (stops.length - 1);
    final i = scaled.floor().clamp(0, stops.length - 2);
    final f = scaled - i;
    return Color.lerp(stops[i], stops[i + 1], f) ?? stops[i];
  }

  @override
  bool shouldRepaint(covariant _Quds3DViewportPainter oldDelegate) => true;
}

// ============================================================================
// Shared Compact UI Helpers
// ============================================================================

class _LegendPill extends StatelessWidget {
  const _LegendPill({
    required this.label,
    required this.color,
    required this.isDark,
  });

  final String label;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (isDark ? const Color(0xFF1E293B) : Colors.white)
            .withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: color.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingToolbar extends StatelessWidget {
  const _FloatingToolbar({
    required this.isDark,
    required this.children,
  });

  final bool isDark;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: (isDark ? const Color(0xFF1E293B) : Colors.white)
            .withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _MiniToolBtn extends StatelessWidget {
  const _MiniToolBtn({
    required this.icon,
    required this.tooltip,
    required this.isDark,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final bool isDark;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = active
        ? const Color(0xFF2563EB)
        : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155));
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFF2563EB).withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: fg),
        ),
      ),
    );
  }
}
