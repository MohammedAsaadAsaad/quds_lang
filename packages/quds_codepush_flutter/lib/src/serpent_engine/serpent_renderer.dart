import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'serpent_physics.dart';
import 'serpent_types.dart';

/// Organic 2.5D Nature & Spline Serpent CustomPainter.
///
/// Renders snakes as continuous tapered spline ribbons with soft cast shadows,
/// procedural overlapping scale patterns (diamond, banded, spotted, striped,
/// iridescent), sculpted heads with animated forked tongues & slit-pupil eyes,
/// rippling reflective water, swaying foliage, day-night lighting, thermal
/// vision heat signatures, and real-time weather particles.
class SerpentWorldPainter extends CustomPainter {
  SerpentWorldPainter({
    required this.engine,
    required this.showPerfOverlay,
    required this.fps,
    required this.frameMs,
    required super.repaint,
  });

  final SerpentWorldEngine engine;
  final bool showPerfOverlay;
  final double fps;
  final double frameMs;

  @override
  void paint(Canvas canvas, Size size) {
    final env = engine.mission.env;
    final thermal = engine.activeAbilityEffect == SerpentAbilityId.thermalVision;

    // 1. Base Ground Terrain Fill
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = thermal ? const Color(0xFF060B24) : env.groundB,
    );

    canvas.save();
    // Apply smooth dynamic-zoom camera centered on the snake
    canvas.translate(
      size.width * 0.5 + engine.shakeX,
      size.height * 0.5 + engine.shakeY,
    );
    canvas.scale(engine.camZoom, engine.camZoom);
    canvas.translate(-engine.camX, -engine.camY);

    // Frustum bounds for fast camera-based culling!
    final halfW = (size.width * 0.5) / engine.camZoom + 140.0;
    final halfH = (size.height * 0.5) / engine.camZoom + 140.0;
    final minX = engine.camX - halfW;
    final maxX = engine.camX + halfW;
    final minY = engine.camY - halfH;
    final maxY = engine.camY + halfH;

    // 2. Detailed Natural Ground Terrain & Organic Patches
    _drawTerrain(canvas, env, minX, maxX, minY, maxY, thermal);

    // 3. Animated Reflective Water Ponds & Rivers
    _drawWaterAndHazards(canvas, env, minX, maxX, minY, maxY, thermal);

    // 4. Discovery Shrines, Rare DNA Crystals & Protectable Nest Eggs
    _drawLandmarksAndLoot(canvas, minX, maxX, minY, maxY);

    // 5. Living Ecosystem Prey (12 species with organic silhouettes)
    _drawPrey(canvas, minX, maxX, minY, maxY, thermal);

    // 6. Competing Rival AI Snakes (continuous organic spline ribbons!)
    for (final r in engine.rivals) {
      if (!r.alive) continue;
      if (r.x < minX - 180 || r.x > maxX + 180 || r.y < minY - 180 || r.y > maxY + 180) {
        continue;
      }
      _drawSplineSnake(
        canvas: canvas,
        sx: r.spineX,
        sy: r.spineY,
        count: r.nodeCount,
        baseR: 7.4,
        headAngle: r.angle,
        primary: r.flash > 0.1 ? Colors.white : r.spec.primaryColor,
        secondary: r.spec.secondaryColor,
        belly: r.spec.bellyColor,
        eye: r.spec.eyeColor,
        pattern: r.spec.pattern,
        hasHood: r.spec.hasHood,
        hasRattle: r.spec.hasRattle,
        isLegendary: r.spec.isLegendary,
        opacity: 1.0,
        thermal: thermal,
        tongueOut: false,
      );
    }

