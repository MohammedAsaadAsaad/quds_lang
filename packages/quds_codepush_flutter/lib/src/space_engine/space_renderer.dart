import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'space_physics.dart';
import 'space_types.dart';

/// GPU-cached sprites & multi-layer cosmic backdrops for photorealistic 2.5D
/// space combat rendering at stable 60/120 FPS.
class SpaceVisualCache {
  final Map<int, ui.Picture> _regionBackdrops = <int, ui.Picture>{};
  final Map<String, ui.Image> _playerSprites = <String, ui.Image>{};
  final Map<int, ui.Image> _enemySprites = <int, ui.Image>{};
  final Map<int, ui.Image> _hazardSprites = <int, ui.Image>{};
  final Map<String, TextPainter> _powerTags = <String, TextPainter>{};

  void dispose() {
    for (final p in _regionBackdrops.values) {
      p.dispose();
    }
    _regionBackdrops.clear();
    for (final i in _playerSprites.values) {
      i.dispose();
    }
    _playerSprites.clear();
    for (final i in _enemySprites.values) {
      i.dispose();
    }
    _enemySprites.clear();
    for (final i in _hazardSprites.values) {
      i.dispose();
    }
    _hazardSprites.clear();
    _powerTags.clear();
  }

  TextPainter obtainTag(String tag) {
    final ex = _powerTags[tag];
    if (ex != null) return ex;
    final tp = TextPainter(
      text: TextSpan(
        text: tag,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 8.2,
          fontWeight: FontWeight.w900,
          shadows: [Shadow(color: Color(0xDD000000), blurRadius: 2)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _powerTags[tag] = tp;
    return tp;
  }

  /// Caches a rich cosmic environment backdrop per region (nebulas, distant
  /// galaxies, atmospheric rim-lit planets, black hole accretion disk, or
  /// ancient megastructures).
  ui.Picture obtainRegionBackdrop(SpaceRegionSpec reg) {
    final ex = _regionBackdrops[reg.index];
    if (ex != null) return ex;

    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const w = SpaceCombatEngine.worldW;
    const h = SpaceCombatEngine.worldH;
    final rng = math.Random(reg.index * 7919 + 42);

    // 1. Deep Space Vertical Gradient
    c.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, h),
          [reg.bgTop, reg.bgBottom],
        ),
    );

    // 2. Volumetric Multi-Layer Nebula Clouds
    for (var n = 0; n < 4; n++) {
      final nx = rng.nextDouble() * w;
      final ny = 60.0 + rng.nextDouble() * (h - 140.0);
      final nr = 135.0 + rng.nextDouble() * 145.0;
      final col = n.isEven ? reg.nebulaA : reg.nebulaB;
      c.drawCircle(
        Offset(nx, ny),
        nr,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(nx, ny),
            nr,
            [col.withValues(alpha: 0.24), col.withValues(alpha: 0.07), Colors.transparent],
            const [0.0, 0.52, 1.0],
          ),
      );
    }

