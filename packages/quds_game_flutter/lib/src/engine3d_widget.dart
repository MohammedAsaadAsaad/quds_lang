import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'quds_texture_cache.dart';

/// Pure-Dart 60fps interactive 3D viewport for [QudsGame3DSceneOutput] emitted
/// by `quds:engine3d`.
///
/// Features LookAt perspective camera, Sutherland-Hodgman near-plane clipping,
/// elevation-layered ground sorting, automatic subdivision for elongated boxes,
/// hemisphere + key/fill + Fresnel rim lighting, procedural perspective surface
/// materials (`wood`, `felt`, `metal`, `glossy`, `grass`, `asphalt`, `stone`,
/// `marble`, `glass`, `neon`, `matte`), real UV-mapped image textures, dual-layer
/// contact & directional shadows, realistic specular spheres, particles,
/// billboards, HUD overlays, and normalized `[-1, 1]` touch/mouse pointer streaming.
class QudsGame3DCanvas extends StatefulWidget {
  const QudsGame3DCanvas({
    super.key,
    required this.scene,
    this.onPointerEvent,
    this.height,
  });

  final QudsGame3DSceneOutput scene;
  final void Function(Map<String, Object?> pointerState)? onPointerEvent;
  final double? height;

  @override
  State<QudsGame3DCanvas> createState() => _QudsGame3DCanvasState();
}

class _QudsGame3DCanvasState extends State<QudsGame3DCanvas> {
  double _lastX = 0.0;
  double _lastY = 0.0;
  double _tapX = 0.0;
  double _tapY = 0.0;
  int _taps = 0;

