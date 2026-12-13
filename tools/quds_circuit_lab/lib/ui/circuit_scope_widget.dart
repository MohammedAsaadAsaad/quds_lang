import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../kernel/circuit_solver.dart';

/// Zero-copy multi-channel native Flutter Oscilloscope & Parameter Sweep
/// plotter reading `Float64List` waveforms directly from `QudsKernel.handles`.
class CircuitScopeWidget extends StatefulWidget {
  const CircuitScopeWidget({
    super.key,
    required this.transient,
    this.sweep,
    this.title = 'Oscilloscope',
    this.isArabic = true,
    this.height = 220,
    this.probedIds = const {},
    this.onRunTransient,
  });

  final CircuitTransientResult? transient;
  final CircuitSweepResult? sweep;
  final String title;
  final bool isArabic;
  final double height;
  final Set<String> probedIds;
  final VoidCallback? onRunTransient;

  @override
  State<CircuitScopeWidget> createState() => _CircuitScopeWidgetState();
}

class _CircuitScopeWidgetState extends State<CircuitScopeWidget> {
  bool _showVoltage = true;
  bool _showSweep = false;

  @override
  void didUpdateWidget(covariant CircuitScopeWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sweep != null && oldWidget.sweep != widget.sweep) {
      _showSweep = true;
    } else if (widget.sweep == null && _showSweep) {
      _showSweep = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSweep = widget.sweep != null;
    final showSweepNow = hasSweep && _showSweep;
    final tr = widget.transient;

    // Pick channels to plot: probed components first, otherwise up to 3 main components
    final channels = <(String, String, Color, Float64List)>[];
    if (!showSweepNow && tr != null) {
      final map = _showVoltage ? tr.branchVoltages : tr.branchCurrents;
      final orderedKeys = [
        for (final k in map.keys)
          if (widget.probedIds.contains(k)) k,
        for (final k in map.keys)
          if (!widget.probedIds.contains(k) && !k.startsWith('W')) k,
      ];
      for (final id in orderedKeys.take(4)) {
        final data = map[id];
        if (data == null || data.isEmpty) continue;
        channels.add((
          id,
          tr.channelLabels[id] ?? id,
          _parseHex(tr.channelColors[id] ?? '#38BDF8'),
          data,
        ));
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C131B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1F2E3E)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart, size: 16, color: Color(0xFF38BDF8)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  showSweepNow
                      ? (widget.isArabic
                          ? 'منحنى المسح البارامتري (${widget.sweep!.componentId})'
                          : 'Parameter Sweep (${widget.sweep!.componentId})')
                      : widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (hasSweep) ...[
                _ScopePill(
                  label: widget.isArabic ? 'مسح' : 'Sweep',
                  active: showSweepNow,
                  onTap: () => setState(() => _showSweep = true),
                ),
                const SizedBox(width: 4),
              ],
              _ScopePill(
                label: 'V(t)',
                active: !showSweepNow && _showVoltage,
                onTap: () => setState(() {
                  _showSweep = false;
                  _showVoltage = true;
                }),
              ),
              const SizedBox(width: 4),
              _ScopePill(
                label: 'I(t)',
                active: !showSweepNow && !_showVoltage,
                onTap: () => setState(() {
                  _showSweep = false;
                  _showVoltage = false;
                }),
              ),
              if (widget.onRunTransient != null) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: widget.onRunTransient,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.refresh,
                        size: 14, color: Color(0xFF38BDF8)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: widget.height,
            child: showSweepNow
                ? CustomPaint(
                    painter: _SweepPainter(sweep: widget.sweep!),
                  )
                : (channels.isEmpty
                    ? Center(
                        child: Text(
                          widget.isArabic
                              ? 'لا توجد موجات بعد — شغّل المحاكاة الزمنية'
                              : 'No waveform data yet — run transient simulation',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                          ),
                        ),
                      )
                    : CustomPaint(
                        painter: _WaveformPainter(
                          channels: channels,
                          durationSec: tr!.duration,
                          unit: _showVoltage ? 'V' : 'A',
                        ),
                      )),
          ),
          const SizedBox(height: 8),
          if (showSweepNow)
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _LegendDot(
                  color: const Color(0xFF34D399),
                  label:
                      'I(${widget.sweep!.probeId}) [A]  (${widget.sweep!.parameterValues.first.toStringAsFixed(1)}..${widget.sweep!.parameterValues.last.toStringAsFixed(1)}${widget.sweep!.unit})',
                ),
                const _LegendDot(
                  color: Color(0xFFFBBF24),
                  label: 'P_total [W]',
                ),
              ],
            )
          else if (channels.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                for (final ch in channels)
                  _LegendDot(
                    color: ch.$3,
                    label:
                        '${ch.$2}: ${_fmtPeak(ch.$4)} ${_showVoltage ? 'V' : 'A'}',
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static String _fmtPeak(Float64List arr) {
    var peak = 0.0;
    for (var i = 0; i < arr.length; i++) {
      if (arr[i].abs() > peak) peak = arr[i].abs();
    }
    return peak.toStringAsFixed(2);
  }

  static Color _parseHex(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    }
    return const Color(0xFF38BDF8);
  }
}

