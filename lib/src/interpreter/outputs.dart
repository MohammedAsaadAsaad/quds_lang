/// Structured rich scientific outputs and interactive geometry scene protocol
/// (`QudsOutput`, `QudsPlot2DOutput`, `QudsGeometrySceneOutput`, `QudsTableOutput`,
/// `QudsMatrixOutput`, `QudsTextOutput`).
///
/// 100% pure Dart (zero `dart:io` or Flutter dependencies), fully JSON
/// serializable, and includes a clean built-in SVG exporter for testing,
/// reporting, and lightweight web/desktop previews.
library;

import 'dart:math' as math;

/// Base sealed class for all rich scientific outputs emitted by a [QudsSession].
sealed class QudsOutput {
  const QudsOutput();
  String get kind;
  Map<String, Object?> toJson();
}

/// Text, Markdown, or LaTeX output block.
class QudsTextOutput extends QudsOutput {
  const QudsTextOutput(this.text, {this.format = 'plain', this.title});

  final String text;
  final String format; // 'plain' | 'markdown' | 'latex'
  final String? title;

  @override
  String get kind => 'text';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'format': format,
        'text': text,
        if (title != null) 'title': title,
      };
}

/// Structured tabular output (DataFrame / experiment table).
class QudsTableOutput extends QudsOutput {
  const QudsTableOutput({
    required this.columns,
    required this.rows,
    this.title,
  });

  final List<String> columns;
  final List<List<Object?>> rows;
  final String? title;

  @override
  String get kind => 'table';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        'columns': columns,
        'rows': rows,
      };
}

/// Structured 2D numeric matrix output with dimensions and quick statistics.
class QudsMatrixOutput extends QudsOutput {
  const QudsMatrixOutput(this.values, {this.title});

  final List<List<double>> values;
  final String? title;

  int get rows => values.length;
  int get cols => values.isEmpty ? 0 : values.first.length;

  @override
  String get kind => 'matrix';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        'rows': rows,
        'cols': cols,
        'values': values,
      };
}

/// Reference line or callout annotation inside a [QudsPlot2DOutput].
class QudsPlotAnnotation {
  const QudsPlotAnnotation({
    required this.kind,
    this.x,
    this.y,
    this.text = '',
    this.color = '#F59E0B',
    this.dashed = true,
  });

  /// `'hline' | 'vline' | 'callout'`
  final String kind;
  final double? x;
  final double? y;
  final String text;
  final String color;
  final bool dashed;

  Map<String, Object?> toJson() => {
        'kind': kind,
        if (x != null) 'x': x,
        if (y != null) 'y': y,
        'text': text,
        'color': color,
        'dashed': dashed,
      };

  static QudsPlotAnnotation fromJson(Map<String, Object?> json) =>
      QudsPlotAnnotation(
        kind: (json['kind'] as String?) ?? 'callout',
        x: (json['x'] as num?)?.toDouble(),
        y: (json['y'] as num?)?.toDouble(),
        text: (json['text'] as String?) ?? '',
        color: (json['color'] as String?) ?? '#F59E0B',
        dashed: (json['dashed'] as bool?) ?? true,
      );
}

/// Complete visual, layout, interactivity, and animation styling for [QudsPlot2DOutput].
class QudsChartStyle {
  const QudsChartStyle({
    this.theme = 'auto',
    this.background,
    this.plotBackground,
    this.gridColor,
    this.gridStyle = 'dashed',
    this.axisColor,
    this.textColor,
    this.titleColor,
    this.fontSize = 11.0,
    this.titleSize = 14.5,
    this.borderRadius = 12.0,
    this.legendPosition = 'top',
    this.xMin,
    this.xMax,
    this.yMin,
    this.yMax,
    this.xTicks = 5,
    this.yTicks = 5,
    this.interactive = true,
    this.showCrosshair = true,
    this.animate = false,
    this.animateMs = 1200,
    this.animateStyle = 'reveal',
    this.donutRatio = 0.0,
    this.centerText,
    this.stacked = false,
  });

  /// `'auto' | 'dark' | 'light' | 'scientific' | 'neon' | 'paper' | 'midnight' | 'ocean'`
  final String theme;
  final String? background;
  final String? plotBackground;
  final String? gridColor;

  /// `'solid' | 'dashed' | 'dotted' | 'none'`
  final String gridStyle;
  final String? axisColor;
  final String? textColor;
  final String? titleColor;
  final double fontSize;
  final double titleSize;
  final double borderRadius;

  /// `'top' | 'bottom' | 'right' | 'inside' | 'none'`
  final String legendPosition;
  final double? xMin;
  final double? xMax;
  final double? yMin;
  final double? yMax;
  final int xTicks;
  final int yTicks;
  final bool interactive;
  final bool showCrosshair;
  final bool animate;
  final int animateMs;

  /// `'reveal' | 'grow' | 'wave'`
  final String animateStyle;
  final double donutRatio;
  final String? centerText;
  final bool stacked;

  Map<String, Object?> toJson() => {
        'theme': theme,
        if (background != null) 'background': background,
        if (plotBackground != null) 'plotBackground': plotBackground,
        if (gridColor != null) 'gridColor': gridColor,
        'gridStyle': gridStyle,
        if (axisColor != null) 'axisColor': axisColor,
        if (textColor != null) 'textColor': textColor,
        if (titleColor != null) 'titleColor': titleColor,
        'fontSize': fontSize,
        'titleSize': titleSize,
        'borderRadius': borderRadius,
        'legendPosition': legendPosition,
        if (xMin != null) 'xMin': xMin,
        if (xMax != null) 'xMax': xMax,
        if (yMin != null) 'yMin': yMin,
        if (yMax != null) 'yMax': yMax,
        'xTicks': xTicks,
        'yTicks': yTicks,
        'interactive': interactive,
        'showCrosshair': showCrosshair,
        'animate': animate,
        'animateMs': animateMs,
        'animateStyle': animateStyle,
        'donutRatio': donutRatio,
        if (centerText != null) 'centerText': centerText,
        'stacked': stacked,
      };

  static QudsChartStyle fromJson(Map<String, Object?> json) => QudsChartStyle(
        theme: (json['theme'] as String?) ?? 'auto',
        background: json['background'] as String?,
        plotBackground: json['plotBackground'] as String?,
        gridColor: json['gridColor'] as String?,
        gridStyle: (json['gridStyle'] as String?) ?? 'dashed',
        axisColor: json['axisColor'] as String?,
        textColor: json['textColor'] as String?,
        titleColor: json['titleColor'] as String?,
        fontSize: (json['fontSize'] as num?)?.toDouble() ?? 11.0,
        titleSize: (json['titleSize'] as num?)?.toDouble() ?? 14.5,
        borderRadius: (json['borderRadius'] as num?)?.toDouble() ?? 12.0,
        legendPosition: (json['legendPosition'] as String?) ?? 'top',
        xMin: (json['xMin'] as num?)?.toDouble(),
        xMax: (json['xMax'] as num?)?.toDouble(),
        yMin: (json['yMin'] as num?)?.toDouble(),
        yMax: (json['yMax'] as num?)?.toDouble(),
        xTicks: (json['xTicks'] as num?)?.toInt() ?? 5,
        yTicks: (json['yTicks'] as num?)?.toInt() ?? 5,
        interactive: (json['interactive'] as bool?) ?? true,
        showCrosshair: (json['showCrosshair'] as bool?) ?? true,
        animate: (json['animate'] as bool?) ?? false,
        animateMs: (json['animateMs'] as num?)?.toInt() ?? 1200,
        animateStyle: (json['animateStyle'] as String?) ?? 'reveal',
        donutRatio: (json['donutRatio'] as num?)?.toDouble() ?? 0.0,
        centerText: json['centerText'] as String?,
        stacked: (json['stacked'] as bool?) ?? false,
      );
}

/// One data series inside a [QudsPlot2DOutput].
class QudsPlotSeries {
  const QudsPlotSeries({
    required this.xs,
    required this.ys,
    this.name = '',
    this.kind = 'line',
    this.color = '#2563EB',
    this.secondaryColor,
    this.labels = const [],
    this.sizes = const [],
    this.colors = const [],
    this.strokeWidth = 2.4,
    this.dash = 'solid',
    this.smooth = false,
    this.fillArea = false,
    this.fillOpacity = 0.28,
    this.marker = 'none',
    this.markerSize = 4.2,
    this.showValues = false,
    this.barRadius = 6.0,
  });

  final List<double> xs;
  final List<double> ys;
  final String name;

  /// `'line' | 'area' | 'bar' | 'scatter' | 'bubble' | 'step' | 'pie' | 'donut' | 'radar'`
  final String kind;
  final String color;
  final String? secondaryColor;
  final List<String> labels;
  final List<double> sizes;
  final List<String> colors;
  final double strokeWidth;

  /// `'solid' | 'dashed' | 'dotted'`
  final String dash;
  final bool smooth;
  final bool fillArea;
  final double fillOpacity;

  /// `'none' | 'circle' | 'square' | 'diamond' | 'triangle' | 'star' | 'ring'`
  final String marker;
  final double markerSize;
  final bool showValues;
  final double barRadius;

  Map<String, Object?> toJson() => {
        'name': name,
        'kind': kind,
        'color': color,
        if (secondaryColor != null) 'secondaryColor': secondaryColor,
        'xs': xs,
        'ys': ys,
        if (labels.isNotEmpty) 'labels': labels,
        if (sizes.isNotEmpty) 'sizes': sizes,
        if (colors.isNotEmpty) 'colors': colors,
        'strokeWidth': strokeWidth,
        'dash': dash,
        'smooth': smooth,
        'fillArea': fillArea,
        'fillOpacity': fillOpacity,
        'marker': marker,
        'markerSize': markerSize,
        'showValues': showValues,
        'barRadius': barRadius,
      };

  static QudsPlotSeries fromJson(Map<String, Object?> json) => QudsPlotSeries(
        name: (json['name'] as String?) ?? '',
        kind: (json['kind'] as String?) ?? 'line',
        color: (json['color'] as String?) ?? '#2563EB',
        secondaryColor: json['secondaryColor'] as String?,
        xs: [
          for (final v in (json['xs'] as List? ?? const []))
            (v as num).toDouble()
        ],
        ys: [
          for (final v in (json['ys'] as List? ?? const []))
            (v as num).toDouble()
        ],
        labels: [for (final v in (json['labels'] as List? ?? const [])) '$v'],
        sizes: [
          for (final v in (json['sizes'] as List? ?? const []))
            (v as num).toDouble()
        ],
        colors: [for (final v in (json['colors'] as List? ?? const [])) '$v'],
        strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.4,
        dash: (json['dash'] as String?) ?? 'solid',
        smooth: (json['smooth'] as bool?) ?? false,
        fillArea: (json['fillArea'] as bool?) ?? false,
        fillOpacity: (json['fillOpacity'] as num?)?.toDouble() ?? 0.28,
        marker: (json['marker'] as String?) ?? 'none',
        markerSize: (json['markerSize'] as num?)?.toDouble() ?? 4.2,
        showValues: (json['showValues'] as bool?) ?? false,
        barRadius: (json['barRadius'] as num?)?.toDouble() ?? 6.0,
      );
}

/// Structured 2D publication-grade plot output with full customization and SVG export.
class QudsPlot2DOutput extends QudsOutput {
  const QudsPlot2DOutput({
    required this.series,
    this.interactiveInputs = const [],
    this.animation,
    this.title,
    this.subtitle,
    this.xLabel,
    this.yLabel,
    this.showGrid = true,
    this.showLegend = true,
    this.annotations = const [],
    this.style = const QudsChartStyle(),
  });

  final List<QudsPlotSeries> series;
  final List<QudsInteractiveInput> interactiveInputs;
  final QudsAnimationSpec? animation;
  final String? title;
  final String? subtitle;
  final String? xLabel;
  final String? yLabel;
  final bool showGrid;
  final bool showLegend;
  final List<QudsPlotAnnotation> annotations;
  final QudsChartStyle style;