    // 7. Player Continuous Organic Spline Snake!
    final pPrimary = engine.hurtFlash > 0.15
        ? const Color(0xFFEF4444)
        : (engine.customSkinPrimary != null
            ? Color(engine.customSkinPrimary!)
            : engine.species.primaryColor);
    final pSecondary = engine.customSkinSecondary != null
        ? Color(engine.customSkinSecondary!)
        : engine.species.secondaryColor;
    final pEye = engine.customEyeColor != null
        ? Color(engine.customEyeColor!)
        : engine.species.eyeColor;
    final pPat = (engine.customPattern != null && engine.customPattern!.isNotEmpty)
        ? engine.customPattern!
        : engine.species.pattern;
    final camoOpacity = (engine.activeAbilityEffect == SerpentAbilityId.camouflage)
        ? 0.34
        : (engine.inBush ? 0.62 : 1.0);

    _drawSplineSnake(
      canvas: canvas,
      sx: engine.spineX,
      sy: engine.spineY,
      count: engine.nodeCount,
      baseR: engine.baseRadius,
      headAngle: engine.headAngle,
      primary: pPrimary,
      secondary: pSecondary,
      belly: engine.species.bellyColor,
      eye: pEye,
      pattern: pPat,
      hasHood: engine.species.hasHood,
      hasRattle: engine.species.hasRattle,
      isLegendary: engine.species.isLegendary,
      opacity: camoOpacity,
      thermal: false,
      tongueOut: engine.tongueTimer < 0.35,
      scaleArmor: engine.activeAbilityEffect == SerpentAbilityId.scaleArmor,
    );

    // 8. Wildlife Predators & Apex Boss (with ground shadows!)
    _drawPredators(canvas, minX, maxX, minY, maxY, thermal);

    // 9. Solid Rock Boulders & Swaying Multi-Leaf Stealth Vegetation
    _drawRocksAndFoliage(canvas, env, minX, maxX, minY, maxY, thermal);

    // 10. Venom Strike Darts & Nature/Water/Combat Particles
    _drawVenomAndParticles(canvas);

    // 11. World Boundary Frame
    canvas.drawRect(
      const Rect.fromLTWH(8, 8, SerpentWorldEngine.worldSize - 16, SerpentWorldEngine.worldSize - 16),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..color = env.rockColor.withValues(alpha: 0.65),
    );

    canvas.restore();

    // 12. Real-Time Weather Effects (Rain, Snow, Desert Dust, Ash, Fog)
    _drawWeather(canvas, size, env);

    // 13. Dynamic Day-Night Cycle Lighting & Night Spotlight
    _drawDayNightAtmosphere(canvas, size, thermal);

