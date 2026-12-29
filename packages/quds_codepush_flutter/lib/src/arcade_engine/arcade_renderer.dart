import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'arcade_physics.dart';
import 'arcade_types.dart';

/// Holds a cached [ui.Picture] of the static brick layer so even 10,000+ tiny
/// bricks render in a single GPU drawPicture call when the grid is unchanged.
class ArcadeBrickLayerCache {
  ui.Picture? _picture;
  String _cachedTheme = '';

  void invalidate() {
    _picture?.dispose();
    _picture = null;
  }

  void dispose() => invalidate();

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
    final gap = cw > 7.0 ? 1.1 : (cw > 4.6 ? 0.65 : 0.35);
    final dense = cols * rows > 3500;
    final paint = Paint()..style = PaintingStyle.fill;
    final accentPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cw > 8.0 ? 1.0 : 0.6;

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

        // Reinforced brick visual differentiation by remaining HP
        if (t == BrickType.reinforced && engine.brickMaxHp[idx] > 1) {
          final frac = engine.brickHp[idx] / engine.brickMaxHp[idx];
          baseCol = Color.lerp(baseCol, Colors.white, (1.0 - frac) * 0.32)!;
        }

        paint.color = baseCol;
        final rect = Rect.fromLTWH(x0, y0, bw, bh);
        canvas.drawRect(rect, paint);

        // Crisp visual differentiation markers per brick type
        if (!dense) {
          // Subtle top bevel highlight for glossy arcade depth
          accentPaint.color = const Color(0x38FFFFFF);
          canvas.drawRect(Rect.fromLTWH(x0, y0, bw, math.min(2.0, bh * 0.28)), accentPaint);
        }

        if (t == BrickType.steel) {
          strokePaint.color = const Color(0x88E2E8F0);
          canvas.drawRect(rect.deflate(0.5), strokePaint);
        } else if (t == BrickType.reinforced && engine.brickHp[idx] > 1) {
          strokePaint.color = const Color(0xCCFFFFFF);
          canvas.drawRect(rect.deflate(0.6), strokePaint);
        } else if (t == BrickType.explosive) {
          accentPaint.color = const Color(0xFFFFF59D);
          canvas.drawCircle(rect.center, math.max(1.1, math.min(bw, bh) * 0.25), accentPaint);
        } else if (t == BrickType.multiplier) {
          accentPaint.color = const Color(0xFFFFFFFF);
          canvas.drawCircle(rect.center, math.max(1.0, math.min(bw, bh) * 0.22), accentPaint);
        } else if (t == BrickType.reward) {
          accentPaint.color = const Color(0xFFFFFFFF);
          final d = math.max(1.2, math.min(bw, bh) * 0.28);
          canvas.drawRect(
            Rect.fromCenter(center: rect.center, width: d, height: d),
            accentPaint,
          );
        } else if (t == BrickType.teleporter) {
          strokePaint.color = const Color(0xFFFFFFFF);
          canvas.drawCircle(rect.center, math.max(1.5, math.min(bw, bh) * 0.34), strokePaint);
        } else if (t == BrickType.regenerating) {
          strokePaint.color = const Color(0xBBA7F3D0);
          canvas.drawRect(rect.deflate(0.8), strokePaint);
        } else if (t == BrickType.chain) {
          accentPaint.color = const Color(0xFF0F172A);
          canvas.drawRect(
            Rect.fromCenter(
              center: rect.center,
              width: bw * 0.55,
              height: math.max(1.0, bh * 0.22),
            ),
            accentPaint,
          );
        }
      }
    }

    _picture = recorder.endRecording();
    return _picture!;
  }
}

