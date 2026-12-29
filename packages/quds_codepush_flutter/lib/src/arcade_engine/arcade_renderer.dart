import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'arcade_physics.dart';
import 'arcade_types.dart';

/// Holds GPU-cached [ui.Picture] layers (backdrop table + static 3D bricks),
/// pre-rendered 3D metallic/glass ball sprites, and cached power-up label
/// layouts so photorealistic 2.5D shading runs smoothly at 60–120 FPS even
/// with 10,000+ bricks and 500+ balls.
class ArcadeBrickLayerCache {
  ui.Picture? _picture;
  String _cachedTheme = '';

  ui.Picture? _backdropPicture;
  String _cachedBackdropTheme = '';

  final Map<String, ui.Image> _ballSprites = <String, ui.Image>{};
  final Map<String, TextPainter> _capsuleLabels = <String, TextPainter>{};

  void invalidate() {
    _picture?.dispose();
    _picture = null;
  }

  void dispose() {
    invalidate();
    _backdropPicture?.dispose();
    _backdropPicture = null;
    for (final img in _ballSprites.values) {
      img.dispose();
    }
    _ballSprites.clear();
    _capsuleLabels.clear();
  }

  TextPainter obtainCapsuleLabel(String tag) {
    final existing = _capsuleLabels[tag];
    if (existing != null) return existing;
    final tp = TextPainter(
      text: TextSpan(
        text: tag,
        style: const TextStyle(
          color: Color(0xFFFFFFFF),
          fontSize: 8.6,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.35,
          shadows: [
            Shadow(color: Color(0xCC000000), offset: Offset(0, 1), blurRadius: 2),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _capsuleLabels[tag] = tp;
    return tp;
  }

  /// Pre-renders a 64x64 3D studio-lit metallic/glass sphere sprite with soft
  /// outer halo, off-center specular window reflection, Fresnel rim light, and
  /// shaded lower hemisphere.
  ui.Image? obtainBallSprite(
    String skin,
    bool isFire,
    ArcadeThemePalette pal,
  ) {
    final key = '${pal.id}|$skin|${isFire ? 1 : 0}';
    final existing = _ballSprites[key];
    if (existing != null) return existing;

    final colors = _resolveBallColors(skin, isFire, pal);
    final core = colors.$1;
    final glow = colors.$2;
    final deep = Color.lerp(glow, const Color(0xFF020617), 0.62)!;

    try {
      const sz = 64.0;
      const cx = sz * 0.5;
      const cy = sz * 0.5;
      const r = 18.0;

      final rec = ui.PictureRecorder();
      final c = Canvas(rec);

      // 1. Soft atmospheric bloom halo
      c.drawCircle(
        const Offset(cx, cy),
        31.0,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(cx, cy),
            31.0,
            [
              glow.withValues(alpha: 0.52),
              glow.withValues(alpha: 0.16),
              glow.withValues(alpha: 0.0),
            ],
            const [0.38, 0.72, 1.0],
          ),
      );

      // 2. 3D shaded metallic/glass sphere body (off-center studio key light)
      c.drawCircle(
        const Offset(cx, cy),
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(cx - r * 0.34, cy - r * 0.36),
            r * 1.48,
            [
              Colors.white,
              Color.lerp(core, Colors.white, 0.38)!,
              glow,
              deep,
            ],
            const [0.0, 0.24, 0.64, 1.0],
          ),
      );

      // 3. Subtle warm/cool bounce-light Fresnel rim on lower-right curve
      c.drawCircle(
        const Offset(cx, cy),
        r - 0.8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..shader = ui.Gradient.linear(
            const Offset(cx - r, cy - r),
            const Offset(cx + r, cy + r),
            [
              Colors.white.withValues(alpha: 0.78),
              Colors.white.withValues(alpha: 0.08),
              glow.withValues(alpha: 0.65),
            ],
            const [0.0, 0.52, 1.0],
          ),
      );

      // 4. Crisp upper-left studio specular window reflection
      c.save();
      c.translate(cx - r * 0.34, cy - r * 0.38);
      c.rotate(-0.55);
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 0.62, height: r * 0.34),
        Paint()..color = const Color(0xD8FFFFFF),
      );
      c.restore();

      // 5. Secondary micro-glint
      c.drawCircle(
        const Offset(cx + r * 0.26, cy + r * 0.34),
        r * 0.12,
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );

      final pic = rec.endRecording();
      final img = pic.toImageSync(64, 64);
      pic.dispose();
      _ballSprites[key] = img;
      return img;
    } catch (_) {
      return null;
    }
  }

  /// Caches the studio-lit physical playfield table, micro-slate grid, recessed
  /// ambient occlusion border shadows, and 3D machined metallic side rails.
  ui.Picture obtainBackdrop(ArcadeThemePalette pal) {
    if (_backdropPicture != null && _cachedBackdropTheme == pal.id) {
      return _backdropPicture!;
    }
    _backdropPicture?.dispose();
    _cachedBackdropTheme = pal.id;

    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    const w = ArcadePhysicsEngine.worldW;
    const h = ArcadePhysicsEngine.worldH;
    final isLight = pal.id == 'light';

    // 1. Base recessed table surface with vertical depth gradient
    final innerRect = const Rect.fromLTWH(4, 4, w - 8, h - 8);
    final innerRRect = RRect.fromRectAndRadius(innerRect, const Radius.circular(13));
    canvas.save();
    canvas.clipRRect(innerRRect);

    canvas.drawRect(
      innerRect,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(0, h),
          [pal.bgTop, pal.bgBottom],
        ),
    );