    // 14. Optional Live Performance & Spine LOD Overlay
    if (showPerfOverlay) {
      _drawPerfOverlay(canvas);
    }
  }

  void _drawTerrain(
    Canvas canvas,
    SerpentEnvSpec env,
    double minX,
    double maxX,
    double minY,
    double maxY,
    bool thermal,
  ) {
    final tile = 120.0;
    final x0 = (minX / tile).floor() * tile;
    final y0 = (minY / tile).floor() * tile;
    final patchP = Paint();

    for (var y = y0; y <= maxY; y += tile) {
      if (y < 0 || y > SerpentWorldEngine.worldSize) continue;
      for (var x = x0; x <= maxX; x += tile) {
        if (x < 0 || x > SerpentWorldEngine.worldSize) continue;
        final h = ((x.toInt() * 73856093) ^ (y.toInt() * 19349663)) & 255;
        patchP.color = thermal
            ? const Color(0xFF0E173B).withValues(alpha: (h % 3) * 0.12)
            : (h.isEven ? env.groundA : env.groundB).withValues(alpha: 0.55);
        canvas.drawCircle(
          Offset(x + (h % 50), y + ((h >> 3) % 50)),
          38.0 + (h % 32),
          patchP,
        );
      }
    }
  }

  void _drawWaterAndHazards(
    Canvas canvas,
    SerpentEnvSpec env,
    double minX,
    double maxX,
    double minY,
    double maxY,
    bool thermal,
  ) {
    final wave = math.sin(engine.elapsedSec * 2.4);
    for (final f in engine.features) {
      if (f.x + f.radius < minX || f.x - f.radius > maxX || f.y + f.radius < minY || f.y - f.radius > maxY) {
        continue;
      }
      if (f.kind == 'water') {
        final col = thermal ? const Color(0xFF071A40) : env.waterColor;
        // Shallow shoreline halo
        canvas.drawCircle(Offset(f.x, f.y), f.radius + 7, Paint()..color = col.withValues(alpha: 0.25));
        // Deep water pool with specular sky reflection
        canvas.drawCircle(
          Offset(f.x, f.y),
          f.radius,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(f.x - f.radius * 0.25, f.y - f.radius * 0.25),
              f.radius * 1.2,
              [Color.lerp(col, Colors.white, 0.28)!, col, Color.lerp(col, Colors.black, 0.45)!],
              const [0.0, 0.55, 1.0],
            ),
        );
        // Animated water ripple rings
        final rr = f.radius * (0.45 + 0.12 * wave);
        canvas.drawCircle(
          Offset(f.x, f.y),
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = Colors.white.withValues(alpha: 0.22),
        );
      } else if (f.kind == 'hazard') {
        final pulse = 0.78 + 0.22 * math.sin(engine.elapsedSec * 5.0);
        canvas.drawCircle(
          Offset(f.x, f.y),
          f.radius * pulse,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(f.x, f.y),
              f.radius,
              [const Color(0xCCEA580C), const Color(0x66991B1B), Colors.transparent],
              const [0.0, 0.65, 1.0],
            ),
        );
      }
    }
  }

  void _drawLandmarksAndLoot(Canvas canvas, double minX, double maxX, double minY, double maxY) {
    final pulse = 0.85 + 0.15 * math.sin(engine.elapsedSec * 4.5);
    for (final f in engine.features) {
      if (f.collected) continue;
      if (f.x + 40 < minX || f.x - 40 > maxX || f.y + 40 < minY || f.y - 40 > maxY) continue;
      if (f.kind == 'shrine') {
        canvas.drawCircle(
          Offset(f.x, f.y),
          f.radius * pulse,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0
            ..color = const Color(0xCCFACC15),
        );
        canvas.drawCircle(Offset(f.x, f.y), f.radius * 0.55, Paint()..color = const Color(0x44FACC15));
      } else if (f.kind == 'rare') {
        final d = 10.0 * pulse;
        final gem = Path()
          ..moveTo(f.x, f.y - d)
          ..lineTo(f.x + d * 0.8, f.y)
          ..lineTo(f.x, f.y + d)
          ..lineTo(f.x - d * 0.8, f.y)
          ..close();
        canvas.drawCircle(Offset(f.x, f.y), d * 1.8, Paint()..color = const Color(0x3300F5FF));
        canvas.drawPath(gem, Paint()..color = const Color(0xFF00F5FF));
        canvas.drawCircle(Offset(f.x - 2, f.y - 2), 2.5, Paint()..color = Colors.white);
      }
    }
  }

  /// Renders a continuous, smooth, tapered organic spline snake with cast
  /// shadow, procedural biological scale patterns, sculpted head & forked tongue!
  void _drawSplineSnake({
    required Canvas canvas,
    required Float32List sx,
    required Float32List sy,
    required int count,
    required double baseR,
    required double headAngle,
    required Color primary,
    required Color secondary,
    required Color belly,
    required Color eye,
    required String pattern,
    required bool hasHood,
    required bool hasRattle,
    required bool isLegendary,
    required double opacity,
    required bool thermal,
    required bool tongueOut,
    bool scaleArmor = false,
  }) {
    if (count < 4) return;

    // Adaptive Level-of-Detail step for 1,000-node mega snakes!
    final step = count > 260 ? 3 : (count > 120 ? 2 : 1);
    final leftPts = <Offset>[];
    final rightPts = <Offset>[];
    final centers = <Offset>[];
    final radii = <double>[];

    for (var i = 0; i < count; i += step) {
      final frac = i / (count - 1);
      // Anatomical thickness profile: neck taper -> muscular mid-body -> smooth tail taper
      double mult;
      if (frac < 0.08) {
        mult = 0.82 + (frac / 0.08) * 0.18;
      } else if (frac < 0.65) {
        mult = 1.0 - (frac - 0.08) * 0.12;
      } else {
        final t = (frac - 0.65) / 0.35;
        mult = (0.93 * (1.0 - t * 0.82)).clamp(0.16, 1.0);
      }
      if (hasHood && frac > 0.04 && frac < 0.16) {
        mult *= 1.48; // Flared King Cobra hood!
      }
      final r = baseR * mult;

      final prev = i > 0 ? i - 1 : 0;
      final next = i + 1 < count ? i + 1 : count - 1;
      final tx = sx[prev] - sx[next];
      final ty = sy[prev] - sy[next];
      final len = math.sqrt(tx * tx + ty * ty);
      final nx = len > 0.001 ? -ty / len : -math.sin(headAngle);
      final ny = len > 0.001 ? tx / len : math.cos(headAngle);

      final cx = sx[i];
      final cy = sy[i];
      centers.add(Offset(cx, cy));
      radii.add(r);
      leftPts.add(Offset(cx + nx * r, cy + ny * r));
      rightPts.add(Offset(cx - nx * r, cy - ny * r));
    }

    if (leftPts.length < 2) return;

    final bodyPath = Path()..moveTo(leftPts.first.dx, leftPts.first.dy);
    for (var i = 1; i < leftPts.length; i++) {
      bodyPath.lineTo(leftPts[i].dx, leftPts[i].dy);
    }
    for (var i = rightPts.length - 1; i >= 0; i--) {
      bodyPath.lineTo(rightPts[i].dx, rightPts[i].dy);
    }
    bodyPath.close();

    // 1. Soft Organic Cast Shadow underneath entire curved body
    canvas.drawPath(
      bodyPath.shift(const Offset(3.5, 5.5)),
      Paint()..color = Colors.black.withValues(alpha: 0.34 * opacity),
    );

    // 2. Legendary Aura Glow or Scale Armor Rim
    if (isLegendary || scaleArmor) {
      canvas.drawPath(
        bodyPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = scaleArmor ? 5.5 : 4.5
          ..color = (scaleArmor ? const Color(0xFF38BDF8) : secondary).withValues(alpha: 0.45 * opacity),
      );
    }

    // 3. Base Organic Muscular Body Fill
    final bodyColor = thermal ? const Color(0xFFFF6B00) : primary;
    canvas.drawPath(bodyPath, Paint()..color = bodyColor.withValues(alpha: opacity));

    // 4. Procedural Biological Scale Markings along curved spine!
    final markP = Paint()..style = PaintingStyle.fill;
    final ridgeP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.6, baseR * 0.35)
      ..color = Colors.white.withValues(alpha: 0.24 * opacity);

    final ridgePath = Path()..moveTo(centers.first.dx, centers.first.dy);
    for (var i = 1; i < centers.length; i++) {
      ridgePath.lineTo(centers[i].dx, centers[i].dy);
      if (i % 2 == 0 && i < centers.length - 1) {
        final c = centers[i];
        final r = radii[i];
        if (pattern == ScalePattern.banded) {
          if ((i ~/ 2) % 2 == 0) {
            markP.color = secondary.withValues(alpha: 0.85 * opacity);
            canvas.drawCircle(c, r * 0.86, markP);
          }
        } else if (pattern == ScalePattern.diamond) {
          markP.color = secondary.withValues(alpha: 0.78 * opacity);
          final d = r * 0.78;
          final dp = Path()
            ..moveTo(c.dx, c.dy - d)
            ..lineTo(c.dx + d * 0.7, c.dy)
            ..lineTo(c.dx, c.dy + d)
            ..lineTo(c.dx - d * 0.7, c.dy)
            ..close();
          canvas.drawPath(dp, markP);
        } else if (pattern == ScalePattern.spotted) {
          markP.color = secondary.withValues(alpha: 0.72 * opacity);
          canvas.drawCircle(c, r * 0.52, markP);
        } else if (pattern == ScalePattern.iridescent) {
          final shim = 0.5 + 0.5 * math.sin(engine.elapsedSec * 4.5 + i * 0.45);
          markP.color = Color.lerp(primary, secondary, shim)!.withValues(alpha: 0.75 * opacity);
          canvas.drawCircle(c, r * 0.70, markP);
        } else {
          markP.color = secondary.withValues(alpha: 0.35 * opacity);
          canvas.drawCircle(c, r * 0.46, markP);
        }
      }
    }

    // 5. Dorsal Specular Spine Highlight + Outer Organic Dark Contour
    canvas.drawPath(ridgePath, ridgeP);
    canvas.drawPath(
      bodyPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.black.withValues(alpha: 0.42 * opacity),
    );

    // 6. Rattlesnake Tail Rattle
    if (hasRattle && centers.length > 3) {
      final tail = centers.last;
      canvas.drawCircle(tail, baseR * 0.42, Paint()..color = const Color(0xFFD6B98C).withValues(alpha: opacity));
    }

    // 7. Sculpted Anatomical Serpent Head + Forked Tongue + Glowing Slit Eyes
    canvas.save();
    canvas.translate(sx[0], sy[0]);
    canvas.rotate(headAngle);

    // Animated flickering forked tongue
    if (tongueOut) {
      final tLen = baseR * 1.45;
      final tP = Paint()
        ..color = const Color(0xFFEF4444).withValues(alpha: opacity)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(baseR * 1.0, 0), Offset(baseR + tLen, 0), tP);
      canvas.drawLine(Offset(baseR + tLen, 0), Offset(baseR + tLen + 4.5, -3.2), tP);
      canvas.drawLine(Offset(baseR + tLen, 0), Offset(baseR + tLen + 4.5, 3.2), tP);
    }

    // Diamond-shaped sculpted viper/python head
    final hr = baseR * 1.24;
    final headPath = Path()
      ..moveTo(hr * 1.35, 0)
      ..quadraticBezierTo(hr * 0.55, -hr * 0.95, -hr * 0.65, -hr * 0.78)
      ..lineTo(-hr * 0.95, 0)
      ..lineTo(-hr * 0.65, hr * 0.78)
      ..quadraticBezierTo(hr * 0.55, hr * 0.95, hr * 1.35, 0)
      ..close();

    canvas.drawPath(
      headPath,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-hr, -hr),
          Offset(hr, hr),
          [
            Color.lerp(bodyColor, Colors.white, 0.28)!.withValues(alpha: opacity),
            bodyColor.withValues(alpha: opacity),
            Color.lerp(bodyColor, Colors.black, 0.42)!.withValues(alpha: opacity),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );
    canvas.drawPath(
      headPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = Colors.black.withValues(alpha: 0.45 * opacity),
    );

    // Slit-pupil glowing reptilian eyes
    for (final s in const [-1.0, 1.0]) {
      final ex = hr * 0.34;
      final ey = s * hr * 0.44;
      canvas.drawCircle(Offset(ex, ey), baseR * 0.28, Paint()..color = eye.withValues(alpha: opacity));
      canvas.drawLine(
        Offset(ex - 1.4, ey),
        Offset(ex + 1.4, ey),
        Paint()
          ..color = const Color(0xFF090D16).withValues(alpha: opacity)
          ..strokeWidth = 1.2,
      );
    }

    canvas.restore();
  }

  void _drawPrey(
    Canvas canvas,
    double minX,
    double maxX,
    double minY,
    double maxY,
    bool thermal,
  ) {
    final shadowP = Paint()..color = const Color(0x44000000);
    for (var i = 0; i < SerpentWorldEngine.maxPrey; i++) {
      if (engine.preyActive[i] == 0) continue;
      final x = engine.preyX[i];
      final y = engine.preyY[i];
      if (x < minX || x > maxX || y < minY || y > maxY) continue;
      final spec = PreySpec.catalog[engine.preySpecId[i]];
      final r = spec.radius;
      final col = thermal ? const Color(0xFFFACC15) : spec.color;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(engine.preyAngle[i]);
      canvas.drawOval(Rect.fromCenter(center: const Offset(2, 3), width: r * 2.1, height: r * 1.4), shadowP);
      // Organic body + tail/ears/wings differentiation
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 2.2, height: r * 1.45), Paint()..color = col);
      canvas.drawCircle(Offset(r * 0.85, 0), r * 0.55, Paint()..color = thermal ? const Color(0xFFEF4444) : spec.accent);
      if (spec.id == 5 || spec.id == 11) {
        // Bird wings / Wisp glow
        final flap = math.sin(engine.elapsedSec * 14 + i) * 3.0;
        canvas.drawOval(Rect.fromCenter(center: Offset(0, -r - flap * 0.3), width: r * 1.1, height: r * 1.4), Paint()..color = col.withValues(alpha: 0.78));
        canvas.drawOval(Rect.fromCenter(center: Offset(0, r + flap * 0.3), width: r * 1.1, height: r * 1.4), Paint()..color = col.withValues(alpha: 0.78));
      } else if (spec.id == 3 || spec.id == 4 || spec.id == 8) {
        // Tailed mouse / rat / lizard
        canvas.drawLine(
          Offset(-r, 0),
          Offset(-r * 2.2, math.sin(engine.elapsedSec * 8 + i) * 3.0),
          Paint()
            ..color = spec.accent
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.restore();
    }
  }

  void _drawPredators(
    Canvas canvas,
    double minX,
    double maxX,
    double minY,
    double maxY,
    bool thermal,
  ) {
    final senseOn = engine.activeAbilityEffect == SerpentAbilityId.predatorSense;
    for (var i = 0; i < SerpentWorldEngine.maxPredators; i++) {
      if (engine.predActive[i] == 0) continue;
      final x = engine.predX[i];
      final y = engine.predY[i];
      if (x < minX - 60 || x > maxX + 60 || y < minY - 60 || y > maxY + 60) continue;

      final k = engine.predKind[i];
      final isBoss = k == PredatorKind.apexBoss;
      final r = isBoss ? 34.0 : 19.0;
      final isBird = k == PredatorKind.eagle || k == PredatorKind.owl;

      if (senseOn || engine.predState[i] == 1) {
        canvas.drawCircle(
          Offset(x, y),
          r * 1.55,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..color = const Color(0x88EF4444),
        );
      }

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(engine.predAngle[i]);

      // Ground drop shadow (deeper offset for soaring birds!)
      canvas.drawOval(
        Rect.fromCenter(center: Offset(isBird ? 12 : 4, isBird ? 16 : 6), width: r * 2.4, height: r * 1.6),
        Paint()..color = const Color(0x44000000),
      );

      final col = engine.predFlash[i] > 0.1
          ? Colors.white
          : (thermal
              ? const Color(0xFFFF2A2A)
              : (isBoss
                  ? const Color(0xFF7F1D1D)
                  : (isBird
                      ? const Color(0xFF78350F)
                      : (k == PredatorKind.crocodile ? const Color(0xFF14532D) : const Color(0xFF3F3F46)))));

      if (isBird) {
        // Swept Eagle / Owl Wings
        final wingSpan = r * 2.3;
        final wp = Path()
          ..moveTo(r * 0.9, 0)
          ..lineTo(-r * 0.3, -wingSpan)
          ..lineTo(-r * 0.85, -wingSpan * 0.65)
          ..lineTo(-r * 0.4, 0)
          ..lineTo(-r * 0.85, wingSpan * 0.65)
          ..lineTo(-r * 0.3, wingSpan)
          ..close();
        canvas.drawPath(wp, Paint()..color = col);
      } else {
        // Crocodile / Panther / Mongoose / Apex Boss Body + Tail
        canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 2.3, height: r * 1.25), Paint()..color = col);
        canvas.drawLine(
          Offset(-r, 0),
          Offset(-r * 2.1, math.sin(engine.elapsedSec * 7 + i) * 5.0),
          Paint()
            ..color = col
            ..strokeWidth = r * 0.38
            ..strokeCap = StrokeCap.round,
        );
      }
      // Glowing predator eyes
      canvas.drawCircle(Offset(r * 0.72, -r * 0.25), isBoss ? 4.2 : 2.6, Paint()..color = const Color(0xFFFACC15));
      canvas.drawCircle(Offset(r * 0.72, r * 0.25), isBoss ? 4.2 : 2.6, Paint()..color = const Color(0xFFFACC15));
      canvas.restore();

      // HP Bar above Boss or damaged predators
      if (isBoss || engine.predHp[i] < engine.predMaxHp[i]) {
        final bw = isBoss ? 72.0 : 34.0;
        final frac = (engine.predHp[i] / math.max(1.0, engine.predMaxHp[i])).clamp(0.0, 1.0);
        canvas.drawRect(Rect.fromLTWH(x - bw * 0.5, y - r - 12, bw, 4.0), Paint()..color = const Color(0xCC020617));
        canvas.drawRect(Rect.fromLTWH(x - bw * 0.5, y - r - 12, bw * frac, 4.0), Paint()..color = const Color(0xFFEF4444));
      }
    }
  }

  void _drawRocksAndFoliage(
    Canvas canvas,
    SerpentEnvSpec env,
    double minX,
    double maxX,
    double minY,
    double maxY,
    bool thermal,
  ) {
    final sway = math.sin(engine.elapsedSec * 1.8) * 3.5;
    for (final f in engine.features) {
      if (f.x + f.radius < minX || f.x - f.radius > maxX || f.y + f.radius < minY || f.y - f.radius > maxY) {
        continue;
      }
      if (f.kind == 'rock') {
        canvas.drawCircle(Offset(f.x + 4, f.y + 6), f.radius, Paint()..color = const Color(0x55000000));
        final rc = thermal ? const Color(0xFF1E293B) : env.rockColor;
        canvas.drawCircle(
          Offset(f.x, f.y),
          f.radius,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(f.x - f.radius * 0.3, f.y - f.radius * 0.3),
              f.radius * 1.3,
              [Color.lerp(rc, Colors.white, 0.25)!, rc, Color.lerp(rc, Colors.black, 0.52)!],
              const [0.0, 0.5, 1.0],
            ),
        );
      } else if (f.kind == 'bush') {
        final fc = thermal ? const Color(0xFF0F2942) : env.foliageColor;
        canvas.drawCircle(Offset(f.x + 4, f.y + 6), f.radius * 0.95, Paint()..color = const Color(0x38000000));
        for (var l = 0; l < 4; l++) {
          final a = l * (math.pi * 0.5) + 0.4;
          final lx = f.x + math.cos(a) * f.radius * 0.42 + sway * 0.4;
          final ly = f.y + math.sin(a) * f.radius * 0.42;
          canvas.drawCircle(Offset(lx, ly), f.radius * 0.62, Paint()..color = fc.withValues(alpha: 0.78));
        }
        canvas.drawCircle(
          Offset(f.x + sway * 0.5, f.y),
          f.radius * 0.52,
          Paint()..color = Color.lerp(fc, Colors.white, 0.16)!.withValues(alpha: 0.72),
        );
      }
    }
  }

  void _drawVenomAndParticles(Canvas canvas) {
    for (var i = 0; i < SerpentWorldEngine.maxVenomBolts; i++) {
      if (engine.vbActive[i] == 0) continue;
      final x = engine.vbX[i];
      final y = engine.vbY[i];
      canvas.drawCircle(Offset(x, y), 9.0, Paint()..color = const Color(0x5522C55E));
      canvas.drawCircle(Offset(x, y), 4.6, Paint()..color = const Color(0xFF4ADE80));
      canvas.drawCircle(Offset(x, y), 2.2, Paint()..color = Colors.white);
    }

    final p = Paint();
    for (var i = 0; i < SerpentWorldEngine.maxParticles; i++) {
      final l = engine.ptLife[i];
      if (l <= 0) continue;
      final frac = (l / math.max(0.01, engine.ptMaxLife[i])).clamp(0.0, 1.0);
      final col = Color(engine.ptColor[i]);
      if (engine.ptKind[i] == 1) {
        // Expanding water ripple ring
        canvas.drawCircle(
          Offset(engine.ptX[i], engine.ptY[i]),
          engine.ptSize[i] * (1.8 - frac),
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = col.withValues(alpha: frac * 0.55),
        );
      } else {
        canvas.drawCircle(
          Offset(engine.ptX[i], engine.ptY[i]),
          engine.ptSize[i] * frac,
          p
            ..style = PaintingStyle.fill
            ..color = col.withValues(alpha: frac * 0.85),
        );
      }
    }
  }

  void _drawWeather(Canvas canvas, Size size, SerpentEnvSpec env) {
    if (engine.graphicsQuality == 'low' || env.weather == 'clear') return;
    final count = engine.graphicsQuality == 'ultra' ? 42 : 24;
    final t = engine.elapsedSec;
    final p = Paint();

    if (env.weather == 'rain') {
      p
        ..color = const Color(0x55BAE6FD)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < count; i++) {
        final x = ((i * 97.3 + t * 140) % (size.width + 40)) - 20;
        final y = ((i * 151.7 + t * 480) % (size.height + 40)) - 20;
        canvas.drawLine(Offset(x, y), Offset(x - 6, y + 18), p);
      }
    } else if (env.weather == 'snow' || env.weather == 'ash' || env.weather == 'dust') {
      final col = env.weather == 'snow'
          ? const Color(0xAAE0F2FE)
          : (env.weather == 'ash' ? const Color(0xAAFB923C) : const Color(0x66FDE68A));
      p.color = col;
      for (var i = 0; i < count; i++) {
        final x = ((i * 113.0 + t * (env.weather == 'dust' ? 120 : 35)) % size.width);
        final y = ((i * 89.0 + t * (env.weather == 'snow' ? 65 : 28)) % size.height);
        canvas.drawCircle(Offset(x, y), env.weather == 'snow' ? 2.4 : 1.8, p);
      }
    } else if (env.weather == 'fog') {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            const [Color(0x28CBD5E1), Color(0x0A94A3B8), Color(0x24CBD5E1)],
            const [0.0, 0.5, 1.0],
          ),
      );
    }
  }

  void _drawDayNightAtmosphere(Canvas canvas, Size size, bool thermal) {
    if (thermal) {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0x201D4ED8));
      return;
    }
    // Smooth Day (0.25) -> Golden Sunset (0.58) -> Moonlit Night (0.82) -> Dawn
    final nightness = (math.sin((engine.dayPhase - 0.55) * math.pi * 2.0) * 0.5 + 0.5) * 0.42;
    if (nightness > 0.05) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(size.width * 0.5, size.height * 0.5),
            math.max(size.width, size.height) * 0.65,
            [
              const Color(0xFF040A1E).withValues(alpha: nightness * 0.25),
              const Color(0xFF030716).withValues(alpha: nightness),
            ],
          ),
      );
    }
  }

  void _drawPerfOverlay(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(8, 8, 178, 66), const Radius.circular(10)),
      Paint()..color = const Color(0xCC040A14),
    );
    final txt =
        'FPS: ${fps.toStringAsFixed(1)} (${frameMs.toStringAsFixed(1)}ms)\n'
        'Physics: ${engine.lastPhysicsMs.toStringAsFixed(2)}ms · Zoom: ${engine.camZoom.toStringAsFixed(2)}x\n'
        'Spine: ${engine.nodeCount} pts · Len: ${engine.lengthCm.round()}cm';
    final tp = TextPainter(
      text: TextSpan(
        text: txt,
        style: const TextStyle(
          color: Color(0xFF4ADE80),
          fontSize: 9.8,
          height: 1.25,
          fontFamily: 'monospace',
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 168);
    tp.paint(canvas, const Offset(13, 13));
  }

  @override
  bool shouldRepaint(covariant SerpentWorldPainter oldDelegate) => true;
}
