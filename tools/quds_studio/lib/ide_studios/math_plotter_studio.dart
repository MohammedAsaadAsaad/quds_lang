/// Interactive mathematical expression plotter with numerical derivatives, integrals, and roots.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

// =============================================================================
// #3 — Interactive Math & Formula Plotter (`quds:math` + Derivative/Integral)
// =============================================================================

/// Evaluates common mathematical expressions in `x`, `a`, `b` (`+ - * / ^`,
/// `sin`, `cos`, `tan`, `sqrt`, `abs`, `exp`, `ln`, `pi`).
double evaluateMathExpression(String expr, double x, double a, double b) {
  final s = expr.replaceAll(' ', '');
  var pos = 0;

  late double Function() parseExpr;

  double parseFactor() {
    if (pos < s.length && s[pos] == '-') {
      pos++;
      return -parseFactor();
    }
    if (pos < s.length && s[pos] == '+') {
      pos++;
      return parseFactor();
    }
    if (pos < s.length && s[pos] == '(') {
      pos++;
      final val = parseExpr();
      if (pos < s.length && s[pos] == ')') pos++;
      return val;
    }
    // Identifier / function
    if (pos < s.length && RegExp(r'[A-Za-z]').hasMatch(s[pos])) {
      final start = pos;
      while (pos < s.length && RegExp(r'[A-Za-z0-9_]').hasMatch(s[pos])) {
        pos++;
      }
      final name = s.substring(start, pos);
      if (pos < s.length && s[pos] == '(') {
        pos++;
        final arg = parseExpr();
        if (pos < s.length && s[pos] == ')') pos++;
        switch (name) {
          case 'sin':
            return math.sin(arg);
          case 'cos':
            return math.cos(arg);
          case 'tan':
            return math.tan(arg);
          case 'sqrt':
            return arg < 0 ? double.nan : math.sqrt(arg);
          case 'abs':
            return arg.abs();
          case 'exp':
            return math.exp(arg);
          case 'ln':
            return arg <= 0 ? double.nan : math.log(arg);
          default:
            return arg;
        }
      }
      switch (name) {
        case 'x':
          return x;
        case 'a':
          return a;
        case 'b':
          return b;
        case 'pi':
          return math.pi;
        case 'e':
          return math.e;
        default:
          return 0.0;
      }
    }
    // Number
    final start = pos;
    while (pos < s.length && RegExp(r'[0-9.]').hasMatch(s[pos])) {
      pos++;
    }
    if (start == pos) return 0.0;
    return double.tryParse(s.substring(start, pos)) ?? 0.0;
  }

  double parsePower() {
    var base = parseFactor();
    if (pos < s.length && s[pos] == '^') {
      pos++;
      final exp = parsePower();
      base = math.pow(base, exp).toDouble();
    }
    return base;
  }

  double parseTerm() {
    var val = parsePower();
    while (pos < s.length && (s[pos] == '*' || s[pos] == '/')) {
      final op = s[pos++];
      final rhs = parsePower();
      val = op == '*' ? val * rhs : (rhs == 0 ? double.nan : val / rhs);
    }
    return val;
  }

  parseExpr = () {
    var val = parseTerm();
    while (pos < s.length && (s[pos] == '+' || s[pos] == '-')) {
      final op = s[pos++];
      final rhs = parseTerm();
      val = op == '+' ? val + rhs : val - rhs;
    }
    return val;
  };

  try {
    return parseExpr();
  } catch (_) {
    return double.nan;
  }
}

/// Numerical definite integral via Simpson/Trapezoid rule over `[xMin, xMax]`.
double computeNumericalIntegral(
  String expr,
  double a,
  double b, {
  double xMin = -3.14,
  double xMax = 3.14,
  int steps = 200,
}) {
  final h = (xMax - xMin) / steps;
  var sum = 0.0;
  for (var i = 0; i <= steps; i++) {
    final x = xMin + i * h;
    final y = evaluateMathExpression(expr, x, a, b);
    if (!y.isFinite) continue;
    final w = (i == 0 || i == steps) ? 0.5 : 1.0;
    sum += w * y;
  }
  return sum * h;
}