  void _emitPointer(Offset local, Size size,
      {required bool down, bool isTap = false}) {
    final cb = widget.onPointerEvent;
    if (cb == null || size.width <= 1 || size.height <= 1) return;
    final nx = ((local.dx / size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ny = (1.0 - (local.dy / size.height) * 2.0).clamp(-1.0, 1.0);
    final vx = (nx - _lastX) * 60.0;
    final vy = (ny - _lastY) * 60.0;
    _lastX = nx;
    _lastY = ny;
    if (isTap) {
      _tapX = nx;
      _tapY = ny;
      _taps++;
    }
    cb({
      'x': nx,
      'y': ny,
      'down': down,
      'tapX': _tapX,
      'tapY': _tapY,
      'taps': _taps,
      'vx': vx,
      'vy': vy,
      'active': true,
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(
            constraints.maxWidth.isFinite ? constraints.maxWidth : 400,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 320,
          );
          return Listener(
            key: const Key('quds_game3d_canvas'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) =>
                _emitPointer(e.localPosition, size, down: true, isTap: true),
            onPointerMove: (e) =>
                _emitPointer(e.localPosition, size, down: true),
            onPointerUp: (e) =>
                _emitPointer(e.localPosition, size, down: false),
            onPointerCancel: (e) =>
                _emitPointer(e.localPosition, size, down: false),
            child: ClipRect(
              child: CustomPaint(
                size: size,
                painter: _QudsGame3DPainter(
                  widget.scene,
                  textureVersion: QudsTextureCache.instance.version,
                  onTextureDecoded: () {
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _V3 {
  const _V3(this.x, this.y, this.z);
  final double x, y, z;

  _V3 operator +(_V3 o) => _V3(x + o.x, y + o.y, z + o.z);
  _V3 operator -(_V3 o) => _V3(x - o.x, y - o.y, z - o.z);
  _V3 operator *(double s) => _V3(x * s, y * s, z * s);

  double dot(_V3 o) => x * o.x + y * o.y + z * o.z;
  _V3 cross(_V3 o) => _V3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );
  double get len => math.sqrt(x * x + y * y + z * z);
  _V3 normalized() {
    final l = len;
    if (l < 1e-8) return const _V3(0, 1, 0);
    return _V3(x / l, y / l, z / l);
  }
}

class _Face3D {
  const _Face3D(
    this.verts,
    this.color, {
    this.emissive = 0.0,
    this.wireframe = false,
    this.doubleSided = false,
    this.opacity = 1.0,
    this.edgeColor,
    this.material = 'matte',
    this.roughness = 0.45,
    this.metallic = 0.0,
    this.planeY = 0.0,
    this.seed = 0,
    this.hasExplicitGrid = false,
    this.seamless = false,
    this.texture,
    this.uvScale = 1.0,
    this.vertexNormals,
  });
  final List<_V3> verts;
  final Color color;
  final double emissive;
  final bool wireframe;
  final bool doubleSided;
  final double opacity;
  final Color? edgeColor;
  final String material;
  final double roughness;
  final double metallic;
  final double planeY;
  final int seed;
  final bool hasExplicitGrid;
  final bool seamless;
  final String? texture;
  final double uvScale;
  final List<_V3>? vertexNormals;
}

class _DrawPoly {
  const _DrawPoly({
    required this.points,
    required this.depth,
    required this.fillColor,
    this.vertexColors,
    this.gradLight,
    this.gradDark,
    this.strokeColor,
    this.strokeWidth = 0.65,
    this.wireframe = false,
    this.material = 'matte',
    this.roughness = 0.45,
    this.metallic = 0.0,
    this.fogFactor = 0.0,
    this.planeY = 0.0,
    this.seed = 0,
    this.isUpFacing = false,
    this.texture,
    this.uvs,
    this.lightTint,
    this.sphereCenter,
    this.sphereRadius = 0.0,
    this.sphereHighlight,
    this.sphereShade,
    this.sphereBounce,
    this.sphereLightOffset = const Offset(-0.32, -0.34),
    this.sphereSpecAlpha = 0.80,
    this.isEightBall = false,
    this.spriteCenter,
    this.spriteWidth = 0.0,
    this.spriteHeight = 0.0,
    this.spriteRoll = 0.0,
    this.spriteOpacity = 1.0,
    this.spriteGlowColor,
    this.spriteTintColor,
    this.spriteFogColor,
    this.spriteThrusterColor,
    this.spriteThrusterPower = 0.0,
    this.spriteThrusterSpread = 0.08,
    this.spriteThrusterY = 0.29,
    this.spriteThrusterRadius = 0.046,
  });
  final List<Offset> points;
  final double depth;
  final Color fillColor;
  final List<Color>? vertexColors;
  final Color? gradLight;
  final Color? gradDark;
  final Color? strokeColor;
  final double strokeWidth;
  final bool wireframe;
  final String material;
  final double roughness;
  final double metallic;
  final double fogFactor;
  final double planeY;
  final int seed;
  final bool isUpFacing;
  final String? texture;
  final List<Offset>? uvs;
  final Color? lightTint;
  final Offset? sphereCenter;
  final double sphereRadius;
  final Color? sphereHighlight;
  final Color? sphereShade;
  final Color? sphereBounce;
  final Offset sphereLightOffset;
  final double sphereSpecAlpha;
  final bool isEightBall;
  final Offset? spriteCenter;
  final double spriteWidth;
  final double spriteHeight;
  final double spriteRoll;
  final double spriteOpacity;
  final Color? spriteGlowColor;
  final Color? spriteTintColor;
  final Color? spriteFogColor;
  final Color? spriteThrusterColor;
  final double spriteThrusterPower;
  final double spriteThrusterSpread;
  final double spriteThrusterY;
  final double spriteThrusterRadius;
}

class _DrawLine {
  const _DrawLine(
    this.a,
    this.b,
    this.depth,
    this.color,
    this.width, {
    this.planeY = 0.0,
  });
  final Offset a;
  final Offset b;
  final double depth;
  final Color color;
  final double width;
  final double planeY;
}

class _DrawParticle {
  const _DrawParticle(this.pos, this.depth, this.radius, this.color, this.glow);
  final Offset pos;
  final double depth;
  final double radius;
  final Color color;
  final bool glow;
}

class _GroundLayer {
  _GroundLayer(this.planeY);
  final double planeY;
  final List<_DrawPoly> polys = [];
  final List<_DrawLine> lines = [];
}

class _QudsGame3DPainter extends CustomPainter {
  _QudsGame3DPainter(
    this.scene, {
    this.textureVersion = 0,
    this.onTextureDecoded,
  });

  final QudsGame3DSceneOutput scene;
  final int textureVersion;
  final VoidCallback? onTextureDecoded;

  static Color _parseHex(String? raw,
      [Color fallback = const Color(0xFF38BDF8)]) {
    if (raw == null || raw.isEmpty) return fallback;
    var s = raw.trim();
    if (s.startsWith('#')) s = s.substring(1);
    if (s.length == 6) {
      final v = int.tryParse(s, radix: 16);
      if (v != null) return Color(0xFF000000 | v);
    } else if (s.length == 8) {
      final v = int.tryParse(s, radix: 16);
      if (v != null) {
        final rrggbb = v >> 8;
        final aa = v & 0xFF;
        return Color((aa << 24) | rrggbb);
      }
    }
    return fallback;
  }

  static Color _blendFog(Color c, Color fog, double t) {
    final f = t.clamp(0.0, 1.0);
    if (f <= 0.001) return c;
    return Color.lerp(c, fog, f) ?? c;
  }

  /// Resolves explicit or semantically inferred material shader for realistic
  /// rendering even on scenes that did not specify `material:` explicitly.
  static String _resolveMaterial(QudsMesh3D m) {
    final raw = m.material.trim().toLowerCase();
    if (raw.isNotEmpty && raw != 'auto') return raw;
    if (m.opacity < 0.85) return 'glass';
    if (m.emissive >= 0.55 || m.glow) return 'neon';
    if (m.metallic >= 0.45) return 'metal';

    final id = m.id.toLowerCase();
    if (id.contains('felt') || id.contains('cloth') || id.contains('cush')) {
      return 'felt';
    }
    if (id.contains('rail') ||
        id.contains('wood') ||
        id.contains('lane') ||
        id.contains('cue') ||
        id.contains('plank') ||
        id.contains('deck') ||
        id.contains('board')) {
      return 'wood';
    }
    if (id.contains('brass') ||
        id.contains('sight') ||
        id.contains('gold') ||
        id.contains('chrome') ||
        id.contains('metal') ||
        id.contains('steel') ||
        id.contains('cannon') ||
        id.contains('barrel') ||
        id.contains('turret') ||
        id.contains('bumper') ||
        m.kind == 'ring') {
      return 'metal';
    }
    if (id.contains('grass') ||
        id.contains('fairway') ||
        id.contains('green') ||
        id.contains('turf') ||
        id.contains('lawn')) {
      return 'grass';
    }
    if (id.contains('road') ||
        id.contains('track') ||
        id.contains('asphalt') ||
        id.contains('street') ||
        id.contains('highway')) {
      return 'asphalt';
    }
    if (id.contains('marble')) return 'marble';
    if (id.contains('stone') ||
        id.contains('rock') ||
        id.contains('canyon') ||
        id.contains('cliff') ||
        id.contains('brick') ||
        id.contains('pillar')) {
      return 'stone';
    }
    if (id.contains('glass') ||
        id.contains('ice') ||
        id.contains('water') ||
        id.contains('window')) {
      return 'glass';
    }
    if (m.kind == 'sphere' ||
        m.kind == 'car' ||
        id.contains('pin') ||
        id.contains('ball')) {
      return 'glossy';
    }

    // Heuristic color fallback for warm mahogany/oak woods
    final col = _parseHex(m.color);
    final r = col.r, g = col.g, b = col.b;
    if (r > 0.25 && r < 0.72 && g > 0.10 && g < r * 0.72 && b < g * 0.72) {
      return 'wood';
    }
    return 'matte';
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 2) return;
    final w = size.width;
    final h = size.height;

    // 1. Sky Dome Gradient (always explicit colorStops for safe Release builds)
    final skyList = scene.skyColors.length >= 2
        ? [
            for (final hex in scene.skyColors)
              _parseHex(hex, const Color(0xFF0B1730))
          ]
        : const [Color(0xFF030712), Color(0xFF0B1730), Color(0xFF172E56)];
    final skyStops = List<double>.generate(
      skyList.length,
      (i) => i / (skyList.length - 1),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          Offset(0, h),
          skyList,
          skyStops,
        ),
    );

    // Determine dominant top surface color & elevation for realistic ground bounce light & shadows
    var primarySurfaceY = 0.0;
    var primaryBounceColor = const Color(0xFF1E293B);
    var hasElevatedSurface = false;
    for (final m in scene.meshes) {
      if (m.kind == 'plane') {
        if (!hasElevatedSurface || m.y >= primarySurfaceY) {
          primarySurfaceY = m.y;
          primaryBounceColor = _parseHex(m.color, primaryBounceColor);
          hasElevatedSurface = true;
        }
      } else if (m.kind == 'cylinder' &&
          m.sx >= 3.0 &&
          m.sy <= 1.2 &&
          m.rx.abs() < 0.05 &&
          m.rz.abs() < 0.05) {
        final topY = m.y + m.sy * 0.5;
        if (!hasElevatedSurface || topY >= primarySurfaceY) {
          primarySurfaceY = topY;
          primaryBounceColor = _parseHex(m.color, primaryBounceColor);
          hasElevatedSurface = true;
        }
      }
    }

    // 2. Camera Basis (Right-Handed LookAt: +X right, +Y up, +Z forward)
    final cam = scene.camera;
    var camPos = _V3(cam.x, cam.y, cam.z);
    var camTarget = _V3(cam.tx, cam.ty, cam.tz);
    if (scene.cameraShake > 0.001) {
      final t = scene.animation?.time ?? 0.0;
      final amp = scene.cameraShake.clamp(0.0, 2.0) * 0.28;
      final jx = math.sin(t * 73.0 + 1.1) * amp;
      final jy = math.cos(t * 89.0 + 2.7) * amp * 0.75;
      final jz = math.sin(t * 61.0 + 0.4) * amp * 0.45;
      camPos = _V3(camPos.x + jx, camPos.y + jy, camPos.z + jz);
      camTarget = _V3(
        camTarget.x + jx * 0.45,
        camTarget.y + jy * 0.45,
        camTarget.z,
      );
    }
    var forward = (camTarget - camPos).normalized();
    var upHint = _V3(cam.ux, cam.uy, cam.uz).normalized();
    var right = upHint.cross(forward);
    if (right.len < 1e-5) {
      right = const _V3(1, 0, 0);
    } else {
      right = right.normalized();
    }
    final camUp = forward.cross(right).normalized();

    final fovRad = cam.fov.clamp(25.0, 110.0) * math.pi / 180.0;
    final focal = (h * 0.5) / math.tan(fovRad * 0.5);
    final near = cam.near.clamp(0.05, 4.0);
    final far = cam.far.clamp(25.0, 600.0);
    final cxScreen = w * 0.5;
    final cyScreen = h * 0.5;

    // Atmospheric horizon glow band + distant sun/nebula bloom
    final horizonY = (cyScreen +
            (forward.y /
                    math.max(
                        0.25,
                        math.sqrt(forward.x * forward.x +
                            forward.z * forward.z +
                            0.01))) *
                focal *
                0.45)
        .clamp(h * 0.15, h * 0.85);
    final fogColor = _parseHex(scene.fogColor, skyList.last);
    final skyLuminance = skyList.first.computeLuminance();
    final animT = scene.animation?.time ?? 0.0;
    canvas.drawRect(
      Rect.fromLTWH(0, horizonY - 56, w, 112),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, horizonY - 56),
          Offset(0, horizonY + 56),
          [
            fogColor.withValues(alpha: 0.0),
            fogColor.withValues(alpha: 0.42),
            fogColor.withValues(alpha: 0.0),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );

    // Rich distant starfield + aurora ribbon in night/space skies OR layered sunlit clouds in daytime skies
    if (skyLuminance < 0.18) {
      // Soft atmospheric aurora/nebula ribbon across upper sky
      final nebulaColor = Color.lerp(skyList.last, fogColor, 0.45) ?? fogColor;
      final nebulaCenter = Offset(
        w * (0.52 + math.sin(animT * 0.12) * 0.08),
        horizonY * 0.42,
      );
      canvas.drawOval(
        Rect.fromCenter(
            center: nebulaCenter, width: w * 1.15, height: h * 0.24),
        Paint()
          ..shader = ui.Gradient.radial(
            nebulaCenter,
            w * 0.58,
            [
              nebulaColor.withValues(alpha: 0.22),
              nebulaColor.withValues(alpha: 0.06),
              nebulaColor.withValues(alpha: 0.0),
            ],
            const [0.0, 0.55, 1.0],
          ),
      );
      for (var i = 0; i < 42; i++) {
        final sx = ((i * 97 + 19) % 100) * 0.01 * w;
        final sy = ((i * 53 + 7) % 44) * 0.01 * h;
        final twinkle =
            0.45 + 0.55 * (0.5 + 0.5 * math.sin(animT * 2.4 + i * 1.7));
        final r = (i % 5 == 0) ? 1.65 : ((i % 3 == 0) ? 1.2 : 0.78);
        canvas.drawCircle(
          Offset(sx, sy),
          r,
          Paint()
            ..color = const Color(0xFFE2E8F0)
                .withValues(alpha: 0.28 + 0.48 * twinkle),
        );
      }
    } else {
      // Warm solar atmospheric bloom near horizon
      final sunCenter = Offset(w * 0.68, horizonY * 0.64);
      canvas.drawCircle(
        sunCenter,
        w * 0.34,
        Paint()
          ..shader = ui.Gradient.radial(
            sunCenter,
            w * 0.34,
            [
              const Color(0x55FFFBEB),
              skyList.last.withValues(alpha: 0.18),
              const Color(0x00FFFBEB),
            ],
            const [0.0, 0.45, 1.0],
          ),
      );
      final drift = (animT * 9.0) % (w + 180.0);
      final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.32);
      for (var i = 0; i < 7; i++) {
        final cx = ((i * 187.0 + drift) % (w + 180.0)) - 90.0;
        final cy = h * (0.08 + (i % 4) * 0.062);
        final s = 17.0 + (i % 3) * 8.0;
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, cy), width: s * 3.6, height: s),
          cloudPaint,
        );
        canvas.drawCircle(
            Offset(cx - s * 0.72, cy - s * 0.25), s * 0.64, cloudPaint);
        canvas.drawCircle(
            Offset(cx + s * 0.48, cy - s * 0.32), s * 0.74, cloudPaint);
      }
    }

    // Two parallax distant mountain/skyline silhouette ridges along the horizon
    if (hasElevatedSurface) {
      final parallaxBase = -camPos.x * 2.2;
      for (var layer = 0; layer < 2; layer++) {
        final ridgePath = Path()..moveTo(-20, horizonY + 14);
        final steps = 14;
        final stepW = (w + 40) / steps;
        final shift = parallaxBase * (layer == 0 ? 0.45 : 0.9);
        final maxPeak = layer == 0 ? h * 0.085 : h * 0.052;
        for (var i = 0; i <= steps; i++) {
          final rx = -20 + i * stepW;
          final phase =
              i * (layer == 0 ? 1.35 : 2.1) + layer * 4.2 + shift * 0.015;
          final ridgeH = maxPeak *
              (0.28 +
                  0.44 * (0.5 + 0.5 * math.sin(phase)) +
                  0.28 * (0.5 + 0.5 * math.cos(phase * 1.9 + 0.7)));
          ridgePath.lineTo(rx, horizonY - ridgeH + layer * 5.0);
        }
        ridgePath
          ..lineTo(w + 20, horizonY + 14)
          ..close();
        final ridgeCol = Color.lerp(
          fogColor,
          skyList.first,
          layer == 0 ? 0.42 : 0.62,
        )!;
        canvas.drawPath(
          ridgePath,
          Paint()..color = ridgeCol.withValues(alpha: layer == 0 ? 0.52 : 0.72),
        );
      }
    }

    _V3 toCam(_V3 p) {
      final d = p - camPos;
      return _V3(d.dot(right), d.dot(camUp), d.dot(forward));
    }

    Offset project(_V3 c) {
      final invZ = focal / c.z;
      return Offset(cxScreen + c.x * invZ, cyScreen - c.y * invZ);
    }

    final sunDir = _V3(scene.sunX, scene.sunY, scene.sunZ).normalized();
    final sunCol = _parseHex(scene.sunColor, const Color(0xFFFFFBEB));
    final skyTint = skyList.first;
    final fogNear = scene.fogNear;
    final fogSpan = math.max(4.0, scene.fogFar - scene.fogNear);

    // Layer ground planes strictly by elevation (planeY) so upper surfaces
    // (tables, lanes, rings) NEVER suffer depth-bleed from lower hall floors!
    final groundLayers = <int, _GroundLayer>{};
    _GroundLayer layerForY(double y) {
      final key = (y * 100.0).round();
      return groundLayers.putIfAbsent(key, () => _GroundLayer(y));
    }

    final polys = <_DrawPoly>[];
    final shadowPolys = <_DrawPoly>[];
    final glowHalos = <_DrawParticle>[];

    // Helper: clip polygon against near plane (z >= near)
    List<_V3> clipNear(List<_V3> pts) {
      if (pts.isEmpty) return const [];
      final out = <_V3>[];
      for (var i = 0; i < pts.length; i++) {
        final a = pts[i];
        final b = pts[(i + 1) % pts.length];
        final aIn = a.z >= near;
        final bIn = b.z >= near;
        if (aIn) out.add(a);
        if (aIn != bIn) {
          final dz = b.z - a.z;
          if (dz.abs() > 1e-6) {
            final t = (near - a.z) / dz;
            out.add(_V3(
              a.x + (b.x - a.x) * t,
              a.y + (b.y - a.y) * t,
              near,
            ));
          }
        }
      }
      return out;
    }

    void addGridLine(
      _V3 wa,
      _V3 wb,
      Color baseColor,
      double width,
      double planeY,
    ) {
      var a = toCam(wa);
      var b = toCam(wb);
      if (a.z < near && b.z < near) return;
      if (a.z > far && b.z > far) return;
      if (a.z < near) {
        final t = (near - a.z) / (b.z - a.z);
        a = _V3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, near);
      } else if (b.z < near) {
        final t = (near - b.z) / (a.z - b.z);
        b = _V3(b.x + (a.x - b.x) * t, b.y + (a.y - b.y) * t, near);
      }
      final depth = (a.z + b.z) * 0.5;
      final fogT = ((depth - fogNear) / fogSpan).clamp(0.0, 1.0);
      if (fogT > 0.96) return;
      final pa = project(a);
      final pb = project(b);
      if (!pa.dx.isFinite ||
          !pa.dy.isFinite ||
          !pb.dx.isFinite ||
          !pb.dy.isFinite) {
        return;
      }
      layerForY(planeY).lines.add(_DrawLine(
            pa,
            pb,
            depth,
            _blendFog(baseColor, fogColor, fogT),
            width,
            planeY: planeY,
          ));
    }

    void submitFace(_Face3D face, {bool isGround = false}) {
      if (face.verts.length < 3) return;
      var cx = 0.0, cy = 0.0, cz = 0.0;
      for (final v in face.verts) {
        cx += v.x;
        cy += v.y;
        cz += v.z;
      }
      final invN = 1.0 / face.verts.length;
      final center = _V3(cx * invN, cy * invN, cz * invN);
      final e1 = face.verts[1] - face.verts[0];
      final e2 = face.verts[2] - face.verts[0];
      var normal = e1.cross(e2).normalized();
      final toEye = (camPos - center).normalized();
      final facing = normal.dot(toEye);
      if (!face.doubleSided && !face.wireframe && facing < -0.02) {
        return; // Backface cull
      }
      if (facing < 0) {
        normal = normal * -1.0;
      }

      // Transform & near-clip (with UV interpolation when face carries a real image texture)
      final camVerts = [for (final v in face.verts) toCam(v)];
      var allBehind = true;
      var allTooFar = true;
      for (final cv in camVerts) {
        if (cv.z >= near) allBehind = false;
        if (cv.z <= far) allTooFar = false;
      }
      if (allBehind || allTooFar) return;

      final List<_V3> clipped;
      List<Offset>? clippedUvs;
      if (face.texture != null) {
        final s = face.uvScale;
        final baseUvs = camVerts.length == 4
            ? <Offset>[
                const Offset(0.0, 0.0),
                Offset(s, 0.0),
                Offset(s, s),
                Offset(0.0, s),
              ]
            : camVerts.length == 3
                ? <Offset>[
                    const Offset(0.0, 0.0),
                    Offset(s, 0.0),
                    Offset(s * 0.5, s),
                  ]
                : List<Offset>.generate(camVerts.length, (i) {
                    final ang = (2 * math.pi * i) / camVerts.length;
                    return Offset(
                      (0.5 + 0.5 * math.cos(ang)) * s,
                      (0.5 + 0.5 * math.sin(ang)) * s,
                    );
                  });
        final outV = <_V3>[];
        final outU = <Offset>[];
        for (var i = 0; i < camVerts.length; i++) {
          final a = camVerts[i];
          final b = camVerts[(i + 1) % camVerts.length];
          final ua = baseUvs[i];
          final ub = baseUvs[(i + 1) % baseUvs.length];
          final aIn = a.z >= near;
          final bIn = b.z >= near;
          if (aIn) {
            outV.add(a);
            outU.add(ua);
          }
          if (aIn != bIn) {
            final dz = b.z - a.z;
            if (dz.abs() > 1e-6) {
              final t = (near - a.z) / dz;
              outV.add(_V3(
                a.x + (b.x - a.x) * t,
                a.y + (b.y - a.y) * t,
                near,
              ));
              outU.add(Offset(
                ua.dx + (ub.dx - ua.dx) * t,
                ua.dy + (ub.dy - ua.dy) * t,
              ));
            }
          }
        }
        clipped = outV;
        clippedUvs = outU;
      } else {
        clipped = clipNear(camVerts);
      }
      if (clipped.length < 3) return;

      var depthSum = 0.0;
      final projected = <Offset>[];
      var minX = double.infinity, maxX = -double.infinity;
      var minY = double.infinity, maxY = -double.infinity;
      for (final cv in clipped) {
        depthSum += cv.z;
        final p = project(cv);
        if (!p.dx.isFinite || !p.dy.isFinite) return;
        projected.add(p);
        if (p.dx < minX) minX = p.dx;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dy > maxY) maxY = p.dy;
      }
      if (maxX < -60 || minX > w + 60 || maxY < -60 || minY > h + 60) return;

      final depth = depthSum / clipped.length;

      // Physically Inspired Hemisphere + Key Sun + Point Lights + Roughness Specular + Rim Fresnel
      final mat = face.material;
      final effRoughness = switch (mat) {
        'metal' => math.min(face.roughness, 0.22),
        'glossy' || 'glass' => math.min(face.roughness, 0.16),
        'wood' => math.min(face.roughness, 0.36),
        'marble' => math.min(face.roughness, 0.24),
        'felt' ||
        'grass' ||
        'asphalt' ||
        'stone' =>
          math.max(face.roughness, 0.75),
        _ => face.roughness,
      };
      final effMetallic =
          mat == 'metal' ? math.max(0.75, face.metallic) : face.metallic;

      final hemiT = (normal.y * 0.5 + 0.5).clamp(0.0, 1.0);
      final hemiR = skyTint.r * 0.22 * hemiT +
          primaryBounceColor.r * 0.20 * (1.0 - hemiT);
      final hemiG = skyTint.g * 0.22 * hemiT +
          primaryBounceColor.g * 0.20 * (1.0 - hemiT);
      final hemiB = skyTint.b * 0.22 * hemiT +
          primaryBounceColor.b * 0.20 * (1.0 - hemiT);

      final nDotL = math.max(0.0, normal.dot(sunDir));
      final halfVec = (sunDir + toEye).normalized();
      final shininess = (4.0 + (1.0 - effRoughness) * 76.0);
      final specStrength = (1.0 - effRoughness) * (0.38 + effMetallic * 0.45);
      final spec =
          math.pow(math.max(0.0, normal.dot(halfVec)), shininess).toDouble() *
              specStrength;

      // Subtle Fresnel rim lift on grazing angles for realism
      final ndv = math.max(0.0, normal.dot(toEye));
      final fresnel =
          math.pow(1.0 - ndv, 3.0).toDouble() * (0.14 + effMetallic * 0.22);

      var lr = scene.ambient * 0.85 +
          hemiR +
          nDotL * 0.72 * sunCol.r +
          face.emissive * 0.90;
      var lg = scene.ambient * 0.85 +
          hemiG +
          nDotL * 0.72 * sunCol.g +
          face.emissive * 0.90;
      var lb = scene.ambient * 0.85 +
          hemiB +
          nDotL * 0.72 * sunCol.b +
          face.emissive * 0.90;

      // Point lights (e.g., overhead championship table lamps, street lamps)
      for (final light in scene.lights) {
        final lVec =
            _V3(light.x - center.x, light.y - center.y, light.z - center.z);
        final dist = lVec.len;
        if (dist < light.radius && dist > 1e-4) {
          final atten = 1.0 - dist / light.radius;
          final falloff = atten * atten * light.intensity;
          final lDir = lVec * (1.0 / dist);
          final ld = math.max(0.18, normal.dot(lDir));
          final lc = _parseHex(light.color);
          lr += lc.r * ld * falloff * 0.65;
          lg += lc.g * ld * falloff * 0.65;
          lb += lc.b * ld * falloff * 0.65;
        }
      }

      // Metallic surfaces tint their specular reflection by base albedo
      final specR =
          spec * (1.0 - effMetallic) + spec * effMetallic * face.color.r;
      final specG =
          spec * (1.0 - effMetallic) + spec * effMetallic * face.color.g;
      final specB =
          spec * (1.0 - effMetallic) + spec * effMetallic * face.color.b;

      final r = ((face.color.r * lr + specR + fresnel * 0.45) * 255.0)
          .round()
          .clamp(0, 255);
      final g = ((face.color.g * lg + specG + fresnel * 0.45) * 255.0)
          .round()
          .clamp(0, 255);
      final b = ((face.color.b * lb + specB + fresnel * 0.50) * 255.0)
          .round()
          .clamp(0, 255);
      final a = (face.opacity * 255.0).round().clamp(0, 255);
      final lit = Color.fromARGB(a, r, g, b);

      final fogT = ((depth - fogNear) / fogSpan).clamp(0.0, 1.0);
      final shaded = _blendFog(lit, fogColor, fogT);

      List<Color>? vertexColors;
      final vNorms = face.vertexNormals;
      if (!face.wireframe &&
          face.texture == null &&
          vNorms != null &&
          vNorms.length == projected.length &&
          projected.length >= 3) {
        vertexColors = List<Color>.generate(vNorms.length, (vi) {
          var vn = vNorms[vi];
          if (face.doubleSided && vn.dot(toEye) < 0) {
            vn = vn * -1.0;
          }
          final vHemiT = (vn.y * 0.5 + 0.5).clamp(0.0, 1.0);
          final vHemiR = skyTint.r * 0.22 * vHemiT +
              primaryBounceColor.r * 0.20 * (1.0 - vHemiT);
          final vHemiG = skyTint.g * 0.22 * vHemiT +
              primaryBounceColor.g * 0.20 * (1.0 - vHemiT);
          final vHemiB = skyTint.b * 0.22 * vHemiT +
              primaryBounceColor.b * 0.20 * (1.0 - vHemiT);
          final vNdotL = math.max(0.0, vn.dot(sunDir));
          final vSpec =
              math.pow(math.max(0.0, vn.dot(halfVec)), shininess).toDouble() *
                  specStrength;
          final vNdv = math.max(0.0, vn.dot(toEye));
          final vFres = math.pow(1.0 - vNdv, 3.0).toDouble() *
              (0.14 + effMetallic * 0.22);
          var vlr = scene.ambient * 0.85 +
              vHemiR +
              vNdotL * 0.72 * sunCol.r +
              face.emissive * 0.90;
          var vlg = scene.ambient * 0.85 +
              vHemiG +
              vNdotL * 0.72 * sunCol.g +
              face.emissive * 0.90;
          var vlb = scene.ambient * 0.85 +
              vHemiB +
              vNdotL * 0.72 * sunCol.b +
              face.emissive * 0.90;
          for (final light in scene.lights) {
            final lVec =
                _V3(light.x - center.x, light.y - center.y, light.z - center.z);
            final dist = lVec.len;
            if (dist < light.radius && dist > 1e-4) {
              final atten = 1.0 - dist / light.radius;
              final falloff = atten * atten * light.intensity;
              final lDir = lVec * (1.0 / dist);
              final ld = math.max(0.18, vn.dot(lDir));
              final lc = _parseHex(light.color);
              vlr += lc.r * ld * falloff * 0.65;
              vlg += lc.g * ld * falloff * 0.65;
              vlb += lc.b * ld * falloff * 0.65;
            }
          }
          final vSpecR =
              vSpec * (1.0 - effMetallic) + vSpec * effMetallic * face.color.r;
          final vSpecG =
              vSpec * (1.0 - effMetallic) + vSpec * effMetallic * face.color.g;
          final vSpecB =
              vSpec * (1.0 - effMetallic) + vSpec * effMetallic * face.color.b;
          final vr = ((face.color.r * vlr + vSpecR + vFres * 0.45) * 255.0)
              .round()
              .clamp(0, 255);
          final vg = ((face.color.g * vlg + vSpecG + vFres * 0.45) * 255.0)
              .round()
              .clamp(0, 255);
          final vb = ((face.color.b * vlb + vSpecB + vFres * 0.50) * 255.0)
              .round()
              .clamp(0, 255);
          return _blendFog(Color.fromARGB(a, vr, vg, vb), fogColor, fogT);
        });
      }

      // Neutral white-balanced lighting modulation color for image-textured faces
      final Color? lightTint = face.texture != null
          ? _blendFog(
              Color.fromARGB(
                a,
                ((lr + spec * 0.45) * 255.0).round().clamp(45, 255),
                ((lg + spec * 0.45) * 255.0).round().clamp(45, 255),
                ((lb + spec * 0.45) * 255.0).round().clamp(45, 255),
              ),
              fogColor,
              fogT,
            )
          : null;

      // Compute directional light-to-shadow gradient colors for organic depth
      final gradAmp = (isGround || face.seamless || vertexColors != null)
          ? 0.0
          : switch (mat) {
              'metal' => 0.24,
              'wood' => 0.16,
              'glossy' || 'glass' => 0.20,
              'felt' => 0.08,
              'grass' || 'stone' || 'marble' => 0.12,
              _ => 0.11,
            };
      final gradLight = gradAmp > 0.0
          ? Color.lerp(shaded, sunCol, gradAmp * (1.0 - fogT * 0.7))
          : null;
      final gradDark = gradAmp > 0.0
          ? Color.lerp(
              shaded, Colors.black, (gradAmp * 1.15) * (1.0 - fogT * 0.6))
          : null;

      // Subtle realistic bevel edge ONLY where helpful (no dark outlines on curved shapes!)
      Color? edgeCol;
      var edgeW = face.wireframe ? 1.3 : 0.6;
      if (face.wireframe) {
        edgeCol = shaded;
      } else if (face.hasExplicitGrid && face.edgeColor != null) {
        edgeCol = _blendFog(face.edgeColor!, fogColor, fogT);
      } else if (vertexColors != null) {
        edgeCol = null;
      } else if (isGround || face.seamless) {
        edgeCol = face.texture != null ? null : shaded;
        edgeW = 0.75;
      } else {
        if (mat == 'glass' || mat == 'neon') {
          edgeCol = Color.lerp(shaded, Colors.white, 0.35)
              ?.withValues(alpha: (0.45 * face.opacity).clamp(0.0, 0.6));
        } else if (normal.y > 0.65) {
          edgeCol = Colors.white.withValues(alpha: 0.10 * (1.0 - fogT));
        } else {
          edgeCol = Colors.black.withValues(alpha: 0.14 * (1.0 - fogT));
        }
      }

      final drawPoly = _DrawPoly(
        points: projected,
        depth: depth,
        fillColor: shaded,
        vertexColors: vertexColors,
        gradLight: gradLight,
        gradDark: gradDark,
        strokeColor: edgeCol,
        strokeWidth: edgeW,
        wireframe: face.wireframe,
        material: mat,
        roughness: effRoughness,
        metallic: effMetallic,
        fogFactor: fogT,
        planeY: face.planeY,
        seed: face.seed,
        isUpFacing: normal.y > 0.65,
        texture: face.texture,
        uvs: clippedUvs,
        lightTint: lightTint,
      );
      if (isGround) {
        layerForY(face.planeY).polys.add(drawPoly);
      } else {
        polys.add(drawPoly);
      }
    }

    // 3. Process All Meshes
    for (var mi = 0; mi < scene.meshes.length; mi++) {
      final m = scene.meshes[mi];
      final mat = _resolveMaterial(m);

      if (m.kind == 'plane') {
        _emitPlane(
          m,
          mat,
          (f) => submitFace(f, isGround: true),
          addGridLine,
        );
        continue;
      }

      // Dual-layer realistic shadows: Soft Contact AO + Directional Projected Shadow
      final shadowY = primarySurfaceY + 0.014;
      final heightAboveSurface = m.y - primarySurfaceY;
      if (m.castShadow && heightAboveSurface > 0.02) {
        final shadowScale =
            (1.0 - (heightAboveSurface * 0.045)).clamp(0.32, 1.0);
        final baseRx =
            m.kind == 'sphere' ? m.sx * 1.05 : math.max(0.32, m.sx * 0.54);
        final baseRz =
            m.kind == 'sphere' ? m.sz * 1.05 : math.max(0.32, m.sz * 0.54);

        // Directional offset opposite sun
        final sunInvY = 1.0 / math.max(0.35, sunDir.y);
        final offX =
            (-sunDir.x * sunInvY * heightAboveSurface * 0.55).clamp(-2.0, 2.0);
        final offZ =
            (-sunDir.z * sunInvY * heightAboveSurface * 0.55).clamp(-2.0, 2.0);

        void emitShadowEllipse(
          double sx,
          double sz,
          double ox,
          double oz,
          double alpha,
          double depthBias,
        ) {
          final shadowPts = <_V3>[];
          for (var i = 0; i < 10; i++) {
            final ang = i * math.pi * 0.2;
            shadowPts.add(toCam(_V3(
              m.x + ox + math.cos(ang) * sx,
              shadowY,
              m.z + oz + math.sin(ang) * sz,
            )));
          }
          final clipped = clipNear(shadowPts);
          if (clipped.length < 3) return;
          var dSum = 0.0;
          final pts = <Offset>[];
          for (final cv in clipped) {
            dSum += cv.z;
            final p = project(cv);
            if (!p.dx.isFinite || !p.dy.isFinite) return;
            pts.add(p);
          }
          final depth = dSum / clipped.length;
          final fogT = ((depth - fogNear) / fogSpan).clamp(0.0, 1.0);
          if (fogT >= 0.92) return;
          shadowPolys.add(_DrawPoly(
            points: pts,
            depth: depth + depthBias,
            fillColor: Colors.black.withValues(
              alpha: (alpha * (1.0 - fogT)).clamp(0.0, 0.62),
            ),
          ));
        }

        // Soft directional cast shadow
        emitShadowEllipse(
          baseRx * 1.16 * shadowScale,
          baseRz * 1.16 * shadowScale,
          offX,
          offZ,
          0.26 * shadowScale,
          0.08,
        );
        // Tight dark Contact AO directly under resting/low objects (anchors spheres onto felt!)
        if (heightAboveSurface < 1.6) {
          final aoStrength = (1.0 - heightAboveSurface / 1.6).clamp(0.0, 1.0);
          emitShadowEllipse(
            baseRx * 0.84,
            baseRz * 0.84,
            offX * 0.18,
            offZ * 0.18,
            0.44 * aoStrength,
            0.04,
          );
        }
      }

      // Optional emissive/neon glow halo behind glowing meshes
      if (m.glow) {
        final c = toCam(_V3(m.x, m.y, m.z));
        if (c.z >= near && c.z <= far) {
          final p = project(c);
          final rad =
              (math.max(m.sx, math.max(m.sy, m.sz)) * 1.15 * focal / c.z)
                  .clamp(10.0, 140.0);
          if (p.dx.isFinite && p.dy.isFinite) {
            glowHalos.add(_DrawParticle(
              p,
              c.z + 0.5,
              rad,
              _parseHex(m.color),
              true,
            ));
          }
        }
      }

      // Render uniform non-wireframe spheres as realistic glossy 3D spheres
      if (m.kind == 'sphere' &&
          !m.wireframe &&
          (m.sx - m.sy).abs() < 0.05 &&
          (m.sx - m.sz).abs() < 0.05) {
        final c = toCam(_V3(m.x, m.y, m.z));
        if (c.z >= near && c.z <= far) {
          final centerPx = project(c);
          final rPx = m.sx * focal / c.z;
          if (centerPx.dx.isFinite &&
              centerPx.dy.isFinite &&
              rPx >= 1.2 &&
              centerPx.dx + rPx >= -24 &&
              centerPx.dx - rPx <= w + 24 &&
              centerPx.dy + rPx >= -24 &&
              centerPx.dy - rPx <= h + 24) {
            final fogT = ((c.z - fogNear) / fogSpan).clamp(0.0, 1.0);
            var baseCol = _parseHex(m.color);
            var pr = 0.0, pg = 0.0, pb = 0.0;
            for (final lt in scene.lights) {
              final d = _V3(lt.x - m.x, lt.y - m.y, lt.z - m.z).len;
              if (d < lt.radius) {
                final att = (1.0 - d / lt.radius) * lt.intensity * 0.42;
                final lc = _parseHex(lt.color);
                pr += (lc.r * 255.0) * att;
                pg += (lc.g * 255.0) * att;
                pb += (lc.b * 255.0) * att;
              }
            }
            if (pr > 0.1 || pg > 0.1 || pb > 0.1) {
              baseCol = Color.fromARGB(
                (baseCol.a * 255.0).round().clamp(0, 255),
                ((baseCol.r * 255.0) + pr * 0.25).round().clamp(0, 255),
                ((baseCol.g * 255.0) + pg * 0.25).round().clamp(0, 255),
                ((baseCol.b * 255.0) + pb * 0.25).round().clamp(0, 255),
              );
            }
            final foggedBase =
                Color.lerp(baseCol, fogColor, fogT * 0.65) ?? baseCol;
            final hiCol = Color.lerp(
                  foggedBase,
                  sunCol,
                  (0.62 + m.emissive * 0.24).clamp(0.0, 0.92),
                ) ??
                Colors.white;
            final shadeCol = Color.lerp(
                  foggedBase,
                  Colors.black,
                  (0.62 - m.emissive * 0.34).clamp(0.10, 0.72),
                ) ??
                Colors.black;
            final bounceCol = Color.lerp(
                  shadeCol,
                  primaryBounceColor,
                  0.42,
                ) ??
                shadeCol;

            var lx = sunDir.dot(right).clamp(-0.52, 0.52);
            var ly = (-sunDir.dot(camUp)).clamp(-0.52, 0.52);
            if (lx * lx + ly * ly < 0.05) {
              lx = -0.32;
              ly = -0.36;
            }
            polys.add(_DrawPoly(
              points: const [],
              depth: c.z,
              fillColor: foggedBase.withValues(alpha: m.opacity),
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic,
              fogFactor: fogT,
              texture: m.texture,
              sphereCenter: centerPx,
              sphereRadius: rPx,
              sphereHighlight: hiCol.withValues(alpha: m.opacity),
              sphereShade: shadeCol.withValues(alpha: m.opacity),
              sphereBounce: bounceCol.withValues(alpha: m.opacity),
              sphereLightOffset: Offset(lx, ly),
              sphereSpecAlpha:
                  (0.88 * (1.0 - fogT * 0.7) * m.opacity).clamp(0.0, 0.94),
              isEightBall: m.id == 'b8' || m.id == 'ball_8',
            ));
          }
        }
        continue;
      }

      final isPlatformCylinder = m.kind == 'cylinder' &&
          m.sx >= 3.0 &&
          m.sy <= 1.2 &&
          m.rx.abs() < 0.05 &&
          m.rz.abs() < 0.05;
      final isFloorDecal = !m.castShadow &&
          ((m.kind == 'cylinder' &&
                  m.sy <= 0.16 &&
                  m.y <= primarySurfaceY + 0.18) ||
              (m.kind == 'box' &&
                  m.sy <= 0.06 &&
                  m.y <= primarySurfaceY + 0.10) ||
              (m.kind == 'ring' &&
                  (m.rx.abs() - 1.5708).abs() < 0.25 &&
                  m.y <= primarySurfaceY + 0.20));
      final faces = _buildMeshFaces(m, mat, mi);
      for (final f in faces) {
        submitFace(f, isGround: isPlatformCylinder || isFloorDecal);
      }
    }

    // 3b. Project 3D Image Sprites (photorealistic RGBA PNG assets with shadows & Z-sorting)
    for (final sp in scene.sprites) {
      final c = toCam(_V3(sp.x, sp.y, sp.z));
      if (c.z < near || c.z > far) continue;
      final fogT = ((c.z - fogNear) / fogSpan).clamp(0.0, 1.0);
      if (fogT >= 0.985) continue;
      final centerPx = project(c);
      if (!centerPx.dx.isFinite || !centerPx.dy.isFinite) continue;
      final pxW = (sp.width * focal / c.z).clamp(3.0, w * 1.4);
      final pxH = (sp.height * focal / c.z).clamp(3.0, h * 1.4);

      if (sp.castShadow && sp.y > primarySurfaceY + 0.04) {
        final elev = (sp.y - primarySurfaceY).clamp(0.0, 14.0);
        final shRx = sp.width * (0.42 + elev * 0.03);
        final shRz = sp.width * (0.28 + elev * 0.025);
        final shPts = <_V3>[];
        for (var i = 0; i < 8; i++) {
          final a = 2.0 * math.pi * i / 8.0;
          shPts.add(toCam(_V3(
            sp.x + math.cos(a) * shRx,
            primarySurfaceY + 0.025,
            sp.z + math.sin(a) * shRz,
          )));
        }
        final clipped = clipNear(shPts);
        if (clipped.length >= 3) {
          final pts2 = <Offset>[];
          var dSum = 0.0;
          var ok = true;
          for (final cv in clipped) {
            final pp = project(cv);
            if (!pp.dx.isFinite || !pp.dy.isFinite) {
              ok = false;
              break;
            }
            pts2.add(pp);
            dSum += cv.z;
          }
          if (ok) {
            final shAlpha =
                (0.42 / (1.0 + elev * 0.22)) * (1.0 - fogT * 0.85) * sp.opacity;
            shadowPolys.add(_DrawPoly(
              points: pts2,
              depth: dSum / clipped.length,
              fillColor:
                  Colors.black.withValues(alpha: shAlpha.clamp(0.0, 0.45)),
            ));
          }
        }
      }

      polys.add(_DrawPoly(
        points: const [],
        depth: c.z,
        fillColor: Colors.transparent,
        fogFactor: fogT,
        texture: sp.texture,
        spriteCenter: centerPx,
        spriteWidth: pxW,
        spriteHeight: pxH,
        spriteRoll: sp.roll,
        spriteOpacity: sp.opacity,
        spriteGlowColor: sp.glowColor != null ? _parseHex(sp.glowColor) : null,
        spriteTintColor: sp.tint != null ? _parseHex(sp.tint) : null,
        spriteFogColor: fogColor,
        spriteThrusterColor:
            sp.thrusterColor != null ? _parseHex(sp.thrusterColor) : null,
        spriteThrusterPower: sp.thrusterPower,
        spriteThrusterSpread: sp.thrusterSpread,
        spriteThrusterY: sp.thrusterY,
        spriteThrusterRadius: sp.thrusterRadius,
      ));
    }

    // 4. Draw Ground Layers strictly from LOWEST elevation to HIGHEST elevation!
    // Each plane's grid lines render ONLY on its own layer so lower grids never
    // bleed through upper tables/tracks!
    final sortedLayers = groundLayers.values.toList()
      ..sort((a, b) => a.planeY.compareTo(b.planeY));
    for (final layer in sortedLayers) {
      layer.polys.sort((a, b) => b.depth.compareTo(a.depth));
      for (final gp in layer.polys) {
        _paintRealisticPoly(canvas, gp);
      }
      layer.lines.sort((a, b) => b.depth.compareTo(a.depth));
      for (final gl in layer.lines) {
        canvas.drawLine(
          gl.a,
          gl.b,
          Paint()
            ..color = gl.color
            ..strokeWidth = gl.width
            ..isAntiAlias = true,
        );
      }
    }

    // 5. Draw Photographic Soft-Penumbra Ground Shadows (far -> near)
    shadowPolys.sort((a, b) => b.depth.compareTo(a.depth));
    final softShadowPaint = Paint()
      ..isAntiAlias = true
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.6);
    for (final sp in shadowPolys) {
      final path = Path()..moveTo(sp.points.first.dx, sp.points.first.dy);
      for (var i = 1; i < sp.points.length; i++) {
        path.lineTo(sp.points[i].dx, sp.points[i].dy);
      }
      path.close();
      softShadowPaint.color = sp.fillColor;
      canvas.drawPath(path, softShadowPaint);
    }

    // 5b. Soft Radial Bloom Auras behind glowing 3D meshes
    glowHalos.sort((a, b) => b.depth.compareTo(a.depth));
    for (final gh in glowHalos) {
      final haloR = math.max(4.0, gh.radius * 1.45);
      canvas.drawCircle(
        gh.pos,
        haloR,
        Paint()
          ..shader = ui.Gradient.radial(
            gh.pos,
            haloR,
            [
              gh.color.withValues(alpha: 0.36),
              gh.color.withValues(alpha: 0.12),
              gh.color.withValues(alpha: 0.0),
            ],
            const [0.0, 0.5, 1.0],
          ),
      );
    }

    // 6. Depth-Sort & Paint All 3D Object Faces, Realistic Spheres & 3D Sprites (far -> near)
    polys.sort((a, b) => b.depth.compareTo(a.depth));
    for (final poly in polys) {
      if (poly.spriteCenter != null) {
        _paintSprite3D(canvas, poly);
        continue;
      }
      if (poly.sphereCenter != null) {
        _paintRealisticSphere(canvas, poly);
        continue;
      }
      _paintRealisticPoly(canvas, poly);
    }

    // 7. Paint 3D Particles
    final drawParticles = <_DrawParticle>[];
    for (final pt in scene.particles) {
      final c = toCam(_V3(pt.x, pt.y, pt.z));
      if (c.z < near || c.z > far) continue;
      final p = project(c);
      if (!p.dx.isFinite || !p.dy.isFinite) continue;
      final r = (pt.size * focal / c.z).clamp(1.8, 34.0);
      drawParticles.add(_DrawParticle(p, c.z, r, _parseHex(pt.color), pt.glow));
    }
    drawParticles.sort((a, b) => b.depth.compareTo(a.depth));
    for (final dp in drawParticles) {
      if (dp.glow) {
        final haloR = math.max(2.0, dp.radius * 2.1);
        canvas.drawCircle(
          dp.pos,
          haloR,
          Paint()
            ..shader = ui.Gradient.radial(
              dp.pos,
              haloR,
              [
                dp.color.withValues(alpha: 0.45),
                dp.color.withValues(alpha: 0.14),
                dp.color.withValues(alpha: 0.0),
              ],
              const [0.0, 0.45, 1.0],
            ),
        );
      }
      canvas.drawCircle(
        dp.pos,
        math.max(1.2, dp.radius * 0.55),
        Paint()..color = Color.lerp(dp.color, Colors.white, 0.45) ?? dp.color,
      );
    }

    // 8. World-Space Billboards
    for (final bb in scene.billboards) {
      final c = toCam(_V3(bb.x, bb.y, bb.z));
      if (c.z < near || c.z > far) continue;
      final p = project(c);
      if (!p.dx.isFinite || !p.dy.isFinite) continue;
      _paintTextPill(
        canvas,
        bb.text,
        p,
        color: _parseHex(bb.color, Colors.white),
        fontSize: (bb.fontSize * (12.0 / math.max(6.0, c.z))).clamp(9.0, 18.0),
        bold: true,
        align: 'center',
        bg: bb.bg != null ? _parseHex(bb.bg) : const Color(0xBB0F172A),
      );
    }

    // 9. Screen-Space HUD Bars
    for (final bar in scene.hudBars) {
      final bx = (bar.x * w).clamp(8.0, w - 60.0);
      final by = (bar.y * h).clamp(8.0, h - 30.0);
      final bw = (bar.width * w).clamp(64.0, w - bx - 8.0);
      const bh = 16.0;
      final ratio = (bar.value / math.max(1e-6, bar.maxValue)).clamp(0.0, 1.0);
      final col = _parseHex(bar.color, const Color(0xFF10B981));

      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(bx, by, bw, bh),
        const Radius.circular(8),
      );
      canvas.drawRRect(bgRect, Paint()..color = const Color(0xB80F172A));
      canvas.drawRRect(
        bgRect,
        Paint()
          ..color = col.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      if (ratio > 0.01) {
        final fillW = math.max(6.0, (bw - 4) * ratio);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx + 2, by + 2, fillW, bh - 4),
            const Radius.circular(6),
          ),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(bx, by),
              Offset(bx + fillW, by),
              [
                col.withValues(alpha: 0.85),
                Color.lerp(col, Colors.white, 0.3) ?? col
              ],
              const [0.0, 1.0],
            ),
        );
      }
      if (bar.label.isNotEmpty) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${bar.label} ${bar.value.round()}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              shadows: [Shadow(color: Colors.black87, blurRadius: 3)],
            ),
          ),
          textDirection: TextDirection.rtl,
        )..layout();
        tp.paint(canvas, Offset(bx + 6, by + (bh - tp.height) * 0.5));
      }
    }

    // 10. Screen-Space HUD Labels
    for (final hl in scene.hudLabels) {
      final hx = (hl.x * w).clamp(6.0, w - 6.0);
      final hy = (hl.y * h).clamp(6.0, h - 6.0);
      _paintTextPill(
        canvas,
        hl.text,
        Offset(hx, hy),
        color: _parseHex(hl.color, Colors.white),
        fontSize: hl.fontSize.clamp(9.0, 28.0),
        bold: hl.bold,
        align: hl.align,
        bg: hl.bg != null ? _parseHex(hl.bg) : null,
      );
    }

    // 11. Dynamic High-Speed Afterburner Slipstream Speed-Lines & Cinematic Vignette
    if (cam.fov > 67.5) {
      final intensity = ((cam.fov - 67.5) / 11.5).clamp(0.0, 1.0);
      final vanish = Offset(cxScreen, horizonY * 0.94);
      final maxR = math.max(w, h) * 0.72;
      final boostAccent = Color.lerp(
        const Color(0xFF38BDF8),
        const Color(0xFFFDE047),
        (intensity * 0.65).clamp(0.0, 1.0),
      )!;

      // Outer & mid-field radial hyperspace wind streaks
      for (var i = 0; i < 24; i++) {
        final angle = (i / 24.0) * math.pi * 2.0 + math.sin(i * 1.9) * 0.08;
        final phase = ((animT * (6.8 + (i % 3) * 1.4) + i * 0.29) % 1.0);
        final r0 = maxR * (0.20 + phase * 0.42);
        final len = maxR * (0.14 + 0.20 * intensity * (0.6 + 0.4 * phase));
        final p0 = Offset(
          vanish.dx + math.cos(angle) * r0,
          vanish.dy + math.sin(angle) * r0,
        );
        final p1 = Offset(
          vanish.dx + math.cos(angle) * (r0 + len),
          vanish.dy + math.sin(angle) * (r0 + len),
        );
        final col = (i % 3 == 0) ? boostAccent : Colors.white;
        canvas.drawLine(
          p0,
          p1,
          Paint()
            ..color = col.withValues(alpha: (0.22 + 0.44 * phase) * intensity)
            ..strokeWidth = (i % 4 == 0 ? 2.6 : 1.55) * (0.7 + 0.45 * intensity)
            ..strokeCap = StrokeCap.round,
        );
      }

      // Tight high-velocity airflow streaks sweeping directly past the jet fuselage/wings
      final jetAnchorY = h * 0.72;
      for (var s = 0; s < 8; s++) {
        final side = (s % 2 == 0) ? -1.0 : 1.0;
        final lane = (s ~/ 2);
        final phase = ((animT * 9.5 + s * 0.31) % 1.0);
        final sx = cxScreen + side * (w * (0.10 + lane * 0.065));
        final y0 = jetAnchorY - h * 0.14 + phase * h * 0.24;
        final y1 = y0 + h * (0.06 + 0.08 * intensity);
        canvas.drawLine(
          Offset(sx, y0),
          Offset(sx + side * 14.0 * intensity, y1),
          Paint()
            ..color = boostAccent.withValues(
                alpha: 0.48 * intensity * (1.0 - phase * 0.6))
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round,
        );
      }

      // Subtle glowing high-speed peripheral energy rim
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(cxScreen, cyScreen),
            math.max(w, h) * 0.74,
            [
              const Color(0x00000000),
              const Color(0x00000000),
              boostAccent.withValues(alpha: 0.20 * intensity),
            ],
            const [0.0, 0.66, 1.0],
          ),
      );
    }

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cxScreen, cyScreen * 0.96),
          math.max(w, h) * 0.78,
          const [
            Color(0x00000000),
            Color(0x00000000),
            Color(0x3D020617),
          ],
          const [0.0, 0.62, 1.0],
        ),
    );
  }

  /// Paints a perspective-scaled 3D transparent image sprite with optional
  /// radial glow aura, banking roll rotation, hit tint, and horizon fog fade.
  void _paintSprite3D(Canvas canvas, _DrawPoly poly) {
    final c = poly.spriteCenter!;
    final vis =
        (1.0 - poly.fogFactor * 0.85).clamp(0.0, 1.0) * poly.spriteOpacity;
    if (vis <= 0.01) return;

    // 1. Optional glowing bloom aura behind the sprite (shields, gifts, coins, danger)
    if (poly.spriteGlowColor != null) {
      final glowR = math.max(poly.spriteWidth, poly.spriteHeight) * 0.68;
      final gc = poly.spriteGlowColor!;
      canvas.drawCircle(
        c,
        glowR,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            glowR,
            [
              gc.withValues(alpha: (0.48 * vis).clamp(0.0, 0.55)),
              gc.withValues(alpha: (0.18 * vis).clamp(0.0, 0.25)),
              gc.withValues(alpha: 0.0),
            ],
            const [0.0, 0.52, 1.0],
          ),
      );
    }

    final img = poly.texture != null
        ? QudsTextureCache.instance.resolve(
            poly.texture,
            scene.textures,
            onDecoded: onTextureDecoded,
          )
        : null;
    if (img == null) return;

    final iw = img.width.toDouble();
    final ih = img.height.toDouble();
    if (iw <= 0 || ih <= 0) return;

    // Preserve natural aspect ratio (BoxFit.contain inside world-projected box)
    final aspect = iw / ih;
    var drawW = poly.spriteWidth;
    var drawH = poly.spriteHeight;
    if (drawW / math.max(1.0, drawH) > aspect) {
      drawW = drawH * aspect;
    } else {
      drawH = drawW / aspect;
    }

    final paint = Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium
      ..color = Colors.white.withValues(alpha: vis.clamp(0.0, 1.0));

    if (poly.spriteTintColor != null) {
      paint.colorFilter = ColorFilter.mode(
        poly.spriteTintColor!.withValues(alpha: 0.52),
        BlendMode.srcATop,
      );
    } else if (poly.fogFactor > 0.12 && poly.spriteFogColor != null) {
      paint.colorFilter = ColorFilter.mode(
        poly.spriteFogColor!
            .withValues(alpha: (poly.fogFactor * 0.65).clamp(0.0, 0.72)),
        BlendMode.srcATop,
      );
    }

    canvas.save();
    canvas.translate(c.dx, c.dy);
    if (poly.spriteRoll.abs() > 0.0005) {
      canvas.rotate(-poly.spriteRoll);
    }
    final dst =
        Rect.fromCenter(center: Offset.zero, width: drawW, height: drawH);
    final src = Rect.fromLTWH(0, 0, iw, ih);
    canvas.drawImageRect(img, src, dst, paint);

    // 2. Pixel-locked Volumetric Twin Afterburner Engine Plumes (inside rotated sprite frame!)
    if (poly.spriteThrusterColor != null && poly.spriteThrusterPower > 0.01) {
      final t = scene.animation?.time ?? 0.0;
      final tc = poly.spriteThrusterColor!;
      final power = poly.spriteThrusterPower.clamp(0.1, 3.0);
      final nr = math.max(3.5, drawW * poly.spriteThrusterRadius);
      final ny = drawH * poly.spriteThrusterY;
      final nxAbs = drawW * poly.spriteThrusterSpread;
      final hotMid = Color.lerp(tc, const Color(0xFFFFFBEB), 0.52) ?? tc;

      for (var sideIdx = 0; sideIdx < 2; sideIdx++) {
        final sign = sideIdx == 0 ? -1.0 : 1.0;
        final nx = sign * nxAbs;
        final phaseShift = sideIdx * 1.9;
        final flick = 0.88 +
            math.sin(t * 42.0 + phaseShift) * 0.14 +
            math.cos(t * 67.0 - phaseShift) * 0.08;
        final flickCore = 0.90 +
            math.cos(t * 53.0 + phaseShift) * 0.14 +
            math.sin(t * 79.0) * 0.07;

        final plumeLen = nr * (2.5 + power * 2.1) * flick;
        final plumeW = nr * (0.92 + power * 0.10);

        // 2a. Soft atmospheric plasma heat bloom around nozzle
        final bloomCenter = Offset(nx, ny + plumeLen * 0.22);
        final bloomR = nr * (2.3 + power * 0.75) * flick;
        canvas.drawCircle(
          bloomCenter,
          bloomR,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(
              bloomCenter,
              bloomR,
              [
                tc.withValues(alpha: (0.48 * vis).clamp(0.0, 0.55)),
                tc.withValues(alpha: (0.16 * vis).clamp(0.0, 0.22)),
                tc.withValues(alpha: 0.0),
              ],
              const [0.0, 0.45, 1.0],
            ),
        );

        // 2b. Outer volumetric plasma exhaust teardrop shooting cleanly out of the nozzle
        final outerPath = Path()
          ..moveTo(nx - plumeW * 0.78, ny - nr * 0.12)
          ..quadraticBezierTo(
            nx - plumeW * 0.96,
            ny + plumeLen * 0.36,
            nx,
            ny + plumeLen,
          )
          ..quadraticBezierTo(
            nx + plumeW * 0.96,
            ny + plumeLen * 0.36,
            nx + plumeW * 0.78,
            ny - nr * 0.12,
          )
          ..close();
        canvas.drawPath(
          outerPath,
          Paint()
            ..isAntiAlias = true
            ..blendMode = BlendMode.plus
            ..maskFilter =
                MaskFilter.blur(BlurStyle.normal, math.max(1.5, nr * 0.22))
            ..shader = ui.Gradient.linear(
              Offset(nx, ny - nr * 0.1),
              Offset(nx, ny + plumeLen),
              [
                hotMid.withValues(alpha: (0.92 * vis).clamp(0.0, 0.96)),
                tc.withValues(alpha: (0.78 * vis).clamp(0.0, 0.85)),
                tc.withValues(alpha: (0.28 * vis).clamp(0.0, 0.35)),
                tc.withValues(alpha: 0.0),
              ],
              const [0.0, 0.38, 0.76, 1.0],
            ),
        );

        // 2c. White-hot supersonic Mach shock-diamond inner core
        final coreLen = plumeLen * 0.56 * flickCore;
        final coreW = plumeW * 0.48;
        final corePath = Path()
          ..moveTo(nx - coreW, ny)
          ..quadraticBezierTo(
            nx - coreW * 0.85,
            ny + coreLen * 0.48,
            nx,
            ny + coreLen,
          )
          ..quadraticBezierTo(
            nx + coreW * 0.85,
            ny + coreLen * 0.48,
            nx + coreW,
            ny,
          )
          ..close();
        canvas.drawPath(
          corePath,
          Paint()
            ..isAntiAlias = true
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.linear(
              Offset(nx, ny),
              Offset(nx, ny + coreLen),
              [
                Colors.white.withValues(alpha: (0.95 * vis).clamp(0.0, 1.0)),
                hotMid.withValues(alpha: (0.72 * vis).clamp(0.0, 0.82)),
                tc.withValues(alpha: 0.0),
              ],
              const [0.0, 0.55, 1.0],
            ),
        );

        // 2d. Incandescent circular turbine inferno filling inside the circular nozzle ring
        final nozzleCenter = Offset(nx, ny);
        canvas.drawCircle(
          nozzleCenter,
          nr * 0.82,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(
              nozzleCenter,
              nr * 0.82,
              [
                Colors.white.withValues(alpha: (0.94 * vis).clamp(0.0, 0.96)),
                hotMid.withValues(alpha: (0.72 * vis).clamp(0.0, 0.80)),
                tc.withValues(alpha: (0.24 * vis).clamp(0.0, 0.32)),
                tc.withValues(alpha: 0.0),
              ],
              const [0.0, 0.38, 0.78, 1.0],
            ),
        );

        // 2e. Fast-streaming glowing exhaust embers shooting out of the nozzle
        for (var sp = 0; sp < 4; sp++) {
          final p =
              (t * (4.2 + power * 1.4) + sp * 0.25 + sideIdx * 0.13) % 1.0;
          final ex =
              nx + math.sin(t * 24.0 + sp * 3.1 + sideIdx) * nr * 0.36 * p;
          final ey = ny + nr * 0.25 + p * plumeLen * 1.38;
          final er = math.max(1.2, nr * 0.22 * (1.0 - p * 0.72));
          final ea = ((1.0 - p) * 0.88 * vis).clamp(0.0, 0.9);
          canvas.drawCircle(
            Offset(ex, ey),
            er,
            Paint()
              ..blendMode = BlendMode.plus
              ..color =
                  (sp.isEven ? Colors.white : hotMid).withValues(alpha: ea),
          );
        }
      }
    }

    canvas.restore();
  }

  /// Paints a realistic glossy 3D sphere with 4-stop hemisphere shading,
  /// ground bounce illumination, dual specular clearcoat, and optional 8-ball badge.
  void _paintRealisticSphere(Canvas canvas, _DrawPoly poly) {
    final c = poly.sphereCenter!;
    final r = poly.sphereRadius;
    final hiCenter = Offset(
      c.dx + poly.sphereLightOffset.dx * r * 0.56,
      c.dy + poly.sphereLightOffset.dy * r * 0.56,
    );

    // 1. Real image texture (if attached & decoded) or 4-stop volumetric body shading
    final sphereTex = poly.texture != null
        ? QudsTextureCache.instance.resolve(
            poly.texture,
            scene.textures,
            onDecoded: onTextureDecoded,
          )
        : null;
    if (sphereTex != null) {
      final bounds = Rect.fromCircle(center: c, radius: r);
      canvas.save();
      canvas.clipPath(Path()..addOval(bounds));
      canvas.drawImageRect(
        sphereTex,
        Rect.fromLTWH(
          0,
          0,
          sphereTex.width.toDouble(),
          sphereTex.height.toDouble(),
        ),
        bounds,
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.medium,
      );
      // Overlay spherical ambient shadow falloff so the textured sphere looks truly 3D
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..isAntiAlias = true
          ..shader = ui.Gradient.radial(
            hiCenter,
            r * 1.56,
            [
              Colors.white.withValues(alpha: 0.14),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.44),
            ],
            const [0.0, 0.48, 1.0],
          ),
      );
      canvas.restore();
    } else {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..isAntiAlias = true
          ..shader = ui.Gradient.radial(
            hiCenter,
            r * 1.56,
            [
              poly.sphereHighlight ?? Colors.white,
              poly.fillColor,
              poly.sphereShade ?? Colors.black,
              poly.sphereBounce ?? poly.sphereShade ?? Colors.black,
            ],
            const [0.0, 0.42, 0.84, 1.0],
          ),
      );
    }

    // 2. Iconic crisp "8" badge on the 8-ball
    if (poly.isEightBall && r >= 5.5) {
      final badgeCenter = Offset(c.dx + r * 0.08, c.dy - r * 0.06);
      canvas.drawCircle(
        badgeCenter,
        r * 0.38,
        Paint()
          ..isAntiAlias = true
          ..color = const Color(0xF2F8FAFC),
      );
      if (r >= 8.0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '8',
            style: TextStyle(
              color: const Color(0xFF0F172A),
              fontSize: (r * 0.56).clamp(6.0, 20.0),
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(
            badgeCenter.dx - tp.width * 0.5,
            badgeCenter.dy - tp.height * 0.5,
          ),
        );
      } else {
        canvas.drawCircle(
          badgeCenter,
          r * 0.14,
          Paint()
            ..isAntiAlias = true
            ..color = const Color(0xFF0F172A),
        );
      }
    }

    // 3. Soft overhead environment reflection sheen (simulates studio/hall lamp)
    if (r >= 5.0 && poly.sphereSpecAlpha > 0.08) {
      final sheenCenter = Offset(
        c.dx + poly.sphereLightOffset.dx * r * 0.35,
        c.dy + poly.sphereLightOffset.dy * r * 0.38,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: sheenCenter,
          width: r * 0.68,
          height: r * 0.42,
        ),
        Paint()
          ..isAntiAlias = true
          ..shader = ui.Gradient.radial(
            sheenCenter,
            r * 0.40,
            [
              Colors.white.withValues(alpha: poly.sphereSpecAlpha * 0.42),
              Colors.white.withValues(alpha: 0.0),
            ],
            const [0.0, 1.0],
          ),
      );
    }

    // 4. Crisp clearcoat pinpoint highlight
    if (r >= 3.0 && poly.sphereSpecAlpha > 0.05) {
      final specCenter = Offset(
        c.dx + poly.sphereLightOffset.dx * r * 0.48,
        c.dy + poly.sphereLightOffset.dy * r * 0.48,
      );
      canvas.drawCircle(
        specCenter,
        math.max(1.2, r * 0.19),
        Paint()
          ..isAntiAlias = true
          ..color = Colors.white.withValues(alpha: poly.sphereSpecAlpha),
      );
    }

    // 5. Natural ambient edge definition
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = Colors.black.withValues(alpha: 0.24),
    );
  }

  static final Float64List _identityMatrix4 = Float64List.fromList(<double>[
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
  ]);

  /// Paints a 3D polygon with real UV-mapped image textures (when attached) or
  /// directional gradient shading + procedural perspective surface micro-detail.
  void _paintRealisticPoly(Canvas canvas, _DrawPoly poly) {
    final pts = poly.points;
    if (pts.length < 3) return;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    path.close();

    if (!poly.wireframe) {
      final texImg = poly.texture != null
          ? QudsTextureCache.instance.resolve(
              poly.texture,
              scene.textures,
              onDecoded: onTextureDecoded,
            )
          : null;
      final uvs = poly.uvs;
      if (texImg != null && uvs != null && uvs.length == pts.length) {
        final iw = texImg.width.toDouble();
        final ih = texImg.height.toDouble();
        final tint = poly.lightTint ?? Colors.white;
        final positions = <Offset>[];
        final texCoords = <Offset>[];
        final colors = <Color>[];
        // Triangulate convex polygon fan (0, i, i+1)
        for (var i = 1; i < pts.length - 1; i++) {
          positions.add(pts[0]);
          positions.add(pts[i]);
          positions.add(pts[i + 1]);
          texCoords.add(Offset(uvs[0].dx * iw, uvs[0].dy * ih));
          texCoords.add(Offset(uvs[i].dx * iw, uvs[i].dy * ih));
          texCoords.add(Offset(uvs[i + 1].dx * iw, uvs[i + 1].dy * ih));
          colors.add(tint);
          colors.add(tint);
          colors.add(tint);
        }
        final verts = ui.Vertices(
          ui.VertexMode.triangles,
          positions,
          textureCoordinates: texCoords,
          colors: colors,
        );
        final texPaint = Paint()
          ..isAntiAlias = true
          ..shader = ui.ImageShader(
            texImg,
            TileMode.repeated,
            TileMode.repeated,
            _identityMatrix4,
            filterQuality: FilterQuality.medium,
          );
        canvas.drawVertices(verts, BlendMode.modulate, texPaint);
      } else if (poly.vertexColors != null &&
          poly.vertexColors!.length == pts.length &&
          pts.length >= 3) {
        // True per-vertex Gouraud shading via hardware GPU ui.Vertices
        final positions = <Offset>[];
        final colors = <Color>[];
        final vCols = poly.vertexColors!;
        for (var i = 1; i < pts.length - 1; i++) {
          positions.add(pts[0]);
          positions.add(pts[i]);
          positions.add(pts[i + 1]);
          colors.add(vCols[0]);
          colors.add(vCols[i]);
          colors.add(vCols[i + 1]);
        }
        final verts = ui.Vertices(
          ui.VertexMode.triangles,
          positions,
          colors: colors,
        );
        canvas.drawVertices(
          verts,
          BlendMode.dst,
          Paint()..isAntiAlias = true,
        );
      } else {
        final p0 = pts.first;
        final pOpp = pts[pts.length ~/ 2];
        final spanSq = (pOpp.dx - p0.dx) * (pOpp.dx - p0.dx) +
            (pOpp.dy - p0.dy) * (pOpp.dy - p0.dy);

        if (spanSq > 16.0 && poly.gradLight != null && poly.gradDark != null) {
          if (poly.material == 'metal') {
            // Metallic 3-band specular horizon reflection
            final mid = Color.lerp(poly.gradLight!, Colors.white, 0.34) ??
                poly.gradLight!;
            canvas.drawPath(
              path,
              Paint()
                ..style = PaintingStyle.fill
                ..isAntiAlias = true
                ..shader = ui.Gradient.linear(
                  p0,
                  pOpp,
                  [poly.gradDark!, mid, poly.fillColor, poly.gradDark!],
                  const [0.0, 0.36, 0.68, 1.0],
                ),
            );
          } else {
            canvas.drawPath(
              path,
              Paint()
                ..style = PaintingStyle.fill
                ..isAntiAlias = true
                ..shader = ui.Gradient.linear(
                  p0,
                  pOpp,
                  [poly.gradLight!, poly.fillColor, poly.gradDark!],
                  const [0.0, 0.52, 1.0],
                ),
            );
          }
        } else {
          canvas.drawPath(
            path,
            Paint()
              ..color = poly.fillColor
              ..style = PaintingStyle.fill
              ..isAntiAlias = true,
          );
        }

        // Perspective-mapped procedural surface texture overlay (only when close enough to see!)
        if (spanSq > 140.0 && poly.fogFactor < 0.82) {
          _paintSurfaceTexture(canvas, path, poly);
        }
      }
    }

    if (poly.strokeColor != null && poly.strokeColor!.a > 0.01) {
      canvas.drawPath(
        path,
        Paint()
          ..color = poly.strokeColor!
          ..style = PaintingStyle.stroke
          ..strokeWidth = poly.strokeWidth
          ..isAntiAlias = true,
      );
    }
  }

  /// Draws fast, perspective-correct procedural surface details inside [path].
  void _paintSurfaceTexture(Canvas canvas, Path path, _DrawPoly poly) {
    final mat = poly.material;
    if (mat == 'matte' || mat == 'neon' || mat == 'glossy') return;
    final pts = poly.points;
    if (pts.length < 4) return;
    final vis = (1.0 - poly.fogFactor).clamp(0.0, 1.0);

    // Bilinear quad point helper (u, v in [0, 1]) for perspective-accurate strokes
    Offset bilerp(double u, double v) {
      final a = Offset.lerp(pts[0], pts[1], u)!;
      final b = Offset.lerp(pts[3], pts[2], u)!;
      return Offset.lerp(a, b, v)!;
    }

    canvas.save();
    canvas.clipPath(path);

    switch (mat) {
      case 'wood':
        // Natural wood grain fibers + subtle varnish sheen along the longer edge
        final darkGrain = Paint()
          ..color = Colors.black.withValues(alpha: 0.14 * vis)
          ..strokeWidth = 1.15
          ..isAntiAlias = true;
        final warmGrain = Paint()
          ..color = const Color(0xFFFDE68A).withValues(alpha: 0.09 * vis)
          ..strokeWidth = 0.9
          ..isAntiAlias = true;
        final len01 = (pts[1] - pts[0]).distanceSquared;
        final len03 = (pts[3] - pts[0]).distanceSquared;
        final alongU = len01 >= len03;
        for (var i = 1; i <= 5; i++) {
          final frac = (i / 6.0) + math.sin(i * 2.1 + poly.seed * 0.7) * 0.025;
          final f = frac.clamp(0.05, 0.95);
          final pA = alongU ? bilerp(0.0, f) : bilerp(f, 0.0);
          final pB = alongU ? bilerp(1.0, f) : bilerp(f, 1.0);
          canvas.drawLine(pA, pB, (i & 1) == 0 ? warmGrain : darkGrain);
        }
        break;

      case 'felt':
        // Plush velvet felt micro-nap lines + soft overhead warm lamp sheen
        final napPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.045 * vis)
          ..strokeWidth = 0.8;
        final darkNap = Paint()
          ..color = Colors.black.withValues(alpha: 0.055 * vis)
          ..strokeWidth = 0.8;
        for (var i = 1; i <= 3; i++) {
          final t = i * 0.25;
          canvas.drawLine(bilerp(0.0, t), bilerp(1.0, t), napPaint);
          canvas.drawLine(bilerp(t, 0.0), bilerp(t, 1.0), darkNap);
        }
        break;

      case 'grass':
        // Alternating mowed stadium turf bands
        final stripe = Paint()
          ..color = const Color(0xFFBBF7D0).withValues(alpha: 0.08 * vis)
          ..style = PaintingStyle.fill;
        final band = Path()
          ..moveTo(bilerp(0.0, 0.0).dx, bilerp(0.0, 0.0).dy)
          ..lineTo(bilerp(1.0, 0.0).dx, bilerp(1.0, 0.0).dy)
          ..lineTo(bilerp(1.0, 0.5).dx, bilerp(1.0, 0.5).dy)
          ..lineTo(bilerp(0.0, 0.5).dx, bilerp(0.0, 0.5).dy)
          ..close();
        canvas.drawPath(band, stripe);
        break;

      case 'asphalt':
        // Fine deterministic mineral aggregate grain
        final grainPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.07 * vis);
        for (var i = 0; i < 6; i++) {
          final h1 = ((poly.seed * 37 + i * 73) % 89) / 100.0 + 0.05;
          final h2 = ((poly.seed * 53 + i * 41) % 89) / 100.0 + 0.05;
          canvas.drawCircle(bilerp(h1, h2), 0.9, grainPaint);
        }
        break;

      case 'stone':
      case 'marble':
        // Subtle diagonal mineral veins
        final veinPaint = Paint()
          ..color = (mat == 'marble' ? Colors.white : Colors.black)
              .withValues(alpha: (mat == 'marble' ? 0.16 : 0.12) * vis)
          ..strokeWidth = 1.0
          ..isAntiAlias = true;
        canvas.drawLine(bilerp(0.12, 0.0), bilerp(0.76, 1.0), veinPaint);
        canvas.drawLine(bilerp(0.45, 0.0), bilerp(0.95, 0.72), veinPaint);
        break;

      case 'glass':
        // Crisp diagonal specular window reflection band
        final streak = Path()
          ..moveTo(bilerp(0.15, 0.0).dx, bilerp(0.15, 0.0).dy)
          ..lineTo(bilerp(0.38, 0.0).dx, bilerp(0.38, 0.0).dy)
          ..lineTo(bilerp(0.12, 1.0).dx, bilerp(0.12, 1.0).dy)
          ..lineTo(bilerp(0.0, 1.0).dx, bilerp(0.0, 1.0).dy)
          ..close();
        canvas.drawPath(
          streak,
          Paint()..color = Colors.white.withValues(alpha: 0.22 * vis),
        );
        break;

      case 'brick':
        // Staggered architectural brick courses with recessed mortar lines
        final mortar = Paint()
          ..color = Colors.black.withValues(alpha: 0.26 * vis)
          ..strokeWidth = 1.15
          ..isAntiAlias = true;
        final hiMortar = Paint()
          ..color = Colors.white.withValues(alpha: 0.08 * vis)
          ..strokeWidth = 0.7;
        for (var row = 1; row <= 3; row++) {
          final v = row * 0.25;
          canvas.drawLine(bilerp(0.0, v), bilerp(1.0, v), mortar);
          canvas.drawLine(
              bilerp(0.0, v + 0.02), bilerp(1.0, v + 0.02), hiMortar);
        }
        for (var row = 0; row < 4; row++) {
          final v0 = row * 0.25;
          final v1 = (row + 1) * 0.25;
          final off = (row & 1) == 0 ? 0.0 : 0.25;
          for (var u = 0.25 + off; u < 0.98; u += 0.50) {
            canvas.drawLine(bilerp(u, v0), bilerp(u, v1), mortar);
          }
        }
        break;

      case 'crate':
        // Framed golden/wooden mystery block with inset panel & corner rivets
        final framePaint = Paint()
          ..color = Colors.black.withValues(alpha: 0.26 * vis)
          ..strokeWidth = 1.3
          ..style = PaintingStyle.stroke
          ..isAntiAlias = true;
        final inset = Path()
          ..moveTo(bilerp(0.12, 0.12).dx, bilerp(0.12, 0.12).dy)
          ..lineTo(bilerp(0.88, 0.12).dx, bilerp(0.88, 0.12).dy)
          ..lineTo(bilerp(0.88, 0.88).dx, bilerp(0.88, 0.88).dy)
          ..lineTo(bilerp(0.12, 0.88).dx, bilerp(0.12, 0.88).dy)
          ..close();
        canvas.drawPath(inset, framePaint);
        final rivetPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.45 * vis);
        for (final pt in const [
          (0.20, 0.20),
          (0.80, 0.20),
          (0.20, 0.80),
          (0.80, 0.80)
        ]) {
          canvas.drawCircle(bilerp(pt.$1, pt.$2), 1.4, rivetPaint);
        }
        break;

      case 'water':
        // Shimmering sunlit water ripples
        final ripple = Paint()
          ..color = Colors.white.withValues(alpha: 0.24 * vis)
          ..strokeWidth = 1.1
          ..isAntiAlias = true;
        canvas.drawLine(bilerp(0.10, 0.28), bilerp(0.55, 0.28), ripple);
        canvas.drawLine(bilerp(0.42, 0.62), bilerp(0.90, 0.62), ripple);
        canvas.drawLine(bilerp(0.18, 0.84), bilerp(0.64, 0.84), ripple);
        break;
    }

    canvas.restore();
  }

  void _paintTextPill(
    Canvas canvas,
    String text,
    Offset pos, {
    required Color color,
    required double fontSize,
    required bool bold,
    required String align,
    Color? bg,
  }) {
    if (text.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          shadows: const [Shadow(color: Colors.black87, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    var dx = pos.dx;
    if (align == 'center') {
      dx -= tp.width * 0.5;
    } else if (align == 'right') {
      dx -= tp.width;
    }
    final dy = pos.dy - tp.height * 0.5;
    if (bg != null) {
      const padX = 8.0;
      const padY = 4.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
              dx - padX, dy - padY, tp.width + padX * 2, tp.height + padY * 2),
          const Radius.circular(8),
        ),
        Paint()..color = bg.withValues(alpha: 0.78),
      );
    }
    tp.paint(canvas, Offset(dx, dy));
  }

  void _emitPlane(
    QudsMesh3D m,
    String mat,
    void Function(_Face3D) submitFace,
    void Function(_V3, _V3, Color, double, double) addGridLine,
  ) {
    final halfW = m.sx * 0.5;
    final halfD = m.sz * 0.5;
    final baseCol = _parseHex(m.color, const Color(0xFF0F172A));
    final checker = m.checkerColor != null ? _parseHex(m.checkerColor) : null;

    // Fine subdivision ensures silky near-plane clipping & smooth lamp falloff
    final minNx = (mat == 'felt' || mat == 'wood') ? 8 : 4;
    final minNz = (mat == 'felt' || mat == 'wood') ? 10 : 6;
    final nx = (m.sx / math.max(1.2, m.gridStep)).round().clamp(minNx, 14);
    final nz = (m.sz / math.max(1.4, m.gridStep)).round().clamp(minNz, 18);
    final dx = m.sx / nx;
    final dz = m.sz / nz;
    final x0 = m.x - halfW;
    final z0 = m.z - halfD;
    final hasGrid = m.gridColor != null;

    for (var iz = 0; iz < nz; iz++) {
      for (var ix = 0; ix < nx; ix++) {
        final px0 = x0 + ix * dx;
        final pz0 = z0 + iz * dz;
        var col = (checker != null && ((ix + iz) & 1) == 1) ? checker : baseCol;

        // Gentle continuous overhead lamp falloff on felt & wood planes
        if (mat == 'felt' || mat == 'wood') {
          final nxNorm = ((ix + 0.5) / nx) * 2.0 - 1.0;
          final nzNorm = ((iz + 0.5) / nz) * 2.0 - 1.0;
          final radial = (nxNorm * nxNorm + nzNorm * nzNorm).clamp(0.0, 1.6);
          if (radial < 0.70) {
            col = Color.lerp(
                    col, const Color(0xFFFEF3C7), (0.70 - radial) * 0.045) ??
                col;
          } else {
            col = Color.lerp(col, Colors.black, (radial - 0.70) * 0.075) ?? col;
          }
        }

        submitFace(_Face3D(
          [
            _V3(px0, m.y, pz0),
            _V3(px0 + dx, m.y, pz0),
            _V3(px0 + dx, m.y, pz0 + dz),
            _V3(px0, m.y, pz0 + dz),
          ],
          col,
          emissive: m.emissive,
          doubleSided: true,
          opacity: m.opacity,
          material: mat,
          roughness: m.roughness,
          metallic: m.metallic,
          planeY: m.y,
          seed: ix * 31 + iz * 17,
          hasExplicitGrid: hasGrid,
          edgeColor:
              hasGrid ? _parseHex(m.gridColor).withValues(alpha: 0.22) : null,
          texture: m.texture,
          uvScale: m.uvScale,
        ));
      }
    }

    if (m.gridColor != null) {
      final gc = _parseHex(m.gridColor);
      final step = math.max(1.5, m.gridStep);
      final linesX = (m.sx / step).round().clamp(2, 24);
      final linesZ = (m.sz / step).round().clamp(2, 32);
      for (var i = 0; i <= linesX; i++) {
        final x = x0 + i * (m.sx / linesX);
        addGridLine(
          _V3(x, m.y + 0.012, z0),
          _V3(x, m.y + 0.012, z0 + m.sz),
          gc,
          0.95,
          m.y,
        );
      }
      for (var j = 0; j <= linesZ; j++) {
        final z = z0 + j * (m.sz / linesZ);
        addGridLine(
          _V3(x0, m.y + 0.012, z),
          _V3(x0 + m.sx, m.y + 0.012, z),
          gc,
          0.95,
          m.y,
        );
      }
    }
  }

  /// Rotates and translates a pre-scaled world-unit local vector [v] by [m]'s pose.
  _V3 _transformWorld(_V3 v, QudsMesh3D m) {
    var x = v.x;
    var y = v.y;
    var z = v.z;
    if (m.rz != 0.0) {
      final c = math.cos(m.rz), s = math.sin(m.rz);
      final nx = x * c - y * s;
      final ny = x * s + y * c;
      x = nx;
      y = ny;
    }
    if (m.rx != 0.0) {
      final c = math.cos(m.rx), s = math.sin(m.rx);
      final ny = y * c - z * s;
      final nz = y * s + z * c;
      y = ny;
      z = nz;
    }
    if (m.ry != 0.0) {
      final c = math.cos(m.ry), s = math.sin(m.ry);
      final nx = x * c + z * s;
      final nz = -x * s + z * c;
      x = nx;
      z = nz;
    }
    return _V3(x + m.x, y + m.y, z + m.z);
  }

  _V3 _transformLocal(_V3 v, QudsMesh3D m) =>
      _transformWorld(_V3(v.x * m.sx, v.y * m.sy, v.z * m.sz), m);

  /// Rotates a local-space normal by [m]'s Euler pose (with inverse-scale correction).
  _V3 _rotateNormal(_V3 n, QudsMesh3D m) {
    var x = m.sx.abs() > 1e-6 ? n.x / m.sx : n.x;
    var y = m.sy.abs() > 1e-6 ? n.y / m.sy : n.y;
    var z = m.sz.abs() > 1e-6 ? n.z / m.sz : n.z;
    if (m.rz != 0.0) {
      final c = math.cos(m.rz), s = math.sin(m.rz);
      final nx = x * c - y * s;
      final ny = x * s + y * c;
      x = nx;
      y = ny;
    }
    if (m.rx != 0.0) {
      final c = math.cos(m.rx), s = math.sin(m.rx);
      final ny = y * c - z * s;
      final nz = y * s + z * c;
      y = ny;
      z = nz;
    }
    if (m.ry != 0.0) {
      final c = math.cos(m.ry), s = math.sin(m.ry);
      final nx = x * c + z * s;
      final nz = -x * s + z * c;
      x = nx;
      z = nz;
    }
    return _V3(x, y, z).normalized();
  }

  List<_Face3D> _buildMeshFaces(QudsMesh3D m, String mat, int meshIndex) {
    final col = _parseHex(m.color);
    final acc = m.accentColor != null
        ? _parseHex(m.accentColor)
        : (Color.lerp(col, Colors.white, 0.24) ?? col);

    List<_Face3D> boxFaces(
      double ox,
      double oy,
      double oz,
      double bx,
      double by,
      double bz,
      Color c, {
      double? em,
      String? subMat,
      int seedOffset = 0,
      bool seamless = false,
      bool emitNegZ = true,
      bool emitPosZ = true,
      bool emitPosX = true,
      bool emitNegX = true,
    }) {
      final hx = bx * 0.5, hy = by * 0.5, hz = bz * 0.5;
      final v = [
        _transformLocal(_V3(ox - hx, oy - hy, oz - hz), m), // 0
        _transformLocal(_V3(ox + hx, oy - hy, oz - hz), m), // 1
        _transformLocal(_V3(ox + hx, oy + hy, oz - hz), m), // 2
        _transformLocal(_V3(ox - hx, oy + hy, oz - hz), m), // 3
        _transformLocal(_V3(ox - hx, oy - hy, oz + hz), m), // 4
        _transformLocal(_V3(ox + hx, oy - hy, oz + hz), m), // 5
        _transformLocal(_V3(ox + hx, oy + hy, oz + hz), m), // 6
        _transformLocal(_V3(ox - hx, oy + hy, oz + hz), m), // 7
      ];
      final e = em ?? m.emissive;
      final fm = subMat ?? mat;
      final sd = meshIndex * 19 + seedOffset;
      final topPlaneY = m.y + m.sy * 0.5;
      return [
        if (emitNegZ)
          _Face3D([v[0], v[3], v[2], v[1]], c,
              emissive: e,
              wireframe: m.wireframe,
              opacity: m.opacity,
              material: fm,
              roughness: m.roughness,
              metallic: m.metallic,
              planeY: topPlaneY,
              seed: sd + 1,
              seamless: seamless,
              texture: m.texture,
              uvScale: m.uvScale),
        if (emitPosZ)
          _Face3D([v[4], v[5], v[6], v[7]], c,
              emissive: e,
              wireframe: m.wireframe,
              opacity: m.opacity,
              material: fm,
              roughness: m.roughness,
              metallic: m.metallic,
              planeY: topPlaneY,
              seed: sd + 2,
              seamless: seamless,
              texture: m.texture,
              uvScale: m.uvScale),
        _Face3D([v[3], v[7], v[6], v[2]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            material: fm,
            roughness: m.roughness,
            metallic: m.metallic,
            planeY: topPlaneY,
            seed: sd + 3,
            seamless: seamless,
            texture: m.texture,
            uvScale: m.uvScale),
        _Face3D([v[0], v[1], v[5], v[4]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            material: fm,
            roughness: m.roughness,
            metallic: m.metallic,
            planeY: topPlaneY,
            seed: sd + 4,
            seamless: seamless,
            texture: m.texture,
            uvScale: m.uvScale),
        if (emitPosX)
          _Face3D([v[1], v[2], v[6], v[5]], c,
              emissive: e,
              wireframe: m.wireframe,
              opacity: m.opacity,
              material: fm,
              roughness: m.roughness,
              metallic: m.metallic,
              planeY: topPlaneY,
              seed: sd + 5,
              seamless: seamless,
              texture: m.texture,
              uvScale: m.uvScale),
        if (emitNegX)
          _Face3D([v[4], v[7], v[3], v[0]], c,
              emissive: e,
              wireframe: m.wireframe,
              opacity: m.opacity,
              material: fm,
              roughness: m.roughness,
              metallic: m.metallic,
              planeY: topPlaneY,
              seed: sd + 6,
              seamless: seamless,
              texture: m.texture,
              uvScale: m.uvScale),
      ];
    }

    switch (m.kind) {
      case 'box':
        // Auto-subdivide elongated boxes (rails, cushions, walls) along their
        // long axis with outer-only seamless faces so depth sorting stays exact
        // next to balls while wood grain & shading remain completely continuous!
        final segX = m.sx > 3.6 ? (m.sx / 2.6).ceil().clamp(2, 6) : 1;
        final segZ = m.sz > 3.6 ? (m.sz / 2.6).ceil().clamp(2, 6) : 1;
        if (segX == 1 && segZ == 1) {
          return boxFaces(0, 0, 0, 1, 1, 1, col);
        }
        final faces = <_Face3D>[];
        final stepX = 1.0 / segX;
        final stepZ = 1.0 / segZ;
        for (var ix = 0; ix < segX; ix++) {
          for (var iz = 0; iz < segZ; iz++) {
            final cx = -0.5 + (ix + 0.5) * stepX;
            final cz = -0.5 + (iz + 0.5) * stepZ;
            faces.addAll(
              boxFaces(
                cx,
                0,
                cz,
                stepX,
                1.0,
                stepZ,
                col,
                seedOffset: 0,
                seamless: true,
                emitNegX: ix == 0,
                emitPosX: ix == segX - 1,
                emitNegZ: iz == 0,
                emitPosZ: iz == segZ - 1,
              ),
            );
          }
        }
        return faces;

      case 'pyramid':
        final v0 = _transformLocal(const _V3(-0.5, -0.5, -0.5), m);
        final v1 = _transformLocal(const _V3(0.5, -0.5, -0.5), m);
        final v2 = _transformLocal(const _V3(0.5, -0.5, 0.5), m);
        final v3 = _transformLocal(const _V3(-0.5, -0.5, 0.5), m);
        final top = _transformLocal(const _V3(0, 0.5, 0), m);
        return [
          _Face3D([v0, v1, top], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true,
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic),
          _Face3D([v1, v2, top], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true,
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic),
          _Face3D([v2, v3, top], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true,
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic),
          _Face3D([v3, v0, top], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true,
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic),
          _Face3D([v0, v3, v2, v1], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true,
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic),
        ];

      case 'sphere':
        final faces = <_Face3D>[];
        final slices = math.max(20, m.segments);
        final rings = math.max(12, (slices * 0.68).round());
        for (var i = 0; i < rings; i++) {
          final phi0 = -math.pi * 0.5 + math.pi * (i / rings);
          final phi1 = -math.pi * 0.5 + math.pi * ((i + 1) / rings);
          final y0 = math.sin(phi0), r0 = math.cos(phi0);
          final y1 = math.sin(phi1), r1 = math.cos(phi1);
          for (var j = 0; j < slices; j++) {
            final t0 = 2 * math.pi * (j / slices);
            final t1 = 2 * math.pi * ((j + 1) / slices);
            final n00 = _V3(r0 * math.cos(t0), y0, r0 * math.sin(t0));
            final n10 = _V3(r0 * math.cos(t1), y0, r0 * math.sin(t1));
            final n11 = _V3(r1 * math.cos(t1), y1, r1 * math.sin(t1));
            final n01 = _V3(r1 * math.cos(t0), y1, r1 * math.sin(t0));
            final p00 = _transformLocal(n00, m);
            final p10 = _transformLocal(n10, m);
            final p11 = _transformLocal(n11, m);
            final p01 = _transformLocal(n01, m);
            faces.add(_Face3D(
              [p00, p01, p11, p10],
              col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic,
              seamless: true,
              vertexNormals: m.smooth
                  ? [
                      _rotateNormal(n00, m),
                      _rotateNormal(n01, m),
                      _rotateNormal(n11, m),
                      _rotateNormal(n10, m),
                    ]
                  : null,
            ));
          }
        }
        return faces;

      case 'cylinder':
        final faces = <_Face3D>[];
        final seg = math.max(24, m.segments);
        final segY = m.sy > 3.0 ? (m.sy / 1.5).ceil().clamp(2, 5) : 1;
        final topPlaneY = m.y + m.sy * 0.5;
        final rings = <List<_V3>>[];
        final sideNormals = <_V3>[];
        for (var i = 0; i < seg; i++) {
          final a = 2 * math.pi * i / seg;
          sideNormals.add(_rotateNormal(_V3(math.cos(a), 0.0, math.sin(a)), m));
        }
        for (var ry = 0; ry <= segY; ry++) {
          final ly = -0.5 + (ry / segY);
          final ring = <_V3>[];
          for (var i = 0; i < seg; i++) {
            final a = 2 * math.pi * i / seg;
            ring.add(_transformLocal(_V3(math.cos(a), ly, math.sin(a)), m));
          }
          rings.add(ring);
        }
        for (var ry = 0; ry < segY; ry++) {
          final botRing = rings[ry];
          final topRing = rings[ry + 1];
          for (var i = 0; i < seg; i++) {
            final j = (i + 1) % seg;
            faces.add(_Face3D(
              [botRing[i], topRing[i], topRing[j], botRing[j]],
              col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true,
              material: mat,
              roughness: m.roughness,
              metallic: m.metallic,
              planeY: topPlaneY,
              seed: ry * 31 + i,
              seamless: true,
              vertexNormals: m.smooth
                  ? [
                      sideNormals[i],
                      sideNormals[i],
                      sideNormals[j],
                      sideNormals[j],
                    ]
                  : null,
            ));
          }
        }
        faces.add(_Face3D(
          rings.last,
          acc,
          emissive: m.emissive,
          wireframe: m.wireframe,
          opacity: m.opacity,
          doubleSided: true,
          material: mat,
          roughness: m.roughness,
          metallic: m.metallic,
          planeY: topPlaneY,
          seamless: true,
        ));
        return faces;

      case 'cone':
        final faces = <_Face3D>[];
        final seg = math.max(24, m.segments);
        final apex = _transformLocal(const _V3(0, 0.5, 0), m);
        final apexN = _rotateNormal(const _V3(0, 1.0, 0), m);
        final base = <_V3>[];
        final baseNorms = <_V3>[];
        final slopeY = (m.sx / math.max(0.2, m.sy)).clamp(0.15, 0.85);
        for (var i = 0; i < seg; i++) {
          final a = 2 * math.pi * i / seg;
          final ca = math.cos(a), sa = math.sin(a);
          base.add(_transformLocal(_V3(ca, -0.5, sa), m));
          baseNorms.add(_rotateNormal(_V3(ca, slopeY, sa), m));
        }
        for (var i = 0; i < seg; i++) {
          final j = (i + 1) % seg;
          faces.add(_Face3D(
            [base[i], apex, base[j]],
            col,
            emissive: m.emissive,
            wireframe: m.wireframe,
            opacity: m.opacity,
            doubleSided: true,
            material: mat,
            roughness: m.roughness,
            metallic: m.metallic,
            seamless: true,
            vertexNormals:
                m.smooth ? [baseNorms[i], apexN, baseNorms[j]] : null,
          ));
        }
        return faces;

      case 'ring':
        final faces = <_Face3D>[];
        final seg = math.max(28, m.segments);
        final r = math.max(0.08, m.sx);
        final halfT = (m.sy * 0.5).clamp(0.02, r * 0.42);
        final innerR = math.max(0.02, r - halfT);
        final outerR = r + halfT;
        for (var i = 0; i < seg; i++) {
          final a0 = 2 * math.pi * i / seg;
          final a1 = 2 * math.pi * ((i + 1) % seg) / seg;
          final c0 = math.cos(a0), s0 = math.sin(a0);
          final c1 = math.cos(a1), s1 = math.sin(a1);
          final p0 = _transformWorld(_V3(c0 * innerR, s0 * innerR, -halfT), m);
          final p1 = _transformWorld(_V3(c0 * outerR, s0 * outerR, -halfT), m);
          final p2 = _transformWorld(_V3(c1 * outerR, s1 * outerR, -halfT), m);
          final p3 = _transformWorld(_V3(c1 * innerR, s1 * innerR, -halfT), m);
          final q0 = _transformWorld(_V3(c0 * innerR, s0 * innerR, halfT), m);
          final q1 = _transformWorld(_V3(c0 * outerR, s0 * outerR, halfT), m);
          final q2 = _transformWorld(_V3(c1 * outerR, s1 * outerR, halfT), m);
          final q3 = _transformWorld(_V3(c1 * innerR, s1 * innerR, halfT), m);
          faces.add(_Face3D([p0, p1, p2, p3], col,
              emissive: math.max(0.22, m.emissive),
              doubleSided: true,
              material: mat,
              metallic: 0.7,
              planeY: m.y,
              seamless: true));
          faces.add(_Face3D([q0, q3, q2, q1], col,
              emissive: math.max(0.22, m.emissive),
              doubleSided: true,
              material: mat,
              metallic: 0.7,
              planeY: m.y,
              seamless: true));
          faces.add(_Face3D([p1, q1, q2, p2], acc,
              emissive: math.max(0.22, m.emissive),
              doubleSided: true,
              material: mat,
              metallic: 0.7,
              planeY: m.y,
              seamless: true));
        }
        return faces;

      case 'ship':
        final faces = <_Face3D>[];
        final nose = _transformLocal(const _V3(0, 0.0, 1.55), m);
        final topMid = _transformLocal(const _V3(0, 0.34, 0.1), m);
        final leftMid = _transformLocal(const _V3(-0.42, -0.05, 0.0), m);
        final rightMid = _transformLocal(const _V3(0.42, -0.05, 0.0), m);
        final botMid = _transformLocal(const _V3(0, -0.22, -0.1), m);
        final rearL = _transformLocal(const _V3(-0.46, 0.0, -0.95), m);
        final rearR = _transformLocal(const _V3(0.46, 0.0, -0.95), m);
        final rearT = _transformLocal(const _V3(0, 0.28, -0.95), m);
        final wingL = _transformLocal(const _V3(-1.45, -0.12, -0.75), m);
        final wingR = _transformLocal(const _V3(1.45, -0.12, -0.75), m);
        final finTop = _transformLocal(const _V3(0, 0.72, -0.92), m);
        faces.add(_Face3D([nose, topMid, leftMid], col,
            emissive: m.emissive, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([nose, rightMid, topMid], col,
            emissive: m.emissive, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([nose, leftMid, botMid], col,
            emissive: m.emissive, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([nose, botMid, rightMid], col,
            emissive: m.emissive, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([topMid, rearT, rearL, leftMid], col,
            emissive: m.emissive, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([topMid, rightMid, rearR, rearT], col,
            emissive: m.emissive, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([leftMid, rearL, wingL], acc,
            emissive: m.emissive + 0.12, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([rightMid, wingR, rearR], acc,
            emissive: m.emissive + 0.12, doubleSided: true, material: 'metal'));
        faces.add(_Face3D([topMid, finTop, rearT], acc,
            emissive: m.emissive + 0.08, doubleSided: true, material: 'metal'));
        faces.addAll(boxFaces(
            0, 0.22, 0.22, 0.34, 0.18, 0.62, const Color(0xFF7DD3FC),
            em: 0.45, subMat: 'glass'));
        faces.addAll(boxFaces(
            -0.24, 0.0, -1.0, 0.22, 0.18, 0.16, const Color(0xFFFDE047),
            em: 0.95, subMat: 'neon'));
        faces.addAll(boxFaces(
            0.24, 0.0, -1.0, 0.22, 0.18, 0.16, const Color(0xFFFDE047),
            em: 0.95, subMat: 'neon'));
        return faces;

      case 'car':
        final faces = <_Face3D>[];
        faces.addAll(
            boxFaces(0, 0.22, 0, 1.35, 0.36, 2.5, col, subMat: 'glossy'));
        faces.addAll(boxFaces(
            0, 0.54, -0.1, 1.02, 0.32, 1.2, const Color(0xFF38BDF8),
            em: 0.15, subMat: 'glass'));
        faces.addAll(boxFaces(0, 0.68, -1.12, 1.42, 0.08, 0.26, acc,
            em: 0.2, subMat: 'metal'));
        const wheelCol = Color(0xFF0F172A);
        faces.addAll(boxFaces(-0.72, 0.16, 0.78, 0.22, 0.34, 0.48, wheelCol,
            subMat: 'matte'));
        faces.addAll(boxFaces(0.72, 0.16, 0.78, 0.22, 0.34, 0.48, wheelCol,
            subMat: 'matte'));
        faces.addAll(boxFaces(-0.72, 0.16, -0.78, 0.22, 0.34, 0.48, wheelCol,
            subMat: 'matte'));
        faces.addAll(boxFaces(0.72, 0.16, -0.78, 0.22, 0.34, 0.48, wheelCol,
            subMat: 'matte'));
        faces.addAll(boxFaces(
            -0.44, 0.28, -1.27, 0.34, 0.12, 0.06, const Color(0xFFFF1E56),
            em: 0.95, subMat: 'neon'));
        faces.addAll(boxFaces(
            0.44, 0.28, -1.27, 0.34, 0.12, 0.06, const Color(0xFFFF1E56),
            em: 0.95, subMat: 'neon'));
        faces.addAll(boxFaces(
            -0.44, 0.26, 1.27, 0.28, 0.10, 0.06, const Color(0xFFFEF08A),
            em: 0.95, subMat: 'neon'));
        faces.addAll(boxFaces(
            0.44, 0.26, 1.27, 0.28, 0.10, 0.06, const Color(0xFFFEF08A),
            em: 0.95, subMat: 'neon'));
        return faces;

      case 'hero':
        // Stylized 3D Adventurer Character (boots, overalls/legs, tunic, head, cap + visor, arms)
        final faces = <_Face3D>[];
        const bootCol = Color(0xFF5C2D16);
        const legCol = Color(0xFF1D4ED8);
        const skinCol = Color(0xFFFED7AA);
        const gloveCol = Color(0xFFF8FAFC);
        const eyeCol = Color(0xFF0F172A);
        // Boots
        faces.addAll(boxFaces(-0.20, -0.42, 0.04, 0.26, 0.18, 0.36, bootCol,
            subMat: 'matte'));
        faces.addAll(boxFaces(0.20, -0.42, 0.04, 0.26, 0.18, 0.36, bootCol,
            subMat: 'matte'));
        // Legs / Overalls
        faces.addAll(boxFaces(-0.18, -0.20, 0.0, 0.22, 0.30, 0.26, legCol,
            subMat: 'matte'));
        faces.addAll(boxFaces(0.18, -0.20, 0.0, 0.22, 0.30, 0.26, legCol,
            subMat: 'matte'));
        // Tunic Torso
        faces.addAll(
            boxFaces(0.0, 0.08, 0.0, 0.62, 0.44, 0.38, col, subMat: 'glossy'));
        // Arms & Gloves
        faces.addAll(boxFaces(-0.44, 0.08, 0.04, 0.22, 0.36, 0.24, col,
            subMat: 'matte'));
        faces.addAll(
            boxFaces(0.44, 0.08, 0.04, 0.22, 0.36, 0.24, col, subMat: 'matte'));
        faces.addAll(boxFaces(-0.44, -0.10, 0.08, 0.20, 0.16, 0.22, gloveCol,
            subMat: 'glossy'));
        faces.addAll(boxFaces(0.44, -0.10, 0.08, 0.20, 0.16, 0.22, gloveCol,
            subMat: 'glossy'));
        // Head + Eyes
        faces.addAll(boxFaces(0.0, 0.48, 0.0, 0.52, 0.44, 0.46, skinCol,
            subMat: 'matte'));
        faces.addAll(boxFaces(-0.12, 0.50, 0.24, 0.08, 0.10, 0.04, eyeCol,
            subMat: 'glossy'));
        faces.addAll(boxFaces(0.12, 0.50, 0.24, 0.08, 0.10, 0.04, eyeCol,
            subMat: 'glossy'));
        // Cap + Visor
        faces.addAll(boxFaces(0.0, 0.72, -0.02, 0.58, 0.18, 0.52, acc,
            subMat: 'glossy'));
        faces.addAll(
            boxFaces(0.0, 0.66, 0.28, 0.54, 0.08, 0.22, acc, subMat: 'glossy'));
        return faces;

      case 'tree':
        // Layered 3D Meadow Pine/Oak Tree (wood trunk + 3 sunlit foliage tiers)
        final faces = <_Face3D>[];
        const trunkCol = Color(0xFF6B3A1E);
        final midLeaf = Color.lerp(col, const Color(0xFF4ADE80), 0.24) ?? col;
        final topLeaf = Color.lerp(col, const Color(0xFFBBF7D0), 0.32) ?? col;
        faces.addAll(boxFaces(0.0, 0.45, 0.0, 0.48, 1.10, 0.48, trunkCol,
            subMat: 'wood'));
        faces.addAll(
            boxFaces(0.0, 1.25, 0.0, 1.85, 0.72, 1.85, col, subMat: 'grass'));
        faces.addAll(boxFaces(0.0, 1.88, 0.0, 1.38, 0.66, 1.38, midLeaf,
            subMat: 'grass'));
        faces.addAll(boxFaces(0.0, 2.42, 0.0, 0.82, 0.54, 0.82, topLeaf,
            subMat: 'grass'));
        return faces;

      case 'coin':
        // Thick gleaming 3D octagonal gold coin
        final faces = <_Face3D>[];
        const seg = 8;
        final r = math.max(0.20, m.sx);
        final halfT = (m.sy * 0.5).clamp(0.04, 0.22);
        final frontRing = <_V3>[];
        final backRing = <_V3>[];
        for (var i = 0; i < seg; i++) {
          final a = 2 * math.pi * i / seg;
          final c = math.cos(a) * r, s = math.sin(a) * r;
          frontRing.add(_transformWorld(_V3(c, s, halfT), m));
          backRing.add(_transformWorld(_V3(c, s, -halfT), m));
        }
        for (var i = 0; i < seg; i++) {
          final j = (i + 1) % seg;
          faces.add(_Face3D(
            [backRing[i], frontRing[i], frontRing[j], backRing[j]],
            acc,
            emissive: math.max(0.35, m.emissive),
            doubleSided: true,
            material: 'metal',
            metallic: 0.92,
            roughness: 0.14,
          ));
        }
        faces.add(_Face3D(frontRing, col,
            emissive: math.max(0.42, m.emissive),
            doubleSided: true,
            material: 'metal',
            metallic: 0.95,
            roughness: 0.12));
        faces.add(_Face3D(backRing.reversed.toList(), col,
            emissive: math.max(0.42, m.emissive),
            doubleSided: true,
            material: 'metal',
            metallic: 0.95,
            roughness: 0.12));
        return faces;

      case 'mesh':
        final verts = m.vertices;
        final idxs = m.indices;
        if (verts == null ||
            verts.length < 9 ||
            idxs == null ||
            idxs.length < 3) {
          return boxFaces(0, 0, 0, 1, 1, 1, col);
        }
        final vCount = verts.length ~/ 3;
        final xformed = List<_V3>.generate(
          vCount,
          (i) => _transformLocal(
            _V3(verts[i * 3], verts[i * 3 + 1], verts[i * 3 + 2]),
            m,
          ),
        );
        final rawNorms = m.normals;
        List<_V3>? xformedNorms;
        if (m.smooth && rawNorms != null && rawNorms.length >= vCount * 3) {
          xformedNorms = List<_V3>.generate(
            vCount,
            (i) => _rotateNormal(
              _V3(rawNorms[i * 3], rawNorms[i * 3 + 1], rawNorms[i * 3 + 2]),
              m,
            ),
          );
        }
        final faceCols = m.faceColors;
        final faces = <_Face3D>[];
        for (var i = 0; i + 2 < idxs.length; i += 3) {
          final a = idxs[i];
          final b = idxs[i + 1];
          final c = idxs[i + 2];
          if (a < 0 ||
              b < 0 ||
              c < 0 ||
              a >= vCount ||
              b >= vCount ||
              c >= vCount) {
            continue;
          }
          final triIdx = i ~/ 3;
          final triCol = (faceCols != null &&
                  triIdx < faceCols.length &&
                  faceCols[triIdx].isNotEmpty)
              ? _parseHex(faceCols[triIdx])
              : col;
          faces.add(_Face3D(
            [xformed[a], xformed[b], xformed[c]],
            triCol,
            emissive: m.emissive,
            wireframe: m.wireframe,
            opacity: m.opacity,
            doubleSided: true,
            material: mat,
            roughness: m.roughness,
            metallic: m.metallic,
            seed: i,
            seamless: m.smooth,
            vertexNormals: xformedNorms != null
                ? [xformedNorms[a], xformedNorms[b], xformedNorms[c]]
                : null,
          ));
        }
        return faces;

      default:
        return boxFaces(0, 0, 0, 1, 1, 1, col);
    }
  }

  @override
  bool shouldRepaint(covariant _QudsGame3DPainter oldDelegate) =>
      !identical(oldDelegate.scene, scene) ||
      oldDelegate.textureVersion != textureVersion;
}
