import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'viz_widgets.dart' show QudsLineStyleSettings;

// ---------------------------------------------------------------------------
// Shared Theme & Color Parsing Utilities
// ---------------------------------------------------------------------------

class _ResolvedChartPalette {
  const _ResolvedChartPalette({
    required this.bg,
    required this.plotBg,
    required this.grid,
    required this.axis,
    required this.text,
    required this.title,
    required this.muted,
    required this.isDarkSurface,
    required this.neonBoost,
  });

  final Color bg;
  final Color plotBg;
  final Color grid;
  final Color axis;
  final Color text;
  final Color title;
  final Color muted;
  final bool isDarkSurface;
  final bool neonBoost;
}

Color _hexColor(String? raw, Color fallback) {
  if (raw == null || raw.isEmpty) return fallback;
  final cleaned = raw.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final v = int.tryParse('FF$cleaned', radix: 16);
    if (v != null) return Color(v);
  } else if (cleaned.length == 8) {
    final v = int.tryParse(cleaned, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

_ResolvedChartPalette _resolveTheme({
  required String theme,
  required bool appIsDark,
  String? background,
  String? plotBackground,
  String? gridColor,
  String? axisColor,
  String? textColor,
  String? titleColor,
}) {
  late _ResolvedChartPalette base;
  switch (theme) {
    case 'light':
      base = const _ResolvedChartPalette(
        bg: Color(0xFFFFFFFF),
        plotBg: Color(0xFFF8FAFC),
        grid: Color(0xFFE2E8F0),
        axis: Color(0xFF94A3B8),
        text: Color(0xFF334155),
        title: Color(0xFF0F172A),
        muted: Color(0xFF64748B),
        isDarkSurface: false,
        neonBoost: false,
      );
    case 'paper':
      base = const _ResolvedChartPalette(
        bg: Color(0xFFFFFDF7),
        plotBg: Color(0xFFFFFFFF),
        grid: Color(0xFFE7E5E4),
        axis: Color(0xFF57534E),
        text: Color(0xFF292524),
        title: Color(0xFF1C1917),
        muted: Color(0xFF78716C),
        isDarkSurface: false,
        neonBoost: false,
      );
    case 'scientific':
      base = const _ResolvedChartPalette(
        bg: Color(0xFFF8FAFC),
        plotBg: Color(0xFFFFFFFF),
        grid: Color(0xFFCBD5E1),
        axis: Color(0xFF334155),
        text: Color(0xFF1E293B),
        title: Color(0xFF0F172A),
        muted: Color(0xFF475569),
        isDarkSurface: false,
        neonBoost: false,
      );
    case 'midnight':
      base = const _ResolvedChartPalette(
        bg: Color(0xFF070B19),
        plotBg: Color(0xFF0D1428),
        grid: Color(0xFF1E293B),
        axis: Color(0xFF475569),
        text: Color(0xFFCBD5E1),
        title: Color(0xFFF8FAFC),
        muted: Color(0xFF94A3B8),
        isDarkSurface: true,
        neonBoost: true,
      );
    case 'neon':
      base = const _ResolvedChartPalette(
        bg: Color(0xFF05050A),
        plotBg: Color(0xFF0B0A18),
        grid: Color(0xFF231D42),
        axis: Color(0xFF5B4B9E),
        text: Color(0xFFE2E8F0),
        title: Color(0xFFFFFFFF),
        muted: Color(0xFFA78BFA),
        isDarkSurface: true,
        neonBoost: true,
      );
    case 'ocean':
      base = const _ResolvedChartPalette(
        bg: Color(0xFF041C2C),
        plotBg: Color(0xFF07273C),
        grid: Color(0xFF0E415C),
        axis: Color(0xFF38BDF8),
        text: Color(0xFFBAE6FD),
        title: Color(0xFFF0F9FF),
        muted: Color(0xFF7DD3FC),
        isDarkSurface: true,
        neonBoost: true,
      );
    case 'dark':
      base = const _ResolvedChartPalette(
        bg: Color(0xFF0B1120),
        plotBg: Color(0xFF0F172A),
        grid: Color(0xFF1E293B),
        axis: Color(0xFF475569),
        text: Color(0xFFCBD5E1),
        title: Color(0xFFF8FAFC),
        muted: Color(0xFF94A3B8),
        isDarkSurface: true,
        neonBoost: false,
      );
    default:
      base = appIsDark
          ? const _ResolvedChartPalette(
              bg: Color(0xFF0B1120),
              plotBg: Color(0xFF0F172A),
              grid: Color(0xFF1E293B),
              axis: Color(0xFF475569),
              text: Color(0xFFCBD5E1),
              title: Color(0xFFF8FAFC),
              muted: Color(0xFF94A3B8),
              isDarkSurface: true,
              neonBoost: false,
            )
          : const _ResolvedChartPalette(
              bg: Color(0xFFFFFFFF),
              plotBg: Color(0xFFF8FAFC),
              grid: Color(0xFFE2E8F0),
              axis: Color(0xFF94A3B8),
              text: Color(0xFF334155),
              title: Color(0xFF0F172A),
              muted: Color(0xFF64748B),
              isDarkSurface: false,
              neonBoost: false,
            );
  }
  return _ResolvedChartPalette(
    bg: _hexColor(background, base.bg),
    plotBg: _hexColor(plotBackground, base.plotBg),
    grid: _hexColor(gridColor, base.grid),
    axis: _hexColor(axisColor, base.axis),
    text: _hexColor(textColor, base.text),
    title: _hexColor(titleColor, base.title),
    muted: base.muted,
    isDarkSurface: base.isDarkSurface,
    neonBoost: base.neonBoost,
  );
}

Color _sampleColorMap(String mapName, double t) {
  final v = t.clamp(0.0, 1.0);
  int r, g, b;
  switch (mapName) {
    case 'plasma':
      r = (50 + 205 * v).round();
      g = (20 + 185 * math.sin(v * math.pi * 0.85)).round();
      b = (175 * (1 - v) + 45).round();
    case 'inferno':
      r = (15 + 240 * math.pow(v, 0.7)).round();
      g = (10 + 230 * math.pow(v, 1.6)).round();
      b = (60 + 110 * math.sin(v * math.pi) - 40 * v).round();
    case 'turbo':
      r = (34 + 221 * math.sin(v * math.pi * 0.92)).round();
      g = (50 + 205 * math.sin(v * math.pi)).round();
      b = (230 * (1 - v) + 25).round();
    case 'coolwarm':
      r = (59 + 185 * v).round();
      g = (110 + 125 * math.sin(v * math.pi)).round();
      b = (225 - 170 * v).round();
    case 'ocean':
      r = (8 + 80 * math.pow(v, 1.8)).round();
      g = (55 + 175 * v).round();
      b = (120 + 135 * math.pow(v, 0.6)).round();
    case 'emerald':
      r = (16 + 110 * v).round();
      g = (90 + 150 * v).round();
      b = (95 + 75 * (1 - v)).round();
    case 'sunset':
      r = (95 + 160 * math.pow(v, 0.65)).round();
      g = (35 + 185 * math.pow(v, 1.2)).round();
      b = (135 * (1 - v) + 40).round();
    case 'neon':
      r = (20 + 230 * math.pow(v, 1.3)).round();
      g = (210 * math.sin(v * math.pi * 0.9) + 40).round();
      b = (255 - 120 * v).round();
    default: // viridis
      r = (68 + 185 * math.pow(v, 1.6)).round();
      g = (30 + 200 * math.pow(v, 0.75)).round();
      b = (110 + 100 * math.sin(v * math.pi) - 65 * v).round();
  }
  return Color.fromARGB(255, r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255));
}

String _fmtNum(double v) {
  if (!v.isFinite) return '0';
  final av = v.abs();
  if (av >= 1e6) return '${(v / 1e6).toStringAsFixed(1)}M';
  if (av >= 1e4) return '${(v / 1e3).toStringAsFixed(1)}K';
  if ((v - v.roundToDouble()).abs() < 1e-6 && av < 1e5) {
    return v.round().toString();
  }
  if (av < 10) return v.toStringAsFixed(2);
  return v.toStringAsFixed(1);
}

Path _buildCubicPath(List<Offset> pts, {bool smooth = true}) {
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

  var isMonotonicX = true;
  for (var i = 0; i < n - 1; i++) {
    if (pts[i + 1].dx - pts[i].dx <= 1e-4) {
      isMonotonicX = false;
      break;
    }
  }

  // Centripetal Catmull-Rom (alpha = 0.5): C1 smooth across analytic crests/troughs,
  // cusp/loop-free on parametric paths, with monotonic-X & flat-plateau guards.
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

    if (isMonotonicX) {
      // Never bend backwards horizontally for y = f(x) functions
      final minX = p1.dx;
      final maxX = p2.dx;
      var c1x = cp1.dx.clamp(minX, maxX);
      var c2x = cp2.dx.clamp(minX, maxX);
      var c1y = cp1.dy;
      var c2y = cp2.dy;
      // Flat plateau guard: keep strictly flat segments free of ringing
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

void _drawDashedPath(
  Canvas canvas,
  Path source,
  Paint paint, {
  required String dashStyle,
}) {
  if (dashStyle == 'solid') {
    canvas.drawPath(source, paint);
    return;
  }
  final dashLen = dashStyle == 'dotted' ? 2.5 : 8.0;
  final gapLen = dashStyle == 'dotted' ? 4.5 : 5.0;
  for (final metric in source.computeMetrics()) {
    var dist = 0.0;
    while (dist < metric.length) {
      final next = math.min(dist + dashLen, metric.length);
      canvas.drawPath(metric.extractPath(dist, next), paint);
      dist = next + gapLen;
    }
  }
}

void _drawMarker(
  Canvas canvas,
  Offset c,
  String shape,
  double radius,
  Color fill,
  Color border,
) {
  if (shape == 'none') return;
  final fillPaint = Paint()
    ..color = fill
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  final strokePaint = Paint()
    ..color = border
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..isAntiAlias = true;

  switch (shape) {
    case 'ring':
      canvas.drawCircle(c, radius, Paint()..color = border);
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..color = fill
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    case 'square':
      final rect =
          Rect.fromCenter(center: c, width: radius * 1.9, height: radius * 1.9);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)), fillPaint);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)), strokePaint);
    case 'diamond':
      final p = Path()
        ..moveTo(c.dx, c.dy - radius * 1.25)
        ..lineTo(c.dx + radius * 1.25, c.dy)
        ..lineTo(c.dx, c.dy + radius * 1.25)
        ..lineTo(c.dx - radius * 1.25, c.dy)
        ..close();
      canvas.drawPath(p, fillPaint);
      canvas.drawPath(p, strokePaint);
    case 'triangle':
      final p = Path()
        ..moveTo(c.dx, c.dy - radius * 1.25)
        ..lineTo(c.dx + radius * 1.2, c.dy + radius * 0.95)
        ..lineTo(c.dx - radius * 1.2, c.dy + radius * 0.95)
        ..close();
      canvas.drawPath(p, fillPaint);
      canvas.drawPath(p, strokePaint);
    case 'star':
      final p = Path();
      for (var i = 0; i < 10; i++) {
        final r = i.isEven ? radius * 1.35 : radius * 0.58;
        final a = -math.pi / 2 + i * math.pi / 5;
        final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
        if (i == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      p.close();
      canvas.drawPath(p, fillPaint);
      canvas.drawPath(p, strokePaint);
    default: // circle
      canvas.drawCircle(c, radius, fillPaint);
      canvas.drawCircle(c, radius, strokePaint);
  }
}