/// High-performance batched CustomPainter rendering the entire Brick Breaker
/// simulation into a responsive portrait-aspect arena.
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

    // 1. Background gradient
    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        [pal.bgTop, pal.bgBottom],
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

    // 2. Subtle arena frame & tactical grid backdrop
    final frameRect = const Rect.fromLTWH(
      2,
      2,
      ArcadePhysicsEngine.worldW - 4,
      ArcadePhysicsEngine.worldH - 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(frameRect, const Radius.circular(14)),
      Paint()
        ..color = pal.wallBorder.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Subtle background grid lines
    final gridPaint = Paint()
      ..color = pal.gridLine
      ..strokeWidth = 0.7;
    for (var x = 42.0; x < ArcadePhysicsEngine.worldW; x += 42.0) {
      canvas.drawLine(Offset(x, 8), Offset(x, ArcadePhysicsEngine.worldH - 8), gridPaint);
    }
    for (var y = 60.0; y < ArcadePhysicsEngine.worldH; y += 60.0) {
      canvas.drawLine(Offset(8, y), Offset(ArcadePhysicsEngine.worldW - 8, y), gridPaint);
    }

    // 3. Cached Static Bricks Layer (single GPU drawPicture call for 10,000+ bricks!)
    final pic = brickCache.obtain(engine, pal);
    canvas.drawPicture(pic);

    // 4. Moving Bricks
    final movePaint = Paint()..style = PaintingStyle.fill;
    final moveBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xCCFFFFFF);
    for (final m in engine.movingBricks) {
      if (!m.alive) continue;
      final r = Rect.fromLTWH(
        m.x * ArcadePhysicsEngine.worldW,
        m.y * ArcadePhysicsEngine.worldH,
        m.w * ArcadePhysicsEngine.worldW,
        m.h * ArcadePhysicsEngine.worldH,
      );
      movePaint.color = m.flashTimer > 0
          ? Colors.white
          : (engine.isPowerActive(PowerUpId.freeze)
              ? const Color(0xFF7DD3FC)
              : pal.movingColor);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(4));
      canvas.drawRRect(rr, movePaint);
      canvas.drawRRect(rr, moveBorder);
    }

    // 5. Black Hole Gravitational Vortex (when active)
    if (engine.isPowerActive(PowerUpId.blackHole)) {
      final bhCenter = Offset(engine.blackHoleX, engine.blackHoleY);
      final pulse = 1.0 + 0.14 * math.sin(engine.elapsedSec * 9.0);
      canvas.drawCircle(
        bhCenter,
        34.0 * pulse,
        Paint()..color = const Color(0x2A8B5CF6),
      );
      canvas.drawCircle(
        bhCenter,
        20.0 * pulse,
        Paint()
          ..color = const Color(0xAA8B5CF6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
      canvas.drawCircle(bhCenter, 10.0, Paint()..color = const Color(0xFF090418));
    }

    // 6. Safety Floor Energy Shield (when active)
    if (engine.isPowerActive(PowerUpId.safetyFloor)) {
      final sy = ArcadePhysicsEngine.safetyFloorY;
      canvas.drawLine(
        Offset(10, sy),
        Offset(ArcadePhysicsEngine.worldW - 10, sy),
        Paint()
          ..color = const Color(0x6622C55E)
          ..strokeWidth = 8.0
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        Offset(10, sy),
        Offset(ArcadePhysicsEngine.worldW - 10, sy),
        Paint()
          ..color = const Color(0xFF4ADE80)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }

    // 7. Shockwave Rings
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    for (var i = 0; i < ArcadePhysicsEngine.maxRings; i++) {
      final l = engine.ringLife[i];
      if (l <= 0) continue;
      final alpha = (l / 0.30).clamp(0.0, 1.0);
      ringPaint.color = Color(engine.ringColor[i]).withValues(alpha: alpha * 0.85);
      canvas.drawCircle(
        Offset(engine.ringX[i], engine.ringY[i]),
        engine.ringRadius[i],
        ringPaint,
      );
    }

    // 8. Laser Bolts
    final laserPaint = Paint()
      ..color = const Color(0xFFFF2A85)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < ArcadePhysicsEngine.maxLasers; i++) {
      if (engine.laserActive[i] == 0) continue;
      final lx = engine.laserX[i];
      final ly = engine.laserY[i];
      canvas.drawLine(Offset(lx, ly), Offset(lx, ly + 12.0), laserPaint);
    }

    // 9. Falling Power-Up Capsules
    final dropPaint = Paint()..style = PaintingStyle.fill;
    final dropStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..color = Colors.white;
    for (var i = 0; i < ArcadePhysicsEngine.maxDrops; i++) {
      if (engine.dropActive[i] == 0) continue;
      final pId = PowerUpId.all[engine.dropPowerIdx[i] % PowerUpId.all.length];
      final spec = PowerUpSpec.catalog[pId]!;
      final rect = Rect.fromCenter(
        center: Offset(engine.dropX[i], engine.dropY[i]),
        width: 30,
        height: 15,
      );
      dropPaint.color = spec.color;
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(8));
      canvas.drawRRect(rr, dropPaint);
      canvas.drawRRect(rr, dropStroke);
    }

    // 10. Pooled Particles (zero allocations)
    final pPaint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < ArcadePhysicsEngine.maxParticles; i++) {
      final l = engine.partLife[i];
      if (l <= 0) continue;
      final frac = (l / engine.partMaxLife[i]).clamp(0.0, 1.0);
      pPaint.color = Color(engine.partColor[i]).withValues(alpha: frac);
      final sz = engine.partSize[i] * frac;
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(engine.partX[i], engine.partY[i]),
          width: sz,
          height: sz,
        ),
        pPaint,
      );
    }

    // 11. Paddle (5 unlockable skins + laser turrets + magnetic field)
    _drawPaddle(canvas, pal);

    // 12. Balls + Velocity Trails (handles 500+ glowing balls smoothly!)
    _drawBalls(canvas, pal);

    canvas.restore();

    // 13. Optional Live Performance & Benchmark Overlay HUD
    if (showPerfOverlay) {
      _drawPerfOverlay(canvas, size, pal);
    }
  }

  void _drawPaddle(Canvas canvas, ArcadeThemePalette pal) {
    Color fill = pal.paddleFill;
    Color glow = pal.paddleGlow;
    switch (engine.paddleSkin) {
      case 'gold':
        fill = const Color(0xFFF5C451);
        glow = const Color(0xFFD97706);
        break;
      case 'quantum':
        fill = const Color(0xFFA855F7);
        glow = const Color(0xFF38BDF8);
        break;
      case 'retro':
        fill = const Color(0xFFFF6B35);
        glow = const Color(0xFFFFE066);
        break;
      case 'obsidian':
        fill = const Color(0xFF334155);
        glow = const Color(0xFF10B981);
        break;
    }

    final rect = Rect.fromCenter(
      center: Offset(engine.paddleX, ArcadePhysicsEngine.paddleY),
      width: engine.paddleW,
      height: ArcadePhysicsEngine.paddleH,
    );
    // Glow aura
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(3.0), const Radius.circular(10)),
      Paint()..color = glow.withValues(alpha: 0.28),
    );
    // Main paddle body
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      Paint()
        ..shader = ui.Gradient.linear(
          rect.centerLeft,
          rect.centerRight,
          [glow, fill, glow],
          [0.0, 0.5, 1.0],
        ),
    );
    // Specular highlight bar
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left + 8, rect.top + 2, rect.width - 16, 3.2),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0x88FFFFFF),
    );

    // Laser turrets visual indicator
    if (engine.isPowerActive(PowerUpId.laserPaddle)) {
      final tPaint = Paint()..color = const Color(0xFFEC4899);
      canvas.drawRect(Rect.fromLTWH(rect.left + 6, rect.top - 5, 5, 6), tPaint);
      canvas.drawRect(Rect.fromLTWH(rect.right - 11, rect.top - 5, 5, 6), tPaint);
    }

    // Magnetic aura arc
    if (engine.isPowerActive(PowerUpId.magneticPaddle)) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(engine.paddleX, ArcadePhysicsEngine.paddleY),
          width: engine.paddleW + 12,
          height: 28,
        ),
        math.pi,
        math.pi,
        false,
        Paint()
          ..color = const Color(0xAAA855F7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }
  }

  void _drawBalls(Canvas canvas, ArcadeThemePalette pal) {
    final isFire = engine.isPowerActive(PowerUpId.fireball);
    Color core = pal.ballCore;
    Color glow = pal.ballGlow;
    if (isFire) {
      core = const Color(0xFFFFF59D);
      glow = const Color(0xFFEF4444);
    } else {
      switch (engine.ballSkin) {
        case 'solar':
          core = const Color(0xFFFEF08A);
          glow = const Color(0xFFF97316);
          break;
        case 'emerald':
          core = const Color(0xFFD1FAE5);
          glow = const Color(0xFF10B981);
          break;
        case 'cyber':
          core = const Color(0xFFF5D0FE);
          glow = const Color(0xFFD946EF);
          break;
        case 'nova':
          core = const Color(0xFFFFFFFF);
          glow = const Color(0xFF6366F1);
          break;
      }
    }

    final showFullTrails = engine.activeBallCount <= 160;
    final trailPaint = Paint()..style = PaintingStyle.fill;
    final glowPaint = Paint()..color = glow.withValues(alpha: 0.34);
    final corePaint = Paint()..color = core;

    for (var i = 0; i < ArcadePhysicsEngine.maxBalls; i++) {
      if (engine.ballActive[i] == 0) continue;
      final bx = engine.ballX[i];
      final by = engine.ballY[i];
      final br = engine.ballR[i];

      if (showFullTrails) {
        final tBase = i * ArcadePhysicsEngine.trailLen;
        for (var t = 1; t < ArcadePhysicsEngine.trailLen; t++) {
          final frac = 1.0 - (t / ArcadePhysicsEngine.trailLen);
          trailPaint.color = glow.withValues(alpha: frac * 0.35);
          canvas.drawCircle(
            Offset(engine.ballTrailX[tBase + t], engine.ballTrailY[tBase + t]),
            br * (0.45 + frac * 0.45),
            trailPaint,
          );
        }
      }

      canvas.drawCircle(Offset(bx, by), br * 1.55, glowPaint);
      canvas.drawCircle(Offset(bx, by), br, corePaint);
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
