import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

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
    extends State<QudsInteractiveCanvasWidget> {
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

  @override
  void initState() {
    super.initState();
    _syncBoundsFromNode(force: true);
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
    final height = (_toDouble(widget.node['height']) ?? 340.0).clamp(160.0, 900.0);
    final interactive = widget.node['interactive'] != false;
    final showControls = widget.node['showControls'] != false;
    final allowTrace = widget.node['allowTrace'] != false;
    final showGrid = widget.node['showGrid'] != false;
    final showAxes = widget.node['showAxes'] != false;

    final bgColor = _parseHexColor(widget.node['bg']) ??
        (isDark ? const Color(0xFF0E1525) : const Color(0xFFFFFFFF));
    final borderColor =
        isDark ? const Color(0xFF233044) : const Color(0xFFDCE4F0);

    final rawShapes = widget.node['shapes'] is List
        ? widget.node['shapes'] as List
        : const <Object?>[];
    final rawLegend = widget.node['legend'] is List
        ? widget.node['legend'] as List
        : const <Object?>[];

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
        child: LayoutBuilder(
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
                tracePixel: _traceMode ? _tracePixel : null,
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
        ),
      ),
    );
  }
}

class _Quds2DCanvasPainter extends CustomPainter {
  const _Quds2DCanvasPainter({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.shapes,
    required this.showGrid,
    required this.showAxes,
    required this.isDark,
    required this.tracePixel,
  });

  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;
  final List<Object?> shapes;
  final bool showGrid;
  final bool showAxes;
  final bool isDark;
  final Offset? tracePixel;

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
      final minorPaint = Paint()
        ..color = isDark ? const Color(0xFF1A2538) : const Color(0xFFF1F5F9)
        ..strokeWidth = 0.8;
      final majorPaint = Paint()
        ..color = isDark ? const Color(0xFF24344D) : const Color(0xFFE2E8F0)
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
        canvas.drawLine(Offset(zeroX, 0), Offset(zeroX, size.height), axisPaint);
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
    final traceWorldX =
        tracePixel != null ? xMin + (tracePixel!.dx / size.width) * spanX : null;