  @override
  String get kind => 'plot2d';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        if (subtitle != null) 'subtitle': subtitle,
        if (xLabel != null) 'xLabel': xLabel,
        if (yLabel != null) 'yLabel': yLabel,
        'showGrid': showGrid,
        'showLegend': showLegend,
        'style': style.toJson(),
        if (annotations.isNotEmpty)
          'annotations': [for (final a in annotations) a.toJson()],
        if (animation != null) 'animation': animation!.toJson(),
        'interactiveInputs': [for (final i in interactiveInputs) i.toJson()],
        'series': [for (final s in series) s.toJson()],
      };

  static QudsPlot2DOutput fromJson(Map<String, Object?> json) =>
      QudsPlot2DOutput(
        title: json['title'] as String?,
        subtitle: json['subtitle'] as String?,
        xLabel: json['xLabel'] as String?,
        yLabel: json['yLabel'] as String?,
        showGrid: (json['showGrid'] as bool?) ?? true,
        showLegend: (json['showLegend'] as bool?) ?? true,
        style: json['style'] is Map
            ? QudsChartStyle.fromJson(
                (json['style'] as Map).cast<String, Object?>())
            : const QudsChartStyle(),
        annotations: [
          for (final raw in (json['annotations'] as List? ?? const []))
            QudsPlotAnnotation.fromJson((raw as Map).cast<String, Object?>()),
        ],
        animation: json['animation'] is Map
            ? QudsAnimationSpec.fromJson(
                (json['animation'] as Map).cast<String, Object?>())
            : null,
        interactiveInputs: [
          for (final raw in (json['interactiveInputs'] as List? ?? const []))
            QudsInteractiveInput.fromJson((raw as Map).cast<String, Object?>()),
        ],
        series: [
          for (final raw in (json['series'] as List? ?? const []))
            QudsPlotSeries.fromJson((raw as Map).cast<String, Object?>()),
        ],
      );

  /// Renders a clean standalone SVG representation of this 2D plot.
  String toSvg({int width = 680, int height = 420}) {
    final bg = style.background ??
        (style.theme == 'light' || style.theme == 'paper'
            ? '#FFFFFF'
            : '#0F172A');
    final fg = style.textColor ??
        (style.theme == 'light' || style.theme == 'paper'
            ? '#0F172A'
            : '#F8FAFC');
    final gridHex = style.gridColor ??
        (style.theme == 'light' || style.theme == 'paper'
            ? '#E2E8F0'
            : '#1E293B');

    final buf = StringBuffer()
      ..writeln(
          '<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height">')
      ..writeln('<rect width="100%" height="100%" fill="${_esc(bg)}"/>');
    if (title != null && title!.isNotEmpty) {
      buf.writeln(
          '<text x="${width / 2}" y="24" text-anchor="middle" fill="${_esc(style.titleColor ?? fg)}" font-family="sans-serif" font-size="14" font-weight="600">${_esc(title!)}</text>');
    }

    if (series.isNotEmpty &&
        (series.first.kind == 'pie' || series.first.kind == 'donut')) {
      final s = series.first;
      final total = s.ys.fold<double>(0.0, (a, b) => a + b.abs());
      if (total > 0) {
        final cx = width * 0.5;
        final cy = height * 0.54;
        final r = math.min(width, height) * 0.34;
        var angle = -math.pi / 2;
        const defaults = [
          '#38BDF8',
          '#8B5CF6',
          '#10B981',
          '#F59E0B',
          '#F43F5E',
          '#06B6D4',
        ];
        for (var i = 0; i < s.ys.length; i++) {
          final sweep = (s.ys[i].abs() / total) * math.pi * 2;
          final x1 = cx + r * math.cos(angle);
          final y1 = cy + r * math.sin(angle);
          final x2 = cx + r * math.cos(angle + sweep);
          final y2 = cy + r * math.sin(angle + sweep);
          final large = sweep > math.pi ? 1 : 0;
          final c =
              i < s.colors.length ? s.colors[i] : defaults[i % defaults.length];
          buf.writeln(
              '<path d="M ${cx.toStringAsFixed(1)} ${cy.toStringAsFixed(1)} L ${x1.toStringAsFixed(1)} ${y1.toStringAsFixed(1)} A ${r.toStringAsFixed(1)} ${r.toStringAsFixed(1)} 0 $large 1 ${x2.toStringAsFixed(1)} ${y2.toStringAsFixed(1)} Z" fill="${_esc(c)}"/>');
          angle += sweep;
        }
        if (s.kind == 'donut' || style.donutRatio > 0.05) {
          final ir = r * (style.donutRatio > 0.05 ? style.donutRatio : 0.55);
          buf.writeln(
              '<circle cx="${cx.toStringAsFixed(1)}" cy="${cy.toStringAsFixed(1)}" r="${ir.toStringAsFixed(1)}" fill="${_esc(bg)}"/>');
        }
      }
      buf.writeln('</svg>');
      return buf.toString();
    }

    var minX = style.xMin ?? double.infinity;
    var maxX = style.xMax ?? double.negativeInfinity;
    var minY = style.yMin ?? double.infinity;
    var maxY = style.yMax ?? double.negativeInfinity;
    for (final s in series) {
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
    if (!minX.isFinite) {
      minX = 0;
      maxX = 1;
      minY = 0;
      maxY = 1;
    }
    if ((maxX - minX).abs() < 1e-12) {
      minX -= 1;
      maxX += 1;
    }
    if ((maxY - minY).abs() < 1e-12) {
      minY -= 1;
      maxY += 1;
    }

    const padL = 56.0;
    const padR = 24.0;
    const padT = 40.0;
    const padB = 46.0;
    final plotW = width - padL - padR;
    final plotH = height - padT - padB;
    double sx(double x) => padL + ((x - minX) / (maxX - minX)) * plotW;
    double sy(double y) => padT + plotH - ((y - minY) / (maxY - minY)) * plotH;

    if (showGrid && style.gridStyle != 'none') {
      final dashAttr = style.gridStyle == 'dashed'
          ? ' stroke-dasharray="4 4"'
          : style.gridStyle == 'dotted'
              ? ' stroke-dasharray="2 3"'
              : '';
      for (var i = 0; i <= 4; i++) {
        final gx = padL + (plotW * i / 4);
        final gy = padT + (plotH * i / 4);
        buf.writeln(
            '<line x1="${gx.toStringAsFixed(1)}" y1="$padT" x2="${gx.toStringAsFixed(1)}" y2="${padT + plotH}" stroke="${_esc(gridHex)}" stroke-width="1"$dashAttr/>');
        buf.writeln(
            '<line x1="$padL" y1="${gy.toStringAsFixed(1)}" x2="${padL + plotW}" y2="${gy.toStringAsFixed(1)}" stroke="${_esc(gridHex)}" stroke-width="1"$dashAttr/>');
      }
    }
    buf.writeln(
        '<rect x="$padL" y="$padT" width="$plotW" height="$plotH" fill="none" stroke="${_esc(style.axisColor ?? '#475569')}" stroke-width="1"/>');

    for (final s in series) {
      final n = math.min(s.xs.length, s.ys.length);
      if (n == 0) continue;
      if (s.kind == 'scatter' || s.kind == 'bubble') {
        for (var i = 0; i < n; i++) {
          final r = i < s.sizes.length ? s.sizes[i] : s.markerSize;
          buf.writeln(
              '<circle cx="${sx(s.xs[i]).toStringAsFixed(2)}" cy="${sy(s.ys[i]).toStringAsFixed(2)}" r="${r.toStringAsFixed(1)}" fill="${_esc(s.color)}"/>');
        }
      } else if (s.kind == 'bar') {
        final bw = (plotW / math.max(n, 1)) * 0.56;
        final baseY = sy(minY < 0 && maxY > 0 ? 0.0 : minY);
        for (var i = 0; i < n; i++) {
          final bx = sx(s.xs[i]) - bw / 2;
          final by = sy(s.ys[i]);
          final top = math.min(by, baseY);
          final h = (baseY - by).abs();
          final c = i < s.colors.length ? s.colors[i] : s.color;
          buf.writeln(
              '<rect x="${bx.toStringAsFixed(1)}" y="${top.toStringAsFixed(1)}" width="${bw.toStringAsFixed(1)}" height="${h.toStringAsFixed(1)}" rx="${s.barRadius.toStringAsFixed(1)}" fill="${_esc(c)}"/>');
        }
      } else {
        final pts = [
          for (var i = 0; i < n; i++)
            '${sx(s.xs[i]).toStringAsFixed(2)},${sy(s.ys[i]).toStringAsFixed(2)}'
        ].join(' ');
        if (s.kind == 'area' || s.fillArea) {
          final baseY = sy(minY).toStringAsFixed(2);
          final areaPts =
              '${sx(s.xs.first).toStringAsFixed(2)},$baseY $pts ${sx(s.xs[n - 1]).toStringAsFixed(2)},$baseY';
          buf.writeln(
              '<polygon fill="${_esc(s.color)}" fill-opacity="${s.fillOpacity.toStringAsFixed(2)}" points="$areaPts"/>');
        }
        buf.writeln(
            '<polyline fill="none" stroke="${_esc(s.color)}" stroke-width="${s.strokeWidth.toStringAsFixed(1)}" points="$pts"/>');
      }
    }
    if (xLabel != null && xLabel!.isNotEmpty) {
      buf.writeln(
          '<text x="${padL + plotW / 2}" y="${height - 10}" text-anchor="middle" fill="${_esc(fg)}" font-family="sans-serif" font-size="12">${_esc(xLabel!)}</text>');
    }
    if (yLabel != null && yLabel!.isNotEmpty) {
      buf.writeln(
          '<text x="16" y="${padT + plotH / 2}" text-anchor="middle" fill="${_esc(fg)}" font-family="sans-serif" font-size="12" transform="rotate(-90 16 ${padT + plotH / 2})">${_esc(yLabel!)}</text>');
    }
    buf.writeln('</svg>');
    return buf.toString();
  }
}

// ---------------------------------------------------------------------------
// Interactive 2D Geometry Scene Protocol
// ---------------------------------------------------------------------------

/// Axis-aligned world-coordinate bounding box for a geometry scene.
class QudsGeoBounds {
  const QudsGeoBounds({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  double get width => maxX - minX;
  double get height => maxY - minY;

  Map<String, Object?> toJson() => {
        'minX': minX,
        'maxX': maxX,
        'minY': minY,
        'maxY': maxY,
      };

  static QudsGeoBounds fromJson(Map<String, Object?> json) => QudsGeoBounds(
        minX: (json['minX'] as num).toDouble(),
        maxX: (json['maxX'] as num).toDouble(),
        minY: (json['minY'] as num).toDouble(),
        maxY: (json['maxY'] as num).toDouble(),
      );
}

/// Interactive parameter declared by a Quds script (slider, draggable point,
/// toggle, or choice) so the host UI can render live controls and call
/// `session.updateInteractiveInputs(...)`.
class QudsInteractiveInput {
  const QudsInteractiveInput({
    required this.id,
    required this.kind,
    required this.value,
    this.label,
    this.min,
    this.max,
    this.step,
    this.options = const [],
  });

  final String id;
  final String kind; // 'draggablePoint' | 'slider' | 'toggle' | 'choice'
  final Object? value;
  final String? label;
  final double? min;
  final double? max;
  final double? step;
  final List<Object?> options;

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind,
        'value': value,
        if (label != null) 'label': label,
        if (min != null) 'min': min,
        if (max != null) 'max': max,
        if (step != null) 'step': step,
        if (options.isNotEmpty) 'options': options,
      };

  static QudsInteractiveInput fromJson(Map<String, Object?> json) =>
      QudsInteractiveInput(
        id: json['id'] as String,
        kind: json['kind'] as String,
        value: json['value'],
        label: json['label'] as String?,
        min: (json['min'] as num?)?.toDouble(),
        max: (json['max'] as num?)?.toDouble(),
        step: (json['step'] as num?)?.toDouble(),
        options: (json['options'] as List?) ?? const [],
      );
}

/// Base class for all 2D geometric primitives inside [QudsGeometrySceneOutput].
sealed class QudsGeoPrimitive {
  const QudsGeoPrimitive({required this.id, this.label});
  final String id;
  final String? label;
  String get kind;
  Map<String, Object?> toJson();

  static QudsGeoPrimitive fromJson(Map<String, Object?> json) {
    final kind = json['kind'] as String;
    return switch (kind) {
      'point' => QudsGeoPoint(
          id: json['id'] as String,
          x: (json['x'] as num).toDouble(),
          y: (json['y'] as num).toDouble(),
          label: json['label'] as String?,
          color: (json['color'] as String?) ?? '#2563EB',
          radius: (json['radius'] as num?)?.toDouble() ?? 5.0,
          draggable: (json['draggable'] as bool?) ?? false,
        ),
      'segment' => QudsGeoSegment(
          id: json['id'] as String,
          x1: (json['x1'] as num).toDouble(),
          y1: (json['y1'] as num).toDouble(),
          x2: (json['x2'] as num).toDouble(),
          y2: (json['y2'] as num).toDouble(),
          label: json['label'] as String?,
          color: (json['color'] as String?) ?? '#64748B',
          dashed: (json['dashed'] as bool?) ?? false,
          strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.0,
        ),
      'line' => QudsGeoLine(
          id: json['id'] as String,
          x1: (json['x1'] as num).toDouble(),
          y1: (json['y1'] as num).toDouble(),
          x2: (json['x2'] as num).toDouble(),
          y2: (json['y2'] as num).toDouble(),
          label: json['label'] as String?,
          color: (json['color'] as String?) ?? '#94A3B8',
          dashed: (json['dashed'] as bool?) ?? false,
        ),
      'circle' => QudsGeoCircle(
          id: json['id'] as String,
          cx: (json['cx'] as num).toDouble(),
          cy: (json['cy'] as num).toDouble(),
          radius: (json['radius'] as num).toDouble(),
          label: json['label'] as String?,
          stroke: (json['stroke'] as String?) ?? '#2563EB',
          fill: json['fill'] as String?,
          fillGradient: [
            for (final c in (json['fillGradient'] as List? ?? const [])) '$c',
          ],
          strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 1.8,
          glow: (json['glow'] as bool?) ?? false,
          shadow: (json['shadow'] as bool?) ?? false,
          dashed: (json['dashed'] as bool?) ?? false,
          texture: json['texture'] as String?,
        ),
      'rect' => QudsGeoRect(
          id: json['id'] as String,
          x: (json['x'] as num).toDouble(),
          y: (json['y'] as num).toDouble(),
          width: (json['width'] as num).toDouble(),
          height: (json['height'] as num).toDouble(),
          radius: (json['radius'] as num?)?.toDouble() ?? 0.0,
          label: json['label'] as String?,
          stroke: (json['stroke'] as String?) ?? '#38BDF8',
          fill: json['fill'] as String?,
          fillGradient: [
            for (final c in (json['fillGradient'] as List? ?? const [])) '$c',
          ],
          strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 1.8,
          glow: (json['glow'] as bool?) ?? false,
          shadow: (json['shadow'] as bool?) ?? false,
          texture: json['texture'] as String?,
        ),
      'sprite' => QudsGeoSprite(
          id: json['id'] as String,
          x: (json['x'] as num).toDouble(),
          y: (json['y'] as num).toDouble(),
          width: (json['width'] as num).toDouble(),
          height: (json['height'] as num).toDouble(),
          image: json['image'] as String,
          rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
          opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
          flipX: (json['flipX'] as bool?) ?? false,
          flipY: (json['flipY'] as bool?) ?? false,
          radius: (json['radius'] as num?)?.toDouble() ?? 0.0,
          tint: json['tint'] as String?,
          label: json['label'] as String?,
        ),
      'arc' => QudsGeoArc(
          id: json['id'] as String,
          cx: (json['cx'] as num).toDouble(),
          cy: (json['cy'] as num).toDouble(),
          radius: (json['radius'] as num).toDouble(),
          startAngle: (json['startAngle'] as num).toDouble(),
          endAngle: (json['endAngle'] as num).toDouble(),
          label: json['label'] as String?,
          color: (json['color'] as String?) ?? '#10B981',
        ),
      'polygon' => QudsGeoPolygon(
          id: json['id'] as String,
          points: [
            for (final pt in (json['points'] as List))
              (((pt as List)[0] as num).toDouble(), (pt[1] as num).toDouble()),
          ],
          label: json['label'] as String?,
          stroke: (json['stroke'] as String?) ?? '#2563EB',
          fill: json['fill'] as String?,
          fillGradient: [
            for (final c in (json['fillGradient'] as List? ?? const [])) '$c',
          ],
          strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 1.9,
          glow: (json['glow'] as bool?) ?? false,
          shadow: (json['shadow'] as bool?) ?? false,
          closed: (json['closed'] as bool?) ?? true,
        ),
      'vector' => QudsGeoVector(
          id: json['id'] as String,
          x1: (json['x1'] as num).toDouble(),
          y1: (json['y1'] as num).toDouble(),
          x2: (json['x2'] as num).toDouble(),
          y2: (json['y2'] as num).toDouble(),
          label: json['label'] as String?,
          color: (json['color'] as String?) ?? '#F59E0B',
        ),
      'angle' => QudsGeoAngle(
          id: json['id'] as String,
          ax: (json['ax'] as num).toDouble(),
          ay: (json['ay'] as num).toDouble(),
          vx: (json['vx'] as num).toDouble(),
          vy: (json['vy'] as num).toDouble(),
          bx: (json['bx'] as num).toDouble(),
          by: (json['by'] as num).toDouble(),
          degrees: (json['degrees'] as num).toDouble(),
          label: json['label'] as String?,
          color: (json['color'] as String?) ?? '#10B981',
          showDegrees: (json['showDegrees'] as bool?) ?? true,
        ),
      'curve' => QudsGeoCurve(
          id: json['id'] as String,
          points: [
            for (final pt in (json['points'] as List))
              (((pt as List)[0] as num).toDouble(), (pt[1] as num).toDouble()),
          ],
          label: json['label'] as String?,
          color: (json['color'] as String?) ?? '#8B5CF6',
          strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.0,
          gradientColors: [
            for (final c in (json['gradientColors'] as List? ?? const [])) '$c',
          ],
          pointColors: [
            for (final c in (json['pointColors'] as List? ?? const [])) '$c',
          ],
          progress: (json['progress'] as num?)?.toDouble() ?? 1.0,
          glow: (json['glow'] as bool?) ?? false,
          showHead: (json['showHead'] as bool?) ?? false,
        ),
      'label' => QudsGeoLabel(
          id: json['id'] as String,
          x: (json['x'] as num).toDouble(),
          y: (json['y'] as num).toDouble(),
          text: json['text'] as String,
          color: (json['color'] as String?) ?? '#F8FAFC',
          fontSize: (json['fontSize'] as num?)?.toDouble() ?? 11.5,
          bold: (json['bold'] as bool?) ?? false,
          align: (json['align'] as String?) ?? 'left',
          bg: json['bg'] as String?,
        ),
      _ => throw FormatException('Unknown geometry primitive kind: $kind'),
    };
  }
}

class QudsGeoPoint extends QudsGeoPrimitive {
  const QudsGeoPoint({
    required super.id,
    required this.x,
    required this.y,
    super.label,
    this.color = '#2563EB',
    this.radius = 5.0,
    this.draggable = false,
  });

  final double x;
  final double y;
  final String color;
  final double radius;
  final bool draggable;

  @override
  String get kind => 'point';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'x': x,
        'y': y,
        if (label != null) 'label': label,
        'color': color,
        'radius': radius,
        'draggable': draggable,
      };
}

class QudsGeoSegment extends QudsGeoPrimitive {
  const QudsGeoSegment({
    required super.id,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    super.label,
    this.color = '#64748B',
    this.dashed = false,
    this.strokeWidth = 2.0,
  });

  final double x1, y1, x2, y2;
  final String color;
  final bool dashed;
  final double strokeWidth;

  @override
  String get kind => 'segment';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'x1': x1,
        'y1': y1,
        'x2': x2,
        'y2': y2,
        if (label != null) 'label': label,
        'color': color,
        'dashed': dashed,
        'strokeWidth': strokeWidth,
      };
}

