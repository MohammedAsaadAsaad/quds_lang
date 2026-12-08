/// Pure-Flutter Web rich output renderer for QudsPad.
///
/// Renders `QudsInteractiveInput` controls (`viz.slider`, `viz.toggle`,
/// `viz.select`), `QudsFormOutput`, `QudsTableOutput`, `QudsMatrixOutput`,
/// `QudsPlot2DOutput`, and `QudsGame3DSceneOutput` with zero `dart:io`.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

Color parseHexColor(String? hex, Color fallback) {
  if (hex == null || hex.isEmpty) return fallback;
  var clean = hex.trim().replaceFirst('#', '');
  if (clean.length == 6) clean = 'FF$clean';
  final parsed = int.tryParse(clean, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

class QudsPadOutputRenderer extends StatelessWidget {
  const QudsPadOutputRenderer({
    super.key,
    required this.outputs,
    required this.isDark,
    required this.onInputChanged,
  });

  final List<QudsOutput> outputs;
  final bool isDark;
  final void Function(String id, Object? value) onInputChanged;

  @override
  Widget build(BuildContext context) {
    final controls = <String, QudsInteractiveInput>{};
    for (final out in outputs) {
      final inputs = switch (out) {
        QudsFormOutput(:final interactiveInputs) => interactiveInputs,
        QudsPlot2DOutput(:final interactiveInputs) => interactiveInputs,
        QudsGame3DSceneOutput(:final interactiveInputs) => interactiveInputs,
        QudsGeometrySceneOutput(:final interactiveInputs) => interactiveInputs,
        _ => const <QudsInteractiveInput>[],
      };
      for (final inp in inputs) {
        controls[inp.id] = inp;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controls.isNotEmpty)
          _InteractiveControlsCard(
            inputs: controls.values.toList(),
            isDark: isDark,
            onInputChanged: onInputChanged,
          ),
        for (final out in outputs) ...[
          const SizedBox(height: 10),
          _buildSingleOutput(out),
        ],
      ],
    );
  }

  Widget _buildSingleOutput(QudsOutput out) {
    return switch (out) {
      QudsFormOutput() => _FormOutputCard(output: out, isDark: isDark),
      QudsTableOutput() => _TableOutputCard(output: out, isDark: isDark),
      QudsMatrixOutput() => _MatrixOutputCard(output: out, isDark: isDark),
      QudsPlot2DOutput() => _Plot2DCard(output: out, isDark: isDark),
      QudsGame3DSceneOutput() => _Scene3DCard(scene: out, isDark: isDark),
      QudsTextOutput() => _TextOutputCard(output: out, isDark: isDark),
      _ => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF111C2E) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            ),
          ),
          child: Text('Output (${out.kind})'),
        ),
    };
  }
}

class _InteractiveControlsCard extends StatelessWidget {
  const _InteractiveControlsCard({
    required this.inputs,
    required this.isDark,
    required this.onInputChanged,
  });

