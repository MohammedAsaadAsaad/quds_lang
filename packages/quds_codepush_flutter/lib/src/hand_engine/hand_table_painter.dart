import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'hand_rules.dart';

/// Luxury velvet table themes (Royal Emerald, Damascus Burgundy, Midnight Sapphire).
class HandTableTheme {
  const HandTableTheme({
    required this.id,
    required this.feltCenter,
    required this.feltEdge,
    required this.railColor,
    required this.goldAccent,
    required this.cardBackA,
    required this.cardBackB,
  });

  final String id;
  final Color feltCenter;
  final Color feltEdge;
  final Color railColor;
  final Color goldAccent;
  final Color cardBackA;
  final Color cardBackB;

  static HandTableTheme resolve(String id) {
    switch (id) {
      case 'burgundy':
        return const HandTableTheme(
          id: 'burgundy',
          feltCenter: Color(0xFF5A1424),
          feltEdge: Color(0xFF280710),
          railColor: Color(0xFF3E1C14),
          goldAccent: Color(0xFFF5C86B),
          cardBackA: Color(0xFF7F1D1D),
          cardBackB: Color(0xFF450A0A),
        );
      case 'sapphire':
        return const HandTableTheme(
          id: 'sapphire',
          feltCenter: Color(0xFF0E2E52),
          feltEdge: Color(0xFF061529),
          railColor: Color(0xFF1E293B),
          goldAccent: Color(0xFF38BDF8),
          cardBackA: Color(0xFF1D4ED8),
          cardBackB: Color(0xFF0F172A),
        );
      default:
        return const HandTableTheme(
          id: 'emerald',
          feltCenter: Color(0xFF0F5137),
          feltEdge: Color(0xFF062318),
          railColor: Color(0xFF3B2114),
          goldAccent: Color(0xFFEAB308),
          cardBackA: Color(0xFF065F46),
          cardBackB: Color(0xFF022C22),
        );
    }
  }
}

/// Renders the royal felt background with overhead chandelier spotlight,
/// mahogany border accent, and subtle golden geometric Arabesque medallion.
class HandFeltBackgroundPainter extends CustomPainter {
  HandFeltBackgroundPainter({required this.theme});

  final HandTableTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.0, -0.18),
          radius: 0.95,
          colors: [theme.feltCenter, theme.feltEdge],
        ).createShader(rect),
    );

    // Subtle inlaid golden geometric 8-point star medallion in center
    final cx = size.width * 0.5;
    final cy = size.height * 0.44;
    final r = math.min(size.width, size.height) * 0.24;
    final p = Paint()
      ..color = theme.goldAccent.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(Offset(cx, cy), r, p);
    canvas.drawCircle(Offset(cx, cy), r * 0.78, p);

    final starPath = Path();
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8.0;
      final rad = i.isEven ? r * 0.78 : r * 0.48;
      final x = cx + math.cos(a) * rad;
      final y = cy + math.sin(a) * rad;
      if (i == 0) {
        starPath.moveTo(x, y);
      } else {
        starPath.lineTo(x, y);
      }
    }
    starPath.close();
    canvas.drawPath(starPath, p);

    // Inner gold table rail border
    final inset = RRect.fromRectAndRadius(
      rect.deflate(6),
      const Radius.circular(18),
    );
    canvas.drawRRect(
      inset,
      Paint()
        ..color = theme.goldAccent.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant HandFeltBackgroundPainter oldDelegate) =>
      oldDelegate.theme.id != theme.id;
}

/// Crisp, realistic glossy ivory playing card widget (Face-up or Royal Pattern Back).
class HandCardTile extends StatelessWidget {
  const HandCardTile({
    super.key,
    this.card,
    required this.theme,
    this.width = 50,
    this.height = 72,
    this.selected = false,
    this.staged = false,
    this.faceDown = false,
    this.highlightGlow = false,
    this.onTap,
  });

  final HandCard? card;
  final HandTableTheme theme;
  final double width;
  final double height;
  final bool selected;
  final bool staged;
  final bool faceDown;
  final bool highlightGlow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final isBack = faceDown || c == null;

    Widget tile;
    if (isBack) {
      tile = Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [theme.cardBackA, theme.cardBackB],
          ),
          border: Border.all(
            color: highlightGlow
                ? const Color(0xFFFACC15)
                : theme.goldAccent.withValues(alpha: 0.7),
            width: highlightGlow ? 2.2 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: highlightGlow
                  ? const Color(0x99FACC15)
                  : const Color(0x66000000),
              blurRadius: highlightGlow ? 10 : 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Container(
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: theme.goldAccent.withValues(alpha: 0.45),
              width: 1,
            ),
          ),
          child: Center(
            child: Icon(
              Icons.auto_awesome,
              size: width * 0.36,
              color: theme.goldAccent.withValues(alpha: 0.75),
            ),
          ),
        ),
      );
    } else if (c.isJoker) {
      tile = Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7), Color(0xFFFDE68A)],
          ),
          border: Border.all(
            color: selected
                ? const Color(0xFF10B981)
                : (staged ? const Color(0xFF38BDF8) : const Color(0xFFD97706)),
            width: selected || staged ? 2.4 : 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? const Color(0xAA10B981)
                  : const Color(0x66000000),
              blurRadius: selected ? 10 : 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '★',
              style: TextStyle(
                fontSize: width * 0.40,
                color: const Color(0xFFB45309),
                fontWeight: FontWeight.w900,
                height: 1.0,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'JOKER',
              style: TextStyle(
                fontSize: (width * 0.16).clamp(7.0, 10.0),
                color: const Color(0xFF92400E),
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      );
    } else {
      final fg = c.isRed ? const Color(0xFFDC2626) : const Color(0xFF111827);
      tile = Container(
        width: width,
        height: height,
        padding: EdgeInsets.symmetric(
          horizontal: width * 0.09,
          vertical: height * 0.06,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFF8F5EC)],
          ),
          border: Border.all(
            color: selected
                ? const Color(0xFF10B981)
                : (staged
                    ? const Color(0xFF38BDF8)
                    : (highlightGlow
                        ? const Color(0xFFFACC15)
                        : const Color(0xFFD6CFC0))),
            width: selected || staged || highlightGlow ? 2.4 : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? const Color(0x9910B981)
                  : (highlightGlow
                      ? const Color(0x88FACC15)
                      : const Color(0x55000000)),
              blurRadius: selected || highlightGlow ? 9 : 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Top-left crisp index
            Align(
              alignment: Alignment.topLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    c.rankLabel,
                    style: TextStyle(
                      fontSize: (width * 0.28).clamp(10.0, 15.0),
                      fontWeight: FontWeight.w900,
                      color: fg,
                      height: 0.95,
                    ),
                  ),
                  Text(
                    c.suitSymbol,
                    style: TextStyle(
                      fontSize: (width * 0.23).clamp(9.0, 13.0),
                      color: fg,
                      height: 0.95,
                    ),
                  ),
                ],
              ),
            ),
            // Center large suit pip
            Align(
              alignment: const Alignment(0.15, 0.25),
              child: Text(
                c.suitSymbol,
                style: TextStyle(
                  fontSize: (width * 0.44).clamp(14.0, 24.0),
                  color: fg.withValues(alpha: 0.90),
                  height: 1.0,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final lifted = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      transform: Matrix4.translationValues(0, selected ? -11.0 : (staged ? -6.0 : 0.0), 0),
      child: tile,
    );

    if (onTap == null) return lifted;
    return GestureDetector(onTap: onTap, child: lifted);
  }
}
