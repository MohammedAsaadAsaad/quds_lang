/// Flutter Host Layer for **Quds Signal Lab**.
///
/// Wraps [createSignalLabKernel] in a [QudsFlutterKernel] and registers native
/// Flutter display widgets (`signal:scope` and `signal:split_pane`) that read
/// zero-copy [SignalBuffer] handles directly via `ctx.resolveHandle<SignalBuffer>`
/// and render nested Quds child trees via `ctx.renderChildren()`.
library quds_signal_lab.flutter;

import 'package:flutter/material.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

import '../kernel/signal_kernel.dart';

/// Creates the complete [QudsFlutterKernel] for Signal Lab.
QudsFlutterKernel createSignalLabFlutterKernel() {
  final kernel = createSignalLabKernel();
  final fk = QudsFlutterKernel(kernel);

  fk.registerWidget(
    'signal:scope',
    (ctx) {
      final buffer = ctx.resolveHandle<SignalBuffer>('signal');
      final title = ctx.strProp('title') ?? 'Oscilloscope';
      final height = (ctx.numProp('height') ?? 200.0).clamp(80.0, 600.0);
      final onReset = ctx.strProp('onReset');
      final traceColor =
          _parseHexColor(ctx.strProp('color')) ?? const Color(0xFF38BDF8);

      return Card(
        color: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      buffer == null
                          ? title
                          : '$title (${buffer.length} samples)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onReset != null)
                    TextButton(
                      onPressed: () => ctx.dispatch(onReset),
                      child: const Text('Reset'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: height,
                child: buffer == null
                    ? const Center(
                        child: Text(
                          'No signal bound',
                          style: TextStyle(color: Colors.white54),
                        ),
                      )
                    : CustomPaint(
                        painter: _OscilloscopePainter(
                          buffer: buffer,
                          color: traceColor,
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    },
    descriptor: kernel.widgets.firstWhere((w) => w.name == 'signal:scope'),
  );

  fk.registerWidget(
    'signal:split_pane',
    (ctx) {
      final ratio = (ctx.numProp('ratio') ?? 0.5).clamp(0.2, 0.8);
      final rendered = ctx.renderChildren();
      if (rendered.isEmpty) return const SizedBox.shrink();
      if (rendered.length == 1) return rendered.first;
      final leftFlex = (ratio * 100).round();
      final rightFlex = 100 - leftFlex;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: leftFlex, child: rendered[0]),
          const SizedBox(width: 12),
          Expanded(flex: rightFlex, child: rendered[1]),
        ],
      );
    },
    descriptor: kernel.widgets.firstWhere((w) => w.name == 'signal:split_pane'),
  );

  return fk;
}

class _OscilloscopePainter extends CustomPainter {
  const _OscilloscopePainter({required this.buffer, required this.color});

  final SignalBuffer buffer;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0x2694A3B8)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      gridPaint,
    );

    final samples = buffer.samples;
    if (samples.length < 2) return;
    final peak = buffer.computePeak();
    final scale = peak > 1e-9 ? (size.height * 0.42) / peak : 1.0;

    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = (i / (samples.length - 1)) * size.width;
      final y = size.height / 2 - samples[i] * scale;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _OscilloscopePainter oldDelegate) =>
      oldDelegate.buffer != buffer || oldDelegate.color != color;
}

Color? _parseHexColor(String? raw) {
  if (raw == null) return null;
  final clean = raw.trim().replaceFirst('#', '');
  if (clean.length == 6) {
    final v = int.tryParse('FF$clean', radix: 16);
    return v != null ? Color(v) : null;
  }
  if (clean.length == 8) {
    final v = int.tryParse(clean, radix: 16);
    return v != null ? Color(v) : null;
  }
  return null;
}