class QudsGeoLine extends QudsGeoPrimitive {
  const QudsGeoLine({
    required super.id,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    super.label,
    this.color = '#94A3B8',
    this.dashed = false,
  });

  final double x1, y1, x2, y2;
  final String color;
  final bool dashed;

  @override
  String get kind => 'line';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'x1': x1,
        'y1': y1,
        'x2': x2,
        'y2': y2,
        if (label != null) 'label': label,
        'color': color,
        'dashed': dashed,
      };
}

class QudsGeoCircle extends QudsGeoPrimitive {
  const QudsGeoCircle({
    required super.id,
    required this.cx,
    required this.cy,
    required this.radius,
    super.label,
    this.stroke = '#2563EB',
    this.fill,
    this.fillGradient = const [],
    this.strokeWidth = 1.8,
    this.glow = false,
    this.shadow = false,
    this.dashed = false,
    this.texture,
  });

  final double cx, cy, radius;
  final String stroke;
  final String? fill;
  final List<String> fillGradient;
  final double strokeWidth;
  final bool glow;
  final bool shadow;
  final bool dashed;
  final String? texture;

  @override
  String get kind => 'circle';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'cx': cx,
        'cy': cy,
        'radius': radius,
        if (label != null) 'label': label,
        'stroke': stroke,
        if (fill != null) 'fill': fill,
        if (fillGradient.isNotEmpty) 'fillGradient': fillGradient,
        if (strokeWidth != 1.8) 'strokeWidth': strokeWidth,
        if (glow) 'glow': glow,
        if (shadow) 'shadow': shadow,
        'dashed': dashed,
        if (texture != null) 'texture': texture,
      };
}

class QudsGeoRect extends QudsGeoPrimitive {
  const QudsGeoRect({
    required super.id,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.radius = 0.0,
    super.label,
    this.stroke = '#38BDF8',
    this.fill,
    this.fillGradient = const [],
    this.strokeWidth = 1.8,
    this.glow = false,
    this.shadow = false,
    this.texture,
  });

  /// Center `(x, y)` and `(width, height)` in world coordinates.
  final double x, y, width, height, radius;
  final String stroke;
  final String? fill;
  final List<String> fillGradient;
  final double strokeWidth;
  final bool glow;
  final bool shadow;
  final String? texture;

  @override
  String get kind => 'rect';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        if (radius != 0.0) 'radius': radius,
        if (label != null) 'label': label,
        'stroke': stroke,
        if (fill != null) 'fill': fill,
        if (fillGradient.isNotEmpty) 'fillGradient': fillGradient,
        if (strokeWidth != 1.8) 'strokeWidth': strokeWidth,
        if (glow) 'glow': glow,
        if (shadow) 'shadow': shadow,
        if (texture != null) 'texture': texture,
      };
}

/// 2D textured image sprite placed at `(x, y)` with `(width, height)` in world
/// coordinates, backed by a workspace asset path or Base64 data URI.
class QudsGeoSprite extends QudsGeoPrimitive {
  const QudsGeoSprite({
    required super.id,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.image,
    this.rotation = 0.0,
    this.opacity = 1.0,
    this.flipX = false,
    this.flipY = false,
    this.radius = 0.0,
    this.tint,
    super.label,
  });

  final double x, y, width, height;
  final String image;
  final double rotation;
  final double opacity;
  final bool flipX;
  final bool flipY;
  final double radius;
  final String? tint;

  @override
  String get kind => 'sprite';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'image': image,
        if (rotation != 0.0) 'rotation': rotation,
        if (opacity != 1.0) 'opacity': opacity,
        if (flipX) 'flipX': flipX,
        if (flipY) 'flipY': flipY,
        if (radius != 0.0) 'radius': radius,
        if (tint != null) 'tint': tint,
        if (label != null) 'label': label,
      };
}

class QudsGeoArc extends QudsGeoPrimitive {
  const QudsGeoArc({
    required super.id,
    required this.cx,
    required this.cy,
    required this.radius,
    required this.startAngle,
    required this.endAngle,
    super.label,
    this.color = '#10B981',
  });

  final double cx, cy, radius, startAngle, endAngle;
  final String color;

  @override
  String get kind => 'arc';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'cx': cx,
        'cy': cy,
        'radius': radius,
        'startAngle': startAngle,
        'endAngle': endAngle,
        if (label != null) 'label': label,
        'color': color,
      };
}

class QudsGeoPolygon extends QudsGeoPrimitive {
  const QudsGeoPolygon({
    required super.id,
    required this.points,
    super.label,
    this.stroke = '#2563EB',
    this.fill,
    this.fillGradient = const [],
    this.strokeWidth = 1.9,
    this.glow = false,
    this.shadow = false,
    this.closed = true,
  });

  final List<(double, double)> points;
  final String stroke;
  final String? fill;
  final List<String> fillGradient;
  final double strokeWidth;
  final bool glow;
  final bool shadow;
  final bool closed;

  @override
  String get kind => 'polygon';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'points': [
          for (final p in points) [p.$1, p.$2]
        ],
        if (label != null) 'label': label,
        'stroke': stroke,
        if (fill != null) 'fill': fill,
        if (fillGradient.isNotEmpty) 'fillGradient': fillGradient,
        if (strokeWidth != 1.9) 'strokeWidth': strokeWidth,
        if (glow) 'glow': glow,
        if (shadow) 'shadow': shadow,
        'closed': closed,
      };
}

class QudsGeoVector extends QudsGeoPrimitive {
  const QudsGeoVector({
    required super.id,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    super.label,
    this.color = '#F59E0B',
  });

  final double x1, y1, x2, y2;
  final String color;

  @override
  String get kind => 'vector';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'x1': x1,
        'y1': y1,
        'x2': x2,
        'y2': y2,
        if (label != null) 'label': label,
        'color': color,
      };
}

class QudsGeoAngle extends QudsGeoPrimitive {
  const QudsGeoAngle({
    required super.id,
    required this.ax,
    required this.ay,
    required this.vx,
    required this.vy,
    required this.bx,
    required this.by,
    required this.degrees,
    super.label,
    this.color = '#10B981',
    this.showDegrees = true,
  });

  final double ax, ay, vx, vy, bx, by, degrees;
  final String color;
  final bool showDegrees;

  @override
  String get kind => 'angle';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'ax': ax,
        'ay': ay,
        'vx': vx,
        'vy': vy,
        'bx': bx,
        'by': by,
        'degrees': degrees,
        if (label != null) 'label': label,
        'color': color,
        'showDegrees': showDegrees,
      };
}

class QudsGeoCurve extends QudsGeoPrimitive {
  const QudsGeoCurve({
    required super.id,
    required this.points,
    super.label,
    this.color = '#8B5CF6',
    this.strokeWidth = 2.0,
    this.gradientColors = const [],
    this.pointColors = const [],
    this.progress = 1.0,
    this.glow = false,
    this.showHead = false,
  });

  final List<(double, double)> points;
  final String color;
  final double strokeWidth;

  /// Optional multi-stop color gradient sampled smoothly along the curve
  /// (from point 0 to the last point).
  final List<String> gradientColors;

  /// Optional explicit per-point hex colors (`pointColors.length == points.length`).
  final List<String> pointColors;

  /// Progressive drawing ratio in `[0.0, 1.0]` (`1.0` draws the full curve;
  /// animating `0.0 -> 1.0` draws smoothly from the first point to the last).
  final double progress;

  /// Whether to render a luminous outer glow bloom along the curve.
  final bool glow;

  /// Whether to render a moving pen-head indicator dot at the live drawing tip.
  final bool showHead;