    for (final raw in shapes) {
      if (raw is! Map) continue;
      final kind = '${raw['kind'] ?? raw['type'] ?? 'polyline'}';
      final color = _parseHexColor(raw['color']) ?? const Color(0xFF2563EB);
      final fill = _parseHexColor(raw['fill']);
      final strokeWidth = (_toDouble(raw['strokeWidth']) ?? 2.2).clamp(0.5, 16.0);

      switch (kind) {
        case 'polyline':
          final pts = raw['points'];
          if (pts is! List || pts.isEmpty) break;
          final paint = Paint()
            ..color = color
            ..strokeWidth = strokeWidth
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true;
          final path = Path();
          var penDown = false;
          double? prevY;
          Offset? bestTracePx;
          double? bestTraceWy;
          double bestDx = double.infinity;

          for (final p in pts) {
            if (p is! List || p.length < 2) {
              penDown = false;
              prevY = null;
              continue;
            }
            final wx = _toDouble(p[0]);
            final wy = _toDouble(p[1]);
            if (wx == null || wy == null) {
              penDown = false;
              prevY = null;
              continue;
            }
            // Break stroke across huge vertical asymptote jumps.
            if (prevY != null && (wy - prevY).abs() > spanY * 1.8) {
              penDown = false;
            }
            final px = _toPxX(wx, size);
            final py = _toPxY(wy, size);
            if (!penDown) {
              path.moveTo(px, py);
              penDown = true;
            } else {
              path.lineTo(px, py);
            }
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
          canvas.drawPath(path, paint);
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
            canvas.drawLine(
              Offset(_toPxX(x1, size), _toPxY(y1, size)),
              Offset(_toPxX(x2, size), _toPxY(y2, size)),
              Paint()
                ..color = color
                ..strokeWidth = strokeWidth
                ..strokeCap = StrokeCap.round,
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
            canvas.drawPath(path, Paint()..color = fill..style = PaintingStyle.fill);
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..strokeWidth = strokeWidth
              ..style = PaintingStyle.stroke,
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
            if (fill != null) {
              canvas.drawRect(r, Paint()..color = fill);
            }
            canvas.drawRect(
              r,
              Paint()
                ..color = color
                ..strokeWidth = strokeWidth
                ..style = PaintingStyle.stroke,
            );
          }

        case 'circle':
          final cx = _toDouble(raw['cx'] ?? raw['x']);
          final cy = _toDouble(raw['cy'] ?? raw['y']);
          if (cx != null && cy != null) {
            final pixelR = _toDouble(raw['pixelRadius']);
            final worldR = _toDouble(raw['radius'] ?? raw['r']) ?? 0.2;
            final radiusPx =
                pixelR ?? (worldR / spanX * size.width).clamp(2.0, 240.0);
            final center = Offset(_toPxX(cx, size), _toPxY(cy, size));
            if (fill != null) {
              canvas.drawCircle(center, radiusPx, Paint()..color = fill);
            }
            canvas.drawCircle(
              center,
              radiusPx,
              Paint()
                ..color = color
                ..strokeWidth = strokeWidth
                ..style = PaintingStyle.stroke,
            );
          }

        case 'text':
        case 'label':
          final tx = _toDouble(raw['x']);
          final ty = _toDouble(raw['y']);
          final txt = '${raw['text'] ?? ''}';
          if (tx != null && ty != null && txt.isNotEmpty) {
            final tp = TextPainter(
              text: TextSpan(
                text: txt,
                style: TextStyle(
                  color: color,
                  fontSize: _toDouble(raw['size']) ?? 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout();
            tp.paint(canvas, Offset(_toPxX(tx, size), _toPxY(ty, size)));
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
      final by = math.max(44.0, math.min(size.height - boxH - 28, tracePixel!.dy - boxH / 2));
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

  @override
  bool shouldRepaint(covariant _Quds2DCanvasPainter oldDelegate) => true;
}

// ============================================================================
// 2. General-Purpose Interactive 3D Mesh Viewport (`ui.viewport3d`)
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
    final height = (_toDouble(widget.node['height']) ?? 360.0).clamp(180.0, 900.0);
    final interactive = widget.node['interactive'] != false;
    final showControls = widget.node['showControls'] != false;
    final showAxes = widget.node['showAxes'] != false;
    final showBox = widget.node['showBox'] != false;

    final bgColor = _parseHexColor(widget.node['bg']) ??
        (isDark ? const Color(0xFF0C1322) : const Color(0xFFF8FAFC));
    final borderColor =
        isDark ? const Color(0xFF233044) : const Color(0xFFDCE4F0);

    final meshes = widget.node['meshes'] is List
        ? widget.node['meshes'] as List
        : const <Object?>[];
    final lines = widget.node['lines'] is List
        ? widget.node['lines'] as List
        : const <Object?>[];
    final labels = widget.node['labels'] is List
        ? widget.node['labels'] as List
        : const <Object?>[];
    final bounds = widget.node['bounds'] is Map
        ? widget.node['bounds'] as Map
        : null;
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
        isDark: isDark,
        meshes: meshes,
        lines: lines,
        labels: labels,
        bounds: bounds,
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
              if (details.pointerCount >= 2 || (details.scale - 1.0).abs() > 0.01) {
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

  _Vec3 operator -(_Vec3 o) => _Vec3(x - o.x, y - o.y, z - o.z);
  _Vec3 cross(_Vec3 o) =>
      _Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double dot(_Vec3 o) => x * o.x + y * o.y + z * o.z;
  double get length => math.sqrt(x * x + y * y + z * z);
}

class _RenderQuad {
  const _RenderQuad({
    required this.p0,
    required this.p1,
    required this.p2,
    required this.p3,
    required this.depth,
    required this.fillColor,
    required this.wireColor,
  });

  final Offset p0;
  final Offset p1;
  final Offset p2;
  final Offset p3;
  final double depth;
  final Color fillColor;
  final Color wireColor;
}

class _Quds3DViewportPainter extends CustomPainter {
  const _Quds3DViewportPainter({
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.wireframe,
    required this.showAxes,
    required this.showBox,
    required this.isDark,
    required this.meshes,
    required this.lines,
    required this.labels,
    required this.bounds,
  });

  final double yaw;
  final double pitch;
  final double zoom;
  final bool wireframe;
  final bool showAxes;
  final bool showBox;
  final bool isDark;
  final List<Object?> meshes;
  final List<Object?> lines;
  final List<Object?> labels;
  final Map<Object?, Object?>? bounds;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;

    // 1. Parse all grid vertices & compute world bounding box.
    double xMin = _toDouble(bounds?['xMin']) ?? double.infinity;
    double xMax = _toDouble(bounds?['xMax']) ?? double.negativeInfinity;
    double yMin = _toDouble(bounds?['yMin']) ?? double.infinity;
    double yMax = _toDouble(bounds?['yMax']) ?? double.negativeInfinity;
    double zMin = _toDouble(bounds?['zMin']) ?? double.infinity;
    double zMax = _toDouble(bounds?['zMax']) ?? double.negativeInfinity;

    final parsedMeshes = <(List<List<_Vec3?>>, Color, String, double, Color?)>[];

    for (final raw in meshes) {
      if (raw is! Map) continue;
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
              row.add(_Vec3(vx, vy, vz));
              if (vx < xMin) xMin = vx;
              if (vx > xMax) xMax = vx;
              if (vy < yMin) yMin = vy;
              if (vy > yMax) yMax = vy;
              if (vz < zMin) zMin = vz;
              if (vz > zMax) zMax = vz;
              continue;
            }
          }
          row.add(null);
        }
        grid.add(row);
      }
      parsedMeshes.add((
        grid,
        _parseHexColor(raw['color']) ?? const Color(0xFF2563EB),
        '${raw['palette'] ?? 'tinted'}',
        (_toDouble(raw['opacity']) ?? 0.88).clamp(0.15, 1.0),
        _parseHexColor(raw['wireColor']),
      ));
    }

    if (!xMin.isFinite || xMax <= xMin) {
      xMin = -4;
      xMax = 4;
    }
    if (!yMin.isFinite || yMax <= yMin) {
      yMin = -4;
      yMax = 4;
    }
    if (!zMin.isFinite || zMax <= zMin) {
      zMin = -2;
      zMax = 2;
    }
    // Avoid flat zero-thickness Z box.
    if ((zMax - zMin).abs() < 1e-4) {
      zMin -= 1.0;
      zMax += 1.0;
    }

    final cx = (xMin + xMax) / 2.0;
    final cy = (yMin + yMax) / 2.0;
    final cz = (zMin + zMax) / 2.0;
    final sx = 2.0 / (xMax - xMin);
    final sy = 2.0 / (yMax - yMin);
    final sz = 1.55 / (zMax - zMin);

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);

    final center = Offset(size.width / 2.0, size.height / 2.0 + 6);
    final scale = math.min(size.width, size.height) * 0.34 * zoom;
    const camDist = 4.6;

    // Normalize world (x, y, z) -> unit cube with Z as vertical up.
    _Vec3 toCamera(_Vec3 w) {
      final nx = (w.x - cx) * sx;
      final ny = (w.y - cy) * sy;
      final nz = (w.z - cz) * sz;
      // Rotate around vertical Z axis by yaw
      final rx = nx * cosY - ny * sinY;
      final ry = nx * sinY + ny * cosY;
      // Tilt by pitch (bring Z up onto screen -Y)
      final camY = nz * cosP - ry * sinP;
      final camZ = ry * cosP + nz * sinP;
      return _Vec3(rx, camY, camZ);
    }

    Offset project(_Vec3 cam) {
      final persp = camDist / math.max(0.8, camDist - cam.z);
      return Offset(
        center.dx + cam.x * scale * persp,
        center.dy - cam.y * scale * persp,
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
            .withValues(alpha: 0.7)
        ..strokeWidth = 1.0;
      const edges = [
        [0, 1], [1, 2], [2, 3], [3, 0],
        [4, 5], [5, 6], [6, 7], [7, 4],
        [0, 4], [1, 5], [2, 6], [3, 7],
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
            ..strokeWidth = 1.8,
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
      drawAxis(_Vec3(xMin, oy, oz), _Vec3(xMax, oy, oz), const Color(0xFFEF4444), 'X');
      drawAxis(_Vec3(ox, yMin, oz), _Vec3(ox, yMax, oz), const Color(0xFF10B981), 'Y');
      drawAxis(_Vec3(ox, oy, zMin), _Vec3(ox, oy, zMax), const Color(0xFF2563EB), 'Z');
    }

    // 4. Collect all quads across ALL meshes for unified depth sorting
    const lightDir = _Vec3(0.42, 0.72, 0.55);
    final quads = <_RenderQuad>[];

    for (final m in parsedMeshes) {
      final grid = m.$1;
      final baseColor = m.$2;
      final palette = m.$3;
      final opacity = m.$4;
      final customWire = m.$5;

      for (var r = 0; r < grid.length - 1; r++) {
        final rowA = grid[r];
        final rowB = grid[r + 1];
        final cols = math.min(rowA.length, rowB.length);
        for (var c = 0; c < cols - 1; c++) {
          final w0 = rowA[c];
          final w1 = rowA[c + 1];
          final w2 = rowB[c + 1];
          final w3 = rowB[c];
          if (w0 == null || w1 == null || w2 == null || w3 == null) continue;

          final c0 = toCamera(w0);
          final c1 = toCamera(w1);
          final c2 = toCamera(w2);
          final c3 = toCamera(w3);

          final avgDepth = (c0.z + c1.z + c2.z + c3.z) * 0.25;
          final avgZNorm =
              (((w0.z + w1.z + w2.z + w3.z) * 0.25) - zMin) / (zMax - zMin);

          // Surface normal in camera space for smooth Lambert shading
          final n = (c1 - c0).cross(c3 - c0);
          final nLen = n.length;
          final ndotl = nLen > 1e-6 ? (n.dot(lightDir) / nLen).abs() : 0.6;
          final shade = (0.42 + 0.58 * ndotl).clamp(0.32, 1.0);

          final rawColor = _samplePalette(palette, baseColor, avgZNorm.clamp(0.0, 1.0));
          final litColor = Color.fromARGB(
            (opacity * 255).round().clamp(30, 255),
            ((rawColor.r * 255.0) * shade).round().clamp(0, 255),
            ((rawColor.g * 255.0) * shade).round().clamp(0, 255),
            ((rawColor.b * 255.0) * shade).round().clamp(0, 255),
          );
          final wireCol = customWire ??
              (wireframe
                  ? rawColor
                  : rawColor.withValues(alpha: isDark ? 0.45 : 0.32));

          quads.add(_RenderQuad(
            p0: project(c0),
            p1: project(c1),
            p2: project(c2),
            p3: project(c3),
            depth: avgDepth,
            fillColor: litColor,
            wireColor: wireCol,
          ));
        }
      }
    }

    // Painter's algorithm: far -> near
    quads.sort((a, b) => a.depth.compareTo(b.depth));

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final wirePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = wireframe ? 1.15 : 0.65;

    for (final q in quads) {
      final path = Path()
        ..moveTo(q.p0.dx, q.p0.dy)
        ..lineTo(q.p1.dx, q.p1.dy)
        ..lineTo(q.p2.dx, q.p2.dy)
        ..lineTo(q.p3.dx, q.p3.dy)
        ..close();
      if (!wireframe) {
        fillPaint.color = q.fillColor;
        canvas.drawPath(path, fillPaint);
      }
      wirePaint.color = q.wireColor;
      canvas.drawPath(path, wirePaint);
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
      if (ax == null || ay == null || az == null || bx == null || by == null || bz == null) {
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