void _paintText(
  Canvas canvas,
  String text,
  Offset pos, {
  required Color color,
  double fontSize = 11,
  FontWeight weight = FontWeight.w500,
  TextAlign align = TextAlign.left,
  double maxWidth = 220,
  bool centerX = false,
  bool centerY = false,
  bool rightAlign = false,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: weight,
        fontFamily: 'IBMPlexSansArabic',
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.rtl,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);
  var dx = pos.dx;
  var dy = pos.dy;
  if (centerX) dx -= tp.width / 2;
  if (rightAlign) dx -= tp.width;
  if (centerY) dy -= tp.height / 2;
  tp.paint(canvas, Offset(dx, dy));
}

// ---------------------------------------------------------------------------
// 1. High-Craft Customizable 2D Chart Canvas (Static OR Interactive / Animated)
// ---------------------------------------------------------------------------

class QudsProChart2DCanvas extends StatefulWidget {
  const QudsProChart2DCanvas({
    super.key,
    required this.plot,
    required this.isDark,
    this.lineStyle = const QudsLineStyleSettings(),
  });

  final QudsPlot2DOutput plot;
  final bool isDark;
  final QudsLineStyleSettings lineStyle;

  @override
  State<QudsProChart2DCanvas> createState() => _QudsProChart2DCanvasState();
}