class _ScopePill extends StatelessWidget {
  const _ScopePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF0EA5E9) : const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : const Color(0xFF94A3B8),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              fontFamily: 'JetBrainsMono',
            ),
          ),
        ),
      );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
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
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 10.5,
              fontFamily: 'JetBrainsMono',
            ),
          ),
        ],
      );
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.channels,
    required this.durationSec,
    required this.unit,
  });

  final List<(String, String, Color, Float64List)> channels;
  final double durationSec;
  final String unit;

  @override
  void paint(Canvas canvas, Size size) {
    _drawGraticule(canvas, size);
    var minY = 0.0;
    var maxY = 0.0;
    for (final ch in channels) {
      final arr = ch.$4;
      for (var i = 0; i < arr.length; i++) {
        if (arr[i] < minY) minY = arr[i];
        if (arr[i] > maxY) maxY = arr[i];
      }
    }
    final absMax = math.max(maxY.abs(), minY.abs());
    final span = absMax < 1e-4 ? 1.0 : absMax * 1.15;
    final yTop = minY < -1e-4 ? span : span;
    final yBot = minY < -1e-4 ? -span : -span * 0.12;

    double mapY(double v) =>
        size.height -
        ((v - yBot) / (yTop - yBot)).clamp(0.0, 1.0) * size.height;

    // Zero line
    final y0 = mapY(0);
    canvas.drawLine(
      Offset(0, y0),
      Offset(size.width, y0),
      Paint()
        ..color = const Color(0xFF334155)
        ..strokeWidth = 1.2,
    );

    for (final ch in channels) {
      final arr = ch.$4;
      if (arr.length < 2) continue;
      final path = Path();
      for (var i = 0; i < arr.length; i++) {
        final x = (i / (arr.length - 1)) * size.width;
        final y = mapY(arr[i]);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = ch.$3.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = ch.$3
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    _drawAxisTag(
        canvas, '+${yTop.toStringAsFixed(1)}$unit', const Offset(4, 3));
    _drawAxisTag(canvas, '${(durationSec * 1000).round()}ms',
        Offset(size.width - 44, size.height - 15));
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) => true;
}

class _SweepPainter extends CustomPainter {
  const _SweepPainter({required this.sweep});
  final CircuitSweepResult sweep;

  @override
  void paint(Canvas canvas, Size size) {
    _drawGraticule(canvas, size);
    final n = sweep.parameterValues.length;
    if (n < 2) return;

    void plotCurve(Float64List ys, Color color) {
      var maxY = 0.0;
      for (var i = 0; i < ys.length; i++) {
        if (ys[i] > maxY) maxY = ys[i];
      }
      final top = maxY < 1e-4 ? 1.0 : maxY * 1.15;
      final path = Path();
      for (var i = 0; i < n; i++) {
        final x = (i / (n - 1)) * size.width;
        final y = size.height - (ys[i] / top).clamp(0.0, 1.0) * size.height;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        canvas.drawCircle(Offset(x, y), 2.5, Paint()..color = color);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    plotCurve(sweep.probeCurrents, const Color(0xFF34D399));
    plotCurve(sweep.totalPowers, const Color(0xFFFBBF24));

    _drawAxisTag(
      canvas,
      '${sweep.parameterValues.first.toStringAsFixed(1)}${sweep.unit}',
      Offset(4, size.height - 15),
    );
    _drawAxisTag(
      canvas,
      '${sweep.parameterValues.last.toStringAsFixed(1)}${sweep.unit}',
      Offset(size.width - 42, size.height - 15),
    );
  }

  @override
  bool shouldRepaint(covariant _SweepPainter oldDelegate) => true;
}

void _drawGraticule(Canvas canvas, Size size) {
  final paint = Paint()
    ..color = const Color(0xFF182430)
    ..strokeWidth = 0.9;
  for (var i = 1; i < 6; i++) {
    final x = size.width * i / 6;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
  }
  for (var i = 1; i < 4; i++) {
    final y = size.height * i / 4;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
  }
}

void _drawAxisTag(Canvas canvas, String text, Offset pos) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        color: Color(0xFF94A3B8),
        fontSize: 9.5,
        fontFamily: 'JetBrainsMono',
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, pos);
}