  final List<QudsInteractiveInput> inputs;
  final bool isDark;
  final void Function(String id, Object? value) onInputChanged;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF0F192B) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final input in inputs) _buildControl(input, fg, muted),
        ],
      ),
    );
  }

  Widget _buildControl(QudsInteractiveInput input, Color fg, Color muted) {
    final label = input.label ?? input.id;
    if (input.kind == 'slider') {
      final min = input.min ?? 0.0;
      final max = input.max ?? 100.0;
      final current =
          ((input.value as num?)?.toDouble() ?? min).clamp(min, max);
      final step = input.step;
      final divisions = (step != null && step > 0 && max > min)
          ? ((max - min) / step).round()
          : null;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  current.toStringAsFixed(
                      current == current.roundToDouble() ? 0 : 2),
                  style: const TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: Color(0xFF10B981),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: const SliderThemeData(
                trackHeight: 3,
                thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: current,
                min: min,
                max: max > min ? max : min + 1,
                divisions:
                    divisions != null && divisions > 0 ? divisions : null,
                activeColor: const Color(0xFF10B981),
                onChanged: (v) => onInputChanged(input.id, v),
              ),
            ),
          ],
        ),
      );
    }
    if (input.kind == 'toggle') {
      final val = input.value == true;
      return SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        activeThumbColor: const Color(0xFF10B981),
        title: Text(
          label,
          style:
              TextStyle(color: fg, fontSize: 12.4, fontWeight: FontWeight.w600),
        ),
        value: val,
        onChanged: (v) => onInputChanged(input.id, v),
      );
    }
    if (input.kind == 'choice' && input.options.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Text(label, style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in input.options)
                    ChoiceChip(
                      label:
                          Text('$opt', style: const TextStyle(fontSize: 11.5)),
                      selected: '${input.value}' == '$opt',
                      onSelected: (_) => onInputChanged(input.id, opt),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _FormOutputCard extends StatelessWidget {
  const _FormOutputCard({required this.output, required this.isDark});

  final QudsFormOutput output;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF101B2E) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF23324A) : const Color(0xFFE2E8F0);
    final fg = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (output.title != null)
            Text(
              output.title!,
              style: TextStyle(
                color: fg,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          if (output.summary != null) ...[
            const SizedBox(height: 3),
            Text(output.summary!,
                style: TextStyle(color: muted, fontSize: 11.8)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final entry in output.entries.entries)
                Container(
                  constraints: const BoxConstraints(minWidth: 130),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0A111F)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.key,
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${entry.value}',
                        style: const TextStyle(
                          fontFamily: 'JetBrains Mono',
                          color: Color(0xFF10B981),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TableOutputCard extends StatelessWidget {
  const _TableOutputCard({required this.output, required this.isDark});

  final QudsTableOutput output;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF101B2E) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF23324A) : const Color(0xFFE2E8F0);
    final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final headerBg = isDark ? const Color(0xFF0B1322) : const Color(0xFFF1F5F9);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (output.title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Text(
                output.title!,
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(headerBg),
              headingRowHeight: 36,
              dataRowMinHeight: 34,
              dataRowMaxHeight: 40,
              columns: [
                for (final col in output.columns)
                  DataColumn(
                    label: Text(
                      col,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
              rows: [
                for (final row in output.rows)
                  DataRow(
                    cells: [
                      for (var i = 0; i < output.columns.length; i++)
                        DataCell(
                          Text(
                            i < row.length ? '${row[i]}' : '',
                            style: TextStyle(
                              fontFamily: 'JetBrains Mono',
                              color: fg,
                              fontSize: 11.8,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MatrixOutputCard extends StatelessWidget {
  const _MatrixOutputCard({required this.output, required this.isDark});

  final QudsMatrixOutput output;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF101B2E) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF23324A) : const Color(0xFFE2E8F0);
    final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (output.title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                output.title!,
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          for (final row in output.values)
            Text(
              '[ ${row.map((v) => v.toStringAsFixed(2).padLeft(7)).join('  ')} ]',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                color: fg,
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }
}

class _TextOutputCard extends StatelessWidget {
  const _TextOutputCard({required this.output, required this.isDark});

  final QudsTextOutput output;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF101B2E) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF23324A) : const Color(0xFFE2E8F0);
    final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (output.title != null)
            Text(
              output.title!,
              style: TextStyle(color: fg, fontWeight: FontWeight.w700),
            ),
          Text(output.text, style: TextStyle(color: fg, fontSize: 12.5)),
        ],
      ),
    );
  }
}

/// Scale/pan recognizer that immediately wins the gesture arena inside
/// scrollable preview panes so 1-finger drag and 2-finger pinch on 2D/3D
/// canvases are never hijacked by parent ListView vertical scrolling on mobile.
class _EagerScaleGestureRecognizer extends ScaleGestureRecognizer {
  @override
  void rejectGesture(int pointer) {
    acceptGesture(pointer);
  }
}

Widget _viewportIconButton({
  required Key key,
  required IconData icon,
  required String tooltip,
  required Color color,
  required VoidCallback onTap,
}) {
  return Tooltip(
    message: tooltip,
    child: InkWell(
      key: key,
      borderRadius: BorderRadius.circular(5),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: 15, color: color),
      ),
    ),
  );
}

class _Plot2DCard extends StatefulWidget {
  const _Plot2DCard({required this.output, required this.isDark});

  final QudsPlot2DOutput output;
  final bool isDark;

  @override
  State<_Plot2DCard> createState() => _Plot2DCardState();
}

class _Plot2DCardState extends State<_Plot2DCard> {
  double _zoom = 1.0;
  double _zoomAtScaleStart = 1.0;
  // Normalized pan offset in fractions of base data span.
  double _panX = 0.0;
  double _panY = 0.0;
  double _lastPlotWidth = 300.0;
  double _lastPlotHeight = 200.0;

  void _zoomBy(double factor) {
    setState(() {
      _zoom = (_zoom * factor).clamp(0.4, 12.0);
    });
  }

  void _resetView() {
    setState(() {
      _zoom = 1.0;
      _panX = 0.0;
      _panY = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0B1324) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final fg =
        widget.isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.output.title != null)
                      Text(
                        widget.output.title!,
                        style: TextStyle(
                          color: fg,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    if (widget.output.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.output.subtitle!,
                        style: TextStyle(color: muted, fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                '${(_zoom * 100).round()}%',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  color: muted,
                  fontSize: 10.5,
                ),
              ),
              const SizedBox(width: 4),
              _viewportIconButton(
                key: const Key('qudspad_2d_zoom_out'),
                icon: Icons.zoom_out_rounded,
                tooltip: 'Zoom Out',
                color: muted,
                onTap: () => _zoomBy(0.8),
              ),
              _viewportIconButton(
                key: const Key('qudspad_2d_zoom_in'),
                icon: Icons.zoom_in_rounded,
                tooltip: 'Zoom In',
                color: muted,
                onTap: () => _zoomBy(1.25),
              ),
              _viewportIconButton(
                key: const Key('qudspad_2d_reset'),
                icon: Icons.refresh_rounded,
                tooltip: 'Reset View',
                color: muted,
                onTap: _resetView,
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              _lastPlotWidth = math.max(60.0, constraints.maxWidth - 58.0);
              _lastPlotHeight = 240.0 - 38.0;
              return Listener(
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    final factor = event.scrollDelta.dy < 0 ? 1.15 : 0.87;
                    _zoomBy(factor);
                  }
                },
                child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: <Type, GestureRecognizerFactory>{
                    _EagerScaleGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                            _EagerScaleGestureRecognizer>(
                      () => _EagerScaleGestureRecognizer(),
                      (instance) {
                        instance
                          ..onStart = (_) {
                            _zoomAtScaleStart = _zoom;
                          }
                          ..onUpdate = (details) {
                            setState(() {
                              if (details.pointerCount >= 2 ||
                                  (details.scale - 1.0).abs() > 0.005) {
                                _zoom = (_zoomAtScaleStart * details.scale)
                                    .clamp(0.4, 12.0);
                              }
                              _panX -= details.focalPointDelta.dx /
                                  (_lastPlotWidth * _zoom);
                              _panY += details.focalPointDelta.dy /
                                  (_lastPlotHeight * _zoom);
                            });
                          };
                      },
                    ),
                    DoubleTapGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                            DoubleTapGestureRecognizer>(
                      () => DoubleTapGestureRecognizer(),
                      (instance) {
                        instance.onDoubleTap = _resetView;
                      },
                    ),
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox(
                      key: const Key('qudspad_2d_viewport'),
                      height: 240,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _Plot2DPainter(
                          output: widget.output,
                          isDark: widget.isDark,
                          zoom: _zoom,
                          panX: _panX,
                          panY: _panY,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (widget.output.showLegend && widget.output.series.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final s in widget.output.series)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color:
                              parseHexColor(s.color, const Color(0xFF10B981)),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        s.name,
                        style: TextStyle(color: muted, fontSize: 11.5),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Plot2DPainter extends CustomPainter {
  _Plot2DPainter({
    required this.output,
    required this.isDark,
    this.zoom = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
  });

  final QudsPlot2DOutput output;
  final bool isDark;
  final double zoom;
  final double panX;
  final double panY;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 44.0;
    const padR = 14.0;
    const padT = 10.0;
    const padB = 28.0;
    final rect = Rect.fromLTWH(
      padL,
      padT,
      math.max(10, size.width - padL - padR),
      math.max(10, size.height - padT - padB),
    );

    var baseMinX = double.infinity;
    var baseMaxX = double.negativeInfinity;
    var baseMinY = double.infinity;
    var baseMaxY = double.negativeInfinity;

    for (final s in output.series) {
      for (var i = 0; i < s.ys.length; i++) {
        final x = i < s.xs.length ? s.xs[i] : i.toDouble();
        final y = s.ys[i];
        if (x < baseMinX) baseMinX = x;
        if (x > baseMaxX) baseMaxX = x;
        if (y < baseMinY) baseMinY = y;
        if (y > baseMaxY) baseMaxY = y;
      }
    }
    if (!baseMinX.isFinite || !baseMinY.isFinite) return;
    if ((baseMaxX - baseMinX).abs() < 1e-9) {
      baseMinX -= 1;
      baseMaxX += 1;
    }
    if ((baseMaxY - baseMinY).abs() < 1e-9) {
      baseMinY -= 1;
      baseMaxY += 1;
    }
    final yPad = (baseMaxY - baseMinY) * 0.1;
    baseMinY -= yPad;
    baseMaxY += yPad;

    final baseSpanX = baseMaxX - baseMinX;
    final baseSpanY = baseMaxY - baseMinY;
    final cx = (baseMinX + baseMaxX) * 0.5 + panX * baseSpanX;
    final cy = (baseMinY + baseMaxY) * 0.5 + panY * baseSpanY;
    final halfX = (baseSpanX * 0.5) / zoom;
    final halfY = (baseSpanY * 0.5) / zoom;
    final minX = cx - halfX;
    final maxX = cx + halfX;
    final minY = cy - halfY;
    final maxY = cy + halfY;

    double mapX(double x) =>
        rect.left + ((x - minX) / (maxX - minX)) * rect.width;
    double mapY(double y) =>
        rect.bottom - ((y - minY) / (maxY - minY)) * rect.height;

    final gridPaint = Paint()
      ..color = (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = (isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8))
      ..strokeWidth = 1.2;

    for (var i = 0; i <= 4; i++) {
      final y = rect.top + rect.height * (i / 4.0);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
      final val = maxY - (maxY - minY) * (i / 4.0);
      _drawLabel(
        canvas,
        val.toStringAsFixed(1),
        Offset(4, y - 6),
        const Color(0xFF64748B),
      );
    }
    for (var i = 0; i <= 4; i++) {
      final x = rect.left + rect.width * (i / 4.0);
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), gridPaint);
      final val = minX + (maxX - minX) * (i / 4.0);
      _drawLabel(
        canvas,
        val.toStringAsFixed(1),
        Offset(x - 10, rect.bottom + 6),
        const Color(0xFF64748B),
      );
    }
    canvas.drawLine(rect.bottomLeft, rect.bottomRight, axisPaint);
    canvas.drawLine(rect.topLeft, rect.bottomLeft, axisPaint);

    canvas.save();
    canvas.clipRect(rect);

    if (minY < 0 && maxY > 0) {
      final zeroY = mapY(0);
      canvas.drawLine(
        Offset(rect.left, zeroY),
        Offset(rect.right, zeroY),
        Paint()
          ..color = const Color(0xFF64748B).withValues(alpha: 0.45)
          ..strokeWidth = 1,
      );
    }

    for (final s in output.series) {
      if (s.ys.isEmpty) continue;
      final color = parseHexColor(s.color, const Color(0xFF10B981));
      if (s.kind == 'bar') {
        final bw = math.max(8.0, rect.width / (s.ys.length * 1.8));
        final paint = Paint()..color = color;
        for (var i = 0; i < s.ys.length; i++) {
          final px = mapX(i < s.xs.length ? s.xs[i] : i.toDouble());
          final topY = mapY(s.ys[i]);
          final baseY = mapY(math.max(0.0, minY));
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(px - bw / 2, topY, px + bw / 2, baseY),
              const Radius.circular(4),
            ),
            paint,
          );
        }
      } else {
        final path = Path();
        for (var i = 0; i < s.ys.length; i++) {
          final px = mapX(i < s.xs.length ? s.xs[i] : i.toDouble());
          final py = mapY(s.ys[i]);
          if (i == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = s.strokeWidth
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }

    canvas.restore();
  }

  void _drawLabel(Canvas canvas, String text, Offset pos, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'JetBrains Mono',
          fontSize: 10,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _Plot2DPainter oldDelegate) => true;
}

class _Scene3DCard extends StatefulWidget {
  const _Scene3DCard({required this.scene, required this.isDark});

  final QudsGame3DSceneOutput scene;
  final bool isDark;

  @override
  State<_Scene3DCard> createState() => _Scene3DCardState();
}

class _Scene3DCardState extends State<_Scene3DCard> {
  double _yawDelta = 0.0;
  double _pitchDelta = 0.0;
  double _zoom = 1.0;
  double _zoomAtScaleStart = 1.0;

  void _zoomBy(double factor) {
    setState(() {
      _zoom = (_zoom * factor).clamp(0.35, 3.5);
    });
  }

  void _resetCamera() {
    setState(() {
      _yawDelta = 0.0;
      _pitchDelta = 0.0;
      _zoom = 1.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final border =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: const Color(0xFF0B1324),
            child: Row(
              children: [
                const Icon(
                  Icons.view_in_ar_rounded,
                  size: 16,
                  color: Color(0xFF38BDF8),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.scene.title ?? 'Quds 3D Viewport',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${(_zoom * 100).round()}%',
                  style: const TextStyle(
                    fontFamily: 'JetBrains Mono',
                    color: Color(0xFF94A3B8),
                    fontSize: 10.5,
                  ),
                ),
                const SizedBox(width: 4),
                _viewportIconButton(
                  key: const Key('qudspad_3d_zoom_out'),
                  icon: Icons.zoom_out_rounded,
                  tooltip: 'Zoom Out',
                  color: const Color(0xFF94A3B8),
                  onTap: () => _zoomBy(0.82),
                ),
                _viewportIconButton(
                  key: const Key('qudspad_3d_zoom_in'),
                  icon: Icons.zoom_in_rounded,
                  tooltip: 'Zoom In',
                  color: const Color(0xFF94A3B8),
                  onTap: () => _zoomBy(1.22),
                ),
                _viewportIconButton(
                  key: const Key('qudspad_3d_reset'),
                  icon: Icons.refresh_rounded,
                  tooltip: 'Reset Orbit',
                  color: const Color(0xFF94A3B8),
                  onTap: _resetCamera,
                ),
              ],
            ),
          ),
          Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                final factor = event.scrollDelta.dy < 0 ? 1.12 : 0.89;
                _zoomBy(factor);
              }
            },
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                _EagerScaleGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        _EagerScaleGestureRecognizer>(
                  () => _EagerScaleGestureRecognizer(),
                  (instance) {
                    instance
                      ..onStart = (_) {
                        _zoomAtScaleStart = _zoom;
                      }
                      ..onUpdate = (details) {
                        setState(() {
                          if (details.pointerCount >= 2 ||
                              (details.scale - 1.0).abs() > 0.005) {
                            _zoom = (_zoomAtScaleStart * details.scale)
                                .clamp(0.35, 3.5);
                          }
                          _yawDelta -= details.focalPointDelta.dx * 0.011;
                          _pitchDelta =
                              (_pitchDelta + details.focalPointDelta.dy * 0.008)
                                  .clamp(-0.95, 1.05);
                        });
                      };
                  },
                ),
                DoubleTapGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        DoubleTapGestureRecognizer>(
                  () => DoubleTapGestureRecognizer(),
                  (instance) {
                    instance.onDoubleTap = _resetCamera;
                  },
                ),
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: SizedBox(
                  key: const Key('qudspad_3d_viewport'),
                  height: 270,
                  child: CustomPaint(
                    painter: _Scene3DPainter(
                      scene: widget.scene,
                      yawDelta: _yawDelta,
                      pitchDelta: _pitchDelta,
                      zoom: _zoom,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Vec3 {
  const _Vec3(this.x, this.y, this.z);
  final double x, y, z;
  _Vec3 operator -(_Vec3 o) => _Vec3(x - o.x, y - o.y, z - o.z);
  _Vec3 operator +(_Vec3 o) => _Vec3(x + o.x, y + o.y, z + o.z);
  _Vec3 operator *(double s) => _Vec3(x * s, y * s, z * s);
  double dot(_Vec3 o) => x * o.x + y * o.y + z * o.z;
  _Vec3 cross(_Vec3 o) =>
      _Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get len => math.sqrt(x * x + y * y + z * z);
  _Vec3 get norm {
    final l = len;
    return l < 1e-9 ? const _Vec3(0, 1, 0) : _Vec3(x / l, y / l, z / l);
  }
}

class _Face3D {
  const _Face3D(this.pts, this.depth, this.color);
  final List<Offset> pts;
  final double depth;
  final Color color;
}

class _Scene3DPainter extends CustomPainter {
  _Scene3DPainter({
    required this.scene,
    required this.yawDelta,
    required this.pitchDelta,
    this.zoom = 1.0,
  });

  final QudsGame3DSceneOutput scene;
  final double yawDelta;
  final double pitchDelta;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final top = parseHexColor(
      scene.skyColors.isNotEmpty ? scene.skyColors.first : null,
      const Color(0xFF060D1C),
    );
    final bot = parseHexColor(
      scene.skyColors.length > 1 ? scene.skyColors.last : null,
      const Color(0xFF172E56),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bot],
        ).createShader(Offset.zero & size),
    );

    final cam = scene.camera;
    final target = _Vec3(cam.tx, cam.ty, cam.tz);
    final baseOffset = _Vec3(cam.x - cam.tx, cam.y - cam.ty, cam.z - cam.tz);
    final baseDist = math.max(1.0, baseOffset.len);
    final baseAzimuth = math.atan2(baseOffset.z, baseOffset.x);
    final baseElevation =
        math.asin((baseOffset.y / baseDist).clamp(-0.98, 0.98));
    final az = baseAzimuth + yawDelta;
    final el = (baseElevation + pitchDelta).clamp(0.06, math.pi * 0.47);
    final dist = (baseDist / zoom).clamp(2.2, 48.0);
    final eye = target +
        _Vec3(
          dist * math.cos(el) * math.cos(az),
          dist * math.sin(el),
          dist * math.cos(el) * math.sin(az),
        );
    final forward = (target - eye).norm;
    final right = forward.cross(const _Vec3(0, 1, 0)).norm;
    final up = right.cross(forward).norm;
    final focal = (size.height * 0.5) /
        math.tan((cam.fov.clamp(25.0, 110.0) * math.pi / 180.0) * 0.5);

    (Offset, double)? project(_Vec3 p) {
      final d = p - eye;
      final z = d.dot(forward);
      if (z <= 0.2) return null;
      final x = d.dot(right);
      final y = d.dot(up);
      return (
        Offset(size.width * 0.5 + (x / z) * focal,
            size.height * 0.5 - (y / z) * focal),
        z
      );
    }

    final sun = _Vec3(scene.sunX, scene.sunY, scene.sunZ).norm;
    final faces = <_Face3D>[];

    // Draw planes/grids first
    for (final m in scene.meshes) {
      if (m.kind == 'plane') {
        final halfX = m.sx * 0.5;
        final halfZ = m.sz * 0.5;
        final step = math.max(1.0, m.gridStep);
        final gridPaint = Paint()
          ..color = parseHexColor(m.gridColor, const Color(0xFF38BDF8))
              .withValues(alpha: 0.35)
          ..strokeWidth = 1;
        for (double gx = -halfX; gx <= halfX + 0.01; gx += step) {
          final a = project(_Vec3(m.x + gx, m.y, m.z - halfZ));
          final b = project(_Vec3(m.x + gx, m.y, m.z + halfZ));
          if (a != null && b != null) canvas.drawLine(a.$1, b.$1, gridPaint);
        }
        for (double gz = -halfZ; gz <= halfZ + 0.01; gz += step) {
          final a = project(_Vec3(m.x - halfX, m.y, m.z + gz));
          final b = project(_Vec3(m.x + halfX, m.y, m.z + gz));
          if (a != null && b != null) canvas.drawLine(a.$1, b.$1, gridPaint);
        }
      } else if (m.kind == 'sphere') {
        final c = project(_Vec3(m.x, m.y, m.z));
        if (c != null) {
          final rPx = (m.sx * 0.5 / c.$2) * focal;
          final base = parseHexColor(m.color, const Color(0xFF38BDF8));
          faces.add(
            _Face3D([c.$1, Offset(rPx, 0)], c.$2, base),
          );
        }
      } else {
        // Box / prism / default mesh
        final hx = m.sx * 0.5;
        final hy = m.sy * 0.5;
        final hz = m.sz * 0.5;
        final verts = [
          _Vec3(m.x - hx, m.y - hy, m.z - hz),
          _Vec3(m.x + hx, m.y - hy, m.z - hz),
          _Vec3(m.x + hx, m.y + hy, m.z - hz),
          _Vec3(m.x - hx, m.y + hy, m.z - hz),
          _Vec3(m.x - hx, m.y - hy, m.z + hz),
          _Vec3(m.x + hx, m.y - hy, m.z + hz),
          _Vec3(m.x + hx, m.y + hy, m.z + hz),
          _Vec3(m.x - hx, m.y + hy, m.z + hz),
        ];
        const quads = [
          [0, 1, 2, 3],
          [5, 4, 7, 6],
          [4, 0, 3, 7],
          [1, 5, 6, 2],
          [3, 2, 6, 7],
          [4, 5, 1, 0],
        ];
        final base = parseHexColor(m.color, const Color(0xFF10B981));
        for (final q in quads) {
          final v0 = verts[q[0]];
          final v1 = verts[q[1]];
          final v2 = verts[q[2]];
          final v3 = verts[q[3]];
          final normal = (v1 - v0).cross(v2 - v0).norm;
          final p0 = project(v0);
          final p1 = project(v1);
          final p2 = project(v2);
          final p3 = project(v3);
          if (p0 == null || p1 == null || p2 == null || p3 == null) continue;
          final shade = (scene.ambient + math.max(0.0, normal.dot(sun)) * 0.72)
              .clamp(0.25, 1.0);
          final shaded = Color.fromARGB(
            255,
            ((base.r * 255) * shade).round().clamp(0, 255),
            ((base.g * 255) * shade).round().clamp(0, 255),
            ((base.b * 255) * shade).round().clamp(0, 255),
          );
          faces.add(
            _Face3D(
              [p0.$1, p1.$1, p2.$1, p3.$1],
              (p0.$2 + p1.$2 + p2.$2 + p3.$2) * 0.25,
              shaded,
            ),
          );
        }
      }
    }

    faces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in faces) {
      if (f.pts.length == 2) {
        final center = f.pts[0];
        final r = f.pts[1].dx;
        final rect = Rect.fromCircle(center: center, radius: r);
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.35, -0.35),
              colors: [
                Color.lerp(f.color, Colors.white, 0.55)!,
                f.color,
                Color.lerp(f.color, Colors.black, 0.45)!,
              ],
            ).createShader(rect),
        );
      } else {
        final path = Path()..addPolygon(f.pts, true);
        canvas.drawPath(path, Paint()..color = f.color);
        canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.14)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Scene3DPainter oldDelegate) => true;
}