  /// Computes the active visible slice of [points] up to [progress] (with smooth
  /// linear interpolation of the final tip point).
  List<(double, double)> visiblePoints() {
    if (points.isEmpty) return const [];
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.0) return [points.first];
    if (p >= 1.0 || points.length == 1) return points;
    final exactIdx = p * (points.length - 1);
    final lastFull = exactIdx.floor();
    final frac = exactIdx - lastFull;
    final out = points.sublist(0, lastFull + 1);
    if (frac > 1e-6 && lastFull + 1 < points.length) {
      final a = points[lastFull];
      final b = points[lastFull + 1];
      out.add((a.$1 + (b.$1 - a.$1) * frac, a.$2 + (b.$2 - a.$2) * frac));
    }
    return out;
  }

  /// Resolves the hex color at normalized position [t] in `[0.0, 1.0]` or vertex [index].
  String colorAt(int index, double t) {
    if (pointColors.isNotEmpty) {
      return pointColors[index.clamp(0, pointColors.length - 1)];
    }
    if (gradientColors.length >= 2) {
      return qudsSampleGradientHex(gradientColors, t);
    }
    if (gradientColors.length == 1) return gradientColors.first;
    return color;
  }

  @override
  String get kind => 'curve';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'points': [
          for (final p in points) [p.$1, p.$2]
        ],
        if (label != null) 'label': label,
        'color': color,
        'strokeWidth': strokeWidth,
        if (gradientColors.isNotEmpty) 'gradientColors': gradientColors,
        if (pointColors.isNotEmpty) 'pointColors': pointColors,
        if (progress != 1.0) 'progress': progress,
        if (glow) 'glow': glow,
        if (showHead) 'showHead': showHead,
      };
}

class QudsGeoLabel extends QudsGeoPrimitive {
  const QudsGeoLabel({
    required super.id,
    required this.x,
    required this.y,
    required this.text,
    this.color = '#F8FAFC',
    this.fontSize = 11.5,
    this.bold = false,
    this.align = 'left',
    this.bg,
  }) : super(label: text);

  final double x, y;
  final String text;
  final String color;
  final double fontSize;
  final bool bold;
  final String align;
  final String? bg;

  @override
  String get kind => 'label';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'x': x,
        'y': y,
        'text': text,
        'color': color,
        if (fontSize != 11.5) 'fontSize': fontSize,
        if (bold) 'bold': bold,
        if (align != 'left') 'align': align,
        if (bg != null) 'bg': bg,
      };
}

/// Live key-value telemetry reading attached to a [QudsGeometrySceneOutput]
/// (for monitoring physical measurements, coordinates, energy, or progress).
class QudsTelemetryReading {
  const QudsTelemetryReading({
    required this.label,
    required this.value,
    this.unit,
    this.color,
  });

  final String label;
  final String value;
  final String? unit;
  final String? color;

  Map<String, Object?> toJson() => {
        'label': label,
        'value': value,
        if (unit != null) 'unit': unit,
        if (color != null) 'color': color,
      };

  static QudsTelemetryReading fromJson(Map<String, Object?> json) =>
      QudsTelemetryReading(
        label: '${json['label'] ?? ''}',
        value: '${json['value'] ?? ''}',
        unit: json['unit'] as String?,
        color: json['color'] as String?,
      );
}

/// Interactive 2D geometry scene output supporting draggable points, parameter
/// sliders, live telemetry readings, auto-fitted or fixed world bounds, full
/// JSON round-trip, and SVG rendering.
class QudsGeometrySceneOutput extends QudsOutput {
  const QudsGeometrySceneOutput({
    required this.primitives,
    required this.bounds,
    this.interactiveInputs = const [],
    this.readings = const [],
    this.hudLabels = const [],
    this.hudBars = const [],
    this.textures = const {},
    this.backgroundColor,
    this.backgroundGradient = const [],
    this.animation,
    this.title,
    this.showGrid = true,
    this.showAxes = true,
    this.interactive = true,
    this.interactiveTouch = false,
  });

  final List<QudsGeoPrimitive> primitives;
  final QudsGeoBounds bounds;
  final List<QudsInteractiveInput> interactiveInputs;
  final List<QudsTelemetryReading> readings;
  final List<QudsHudLabel3D> hudLabels;
  final List<QudsHudBar3D> hudBars;
  final Map<String, String> textures;
  final String? backgroundColor;
  final List<String> backgroundGradient;
  final QudsAnimationSpec? animation;
  final String? title;
  final bool showGrid;
  final bool showAxes;
  final bool interactive;
  final bool interactiveTouch;

  @override
  String get kind => 'geometry_scene';

  /// Looks up a primitive by its hit-test [id].
  QudsGeoPrimitive? findPrimitive(String id) {
    for (final p in primitives) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// All draggable handle points in this scene.
  List<QudsGeoPoint> get draggablePoints => [
        for (final p in primitives)
          if (p is QudsGeoPoint && p.draggable) p,
      ];

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        'showGrid': showGrid,
        'showAxes': showAxes,
        'interactive': interactive,
        if (interactiveTouch) 'interactiveTouch': interactiveTouch,
        if (backgroundColor != null) 'backgroundColor': backgroundColor,
        if (backgroundGradient.isNotEmpty)
          'backgroundGradient': backgroundGradient,
        'bounds': bounds.toJson(),
        if (animation != null) 'animation': animation!.toJson(),
        'interactiveInputs': [for (final i in interactiveInputs) i.toJson()],
        if (readings.isNotEmpty)
          'readings': [for (final r in readings) r.toJson()],
        if (hudLabels.isNotEmpty)
          'hudLabels': [for (final h in hudLabels) h.toJson()],
        if (hudBars.isNotEmpty)
          'hudBars': [for (final b in hudBars) b.toJson()],
        if (textures.isNotEmpty) 'textures': textures,
        'primitives': [for (final p in primitives) p.toJson()],
      };

