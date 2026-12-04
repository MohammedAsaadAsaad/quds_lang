/// Refined Obsidian-Emerald design system for Quds Control v3.0.
///
/// Follows strict 8pt spacing, restrained 1-accent color hierarchy, flat
/// hairline-bordered grouped surfaces (Apple / Railway / Linear aesthetic),
/// and crisp Arabic RTL + tabular numeric typography.
library;

import 'package:flutter/material.dart';

class QudsColors {
  static const Color bg = Color(0xFF070B12);
  static const Color chrome = Color(0xFF0B111C);
  static const Color surface = Color(0xFF101827);
  static const Color surfaceHover = Color(0xFF162033);
  static const Color divider = Color(0xFF1E293B);
  static const Color border = Color(0xFF223047);

  static const Color emerald = Color(0xFF10B981);
  static const Color emeraldSoft = Color(0xFF34D399);
  static const Color sky = Color(0xFF38BDF8);
  static const Color amber = Color(0xFFF59E0B);
  static const Color coral = Color(0xFFF43F5E);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
}

ThemeData buildQudsControlTheme({String fontFamily = 'IBMPlexSansArabic'}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: QudsColors.emerald,
    brightness: Brightness.dark,
    surface: QudsColors.surface,
    primary: QudsColors.emerald,
    secondary: QudsColors.sky,
    error: QudsColors.coral,
  );
  const fallback = ['Cairo', 'IBMPlexSansArabic'];
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: fontFamily,
    fontFamilyFallback: fallback,
    colorScheme: scheme,
    scaffoldBackgroundColor: QudsColors.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: QudsColors.chrome,
      foregroundColor: QudsColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: QudsColors.textPrimary,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: QudsColors.divider,
      thickness: 0.8,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: QudsColors.bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
        borderSide: const BorderSide(color: QudsColors.emerald, width: 1.4),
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
        minimumSize: const Size(0, 46),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fallback,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: QudsColors.textPrimary,
        minimumSize: const Size(0, 46),
        side: const BorderSide(color: QudsColors.border),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fallback,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: QudsColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
        fontWeight: FontWeight.w600,
        fontSize: 13,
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
      fontFamilyFallback: const ['Cairo', 'IBMPlexSansArabic'],
      fontSize: size,
      color: color,
      fontWeight: weight,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// Crisp brand icon (`assets/icon/app_icon.png`) with graceful vector fallback.
class QudsBrandIcon extends StatelessWidget {
  const QudsBrandIcon({
    super.key,
    this.size = 38,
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
        borderRadius: BorderRadius.circular(size * 0.25),
        border: Border.all(
          color: QudsColors.emerald.withValues(alpha: glow ? 0.5 : 0.25),
          width: glow ? 1.4 : 0.9,
        ),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: QudsColors.emerald.withValues(alpha: 0.25),
                  blurRadius: 28,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.23),
        child: Image.asset(
          'assets/icon/app_icon.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: const Color(0xFF0A1924),
            alignment: Alignment.center,
            child: Icon(
              Icons.shield_rounded,
              size: size * 0.55,
              color: QudsColors.emerald,
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean section label above grouped cards (Apple / One UI hierarchy).
class QudsSectionHeader extends StatelessWidget {
  const QudsSectionHeader({
    super.key,
    required this.title,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4, left: 2, right: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: QudsColors.textSecondary,
              letterSpacing: 0.2,
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Flat obsidian surface container with clean 0.8px hairline border.
class QudsSurface extends StatelessWidget {
  const QudsSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.radius = 16,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: QudsColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border:
            Border.all(color: borderColor ?? QudsColors.divider, width: 0.9),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Grouped list card with crisp internal dividers (zero nested boxes!).
class QudsListGroup extends StatelessWidget {
  const QudsListGroup({
    super.key,
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: QudsColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: QudsColors.divider, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Smooth pill segmented control (like iOS / Linear segmented tabs).
class QudsSegmentedControl extends StatelessWidget {
  const QudsSegmentedControl({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: QudsColors.chrome,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: QudsColors.divider),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: selectedIndex == i
                        ? QudsColors.surfaceHover
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selectedIndex == i
                          ? QudsColors.border
                          : Colors.transparent,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selectedIndex == i
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: selectedIndex == i
                          ? QudsColors.textPrimary
                          : QudsColors.textSecondary,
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

/// Compact semantic status badge.
class QudsStatusPill extends StatelessWidget {
  const QudsStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.pulsing = false,
  });

  final String label;
  final Color color;
  final bool pulsing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pulsing) ...[
            QudsPulseDot(color: color, size: 6.5),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated pulsing status dot.
class QudsPulseDot extends StatefulWidget {
  const QudsPulseDot({
    super.key,
    required this.color,
    this.size = 7,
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
              color: widget.color.withValues(alpha: 0.3 + _ctrl.value * 0.45),
              blurRadius: 4 + _ctrl.value * 4,
            ),
          ],
        ),
      ),
    );
  }
}

/// Smooth gradient-filled area sparkline chart.
class QudsAreaSparkline extends StatelessWidget {
  const QudsAreaSparkline({
    super.key,
    required this.values,
    required this.color,
    this.height = 128,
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
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)),
      Paint()..color = QudsColors.bg,
    );

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(12, y), Offset(size.width - 12, y), gridPaint);
    }

    if (values.isEmpty) return;

    final maxVal = values.reduce((a, b) => a > b ? a : b);
    final minVal = values.reduce((a, b) => a < b ? a : b);
    final span = (maxVal - minVal).abs() < 0.01
        ? (maxVal <= 0 ? 1.0 : maxVal * 0.25)
        : (maxVal - minVal) * 1.25;
    final floor = (minVal - span * 0.1).clamp(0.0, double.infinity);
    final ceiling = floor + span;

    const padX = 14.0;
    const padY = 16.0;
    final usableW = size.width - padX * 2;
    final usableH = size.height - padY * 2;
    final stepX = values.length > 1 ? usableW / (values.length - 1) : 0.0;

    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final norm = ((values[i] - floor) / (ceiling - floor)).clamp(0.0, 1.0);
      points.add(Offset(padX + i * stepX, size.height - padY - norm * usableH));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final midX = (points[i].dx + points[i + 1].dx) / 2;
      linePath.cubicTo(
        midX,
        points[i].dy,
        midX,
        points[i + 1].dy,
        points[i + 1].dx,
        points[i + 1].dy,
      );
    }

    final areaPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height - 4)
      ..lineTo(points.first.dx, size.height - 4)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0.0)],
        ).createShader(rect),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    final last = points.last;
    canvas.drawCircle(
        last, 6.5, Paint()..color = color.withValues(alpha: 0.24));
    canvas.drawCircle(last, 3.4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _AreaSparklinePainter old) =>
      old.values != values || old.color != color;
}