    // 3. Distant Spiral Galaxy
    c.save();
    final gx = reg.index.isEven ? w * 0.22 : w * 0.78;
    final gy = h * 0.16;
    c.translate(gx, gy);
    c.rotate(reg.index.isEven ? -0.45 : 0.45);
    c.scale(1.6, 0.55);
    c.drawCircle(
      Offset.zero,
      46,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          46,
          [
            Colors.white.withValues(alpha: 0.32),
            reg.nebulaA.withValues(alpha: 0.22),
            Colors.transparent,
          ],
          const [0.0, 0.42, 1.0],
        ),
    );
    c.restore();

    // 4. Region Hero Celestial Body (3D Rim-Lit Planet / Black Hole / Megastructure)
    final px = reg.index.isEven ? w * 0.78 : w * 0.24;
    final py = h * 0.34;
    final pr = 78.0 + (reg.index % 3) * 18.0;

    if (reg.id == 'black_hole') {
      // Glowing Gravitational Accretion Disk + Event Horizon
      c.save();
      c.translate(px, py);
      c.rotate(-0.32);
      c.scale(2.1, 0.48);
      c.drawCircle(
        Offset.zero,
        pr * 1.15,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            pr * 1.15,
            [
              Colors.transparent,
              const Color(0xCCF59E0B),
              const Color(0xAAE879F9),
              Colors.transparent,
            ],
            const [0.42, 0.58, 0.78, 1.0],
          ),
      );
      c.restore();
      c.drawCircle(
        Offset(px, py),
        pr * 0.62,
        Paint()..color = const Color(0xFF010104),
      );
      c.drawCircle(
        Offset(px, py),
        pr * 0.64,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = const Color(0xDDF0ABFC),
      );
    } else {
      // Atmospheric Outer Halo
      c.drawCircle(
        Offset(px, py),
        pr * 1.24,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(px, py),
            pr * 1.24,
            [
              reg.atmosphereColor.withValues(alpha: 0.34),
              reg.atmosphereColor.withValues(alpha: 0.10),
              Colors.transparent,
            ],
            const [0.65, 0.85, 1.0],
          ),
      );

      // 3D Shaded Planet Sphere with Terminator Shadow
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(px, py), radius: pr)));
      c.drawCircle(
        Offset(px, py),
        pr,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(px - pr * 0.36, py - pr * 0.34),
            pr * 1.55,
            [
              Color.lerp(reg.planetColorA, Colors.white, 0.32)!,
              reg.planetColorA,
              reg.planetColorB,
              const Color(0xFF02040B),
            ],
            const [0.0, 0.35, 0.68, 1.0],
          ),
      );
      // Atmospheric Cloud / Surface Bands
      final bandP = Paint()..color = Colors.white.withValues(alpha: 0.10);
      for (var b = -3; b <= 3; b++) {
        c.drawOval(
          Rect.fromCenter(
            center: Offset(px - 8, py + b * pr * 0.24),
            width: pr * 2.1,
            height: pr * 0.14,
          ),
          bandP,
        );
      }
      c.restore();

      // Atmospheric Crescent Rim Light
      c.drawArc(
        Rect.fromCircle(center: Offset(px, py), radius: pr - 0.8),
        math.pi * 0.85,
        math.pi * 0.88,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = reg.atmosphereColor.withValues(alpha: 0.72),
      );

      // Planetary Ring on select worlds or Ancient Cosmic Megastructure Rings
      if (reg.index == 2 || reg.index == 7 || reg.index == 11) {
        c.save();
        c.translate(px, py);
        c.rotate(-0.28);
        c.scale(1.9, 0.36);
        c.drawCircle(
          Offset.zero,
          pr * 0.96,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = reg.index == 11 ? 5.0 : 12.0
            ..color = reg.atmosphereColor.withValues(alpha: 0.32),
        );
        c.restore();
      }
    }

    // 5. Distant Background Star Dust (baked static deep stars)
    final starP = Paint();
    for (var s = 0; s < 140; s++) {
      final sx = rng.nextDouble() * w;
      final sy = rng.nextDouble() * h;
      final sr = 0.4 + rng.nextDouble() * 1.1;
      starP.color = Colors.white.withValues(alpha: 0.16 + rng.nextDouble() * 0.45);
      c.drawCircle(Offset(sx, sy), sr, starP);
    }

    final pic = rec.endRecording();
    _regionBackdrops[reg.index] = pic;
    return pic;
  }

  /// Pre-renders a high-DPI 128x128 realistic brushed-metal 2.5D player
  /// spacecraft sprite that visually evolves with ship upgrade tier!
  ui.Image? obtainPlayerShipSprite(SpacecraftSpec ship, int upgradeTier) {
    final tier = (upgradeTier ~/ 3).clamp(0, 3);
    final key = '${ship.id}|$tier';
    final ex = _playerSprites[key];
    if (ex != null) return ex;

    try {
      const sz = 128.0;
      const cx = sz * 0.5;
      const cy = sz * 0.5;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);

      final hullHi = Color.lerp(ship.hullPrimary, Colors.white, 0.42)!;
      final hullMid = ship.hullPrimary;
      final hullDark = Color.lerp(ship.hullPrimary, const Color(0xFF090D16), 0.52)!;
      final accent = ship.hullSecondary;

      final span = (ship.wingSpan * 1.65).clamp(34.0, 56.0);
      final noseY = cy - 46.0;
      final tailY = cy + 40.0;

      // 1. Engine Nacelles (rear dark metallic thruster pods)
      final podP = Paint()
        ..shader = ui.Gradient.linear(
          const Offset(cx - 24, cy),
          const Offset(cx + 24, cy + 42),
          [const Color(0xFF64748B), const Color(0xFF1E293B)],
        );
      for (final side in const [-1.0, 1.0]) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx + side * 14.0, cy + 28.0), width: 11.0, height: 24.0),
            const Radius.circular(3.5),
          ),
          podP,
        );
        if (ship.thrusterCount >= 3) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(cx + side * 26.0, cy + 24.0), width: 8.5, height: 18.0),
              const Radius.circular(3),
            ),
            podP,
          );
        }
      }

      // 2. Swept Metallic Wings (silhouette varies cleanly across all 8 ship classes!)
      final wings = Path();
      if (ship.hullStyle == 4) {
        // Stealth delta wing
        wings
          ..moveTo(cx, noseY + 8)
          ..lineTo(cx + span, cy + 18)
          ..lineTo(cx + span * 0.72, cy + 32)
          ..lineTo(cx + 12, cy + 22)
          ..lineTo(cx - 12, cy + 22)
          ..lineTo(cx - span * 0.72, cy + 32)
          ..lineTo(cx - span, cy + 18)
          ..close();
      } else if (ship.hullStyle == 3 || ship.hullStyle == 5) {
        // Heavy Bomber / Battle Cruiser armored broad wings
        wings
          ..moveTo(cx - 14, cy - 18)
          ..lineTo(cx + 14, cy - 18)
          ..lineTo(cx + span, cy + 4)
          ..lineTo(cx + span * 0.94, cy + 28)
          ..lineTo(cx + 16, cy + 24)
          ..lineTo(cx - 16, cy + 24)
          ..lineTo(cx - span * 0.94, cy + 28)
          ..lineTo(cx - span, cy + 4)
          ..close();
      } else if (ship.hullStyle == 6 || ship.hullStyle == 7) {
        // Experimental / Legendary forward-swept twin-blade wings
        wings
          ..moveTo(cx, noseY + 12)
          ..lineTo(cx + span * 0.65, cy - 8)
          ..lineTo(cx + span, cy - 18)
          ..lineTo(cx + span * 0.85, cy + 22)
          ..lineTo(cx + 15, cy + 28)
          ..lineTo(cx - 15, cy + 28)
          ..lineTo(cx - span * 0.85, cy + 22)
          ..lineTo(cx - span, cy - 18)
          ..lineTo(cx - span * 0.65, cy - 8)
          ..close();
      } else {
        // Sleek Fighter / Interceptor swept wings
        wings
          ..moveTo(cx - 10, cy - 12)
          ..lineTo(cx + 10, cy - 12)
          ..lineTo(cx + span, cy + 16)
          ..lineTo(cx + span * 0.86, cy + 30)
          ..lineTo(cx + 14, cy + 22)
          ..lineTo(cx - 14, cy + 22)
          ..lineTo(cx - span * 0.86, cy + 30)
          ..lineTo(cx - span, cy + 16)
          ..close();
      }

      c.drawPath(
        wings,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(cx - span, cy - 12),
            Offset(cx + span, cy + 30),
            [hullHi, hullMid, hullDark],
            const [0.0, 0.48, 1.0],
          ),
      );
      c.drawPath(
        wings,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xAA0F172A),
      );

      // Wing Accent Armor Stripes & Upgrade Tier Plasma Rails!
      for (final side in const [-1.0, 1.0]) {
        c.drawLine(
          Offset(cx + side * 16, cy - 2),
          Offset(cx + side * (span * 0.78), cy + 18),
          Paint()
            ..color = accent
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round,
        );
        // Wing-mounted cannon barrels (grow with upgrade tier!)
        final barrelLen = 14.0 + tier * 4.5;
        c.drawLine(
          Offset(cx + side * (span * 0.56), cy + 6),
          Offset(cx + side * (span * 0.56), cy + 6 - barrelLen),
          Paint()
            ..color = const Color(0xFF94A3B8)
            ..strokeWidth = 3.2
            ..strokeCap = StrokeCap.round,
        );
        if (tier >= 1) {
          c.drawCircle(
            Offset(cx + side * (span * 0.56), cy + 6 - barrelLen),
            2.8,
            Paint()..color = ship.thrusterColor,
          );
        }
        if (tier >= 2) {
          // Outer upgraded wingtip energy rails
          c.drawLine(
            Offset(cx + side * (span * 0.88), cy + 18),
            Offset(cx + side * (span * 0.88), cy - 4),
            Paint()
              ..color = tier >= 3 ? const Color(0xFFFACC15) : ship.thrusterColor
              ..strokeWidth = 2.6
              ..strokeCap = StrokeCap.round,
          );
        }
      }

      // 3. Central Sculpted Brushed-Titanium Fuselage
      final body = Path()
        ..moveTo(cx, noseY)
        ..quadraticBezierTo(cx + 14, cy - 24, cx + 16, cy + 8)
        ..lineTo(cx + 12, tailY)
        ..lineTo(cx - 12, tailY)
        ..lineTo(cx - 16, cy + 8)
        ..quadraticBezierTo(cx - 14, cy - 24, cx, noseY)
        ..close();

      c.drawPath(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(cx - 16, cy),
            const Offset(cx + 16, cy),
            [hullDark, hullHi, hullMid, hullDark],
            const [0.0, 0.34, 0.68, 1.0],
          ),
      );
      c.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = const Color(0xBB090D16),
      );

      // Center Spine Accent Plating & Panel Seams
      c.drawLine(
        Offset(cx, noseY + 6),
        Offset(cx, tailY - 4),
        Paint()
          ..color = const Color(0x440F172A)
          ..strokeWidth = 1.1,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, cy + 18), width: 12, height: 18),
          const Radius.circular(3),
        ),
        Paint()..color = accent.withValues(alpha: 0.85),
      );

      // 4. Glossy 3D Armored Glass Cockpit Canopy with Specular Reflection
      final canopyRect = Rect.fromCenter(
        center: Offset(cx, cy - 11),
        width: 13.5,
        height: 26.0,
      );
      c.drawOval(
        canopyRect.inflate(1.5),
        Paint()..color = const Color(0xFF0F172A),
      );
      c.drawOval(
        canopyRect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(cx - 2.5, cy - 17),
            16.0,
            [
              Colors.white,
              ship.canopyColor,
              Color.lerp(ship.canopyColor, const Color(0xFF090D16), 0.72)!,
            ],
            const [0.0, 0.36, 1.0],
          ),
      );
      // Specular glass highlight arc on canopy
      c.drawOval(
        Rect.fromCenter(center: Offset(cx - 2.2, cy - 16), width: 4.0, height: 10.0),
        Paint()..color = const Color(0xB8FFFFFF),
      );

      final pic = rec.endRecording();
      final img = pic.toImageSync(128, 128);
      pic.dispose();
      _playerSprites[key] = img;
      return img;
    } catch (_) {
      return null;
    }
  }

  /// Pre-renders high-DPI 96x96 realistic metallic/biomechanical enemy hulls.
  ui.Image? obtainEnemySprite(EnemySpec spec) {
    final ex = _enemySprites[spec.id];
    if (ex != null) return ex;

    try {
      const sz = 96.0;
      const cx = sz * 0.5;
      const cy = sz * 0.5;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);

      final hi = Color.lerp(spec.hullColor, Colors.white, 0.36)!;
      final mid = spec.hullColor;
      final dark = Color.lerp(spec.hullColor, const Color(0xFF020617), 0.56)!;

      final hull = Path();
      if (spec.role == EnemyRole.alienBio) {
        // Organic alien chitin mandibles & swept carapace
        hull
          ..moveTo(cx, cy + 36)
          ..lineTo(cx + 12, cy + 16)
          ..lineTo(cx + 36, cy + 26)
          ..lineTo(cx + 28, cy - 14)
          ..lineTo(cx + 10, cy - 32)
          ..lineTo(cx - 10, cy - 32)
          ..lineTo(cx - 28, cy - 14)
          ..lineTo(cx - 36, cy + 26)
          ..lineTo(cx - 12, cy + 16)
          ..close();
      } else if (spec.role == EnemyRole.carrier || spec.role == EnemyRole.battleship) {
        // Massive Twin-Hull Armored Capital Ship
        hull
          ..moveTo(cx - 34, cy - 30)
          ..lineTo(cx + 34, cy - 30)
          ..lineTo(cx + 38, cy + 8)
          ..lineTo(cx + 20, cy + 36)
          ..lineTo(cx + 8, cy + 24)
          ..lineTo(cx - 8, cy + 24)
          ..lineTo(cx - 20, cy + 36)
          ..lineTo(cx - 38, cy + 8)
          ..close();
      } else if (spec.role == EnemyRole.shieldGen || spec.role == EnemyRole.repairShip) {
        // Hexagonal support saucer chassis
        for (var k = 0; k < 6; k++) {
          final a = k * (math.pi / 3.0) - math.pi * 0.5;
          final px = cx + math.cos(a) * 32.0;
          final py = cy + math.sin(a) * 32.0;
          if (k == 0) {
            hull.moveTo(px, py);
          } else {
            hull.lineTo(px, py);
          }
        }
        hull.close();
      } else {
        // Aggressive forward-pointing alien fighter / striker / stealth blade
        hull
          ..moveTo(cx, cy + 38)
          ..lineTo(cx + 14, cy + 6)
          ..lineTo(cx + 36, cy - 10)
          ..lineTo(cx + 26, cy - 28)
          ..lineTo(cx + 10, cy - 18)
          ..lineTo(cx, cy - 32)
          ..lineTo(cx - 10, cy - 18)
          ..lineTo(cx - 26, cy - 28)
          ..lineTo(cx - 36, cy - 10)
          ..lineTo(cx - 14, cy + 6)
          ..close();
      }

      c.drawPath(
        hull,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(cx - 36, cy - 32),
            const Offset(cx + 36, cy + 36),
            [hi, mid, dark],
            const [0.0, 0.45, 1.0],
          ),
      );
      c.drawPath(
        hull,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xCC020617),
      );

      // Glowing Alien Energy Core / Sensor Visor
      c.drawCircle(
        const Offset(cx, cy + 2),
        11.0,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(cx - 2, cy),
            12.0,
            [Colors.white, spec.accentColor, spec.accentColor.withValues(alpha: 0.2)],
            const [0.0, 0.45, 1.0],
          ),
      );
      // Glowing Wing Accent Vents
      for (final s in const [-1.0, 1.0]) {
        c.drawLine(
          Offset(cx + s * 14, cy - 10),
          Offset(cx + s * 26, cy + 4),
          Paint()
            ..color = spec.accentColor.withValues(alpha: 0.85)
            ..strokeWidth = 3.2
            ..strokeCap = StrokeCap.round,
        );
      }

      final pic = rec.endRecording();
      final img = pic.toImageSync(96, 96);
      pic.dispose();
      _enemySprites[spec.id] = img;
      return img;
    } catch (_) {
      return null;
    }
  }

  /// Pre-renders rocky, icy, volcanic, or metallic-mine environmental hazards.
  ui.Image? obtainHazardSprite(int style) {
    final ex = _hazardSprites[style];
    if (ex != null) return ex;

    try {
      const sz = 64.0;
      const cx = sz * 0.5;
      const cy = sz * 0.5;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);

      if (style == 3) {
        // Spiked Space Proximity Mine
        final spikeP = Paint()
          ..color = const Color(0xFF475569)
          ..strokeWidth = 4.0
          ..strokeCap = StrokeCap.round;
        for (var k = 0; k < 8; k++) {
          final a = k * (math.pi / 4.0);
          c.drawLine(
            Offset(cx + math.cos(a) * 14, cy + math.sin(a) * 14),
            Offset(cx + math.cos(a) * 28, cy + math.sin(a) * 28),
            spikeP,
          );
        }
        c.drawCircle(
          const Offset(cx, cy),
          19,
          Paint()
            ..shader = ui.Gradient.radial(
              const Offset(cx - 5, cy - 5),
              22,
              [const Color(0xFF94A3B8), const Color(0xFF334155), const Color(0xFF0F172A)],
              const [0.0, 0.55, 1.0],
            ),
        );
        c.drawCircle(const Offset(cx, cy), 6.5, Paint()..color = const Color(0xFFEF4444));
        c.drawCircle(const Offset(cx - 1.5, cy - 1.5), 2.2, Paint()..color = const Color(0xFFFFF59D));
      } else {
        // Faceted 3D Cratered Asteroid / Ice Crystal / Magma Rock
        final base = style == 1
            ? const Color(0xFF7DD3FC)
            : (style == 2
                ? const Color(0xFF7C2D12)
                : (style == 4 ? const Color(0xFF64748B) : const Color(0xFF78716C)));
        final hi = Color.lerp(base, Colors.white, style == 1 ? 0.55 : 0.30)!;
        final dark = Color.lerp(base, const Color(0xFF090D16), 0.62)!;

        final poly = Path();
        const radii = [25.0, 22.0, 27.0, 21.0, 26.0, 23.0, 25.0, 20.0, 24.0];
        for (var k = 0; k < radii.length; k++) {
          final a = k * (math.pi * 2 / radii.length);
          final px = cx + math.cos(a) * radii[k];
          final py = cy + math.sin(a) * radii[k];
          if (k == 0) {
            poly.moveTo(px, py);
          } else {
            poly.lineTo(px, py);
          }
        }
        poly.close();
        c.drawPath(
          poly,
          Paint()
            ..shader = ui.Gradient.radial(
              const Offset(cx - 8, cy - 8),
              32,
              [hi, base, dark],
              const [0.0, 0.45, 1.0],
            ),
        );
        // Surface craters or magma glow veins
        if (style == 2) {
          c.drawLine(
            const Offset(cx - 12, cy - 6),
            const Offset(cx + 10, cy + 8),
            Paint()
              ..color = const Color(0xFFF97316)
              ..strokeWidth = 2.6,
          );
          c.drawLine(
            const Offset(cx - 10, cy - 5),
            const Offset(cx + 8, cy + 7),
            Paint()
              ..color = const Color(0xFFFEF08A)
              ..strokeWidth = 1.0,
          );
        } else {
          final crP = Paint()..color = dark.withValues(alpha: 0.55);
          c.drawCircle(const Offset(cx - 7, cy - 4), 5.0, crP);
          c.drawCircle(const Offset(cx + 8, cy + 6), 4.0, crP);
          c.drawCircle(const Offset(cx + 4, cy - 10), 3.0, crP);
        }
      }

      final pic = rec.endRecording();
      final img = pic.toImageSync(64, 64);
      pic.dispose();
      _hazardSprites[style] = img;
      return img;
    } catch (_) {
      return null;
    }
  }
}