  static QudsGeometrySceneOutput fromJson(Map<String, Object?> json) =>
      QudsGeometrySceneOutput(
        title: json['title'] as String?,
        showGrid: (json['showGrid'] as bool?) ?? true,
        showAxes: (json['showAxes'] as bool?) ?? true,
        interactive: (json['interactive'] as bool?) ?? true,
        interactiveTouch: (json['interactiveTouch'] as bool?) ?? false,
        backgroundColor: json['backgroundColor'] as String?,
        backgroundGradient: [
          for (final c in (json['backgroundGradient'] as List? ?? const []))
            '$c',
        ],
        bounds: QudsGeoBounds.fromJson(
            (json['bounds'] as Map).cast<String, Object?>()),
        animation: json['animation'] is Map
            ? QudsAnimationSpec.fromJson(
                (json['animation'] as Map).cast<String, Object?>())
            : null,
        interactiveInputs: [
          for (final raw in (json['interactiveInputs'] as List? ?? const []))
            QudsInteractiveInput.fromJson((raw as Map).cast<String, Object?>()),
        ],
        readings: [
          for (final raw in (json['readings'] as List? ?? const []))
            QudsTelemetryReading.fromJson((raw as Map).cast<String, Object?>()),
        ],
        hudLabels: [
          for (final raw in (json['hudLabels'] as List? ?? const []))
            QudsHudLabel3D.fromJson((raw as Map).cast<String, Object?>()),
        ],
        hudBars: [
          for (final raw in (json['hudBars'] as List? ?? const []))
            QudsHudBar3D.fromJson((raw as Map).cast<String, Object?>()),
        ],
        textures: {
          for (final e in ((json['textures'] as Map?) ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
        primitives: [
          for (final raw in (json['primitives'] as List? ?? const []))
            QudsGeoPrimitive.fromJson((raw as Map).cast<String, Object?>()),
        ],
      );

  /// Renders a clean, crisp SVG representation of the geometric scene.
  String toSvg({int width = 640, int height = 420}) {
    const pad = 40.0;
    final viewW = width - pad * 2;
    final viewH = height - pad * 2;
    final scale = math.min(
      viewW / math.max(bounds.width, 1e-6),
      viewH / math.max(bounds.height, 1e-6),
    );
    final midX = (bounds.minX + bounds.maxX) / 2;
    final midY = (bounds.minY + bounds.maxY) / 2;
    double sx(double x) => width / 2 + (x - midX) * scale;
    double sy(double y) => height / 2 - (y - midY) * scale;

    final buf = StringBuffer()
      ..writeln(
          '<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height">')
      ..writeln(
          '<rect width="100%" height="100%" fill="${_esc(backgroundColor ?? '#0F172A')}"/>');

    if (showAxes) {
      final ox = sx(0);
      final oy = sy(0);
      buf.writeln(
          '<line x1="0" y1="${oy.toStringAsFixed(1)}" x2="$width" y2="${oy.toStringAsFixed(1)}" stroke="#334155" stroke-width="1"/>');
      buf.writeln(
          '<line x1="${ox.toStringAsFixed(1)}" y1="0" x2="${ox.toStringAsFixed(1)}" y2="$height" stroke="#334155" stroke-width="1"/>');
    }

    if (title != null && title!.isNotEmpty) {
      buf.writeln(
          '<text x="${width / 2}" y="22" text-anchor="middle" fill="#F8FAFC" font-family="sans-serif" font-size="14" font-weight="600">${_esc(title!)}</text>');
    }

    for (final p in primitives) {
      switch (p) {
        case QudsGeoPolygon():
          final pts = [
            for (final pt in p.points)
              '${sx(pt.$1).toStringAsFixed(2)},${sy(pt.$2).toStringAsFixed(2)}'
          ].join(' ');
          final tag = p.closed ? 'polygon' : 'polyline';
          buf.writeln(
              '<$tag data-id="${_esc(p.id)}" points="$pts" fill="${_esc(p.fill ?? 'none')}" stroke="${_esc(p.stroke)}" stroke-width="2"/>');
        case QudsGeoCircle():
          buf.writeln(
              '<circle data-id="${_esc(p.id)}" cx="${sx(p.cx).toStringAsFixed(2)}" cy="${sy(p.cy).toStringAsFixed(2)}" r="${(p.radius * scale).toStringAsFixed(2)}" fill="${_esc(p.fill ?? 'none')}" stroke="${_esc(p.stroke)}" stroke-width="${p.strokeWidth}"${p.dashed ? ' stroke-dasharray="5,4"' : ''}/>');
        case QudsGeoRect():
          final rx = sx(p.x - p.width / 2);
          final ry = sy(p.y + p.height / 2);
          final rw = p.width * scale;
          final rh = p.height * scale;
          final cr = p.radius * scale;
          buf.writeln(
              '<rect data-id="${_esc(p.id)}" x="${rx.toStringAsFixed(2)}" y="${ry.toStringAsFixed(2)}" width="${rw.toStringAsFixed(2)}" height="${rh.toStringAsFixed(2)}" rx="${cr.toStringAsFixed(2)}" fill="${_esc(p.fill ?? (p.fillGradient.isNotEmpty ? p.fillGradient.first : 'none'))}" stroke="${_esc(p.stroke)}" stroke-width="${p.strokeWidth}"/>');
        case QudsGeoSprite():
          final rx = sx(p.x - p.width / 2);
          final ry = sy(p.y + p.height / 2);
          final rw = p.width * scale;
          final rh = p.height * scale;
          final href = textures[p.image] ?? p.image;
          buf.writeln(
              '<image data-id="${_esc(p.id)}" x="${rx.toStringAsFixed(2)}" y="${ry.toStringAsFixed(2)}" width="${rw.toStringAsFixed(2)}" height="${rh.toStringAsFixed(2)}" href="${_esc(href)}" opacity="${p.opacity.toStringAsFixed(2)}"/>');
        case QudsGeoSegment():
          buf.writeln(
              '<line data-id="${_esc(p.id)}" x1="${sx(p.x1).toStringAsFixed(2)}" y1="${sy(p.y1).toStringAsFixed(2)}" x2="${sx(p.x2).toStringAsFixed(2)}" y2="${sy(p.y2).toStringAsFixed(2)}" stroke="${_esc(p.color)}" stroke-width="${p.strokeWidth}"${p.dashed ? ' stroke-dasharray="5,4"' : ''}/>');
        case QudsGeoLine():
          final dx = p.x2 - p.x1;
          final dy = p.y2 - p.y1;
          final extend = math.max(bounds.width, bounds.height) * 4;
          final len = math.sqrt(dx * dx + dy * dy);
          if (len > 1e-12) {
            final ux = dx / len;
            final uy = dy / len;
            buf.writeln(
                '<line data-id="${_esc(p.id)}" x1="${sx(p.x1 - ux * extend).toStringAsFixed(2)}" y1="${sy(p.y1 - uy * extend).toStringAsFixed(2)}" x2="${sx(p.x1 + ux * extend).toStringAsFixed(2)}" y2="${sy(p.y1 + uy * extend).toStringAsFixed(2)}" stroke="${_esc(p.color)}" stroke-width="1.5"${p.dashed ? ' stroke-dasharray="5,4"' : ''}/>');
          }
        case QudsGeoVector():
          buf.writeln(
              '<line data-id="${_esc(p.id)}" x1="${sx(p.x1).toStringAsFixed(2)}" y1="${sy(p.y1).toStringAsFixed(2)}" x2="${sx(p.x2).toStringAsFixed(2)}" y2="${sy(p.y2).toStringAsFixed(2)}" stroke="${_esc(p.color)}" stroke-width="2.2"/>');
        case QudsGeoCurve():
          final visible = p.visiblePoints();
          if (visible.length >= 2) {
            final hasMultiColor =
                p.gradientColors.length >= 2 || p.pointColors.isNotEmpty;
            if (hasMultiColor) {
              final denom = math.max(1, p.points.length - 1);
              for (var i = 0; i < visible.length - 1; i++) {
                final t = (i / denom).clamp(0.0, 1.0);
                final segColor = p.colorAt(i, t);
                final a = visible[i];
                final b = visible[i + 1];
                buf.writeln(
                    '<line data-id="${_esc(p.id)}_$i" x1="${sx(a.$1).toStringAsFixed(2)}" y1="${sy(a.$2).toStringAsFixed(2)}" x2="${sx(b.$1).toStringAsFixed(2)}" y2="${sy(b.$2).toStringAsFixed(2)}" stroke="${_esc(segColor)}" stroke-width="${p.strokeWidth}" stroke-linecap="round"/>');
              }
            } else {
              final pts = [
                for (final pt in visible)
                  '${sx(pt.$1).toStringAsFixed(2)},${sy(pt.$2).toStringAsFixed(2)}'
              ].join(' ');
              buf.writeln(
                  '<polyline data-id="${_esc(p.id)}" fill="none" stroke="${_esc(p.color)}" stroke-width="${p.strokeWidth}" points="$pts"/>');
            }
            if (p.showHead) {
              final tip = visible.last;
              final headColor =
                  p.colorAt(visible.length - 1, p.progress.clamp(0.0, 1.0));
              buf.writeln(
                  '<circle data-id="${_esc(p.id)}_head" cx="${sx(tip.$1).toStringAsFixed(2)}" cy="${sy(tip.$2).toStringAsFixed(2)}" r="5" fill="${_esc(headColor)}" stroke="#FFFFFF" stroke-width="1.5"/>');
            }
          }
        case QudsGeoArc():
          final x1 = sx(p.cx + p.radius * math.cos(p.startAngle));
          final y1 = sy(p.cy + p.radius * math.sin(p.startAngle));
          final x2 = sx(p.cx + p.radius * math.cos(p.endAngle));
          final y2 = sy(p.cy + p.radius * math.sin(p.endAngle));
          final r = p.radius * scale;
          buf.writeln(
              '<path data-id="${_esc(p.id)}" d="M ${x1.toStringAsFixed(2)} ${y1.toStringAsFixed(2)} A ${r.toStringAsFixed(2)} ${r.toStringAsFixed(2)} 0 0 0 ${x2.toStringAsFixed(2)} ${y2.toStringAsFixed(2)}" fill="none" stroke="${_esc(p.color)}" stroke-width="2"/>');
        case QudsGeoAngle():
          final text = p.label ??
              (p.showDegrees ? '${p.degrees.toStringAsFixed(1)}°' : '');
          if (text.isNotEmpty) {
            buf.writeln(
                '<text data-id="${_esc(p.id)}" x="${(sx(p.vx) + 12).toStringAsFixed(2)}" y="${(sy(p.vy) - 10).toStringAsFixed(2)}" fill="${_esc(p.color)}" font-family="sans-serif" font-size="11">${_esc(text)}</text>');
          }
        case QudsGeoPoint():
          final cx = sx(p.x);
          final cy = sy(p.y);
          buf.writeln(
              '<circle data-id="${_esc(p.id)}" data-draggable="${p.draggable}" cx="${cx.toStringAsFixed(2)}" cy="${cy.toStringAsFixed(2)}" r="${p.radius}" fill="${_esc(p.color)}" stroke="#FFFFFF" stroke-width="${p.draggable ? 2 : 1}"/>');
          if (p.label != null && p.label!.isNotEmpty) {
            buf.writeln(
                '<text x="${(cx + p.radius + 4).toStringAsFixed(2)}" y="${(cy - p.radius - 2).toStringAsFixed(2)}" fill="#F8FAFC" font-family="sans-serif" font-size="12">${_esc(p.label!)}</text>');
          }
        case QudsGeoLabel():
          buf.writeln(
              '<text data-id="${_esc(p.id)}" x="${sx(p.x).toStringAsFixed(2)}" y="${sy(p.y).toStringAsFixed(2)}" fill="${_esc(p.color)}" font-family="sans-serif" font-size="12">${_esc(p.text)}</text>');
      }
    }

    buf.writeln('</svg>');
    return buf.toString();
  }
}

/// Samples a multi-stop hex color gradient at [t] in `[0.0, 1.0]`.
String qudsSampleGradientHex(List<String> colors, double t) {
  if (colors.isEmpty) return '#8B5CF6';
  if (colors.length == 1) return colors.first;
  final clamped = t.clamp(0.0, 1.0);
  final scaled = clamped * (colors.length - 1);
  final idx = scaled.floor().clamp(0, colors.length - 2);
  final frac = scaled - idx;
  return qudsLerpHexColor(colors[idx], colors[idx + 1], frac);
}

/// Linearly interpolates two `#RRGGBB` hex colors at [t] in `[0.0, 1.0]`.
String qudsLerpHexColor(String c1, String c2, double t) {
  final a = _parseHexRgb(c1);
  final b = _parseHexRgb(c2);
  final clamped = t.clamp(0.0, 1.0);
  final r = (a.$1 + (b.$1 - a.$1) * clamped).round().clamp(0, 255);
  final g = (a.$2 + (b.$2 - a.$2) * clamped).round().clamp(0, 255);
  final bl = (a.$3 + (b.$3 - a.$3) * clamped).round().clamp(0, 255);
  return '#${r.toRadixString(16).padLeft(2, '0').toUpperCase()}'
      '${g.toRadixString(16).padLeft(2, '0').toUpperCase()}'
      '${bl.toRadixString(16).padLeft(2, '0').toUpperCase()}';
}

(int, int, int) _parseHexRgb(String raw) {
  var hex = raw.trim().replaceFirst('#', '');
  if (hex.length == 8) hex = hex.substring(2);
  if (hex.length == 3) {
    hex = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
  }
  if (hex.length != 6) return (139, 92, 246);
  final v = int.tryParse(hex, radix: 16);
  if (v == null) return (139, 92, 246);
  return ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF);
}

// ---------------------------------------------------------------------------
// Animation Loop, 3D Surface, Vector Field, Graph & Micro-App Form Outputs
// ---------------------------------------------------------------------------

/// Metadata declaring a live frame-stepped animation/simulation loop
/// (driven by `QudsSession.stepFrame(dt)` or `QudsSession.runTimeline(...)`).
class QudsAnimationSpec {
  const QudsAnimationSpec({
    this.fps = 60,
    this.duration,
    this.loop = true,
    this.autoPlay = true,
    this.playing = true,
    this.time = 0.0,
    this.dt = 1.0 / 60.0,
    this.frame = 0,
  });

  final int fps;
  final double? duration;
  final bool loop;
  final bool autoPlay;
  final bool playing;
  final double time;
  final double dt;
  final int frame;

  /// Normalized timeline progress in `[0.0, 1.0]` when [duration] is set.
  double get progress => (duration != null && duration! > 0)
      ? (time / duration!).clamp(0.0, 1.0)
      : 0.0;

  Map<String, Object?> toJson() => {
        'fps': fps,
        if (duration != null) 'duration': duration,
        'loop': loop,
        'autoPlay': autoPlay,
        'playing': playing,
        'time': time,
        'dt': dt,
        'frame': frame,
      };

  static QudsAnimationSpec fromJson(Map<String, Object?> json) =>
      QudsAnimationSpec(
        fps: (json['fps'] as num?)?.toInt() ?? 60,
        duration: (json['duration'] as num?)?.toDouble(),
        loop: (json['loop'] as bool?) ?? true,
        autoPlay: (json['autoPlay'] as bool?) ?? true,
        playing: (json['playing'] as bool?) ?? true,
        time: (json['time'] as num?)?.toDouble() ?? 0.0,
        dt: (json['dt'] as num?)?.toDouble() ?? (1.0 / 60.0),
        frame: (json['frame'] as num?)?.toInt() ?? 0,
      );
}

/// One 3D parametric curve or trajectory inside a [QudsSurface3DOutput].
class QudsCurve3D {
  const QudsCurve3D({
    required this.xs,
    required this.ys,
    required this.zs,
    this.name = '',
    this.color = '#38BDF8',
    this.gradientColor,
    this.strokeWidth = 2.6,
    this.glow = true,
  });

  final List<double> xs;
  final List<double> ys;
  final List<double> zs;
  final String name;
  final String color;
  final String? gradientColor;
  final double strokeWidth;
  final bool glow;

  Map<String, Object?> toJson() => {
        'name': name,
        'color': color,
        if (gradientColor != null) 'gradientColor': gradientColor,
        'strokeWidth': strokeWidth,
        'glow': glow,
        'xs': xs,
        'ys': ys,
        'zs': zs,
      };

  static QudsCurve3D fromJson(Map<String, Object?> json) => QudsCurve3D(
        name: (json['name'] as String?) ?? '',
        color: (json['color'] as String?) ?? '#38BDF8',
        gradientColor: json['gradientColor'] as String?,
        strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.6,
        glow: (json['glow'] as bool?) ?? true,
        xs: [
          for (final v in (json['xs'] as List? ?? const []))
            (v as num).toDouble()
        ],
        ys: [
          for (final v in (json['ys'] as List? ?? const []))
            (v as num).toDouble()
        ],
        zs: [
          for (final v in (json['zs'] as List? ?? const []))
            (v as num).toDouble()
        ],
      );
}

/// One 3D scatter / bubble point cloud inside a [QudsSurface3DOutput].
class QudsScatter3D {
  const QudsScatter3D({
    required this.xs,
    required this.ys,
    required this.zs,
    this.name = '',
    this.color = '#F59E0B',
    this.size = 5.0,
    this.sizes = const [],
    this.dropLines = false,
    this.colorByZ = true,
  });

  final List<double> xs;
  final List<double> ys;
  final List<double> zs;
  final String name;
  final String color;
  final double size;
  final List<double> sizes;
  final bool dropLines;
  final bool colorByZ;

  Map<String, Object?> toJson() => {
        'name': name,
        'color': color,
        'size': size,
        if (sizes.isNotEmpty) 'sizes': sizes,
        'dropLines': dropLines,
        'colorByZ': colorByZ,
        'xs': xs,
        'ys': ys,
        'zs': zs,
      };

  static QudsScatter3D fromJson(Map<String, Object?> json) => QudsScatter3D(
        name: (json['name'] as String?) ?? '',
        color: (json['color'] as String?) ?? '#F59E0B',
        size: (json['size'] as num?)?.toDouble() ?? 5.0,
        sizes: [
          for (final v in (json['sizes'] as List? ?? const []))
            (v as num).toDouble()
        ],
        dropLines: (json['dropLines'] as bool?) ?? false,
        colorByZ: (json['colorByZ'] as bool?) ?? true,
        xs: [
          for (final v in (json['xs'] as List? ?? const []))
            (v as num).toDouble()
        ],
        ys: [
          for (final v in (json['ys'] as List? ?? const []))
            (v as num).toDouble()
        ],
        zs: [
          for (final v in (json['zs'] as List? ?? const []))
            (v as num).toDouble()
        ],
      );
}

/// One 3D bar prism inside a [QudsSurface3DOutput].
class QudsBar3D {
  const QudsBar3D({
    required this.x,
    required this.y,
    required this.value,
    this.color,
    this.label = '',
  });

  final double x;
  final double y;
  final double value;
  final String? color;
  final String label;

  Map<String, Object?> toJson() => {
        'x': x,
        'y': y,
        'value': value,
        if (color != null) 'color': color,
        'label': label,
      };

  static QudsBar3D fromJson(Map<String, Object?> json) => QudsBar3D(
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        value: (json['value'] as num).toDouble(),
        color: json['color'] as String?,
        label: (json['label'] as String?) ?? '',
      );
}

/// 3D chart/surface output supporting heightmap surfaces, 3D parametric curves,
/// 3D scatter clouds, 3D bar prisms, full styling, lighting, interactivity, and animation.
class QudsSurface3DOutput extends QudsOutput {
  const QudsSurface3DOutput({
    required this.xs,
    required this.ys,
    required this.zs,
    this.title,
    this.subtitle,
    this.xLabel = 'X',
    this.yLabel = 'Y',
    this.zLabel = 'Z',
    this.colorMap = 'viridis',
    this.wireframe = true,
    this.wireframeColor,
    this.wireframeWidth = 0.7,
    this.shading = 'lit',
    this.lighting = 0.75,
    this.opacity = 0.92,
    this.theme = 'auto',
    this.background,
    this.axisColor,
    this.gridColor,
    this.textColor,
    this.projection = 'perspective',
    this.yaw = 0.68,
    this.pitch = 0.54,
    this.zoom = 1.0,
    this.showAxes = true,
    this.showColorBar = true,
    this.showFloorGrid = true,
    this.interactive = true,
    this.autoRotate = false,
    this.autoRotateSpeed = 0.45,
    this.animate = false,
    this.animateMs = 1500,
    this.animateStyle = 'rise',
    this.curves = const [],
    this.scatters = const [],
    this.bars = const [],
    this.xLabels = const [],
    this.yLabels = const [],
    this.interactiveInputs = const [],
    this.animation,
  });

  final List<double> xs;
  final List<double> ys;
  final List<List<double>> zs;
  final String? title;
  final String? subtitle;
  final String xLabel;
  final String yLabel;
  final String zLabel;
  final String colorMap;
  final bool wireframe;
  final String? wireframeColor;
  final double wireframeWidth;

  /// `'lit' | 'flat' | 'contour' | 'wireframe'`
  final String shading;
  final double lighting;
  final double opacity;

  /// `'auto' | 'dark' | 'light' | 'scientific' | 'neon' | 'paper' | 'midnight' | 'ocean'`
  final String theme;
  final String? background;
  final String? axisColor;
  final String? gridColor;
  final String? textColor;

  /// `'perspective' | 'orthographic'`
  final String projection;
  final double yaw;
  final double pitch;
  final double zoom;
  final bool showAxes;
  final bool showColorBar;
  final bool showFloorGrid;
  final bool interactive;
  final bool autoRotate;
  final double autoRotateSpeed;
  final bool animate;
  final int animateMs;

  /// `'rise' | 'sweep' | 'build'`
  final String animateStyle;
  final List<QudsCurve3D> curves;
  final List<QudsScatter3D> scatters;
  final List<QudsBar3D> bars;
  final List<String> xLabels;
  final List<String> yLabels;
  final List<QudsInteractiveInput> interactiveInputs;
  final QudsAnimationSpec? animation;

  @override
  String get kind => 'surface3d';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        if (subtitle != null) 'subtitle': subtitle,
        'xLabel': xLabel,
        'yLabel': yLabel,
        'zLabel': zLabel,
        'colorMap': colorMap,
        'wireframe': wireframe,
        if (wireframeColor != null) 'wireframeColor': wireframeColor,
        'wireframeWidth': wireframeWidth,
        'shading': shading,
        'lighting': lighting,
        'opacity': opacity,
        'theme': theme,
        if (background != null) 'background': background,
        if (axisColor != null) 'axisColor': axisColor,
        if (gridColor != null) 'gridColor': gridColor,
        if (textColor != null) 'textColor': textColor,
        'projection': projection,
        'yaw': yaw,
        'pitch': pitch,
        'zoom': zoom,
        'showAxes': showAxes,
        'showColorBar': showColorBar,
        'showFloorGrid': showFloorGrid,
        'interactive': interactive,
        'autoRotate': autoRotate,
        'autoRotateSpeed': autoRotateSpeed,
        'animate': animate,
        'animateMs': animateMs,
        'animateStyle': animateStyle,
        'xs': xs,
        'ys': ys,
        'zs': zs,
        if (curves.isNotEmpty) 'curves': [for (final c in curves) c.toJson()],
        if (scatters.isNotEmpty)
          'scatters': [for (final s in scatters) s.toJson()],
        if (bars.isNotEmpty) 'bars': [for (final b in bars) b.toJson()],
        if (xLabels.isNotEmpty) 'xLabels': xLabels,
        if (yLabels.isNotEmpty) 'yLabels': yLabels,
        if (animation != null) 'animation': animation!.toJson(),
        'interactiveInputs': [for (final i in interactiveInputs) i.toJson()],
      };

  static QudsSurface3DOutput fromJson(Map<String, Object?> json) =>
      QudsSurface3DOutput(
        title: json['title'] as String?,
        subtitle: json['subtitle'] as String?,
        xLabel: (json['xLabel'] as String?) ?? 'X',
        yLabel: (json['yLabel'] as String?) ?? 'Y',
        zLabel: (json['zLabel'] as String?) ?? 'Z',
        colorMap: (json['colorMap'] as String?) ?? 'viridis',
        wireframe: (json['wireframe'] as bool?) ?? true,
        wireframeColor: json['wireframeColor'] as String?,
        wireframeWidth: (json['wireframeWidth'] as num?)?.toDouble() ?? 0.7,
        shading: (json['shading'] as String?) ?? 'lit',
        lighting: (json['lighting'] as num?)?.toDouble() ?? 0.75,
        opacity: (json['opacity'] as num?)?.toDouble() ?? 0.92,
        theme: (json['theme'] as String?) ?? 'auto',
        background: json['background'] as String?,
        axisColor: json['axisColor'] as String?,
        gridColor: json['gridColor'] as String?,
        textColor: json['textColor'] as String?,
        projection: (json['projection'] as String?) ?? 'perspective',
        yaw: (json['yaw'] as num?)?.toDouble() ?? 0.68,
        pitch: (json['pitch'] as num?)?.toDouble() ?? 0.54,
        zoom: (json['zoom'] as num?)?.toDouble() ?? 1.0,
        showAxes: (json['showAxes'] as bool?) ?? true,
        showColorBar: (json['showColorBar'] as bool?) ?? true,
        showFloorGrid: (json['showFloorGrid'] as bool?) ?? true,
        interactive: (json['interactive'] as bool?) ?? true,
        autoRotate: (json['autoRotate'] as bool?) ?? false,
        autoRotateSpeed: (json['autoRotateSpeed'] as num?)?.toDouble() ?? 0.45,
        animate: (json['animate'] as bool?) ?? false,
        animateMs: (json['animateMs'] as num?)?.toInt() ?? 1500,
        animateStyle: (json['animateStyle'] as String?) ?? 'rise',
        xs: [
          for (final v in (json['xs'] as List? ?? const []))
            (v as num).toDouble()
        ],
        ys: [
          for (final v in (json['ys'] as List? ?? const []))
            (v as num).toDouble()
        ],
        zs: [
          for (final row in (json['zs'] as List? ?? const []))
            [for (final v in (row as List)) (v as num).toDouble()]
        ],
        curves: [
          for (final raw in (json['curves'] as List? ?? const []))
            QudsCurve3D.fromJson((raw as Map).cast<String, Object?>()),
        ],
        scatters: [
          for (final raw in (json['scatters'] as List? ?? const []))
            QudsScatter3D.fromJson((raw as Map).cast<String, Object?>()),
        ],
        bars: [
          for (final raw in (json['bars'] as List? ?? const []))
            QudsBar3D.fromJson((raw as Map).cast<String, Object?>()),
        ],
        xLabels: [for (final v in (json['xLabels'] as List? ?? const [])) '$v'],
        yLabels: [for (final v in (json['yLabels'] as List? ?? const [])) '$v'],
        animation: json['animation'] is Map
            ? QudsAnimationSpec.fromJson(
                (json['animation'] as Map).cast<String, Object?>())
            : null,
        interactiveInputs: [
          for (final raw in (json['interactiveInputs'] as List? ?? const []))
            QudsInteractiveInput.fromJson((raw as Map).cast<String, Object?>()),
        ],
      );

  /// Renders a clean projected 3D surface mesh as standalone SVG.
  String toSvg({int width = 640, int height = 420}) {
    final rows = zs.length;
    final cols = rows == 0 ? 0 : zs.first.length;
    final bg = background ??
        (theme == 'light' || theme == 'paper' ? '#FFFFFF' : '#0F172A');
    final fg = textColor ??
        (theme == 'light' || theme == 'paper' ? '#0F172A' : '#F8FAFC');
    final buf = StringBuffer()
      ..writeln(
          '<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height">')
      ..writeln('<rect width="100%" height="100%" fill="${_esc(bg)}"/>');
    if (title != null && title!.isNotEmpty) {
      buf.writeln(
          '<text x="${width / 2}" y="24" text-anchor="middle" fill="${_esc(fg)}" font-family="sans-serif" font-size="14" font-weight="600">${_esc(title!)}</text>');
    }
    if (rows < 2 || cols < 2) {
      buf.writeln('</svg>');
      return buf.toString();
    }

    var minZ = double.infinity;
    var maxZ = double.negativeInfinity;
    for (final row in zs) {
      for (final z in row) {
        if (z.isFinite) {
          if (z < minZ) minZ = z;
          if (z > maxZ) maxZ = z;
        }
      }
    }
    if (!minZ.isFinite || (maxZ - minZ).abs() < 1e-12) {
      minZ = -1;
      maxZ = 1;
    }

    final minX = xs.first;
    final maxX = xs.last == minX ? minX + 1 : xs.last;
    final minY = ys.first;
    final maxY = ys.last == minY ? minY + 1 : ys.last;
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);
    final scale = math.min(width, height) * 0.32 * zoom;

    (double, double, double) project(int r, int c) {
      final nx = ((xs[c] - minX) / (maxX - minX)) * 2 - 1;
      final ny = ((ys[r] - minY) / (maxY - minY)) * 2 - 1;
      final nz = ((zs[r][c] - minZ) / (maxZ - minZ)) * 1.4 - 0.7;
      final rx = nx * cosY - ny * sinY;
      final ry = nx * sinY + ny * cosY;
      final py = ry * cosP - nz * sinP;
      final pz = ry * sinP + nz * cosP;
      return (width * 0.5 + rx * scale, height * 0.55 - py * scale, pz);
    }

    final quads = <(double depth, String pts, double normZ)>[];
    for (var r = 0; r < rows - 1; r++) {
      for (var c = 0; c < cols - 1; c++) {
        final p0 = project(r, c);
        final p1 = project(r, c + 1);
        final p2 = project(r + 1, c + 1);
        final p3 = project(r + 1, c);
        final depth = (p0.$3 + p1.$3 + p2.$3 + p3.$3) / 4;
        final avgZ =
            (zs[r][c] + zs[r][c + 1] + zs[r + 1][c + 1] + zs[r + 1][c]) / 4;
        final t = ((avgZ - minZ) / (maxZ - minZ)).clamp(0.0, 1.0);
        final pts = '${p0.$1.toStringAsFixed(1)},${p0.$2.toStringAsFixed(1)} '
            '${p1.$1.toStringAsFixed(1)},${p1.$2.toStringAsFixed(1)} '
            '${p2.$1.toStringAsFixed(1)},${p2.$2.toStringAsFixed(1)} '
            '${p3.$1.toStringAsFixed(1)},${p3.$2.toStringAsFixed(1)}';
        quads.add((depth, pts, t));
      }
    }
    quads.sort((a, b) => a.$1.compareTo(b.$1));
    for (final q in quads) {
      final fill = _colorMapHex(colorMap, q.$3);
      final stroke = wireframe ? (wireframeColor ?? '#0F172A') : fill;
      buf.writeln(
          '<polygon points="${q.$2}" fill="$fill" fill-opacity="${opacity.toStringAsFixed(2)}" stroke="${_esc(stroke)}" stroke-width="${wireframeWidth.toStringAsFixed(1)}"/>');
    }
    buf.writeln('</svg>');
    return buf.toString();
  }
}

/// One vector arrow inside a [QudsVectorFieldOutput].
class QudsVectorFieldArrow {
  const QudsVectorFieldArrow({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
  });