    // 2. Overhead studio radial spotlight illuminating center-top playfield
    canvas.drawRect(
      innerRect,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(w * 0.5, h * 0.22),
          w * 0.92,
          [
            (isLight ? Colors.white : pal.paddleGlow)
                .withValues(alpha: isLight ? 0.45 : 0.11),
            Colors.transparent,
          ],
          const [0.0, 1.0],
        ),
    );

    // 3. Tactile micro-tiled slate/carbon playfield grid + subtle intersection dots
    final gridPaint = Paint()
      ..color = pal.gridLine.withValues(alpha: isLight ? 0.55 : 0.42)
      ..strokeWidth = 0.65;
    for (var x = 28.0; x < w - 8; x += 28.0) {
      canvas.drawLine(Offset(x, 6), Offset(x, h - 6), gridPaint);
    }
    for (var y = 28.0; y < h - 8; y += 28.0) {
      canvas.drawLine(Offset(6, y), Offset(w - 6, y), gridPaint);
    }

    final dotPaint = Paint()
      ..color = (isLight ? const Color(0xFF94A3B8) : pal.wallBorder)
          .withValues(alpha: 0.22);
    for (var x = 28.0; x < w - 8; x += 56.0) {
      for (var y = 28.0; y < h - 8; y += 56.0) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }

    // 4. Subtle dark brushed diagonal sheen bands across playfield surface
    final sheenPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(w, h * 0.75),
        [
          Colors.white.withValues(alpha: isLight ? 0.16 : 0.03),
          Colors.transparent,
          Colors.white.withValues(alpha: isLight ? 0.10 : 0.022),
          Colors.transparent,
        ],
        const [0.0, 0.34, 0.56, 1.0],
      );
    canvas.drawRect(innerRect, sheenPaint);

    // 5. Recessed inner ambient occlusion shadow along top, left, right & bottom
    canvas.drawRect(
      const Rect.fromLTWH(4, 4, w - 8, 22),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 4),
          const Offset(0, 26),
          [
            Colors.black.withValues(alpha: isLight ? 0.18 : 0.52),
            Colors.transparent,
          ],
        ),
    );
    canvas.drawRect(
      const Rect.fromLTWH(4, 4, 16, h - 8),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(4, 0),
          const Offset(20, 0),
          [
            Colors.black.withValues(alpha: isLight ? 0.15 : 0.44),
            Colors.transparent,
          ],
        ),
    );
    canvas.drawRect(
      const Rect.fromLTWH(w - 20, 4, 16, h - 8),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(w - 4, 0),
          const Offset(w - 20, 0),
          [
            Colors.black.withValues(alpha: isLight ? 0.15 : 0.44),
            Colors.transparent,
          ],
        ),
    );
    canvas.drawRect(
      const Rect.fromLTWH(4, h - 38, w - 8, 34),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, h - 4),
          const Offset(0, h - 38),
          [
            Colors.black.withValues(alpha: isLight ? 0.14 : 0.46),
            Colors.transparent,
          ],
        ),
    );

    // Subtle paddle lane guide strip near bottom
    canvas.drawLine(
      const Offset(18, ArcadePhysicsEngine.paddleY + 11),
      const Offset(w - 18, ArcadePhysicsEngine.paddleY + 11),
      Paint()
        ..color = pal.wallBorder.withValues(alpha: 0.18)
        ..strokeWidth = 1.0,
    );

    canvas.restore();

    // 6. 3D Machined Metallic Outer Cabinet Frame & Bevel Rails
    final frameRect = const Rect.fromLTWH(2.5, 2.5, w - 5, h - 5);
    final frameRRect = RRect.fromRectAndRadius(frameRect, const Radius.circular(14));
    final railLight = isLight ? const Color(0xFFE2E8F0) : const Color(0xFF475569);
    final railDark = isLight ? const Color(0xFF94A3B8) : const Color(0xFF0F172A);

    // Outer dark casing shadow stroke
    canvas.drawRRect(
      frameRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(w, h),
          [railLight, pal.wallBorder, railDark],
          const [0.0, 0.48, 1.0],
        ),
    );
    // Crisp inner chrome catch-light rim
    canvas.drawRRect(
      RRect.fromRectAndRadius(frameRect.deflate(1.8), const Radius.circular(12.2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: isLight ? 0.55 : 0.28),
    );

    // 4 machined corner hex-bolt accents
    final boltFill = Paint()..color = isLight ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final boltHi = Paint()..color = Colors.white.withValues(alpha: 0.45);
    for (final pt in const [
      Offset(11, 11),
      Offset(w - 11, 11),
      Offset(11, h - 11),
      Offset(w - 11, h - 11),
    ]) {
      canvas.drawCircle(pt, 2.4, boltFill);
      canvas.drawCircle(Offset(pt.dx - 0.6, pt.dy - 0.6), 0.9, boltHi);
    }

    _backdropPicture = rec.endRecording();
    return _backdropPicture!;
  }

  /// Bakes all static bricks into a single cached 2.5D [ui.Picture] with cast
  /// drop shadows, directional lighting bevels, brushed steel rivets, dynamic
  /// fracture cracks on damaged reinforced bricks, and crystal facets.
  ui.Picture obtain(ArcadePhysicsEngine engine, ArcadeThemePalette pal) {
    if (_picture != null &&
        !engine.bricksDirty &&
        _cachedTheme == pal.id) {
      return _picture!;
    }
    _picture?.dispose();
    _cachedTheme = pal.id;
    engine.bricksDirty = false;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final cols = engine.cols;
    final rows = engine.rows;
    final cw = engine.cellW;
    final ch = engine.cellH;
    final totalCells = cols * rows;
    final dense = totalCells > 3500;
    final gap = cw > 8.5 ? 1.5 : (cw > 5.0 ? 0.9 : 0.4);
    final roundCorners = !dense && cw >= 7.0 && ch >= 5.5;
    final cornerR = math.min(3.4, math.min(cw, ch) * 0.24);
    final isLight = pal.id == 'light';

    // PASS 1: 2.5D Cast Drop Shadows (lifts the whole formation off the board!)
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: isLight ? 0.22 : (dense ? 0.36 : 0.46));
    final shDx = dense ? 0.9 : 2.3;
    final shDy = dense ? 1.2 : 3.3;

    for (var r = 0; r < rows; r++) {
      final rowOff = r * cols;
      final y0 = ArcadePhysicsEngine.gridTop + r * ch + gap * 0.5;
      final bh = math.max(1.0, ch - gap);
      for (var c = 0; c < cols; c++) {
        if (engine.brickTypes[rowOff + c] == BrickType.empty) continue;
        final x0 = ArcadePhysicsEngine.gridLeft + c * cw + gap * 0.5;
        final bw = math.max(1.0, cw - gap);
        final shRect = Rect.fromLTWH(x0 + shDx, y0 + shDy, bw, bh);
        if (roundCorners) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(shRect, Radius.circular(cornerR)),
            shadowPaint,
          );
        } else {
          canvas.drawRect(shRect, shadowPaint);
        }
      }
    }

    // PASS 2: Shaded 3D Material Bricks
    final paint = Paint()..style = PaintingStyle.fill;
    final hiPaint = Paint()..style = PaintingStyle.fill;
    final shadePaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cw > 8.0 ? 1.0 : 0.6;
    final crackDark = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.85, math.min(1.4, cw * 0.08))
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xCC090D16);
    final crackLight = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x66FFFFFF);

    for (var r = 0; r < rows; r++) {
      final rowOff = r * cols;
      final y0 = ArcadePhysicsEngine.gridTop + r * ch + gap * 0.5;
      final bh = math.max(1.0, ch - gap);
      for (var c = 0; c < cols; c++) {
        final idx = rowOff + c;
        final t = engine.brickTypes[idx];
        if (t == BrickType.empty) continue;

        final x0 = ArcadePhysicsEngine.gridLeft + c * cw + gap * 0.5;
        final bw = math.max(1.0, cw - gap);
        final rect = Rect.fromLTWH(x0, y0, bw, bh);

        Color baseCol;
        switch (t) {
          case BrickType.steel:
            baseCol = pal.steelColor;
            break;
          case BrickType.explosive:
            baseCol = pal.explosiveColor;
            break;
          case BrickType.regenerating:
            baseCol = pal.regenColor;
            break;
          case BrickType.reward:
            baseCol = pal.rewardColor;
            break;
          case BrickType.multiplier:
            baseCol = pal.multiplierColor;
            break;
          case BrickType.teleporter:
            baseCol = pal.teleporterColor;
            break;
          case BrickType.chain:
            baseCol = pal.chainColor;
            break;
          default:
            baseCol = pal.brickPalette[engine.brickColor[idx] & 7];
        }

        // Reinforced brick shifts subtly lighter/damaged as HP drops
        if (t == BrickType.reinforced && engine.brickMaxHp[idx] > 1) {
          final frac = engine.brickHp[idx] / engine.brickMaxHp[idx];
          baseCol = Color.lerp(baseCol, const Color(0xFFE2E8F0), (1.0 - frac) * 0.22)!;
        }

        if (!dense) {
          // 3D directional studio gradient (lit top-left -> rich mid -> shaded bottom-right)
          final litCol = t == BrickType.steel
              ? const Color(0xFFCBD5E1)
              : Color.lerp(baseCol, Colors.white, 0.30)!;
          final darkCol = t == BrickType.steel
              ? const Color(0xFF334155)
              : Color.lerp(baseCol, const Color(0xFF040711), 0.38)!;
          paint.shader = ui.Gradient.linear(
            rect.topLeft,
            rect.bottomRight,
            [litCol, baseCol, darkCol],
            const [0.0, 0.42, 1.0],
          );
        } else {
          paint.shader = null;
          paint.color = baseCol;
        }

        final rr = roundCorners
            ? RRect.fromRectAndRadius(rect, Radius.circular(cornerR))
            : null;
        if (rr != null) {
          canvas.drawRRect(rr, paint);
        } else {
          canvas.drawRect(rect, paint);
        }

        // 3D Chamfered Top/Left Specular Bevel & Bottom/Right Dark Rim
        if (!dense) {
          final bevH = math.min(2.4, bh * 0.26);
          final bevW = math.min(2.0, bw * 0.14);
          hiPaint.color = const Color(0x52FFFFFF);
          canvas.drawRect(Rect.fromLTWH(x0 + 1.0, y0 + 0.5, math.max(0.5, bw - 2.0), bevH), hiPaint);
          hiPaint.color = const Color(0x28FFFFFF);
          canvas.drawRect(Rect.fromLTWH(x0 + 0.5, y0 + bevH, bevW, math.max(0.5, bh - bevH - 1.0)), hiPaint);

          shadePaint.color = const Color(0x48000000);
          canvas.drawRect(
            Rect.fromLTWH(x0 + 0.8, y0 + bh - math.min(2.0, bh * 0.22), math.max(0.5, bw - 1.2), math.min(2.0, bh * 0.22)),
            shadePaint,
          );
        } else {
          // Ultra-fast 1px depth highlight on 10K micro-bricks
          hiPaint.color = const Color(0x36FFFFFF);
          canvas.drawRect(Rect.fromLTWH(x0, y0, bw, math.min(1.0, bh * 0.3)), hiPaint);
        }

        // Material-Specific Physical Details
        if (t == BrickType.steel) {
          strokePaint.color = const Color(0xAA94A3B8);
          canvas.drawRect(rect.deflate(0.6), strokePaint);
          if (!dense && bw >= 9.0 && bh >= 7.0) {
            // Diagonal brushed steel highlight + 4 polished corner rivets
            hiPaint.color = const Color(0x2AFFFFFF);
            canvas.drawLine(
              Offset(x0 + 2, y0 + bh - 2),
              Offset(x0 + bw - 2, y0 + 2),
              Paint()
                ..color = const Color(0x34FFFFFF)
                ..strokeWidth = 1.6,
            );
            final riv = Paint()..color = const Color(0xFF1E293B);
            final rivHi = Paint()..color = const Color(0xBBE2E8F0);
            const inset = 2.6;
            for (final pt in [
              Offset(x0 + inset, y0 + inset),
              Offset(x0 + bw - inset, y0 + inset),
              Offset(x0 + inset, y0 + bh - inset),
              Offset(x0 + bw - inset, y0 + bh - inset),
            ]) {
              canvas.drawCircle(pt, 1.15, riv);
              canvas.drawCircle(Offset(pt.dx - 0.3, pt.dy - 0.3), 0.45, rivHi);
            }
          }
        } else if (t == BrickType.reinforced) {
          if (engine.brickHp[idx] > 1) {
            strokePaint.color = const Color(0xB8F8FAFC);
            if (rr != null) {
              canvas.drawRRect(rr.deflate(0.8), strokePaint);
            } else {
              canvas.drawRect(rect.deflate(0.6), strokePaint);
            }
          }
          // Progressive realistic fracture cracks when damaged (hp < maxHp)
          final maxHp = engine.brickMaxHp[idx];
          final hp = engine.brickHp[idx];
          if (!dense && maxHp > 1 && hp < maxHp && bw >= 7.0) {
            final dmgLvl = maxHp - hp;
            final cx = rect.center.dx;
            final cy = rect.center.dy;
            final p1 = Path()
              ..moveTo(x0 + bw * 0.22, y0 + bh * 0.14)
              ..lineTo(cx - bw * 0.06, cy - bh * 0.05)
              ..lineTo(cx + bw * 0.08, cy + bh * 0.12)
              ..lineTo(x0 + bw * 0.78, y0 + bh * 0.86);
            if (dmgLvl >= 2) {
              p1
                ..moveTo(x0 + bw * 0.76, y0 + bh * 0.18)
                ..lineTo(cx + bw * 0.05, cy - bh * 0.04)
                ..lineTo(x0 + bw * 0.26, y0 + bh * 0.82);
            }
            canvas.drawPath(p1.shift(const Offset(0.6, 0.6)), crackLight);
            canvas.drawPath(p1, crackDark);
          }
        } else if (t == BrickType.explosive) {
          // Dark armored casing with glowing magma core
          if (!dense && bw >= 8.0) {
            strokePaint.color = const Color(0xCC450A0A);
            canvas.drawRect(rect.deflate(0.6), strokePaint);
          }
          final cr = math.max(1.4, math.min(bw, bh) * 0.28);
          hiPaint.color = const Color(0xFFFFF59D);
          canvas.drawCircle(rect.center, cr, hiPaint);
          if (!dense) {
            hiPaint.color = const Color(0xFFFFFFFF);
            canvas.drawCircle(
              Offset(rect.center.dx - cr * 0.25, rect.center.dy - cr * 0.25),
              cr * 0.42,
              hiPaint,
            );
          }
        } else if (t == BrickType.multiplier) {
          // Twin glowing chrome orbs inside sapphire block
          final cr = math.max(1.0, math.min(bw, bh) * 0.18);
          hiPaint.color = const Color(0xFFFFFFFF);
          if (!dense && bw >= 10.0) {
            canvas.drawCircle(Offset(rect.center.dx - cr * 1.15, rect.center.dy), cr, hiPaint);
            canvas.drawCircle(Offset(rect.center.dx + cr * 1.15, rect.center.dy), cr, hiPaint);
          } else {
            canvas.drawCircle(rect.center, cr * 1.15, hiPaint);
          }
        } else if (t == BrickType.reward) {
          // Faceted diamond prism highlight
          final d = math.max(1.4, math.min(bw, bh) * 0.30);
          final gem = Path()
            ..moveTo(rect.center.dx, rect.center.dy - d)
            ..lineTo(rect.center.dx + d * 0.85, rect.center.dy)
            ..lineTo(rect.center.dx, rect.center.dy + d)
            ..lineTo(rect.center.dx - d * 0.85, rect.center.dy)
            ..close();
          hiPaint.color = const Color(0xF0FFFFFF);
          canvas.drawPath(gem, hiPaint);
        } else if (t == BrickType.teleporter) {
          // Obsidian socket + luminous portal ring
          hiPaint.color = const Color(0xCC0B051A);
          canvas.drawCircle(rect.center, math.max(1.4, math.min(bw, bh) * 0.32), hiPaint);
          strokePaint.color = const Color(0xFFF5D0FE);
          canvas.drawCircle(rect.center, math.max(1.6, math.min(bw, bh) * 0.35), strokePaint);
        } else if (t == BrickType.regenerating) {
          strokePaint.color = const Color(0xCCA7F3D0);
          canvas.drawRect(rect.deflate(1.0), strokePaint);
        } else if (t == BrickType.chain) {
          // Charged lightning bar
          final barW = bw * 0.56;
          final barH = math.max(1.1, bh * 0.20);
          hiPaint.color = const Color(0xE60F172A);
          canvas.drawRect(
            Rect.fromCenter(center: rect.center, width: barW, height: barH),
            hiPaint,
          );
          if (!dense) {
            hiPaint.color = const Color(0xFFFFFBEB);
            canvas.drawCircle(rect.center, math.max(1.0, barH * 0.75), hiPaint);
          }
        }
      }
    }

    _picture = recorder.endRecording();
    return _picture!;
  }

  static (Color, Color) _resolveBallColors(
    String skin,
    bool isFire,
    ArcadeThemePalette pal,
  ) {
    if (isFire) {
      return (const Color(0xFFFFF59D), const Color(0xFFEF4444));
    }
    switch (skin) {
      case 'solar':
        return (const Color(0xFFFEF08A), const Color(0xFFF97316));
      case 'emerald':
        return (const Color(0xFFD1FAE5), const Color(0xFF10B981));
      case 'cyber':
        return (const Color(0xFFF5D0FE), const Color(0xFFD946EF));
      case 'nova':
        return (const Color(0xFFFFFFFF), const Color(0xFF6366F1));
      default:
        return (pal.ballCore, pal.ballGlow);
    }
  }
}