/// Finds approximate real roots of `expr(x) = 0` in `[xMin, xMax]`.
List<double> findNumericalRoots(
  String expr,
  double a,
  double b, {
  double xMin = -6.0,
  double xMax = 6.0,
}) {
  final roots = <double>[];
  const steps = 240;
  final dx = (xMax - xMin) / steps;
  var prevX = xMin;
  var prevY = evaluateMathExpression(expr, prevX, a, b);
  for (var i = 1; i <= steps; i++) {
    final cx = xMin + i * dx;
    final cy = evaluateMathExpression(expr, cx, a, b);
    if (prevY.isFinite &&
        cy.isFinite &&
        prevY * cy <= 0 &&
        (cy - prevY).abs() > 1e-9) {
      final root = prevX - prevY * (cx - prevX) / (cy - prevY);
      if (roots.isEmpty || (root - roots.last).abs() > 0.12) {
        roots.add(root);
      }
    }
    prevX = cx;
    prevY = cy;
  }
  return roots;
}

String generateQudsMathPlotCode(String expr, double a, double b) {
  return '''use quds:math as math
use quds:viz as viz

a = ${a.toStringAsFixed(2)}
b = ${b.toStringAsFixed(2)}
f(x: double) -> double => $expr

xs = [for i in -60..60: i * 0.1]
ys = [for x in xs: f(x)]
viz.lineChart(title: "f(x) = $expr", x: xs, y: ys)
''';
}

class QudsMathPlotterStudioWidget extends StatefulWidget {
  const QudsMathPlotterStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsMathPlotterStudioWidget> createState() =>
      _QudsMathPlotterStudioWidgetState();
}