  final double x;
  final double y;
  final double vx;
  final double vy;

  double get magnitude => math.sqrt(vx * vx + vy * vy);

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'vx': vx, 'vy': vy};

  static QudsVectorFieldArrow fromJson(Map<String, Object?> json) =>
      QudsVectorFieldArrow(
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        vx: (json['vx'] as num).toDouble(),
        vy: (json['vy'] as num).toDouble(),
      );
}

/// 2D Vector / Slope field visualization output (`dx/dt, dy/dt`).
class QudsVectorFieldOutput extends QudsOutput {
  const QudsVectorFieldOutput({
    required this.arrows,
    required this.bounds,
    this.title,
    this.color = '#38BDF8',
    this.interactiveInputs = const [],
    this.animation,
  });

  final List<QudsVectorFieldArrow> arrows;
  final QudsGeoBounds bounds;
  final String? title;
  final String color;
  final List<QudsInteractiveInput> interactiveInputs;
  final QudsAnimationSpec? animation;

  @override
  String get kind => 'vector_field';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        'color': color,
        'bounds': bounds.toJson(),
        'arrows': [for (final a in arrows) a.toJson()],
        if (animation != null) 'animation': animation!.toJson(),
        'interactiveInputs': [for (final i in interactiveInputs) i.toJson()],
      };

  static QudsVectorFieldOutput fromJson(Map<String, Object?> json) =>
      QudsVectorFieldOutput(
        title: json['title'] as String?,
        color: (json['color'] as String?) ?? '#38BDF8',
        bounds: QudsGeoBounds.fromJson(
            (json['bounds'] as Map).cast<String, Object?>()),
        arrows: [
          for (final a in (json['arrows'] as List? ?? const []))
            QudsVectorFieldArrow.fromJson((a as Map).cast<String, Object?>()),
        ],
        animation: json['animation'] is Map
            ? QudsAnimationSpec.fromJson(
                (json['animation'] as Map).cast<String, Object?>())
            : null,
        interactiveInputs: [
          for (final raw in (json['interactiveInputs'] as List? ?? const []))
            QudsInteractiveInput.fromJson((raw as Map).cast<String, Object?>()),
        ],
      );

  /// Renders the 2D vector field as a clean standalone SVG.
  String toSvg({int width = 640, int height = 400}) {
    const pad = 42.0;
    final viewW = width - pad * 2;
    final viewH = height - pad * 2;
    double sx(double x) =>
        pad + ((x - bounds.minX) / math.max(bounds.width, 1e-6)) * viewW;
    double sy(double y) =>
        pad +
        viewH -
        ((y - bounds.minY) / math.max(bounds.height, 1e-6)) * viewH;

    var maxMag = 0.0;
    for (final a in arrows) {
      if (a.magnitude > maxMag) maxMag = a.magnitude;
    }
    if (maxMag < 1e-12) maxMag = 1.0;

    final buf = StringBuffer()
      ..writeln(
          '<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height">')
      ..writeln('<rect width="100%" height="100%" fill="#0F172A"/>');
    if (title != null && title!.isNotEmpty) {
      buf.writeln(
          '<text x="${width / 2}" y="22" text-anchor="middle" fill="#F8FAFC" font-family="sans-serif" font-size="14" font-weight="600">${_esc(title!)}</text>');
    }
    final stepPx =
        math.min(viewW, viewH) / math.max(math.sqrt(arrows.length), 4) * 0.72;
    for (final a in arrows) {
      final mag = a.magnitude;
      if (mag < 1e-12) continue;
      final t = (mag / maxMag).clamp(0.0, 1.0);
      final len = stepPx * (0.35 + 0.65 * t);
      final ux = a.vx / mag;
      final uy = a.vy / mag;
      final x1 = sx(a.x);
      final y1 = sy(a.y);
      final x2 = x1 + ux * len;
      final y2 = y1 - uy * len;
      final col = _colorMapHex('viridis', t);
      buf.writeln(
          '<line x1="${x1.toStringAsFixed(1)}" y1="${y1.toStringAsFixed(1)}" x2="${x2.toStringAsFixed(1)}" y2="${y2.toStringAsFixed(1)}" stroke="$col" stroke-width="1.6"/>');
      buf.writeln(
          '<circle cx="${x2.toStringAsFixed(1)}" cy="${y2.toStringAsFixed(1)}" r="2" fill="$col"/>');
    }
    buf.writeln('</svg>');
    return buf.toString();
  }
}