/// High-performance batched 2.5D CustomPainter rendering a studio-lit,
/// physically shaded Brick Breaker arena into a responsive portrait viewport.
class ArcadeArenaPainter extends CustomPainter {
  ArcadeArenaPainter({
    required this.engine,
    required this.brickCache,
    required this.showPerfOverlay,
    required this.fps,
    required this.frameMs,
    required super.repaint,
  });

  final ArcadePhysicsEngine engine;
  final ArcadeBrickLayerCache brickCache;
  final bool showPerfOverlay;
  final double fps;
  final double frameMs;

  @override
  void paint(Canvas canvas, Size size) {
    final pal = ArcadeThemePalette.resolve(engine.themeId);

    // 1. Outer ambient cabinet surround
    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        [
          Color.lerp(pal.bgTop, Colors.black, pal.id == 'light' ? 0.06 : 0.32)!,
          Color.lerp(pal.bgBottom, Colors.black, pal.id == 'light' ? 0.08 : 0.40)!,
        ],
      );
    canvas.drawRect(Offset.zero & size, bgPaint);

    // Fit canonical portrait world (420x720) inside available viewport cleanly
    final scale = math.min(
      size.width / ArcadePhysicsEngine.worldW,
      size.height / ArcadePhysicsEngine.worldH,
    );
    final viewW = ArcadePhysicsEngine.worldW * scale;
    final viewH = ArcadePhysicsEngine.worldH * scale;
    final offX = (size.width - viewW) * 0.5;
    final offY = (size.height - viewH) * 0.5;