/// High-performance 2.5D Space Combat CustomPainter supporting responsive
/// portrait and landscape layouts.
class SpaceCombatPainter extends CustomPainter {
  SpaceCombatPainter({
    required this.engine,
    required this.cache,
    required this.showPerfOverlay,
    required this.fps,
    required this.frameMs,
    required super.repaint,
  });

  final SpaceCombatEngine engine;
  final SpaceVisualCache cache;
  final bool showPerfOverlay;
  final double fps;
  final double frameMs;

  @override
  void paint(Canvas canvas, Size size) {
    final reg = engine.mission.region;

    // Outer ambient cosmic matte for ultra-wide landscape displays
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [reg.bgTop, reg.bgBottom],
        ),
    );

    final scale = math.min(
      size.width / SpaceCombatEngine.worldW,
      size.height / SpaceCombatEngine.worldH,
    );
    final viewW = SpaceCombatEngine.worldW * scale;
    final viewH = SpaceCombatEngine.worldH * scale;
    final offX = (size.width - viewW) * 0.5;
    final offY = (size.height - viewH) * 0.5;

    canvas.save();
    canvas.translate(offX + engine.shakeX * scale, offY + engine.shakeY * scale);
    canvas.scale(scale, scale);
    canvas.clipRect(const Rect.fromLTWH(0, 0, SpaceCombatEngine.worldW, SpaceCombatEngine.worldH));

    // 1. Cached Multi-Layer Cosmic Region Backdrop (Nebulas, Galaxy, Planet)
    canvas.drawPicture(cache.obtainRegionBackdrop(reg));

    // 2. 3-Layer Parallax Scrolling Starfield & Cosmic Dust
    _drawParallaxStars(canvas, reg);

    // 3. Destructible Environmental Hazards (Asteroids, Mines, Ice, Magma)
    _drawHazards(canvas);

    // 4. Collectibles & Glowing 3D Power-Up Orbs
    _drawPickups(canvas);

    // 5. Enemy Ships (Metallic & Bio-Mechanical Hulls + Shields + HP Bars)
    _drawEnemies(canvas);

    // 6. Multi-Phase Capital Boss Ship + Destructible Turrets + Warning Banner
    if (engine.bossActive || engine.bossDying) {
      _drawBoss(canvas);
    }

    // 7. Beams, Chain Lightning, Orbital Strikes & Support Tethers
    _drawBeams(canvas);

    // 8. Companion Drones & Defensive Turrets
    _drawDrones(canvas);

    // 9. Player Spacecraft (2.5D Banking Hull + Thrusters + Energy Shield)
    if (!engine.defeated) {
      _drawPlayer(canvas);
    }

    // 10. Player & Enemy Projectiles with Glowing Motion Trails
    _drawBullets(canvas);

    // 11. Shockwave Rings & Realistic Debris / Sparks / Explosion Smoke
    _drawRings(canvas);
    _drawParticles(canvas);

    // 12. Subtle Tactical Viewport Border
    canvas.drawRect(
      const Rect.fromLTWH(0.8, 0.8, SpaceCombatEngine.worldW - 1.6, SpaceCombatEngine.worldH - 1.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = reg.atmosphereColor.withValues(alpha: 0.28),
    );

    canvas.restore();

    if (showPerfOverlay) {
      _drawPerfOverlay(canvas);
    }
  }

  void _drawParallaxStars(Canvas canvas, SpaceRegionSpec reg) {
    final p = Paint();
    final starCount = engine.graphicsQuality == 'low' ? 32 : 76;
    for (var i = 0; i < starCount; i++) {
      final layer = i % 3; // 0=far, 1=mid, 2=near fast
      final speed = layer == 0 ? 0.35 : (layer == 1 ? 0.85 : 1.75);
      final x = ((i * 197 + layer * 83) % 416) + 2.0;
      final y = ((i * 311 + engine.scrollOffset * speed) % SpaceCombatEngine.worldH);
      final rad = layer == 0 ? 0.7 : (layer == 1 ? 1.15 : 1.75);
      final twinkle = 0.65 + 0.35 * math.sin(engine.elapsedSec * (2.5 + layer) + i);
      p.color = (layer == 2 ? reg.atmosphereColor : Colors.white)
          .withValues(alpha: (0.28 + layer * 0.22) * twinkle);
      if (layer == 2) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, y - 4.5),
          p..strokeWidth = 1.2,
        );
      } else {
        canvas.drawCircle(Offset(x, y), rad, p);
      }
    }
  }

  void _drawHazards(Canvas canvas) {
    final imgP = Paint()..filterQuality = FilterQuality.low;
    const src = Rect.fromLTWH(0, 0, 64, 64);
    for (var i = 0; i < SpaceCombatEngine.maxHazards; i++) {
      if (engine.hzActive[i] == 0) continue;
      final r = engine.hzRadius[i];
      final sp = cache.obtainHazardSprite(engine.hzStyle[i]);
      canvas.save();
      canvas.translate(engine.hzX[i], engine.hzY[i]);
      canvas.rotate(engine.hzAngle[i]);
      if (sp != null) {
        canvas.drawImageRect(sp, src, Rect.fromLTRB(-r * 1.25, -r * 1.25, r * 1.25, r * 1.25), imgP);
      } else {
        canvas.drawCircle(Offset.zero, r, Paint()..color = const Color(0xFF78716C));
      }
      if (engine.hzFlash[i] > 0.05) {
        canvas.drawCircle(
          Offset.zero,
          r,
          Paint()..color = Colors.white.withValues(alpha: engine.hzFlash[i] * 0.6),
        );
      }
      canvas.restore();
    }
  }

  void _drawPickups(Canvas canvas) {
    final pulse = 0.88 + 0.12 * math.sin(engine.elapsedSec * 7.5);
    for (var i = 0; i < SpaceCombatEngine.maxPickups; i++) {
      if (engine.pkActive[i] == 0) continue;
      final x = engine.pkX[i];
      final y = engine.pkY[i];
      final k = engine.pkKind[i];

      if (k == 3) {
        final sub = engine.pkSubId[i] % SpacePowerUpId.count;
        final col = SpacePowerUpId.colors[sub];
        // Outer glow halo
        canvas.drawCircle(
          Offset(x, y),
          15.5 * pulse,
          Paint()..color = col.withValues(alpha: 0.28),
        );
        // 3D glossy orb
        canvas.drawCircle(
          Offset(x, y),
          11.2,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(x - 3, y - 3),
              14,
              [Colors.white, col, Color.lerp(col, Colors.black, 0.55)!],
              const [0.0, 0.45, 1.0],
            ),
        );
        canvas.drawCircle(
          Offset(x, y),
          11.2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = Colors.white.withValues(alpha: 0.8),
        );
        final tp = cache.obtainTag(SpacePowerUpId.tags[sub]);
        tp.paint(canvas, Offset(x - tp.width * 0.5, y - tp.height * 0.5));
      } else {
        // Credits (gold), Crystal (cyan), Rare Core (magenta)
        final col = k == 0
            ? const Color(0xFFFACC15)
            : (k == 1 ? const Color(0xFF38BDF8) : const Color(0xFFE879F9));
        final d = k == 2 ? 7.5 : 5.8;
        final gem = Path()
          ..moveTo(x, y - d)
          ..lineTo(x + d * 0.8, y)
          ..lineTo(x, y + d)
          ..lineTo(x - d * 0.8, y)
          ..close();
        canvas.drawCircle(Offset(x, y), d * 1.5, Paint()..color = col.withValues(alpha: 0.24));
        canvas.drawPath(gem, Paint()..color = col);
        canvas.drawCircle(Offset(x - 1, y - 1.5), d * 0.26, Paint()..color = Colors.white);
      }
    }
  }

  void _drawEnemies(Canvas canvas) {
    final imgP = Paint()..filterQuality = FilterQuality.low;
    const src = Rect.fromLTWH(0, 0, 96, 96);

    for (var i = 0; i < SpaceCombatEngine.maxEnemies; i++) {
      if (engine.enActive[i] == 0) continue;
      final spec = EnemySpec.catalog[engine.enSpecId[i]];
      final ex = engine.enX[i];
      final ey = engine.enY[i];
      final r = spec.radius;
      final alpha = (1.0 - engine.enCloak[i]).clamp(0.18, 1.0);

      // Engine thruster glow behind enemy
      canvas.drawCircle(
        Offset(ex, ey - r * 0.9),
        r * 0.45,
        Paint()..color = spec.accentColor.withValues(alpha: 0.45 * alpha),
      );

      final sp = cache.obtainEnemySprite(spec);
      if (sp != null) {
        imgP.color = Colors.white.withValues(alpha: alpha);
        canvas.drawImageRect(
          sp,
          src,
          Rect.fromCenter(center: Offset(ex, ey), width: r * 2.5, height: r * 2.5),
          imgP,
        );
      } else {
        canvas.drawCircle(Offset(ex, ey), r, Paint()..color = spec.hullColor);
      }

      // Hit flash overlay
      if (engine.enFlash[i] > 0.05) {
        canvas.drawCircle(
          Offset(ex, ey),
          r * 0.95,
          Paint()..color = Colors.white.withValues(alpha: engine.enFlash[i] * 0.55),
        );
      }

      // EMP stun electric ring
      if (engine.enEmpStun[i] > 0) {
        canvas.drawCircle(
          Offset(ex, ey),
          r + 4.0,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = const Color(0xCC818CF8),
        );
      }

      // Enemy Energy Shield Bubble
      if (engine.enShield[i] > 0) {
        canvas.drawCircle(
          Offset(ex, ey),
          r + 4.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..color = const Color(0xAA38BDF8),
        );
      }

      // Compact HP Bar for damaged / heavy enemies
      if (engine.enHp[i] < engine.enMaxHp[i] || r >= 20) {
        final bw = r * 1.9;
        final frac = (engine.enHp[i] / math.max(1.0, engine.enMaxHp[i])).clamp(0.0, 1.0);
        canvas.drawRect(
          Rect.fromLTWH(ex - bw * 0.5, ey - r - 8, bw, 3.0),
          Paint()..color = const Color(0xAA020617),
        );
        canvas.drawRect(
          Rect.fromLTWH(ex - bw * 0.5, ey - r - 8, bw * frac, 3.0),
          Paint()..color = frac > 0.45 ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
        );
      }
    }
  }

  void _drawBoss(Canvas canvas) {
    final spec = engine.mission.bossSpec ?? BossSpec.resolve(1);
    final bx = engine.bossX;
    final by = engine.bossY;

    // 1. Massive Armored Dreadnought Hull
    final hi = Color.lerp(spec.hullColor, Colors.white, 0.32)!;
    final dark = Color.lerp(spec.hullColor, const Color(0xFF020617), 0.58)!;

    // Twin Rear Capital Thrusters
    final flk = 0.8 + 0.25 * math.sin(engine.elapsedSec * 24.0);
    for (final sx in const [-28.0, 0.0, 28.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(bx + sx, by - 42), width: 16, height: 22 * flk),
        Paint()..color = spec.accentColor.withValues(alpha: 0.55),
      );
    }

    final hull = Path()
      ..moveTo(bx, by + 44)
      ..lineTo(bx + 26, by + 28)
      ..lineTo(bx + 76, by + 16)
      ..lineTo(bx + 84, by - 16)
      ..lineTo(bx + 46, by - 38)
      ..lineTo(bx - 46, by - 38)
      ..lineTo(bx - 84, by - 16)
      ..lineTo(bx - 76, by + 16)
      ..lineTo(bx - 26, by + 28)
      ..close();

    canvas.drawPath(
      hull,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(bx - 84, by - 38),
          Offset(bx + 84, by + 44),
          [hi, spec.hullColor, dark],
          const [0.0, 0.45, 1.0],
        ),
    );
    canvas.drawPath(
      hull,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = spec.accentColor.withValues(alpha: 0.72),
    );

    // 2. Destructible Left & Right Wing Turrets
    _drawBossTurret(canvas, bx - 52, by + 10, engine.bossLeftTurretHp, engine.bossTurretMaxHp, spec.accentColor);
    _drawBossTurret(canvas, bx + 52, by + 10, engine.bossRightTurretHp, engine.bossTurretMaxHp, spec.accentColor);

    // 3. Exposed Glowing Central Weak-Point Core (pulses brighter in Phase 2/3!)
    final pulse = 0.85 + 0.2 * math.sin(engine.elapsedSec * (5.0 + engine.bossPhase * 3.0));
    final coreCol = engine.bossPhase == 3 ? const Color(0xFFEF4444) : spec.accentColor;
    canvas.drawCircle(
      Offset(bx, by + 4),
      20.0 * pulse,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(bx, by + 4),
          20.0 * pulse,
          [Colors.white, coreCol, coreCol.withValues(alpha: 0.0)],
          const [0.0, 0.48, 1.0],
        ),
    );

    // 4. Defensive Boss Energy Shield Dome
    if (engine.bossShield > 0) {
      final shAlpha = (0.38 + engine.bossShieldFlash * 0.45).clamp(0.0, 0.9);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(bx, by), width: 176, height: 96),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..color = const Color(0xFF38BDF8).withValues(alpha: shAlpha),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(bx, by), width: 172, height: 92),
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: shAlpha * 0.14),
      );
    }

    if (engine.bossFlash > 0.05) {
      canvas.drawPath(
        hull,
        Paint()..color = Colors.white.withValues(alpha: engine.bossFlash * 0.35),
      );
    }

    // 5. Boss Tactical Health & Shield Bar at Top of Arena
    const barW = 280.0;
    const barX = (SpaceCombatEngine.worldW - barW) * 0.5;
    const barY = 12.0;
    final hpFrac = (engine.bossHp / math.max(1.0, engine.bossMaxHp)).clamp(0.0, 1.0);
    final shFrac = (engine.bossShield / math.max(1.0, engine.bossMaxShield)).clamp(0.0, 1.0);

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(barX, barY, barW, 10), const Radius.circular(5)),
      Paint()..color = const Color(0xCC020617),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(barX + 1, barY + 1, (barW - 2) * hpFrac, 8), const Radius.circular(4)),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(barX, barY),
          const Offset(barX + barW, barY),
          const [Color(0xFFEF4444), Color(0xFFF97316), Color(0xFFFACC15)],
          const [0.0, 0.55, 1.0],
        ),
    );
    if (shFrac > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(barX + 1, barY + 11.5, (barW - 2) * shFrac, 3.5), const Radius.circular(2)),
        Paint()..color = const Color(0xFF38BDF8),
      );
    }

    // Cinematic Entrance Warning Strip
    if (engine.bossEntranceTimer > 0) {
      final blink = (math.sin(engine.elapsedSec * 14.0) * 0.5 + 0.5);
      canvas.drawRect(
        const Rect.fromLTWH(0, 290, SpaceCombatEngine.worldW, 44),
        Paint()..color = const Color(0xFFDC2626).withValues(alpha: 0.25 + blink * 0.35),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '⚠ BOSS DETECTED · ${spec.nameEn.toUpperCase()} ⚠',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.75 + blink * 0.25),
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: SpaceCombatEngine.worldW - 20);
      tp.paint(canvas, Offset((SpaceCombatEngine.worldW - tp.width) * 0.5, 304));
    }
  }

  void _drawBossTurret(Canvas canvas, double tx, double ty, double hp, double maxHp, Color accent) {
    if (hp <= 0) {
      // Destroyed smoking crater
      canvas.drawCircle(Offset(tx, ty), 10, Paint()..color = const Color(0xFF090D16));
      return;
    }
    canvas.drawCircle(
      Offset(tx, ty),
      12.5,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(tx - 3, ty - 3),
          14,
          [const Color(0xFFCBD5E1), const Color(0xFF475569), const Color(0xFF0F172A)],
          const [0.0, 0.5, 1.0],
        ),
    );
    canvas.drawCircle(Offset(tx, ty), 5.0, Paint()..color = accent);
    final frac = (hp / math.max(1.0, maxHp)).clamp(0.0, 1.0);
    canvas.drawRect(Rect.fromLTWH(tx - 11, ty - 18, 22 * frac, 2.6), Paint()..color = const Color(0xFFFACC15));
  }

  void _drawDrones(Canvas canvas) {
    final total = engine.activeDroneCount;
    if (total <= 0) return;
    for (var i = 0; i < total; i++) {
      final pos = engine.dronePosition(i, total);
      canvas.drawCircle(Offset(pos.$1, pos.$2), 10, Paint()..color = const Color(0x3334D399));
      canvas.drawCircle(
        Offset(pos.$1, pos.$2),
        6.0,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(pos.$1 - 1.5, pos.$2 - 1.5),
            7,
            [Colors.white, const Color(0xFF34D399), const Color(0xFF065F46)],
            const [0.0, 0.5, 1.0],
          ),
      );
    }
  }

  void _drawPlayer(Canvas canvas) {
    final px = engine.playerX;
    final py = engine.playerY;
    final ship = engine.ship;
    final sp = cache.obtainPlayerShipSprite(ship, engine.shipUpgradeLvl);
    final cloakAlpha = engine.playerCloakTimer > 0 ? 0.36 : 1.0;

    // 1. Animated Flickering Plasma Thruster Plumes (Additive Glow!)
    final flk = 0.85 + 0.32 * math.sin(engine.elapsedSec * 36.0);
    final plumeH = 26.0 * flk;
    for (final side in const [-1.0, 1.0]) {
      final tx = px + side * 7.5;
      final ty = py + 19.0;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(tx, ty + plumeH * 0.4), width: 10.5, height: plumeH),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(
            Offset(tx, ty),
            plumeH * 0.75,
            [
              Colors.white.withValues(alpha: 0.9 * cloakAlpha),
              ship.thrusterColor.withValues(alpha: 0.75 * cloakAlpha),
              Colors.transparent,
            ],
            const [0.0, 0.45, 1.0],
          ),
      );
    }

    // 2. 2.5D Banking Spacecraft Sprite
    canvas.save();
    canvas.translate(px, py);
    canvas.rotate(engine.playerTilt * 0.14);
    canvas.scale(1.0 - engine.playerTilt.abs() * 0.14, 1.0);
    if (sp != null) {
      canvas.drawImageRect(
        sp,
        const Rect.fromLTWH(0, 0, 128, 128),
        const Rect.fromLTWH(-32, -32, 64, 64),
        Paint()
          ..filterQuality = FilterQuality.low
          ..color = Colors.white.withValues(alpha: cloakAlpha),
      );
    } else {
      canvas.drawCircle(Offset.zero, 16, Paint()..color = ship.hullPrimary);
    }
    canvas.restore();

    // 3. Hexagonal Energy Shield Dome (when hit or invincible)
    final inv = engine.powerTimers[SpacePowerUpId.invincibility] > 0;
    if (engine.playerShieldHitTimer > 0.02 || inv) {
      final alpha = inv ? 0.65 : engine.playerShieldHitTimer * 0.85;
      final col = inv ? const Color(0xFFFACC15) : const Color(0xFF38BDF8);
      canvas.drawCircle(
        Offset(px, py),
        31.0,
        Paint()..color = col.withValues(alpha: alpha * 0.18),
      );
      canvas.drawCircle(
        Offset(px, py),
        31.0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = col.withValues(alpha: alpha),
      );
    }
  }

  void _drawBullets(Canvas canvas) {
    final glowP = Paint()..strokeCap = StrokeCap.round;
    final coreP = Paint()
      ..color = Colors.white
      ..strokeCap = StrokeCap.round;

    // Player Projectiles
    for (var i = 0; i < SpaceCombatEngine.maxPlayerBullets; i++) {
      if (engine.pbActive[i] == 0) continue;
      final x = engine.pbX[i];
      final y = engine.pbY[i];
      final r = engine.pbRadius[i];
      final k = engine.pbKind[i];
      final col = Color(engine.pbColor[i]);

      if (k == 2) {
        // High-Velocity Piercing Railgun Slug
        glowP
          ..color = col.withValues(alpha: 0.72)
          ..strokeWidth = 6.0;
        canvas.drawLine(Offset(x, y - 14), Offset(x, y + 18), glowP);
        canvas.drawLine(Offset(x, y - 12), Offset(x, y + 16), coreP..strokeWidth = 2.2);
      } else if (k == 1) {
        // Homing Missile with Fiery Tail
        final ang = math.atan2(engine.pbVy[i], engine.pbVx[i]);
        final tx = x - math.cos(ang) * 14.0;
        final ty = y - math.sin(ang) * 14.0;
        canvas.drawLine(Offset(x, y), Offset(tx, ty), glowP..color = const Color(0xBBF97316)..strokeWidth = 4.2);
        canvas.drawCircle(Offset(x, y), 3.6, Paint()..color = const Color(0xFFE2E8F0));
        canvas.drawCircle(Offset(x, y), 1.8, Paint()..color = const Color(0xFFEF4444));
      } else if (k == 5) {
        // Gravity Singularity Orb
        canvas.drawCircle(Offset(x, y), r * 2.2, Paint()..color = col.withValues(alpha: 0.25));
        canvas.drawCircle(Offset(x, y), r, Paint()..color = const Color(0xFF090418));
        canvas.drawCircle(Offset(x, y), r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.8..color = col);
      } else {
        // Plasma / Kinetic / Explosive Bolt with Luminous Trail
        final tx = x - engine.pbVx[i] * 0.018;
        final ty = y - engine.pbVy[i] * 0.018;
        canvas.drawLine(Offset(x, y), Offset(tx, ty), glowP..color = col.withValues(alpha: 0.55)..strokeWidth = r * 1.9);
        canvas.drawLine(Offset(x, y), Offset(tx, ty), coreP..strokeWidth = r * 0.72);
      }
    }

    // Enemy Projectiles
    for (var i = 0; i < SpaceCombatEngine.maxEnemyBullets; i++) {
      if (engine.ebActive[i] == 0) continue;
      final x = engine.ebX[i];
      final y = engine.ebY[i];
      final r = engine.ebRadius[i];
      final col = Color(engine.ebColor[i]);
      canvas.drawCircle(Offset(x, y), r * 1.8, Paint()..color = col.withValues(alpha: 0.34));
      canvas.drawCircle(Offset(x, y), r, Paint()..color = col);
      canvas.drawCircle(Offset(x, y), r * 0.45, Paint()..color = Colors.white);
    }
  }

  void _drawBeams(Canvas canvas) {
    final p = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < SpaceCombatEngine.maxBeams; i++) {
      final l = engine.bmLife[i];
      if (l <= 0) continue;
      final frac = (l / math.max(0.01, engine.bmMaxLife[i])).clamp(0.0, 1.0);
      final col = Color(engine.bmColor[i]);
      final k = engine.bmKind[i];
      final x1 = engine.bmX1[i];
      final y1 = engine.bmY1[i];
      final x2 = engine.bmX2[i];
      final y2 = engine.bmY2[i];

      if (k == 1) {
        // Jagged Branching Chain Lightning Arc!
        final path = Path()..moveTo(x1, y1);
        const segs = 5;
        for (var s = 1; s < segs; s++) {
          final t = s / segs;
          final jx = math.sin(engine.elapsedSec * 60 + s * 3.1 + i) * 11.0;
          path.lineTo(x1 + (x2 - x1) * t + jx, y1 + (y2 - y1) * t);
        }
        path.lineTo(x2, y2);
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = engine.bmWidth[i] * 2.4 * frac
            ..color = col.withValues(alpha: frac * 0.45),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = engine.bmWidth[i] * frac
            ..color = Colors.white.withValues(alpha: frac),
        );
      } else {
        // Volumetric Laser Beam / Orbital Strike Pillar / Support Link
        final w = engine.bmWidth[i] * frac;
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p..color = col.withValues(alpha: frac * 0.35)..strokeWidth = w * 2.4);
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p..color = col.withValues(alpha: frac * 0.85)..strokeWidth = w);
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p..color = Colors.white.withValues(alpha: frac)..strokeWidth = w * 0.4);
      }
    }
  }

  void _drawRings(Canvas canvas) {
    final p = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < SpaceCombatEngine.maxRings; i++) {
      final l = engine.rgLife[i];
      if (l <= 0) continue;
      final frac = (l / 0.36).clamp(0.0, 1.0);
      final col = Color(engine.rgColor[i]);
      canvas.drawCircle(
        Offset(engine.rgX[i], engine.rgY[i]),
        engine.rgRad[i],
        p..color = col.withValues(alpha: frac * 0.6)..strokeWidth = 4.2 * frac,
      );
      canvas.drawCircle(
        Offset(engine.rgX[i], engine.rgY[i]),
        engine.rgRad[i],
        p..color = Colors.white.withValues(alpha: frac * 0.8)..strokeWidth = 1.5 * frac,
      );
    }
  }

  void _drawParticles(Canvas canvas) {
    final fillP = Paint()..style = PaintingStyle.fill;
    final lineP = Paint()..strokeCap = StrokeCap.round;

    for (var i = 0; i < SpaceCombatEngine.maxParticles; i++) {
      final l = engine.ptLife[i];
      if (l <= 0) continue;
      final frac = (l / math.max(0.01, engine.ptMaxLife[i])).clamp(0.0, 1.0);
      final k = engine.ptKind[i];
      final x = engine.ptX[i];
      final y = engine.ptY[i];
      final col = Color(engine.ptColor[i]);

      if (k == 1) {
        lineP
          ..color = col.withValues(alpha: frac)
          ..strokeWidth = math.max(1.0, engine.ptSize[i] * frac);
        canvas.drawLine(Offset(x, y), Offset(x - engine.ptVx[i] * 0.022, y - engine.ptVy[i] * 0.022), lineP);
      } else if (k == 2 || k == 3) {
        final rad = engine.ptSize[i] * (k == 2 ? (1.45 - frac * 0.55) : frac);
        fillP.color = col.withValues(alpha: frac * (k == 2 ? 0.34 : 0.65));
        canvas.drawCircle(Offset(x, y), rad, fillP);
      } else {
        // Tumbling metallic hull debris shard
        final sz = engine.ptSize[i] * (0.45 + frac * 0.55);
        final ca = math.cos(engine.ptAngle[i]);
        final sa = math.sin(engine.ptAngle[i]);
        final hw = sz * 0.75;
        final hh = sz * 0.42;
        final path = Path()
          ..moveTo(x + (-hw * ca - -hh * sa), y + (-hw * sa + -hh * ca))
          ..lineTo(x + (hw * ca - -hh * sa), y + (hw * sa + -hh * ca))
          ..lineTo(x + (hw * ca - hh * sa), y + (hw * sa + hh * ca))
          ..lineTo(x + (-hw * ca - hh * sa), y + (-hw * sa + hh * ca))
          ..close();
        fillP.color = col.withValues(alpha: frac);
        canvas.drawPath(path, fillP);
      }
    }
  }

  void _drawPerfOverlay(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(8, 8, 178, 70), const Radius.circular(10)),
      Paint()..color = const Color(0xCC040812),
    );
    final txt =
        'FPS: ${fps.toStringAsFixed(1)} (${frameMs.toStringAsFixed(1)}ms)\n'
        'Physics: ${engine.lastPhysicsMs.toStringAsFixed(2)}ms · Q:${engine.graphicsQuality}\n'
        'Enemies: ${engine.activeEnemies} · Bullets: ${engine.activePlayerBullets + engine.activeEnemyBullets}\n'
        'Particles: ${engine.activeParticles} · Wave: ${engine.currentWave}';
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
  bool shouldRepaint(covariant SpaceCombatPainter oldDelegate) => true;
}