/// One node inside an interactive [QudsGraphOutput].
class QudsGraphNode {
  const QudsGraphNode({
    required this.id,
    required this.x,
    required this.y,
    this.label,
    this.color = '#2563EB',
    this.highlighted = false,
  });

  final String id;
  final double x;
  final double y;
  final String? label;
  final String color;
  final bool highlighted;

  Map<String, Object?> toJson() => {
        'id': id,
        'x': x,
        'y': y,
        if (label != null) 'label': label,
        'color': color,
        'highlighted': highlighted,
      };

  static QudsGraphNode fromJson(Map<String, Object?> json) => QudsGraphNode(
        id: json['id'] as String,
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        label: json['label'] as String?,
        color: (json['color'] as String?) ?? '#2563EB',
        highlighted: (json['highlighted'] as bool?) ?? false,
      );
}

/// One edge inside an interactive [QudsGraphOutput].
class QudsGraphEdge {
  const QudsGraphEdge({
    required this.from,
    required this.to,
    this.weight,
    this.directed = false,
    this.color = '#64748B',
    this.highlighted = false,
  });

  final String from;
  final String to;
  final double? weight;
  final bool directed;
  final String color;
  final bool highlighted;

  Map<String, Object?> toJson() => {
        'from': from,
        'to': to,
        if (weight != null) 'weight': weight,
        'directed': directed,
        'color': color,
        'highlighted': highlighted,
      };

  static QudsGraphEdge fromJson(Map<String, Object?> json) => QudsGraphEdge(
        from: json['from'] as String,
        to: json['to'] as String,
        weight: (json['weight'] as num?)?.toDouble(),
        directed: (json['directed'] as bool?) ?? false,
        color: (json['color'] as String?) ?? '#64748B',
        highlighted: (json['highlighted'] as bool?) ?? false,
      );
}

/// Interactive network / graph visualization output (e.g. shortest paths, MST,
/// dependency graphs) with SVG export.
class QudsGraphOutput extends QudsOutput {
  const QudsGraphOutput({
    required this.nodes,
    required this.edges,
    this.directed = false,
    this.title,
    this.interactiveInputs = const [],
    this.animation,
  });

  final List<QudsGraphNode> nodes;
  final List<QudsGraphEdge> edges;
  final bool directed;
  final String? title;
  final List<QudsInteractiveInput> interactiveInputs;
  final QudsAnimationSpec? animation;

  @override
  String get kind => 'graph';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        'directed': directed,
        'nodes': [for (final n in nodes) n.toJson()],
        'edges': [for (final e in edges) e.toJson()],
        if (animation != null) 'animation': animation!.toJson(),
        'interactiveInputs': [for (final i in interactiveInputs) i.toJson()],
      };

  static QudsGraphOutput fromJson(Map<String, Object?> json) => QudsGraphOutput(
        title: json['title'] as String?,
        directed: (json['directed'] as bool?) ?? false,
        nodes: [
          for (final n in (json['nodes'] as List? ?? const []))
            QudsGraphNode.fromJson((n as Map).cast<String, Object?>()),
        ],
        edges: [
          for (final e in (json['edges'] as List? ?? const []))
            QudsGraphEdge.fromJson((e as Map).cast<String, Object?>()),
        ],
        animation: json['animation'] is Map
            ? QudsAnimationSpec.fromJson(
                (json['animation'] as Map).cast<String, Object?>())
            : null,
        interactiveInputs: [
          for (final raw in (json['interactiveInputs'] as List? ?? const []))
            QudsInteractiveInput.fromJson((raw as Map).cast<String, Object?>()),
        ],
      );

  /// Renders this graph as a clean standalone SVG.
  String toSvg({int width = 640, int height = 400}) {
    final buf = StringBuffer()
      ..writeln(
          '<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height">')
      ..writeln('<rect width="100%" height="100%" fill="#0F172A"/>');
    if (title != null && title!.isNotEmpty) {
      buf.writeln(
          '<text x="${width / 2}" y="22" text-anchor="middle" fill="#F8FAFC" font-family="sans-serif" font-size="14" font-weight="600">${_esc(title!)}</text>');
    }
    if (nodes.isEmpty) {
      buf.writeln('</svg>');
      return buf.toString();
    }
    var minX = double.infinity, maxX = double.negativeInfinity;
    var minY = double.infinity, maxY = double.negativeInfinity;
    for (final n in nodes) {
      if (n.x < minX) minX = n.x;
      if (n.x > maxX) maxX = n.x;
      if (n.y < minY) minY = n.y;
      if (n.y > maxY) maxY = n.y;
    }
    if ((maxX - minX).abs() < 1e-6) {
      minX -= 1;
      maxX += 1;
    }
    if ((maxY - minY).abs() < 1e-6) {
      minY -= 1;
      maxY += 1;
    }
    const pad = 56.0;
    final scale = math.min(
        (width - pad * 2) / (maxX - minX), (height - pad * 2) / (maxY - minY));
    final midX = (minX + maxX) / 2;
    final midY = (minY + maxY) / 2;
    double sx(double x) => width / 2 + (x - midX) * scale;
    double sy(double y) => height / 2 - (y - midY) * scale;

    final byId = {for (final n in nodes) n.id: n};
    for (final e in edges) {
      final a = byId[e.from];
      final b = byId[e.to];
      if (a == null || b == null) continue;
      final x1 = sx(a.x), y1 = sy(a.y), x2 = sx(b.x), y2 = sy(b.y);
      final stroke = e.highlighted ? '#F59E0B' : e.color;
      final sw = e.highlighted ? 3.2 : 1.6;
      buf.writeln(
          '<line x1="${x1.toStringAsFixed(1)}" y1="${y1.toStringAsFixed(1)}" x2="${x2.toStringAsFixed(1)}" y2="${y2.toStringAsFixed(1)}" stroke="${_esc(stroke)}" stroke-width="$sw"/>');
      if (e.weight != null) {
        final mx = (x1 + x2) / 2;
        final my = (y1 + y2) / 2 - 5;
        buf.writeln(
            '<text x="${mx.toStringAsFixed(1)}" y="${my.toStringAsFixed(1)}" text-anchor="middle" fill="#CBD5E1" font-family="sans-serif" font-size="11">${e.weight!.toStringAsFixed(e.weight! == e.weight!.roundToDouble() ? 0 : 1)}</text>');
      }
    }
    for (final n in nodes) {
      final cx = sx(n.x), cy = sy(n.y);
      final fill = n.highlighted ? '#F59E0B' : n.color;
      buf.writeln(
          '<circle cx="${cx.toStringAsFixed(1)}" cy="${cy.toStringAsFixed(1)}" r="15" fill="${_esc(fill)}" stroke="#FFFFFF" stroke-width="${n.highlighted ? 2.5 : 1.4}"/>');
      buf.writeln(
          '<text x="${cx.toStringAsFixed(1)}" y="${(cy + 4).toStringAsFixed(1)}" text-anchor="middle" fill="#FFFFFF" font-family="sans-serif" font-size="11.5" font-weight="700">${_esc(n.label ?? n.id)}</text>');
    }
    buf.writeln('</svg>');
    return buf.toString();
  }
}

/// Interactive Micro-App / Form card output pairing declared controls
/// (`viz.input`, `viz.number`, `viz.select`, `viz.color`, `viz.button`,
/// `viz.slider`, `viz.toggle`) with live computed key-value outputs.
class QudsFormOutput extends QudsOutput {
  const QudsFormOutput({
    required this.entries,
    this.interactiveInputs = const [],
    this.title,
    this.summary,
  });

  final Map<String, Object?> entries;
  final List<QudsInteractiveInput> interactiveInputs;
  final String? title;
  final String? summary;

  @override
  String get kind => 'form';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        if (summary != null) 'summary': summary,
        'entries': entries,
        'interactiveInputs': [for (final i in interactiveInputs) i.toJson()],
      };

  static QudsFormOutput fromJson(Map<String, Object?> json) => QudsFormOutput(
        title: json['title'] as String?,
        summary: json['summary'] as String?,
        entries: (json['entries'] as Map? ?? const {}).cast<String, Object?>(),
        interactiveInputs: [
          for (final raw in (json['interactiveInputs'] as List? ?? const []))
            QudsInteractiveInput.fromJson((raw as Map).cast<String, Object?>()),
        ],
      );
}

/// Structured binary image output emitted by `quds:assets` (`renderImage`,
/// `renderPixelGrid`) and rendered directly in Flutter via `Image.memory`.
class QudsImageOutput extends QudsOutput {
  const QudsImageOutput({
    required this.bytes,
    this.mimeType = 'image/bmp',
    this.title,
    this.caption,
    this.assetPath,
    this.width,
    this.height,
  });

  final List<int> bytes;
  final String mimeType;
  final String? title;
  final String? caption;
  final String? assetPath;
  final int? width;
  final int? height;

  @override
  String get kind => 'image';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'mimeType': mimeType,
        'byteLength': bytes.length,
        if (title != null) 'title': title,
        if (caption != null) 'caption': caption,
        if (assetPath != null) 'assetPath': assetPath,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      };
}

/// Structured audio command emitted by `quds:audio` (`sfx`, `tone`, `hum`,
/// `stop`, `stopAll`) for cross-platform host synthesizers like `flutter_soloud`.
class QudsAudioOutput extends QudsOutput {
  const QudsAudioOutput({
    required this.action,
    this.name,
    this.freq,
    this.durationMs,
    this.wave = 'sine',
    this.volume = 0.7,
    this.pitch = 1.0,
    this.active = true,
  });

  final String action;
  final String? name;
  final double? freq;
  final int? durationMs;
  final String wave;
  final double volume;
  final double pitch;
  final bool active;

  @override
  String get kind => 'audio';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'action': action,
        if (name != null) 'name': name,
        if (freq != null) 'freq': freq,
        if (durationMs != null) 'durationMs': durationMs,
        'wave': wave,
        'volume': volume,
        'pitch': pitch,
        'active': active,
      };

  static QudsAudioOutput fromJson(Map<String, Object?> json) => QudsAudioOutput(
        action: (json['action'] as String?) ?? 'sfx',
        name: json['name'] as String?,
        freq: (json['freq'] as num?)?.toDouble(),
        durationMs: (json['durationMs'] as num?)?.toInt(),
        wave: (json['wave'] as String?) ?? 'sine',
        volume: (json['volume'] as num?)?.toDouble() ?? 0.7,
        pitch: (json['pitch'] as num?)?.toDouble() ?? 1.0,
        active: (json['active'] as bool?) ?? true,
      );
}

/// Declarative multi-screen native application output emitted by `viz.app(...)`.
///
/// Allows a Quds workspace running inside the interpreter to drive a full
/// multi-screen mobile/desktop application with bottom tabs, navigation stack,
/// native cards, BMP images, inputs, toggles, chips, buttons, and sound effects.
class QudsAppOutput extends QudsOutput {
  const QudsAppOutput({
    required this.title,
    required this.route,
    required this.blocks,
    this.routeParam = '',
    this.accentColor = '#38BDF8',
    this.canBack = false,
    this.tabs = const [],
  });

  final String title;
  final String route;
  final String routeParam;
  final String accentColor;
  final bool canBack;
  final List<Map<String, Object?>> tabs;
  final List<Map<String, Object?>> blocks;

  @override
  String get kind => 'app_screen';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        'title': title,
        'route': route,
        'routeParam': routeParam,
        'accentColor': accentColor,
        'canBack': canBack,
        'tabs': tabs,
        'blocks': blocks,
      };

  static QudsAppOutput fromJson(Map<String, Object?> json) => QudsAppOutput(
        title: (json['title'] as String?) ?? 'Quds App',
        route: (json['route'] as String?) ?? 'home',
        routeParam: (json['routeParam'] as String?) ?? '',
        accentColor: (json['accentColor'] as String?) ?? '#38BDF8',
        canBack: (json['canBack'] as bool?) ?? false,
        tabs: [
          for (final t in (json['tabs'] as List? ?? const []))
            if (t is Map) t.cast<String, Object?>(),
        ],
        blocks: [
          for (final b in (json['blocks'] as List? ?? const []))
            if (b is Map) b.cast<String, Object?>(),
        ],
      );
}

String _colorMapHex(String mapName, double t) {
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
  String hex(int c) => c.clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${hex(r)}${hex(g)}${hex(b)}';
}