    canvas.save();
    canvas.translate(
      offX + engine.shakeOffsetX * scale,
      offY + engine.shakeOffsetY * scale,
    );
    canvas.scale(scale, scale);

    // 2. Cached Studio-Lit Arcade Table Backdrop + 3D Machined Frame Rails
    canvas.drawPicture(brickCache.obtainBackdrop(pal));

    // 3. Dynamic Wall Rail Impact Light-Ripples
    _drawWallFlashes(canvas, pal);

    // 4. Cached 2.5D Static Bricks Layer (single GPU drawPicture call for 10K+ bricks!)
    canvas.drawPicture(brickCache.obtain(engine, pal));

    // 5. Live Brick Hit Specular Flashes (steel & reinforced impact glint)
    _drawBrickHitFlashes(canvas);

    // 6. Live Animated Teleporter Vortex Rings
    if (engine.portalMap.isNotEmpty) {
      _drawTeleporterAuras(canvas);
    }

    // 7. 3D Moving Bricks (cast shadows + brushed armor + freeze crystal tint)
    _drawMovingBricks(canvas, pal);

    // 8. Black Hole Gravitational Vortex (when active)
    if (engine.isPowerActive(PowerUpId.blackHole)) {
      _drawBlackHole(canvas);
    }

    // 9. Safety Floor Energy Shield (when active)
    if (engine.isPowerActive(PowerUpId.safetyFloor)) {
      _drawSafetyFloor(canvas);
    }

