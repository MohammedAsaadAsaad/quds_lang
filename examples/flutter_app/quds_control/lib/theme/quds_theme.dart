/// Flagship Obsidian-Emerald design system and reusable visual components
/// for Quds Control v2.0 (Mobile & Desktop).
library;

import 'package:flutter/material.dart';

class QudsColors {
  static const Color bg = Color(0xFF060A12);
  static const Color sidebar = Color(0xFF0A101D);
  static const Color surface = Color(0xFF0E1626);
  static const Color surfaceElevated = Color(0xFF142036);
  static const Color border = Color(0xFF1E2B44);
  static const Color borderGlow = Color(0xFF2B4166);

  static const Color emerald = Color(0xFF10B981);
  static const Color emeraldSoft = Color(0xFF6EE7B7);
  static const Color cyan = Color(0xFF38BDF8);
  static const Color violet = Color(0xFFA78BFA);
  static const Color amber = Color(0xFFF59E0B);
  static const Color coral = Color(0xFFF43F5E);

  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
}

ThemeData buildQudsControlTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: QudsColors.emerald,
    brightness: Brightness.dark,
    surface: QudsColors.surface,
    primary: QudsColors.emerald,
    secondary: QudsColors.cyan,
    error: QudsColors.coral,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'IBMPlexSansArabic',
    colorScheme: scheme,
    scaffoldBackgroundColor: QudsColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: QudsColors.sidebar,
      foregroundColor: QudsColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    dividerTheme: const DividerThemeData(
      color: QudsColors.border,
      thickness: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: QudsColors.bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: QudsColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: QudsColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: QudsColors.emerald, width: 1.5),
      ),
      labelStyle:
          const TextStyle(color: QudsColors.textSecondary, fontSize: 13),
      hintStyle: const TextStyle(color: QudsColors.textMuted, fontSize: 13),
      isDense: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: QudsColors.emerald,
        foregroundColor: const Color(0xFF04130D),
        textStyle: const TextStyle(
          fontFamily: 'IBMPlexSansArabic',
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: QudsColors.textPrimary,
        side: const BorderSide(color: QudsColors.borderGlow),
        textStyle: const TextStyle(
          fontFamily: 'IBMPlexSansArabic',
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: const TextStyle(
        fontFamily: 'IBMPlexSansArabic',
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
    ),
  );
}

TextStyle qudsMonoStyle({
  double size = 12,
  Color color = QudsColors.textPrimary,
  FontWeight weight = FontWeight.w400,
}) =>
    TextStyle(
      fontFamily: 'JetBrainsMono',
      fontSize: size,
      color: color,
      fontWeight: weight,
    );

/// Crisp Quds Control brand emblem backed by `assets/icon/app_icon.png`.
class QudsBrandIcon extends StatelessWidget {
  const QudsBrandIcon({
    super.key,
    this.size = 40,
    this.glow = false,
  });

  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.26),
        border: Border.all(
          color: QudsColors.emerald.withValues(alpha: glow ? 0.55 : 0.3),
          width: glow ? 1.5 : 1,
        ),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: QudsColors.emerald.withValues(alpha: 0.28),
                  blurRadius: 28,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: Image.asset(
          'assets/icon/app_icon.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [QudsColors.emerald, QudsColors.cyan],
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.shield_rounded,
              size: size * 0.56,
              color: const Color(0xFF04130D),
            ),
          ),
        ),
      ),
    );
  }
}

/// Elevated obsidian glass card with subtle gradient & crisp border.
class QudsGlassCard extends StatelessWidget {
  const QudsGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.gradient,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Gradient? gradient;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: gradient ??
            const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF111B2E), Color(0xFF0C1322)],
            ),
        border: Border.all(color: borderColor ?? QudsColors.border),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Tinted semantic status pill.
class QudsStatusPill extends StatelessWidget {
  const QudsStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.pulsing = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool pulsing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.38)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pulsing) ...[
            QudsPulseDot(color: color, size: 7),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated pulsing live dot for active servers and SSE streams.
class QudsPulseDot extends StatefulWidget {
  const QudsPulseDot({
    super.key,
    required this.color,
    this.size = 8,
  });

  final Color color;
  final double size;

  @override
  State<QudsPulseDot> createState() => _QudsPulseDotState();
}

class _QudsPulseDotState extends State<QudsPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color,
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: 0.35 + _ctrl.value * 0.45),
              blurRadius: 4 + _ctrl.value * 5,
              spreadRadius: _ctrl.value * 1.5,
            ),
          ],
        ),
      ),
    );
  }
}

/// Smooth gradient-filled area sparkline chart with subtle gridlines & active dot.
class QudsAreaSparkline extends StatelessWidget {
  const QudsAreaSparkline({
    super.key,
    required this.values,
    required this.color,
    this.height = 115,
  });

  final List<double> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _AreaSparklinePainter(values: values, color: color),
      ),
    );
  }
}

class _AreaSparklinePainter extends CustomPainter {
  _AreaSparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()..color = const Color(0xFF070C17);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)),
      bgPaint,
    );

    // Subtle horizontal gridlines
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(10, y), Offset(size.width - 10, y), gridPaint);
    }

    if (values.isEmpty) return;

    final maxVal = values.reduce((a, b) => a > b ? a : b);
    final minVal = values.reduce((a, b) => a < b ? a : b);
    final span = (maxVal - minVal).abs() < 0.01
        ? (maxVal <= 0 ? 1.0 : maxVal * 0.25)
        : (maxVal - minVal) * 1.25;
    final floor = (minVal - span * 0.1).clamp(0.0, double.infinity);
    final ceiling = floor + span;

    const padX = 12.0;
    const padY = 14.0;
    final usableW = size.width - padX * 2;
    final usableH = size.height - padY * 2;
    final stepX = values.length > 1 ? usableW / (values.length - 1) : 0.0;

    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final norm = ((values[i] - floor) / (ceiling - floor)).clamp(0.0, 1.0);
      final x = padX + i * stepX;
      final y = size.height - padY - norm * usableH;
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    // Gradient area fill under curve
    final areaPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height - 4)
      ..lineTo(points.first.dx, size.height - 4)
      ..close();
    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.30),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(rect);
    canvas.drawPath(areaPath, areaPaint);

    // Stroke curve
    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    // Glowing endpoint dot
    final last = points.last;
    canvas.drawCircle(
      last,
      7,
      Paint()..color = color.withValues(alpha: 0.25),
    );
    canvas.drawCircle(last, 3.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _AreaSparklinePainter old) =>
      old.values != values || old.color != color;
}