String _esc(String raw) => raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

// ============================================================================
// 3D GAME ENGINE OUTPUTS (`quds:engine3d`)
// ============================================================================

/// Perspective 3D camera parameters for [QudsGame3DSceneOutput].
class QudsCamera3D {
  const QudsCamera3D({
    this.x = 0.0,
    this.y = 5.0,
    this.z = -12.0,
    this.tx = 0.0,
    this.ty = 0.0,
    this.tz = 0.0,
    this.ux = 0.0,
    this.uy = 1.0,
    this.uz = 0.0,
    this.fov = 60.0,
    this.near = 0.25,
    this.far = 180.0,
  });

  final double x, y, z;
  final double tx, ty, tz;
  final double ux, uy, uz;
  final double fov;
  final double near;
  final double far;

  Map<String, Object?> toJson() => {
        'pos': [x, y, z],
        'target': [tx, ty, tz],
        'up': [ux, uy, uz],
        'fov': fov,
        'near': near,
        'far': far,
      };
}

/// One 3D mesh/object inside a [QudsGame3DSceneOutput].
class QudsMesh3D {
  const QudsMesh3D({
    required this.id,
    required this.kind,
    this.x = 0.0,
    this.y = 0.0,
    this.z = 0.0,
    this.rx = 0.0,
    this.ry = 0.0,
    this.rz = 0.0,
    this.sx = 1.0,
    this.sy = 1.0,
    this.sz = 1.0,
    this.color = '#38BDF8',
    this.accentColor,
    this.emissive = 0.0,
    this.wireframe = false,
    this.glow = false,
    this.castShadow = true,
    this.opacity = 1.0,
    this.gridColor,
    this.gridStep = 2.0,
    this.checkerColor,
    this.segments = 24,
    this.material = 'auto',
    this.roughness = 0.45,
    this.metallic = 0.0,
    this.texture,
    this.uvScale = 1.0,
    this.vertices,
    this.indices,
    this.normals,
    this.uvs,
    this.faceColors,
    this.smooth = true,
  });

  final String id;
  final String kind; // box, sphere, cylinder, cone, pyramid, plane, ring, mesh
  final double x, y, z;
  final double rx, ry, rz;
  final double sx, sy, sz;
  final String color;
  final String? accentColor;
  final double emissive;
  final bool wireframe;
  final bool glow;
  final bool castShadow;
  final double opacity;
  final String? gridColor;
  final double gridStep;
  final String? checkerColor;
  final int segments;

  /// Surface material shader: `auto`, `wood`, `felt`, `metal`, `glossy`,
  /// `marble`, `stone`, `grass`, `asphalt`, `glass`, `neon`, `matte`.
  final String material;
  final double roughness;
  final double metallic;

  /// Optional image texture asset key (resolved in `QudsGame3DSceneOutput.textures`).
  final String? texture;

  /// Texture UV repeat multiplier (default `1.0`).
  final double uvScale;

  /// Optional custom flat XYZ vertices `[x0, y0, z0, ...]` when `kind == 'mesh'` (`.obj`/`.glb`).
  final List<double>? vertices;

  /// Optional flat triangle vertex indices `[a0, b0, c0, ...]` when `kind == 'mesh'`.
  final List<int>? indices;

  /// Optional flat XYZ per-vertex normals `[nx0, ny0, nz0, ...]` for smooth Gouraud shading.
  final List<double>? normals;

  /// Optional flat UV coordinates `[u0, v0, ...]` when `kind == 'mesh'`.
  final List<double>? uvs;

  /// Optional per-triangle `#RRGGBB` hex colors (e.g. from `.mtl` `usemtl`).
  final List<String>? faceColors;

  /// Whether curved primitives & custom meshes use smooth Gouraud vertex-normal shading.
  final bool smooth;

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind,
        'pos': [x, y, z],
        'rot': [rx, ry, rz],
        'scale': [sx, sy, sz],
        'color': color,
        if (accentColor != null) 'accentColor': accentColor,
        'emissive': emissive,
        'wireframe': wireframe,
        'glow': glow,
        'castShadow': castShadow,
        'opacity': opacity,
        'material': material,
        'roughness': roughness,
        'metallic': metallic,
        if (texture != null) 'texture': texture,
        if (uvScale != 1.0) 'uvScale': uvScale,
        if (vertices != null && vertices!.isNotEmpty) 'vertices': vertices,
        if (indices != null && indices!.isNotEmpty) 'indices': indices,
        if (normals != null && normals!.isNotEmpty) 'normals': normals,
        if (uvs != null && uvs!.isNotEmpty) 'uvs': uvs,
        if (faceColors != null && faceColors!.isNotEmpty)
          'faceColors': faceColors,
        'smooth': smooth,
      };
}

/// Dynamic colored point light inside a [QudsGame3DSceneOutput].
class QudsLight3D {
  const QudsLight3D({
    required this.x,
    required this.y,
    required this.z,
    this.color = '#38BDF8',
    this.intensity = 1.4,
    this.radius = 18.0,
  });

  final double x, y, z;
  final String color;
  final double intensity;
  final double radius;

  Map<String, Object?> toJson() => {
        'pos': [x, y, z],
        'color': color,
        'intensity': intensity,
        'radius': radius,
      };
}

/// One glowing 3D particle spark/star inside a [QudsGame3DSceneOutput].
class QudsParticle3D {
  const QudsParticle3D({
    required this.x,
    required this.y,
    required this.z,
    this.size = 0.25,
    this.color = '#FDE047',
    this.glow = true,
  });

  final double x, y, z;
  final double size;
  final String color;
  final bool glow;

  Map<String, Object?> toJson() => {
        'pos': [x, y, z],
        'size': size,
        'color': color,
        'glow': glow,
      };
}

/// World-space 3D perspective-scaled transparent image sprite with banking roll,
/// soft ground contact shadow, glow aura, and atmospheric fog blending.
class QudsSprite3D {
  const QudsSprite3D({
    required this.id,
    required this.texture,
    this.x = 0.0,
    this.y = 0.0,
    this.z = 0.0,
    this.width = 2.0,
    this.height = 2.0,
    this.roll = 0.0,
    this.opacity = 1.0,
    this.castShadow = true,
    this.glowColor,
    this.tint,
    this.thrusterColor,
    this.thrusterPower = 0.0,
    this.thrusterSpread = 0.08,
    this.thrusterY = 0.29,
    this.thrusterRadius = 0.046,
  });

  final String id;
  final String texture;
  final double x, y, z;
  final double width, height;
  final double roll;
  final double opacity;
  final bool castShadow;
  final String? glowColor;
  final String? tint;
  final String? thrusterColor;
  final double thrusterPower;
  final double thrusterSpread;
  final double thrusterY;
  final double thrusterRadius;

  Map<String, Object?> toJson() => {
        'id': id,
        'texture': texture,
        'pos': [x, y, z],
        'size': [width, height],
        if (roll != 0.0) 'roll': roll,
        if (opacity != 1.0) 'opacity': opacity,
        'castShadow': castShadow,
        if (glowColor != null) 'glowColor': glowColor,
        if (tint != null) 'tint': tint,
        if (thrusterColor != null && thrusterPower > 0.0) ...{
          'thrusterColor': thrusterColor,
          'thrusterPower': thrusterPower,
          'thrusterSpread': thrusterSpread,
          'thrusterY': thrusterY,
          'thrusterRadius': thrusterRadius,
        },
      };
}

/// World-space 3D floating label / billboard.
class QudsBillboard3D {
  const QudsBillboard3D({
    required this.x,
    required this.y,
    required this.z,
    required this.text,
    this.color = '#F8FAFC',
    this.fontSize = 12.0,
    this.bg,
  });

  final double x, y, z;
  final String text;
  final String color;
  final double fontSize;
  final String? bg;

  Map<String, Object?> toJson() => {
        'pos': [x, y, z],
        'text': text,
        'color': color,
        'fontSize': fontSize,
        if (bg != null) 'bg': bg,
      };
}

/// Screen-space normalized HUD text overlay inside a 2D or 3D scene.
class QudsHudLabel3D {
  const QudsHudLabel3D({
    required this.text,
    this.x = 0.5,
    this.y = 0.08,
    this.color = '#F8FAFC',
    this.fontSize = 14.0,
    this.bold = true,
    this.align = 'center',
    this.bg,
  });

  final String text;
  final double x, y;
  final String color;
  final double fontSize;
  final bool bold;
  final String align;
  final String? bg;

  Map<String, Object?> toJson() => {
        'text': text,
        'x': x,
        'y': y,
        'color': color,
        'fontSize': fontSize,
        'bold': bold,
        'align': align,
        if (bg != null) 'bg': bg,
      };

  static QudsHudLabel3D fromJson(Map<String, Object?> json) => QudsHudLabel3D(
        text: '${json['text'] ?? ''}',
        x: (json['x'] as num?)?.toDouble() ?? 0.5,
        y: (json['y'] as num?)?.toDouble() ?? 0.08,
        color: (json['color'] as String?) ?? '#F8FAFC',
        fontSize: (json['fontSize'] as num?)?.toDouble() ?? 14.0,
        bold: (json['bold'] as bool?) ?? true,
        align: (json['align'] as String?) ?? 'center',
        bg: json['bg'] as String?,
      );
}

/// Screen-space normalized progress/energy bar overlay inside a 2D or 3D scene.
class QudsHudBar3D {
  const QudsHudBar3D({
    required this.label,
    required this.value,
    this.maxValue = 100.0,
    this.x = 0.04,
    this.y = 0.04,
    this.width = 0.34,
    this.color = '#10B981',
  });

  final String label;
  final double value;
  final double maxValue;
  final double x, y, width;
  final String color;

  Map<String, Object?> toJson() => {
        'label': label,
        'value': value,
        'maxValue': maxValue,
        'x': x,
        'y': y,
        'width': width,
        'color': color,
      };

  static QudsHudBar3D fromJson(Map<String, Object?> json) => QudsHudBar3D(
        label: '${json['label'] ?? ''}',
        value: (json['value'] as num?)?.toDouble() ?? 0.0,
        maxValue: (json['maxValue'] as num?)?.toDouble() ?? 100.0,
        x: (json['x'] as num?)?.toDouble() ?? 0.04,
        y: (json['y'] as num?)?.toDouble() ?? 0.04,
        width: (json['width'] as num?)?.toDouble() ?? 0.34,
        color: (json['color'] as String?) ?? '#10B981',
      );
}

/// Real-time interactive 3D game scene emitted by `quds:engine3d`.
class QudsGame3DSceneOutput extends QudsOutput {
  const QudsGame3DSceneOutput({
    this.title,
    this.skyColors = const ['#030712', '#0B1730', '#172E56'],
    this.fogColor = '#0B1730',
    this.fogNear = 24.0,
    this.fogFar = 90.0,
    this.ambient = 0.34,
    this.sunX = 0.45,
    this.sunY = 0.85,
    this.sunZ = -0.35,
    this.sunColor = '#FFFBEB',
    this.camera = const QudsCamera3D(),
    this.meshes = const [],
    this.lights = const [],
    this.particles = const [],
    this.sprites = const [],
    this.billboards = const [],
    this.hudLabels = const [],
    this.hudBars = const [],
    this.textures = const {},
    this.interactiveTouch = true,
    this.interactiveInputs = const [],
    this.readings = const [],
    this.cameraShake = 0.0,
    this.animation,
  });

  final String? title;
  final List<String> skyColors;
  final String fogColor;
  final double fogNear;
  final double fogFar;
  final double ambient;
  final double sunX, sunY, sunZ;
  final String sunColor;
  final QudsCamera3D camera;
  final List<QudsMesh3D> meshes;
  final List<QudsLight3D> lights;
  final List<QudsParticle3D> particles;
  final List<QudsSprite3D> sprites;
  final List<QudsBillboard3D> billboards;
  final List<QudsHudLabel3D> hudLabels;
  final List<QudsHudBar3D> hudBars;
  final Map<String, String> textures;
  final bool interactiveTouch;
  final List<QudsInteractiveInput> interactiveInputs;
  final List<QudsTelemetryReading> readings;
  final double cameraShake;
  final QudsAnimationSpec? animation;

  @override
  String get kind => 'game3d';

  @override
  Map<String, Object?> toJson() => {
        'kind': kind,
        if (title != null) 'title': title,
        'skyColors': skyColors,
        'fogColor': fogColor,
        'fogNear': fogNear,
        'fogFar': fogFar,
        'ambient': ambient,
        'sunDir': [sunX, sunY, sunZ],
        'sunColor': sunColor,
        'camera': camera.toJson(),
        'meshes': [for (final m in meshes) m.toJson()],
        'lights': [for (final l in lights) l.toJson()],
        'particles': [for (final p in particles) p.toJson()],
        if (sprites.isNotEmpty)
          'sprites': [for (final s in sprites) s.toJson()],
        'billboards': [for (final b in billboards) b.toJson()],
        'hudLabels': [for (final h in hudLabels) h.toJson()],
        'hudBars': [for (final b in hudBars) b.toJson()],
        if (textures.isNotEmpty) 'textures': textures,
        'interactiveTouch': interactiveTouch,
        'interactiveInputs': [for (final i in interactiveInputs) i.toJson()],
        'readings': [for (final r in readings) r.toJson()],
        if (cameraShake > 0.0) 'cameraShake': cameraShake,
        if (animation != null) 'animation': animation!.toJson(),
      };
}