    // 10. Layered Shockwave Rings
    _drawShockwaves(canvas);

    // 11. Glowing Plasma Laser Bolts
    _drawLasers(canvas);

    // 12. 3D Glossy Falling Power-Up Capsules with Crisp Labels
    _drawPowerUpCapsules(canvas);

    // 13. Tumbling Shards, Velocity Sparks & Explosion Smoke Puffs
    _drawParticles(canvas);

    // 14. Machined Metallic Paddle with Spring Recoil & Impact Flash
    _drawPaddle(canvas, pal);

    // 15. Photorealistic 3D Chrome/Glass Balls, Cast Shadows & Tapered Trails
    _drawBalls(canvas, pal);

    // 16. Subtle Arcade Glass Table Top Specular Reflection
    if (pal.id != 'light') {
      final glassSheen = Path()
        ..moveTo(6, 6)
        ..lineTo(ArcadePhysicsEngine.worldW * 0.56, 6)
        ..lineTo(6, ArcadePhysicsEngine.worldH * 0.28)
        ..close();
      canvas.drawPath(
        glassSheen,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(6, 6),
            const Offset(180, 180),
            [const Color(0x0DFFFFFF), const Color(0x00FFFFFF)],
          ),
      );
    }

    canvas.restore();

    // 17. Optional Live Performance & Benchmark Overlay HUD
    if (showPerfOverlay) {
      _drawPerfOverlay(canvas, size, pal);
    }
  }

  void _drawWallFlashes(Canvas canvas, ArcadeThemePalette pal) {
    for (var i = 0; i < ArcadePhysicsEngine.maxWallFlashes; i++) {
      final l = engine.wallFlashLife[i];
      if (l <= 0) continue;
      final frac = (l / 0.28).clamp(0.0, 1.0);
      final fx = engine.wallFlashX[i];
      final fy = engine.wallFlashY[i];
      final side = engine.wallFlashSide[i];
      final rad = 18.0 + (1.0 - frac) * 24.0;
      final col = pal.paddleGlow;

      canvas.drawCircle(
        Offset(fx, fy),
        rad,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(fx, fy),
            rad,
            [
              Colors.white.withValues(alpha: frac * 0.65),
              col.withValues(alpha: frac * 0.35),
              Colors.transparent,
            ],
            const [0.0, 0.38, 1.0],
          ),
      );

      final railPaint = Paint()
        ..color = Colors.white.withValues(alpha: frac * 0.85)
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      if (side == 2) {
        canvas.drawLine(Offset(fx - rad * 0.7, 3.2), Offset(fx + rad * 0.7, 3.2), railPaint);
      } else {
        final rx = side == 0 ? 3.2 : ArcadePhysicsEngine.worldW - 3.2;
        canvas.drawLine(Offset(rx, fy - rad * 0.7), Offset(rx, fy + rad * 0.7), railPaint);
      }
    }
  }

  void _drawBrickHitFlashes(Canvas canvas) {
    final p = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < ArcadePhysicsEngine.maxBrickFlashes; i++) {
      final l = engine.hitFlashLife[i];
      if (l <= 0) continue;
      final frac = (l / 0.16).clamp(0.0, 1.0);
      p.color = Colors.white.withValues(alpha: frac * 0.72);
      canvas.drawRect(
        Rect.fromLTWH(
          engine.hitFlashX[i],
          engine.hitFlashY[i],
          engine.hitFlashW[i],
          engine.hitFlashH[i],
        ),
        p,
      );
    }
  }

  void _drawTeleporterAuras(Canvas canvas) {
    final spin = engine.elapsedSec * 4.5;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0xCCD8B4FE);
    final r = math.max(3.5, math.min(engine.cellW, engine.cellH) * 0.42);
    for (final idx in engine.portalMap.keys) {
      if (idx < 0 || idx >= engine.brickTypes.length) continue;
      if (engine.brickTypes[idx] != BrickType.teleporter) continue;
      final cx = ArcadePhysicsEngine.gridLeft + ((idx % engine.cols) + 0.5) * engine.cellW;
      final cy = ArcadePhysicsEngine.gridTop + ((idx ~/ engine.cols) + 0.5) * engine.cellH;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: r),
        spin,
        math.pi * 1.15,
        false,
        p,
      );
    }
  }

  void _drawMovingBricks(Canvas canvas, ArcadeThemePalette pal) {
    if (engine.movingBricks.isEmpty) return;
    final frozen = engine.isPowerActive(PowerUpId.freeze);
    final shadowP = Paint()..color = const Color(0x66000000);
    final borderP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xCCFFFFFF);

    for (final m in engine.movingBricks) {
      if (!m.alive) continue;
      final r = Rect.fromLTWH(
        m.x * ArcadePhysicsEngine.worldW,
        m.y * ArcadePhysicsEngine.worldH,
        m.w * ArcadePhysicsEngine.worldW,
        m.h * ArcadePhysicsEngine.worldH,
      );
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(5));
      // Cast drop shadow
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.shift(const Offset(2.5, 4.0)), const Radius.circular(5)),
        shadowP,
      );

      final baseCol = m.flashTimer > 0
          ? Colors.white
          : (frozen ? const Color(0xFF7DD3FC) : pal.movingColor);
      final topCol = Color.lerp(baseCol, Colors.white, 0.36)!;
      final botCol = Color.lerp(baseCol, const Color(0xFF060B18), 0.42)!;
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [topCol, baseCol, botCol], const [0.0, 0.48, 1.0]),
      );
      // Specular strip
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(r.left + 3, r.top + 1.5, math.max(2, r.width - 6), 2.4),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0x88FFFFFF),
      );
      canvas.drawRRect(rr, borderP);
    }
  }

  void _drawBlackHole(Canvas canvas) {
    final bhCenter = Offset(engine.blackHoleX, engine.blackHoleY);
    final pulse = 1.0 + 0.14 * math.sin(engine.elapsedSec * 9.0);
    final swirl = engine.elapsedSec * 5.2;

    canvas.drawCircle(
      bhCenter,
      44.0 * pulse,
      Paint()
        ..shader = ui.Gradient.radial(
          bhCenter,
          44.0 * pulse,
          [
            const Color(0x998B5CF6),
            const Color(0x336366F1),
            Colors.transparent,
          ],
          const [0.22, 0.58, 1.0],
        ),
    );
    for (var k = 0; k < 3; k++) {
      final a = swirl + k * (math.pi * 2 / 3);
      canvas.drawArc(
        Rect.fromCircle(center: bhCenter, radius: 22.0 * pulse),
        a,
        1.4,
        false,
        Paint()
          ..color = const Color(0xCCC4B5FD)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(bhCenter, 10.5, Paint()..color = const Color(0xFF04020C));
    canvas.drawCircle(
      bhCenter,
      11.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xDDE879F9),
    );
  }

  void _drawSafetyFloor(Canvas canvas) {
    final sy = ArcadePhysicsEngine.safetyFloorY;
    final pulse = 0.75 + 0.25 * math.sin(engine.elapsedSec * 7.5);
    canvas.drawLine(
      Offset(10, sy),
      Offset(ArcadePhysicsEngine.worldW - 10, sy),
      Paint()
        ..color = const Color(0xFF22C55E).withValues(alpha: 0.36 * pulse)
        ..strokeWidth = 11.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(10, sy),
      Offset(ArcadePhysicsEngine.worldW - 10, sy),
      Paint()
        ..color = const Color(0xFF4ADE80)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(14, sy - 0.6),
      Offset(ArcadePhysicsEngine.worldW - 14, sy - 0.6),
      Paint()
        ..color = const Color(0xCCFFFFFF)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawShockwaves(Canvas canvas) {
    final ringPaint = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < ArcadePhysicsEngine.maxRings; i++) {
      final l = engine.ringLife[i];
      if (l <= 0) continue;
      final alpha = (l / 0.30).clamp(0.0, 1.0);
      final center = Offset(engine.ringX[i], engine.ringY[i]);
      final rad = engine.ringRadius[i];
      final col = Color(engine.ringColor[i]);

      ringPaint
        ..strokeWidth = 4.6 * alpha
        ..color = col.withValues(alpha: alpha * 0.42);
      canvas.drawCircle(center, rad, ringPaint);

      ringPaint
        ..strokeWidth = 1.6 * alpha
        ..color = Colors.white.withValues(alpha: alpha * 0.85);
      canvas.drawCircle(center, rad, ringPaint);
    }
  }

  void _drawLasers(Canvas canvas) {
    final glowP = Paint()
      ..color = const Color(0x77FF2A85)
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;
    final coreP = Paint()
      ..color = const Color(0xFFFFF1F2)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < ArcadePhysicsEngine.maxLasers; i++) {
      if (engine.laserActive[i] == 0) continue;
      final lx = engine.laserX[i];
      final ly = engine.laserY[i];
      canvas.drawLine(Offset(lx, ly), Offset(lx, ly + 14.0), glowP);
      canvas.drawLine(Offset(lx, ly + 1.0), Offset(lx, ly + 13.0), coreP);
    }
  }

  void _drawPowerUpCapsules(Canvas canvas) {
    final shadowP = Paint()..color = const Color(0x55000000);
    final capPaint = Paint()..color = const Color(0xFFCBD5E1);
    final strokeP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = const Color(0xBBFFFFFF);

    for (var i = 0; i < ArcadePhysicsEngine.maxDrops; i++) {
      if (engine.dropActive[i] == 0) continue;
      final pId = PowerUpId.all[engine.dropPowerIdx[i] % PowerUpId.all.length];
      final spec = PowerUpSpec.catalog[pId]!;
      final cx = engine.dropX[i];
      final cy = engine.dropY[i];
      final rect = Rect.fromCenter(center: Offset(cx, cy), width: 38, height: 17);
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(8.5));

      // Drop shadow
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.shift(const Offset(2.0, 3.5)), const Radius.circular(8.5)),
        shadowP,
      );

      // Cylindrical 3D capsule body
      final topC = Color.lerp(spec.color, Colors.white, 0.35)!;
      final botC = Color.lerp(spec.color, Colors.black, 0.40)!;
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            [topC, spec.color, botC],
            const [0.0, 0.45, 1.0],
          ),
      );

      // Metallic chrome end-caps
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawRect(Rect.fromLTWH(rect.left, rect.top, 4.5, rect.height), capPaint);
      canvas.drawRect(Rect.fromLTWH(rect.right - 4.5, rect.top, 4.5, rect.height), capPaint);
      // Top glossy glass specular strip
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rect.left + 5, rect.top + 1.8, rect.width - 10, 3.4),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0x80FFFFFF),
      );
      canvas.restore();

      canvas.drawRRect(rr, strokeP);

      // Crisp cached label
      final tp = brickCache.obtainCapsuleLabel(spec.shortTag);
      tp.paint(canvas, Offset(cx - tp.width * 0.5, cy - tp.height * 0.5 + 0.4));
    }
  }

  void _drawParticles(Canvas canvas) {
    final fillP = Paint()..style = PaintingStyle.fill;
    final hiP = Paint()..style = PaintingStyle.fill;
    final sparkP = Paint()..strokeCap = StrokeCap.round;

    for (var i = 0; i < ArcadePhysicsEngine.maxParticles; i++) {
      final l = engine.partLife[i];
      if (l <= 0) continue;
      final frac = (l / engine.partMaxLife[i]).clamp(0.0, 1.0);
      final k = engine.partKind[i];
      final px = engine.partX[i];
      final py = engine.partY[i];
      final col = Color(engine.partColor[i]);

      if (k == 1) {
        // Velocity-aligned glowing spark streak
        final vx = engine.partVx[i];
        final vy = engine.partVy[i];
        final len = 0.022;
        sparkP
          ..color = col.withValues(alpha: frac * 0.95)
          ..strokeWidth = math.max(1.0, engine.partSize[i] * frac);
        canvas.drawLine(
          Offset(px, py),
          Offset(px - vx * len, py - vy * len),
          sparkP,
        );
      } else if (k == 2) {
        // Soft expanding explosion smoke puff
        final rad = engine.partSize[i] * (1.35 - frac * 0.55);
        fillP.color = col.withValues(alpha: frac * 0.24);
        canvas.drawCircle(Offset(px, py), rad, fillP);
      } else {
        // Tumbling 3D brick shard with top specular edge
        final sz = engine.partSize[i] * (0.45 + frac * 0.55);
        final ang = engine.partAngle[i];
        final cosA = math.cos(ang);
        final sinA = math.sin(ang);
        final hw = sz * 0.72;
        final hh = sz * 0.44;
        final path = Path()
          ..moveTo(px + (-hw * cosA - -hh * sinA), py + (-hw * sinA + -hh * cosA))
          ..lineTo(px + (hw * cosA - -hh * sinA), py + (hw * sinA + -hh * cosA))
          ..lineTo(px + (hw * cosA - hh * sinA), py + (hw * sinA + hh * cosA))
          ..lineTo(px + (-hw * cosA - hh * sinA), py + (-hw * sinA + hh * cosA))
          ..close();
        fillP.color = col.withValues(alpha: frac);
        canvas.drawPath(path, fillP);
        if (frac > 0.35) {
          hiP.color = Colors.white.withValues(alpha: frac * 0.45);
          canvas.drawCircle(Offset(px, py), sz * 0.18, hiP);
        }
      }
    }
  }

  void _drawPaddle(Canvas canvas, ArcadeThemePalette pal) {
    Color fill = pal.paddleFill;
    Color glow = pal.paddleGlow;
    Color metalTop = const Color(0xFFE2E8F0);
    Color metalBot = const Color(0xFF334155);
    switch (engine.paddleSkin) {
      case 'gold':
        fill = const Color(0xFFF5C451);
        glow = const Color(0xFFD97706);
        metalTop = const Color(0xFFFEF08A);
        metalBot = const Color(0xFF78350F);
        break;
      case 'quantum':
        fill = const Color(0xFFA855F7);
        glow = const Color(0xFF38BDF8);
        metalTop = const Color(0xFFE9D5FF);
        metalBot = const Color(0xFF3B0764);
        break;
      case 'retro':
        fill = const Color(0xFFFF6B35);
        glow = const Color(0xFFFFE066);
        metalTop = const Color(0xFFFED7AA);
        metalBot = const Color(0xFF7C2D12);
        break;
      case 'obsidian':
        fill = const Color(0xFF10B981);
        glow = const Color(0xFF34D399);
        metalTop = const Color(0xFF64748B);
        metalBot = const Color(0xFF0F172A);
        break;
    }

    final py = ArcadePhysicsEngine.paddleY + engine.paddleRecoilY;
    final rect = Rect.fromCenter(
      center: Offset(engine.paddleX, py),
      width: engine.paddleW,
      height: ArcadePhysicsEngine.paddleH,
    );
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(7.5));

    // 1. Soft 2.5D cast shadow beneath paddle
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(const Offset(2.0, 6.2)).inflate(1.2),
        const Radius.circular(9),
      ),
      Paint()..color = const Color(0x66000000),
    );

    // 2. Ambient under-glow on playfield floor
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(4.5), const Radius.circular(11)),
      Paint()..color = glow.withValues(alpha: 0.24),
    );

    // 3. Subtle directional thruster flare when dragging rapidly
    if (engine.paddleVelocityX.abs() > 80.0) {
      final mag = (engine.paddleVelocityX.abs() / 650.0).clamp(0.0, 1.0);
      final isRight = engine.paddleVelocityX > 0;
      final fx = isRight ? rect.left - 3.0 : rect.right + 3.0;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(fx, py), width: 12.0 * mag + 4.0, height: 8.5),
        Paint()..color = glow.withValues(alpha: 0.50 * mag),
      );
    }

    // 4. Machined metallic bumper chassis (vertical 3D cylindrical shading)
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          [metalTop, const Color(0xFF64748B), metalBot],
          const [0.0, 0.48, 1.0],
        ),
    );

    // 5. Recessed glowing core energy strip between chrome end-caps
    final capW = math.min(16.0, rect.width * 0.18);
    final coreRect = Rect.fromLTWH(
      rect.left + capW,
      rect.top + 2.2,
      math.max(6.0, rect.width - capW * 2),
      rect.height - 4.4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(coreRect, const Radius.circular(4.5)),
      Paint()
        ..shader = ui.Gradient.linear(
          coreRect.centerLeft,
          coreRect.centerRight,
          [glow, fill, Colors.white, fill, glow],
          const [0.0, 0.28, 0.5, 0.72, 1.0],
        ),
    );

    // 6. Machined end-cap seam grooves
    final seamP = Paint()
      ..color = const Color(0x88090D16)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(rect.left + capW, rect.top + 1.0),
      Offset(rect.left + capW, rect.bottom - 1.0),
      seamP,
    );
    canvas.drawLine(
      Offset(rect.right - capW, rect.top + 1.0),
      Offset(rect.right - capW, rect.bottom - 1.0),
      seamP,
    );

    // 7. Crisp upper-lip chrome specular reflection + subtle outer rim
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left + 6, rect.top + 1.6, rect.width - 12, 2.6),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xAAFFFFFF),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: 0.35),
    );

    // 8. Localized impact light flash right where the ball struck the paddle!
    if (engine.paddleImpactFlash > 0.02) {
      final f = engine.paddleImpactFlash;
      final ix = engine.paddleImpactX.clamp(rect.left + 4, rect.right - 4);
      final rad = 16.0 + (1.0 - f) * 14.0;
      canvas.drawCircle(
        Offset(ix, rect.top + 1.0),
        rad,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(ix, rect.top + 1.0),
            rad,
            [
              Colors.white.withValues(alpha: f * 0.90),
              glow.withValues(alpha: f * 0.45),
              Colors.transparent,
            ],
            const [0.0, 0.45, 1.0],
          ),
      );
    }

    // 9. Mechanical Laser Turrets (when Laser Paddle active)
    if (engine.isPowerActive(PowerUpId.laserPaddle)) {
      final barrel = Paint()..color = const Color(0xFF94A3B8);
      final tip = Paint()..color = const Color(0xFFFF2A85);
      for (final tx in [rect.left + 6.0, rect.right - 11.5]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(tx, rect.top - 6.5, 5.5, 7.5), const Radius.circular(2)),
          barrel,
        );
        canvas.drawCircle(Offset(tx + 2.75, rect.top - 6.0), 2.3, tip);
      }
    }

    // 10. Pulsing Electromagnetic Field Arcs (when Magnetic Paddle active)
    if (engine.isPowerActive(PowerUpId.magneticPaddle)) {
      final p = 0.65 + 0.35 * math.sin(engine.elapsedSec * 9.0);
      canvas.drawArc(
        Rect.fromCenter(center: Offset(engine.paddleX, py), width: engine.paddleW + 14, height: 28),
        math.pi,
        math.pi,
        false,
        Paint()
          ..color = const Color(0xFFA855F7).withValues(alpha: 0.75 * p)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      canvas.drawArc(
        Rect.fromCenter(center: Offset(engine.paddleX, py), width: engine.paddleW + 4, height: 20),
        math.pi,
        math.pi,
        false,
        Paint()
          ..color = const Color(0xFFE9D5FF).withValues(alpha: 0.45 * p)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
  }

  void _drawBalls(Canvas canvas, ArcadeThemePalette pal) {
    final isFire = engine.isPowerActive(PowerUpId.fireball);
    final colors = ArcadeBrickLayerCache._resolveBallColors(engine.ballSkin, isFire, pal);
    final core = colors.$1;
    final glow = colors.$2;
    final sprite = brickCache.obtainBallSprite(engine.ballSkin, isFire, pal);

    final count = engine.activeBallCount;
    final drawShadows = count <= 220;
    final drawSmoothTrails = count <= 140;
    final drawFloorLights = count <= 60;
    final drawSquash = count <= 120;

    final shadowP = Paint()..color = const Color(0x52000000);
    final trailP = Paint()..strokeCap = StrokeCap.round;
    final imgPaint = Paint()..filterQuality = FilterQuality.low;
    final glowFallback = Paint()..color = glow.withValues(alpha: 0.34);
    final coreFallback = Paint()..color = core;

    const srcRect = Rect.fromLTWH(0, 0, 64, 64);

    for (var i = 0; i < ArcadePhysicsEngine.maxBalls; i++) {
      if (engine.ballActive[i] == 0) continue;
      final bx = engine.ballX[i];
      final by = engine.ballY[i];
      final br = engine.ballR[i];

      // 1. Dynamic point-light reflection cast onto the playfield floor
      if (drawFloorLights) {
        final lightR = br * 4.4;
        canvas.drawCircle(
          Offset(bx, by),
          lightR,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(
              Offset(bx, by),
              lightR,
              [glow.withValues(alpha: 0.22), Colors.transparent],
            ),
        );
      }

      // 2. Smooth tapered comet ribbon trail
      if (drawSmoothTrails) {
        final tBase = i * ArcadePhysicsEngine.trailLen;
        var prevX = bx;
        var prevY = by;
        for (var t = 1; t < ArcadePhysicsEngine.trailLen; t++) {
          final tx = engine.ballTrailX[tBase + t];
          final ty = engine.ballTrailY[tBase + t];
          final dSq = (tx - prevX) * (tx - prevX) + (ty - prevY) * (ty - prevY);
          // Skip disconnected segments across teleports
          if (dSq > 1.0 && dSq < 2500.0) {
            final frac = 1.0 - (t / ArcadePhysicsEngine.trailLen);
            trailP
              ..color = glow.withValues(alpha: frac * 0.42)
              ..strokeWidth = br * (0.55 + frac * 1.15);
            canvas.drawLine(Offset(prevX, prevY), Offset(tx, ty), trailP);
          }
          prevX = tx;
          prevY = ty;
        }
      }

      // 3. Soft 2.5D cast shadow onto the playfield surface
      if (drawShadows) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(bx + 2.6, by + 4.0),
            width: br * 2.1,
            height: br * 1.75,
          ),
          shadowP,
        );
      }

      // 4. Photorealistic 3D Chrome/Glass Sphere Sprite (with elastic impact squash!)
      if (sprite != null) {
        // Sprite radius 18 inside 64x64 -> full draw half-extent = br * (32 / 18)
        final halfExt = br * 1.778;
        final sq = drawSquash ? engine.ballSquash[i] : 0.0;
        if (sq > 0.02) {
          final ang = math.atan2(engine.ballVy[i], engine.ballVx[i]);
          final sx = 1.0 - sq * 0.16;
          final sy = 1.0 + sq * 0.16;
          canvas.save();
          canvas.translate(bx, by);
          canvas.rotate(ang);
          canvas.scale(sx, sy);
          canvas.drawImageRect(
            sprite,
            srcRect,
            Rect.fromLTRB(-halfExt, -halfExt, halfExt, halfExt),
            imgPaint,
          );
          canvas.restore();
        } else {
          canvas.drawImageRect(
            sprite,
            srcRect,
            Rect.fromLTRB(bx - halfExt, by - halfExt, bx + halfExt, by + halfExt),
            imgPaint,
          );
        }
      } else {
        canvas.drawCircle(Offset(bx, by), br * 1.55, glowFallback);
        canvas.drawCircle(Offset(bx, by), br, coreFallback);
      }
    }
  }

  void _drawPerfOverlay(Canvas canvas, Size size, ArcadeThemePalette pal) {
    final rect = const Rect.fromLTWH(8, 8, 178, 72);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      Paint()..color = const Color(0xC8050A14),
    );
    final text =
        'FPS: ${fps.toStringAsFixed(1)} (${frameMs.toStringAsFixed(1)}ms)\n'
        'Physics: ${engine.lastPhysicsMs.toStringAsFixed(2)}ms · Sub: ${engine.lastSubsteps}\n'
        'Bricks: ${engine.requiredBricksRemaining} · Balls: ${engine.activeBallCount}\n'
        'Particles: ${engine.activeParticleCount} · Combo: x${engine.combo}';
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Color(0xFF4ADE80),
          fontSize: 10.0,
          height: 1.28,
          fontFamily: 'monospace',
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 168);
    tp.paint(canvas, const Offset(14, 13));
  }

  @override
  bool shouldRepaint(covariant ArcadeArenaPainter oldDelegate) => true;
}