class _QudsProChart2DCanvasState extends State<QudsProChart2DCanvas>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;
  double _zoom = 1.0;
  double _baseZoom = 1.0;
  Offset _panFrac = Offset.zero;
  Offset? _pointerPos;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration:
          Duration(milliseconds: widget.plot.style.animateMs.clamp(200, 5000)),
      value: widget.plot.style.animate ? 0.0 : 1.0,
    );
    if (widget.plot.style.animate) {
      _animCtrl.forward();
    }
  }

  @override
  void didUpdateWidget(covariant QudsProChart2DCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newStyle = widget.plot.style;
    final oldStyle = oldWidget.plot.style;
    if (newStyle.animateMs != oldStyle.animateMs) {
      _animCtrl.duration =
          Duration(milliseconds: newStyle.animateMs.clamp(200, 5000));
    }
    final isFrameLoop = widget.plot.animation != null;
    if (newStyle.animate && !oldStyle.animate && !isFrameLoop) {
      _animCtrl.forward(from: 0.0);
    } else if (!newStyle.animate && _animCtrl.value < 1.0) {
      _animCtrl.value = 1.0;
    } else if (newStyle.animate &&
        !isFrameLoop &&
        (oldWidget.plot.title != widget.plot.title ||
            oldWidget.plot.series.length != widget.plot.series.length)) {
      _animCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  void _replay() {
    _animCtrl.duration =
        Duration(milliseconds: widget.plot.style.animateMs.clamp(200, 5000));
    _animCtrl.forward(from: 0.0);
  }

  void _resetView() {
    setState(() {
      _zoom = 1.0;
      _panFrac = Offset.zero;
      _pointerPos = null;
    });
  }

  bool get _isRadial =>
      widget.plot.series.isNotEmpty &&
      (widget.plot.series.first.kind == 'pie' ||
          widget.plot.series.first.kind == 'donut' ||
          widget.plot.series.first.kind == 'radar');

  @override
  Widget build(BuildContext context) {
    final style = widget.plot.style;
    final palette = _resolveTheme(
      theme: style.theme,
      appIsDark: widget.isDark,
      background: style.background,
      plotBackground: style.plotBackground,
      gridColor: style.gridColor,
      axisColor: style.axisColor,
      textColor: style.textColor,
      titleColor: style.titleColor,
    );

    Widget paintArea = AnimatedBuilder(
      animation: _animCtrl,
      builder: (context, _) {
        final t = style.animate
            ? Curves.easeOutCubic.transform(_animCtrl.value)
            : 1.0;
        return CustomPaint(
          key: const Key('quds_plot_canvas'),
          painter: _ProChart2DPainter(
            plot: widget.plot,
            palette: palette,
            lineStyle: widget.lineStyle,
            progress: t,
            zoom: _zoom,
            panFrac: _panFrac,
            pointerPos: style.interactive ? _pointerPos : null,
          ),
          child: const SizedBox.expand(),
        );
      },
    );

    if (style.interactive) {
      paintArea = Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && !_isRadial) {
            final factor = event.scrollDelta.dy > 0 ? 0.9 : 1.12;
            setState(() {
              _zoom = (_zoom * factor).clamp(1.0, 8.0);
              if (_zoom <= 1.01) _panFrac = Offset.zero;
            });
          }
        },
        onPointerHover: (e) {
          if (style.showCrosshair) {
            setState(() => _pointerPos = e.localPosition);
          }
        },
        child: MouseRegion(
          onExit: (_) => setState(() => _pointerPos = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              if (style.showCrosshair) {
                setState(() => _pointerPos = d.localPosition);
              }
            },
            onDoubleTap: _resetView,
            onScaleStart: (d) {
              _baseZoom = _zoom;
              if (style.showCrosshair) {
                setState(() => _pointerPos = d.localFocalPoint);
              }
            },
            onScaleUpdate: (d) {
              setState(() {
                if (style.showCrosshair) _pointerPos = d.localFocalPoint;
                if (!_isRadial) {
                  if ((d.scale - 1.0).abs() > 0.01) {
                    _zoom = (_baseZoom * d.scale).clamp(1.0, 8.0);
                  }
                  if (_zoom > 1.01) {
                    _panFrac = Offset(
                      (_panFrac.dx + d.focalPointDelta.dx / 320.0)
                          .clamp(-0.9, 0.9),
                      (_panFrac.dy + d.focalPointDelta.dy / 220.0)
                          .clamp(-0.9, 0.9),
                    );
                  }
                }
              });
            },
            child: paintArea,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(style.borderRadius),
        border: Border.all(
          color: palette.axis.withValues(alpha: 0.35),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          paintArea,
          Positioned(
            top: 8,
            left: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ChartBadge(
                  text: style.interactive ? '2D · تفاعلي' : '2D · ثابت',
                  isDark: palette.isDarkSurface,
                  icon: style.interactive
                      ? Icons.touch_app_rounded
                      : Icons.lock_outline_rounded,
                ),
                if (style.animate) ...[
                  const SizedBox(width: 4),
                  _ChartMiniBtn(
                    key: const Key('btn_chart2d_replay'),
                    tooltip: 'إعادة حركة الرسم',
                    icon: Icons.replay_rounded,
                    isDark: palette.isDarkSurface,
                    onTap: _replay,
                  ),
                ],
                if (style.interactive && !_isRadial) ...[
                  const SizedBox(width: 4),
                  _ChartMiniBtn(
                    tooltip: 'تكبير',
                    icon: Icons.add_rounded,
                    isDark: palette.isDarkSurface,
                    onTap: () =>
                        setState(() => _zoom = (_zoom * 1.25).clamp(1.0, 8.0)),
                  ),
                  const SizedBox(width: 3),
                  _ChartMiniBtn(
                    tooltip: 'تصغير',
                    icon: Icons.remove_rounded,
                    isDark: palette.isDarkSurface,
                    onTap: () => setState(() {
                      _zoom = (_zoom / 1.25).clamp(1.0, 8.0);
                      if (_zoom <= 1.01) _panFrac = Offset.zero;
                    }),
                  ),
                  if (_zoom > 1.02 || _pointerPos != null) ...[
                    const SizedBox(width: 3),
                    _ChartMiniBtn(
                      tooltip: 'إعادة ضبط',
                      icon: Icons.center_focus_strong_rounded,
                      isDark: palette.isDarkSurface,
                      onTap: _resetView,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProChart2DPainter extends CustomPainter {
  const _ProChart2DPainter({
    required this.plot,
    required this.palette,
    required this.lineStyle,
    required this.progress,
    required this.zoom,
    required this.panFrac,
    required this.pointerPos,
  });

  final QudsPlot2DOutput plot;
  final _ResolvedChartPalette palette;
  final QudsLineStyleSettings lineStyle;
  final double progress;
  final double zoom;
  final Offset panFrac;
  final Offset? pointerPos;

  @override
  void paint(Canvas canvas, Size size) {
    final style = plot.style;
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.bg);

    var topOffset = 12.0;
    if (plot.title != null && plot.title!.isNotEmpty) {
      _paintText(
        canvas,
        plot.title!,
        Offset(size.width - 14, topOffset),
        color: palette.title,
        fontSize: style.titleSize,
        weight: FontWeight.w700,
        rightAlign: true,
        maxWidth: math.max(size.width - 135, 80),
      );
      topOffset += style.titleSize + 6;
    }
    if (plot.subtitle != null && plot.subtitle!.isNotEmpty) {
      _paintText(
        canvas,
        plot.subtitle!,
        Offset(size.width - 14, topOffset - 2),
        color: palette.muted,
        fontSize: style.fontSize,
        rightAlign: true,
        maxWidth: math.max(size.width - 135, 80),
      );
      topOffset += style.fontSize + 6;
    }

    if (plot.series.isEmpty) return;

    final firstKind = plot.series.first.kind;
    if (firstKind == 'pie' || firstKind == 'donut') {
      _paintPieOrDonut(canvas, size, topOffset);
      return;
    }
    if (firstKind == 'radar') {
      _paintRadar(canvas, size, topOffset);
      return;
    }

    // Legend strip at top
    final namedSeries = [
      for (final s in plot.series)
        if (s.name.isNotEmpty) s,
    ];
    final showTopLegend = plot.showLegend &&
        style.legendPosition != 'none' &&
        style.legendPosition != 'bottom' &&
        namedSeries.isNotEmpty;
    final showBottomLegend = plot.showLegend &&
        style.legendPosition == 'bottom' &&
        namedSeries.isNotEmpty;

    if (showTopLegend) {
      _paintLegendRow(canvas, size, topOffset + 2, namedSeries);
      topOffset += 22;
    }

    final padL = (plot.yLabel != null && plot.yLabel!.isNotEmpty) ? 62.0 : 50.0;
    const padR = 18.0;
    final padT = math.max(topOffset + 8, 42.0);
    final padB =
        (plot.xLabel != null && plot.xLabel!.isNotEmpty ? 46.0 : 32.0) +
            (showBottomLegend ? 22.0 : 0.0);
    final plotW = math.max(size.width - padL - padR, 40.0);
    final plotH = math.max(size.height - padT - padB, 40.0);
    final plotRect = Rect.fromLTWH(padL, padT, plotW, plotH);

    // Plot area background
    canvas.drawRRect(
      RRect.fromRectAndRadius(plotRect, const Radius.circular(8)),
      Paint()..color = palette.plotBg,
    );

    // Compute bounds
    var minX = style.xMin ?? double.infinity;
    var maxX = style.xMax ?? double.negativeInfinity;
    var minY = style.yMin ?? double.infinity;
    var maxY = style.yMax ?? double.negativeInfinity;
    final hasBar = plot.series.any((s) => s.kind == 'bar');

    for (final s in plot.series) {
      if (style.xMin == null || style.xMax == null) {
        for (final x in s.xs) {
          if (x.isFinite) {
            if (style.xMin == null && x < minX) minX = x;
            if (style.xMax == null && x > maxX) maxX = x;
          }
        }
      }
      if (style.yMin == null || style.yMax == null) {
        for (final y in s.ys) {
          if (y.isFinite) {
            if (style.yMin == null && y < minY) minY = y;
            if (style.yMax == null && y > maxY) maxY = y;
          }
        }
      }
    }
    if (!minX.isFinite || !minY.isFinite) return;
    if (hasBar && style.yMin == null && minY > 0) minY = 0;
    if (hasBar && style.xMin == null) {
      minX -= 0.55;
      maxX += 0.55;
    }
    if ((maxX - minX).abs() < 1e-9) {
      minX -= 1;
      maxX += 1;
    }
    if ((maxY - minY).abs() < 1e-9) {
      minY -= 1;
      maxY += 1;
    } else if (style.yMax == null) {
      maxY += (maxY - minY) * 0.08;
      if (!hasBar && style.yMin == null) {
        minY -= (maxY - minY) * 0.05;
      }
    }

    // Apply zoom & pan
    final spanX = (maxX - minX) / zoom;
    final spanY = (maxY - minY) / zoom;
    final midX = (minX + maxX) * 0.5 - panFrac.dx * (maxX - minX) * 0.5;
    final midY = (minY + maxY) * 0.5 + panFrac.dy * (maxY - minY) * 0.5;
    final vMinX = midX - spanX * 0.5;
    final vMaxX = midX + spanX * 0.5;
    final vMinY = midY - spanY * 0.5;
    final vMaxY = midY + spanY * 0.5;

    double sx(double x) =>
        plotRect.left + ((x - vMinX) / (vMaxX - vMinX)) * plotW;
    double sy(double y) =>
        plotRect.bottom - ((y - vMinY) / (vMaxY - vMinY)) * plotH;

    // Grid & ticks
    final xTicks = style.xTicks.clamp(2, 10);
    final yTicks = style.yTicks.clamp(2, 10);
    final gridPaint = Paint()
      ..color = palette.grid
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    for (var i = 0; i <= yTicks; i++) {
      final frac = i / yTicks;
      final gy = plotRect.bottom - frac * plotH;
      final val = vMinY + frac * (vMaxY - vMinY);
      if (plot.showGrid && style.gridStyle != 'none' && i > 0 && i < yTicks) {
        final p = Path()
          ..moveTo(plotRect.left, gy)
          ..lineTo(plotRect.right, gy);
        _drawDashedPath(canvas, p, gridPaint, dashStyle: style.gridStyle);
      }
      _paintText(
        canvas,
        _fmtNum(val),
        Offset(plotRect.left - 6, gy),
        color: palette.muted,
        fontSize: style.fontSize - 1,
        rightAlign: true,
        centerY: true,
        maxWidth: 46,
      );
    }

    // Category labels if bar chart has labels
    final catSeries = plot.series.where((s) => s.labels.isNotEmpty).toList();
    if (catSeries.isNotEmpty && zoom <= 1.05) {
      final s0 = catSeries.first;
      for (var i = 0; i < s0.labels.length && i < s0.xs.length; i++) {
        final gx = sx(s0.xs[i]);
        if (gx < plotRect.left - 10 || gx > plotRect.right + 10) continue;
        _paintText(
          canvas,
          s0.labels[i],
          Offset(gx, plotRect.bottom + 6),
          color: palette.text,
          fontSize: style.fontSize - 0.5,
          centerX: true,
          maxWidth: plotW / math.max(s0.labels.length, 1) + 8,
        );
      }
    } else {
      for (var i = 0; i <= xTicks; i++) {
        final frac = i / xTicks;
        final gx = plotRect.left + frac * plotW;
        final val = vMinX + frac * (vMaxX - vMinX);
        if (plot.showGrid && style.gridStyle != 'none' && i > 0 && i < xTicks) {
          final p = Path()
            ..moveTo(gx, plotRect.top)
            ..lineTo(gx, plotRect.bottom);
          _drawDashedPath(canvas, p, gridPaint, dashStyle: style.gridStyle);
        }
        _paintText(
          canvas,
          _fmtNum(val),
          Offset(gx, plotRect.bottom + 6),
          color: palette.muted,
          fontSize: style.fontSize - 1,
          centerX: true,
          maxWidth: 56,
        );
      }
    }

    // Axis border
    canvas.drawRRect(
      RRect.fromRectAndRadius(plotRect, const Radius.circular(8)),
      Paint()
        ..color = palette.axis.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    // Zero baseline if visible
    if (vMinY < 0 && vMaxY > 0) {
      final y0 = sy(0);
      canvas.drawLine(
        Offset(plotRect.left, y0),
        Offset(plotRect.right, y0),
        Paint()
          ..color = palette.axis.withValues(alpha: 0.55)
          ..strokeWidth = 1.2,
      );
    }

    // Clip to plot area for data rendering
    canvas.save();
    canvas
        .clipRRect(RRect.fromRectAndRadius(plotRect, const Radius.circular(8)));

    // 1. Bar series (grouped)
    final barSeries = [
      for (final s in plot.series)
        if (s.kind == 'bar') s,
    ];
    if (barSeries.isNotEmpty) {
      final groupCount = barSeries.length;
      final baseY = sy(vMinY < 0 && vMaxY > 0 ? 0.0 : vMinY);
      final nMax = barSeries.map((s) => s.xs.length).reduce(math.max);
      final slotW = (plotW / math.max(nMax, 1)) * 0.74;
      final barW = (slotW / groupCount).clamp(6.0, 48.0);
      for (var bi = 0; bi < barSeries.length; bi++) {
        final s = barSeries[bi];
        final n = math.min(s.xs.length, s.ys.length);
        for (var i = 0; i < n; i++) {
          final stagger = style.animate
              ? ((progress * (n + 2) - i * 0.6) / 2.2).clamp(0.0, 1.0)
              : 1.0;
          final animY = vMinY + (s.ys[i] - vMinY) * stagger;
          final cx = sx(s.xs[i]) + (bi - (groupCount - 1) * 0.5) * (barW + 2);
          final by = sy(animY);
          final rect = Rect.fromLTRB(
            cx - barW / 2,
            math.min(by, baseY),
            cx + barW / 2,
            math.max(by, baseY),
          );
          final c1 = i < s.colors.length
              ? _hexColor(
                  s.colors[i], _hexColor(s.color, const Color(0xFF38BDF8)))
              : _hexColor(s.color, const Color(0xFF38BDF8));
          final c2 = s.secondaryColor != null
              ? _hexColor(s.secondaryColor, c1)
              : Color.lerp(c1, palette.plotBg, 0.35)!;
          final rRect = RRect.fromRectAndCorners(
            rect,
            topLeft: Radius.circular(s.barRadius),
            topRight: Radius.circular(s.barRadius),
          );
          canvas.drawRRect(
            rRect,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [c1, c2],
              ).createShader(rect),
          );
          if (s.showValues && stagger > 0.7) {
            _paintText(
              canvas,
              _fmtNum(s.ys[i]),
              Offset(cx, rect.top - 14),
              color: palette.text,
              fontSize: style.fontSize - 1,
              weight: FontWeight.w700,
              centerX: true,
              maxWidth: 48,
            );
          }
        }
      }
    }

    // 2. Line, Area, Step, Scatter, Bubble series
    for (final s in plot.series) {
      if (s.kind == 'bar') continue;
      final n = math.min(s.xs.length, s.ys.length);
      if (n == 0) continue;
      final baseColor = _hexColor(s.color, const Color(0xFF38BDF8));
      final pts = <Offset>[
        for (var i = 0; i < n; i++) Offset(sx(s.xs[i]), sy(s.ys[i])),
      ];

      if (s.kind == 'scatter' || s.kind == 'bubble') {
        for (var i = 0; i < n; i++) {
          final pop = style.animate
              ? ((progress * (n + 3) - i * 0.7) / 2.2).clamp(0.0, 1.0)
              : 1.0;
          if (pop <= 0.01) continue;
          final r = (i < s.sizes.length ? s.sizes[i] : s.markerSize) * pop;
          final ptColor = i < s.colors.length
              ? _hexColor(s.colors[i], baseColor)
              : baseColor;
          if (s.kind == 'bubble') {
            canvas.drawCircle(
              pts[i],
              r,
              Paint()..color = ptColor.withValues(alpha: 0.42),
            );
            canvas.drawCircle(
              pts[i],
              r,
              Paint()
                ..color = ptColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.8,
            );
          } else {
            _drawMarker(canvas, pts[i], s.marker, r, ptColor, palette.bg);
          }
          if (s.showValues && i < s.labels.length && pop > 0.8) {
            _paintText(
              canvas,
              s.labels[i],
              Offset(pts[i].dx, pts[i].dy - r - 13),
              color: palette.text,
              fontSize: style.fontSize - 1.5,
              centerX: true,
              maxWidth: 70,
            );
          }
        }
        continue;
      }

      if (n < 2) continue;

      // Build line/step path
      late Path linePath;
      if (s.kind == 'step') {
        linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (var i = 1; i < pts.length; i++) {
          linePath.lineTo(pts[i].dx, pts[i - 1].dy);
          linePath.lineTo(pts[i].dx, pts[i].dy);
        }
      } else {
        linePath = _buildCubicPath(pts, smooth: s.smooth);
      }

      // Draw-on left-to-right clip for reveal animation
      final revealRight =
          plotRect.left + plotRect.width * (style.animate ? progress : 1.0);
      canvas.save();
      if (style.animate && progress < 0.999) {
        canvas.clipRect(
          Rect.fromLTRB(
              plotRect.left, plotRect.top, revealRight, plotRect.bottom),
        );
      }

      // Area gradient fill
      if (s.kind == 'area' || s.fillArea) {
        final fillPath = Path.from(linePath)
          ..lineTo(pts.last.dx, plotRect.bottom)
          ..lineTo(pts.first.dx, plotRect.bottom)
          ..close();
        final topCol =
            baseColor.withValues(alpha: s.fillOpacity.clamp(0.05, 0.85));
        final botCol = (s.secondaryColor != null
                ? _hexColor(s.secondaryColor, baseColor)
                : baseColor)
            .withValues(alpha: 0.02);
        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [topCol, botCol],
            ).createShader(plotRect),
        );
      }

      final strokeW = (s.strokeWidth * lineStyle.strokeScale).clamp(0.8, 7.0);
      final glowAlpha = palette.neonBoost
          ? 0.36
          : (lineStyle.glowIntensity > 0.05
              ? 0.25 * lineStyle.glowIntensity
              : 0.0);
      if (glowAlpha > 0.02) {
        _drawDashedPath(
          canvas,
          linePath,
          Paint()
            ..color = baseColor.withValues(alpha: glowAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeW * 2.2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
          dashStyle: s.dash,
        );
      }

      _drawDashedPath(
        canvas,
        linePath,
        Paint()
          ..isAntiAlias = lineStyle.antiAlias
          ..color = baseColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
        dashStyle: s.dash,
      );

      if (s.marker != 'none') {
        final stride = math.max(1, (pts.length / 28).ceil());
        for (var i = 0; i < pts.length; i += stride) {
          _drawMarker(
              canvas, pts[i], s.marker, s.markerSize, baseColor, palette.bg);
        }
      }
      canvas.restore();
    }

    // 3. Annotations (hline, vline, callout)
    for (final a in plot.annotations) {
      final col = _hexColor(a.color, const Color(0xFFF59E0B));
      final pPaint = Paint()
        ..color = col
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      if (a.kind == 'hline' && a.y != null) {
        final gy = sy(a.y!);
        if (gy >= plotRect.top && gy <= plotRect.bottom) {
          final path = Path()
            ..moveTo(plotRect.left, gy)
            ..lineTo(plotRect.right, gy);
          _drawDashedPath(
            canvas,
            path,
            pPaint,
            dashStyle: a.dashed ? 'dashed' : 'solid',
          );
          if (a.text.isNotEmpty) {
            _paintBadgePill(
                canvas, Offset(plotRect.left + 8, gy - 18), a.text, col);
          }
        }
      } else if (a.kind == 'vline' && a.x != null) {
        final gx = sx(a.x!);
        if (gx >= plotRect.left && gx <= plotRect.right) {
          final path = Path()
            ..moveTo(gx, plotRect.top)
            ..lineTo(gx, plotRect.bottom);
          _drawDashedPath(
            canvas,
            path,
            pPaint,
            dashStyle: a.dashed ? 'dashed' : 'solid',
          );
          if (a.text.isNotEmpty) {
            _paintBadgePill(
                canvas, Offset(gx + 6, plotRect.top + 8), a.text, col);
          }
        }
      } else if (a.kind == 'callout' && a.x != null && a.y != null) {
        final pt = Offset(sx(a.x!), sy(a.y!));
        if (plotRect.contains(pt)) {
          canvas.drawCircle(pt, 5.5, Paint()..color = col);
          canvas.drawCircle(
              pt, 9.5, Paint()..color = col.withValues(alpha: 0.28));
          if (a.text.isNotEmpty) {
            _paintBadgePill(
              canvas,
              Offset(
                (pt.dx - 28).clamp(plotRect.left + 4, plotRect.right - 90),
                (pt.dy - 26).clamp(plotRect.top + 4, plotRect.bottom - 22),
              ),
              a.text,
              col,
            );
          }
        }
      }
    }

    // 4. Interactive Crosshair & Smart Tooltip
    if (pointerPos != null && plotRect.contains(pointerPos!)) {
      final px = pointerPos!.dx;
      final py = pointerPos!.dy;
      final chPaint = Paint()
        ..color = palette.axis.withValues(alpha: 0.7)
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;
      _drawDashedPath(
        canvas,
        Path()
          ..moveTo(px, plotRect.top)
          ..lineTo(px, plotRect.bottom),
        chPaint,
        dashStyle: 'dashed',
      );
      _drawDashedPath(
        canvas,
        Path()
          ..moveTo(plotRect.left, py)
          ..lineTo(plotRect.right, py),
        chPaint,
        dashStyle: 'dotted',
      );

      final dataX = vMinX + ((px - plotRect.left) / plotW) * (vMaxX - vMinX);
      final hits = <(String, String, Color)>[];
      for (final s in plot.series) {
        if (s.xs.isEmpty || s.ys.isEmpty) continue;
        var bestI = 0;
        var bestD = double.infinity;
        final n = math.min(s.xs.length, s.ys.length);
        for (var i = 0; i < n; i++) {
          final d = (s.xs[i] - dataX).abs();
          if (d < bestD) {
            bestD = d;
            bestI = i;
          }
        }
        final hx = sx(s.xs[bestI]);
        final hy = sy(s.ys[bestI]);
        final col = _hexColor(s.color, const Color(0xFF38BDF8));
        canvas.drawCircle(Offset(hx, hy), 5.0, Paint()..color = col);
        canvas.drawCircle(
          Offset(hx, hy),
          5.0,
          Paint()
            ..color = palette.bg
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
        final lbl = bestI < s.labels.length
            ? s.labels[bestI]
            : (s.name.isNotEmpty ? s.name : 'Y');
        hits.add((lbl, _fmtNum(s.ys[bestI]), col));
      }

      if (hits.isNotEmpty) {
        const boxW = 136.0;
        final boxH = 22.0 + hits.length * 16.0;
        final bx = (px + 12 + boxW > plotRect.right) ? px - boxW - 12 : px + 12;
        final by = (py - boxH * 0.5)
            .clamp(plotRect.top + 6, plotRect.bottom - boxH - 6);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, boxW, boxH),
          const Radius.circular(8),
        );
        canvas.drawRRect(
          rect,
          Paint()..color = palette.bg.withValues(alpha: 0.94),
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..color = palette.axis.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
        _paintText(
          canvas,
          'x = ${_fmtNum(dataX)}',
          Offset(bx + 8, by + 5),
          color: palette.muted,
          fontSize: 10,
          weight: FontWeight.w700,
          maxWidth: boxW - 16,
        );
        for (var i = 0; i < hits.length; i++) {
          final h = hits[i];
          final ry = by + 22.0 + i * 16.0;
          canvas.drawCircle(
              Offset(bx + 11, ry + 6), 3.5, Paint()..color = h.$3);
          _paintText(
            canvas,
            '${h.$1}: ${h.$2}',
            Offset(bx + 20, ry),
            color: palette.title,
            fontSize: 10.5,
            weight: FontWeight.w600,
            maxWidth: boxW - 26,
          );
        }
      }
    }

    canvas.restore();

    // Axis Labels
    if (plot.xLabel != null && plot.xLabel!.isNotEmpty) {
      _paintText(
        canvas,
        plot.xLabel!,
        Offset(plotRect.center.dx, plotRect.bottom + 24),
        color: palette.text,
        fontSize: style.fontSize,
        weight: FontWeight.w600,
        centerX: true,
        maxWidth: plotW,
      );
    }
    if (plot.yLabel != null && plot.yLabel!.isNotEmpty) {
      canvas.save();
      canvas.translate(14, plotRect.center.dy);
      canvas.rotate(-math.pi / 2);
      _paintText(
        canvas,
        plot.yLabel!,
        Offset.zero,
        color: palette.text,
        fontSize: style.fontSize,
        weight: FontWeight.w600,
        centerX: true,
        centerY: true,
        maxWidth: plotH,
      );
      canvas.restore();
    }

    if (showBottomLegend) {
      _paintLegendRow(canvas, size, size.height - 20, namedSeries);
    }
  }

  void _paintLegendRow(
    Canvas canvas,
    Size size,
    double y,
    List<QudsPlotSeries> namedSeries,
  ) {
    var x = size.width - 14;
    for (final s in namedSeries) {
      final tp = TextPainter(
        text: TextSpan(
          text: s.name,
          style: TextStyle(
            color: palette.text,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            fontFamily: 'IBMPlexSansArabic',
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: 110);
      final itemW = tp.width + 18;
      if (x - itemW < 10) break;
      x -= itemW;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + tp.width + 6, y + 3, 10, 8),
          const Radius.circular(3),
        ),
        Paint()..color = _hexColor(s.color, const Color(0xFF38BDF8)),
      );
      tp.paint(canvas, Offset(x, y));
      x -= 10;
    }
  }

  void _paintBadgePill(Canvas canvas, Offset pos, String text, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          fontFamily: 'IBMPlexSansArabic',
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout(maxWidth: 140);
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pos.dx, pos.dy, tp.width + 12, tp.height + 5),
      const Radius.circular(6),
    );
    canvas.drawRRect(rect, Paint()..color = palette.bg.withValues(alpha: 0.92));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    tp.paint(canvas, Offset(pos.dx + 6, pos.dy + 2.5));
  }

  void _paintPieOrDonut(Canvas canvas, Size size, double topOffset) {
    final s = plot.series.first;
    final total = s.ys.fold<double>(0.0, (a, b) => a + b.abs());
    if (total <= 0) return;

    const defaults = [
      '#38BDF8',
      '#8B5CF6',
      '#10B981',
      '#F59E0B',
      '#F43F5E',
      '#06B6D4',
      '#EC4899',
      '#A3E635',
    ];
    final availH = math.max(size.height - topOffset - 22, 80.0);
    final hasRightLegend = size.width >= 360;
    final cx = hasRightLegend ? size.width * 0.38 : size.width * 0.5;
    final cy = topOffset + availH * (hasRightLegend ? 0.50 : 0.43);
    final r = math.min(
          hasRightLegend ? size.width * 0.30 : size.width * 0.36,
          availH * 0.42,
        ) *
        (0.75 + 0.25 * progress);
    final innerR = (s.kind == 'donut' || plot.style.donutRatio > 0.05)
        ? r * (plot.style.donutRatio > 0.05 ? plot.style.donutRatio : 0.56)
        : 0.0;

    final maxSweep = math.pi * 2 * progress;
    var startAngle = -math.pi / 2;
    for (var i = 0; i < s.ys.length; i++) {
      final rawSweep = (s.ys[i].abs() / total) * math.pi * 2;
      final sweep = math.min(
          rawSweep, math.max(0.0, maxSweep - (startAngle + math.pi / 2)));
      if (sweep <= 0.001) break;
      final col = _hexColor(
        i < s.colors.length ? s.colors[i] : defaults[i % defaults.length],
        const Color(0xFF38BDF8),
      );
      final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [Color.lerp(col, Colors.white, 0.18)!, col],
        ).createShader(rect)
        ..style = PaintingStyle.fill;
      canvas.drawArc(rect, startAngle, sweep, true, paint);
      canvas.drawArc(
        rect,
        startAngle,
        sweep,
        true,
        Paint()
          ..color = palette.bg
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
      if (s.showValues && rawSweep > 0.28 && progress > 0.8) {
        final mid = startAngle + rawSweep * 0.5;
        final lr = innerR > 0 ? (r + innerR) * 0.5 : r * 0.66;
        final pct = '${((s.ys[i].abs() / total) * 100).round()}%';
        _paintText(
          canvas,
          pct,
          Offset(cx + lr * math.cos(mid), cy + lr * math.sin(mid)),
          color: Colors.white,
          fontSize: 10.5,
          weight: FontWeight.w700,
          centerX: true,
          centerY: true,
          maxWidth: 44,
        );
      }
      startAngle += rawSweep;
    }

    if (innerR > 0) {
      canvas.drawCircle(Offset(cx, cy), innerR, Paint()..color = palette.bg);
      final centerTxt = plot.style.centerText ?? _fmtNum(total);
      _paintText(
        canvas,
        centerTxt,
        Offset(cx, cy),
        color: palette.title,
        fontSize: 14,
        weight: FontWeight.w800,
        centerX: true,
        centerY: true,
        maxWidth: innerR * 1.7,
      );
    }

    // Legend
    if (plot.showLegend && plot.style.legendPosition != 'none') {
      final lx = hasRightLegend ? size.width * 0.72 : 18.0;
      var ly = hasRightLegend ? topOffset + 18.0 : cy + r + 14.0;
      for (var i = 0; i < s.ys.length; i++) {
        if (ly > size.height - 16) break;
        final col = _hexColor(
          i < s.colors.length ? s.colors[i] : defaults[i % defaults.length],
          const Color(0xFF38BDF8),
        );
        final lbl = i < s.labels.length ? s.labels[i] : 'Slice ${i + 1}';
        final pct = ((s.ys[i].abs() / total) * 100).toStringAsFixed(1);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(lx, ly + 3, 10, 10), const Radius.circular(3)),
          Paint()..color = col,
        );
        _paintText(
          canvas,
          '$lbl ($pct%)',
          Offset(lx + 16, ly),
          color: palette.text,
          fontSize: 11,
          weight: FontWeight.w600,
          maxWidth: math.max(size.width - lx - 24, 90),
        );
        ly += 20;
      }
    }
  }

  void _paintRadar(Canvas canvas, Size size, double topOffset) {
    final s0 = plot.series.first;
    final axes = s0.ys.length;
    if (axes < 3) return;

    final namedSeries = [
      for (final s in plot.series)
        if (s.name.isNotEmpty) s,
    ];
    if (plot.showLegend && namedSeries.isNotEmpty) {
      _paintLegendRow(canvas, size, topOffset + 2, namedSeries);
      topOffset += 22;
    }

    var maxV = plot.style.yMax ?? 0.0;
    if (maxV <= 0) {
      for (final s in plot.series) {
        for (final y in s.ys) {
          if (y.abs() > maxV) maxV = y.abs();
        }
      }
      if (maxV <= 0) maxV = 100;
    }

    final availH = math.max(size.height - topOffset - 22, 80.0);
    final cx = size.width * 0.5;
    final cy = topOffset + availH * 0.52;
    final radius = math.min(size.width * 0.34, availH * 0.40);

    // Web rings
    final webPaint = Paint()
      ..color = palette.grid
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (var ring = 1; ring <= 4; ring++) {
      final rr = radius * (ring / 4);
      final p = Path();
      for (var i = 0; i < axes; i++) {
        final a = -math.pi / 2 + (2 * math.pi * i / axes);
        final pt = Offset(cx + rr * math.cos(a), cy + rr * math.sin(a));
        if (i == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      p.close();
      canvas.drawPath(p, webPaint);
    }

    // Spokes & labels
    for (var i = 0; i < axes; i++) {
      final a = -math.pi / 2 + (2 * math.pi * i / axes);
      final end = Offset(cx + radius * math.cos(a), cy + radius * math.sin(a));
      canvas.drawLine(Offset(cx, cy), end, webPaint);
      final lbl = i < s0.labels.length ? s0.labels[i] : 'A${i + 1}';
      final lpos = Offset(
        cx + (radius + 18) * math.cos(a),
        cy + (radius + 14) * math.sin(a),
      );
      _paintText(
        canvas,
        lbl,
        lpos,
        color: palette.text,
        fontSize: plot.style.fontSize - 0.5,
        weight: FontWeight.w600,
        centerX: true,
        centerY: true,
        maxWidth: 80,
      );
    }

    // Radar polygons
    for (final s in plot.series) {
      final col = _hexColor(s.color, const Color(0xFF38BDF8));
      final p = Path();
      final pts = <Offset>[];
      for (var i = 0; i < axes && i < s.ys.length; i++) {
        final a = -math.pi / 2 + (2 * math.pi * i / axes);
        final rr = radius * (s.ys[i].abs() / maxV).clamp(0.0, 1.0) * progress;
        final pt = Offset(cx + rr * math.cos(a), cy + rr * math.sin(a));
        pts.add(pt);
        if (i == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      p.close();
      canvas.drawPath(
        p,
        Paint()
          ..color = col.withValues(alpha: s.fillOpacity.clamp(0.1, 0.7))
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        p,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.strokeWidth,
      );
      for (final pt in pts) {
        _drawMarker(canvas, pt, s.marker, s.markerSize, col, palette.bg);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProChart2DPainter old) =>
      old.plot != plot ||
      old.palette.bg != palette.bg ||
      old.progress != progress ||
      old.zoom != zoom ||
      old.panFrac != panFrac ||
      old.pointerPos != pointerPos ||
      old.lineStyle != lineStyle;
}

// ---------------------------------------------------------------------------
// 2. High-Craft Customizable 3D Chart Canvas (Surfaces, Curves, Scatter, Bars)
// ---------------------------------------------------------------------------

class QudsProChart3DCanvas extends StatefulWidget {
  const QudsProChart3DCanvas({
    super.key,
    required this.surface,
    required this.isDark,
  });

  final QudsSurface3DOutput surface;
  final bool isDark;

  @override
  State<QudsProChart3DCanvas> createState() => _QudsProChart3DCanvasState();
}

class _QudsProChart3DCanvasState extends State<QudsProChart3DCanvas>
    with TickerProviderStateMixin {
  late double _yaw;
  late double _pitch;
  late double _zoom;
  late double _baseZoom;
  late bool _autoRotate;
  late AnimationController _drawCtrl;
  late AnimationController _rotCtrl;
  DateTime _lastTick = DateTime.now();

  @override
  void initState() {
    super.initState();
    _yaw = widget.surface.yaw;
    _pitch = widget.surface.pitch;
    _zoom = widget.surface.zoom.clamp(0.45, 3.0);
    _baseZoom = _zoom;
    _autoRotate = widget.surface.autoRotate;

    _drawCtrl = AnimationController(
      vsync: this,
      duration:
          Duration(milliseconds: widget.surface.animateMs.clamp(250, 5000)),
      value: widget.surface.animate ? 0.0 : 1.0,
    );
    if (widget.surface.animate) {
      _drawCtrl.forward();
    }

    _rotCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..addListener(() {
        if (!_autoRotate) return;
        final now = DateTime.now();
        final dt =
            (now.difference(_lastTick).inMicroseconds / 1e6).clamp(0.0, 0.08);
        _lastTick = now;
        if (mounted) {
          setState(() => _yaw += widget.surface.autoRotateSpeed * dt);
        }
      });
    if (_autoRotate) {
      _lastTick = DateTime.now();
      _rotCtrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant QudsProChart3DCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surface.animateMs != widget.surface.animateMs) {
      _drawCtrl.duration =
          Duration(milliseconds: widget.surface.animateMs.clamp(250, 5000));
    }
    if (oldWidget.surface.autoRotate != widget.surface.autoRotate) {
      _setAutoRotate(widget.surface.autoRotate);
    }
    final isFrameLoop = widget.surface.animation != null;
    if (widget.surface.animate &&
        !isFrameLoop &&
        (oldWidget.surface.title != widget.surface.title ||
            !oldWidget.surface.animate)) {
      _drawCtrl.forward(from: 0.0);
    } else if (!widget.surface.animate && _drawCtrl.value < 1.0) {
      _drawCtrl.value = 1.0;
    }
  }

  void _setAutoRotate(bool enabled) {
    _autoRotate = enabled;
    if (enabled) {
      _lastTick = DateTime.now();
      if (!_rotCtrl.isAnimating) _rotCtrl.repeat();
    } else {
      _rotCtrl.stop();
    }
  }

  @override
  void dispose() {
    _drawCtrl.dispose();
    _rotCtrl.dispose();
    super.dispose();
  }

  void _resetCamera() {
    setState(() {
      _yaw = widget.surface.yaw;
      _pitch = widget.surface.pitch;
      _zoom = widget.surface.zoom.clamp(0.45, 3.0);
    });
  }

  void _replayDraw() {
    _drawCtrl.duration =
        Duration(milliseconds: widget.surface.animateMs.clamp(250, 5000));
    _drawCtrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.surface;
    final palette = _resolveTheme(
      theme: s.theme,
      appIsDark: widget.isDark,
      background: s.background,
      axisColor: s.axisColor,
      gridColor: s.gridColor,
      textColor: s.textColor,
    );

    Widget canvasWidget = AnimatedBuilder(
      animation: _drawCtrl,
      builder: (context, _) {
        final t =
            s.animate ? Curves.easeOutCubic.transform(_drawCtrl.value) : 1.0;
        return CustomPaint(
          painter: _ProChart3DPainter(
            surface: s,
            palette: palette,
            yaw: _yaw,
            pitch: _pitch,
            zoom: _zoom,
            progress: t,
          ),
          size: Size.infinite,
        );
      },
    );

    if (s.interactive) {
      canvasWidget = Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            final factor = event.scrollDelta.dy > 0 ? 0.92 : 1.09;
            setState(() => _zoom = (_zoom * factor).clamp(0.45, 3.0));
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) => _baseZoom = _zoom,
          onScaleUpdate: (d) {
            setState(() {
              _yaw += d.focalPointDelta.dx * 0.011;
              _pitch =
                  (_pitch + d.focalPointDelta.dy * 0.011).clamp(0.12, 1.48);
              if ((d.scale - 1.0).abs() > 0.01) {
                _zoom = (_baseZoom * d.scale).clamp(0.45, 3.0);
              }
            });
          },
          onDoubleTap: _resetCamera,
          child: canvasWidget,
        ),
      );
    }

    return Container(
      key: const Key('quds_surface3d_canvas'),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.axis.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          canvasWidget,
          Positioned(
            top: 8,
            left: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ChartBadge(
                  text: s.interactive ? '3D · اسحب للتدوير' : '3D · ثابت',
                  isDark: palette.isDarkSurface,
                  icon: s.interactive
                      ? Icons.threed_rotation_rounded
                      : Icons.lock_outline_rounded,
                ),
                if (s.animate) ...[
                  const SizedBox(width: 4),
                  _ChartMiniBtn(
                    key: const Key('btn_chart3d_replay'),
                    tooltip: 'إعادة حركة الرسم',
                    icon: Icons.replay_rounded,
                    isDark: palette.isDarkSurface,
                    onTap: _replayDraw,
                  ),
                ],
                if (s.interactive) ...[
                  const SizedBox(width: 4),
                  _ChartMiniBtn(
                    key: const Key('btn_chart3d_autorotate'),
                    tooltip:
                        _autoRotate ? 'إيقاف الدوران التلقائي' : 'دوران تلقائي',
                    icon: _autoRotate
                        ? Icons.pause_circle_outline_rounded
                        : Icons.rotate_right_rounded,
                    isDark: palette.isDarkSurface,
                    active: _autoRotate,
                    onTap: () => setState(() => _setAutoRotate(!_autoRotate)),
                  ),
                  const SizedBox(width: 3),
                  _ChartMiniBtn(
                    tooltip: 'تكبير',
                    icon: Icons.add_rounded,
                    isDark: palette.isDarkSurface,
                    onTap: () =>
                        setState(() => _zoom = (_zoom * 1.18).clamp(0.45, 3.0)),
                  ),
                  const SizedBox(width: 3),
                  _ChartMiniBtn(
                    tooltip: 'تصغير',
                    icon: Icons.remove_rounded,
                    isDark: palette.isDarkSurface,
                    onTap: () =>
                        setState(() => _zoom = (_zoom / 1.18).clamp(0.45, 3.0)),
                  ),
                  const SizedBox(width: 3),
                  _ChartMiniBtn(
                    tooltip: 'إعادة ضبط الكاميرا',
                    icon: Icons.refresh_rounded,
                    isDark: palette.isDarkSurface,
                    onTap: _resetCamera,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RenderItem3D {
  const _RenderItem3D(this.depth, this.draw);
  final double depth;
  final void Function(Canvas) draw;
}

class _ProChart3DPainter extends CustomPainter {
  const _ProChart3DPainter({
    required this.surface,
    required this.palette,
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.progress,
  });

  final QudsSurface3DOutput surface;
  final _ResolvedChartPalette palette;
  final double yaw;
  final double pitch;
  final double zoom;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.bg);

    // Header Title & Subtitle
    if (surface.title != null && surface.title!.isNotEmpty) {
      _paintText(
        canvas,
        surface.title!,
        Offset(size.width - 14, 10),
        color: palette.title,
        fontSize: 13.5,
        weight: FontWeight.w700,
        rightAlign: true,
        maxWidth: math.max(size.width - 180, 90),
      );
    }
    if (surface.subtitle != null && surface.subtitle!.isNotEmpty) {
      _paintText(
        canvas,
        surface.subtitle!,
        Offset(size.width - 14, 30),
        color: palette.muted,
        fontSize: 10.5,
        rightAlign: true,
        maxWidth: math.max(size.width - 180, 90),
      );
    }

    // Compute unified 3D bounding box across surface, curves, scatters, and bars
    var minX = double.infinity, maxX = double.negativeInfinity;
    var minY = double.infinity, maxY = double.negativeInfinity;
    var minZ = double.infinity, maxZ = double.negativeInfinity;

    void includeX(double v) {
      if (!v.isFinite) return;
      if (v < minX) minX = v;
      if (v > maxX) maxX = v;
    }

    void includeY(double v) {
      if (!v.isFinite) return;
      if (v < minY) minY = v;
      if (v > maxY) maxY = v;
    }

    void includeZ(double v) {
      if (!v.isFinite) return;
      if (v < minZ) minZ = v;
      if (v > maxZ) maxZ = v;
    }

    final hasSurface = surface.zs.length >= 2 && surface.zs.first.length >= 2;
    if (hasSurface) {
      for (final x in surface.xs) {
        includeX(x);
      }
      for (final y in surface.ys) {
        includeY(y);
      }
      for (final row in surface.zs) {
        for (final z in row) {
          includeZ(z);
        }
      }
    }
    for (final c in surface.curves) {
      for (final x in c.xs) {
        includeX(x);
      }
      for (final y in c.ys) {
        includeY(y);
      }
      for (final z in c.zs) {
        includeZ(z);
      }
    }
    for (final sc in surface.scatters) {
      for (final x in sc.xs) {
        includeX(x);
      }
      for (final y in sc.ys) {
        includeY(y);
      }
      for (final z in sc.zs) {
        includeZ(z);
      }
    }
    if (surface.bars.isNotEmpty) {
      includeZ(0.0);
      for (final b in surface.bars) {
        includeX(b.x - 0.5);
        includeX(b.x + 0.5);
        includeY(b.y - 0.5);
        includeY(b.y + 0.5);
        includeZ(b.value);
      }
    }

    if (!minX.isFinite || !minY.isFinite || !minZ.isFinite) return;
    if ((maxX - minX).abs() < 1e-9) {
      minX -= 1;
      maxX += 1;
    }
    if ((maxY - minY).abs() < 1e-9) {
      minY -= 1;
      maxY += 1;
    }
    if ((maxZ - minZ).abs() < 1e-9) {
      minZ -= 1;
      maxZ += 1;
    }

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);
    final showBar = surface.showColorBar &&
        (hasSurface ||
            surface.bars.isNotEmpty ||
            surface.scatters.any((s) => s.colorByZ));
    final centerX = showBar ? size.width * 0.46 : size.width * 0.5;
    final centerY = size.height * 0.55;
    final baseScale = math.min(size.width, size.height) * 0.30 * zoom;
    final isPersp = surface.projection != 'orthographic';

    (Offset, double) projectNorm(double nx, double ny, double nz) {
      final rx = nx * cosY - ny * sinY;
      final ry = nx * sinY + ny * cosY;
      final py = ry * cosP - nz * sinP;
      final pz = ry * sinP + nz * cosP;
      final persp = isPersp ? (4.6 / (4.6 - pz * 0.95)).clamp(0.5, 2.2) : 1.0;
      return (
        Offset(
            centerX + rx * baseScale * persp, centerY - py * baseScale * persp),
        pz,
      );
    }

    double normX(double x) => ((x - minX) / (maxX - minX)) * 2.0 - 1.0;
    double normY(double y) => ((y - minY) / (maxY - minY)) * 2.0 - 1.0;
    double normZ(double z) => ((z - minZ) / (maxZ - minZ)) * 1.4 - 0.7;

    // 1. Floor Grid & 3D Axes Bounding Box
    if (surface.showFloorGrid) {
      final gp = Paint()
        ..color = palette.grid.withValues(alpha: 0.7)
        ..strokeWidth = 0.85;
      for (var i = 0; i <= 4; i++) {
        final u = -1.0 + i * 0.5;
        final a1 = projectNorm(u, -1, -0.7).$1;
        final a2 = projectNorm(u, 1, -0.7).$1;
        canvas.drawLine(a1, a2, gp);
        final b1 = projectNorm(-1, u, -0.7).$1;
        final b2 = projectNorm(1, u, -0.7).$1;
        canvas.drawLine(b1, b2, gp);
      }
    }

    if (surface.showAxes) {
      final axPaint = Paint()
        ..color = palette.axis.withValues(alpha: 0.75)
        ..strokeWidth = 1.2;
      // X, Y, Z primary triad at (-1, -1, -0.7)
      final o = projectNorm(-1, -1, -0.7).$1;
      final px = projectNorm(1.12, -1, -0.7).$1;
      final py = projectNorm(-1, 1.12, -0.7).$1;
      final pz = projectNorm(-1, -1, 0.85).$1;
      canvas.drawLine(o, px,
          axPaint..color = const Color(0xFF38BDF8).withValues(alpha: 0.85));
      canvas.drawLine(o, py,
          axPaint..color = const Color(0xFF10B981).withValues(alpha: 0.85));
      canvas.drawLine(o, pz,
          axPaint..color = const Color(0xFFF59E0B).withValues(alpha: 0.85));

      _paintText(
        canvas,
        surface.xLabel,
        px + const Offset(4, 2),
        color: const Color(0xFF38BDF8),
        fontSize: 10.5,
        weight: FontWeight.w700,
        maxWidth: 64,
      );
      _paintText(
        canvas,
        surface.yLabel,
        py + const Offset(4, 2),
        color: const Color(0xFF10B981),
        fontSize: 10.5,
        weight: FontWeight.w700,
        maxWidth: 64,
      );
      _paintText(
        canvas,
        surface.zLabel,
        pz + const Offset(-10, -14),
        color: const Color(0xFFF59E0B),
        fontSize: 10.5,
        weight: FontWeight.w700,
        maxWidth: 64,
      );
    }

    final renderList = <_RenderItem3D>[];

    // Normalized light & half-vector for smooth Blinn-Phong shading
    const lx = 0.42, ly = -0.38, lz = 0.82;
    const hx = 0.25, hy = -0.22, hz = 0.94;

    // 2. Surface Mesh Quads with Smooth Per-Vertex Normal Gouraud + Specular Lighting
    if (hasSurface) {
      final rows = surface.zs.length;
      final cols = surface.zs.first.length;
      final wireCol = _hexColor(
        surface.wireframeColor,
        palette.isDarkSurface
            ? const Color(0x550F172A)
            : const Color(0x44334155),
      );
      final maxRow = surface.animate && surface.animateStyle == 'sweep'
          ? math.max(1, ((rows - 1) * progress).ceil())
          : rows - 1;
      final activeRows = math.min(rows, maxRow + 1);

      double animZ(int rr, int cc) {
        final raw = normZ(surface.zs[rr][cc]);
        if (!surface.animate || surface.animateStyle == 'sweep') return raw;
        if (surface.animateStyle == 'build') {
          final wave = ((progress * 1.6) - ((rr + cc) / (rows + cols)) * 0.6)
              .clamp(0.0, 1.0);
          return -0.7 + (raw + 0.7) * wave;
        }
        return -0.7 + (raw + 0.7) * progress;
      }

      // Precompute grid coordinates, projections, and smooth vertex normals once.
      final xNorm = List<double>.generate(cols, (c) => normX(surface.xs[c]));
      final yNorm = List<double>.generate(rows, (r) => normY(surface.ys[r]));
      final zGrid = List<List<double>>.generate(
        activeRows,
        (r) => List<double>.generate(cols, (c) => animZ(r, c)),
      );
      final projGrid = List<List<(Offset, double)>>.generate(
        activeRows,
        (r) => List<(Offset, double)>.generate(
          cols,
          (c) => projectNorm(xNorm[c], yNorm[r], zGrid[r][c]),
        ),
      );
      final alphaByte = (surface.opacity.clamp(0.1, 1.0) * 255).round();
      final vColors = List<List<Color>>.generate(activeRows, (r) {
        return List<Color>.generate(cols, (c) {
          final rawVal = surface.zs[r][c];
          final t = ((rawVal - minZ) / (maxZ - minZ)).clamp(0.0, 1.0);
          final base = _sampleColorMap(surface.colorMap, t);
          if (surface.shading == 'flat') {
            return base.withAlpha(alphaByte);
          }
          // Smooth central-difference vertex normal
          final cPrev = math.max(0, c - 1);
          final cNext = math.min(cols - 1, c + 1);
          final rPrev = math.max(0, r - 1);
          final rNext = math.min(activeRows - 1, r + 1);
          final dx = xNorm[cNext] - xNorm[cPrev];
          final dzx = zGrid[r][cNext] - zGrid[r][cPrev];
          final dy = yNorm[rNext] - yNorm[rPrev];
          final dzy = zGrid[rNext][c] - zGrid[rPrev][c];
          // Tangent u = (dx, 0, dzx), tangent v = (0, dy, dzy) -> n = u x v = (-dy*dzx, -dx*dzy, dx*dy)
          var nx = -dy * dzx;
          var ny = -dx * dzy;
          var nz = dx * dy;
          final len = math.sqrt(nx * nx + ny * ny + nz * nz);
          var shade = 1.0;
          var spec = 0.0;
          if (len > 1e-6) {
            nx /= len;
            ny /= len;
            nz /= len;
            final ndotl = (nx * lx + ny * ly + nz * lz).abs();
            final ndoth = (nx * hx + ny * hy + nz * hz).abs();
            shade = (1.0 - surface.lighting * 0.44) +
                surface.lighting * 0.58 * ndotl;
            spec = surface.lighting * 0.24 * math.pow(ndoth, 18.0);
          }
          if (surface.shading == 'contour') {
            final band = ((t * 10).floor() % 2 == 0) ? 1.06 : 0.90;
            shade *= band;
          }
          return Color.fromARGB(
            alphaByte,
            (((base.r * 255.0) * shade) + spec * 255.0).round().clamp(0, 255),
            (((base.g * 255.0) * shade) + spec * 255.0).round().clamp(0, 255),
            (((base.b * 255.0) * shade) + spec * 255.0).round().clamp(0, 255),
          );
        });
      });

      final useBatchedGouraud = surface.bars.isEmpty &&
          surface.scatters.isEmpty &&
          !surface.wireframe &&
          surface.shading != 'wireframe' &&
          surface.shading != 'flat';

      if (useBatchedGouraud) {
        final quads = <(double, int, int)>[];
        for (var r = 0; r < maxRow; r++) {
          for (var c = 0; c < cols - 1; c++) {
            final d = (projGrid[r][c].$2 +
                    projGrid[r][c + 1].$2 +
                    projGrid[r + 1][c + 1].$2 +
                    projGrid[r + 1][c].$2) *
                0.25;
            quads.add((d, r, c));
          }
        }
        quads.sort((a, b) => a.$1.compareTo(b.$1));
        final qCount = quads.length;
        if (qCount > 0) {
          final pos = Float32List(qCount * 12);
          final col32 = Int32List(qCount * 6);
          var pi = 0;
          var ci = 0;
          for (final q in quads) {
            final r = q.$2;
            final c = q.$3;
            final o0 = projGrid[r][c].$1;
            final o1 = projGrid[r][c + 1].$1;
            final o2 = projGrid[r + 1][c + 1].$1;
            final o3 = projGrid[r + 1][c].$1;
            final c0 = vColors[r][c].toARGB32();
            final c1 = vColors[r][c + 1].toARGB32();
            final c2 = vColors[r + 1][c + 1].toARGB32();
            final c3 = vColors[r + 1][c].toARGB32();
            // Triangle 1: (o0, o1, o2)
            pos[pi++] = o0.dx;
            pos[pi++] = o0.dy;
            pos[pi++] = o1.dx;
            pos[pi++] = o1.dy;
            pos[pi++] = o2.dx;
            pos[pi++] = o2.dy;
            col32[ci++] = c0;
            col32[ci++] = c1;
            col32[ci++] = c2;
            // Triangle 2: (o0, o2, o3)
            pos[pi++] = o0.dx;
            pos[pi++] = o0.dy;
            pos[pi++] = o2.dx;
            pos[pi++] = o2.dy;
            pos[pi++] = o3.dx;
            pos[pi++] = o3.dy;
            col32[ci++] = c0;
            col32[ci++] = c2;
            col32[ci++] = c3;
          }
          final verts = ui.Vertices.raw(
            ui.VertexMode.triangles,
            pos,
            colors: col32,
          );
          canvas.drawVertices(
            verts,
            BlendMode.dst,
            Paint()..isAntiAlias = true,
          );
        }
      } else {
        for (var r = 0; r < maxRow; r++) {
          for (var c = 0; c < cols - 1; c++) {
            final p0 = projGrid[r][c];
            final p1 = projGrid[r][c + 1];
            final p2 = projGrid[r + 1][c + 1];
            final p3 = projGrid[r + 1][c];
            final depth = (p0.$2 + p1.$2 + p2.$2 + p3.$2) * 0.25;

            final avgZ = (surface.zs[r][c] +
                    surface.zs[r][c + 1] +
                    surface.zs[r + 1][c + 1] +
                    surface.zs[r + 1][c]) *
                0.25;
            final t = ((avgZ - minZ) / (maxZ - minZ)).clamp(0.0, 1.0);
            final base = _sampleColorMap(surface.colorMap, t);
            final o0 = p0.$1, o1 = p1.$1, o2 = p2.$1, o3 = p3.$1;
            final c0 = vColors[r][c];
            final c1 = vColors[r][c + 1];
            final c2 = vColors[r + 1][c + 1];
            final c3 = vColors[r + 1][c];

            renderList.add(_RenderItem3D(depth, (cv) {
              if (surface.shading != 'wireframe') {
                if (surface.shading == 'flat') {
                  final path = Path()
                    ..moveTo(o0.dx, o0.dy)
                    ..lineTo(o1.dx, o1.dy)
                    ..lineTo(o2.dx, o2.dy)
                    ..lineTo(o3.dx, o3.dy)
                    ..close();
                  cv.drawPath(
                    path,
                    Paint()
                      ..isAntiAlias = true
                      ..color = base.withAlpha(alphaByte),
                  );
                } else {
                  final verts = ui.Vertices(
                    ui.VertexMode.triangles,
                    [o0, o1, o2, o0, o2, o3],
                    colors: [c0, c1, c2, c0, c2, c3],
                  );
                  cv.drawVertices(
                    verts,
                    BlendMode.dst,
                    Paint()..isAntiAlias = true,
                  );
                }
              }
              if (surface.wireframe || surface.shading == 'wireframe') {
                final path = Path()
                  ..moveTo(o0.dx, o0.dy)
                  ..lineTo(o1.dx, o1.dy)
                  ..lineTo(o2.dx, o2.dy)
                  ..lineTo(o3.dx, o3.dy)
                  ..close();
                cv.drawPath(
                  path,
                  Paint()
                    ..isAntiAlias = true
                    ..color = surface.shading == 'wireframe'
                        ? base.withValues(alpha: 0.9)
                        : wireCol
                    ..style = PaintingStyle.stroke
                    ..strokeCap = StrokeCap.round
                    ..strokeJoin = StrokeJoin.round
                    ..strokeWidth = surface.wireframeWidth,
                );
              }
            }));
          }
        }
      }
    }

    // 3. 3D Bar Prisms
    if (surface.bars.isNotEmpty) {
      final dx =
          (maxX - minX) > 1 ? 0.34 / math.max(1.0, (maxX - minX) * 0.25) : 0.28;
      final dy =
          (maxY - minY) > 1 ? 0.34 / math.max(1.0, (maxY - minY) * 0.25) : 0.28;
      final hw = dx.clamp(0.06, 0.28);
      final hd = dy.clamp(0.06, 0.28);
      final zBase = normZ(minZ < 0 && maxZ > 0 ? 0.0 : minZ);

      for (var i = 0; i < surface.bars.length; i++) {
        final b = surface.bars[i];
        final stagger = surface.animate
            ? ((progress * 1.6) - (i / math.max(surface.bars.length, 1)) * 0.55)
                .clamp(0.0, 1.0)
            : 1.0;
        final cx = normX(b.x);
        final cy = normY(b.y);
        final zTop = zBase + (normZ(b.value) - zBase) * stagger;
        final t = ((b.value - minZ) / (maxZ - minZ)).clamp(0.0, 1.0);
        final col = b.color != null
            ? _hexColor(b.color, _sampleColorMap(surface.colorMap, t))
            : _sampleColorMap(surface.colorMap, t);

        final b0 = projectNorm(cx - hw, cy - hd, zBase);
        final b1 = projectNorm(cx + hw, cy - hd, zBase);
        final b2 = projectNorm(cx + hw, cy + hd, zBase);
        final b3 = projectNorm(cx - hw, cy + hd, zBase);
        final t0 = projectNorm(cx - hw, cy - hd, zTop);
        final t1 = projectNorm(cx + hw, cy - hd, zTop);
        final t2 = projectNorm(cx + hw, cy + hd, zTop);
        final t3 = projectNorm(cx - hw, cy + hd, zTop);

        void addFace(List<(Offset, double)> verts, double shadeMul) {
          final d = verts.fold<double>(0, (a, v) => a + v.$2) / verts.length;
          final fc = Color.fromARGB(
            240,
            ((col.r * 255.0) * shadeMul).round().clamp(0, 255),
            ((col.g * 255.0) * shadeMul).round().clamp(0, 255),
            ((col.b * 255.0) * shadeMul).round().clamp(0, 255),
          );
          renderList.add(_RenderItem3D(d, (cv) {
            final p = Path()..moveTo(verts[0].$1.dx, verts[0].$1.dy);
            for (var k = 1; k < verts.length; k++) {
              p.lineTo(verts[k].$1.dx, verts[k].$1.dy);
            }
            p.close();
            cv.drawPath(p, Paint()..color = fc);
            cv.drawPath(
              p,
              Paint()
                ..color = palette.bg.withValues(alpha: 0.35)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.7,
            );
          }));
        }

        addFace([b0, b1, t1, t0], 0.78);
        addFace([b1, b2, t2, t1], 0.64);
        addFace([b2, b3, t3, t2], 0.72);
        addFace([b3, b0, t0, t3], 0.86);
        addFace([t0, t1, t2, t3], 1.12);
      }
    }

    // 4. 3D Parametric Curves
    for (final c in surface.curves) {
      final n = math.min(c.xs.length, math.min(c.ys.length, c.zs.length));
      if (n < 2) continue;
      final limit =
          surface.animate ? math.max(2, (n * progress).ceil().clamp(2, n)) : n;
      final cStart = _hexColor(c.color, const Color(0xFF38BDF8));
      final cEnd =
          c.gradientColor != null ? _hexColor(c.gradientColor, cStart) : cStart;

      for (var i = 0; i < limit - 1; i++) {
        final p0 = projectNorm(normX(c.xs[i]), normY(c.ys[i]), normZ(c.zs[i]));
        final p1 = projectNorm(
          normX(c.xs[i + 1]),
          normY(c.ys[i + 1]),
          normZ(c.zs[i + 1]),
        );
        final frac = i / math.max(n - 1, 1);
        final segCol = Color.lerp(cStart, cEnd, frac)!;
        final d = (p0.$2 + p1.$2) * 0.5;
        renderList.add(_RenderItem3D(d, (cv) {
          if (c.glow) {
            cv.drawLine(
              p0.$1,
              p1.$1,
              Paint()
                ..color = segCol.withValues(alpha: 0.28)
                ..strokeWidth = c.strokeWidth * 2.5
                ..strokeCap = StrokeCap.round,
            );
          }
          cv.drawLine(
            p0.$1,
            p1.$1,
            Paint()
              ..color = segCol
              ..strokeWidth = c.strokeWidth
              ..strokeCap = StrokeCap.round,
          );
        }));
      }

      if (surface.animate && progress < 0.995) {
        final head = projectNorm(
          normX(c.xs[limit - 1]),
          normY(c.ys[limit - 1]),
          normZ(c.zs[limit - 1]),
        );
        renderList.add(_RenderItem3D(head.$2 + 0.5, (cv) {
          cv.drawCircle(head.$1, 6.0, Paint()..color = Colors.white);
          cv.drawCircle(
            head.$1,
            11.0,
            Paint()..color = cEnd.withValues(alpha: 0.45),
          );
        }));
      }
    }

    // 5. 3D Scatter Clouds
    for (final sc in surface.scatters) {
      final n = math.min(sc.xs.length, math.min(sc.ys.length, sc.zs.length));
      final limit = surface.animate ? (n * progress).ceil().clamp(0, n) : n;
      final baseCol = _hexColor(sc.color, const Color(0xFFF59E0B));
      for (var i = 0; i < limit; i++) {
        final nx = normX(sc.xs[i]);
        final ny = normY(sc.ys[i]);
        final nz = normZ(sc.zs[i]);
        final pt = projectNorm(nx, ny, nz);
        final floorPt = sc.dropLines ? projectNorm(nx, ny, -0.7) : null;
        final t = ((sc.zs[i] - minZ) / (maxZ - minZ)).clamp(0.0, 1.0);
        final col =
            sc.colorByZ ? _sampleColorMap(surface.colorMap, t) : baseCol;
        final r = i < sc.sizes.length ? sc.sizes[i] : sc.size;
        renderList.add(_RenderItem3D(pt.$2, (cv) {
          if (floorPt != null) {
            cv.drawLine(
              floorPt.$1,
              pt.$1,
              Paint()
                ..color = col.withValues(alpha: 0.35)
                ..strokeWidth = 1.0,
            );
          }
          cv.drawCircle(
            pt.$1,
            r,
            Paint()
              ..shader = RadialGradient(
                center: const Alignment(-0.35, -0.35),
                colors: [Color.lerp(col, Colors.white, 0.55)!, col],
              ).createShader(Rect.fromCircle(center: pt.$1, radius: r)),
          );
        }));
      }
    }

    // Depth sort back-to-front and paint!
    renderList.sort((a, b) => a.depth.compareTo(b.depth));
    for (final item in renderList) {
      item.draw(canvas);
    }

    // 6. Color Bar Legend
    if (showBar && size.width > 240) {
      final barRect = Rect.fromLTWH(
          size.width - 28, 62, 11, math.max(size.height - 108, 60));
      final stops = <double>[for (var i = 0; i <= 8; i++) i / 8];
      final colors = <Color>[
        for (var i = 8; i >= 0; i--) _sampleColorMap(surface.colorMap, i / 8),
      ];
      canvas.drawRRect(
        RRect.fromRectAndRadius(barRect, const Radius.circular(5)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
            stops: stops,
          ).createShader(barRect),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(barRect, const Radius.circular(5)),
        Paint()
          ..color = palette.axis.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      _paintText(
        canvas,
        _fmtNum(maxZ),
        Offset(barRect.left - 5, barRect.top),
        color: palette.muted,
        fontSize: 9.5,
        rightAlign: true,
        maxWidth: 44,
      );
      _paintText(
        canvas,
        _fmtNum((minZ + maxZ) * 0.5),
        Offset(barRect.left - 5, barRect.center.dy),
        color: palette.muted,
        fontSize: 9.5,
        rightAlign: true,
        centerY: true,
        maxWidth: 44,
      );
      _paintText(
        canvas,
        _fmtNum(minZ),
        Offset(barRect.left - 5, barRect.bottom - 10),
        color: palette.muted,
        fontSize: 9.5,
        rightAlign: true,
        maxWidth: 44,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ProChart3DPainter old) =>
      old.surface != surface ||
      old.palette.bg != palette.bg ||
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.zoom != zoom ||
      old.progress != progress;
}

// ---------------------------------------------------------------------------
// Shared Compact Chart Controls (Badges & Micro Action Buttons)
// ---------------------------------------------------------------------------

class _ChartBadge extends StatelessWidget {
  const _ChartBadge({
    required this.text,
    required this.isDark,
    required this.icon,
  });

  final String text;
  final bool isDark;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xAA0F172A) : const Color(0xCCF1F5F9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark ? const Color(0x4438BDF8) : const Color(0x33475569),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 11.5,
            color: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFamily: 'IBMPlexSansArabic',
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartMiniBtn extends StatelessWidget {
  const _ChartMiniBtn({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.isDark,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFF0EA5E9)
                : (isDark ? const Color(0xAA0F172A) : const Color(0xCCF1F5F9)),
            shape: BoxShape.circle,
            border: Border.all(
              color: active
                  ? const Color(0xFF38BDF8)
                  : (isDark
                      ? const Color(0x44475569)
                      : const Color(0x3364748B)),
            ),
          ),
          child: Icon(
            icon,
            size: 13.5,
            color: active
                ? Colors.white
                : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B)),
          ),
        ),
      ),
    );
  }
}