class _QudsMathPlotterStudioWidgetState
    extends State<QudsMathPlotterStudioWidget> {
  late final TextEditingController _exprCtrl;
  double _a = 2.0;
  double _b = 1.5;
  bool _showDerivative = true;

  @override
  void initState() {
    super.initState();
    _exprCtrl = TextEditingController(text: 'a*sin(b*x)*cos(0.5*x)');
  }

  @override
  void dispose() {
    _exprCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final expr =
        _exprCtrl.text.trim().isEmpty ? 'sin(x)' : _exprCtrl.text.trim();
    final integral =
        computeNumericalIntegral(expr, _a, _b, xMin: 0, xMax: math.pi);
    final roots = findNumericalRoots(expr, _a, _b);
    final code = generateQudsMathPlotCode(expr, _a, _b);

    return Material(
      key: const Key('ide_math_plotter_view'),
      color: bg,
      child: Column(
        children: [
          studioHeaderBar(
            icon: Icons.functions_rounded,
            accent: const Color(0xFF38BDF8),
            title: widget.arabic
                ? 'مختبر المعادلات والرسوم الرياضية (quds:math Plotter)'
                : 'Interactive Math & Formula Plotter (quds:math)',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilterChip(
                selected: _showDerivative,
                label: Text(widget.arabic ? "المشتقة f'(x)" : "f'(x)",
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _showDerivative = v),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_math_insert_btn'),
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'إدراج كود الرسم' : 'Insert Plot',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Formula & Sliders
                SizedBox(
                  width: 265,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _exprCtrl,
                            textDirection: TextDirection.ltr,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: Color(0xFF38BDF8),
                            ),
                            decoration: const InputDecoration(
                              labelText: 'f(x)',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 5,
                            runSpacing: 5,
                            children: [
                              for (final p in [
                                'a*sin(b*x)*cos(0.5*x)',
                                'a*x^2 - b',
                                'exp(-0.2*x^2)*cos(b*x)',
                                'a*sin(b*x)',
                              ])
                                ActionChip(
                                  label: Text(p,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10)),
                                  onPressed: () =>
                                      setState(() => _exprCtrl.text = p),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          studioCompactSlider(
                            context,
                            'Parameter a',
                            _a.toStringAsFixed(2),
                            _a,
                            -4.0,
                            4.0,
                            (v) => setState(() => _a = v),
                            text,
                            muted,
                          ),
                          studioCompactSlider(
                            context,
                            'Parameter b',
                            _b.toStringAsFixed(2),
                            _b,
                            0.2,
                            4.0,
                            (v) => setState(() => _b = v),
                            text,
                            muted,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '∫₀^π f(x) dx = ${integral.toStringAsFixed(3)}',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: Color(0xFF34D399)),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Roots (${roots.length}): ${roots.take(4).map((r) => r.toStringAsFixed(2)).join(', ')}',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10.5,
                                      color: Color(0xFFFBBF24)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Live Cartesian Graph
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: CustomPaint(
                      painter: _MathPlotCanvasPainter(
                        expr: expr,
                        a: _a,
                        b: _b,
                        showDerivative: _showDerivative,
                        roots: roots,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                // Code
                Expanded(
                  flex: 3,
                  child: studioCodeSidePanel(
                    title: widget.arabic
                        ? 'كود quds:math وquds:viz'
                        : 'Generated quds:math Code',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF7DD3FC),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MathPlotCanvasPainter extends CustomPainter {
  const _MathPlotCanvasPainter({
    required this.expr,
    required this.a,
    required this.b,
    required this.showDerivative,
    required this.roots,
  });

  final String expr;
  final double a;
  final double b;
  final bool showDerivative;
  final List<double> roots;

  Offset _toScreen(double wx, double wy, Size size) {
    final sx = ((wx + 6.0) / 12.0) * size.width;
    final sy = size.height / 2 - (wy / 4.0) * (size.height / 2);
    return Offset(sx, sy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1;
    for (var x = -6; x <= 6; x++) {
      final p = _toScreen(x.toDouble(), 0, size);
      canvas.drawLine(Offset(p.dx, 0), Offset(p.dx, size.height), grid);
    }
    for (var y = -4; y <= 4; y++) {
      final p = _toScreen(0, y.toDouble(), size);
      canvas.drawLine(Offset(0, p.dy), Offset(size.width, p.dy), grid);
    }
    // Axes
    final axis = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 1.6;
    canvas.drawLine(
        Offset(0, size.height / 2), Offset(size.width, size.height / 2), axis);
    canvas.drawLine(
        Offset(size.width / 2, 0), Offset(size.width / 2, size.height), axis);

    // Shaded integral [0, pi]
    final fillPath = Path();
    final zeroPt = _toScreen(0, 0, size);
    fillPath.moveTo(zeroPt.dx, zeroPt.dy);
    for (var i = 0; i <= 60; i++) {
      final x = (i / 60.0) * math.pi;
      final y = evaluateMathExpression(expr, x, a, b);
      if (y.isFinite) {
        final pt = _toScreen(x, y.clamp(-4.2, 4.2), size);
        fillPath.lineTo(pt.dx, pt.dy);
      }
    }
    final piPt = _toScreen(math.pi, 0, size);
    fillPath
      ..lineTo(piPt.dx, piPt.dy)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.18),
    );

    // f'(x) derivative curve
    if (showDerivative) {
      final dPath = Path();
      var first = true;
      for (var i = 0; i <= 240; i++) {
        final x = -6.0 + (i / 240.0) * 12.0;
        const h = 0.01;
        final dy = (evaluateMathExpression(expr, x + h, a, b) -
                evaluateMathExpression(expr, x - h, a, b)) /
            (2 * h);
        if (!dy.isFinite || dy.abs() > 4.5) {
          first = true;
          continue;
        }
        final pt = _toScreen(x, dy, size);
        if (first) {
          dPath.moveTo(pt.dx, pt.dy);
          first = false;
        } else {
          dPath.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        dPath,
        Paint()
          ..color = const Color(0xFFF472B6).withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // f(x) primary curve
    final fPath = Path();
    var first = true;
    for (var i = 0; i <= 260; i++) {
      final x = -6.0 + (i / 260.0) * 12.0;
      final y = evaluateMathExpression(expr, x, a, b);
      if (!y.isFinite || y.abs() > 4.5) {
        first = true;
        continue;
      }
      final pt = _toScreen(x, y, size);
      if (first) {
        fPath.moveTo(pt.dx, pt.dy);
        first = false;
      } else {
        fPath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      fPath,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.drawPath(
      fPath,
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Highlight real roots
    for (final r in roots) {
      final pt = _toScreen(r, 0, size);
      canvas.drawCircle(pt, 4.5, Paint()..color = const Color(0xFFFBBF24));
    }
  }

  @override
  bool shouldRepaint(covariant _MathPlotCanvasPainter oldDelegate) => true;
}
