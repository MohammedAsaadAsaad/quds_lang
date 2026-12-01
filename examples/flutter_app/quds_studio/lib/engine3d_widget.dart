import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

/// Pure-Dart 60fps interactive 3D viewport for [QudsGame3DSceneOutput] emitted
/// by `quds:engine3d`.
///
/// Features LookAt perspective camera, Sutherland-Hodgman near-plane clipping,
/// backface culling, depth-sorted Blinn-Phong directional + point lighting,
/// distance fog, projected ground shadows, procedural 3D meshes (`box`,
/// `sphere`, `cylinder`, `cone`, `pyramid`, `plane`, `ship`, `car`, `ring`),
/// glowing 3D particles, world billboards, screen-space HUD overlays, and
/// real-time normalized `[-1, 1]` touch/mouse pointer streaming.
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
                painter: _QudsGame3DPainter(widget.scene),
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
  });
  final List<_V3> verts;
  final Color color;
  final double emissive;
  final bool wireframe;
  final bool doubleSided;
  final double opacity;
  final Color? edgeColor;
}

class _DrawPoly {
  const _DrawPoly({
    required this.points,
    required this.depth,
    required this.fillColor,
    this.strokeColor,
    this.strokeWidth = 0.7,
    this.wireframe = false,
    this.sphereCenter,
    this.sphereRadius = 0.0,
    this.sphereHighlight,
    this.sphereShade,
    this.sphereLightOffset = const Offset(-0.32, -0.34),
    this.sphereSpecAlpha = 0.75,
    this.isEightBall = false,
  });
  final List<Offset> points;
  final double depth;
  final Color fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final bool wireframe;
  final Offset? sphereCenter;
  final double sphereRadius;
  final Color? sphereHighlight;
  final Color? sphereShade;
  final Offset sphereLightOffset;
  final double sphereSpecAlpha;
  final bool isEightBall;
}

class _DrawLine {
  const _DrawLine(this.a, this.b, this.depth, this.color, this.width);
  final Offset a;
  final Offset b;
  final double depth;
  final Color color;
  final double width;
}

class _DrawParticle {
  const _DrawParticle(this.pos, this.depth, this.radius, this.color, this.glow);
  final Offset pos;
  final double depth;
  final double radius;
  final Color color;
  final bool glow;
}

class _QudsGame3DPainter extends CustomPainter {
  _QudsGame3DPainter(this.scene);

  final QudsGame3DSceneOutput scene;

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
          Offset(0, 0),
          Offset(0, h),
          skyList,
          skyStops,
        ),
    );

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

    // Subtle atmospheric horizon glow line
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
    canvas.drawRect(
      Rect.fromLTWH(0, horizonY - 36, w, 72),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, horizonY - 36),
          Offset(0, horizonY + 36),
          [
            fogColor.withValues(alpha: 0.0),
            fogColor.withValues(alpha: 0.28),
            fogColor.withValues(alpha: 0.0),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );

    // Subtle distant starfield in upper sky
    final starPaint = Paint()..color = const Color(0x66E2E8F0);
    for (var i = 0; i < 28; i++) {
      final sx = ((i * 97 + 19) % 100) * 0.01 * w;
      final sy = ((i * 53 + 7) % 42) * 0.01 * h;
      final r = (i % 3 == 0) ? 1.5 : 0.9;
      canvas.drawCircle(Offset(sx, sy), r, starPaint);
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
    final fogNear = scene.fogNear;
    final fogSpan = math.max(4.0, scene.fogFar - scene.fogNear);

    final groundPolys = <_DrawPoly>[];
    final polys = <_DrawPoly>[];
    final gridLines = <_DrawLine>[];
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

    void addGridLine(_V3 wa, _V3 wb, Color baseColor, double width) {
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
      gridLines.add(_DrawLine(
        pa,
        pb,
        depth,
        _blendFog(baseColor, fogColor, fogT),
        width,
      ));
    }

    void submitFace(_Face3D face, {bool isGround = false}) {
      if (face.verts.length < 3) return;
      // World-space face center and normal for Blinn-Phong lighting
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

      // Transform & near-clip
      final camVerts = [for (final v in face.verts) toCam(v)];
      var allBehind = true;
      var allTooFar = true;
      for (final cv in camVerts) {
        if (cv.z >= near) allBehind = false;
        if (cv.z <= far) allTooFar = false;
      }
      if (allBehind || allTooFar) return;

      final clipped = clipNear(camVerts);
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
      // Viewport frustum reject
      if (maxX < -40 || minX > w + 40 || maxY < -40 || minY > h + 40) return;

      final depth = depthSum / clipped.length;

      // Blinn-Phong Shading + Dynamic Point Lights
      final diff = math.max(0.0, normal.dot(sunDir));
      final halfVec = (sunDir + toEye).normalized();
      final spec =
          math.pow(math.max(0.0, normal.dot(halfVec)), 22).toDouble() * 0.35;

      var lr = scene.ambient + diff * 0.72 * (sunCol.r) + face.emissive * 0.85;
      var lg = scene.ambient + diff * 0.72 * (sunCol.g) + face.emissive * 0.85;
      var lb = scene.ambient + diff * 0.72 * (sunCol.b) + face.emissive * 0.85;

      for (final light in scene.lights) {
        final lVec =
            _V3(light.x - center.x, light.y - center.y, light.z - center.z);
        final dist = lVec.len;
        if (dist < light.radius && dist > 1e-4) {
          final atten = (1.0 - dist / light.radius);
          final falloff = atten * atten * light.intensity;
          final ld = math.max(0.15, normal.dot(lVec * (1.0 / dist)));
          final lc = _parseHex(light.color);
          lr += lc.r * ld * falloff;
          lg += lc.g * ld * falloff;
          lb += lc.b * ld * falloff;
        }
      }

      final r = ((face.color.r * lr + spec) * 255.0).round().clamp(0, 255);
      final g = ((face.color.g * lg + spec) * 255.0).round().clamp(0, 255);
      final b = ((face.color.b * lb + spec) * 255.0).round().clamp(0, 255);
      final a = (face.opacity * 255.0).round().clamp(0, 255);
      final lit = Color.fromARGB(a, r, g, b);

      final fogT = ((depth - fogNear) / fogSpan).clamp(0.0, 1.0);
      final shaded = _blendFog(lit, fogColor, fogT);
      final edgeCol = face.edgeColor != null
          ? _blendFog(face.edgeColor!, fogColor, fogT)
          : (face.wireframe ? shaded : Color.lerp(shaded, Colors.white, 0.14));

      final drawPoly = _DrawPoly(
        points: projected,
        depth: depth,
        fillColor: shaded,
        strokeColor: edgeCol,
        strokeWidth: face.wireframe ? 1.3 : 0.65,
        wireframe: face.wireframe,
      );
      if (isGround) {
        groundPolys.add(drawPoly);
      } else {
        polys.add(drawPoly);
      }
    }

    // 3. Process All Meshes
    for (final m in scene.meshes) {
      if (m.kind == 'plane') {
        _emitPlane(m, (f) => submitFace(f, isGround: true), addGridLine);
        continue;
      }

      // Projected ground shadow for elevated meshes
      if (m.castShadow && m.y > 0.05) {
        final shadowScale = (1.0 - (m.y * 0.055)).clamp(0.28, 1.0);
        final srX = math.max(0.35, m.sx * 0.55) * shadowScale;
        final srZ = math.max(0.35, m.sz * 0.55) * shadowScale;
        final shadowPts = <_V3>[];
        for (var i = 0; i < 8; i++) {
          final ang = i * math.pi * 0.25;
          shadowPts.add(toCam(_V3(
            m.x + math.cos(ang) * srX,
            0.03,
            m.z + math.sin(ang) * srZ,
          )));
        }
        final clipped = clipNear(shadowPts);
        if (clipped.length >= 3) {
          var dSum = 0.0;
          final pts = <Offset>[];
          var ok = true;
          for (final cv in clipped) {
            dSum += cv.z;
            final p = project(cv);
            if (!p.dx.isFinite || !p.dy.isFinite) {
              ok = false;
              break;
            }
            pts.add(p);
          }
          if (ok) {
            final depth = dSum / clipped.length;
            final fogT = ((depth - fogNear) / fogSpan).clamp(0.0, 1.0);
            if (fogT < 0.92) {
              shadowPolys.add(_DrawPoly(
                points: pts,
                depth: depth + 0.05,
                fillColor: Colors.black.withValues(
                  alpha: (0.38 * shadowScale * (1.0 - fogT)).clamp(0.0, 0.4),
                ),
              ));
            }
          }
        }
      }

      // Optional emissive/neon glow halo behind glowing meshes (soft radial aura only)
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

      // Render uniform non-wireframe spheres as silky radial-shaded specular 3D spheres!
      if (m.kind == 'sphere' &&
          !m.wireframe &&
          (m.sx - m.sy).abs() < 0.05 &&
          (m.sx - m.sz).abs() < 0.05) {
        final c = toCam(_V3(m.x, m.y, m.z));
        if (c.z >= near && c.z <= far) {
          final centerPx = project(c);
          final rPx = (m.sx * focal / c.z);
          if (centerPx.dx.isFinite &&
              centerPx.dy.isFinite &&
              rPx >= 1.2 &&
              centerPx.dx + rPx >= -20 &&
              centerPx.dx - rPx <= w + 20 &&
              centerPx.dy + rPx >= -20 &&
              centerPx.dy - rPx <= h + 20) {
            final fogT = ((c.z - fogNear) / fogSpan).clamp(0.0, 1.0);
            var baseCol = _parseHex(m.color);
            // Apply dynamic point light tinting
            var pr = 0.0;
            var pg = 0.0;
            var pb = 0.0;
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
                  (0.58 + m.emissive * 0.24).clamp(0.0, 0.90),
                ) ??
                Colors.white;
            final shadeCol = Color.lerp(
                  foggedBase,
                  Colors.black,
                  (0.56 - m.emissive * 0.34).clamp(0.08, 0.66),
                ) ??
                Colors.black;

            // Project sun vector into camera space for live specular highlight direction
            var lx = sunDir.dot(right).clamp(-0.55, 0.55);
            var ly = (-sunDir.dot(camUp)).clamp(-0.55, 0.55);
            if (lx * lx + ly * ly < 0.05) {
              lx = -0.32;
              ly = -0.35;
            }
            polys.add(_DrawPoly(
              points: const [],
              depth: c.z,
              fillColor: foggedBase.withValues(alpha: m.opacity),
              sphereCenter: centerPx,
              sphereRadius: rPx,
              sphereHighlight: hiCol.withValues(alpha: m.opacity),
              sphereShade: shadeCol.withValues(alpha: m.opacity),
              sphereLightOffset: Offset(lx, ly),
              sphereSpecAlpha:
                  (0.82 * (1.0 - fogT * 0.7) * m.opacity).clamp(0.0, 0.9),
              isEightBall: m.id == 'b8' || m.id == 'ball_8',
            ));
          }
        }
        continue;
      }

      final faces = _buildMeshFaces(m);
      for (final f in faces) {
        submitFace(f);
      }
    }

    // 4a. Draw Ground / Road Planes FIRST (never overlaps 3D vehicles or objects!)
    groundPolys.sort((a, b) => b.depth.compareTo(a.depth));
    for (final gp in groundPolys) {
      final path = Path()..moveTo(gp.points.first.dx, gp.points.first.dy);
      for (var i = 1; i < gp.points.length; i++) {
        path.lineTo(gp.points[i].dx, gp.points[i].dy);
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = gp.fillColor
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
      if (gp.strokeColor != null) {
        canvas.drawPath(
          path,
          Paint()
            ..color = gp.strokeColor!
            ..style = PaintingStyle.stroke
            ..strokeWidth = gp.strokeWidth
            ..isAntiAlias = true,
        );
      }
    }

    // 4b. Draw Perspective Ground Grid Lines ON TOP of ground planes
    gridLines.sort((a, b) => b.depth.compareTo(a.depth));
    for (final gl in gridLines) {
      canvas.drawLine(
        gl.a,
        gl.b,
        Paint()
          ..color = gl.color
          ..strokeWidth = gl.width
          ..isAntiAlias = true,
      );
    }

    // 5. Draw Ground Shadows
    for (final sp in shadowPolys) {
      final path = Path()..moveTo(sp.points.first.dx, sp.points.first.dy);
      for (var i = 1; i < sp.points.length; i++) {
        path.lineTo(sp.points[i].dx, sp.points[i].dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = sp.fillColor);
    }

    // 5b. Soft Radial Bloom Auras behind glowing 3D meshes (no solid dot on top!)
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

    // 6. Depth-Sort & Paint All 3D Object Faces & Specular Spheres (Painter's Algorithm: far -> near)
    polys.sort((a, b) => b.depth.compareTo(a.depth));
    for (final poly in polys) {
      if (poly.sphereCenter != null) {
        final c = poly.sphereCenter!;
        final r = poly.sphereRadius;
        final hiCenter = Offset(
          c.dx + poly.sphereLightOffset.dx * r * 0.55,
          c.dy + poly.sphereLightOffset.dy * r * 0.55,
        );
        // Smooth radial 3D sphere shading
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..isAntiAlias = true
            ..shader = ui.Gradient.radial(
              hiCenter,
              r * 1.48,
              [
                poly.sphereHighlight ?? Colors.white,
                poly.fillColor,
                poly.sphereShade ?? Colors.black,
              ],
              const [0.0, 0.44, 1.0],
            ),
        );
        // Iconic white badge on the 8-ball!
        if (poly.isEightBall && r >= 5.0) {
          canvas.drawCircle(
            c,
            r * 0.36,
            Paint()
              ..isAntiAlias = true
              ..color = const Color(0xE6F8FAFC),
          );
          canvas.drawCircle(
            c,
            r * 0.14,
            Paint()
              ..isAntiAlias = true
              ..color = const Color(0xFF0F172A),
          );
        }
        // Crisp glossy specular pinpoint highlight
        if (r >= 3.0 && poly.sphereSpecAlpha > 0.05) {
          final specCenter = Offset(
            c.dx + poly.sphereLightOffset.dx * r * 0.46,
            c.dy + poly.sphereLightOffset.dy * r * 0.46,
          );
          canvas.drawCircle(
            specCenter,
            math.max(1.2, r * 0.22),
            Paint()
              ..isAntiAlias = true
              ..color = Colors.white.withValues(alpha: poly.sphereSpecAlpha),
          );
        }
        // Subtle crisp rim contour
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..isAntiAlias = true
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.85
            ..color = Colors.black.withValues(alpha: 0.26),
        );
        continue;
      }

      final path = Path()..moveTo(poly.points.first.dx, poly.points.first.dy);
      for (var i = 1; i < poly.points.length; i++) {
        path.lineTo(poly.points[i].dx, poly.points[i].dy);
      }
      path.close();
      if (!poly.wireframe) {
        canvas.drawPath(
          path,
          Paint()
            ..color = poly.fillColor
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
      }
      if (poly.strokeColor != null) {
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

    // 7. Paint 3D Particles (sparks, thrusters, ballistic arcs)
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
      final padX = 8.0;
      final padY = 4.0;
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
    void Function(_Face3D) submitFace,
    void Function(_V3, _V3, Color, double) addGridLine,
  ) {
    final halfW = m.sx * 0.5;
    final halfD = m.sz * 0.5;
    final baseCol = _parseHex(m.color, const Color(0xFF0F172A));
    final checker = m.checkerColor != null ? _parseHex(m.checkerColor) : null;

    // Subdivide ground plane into clean perspective tiles so near-clipping & fog are crisp
    final nx = (m.sx / math.max(2.0, m.gridStep)).round().clamp(4, 14);
    final nz = (m.sz / math.max(2.0, m.gridStep)).round().clamp(6, 18);
    final dx = m.sx / nx;
    final dz = m.sz / nz;
    final x0 = m.x - halfW;
    final z0 = m.z - halfD;

    for (var iz = 0; iz < nz; iz++) {
      for (var ix = 0; ix < nx; ix++) {
        final px0 = x0 + ix * dx;
        final pz0 = z0 + iz * dz;
        final col =
            (checker != null && ((ix + iz) & 1) == 1) ? checker : baseCol;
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
          edgeColor: m.gridColor != null
              ? _parseHex(m.gridColor).withValues(alpha: 0.25)
              : null,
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
            _V3(x, m.y + 0.015, z0), _V3(x, m.y + 0.015, z0 + m.sz), gc, 1.0);
      }
      for (var j = 0; j <= linesZ; j++) {
        final z = z0 + j * (m.sz / linesZ);
        addGridLine(
            _V3(x0, m.y + 0.015, z), _V3(x0 + m.sx, m.y + 0.015, z), gc, 1.0);
      }
    }
  }

  _V3 _transformLocal(_V3 v, QudsMesh3D m) {
    var x = v.x * m.sx;
    var y = v.y * m.sy;
    var z = v.z * m.sz;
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

  List<_Face3D> _buildMeshFaces(QudsMesh3D m) {
    final col = _parseHex(m.color);
    final acc = m.accentColor != null
        ? _parseHex(m.accentColor)
        : (Color.lerp(col, Colors.white, 0.28) ?? col);

    List<_Face3D> boxFaces(
      double ox,
      double oy,
      double oz,
      double bx,
      double by,
      double bz,
      Color c, {
      double? em,
      Color? edge,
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
      return [
        _Face3D([v[0], v[3], v[2], v[1]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            edgeColor: edge),
        _Face3D([v[4], v[5], v[6], v[7]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            edgeColor: edge),
        _Face3D([v[3], v[7], v[6], v[2]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            edgeColor: edge),
        _Face3D([v[0], v[1], v[5], v[4]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            edgeColor: edge),
        _Face3D([v[1], v[2], v[6], v[5]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            edgeColor: edge),
        _Face3D([v[4], v[7], v[3], v[0]], c,
            emissive: e,
            wireframe: m.wireframe,
            opacity: m.opacity,
            edgeColor: edge),
      ];
    }

    switch (m.kind) {
      case 'box':
        return boxFaces(0, 0, 0, 1, 1, 1, col,
            edge: acc.withValues(alpha: 0.45));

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
              doubleSided: true),
          _Face3D([v1, v2, top], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true),
          _Face3D([v2, v3, top], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true),
          _Face3D([v3, v0, top], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true),
          _Face3D([v0, v3, v2, v1], col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              doubleSided: true),
        ];

      case 'sphere':
        final faces = <_Face3D>[];
        final rings = math.max(5, (m.segments * 0.65).round());
        final slices = math.max(6, m.segments);
        for (var i = 0; i < rings; i++) {
          final phi0 = -math.pi * 0.5 + math.pi * (i / rings);
          final phi1 = -math.pi * 0.5 + math.pi * ((i + 1) / rings);
          final y0 = math.sin(phi0), r0 = math.cos(phi0);
          final y1 = math.sin(phi1), r1 = math.cos(phi1);
          for (var j = 0; j < slices; j++) {
            final t0 = 2 * math.pi * (j / slices);
            final t1 = 2 * math.pi * ((j + 1) / slices);
            final p00 = _transformLocal(
                _V3(r0 * math.cos(t0), y0, r0 * math.sin(t0)), m);
            final p10 = _transformLocal(
                _V3(r0 * math.cos(t1), y0, r0 * math.sin(t1)), m);
            final p11 = _transformLocal(
                _V3(r1 * math.cos(t1), y1, r1 * math.sin(t1)), m);
            final p01 = _transformLocal(
                _V3(r1 * math.cos(t0), y1, r1 * math.sin(t0)), m);
            faces.add(_Face3D(
              [p00, p01, p11, p10],
              col,
              emissive: m.emissive,
              wireframe: m.wireframe,
              opacity: m.opacity,
              edgeColor: Colors.transparent,
            ));
          }
        }
        return faces;

      case 'cylinder':
        final faces = <_Face3D>[];
        final seg = math.max(6, m.segments);
        final topRing = <_V3>[];
        final botRing = <_V3>[];
        for (var i = 0; i < seg; i++) {
          final a = 2 * math.pi * i / seg;
          final c = math.cos(a), s = math.sin(a);
          topRing.add(_transformLocal(_V3(c, 0.5, s), m));
          botRing.add(_transformLocal(_V3(c, -0.5, s), m));
        }
        for (var i = 0; i < seg; i++) {
          final j = (i + 1) % seg;
          faces.add(_Face3D(
            [botRing[i], topRing[i], topRing[j], botRing[j]],
            col,
            emissive: m.emissive,
            wireframe: m.wireframe,
            opacity: m.opacity,
            doubleSided: true,
          ));
        }
        faces.add(_Face3D(topRing, acc,
            emissive: m.emissive,
            wireframe: m.wireframe,
            opacity: m.opacity,
            doubleSided: true));
        return faces;

      case 'cone':
        final faces = <_Face3D>[];
        final seg = math.max(6, m.segments);
        final apex = _transformLocal(const _V3(0, 0.5, 0), m);
        final base = <_V3>[];
        for (var i = 0; i < seg; i++) {
          final a = 2 * math.pi * i / seg;
          base.add(_transformLocal(_V3(math.cos(a), -0.5, math.sin(a)), m));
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
          ));
        }
        return faces;

      case 'ring':
        final faces = <_Face3D>[];
        final seg = math.max(10, m.segments);
        final tube = (m.sy / math.max(0.2, m.sx)).clamp(0.06, 0.35);
        for (var i = 0; i < seg; i++) {
          final a0 = 2 * math.pi * i / seg;
          final a1 = 2 * math.pi * ((i + 1) % seg) / seg;
          final c0 = math.cos(a0), s0 = math.sin(a0);
          final c1 = math.cos(a1), s1 = math.sin(a1);
          final innerR = 1.0 - tube;
          final outerR = 1.0 + tube;
          final p0 = _transformLocal(_V3(c0 * innerR, s0 * innerR, -tube), m);
          final p1 = _transformLocal(_V3(c0 * outerR, s0 * outerR, -tube), m);
          final p2 = _transformLocal(_V3(c1 * outerR, s1 * outerR, -tube), m);
          final p3 = _transformLocal(_V3(c1 * innerR, s1 * innerR, -tube), m);
          final q0 = _transformLocal(_V3(c0 * innerR, s0 * innerR, tube), m);
          final q1 = _transformLocal(_V3(c0 * outerR, s0 * outerR, tube), m);
          final q2 = _transformLocal(_V3(c1 * outerR, s1 * outerR, tube), m);
          final q3 = _transformLocal(_V3(c1 * innerR, s1 * innerR, tube), m);
          faces.add(_Face3D([p0, p1, p2, p3], col,
              emissive: math.max(0.35, m.emissive), doubleSided: true));
          faces.add(_Face3D([q0, q3, q2, q1], col,
              emissive: math.max(0.35, m.emissive), doubleSided: true));
          faces.add(_Face3D([p1, q1, q2, p2], acc,
              emissive: math.max(0.35, m.emissive), doubleSided: true));
        }
        return faces;

      case 'ship':
        // Sleek multi-part sci-fi starfighter facing +Z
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
        // Nose & fuselage
        faces.add(_Face3D([nose, topMid, leftMid], col,
            emissive: m.emissive, doubleSided: true));
        faces.add(_Face3D([nose, rightMid, topMid], col,
            emissive: m.emissive, doubleSided: true));
        faces.add(_Face3D([nose, leftMid, botMid], col,
            emissive: m.emissive, doubleSided: true));
        faces.add(_Face3D([nose, botMid, rightMid], col,
            emissive: m.emissive, doubleSided: true));
        faces.add(_Face3D([topMid, rearT, rearL, leftMid], col,
            emissive: m.emissive, doubleSided: true));
        faces.add(_Face3D([topMid, rightMid, rearR, rearT], col,
            emissive: m.emissive, doubleSided: true));
        // Swept delta wings
        faces.add(_Face3D([leftMid, rearL, wingL], acc,
            emissive: m.emissive + 0.15, doubleSided: true));
        faces.add(_Face3D([rightMid, wingR, rearR], acc,
            emissive: m.emissive + 0.15, doubleSided: true));
        // Vertical tail fin
        faces.add(_Face3D([topMid, finTop, rearT], acc,
            emissive: m.emissive + 0.1, doubleSided: true));
        // Glowing canopy + twin engine thrusters
        faces.addAll(boxFaces(
            0, 0.22, 0.22, 0.34, 0.18, 0.62, const Color(0xFF7DD3FC),
            em: 0.65));
        faces.addAll(boxFaces(
            -0.24, 0.0, -1.0, 0.22, 0.18, 0.16, const Color(0xFFFDE047),
            em: 0.95));
        faces.addAll(boxFaces(
            0.24, 0.0, -1.0, 0.22, 0.18, 0.16, const Color(0xFFFDE047),
            em: 0.95));
        return faces;

      case 'car':
        // Futuristic low-poly neon sports car facing +Z
        final faces = <_Face3D>[];
        // Main body chassis
        faces.addAll(boxFaces(0, 0.22, 0, 1.35, 0.36, 2.5, col, edge: acc));
        // Sleek cabin / windshield
        faces.addAll(boxFaces(0, 0.54, -0.1, 1.02, 0.32, 1.2, acc, em: 0.25));
        // Rear spoiler wing
        faces.addAll(boxFaces(0, 0.68, -1.12, 1.42, 0.08, 0.26, acc, em: 0.3));
        // 4 Wheels
        const wheelCol = Color(0xFF0F172A);
        faces.addAll(boxFaces(-0.72, 0.16, 0.78, 0.22, 0.34, 0.48, wheelCol));
        faces.addAll(boxFaces(0.72, 0.16, 0.78, 0.22, 0.34, 0.48, wheelCol));
        faces.addAll(boxFaces(-0.72, 0.16, -0.78, 0.22, 0.34, 0.48, wheelCol));
        faces.addAll(boxFaces(0.72, 0.16, -0.78, 0.22, 0.34, 0.48, wheelCol));
        // Glowing neon taillights
        faces.addAll(boxFaces(
            -0.44, 0.28, -1.27, 0.34, 0.12, 0.06, const Color(0xFFFF1E56),
            em: 0.95));
        faces.addAll(boxFaces(
            0.44, 0.28, -1.27, 0.34, 0.12, 0.06, const Color(0xFFFF1E56),
            em: 0.95));
        // Glowing front headlights
        faces.addAll(boxFaces(
            -0.44, 0.26, 1.27, 0.28, 0.10, 0.06, const Color(0xFFFEF08A),
            em: 0.95));
        faces.addAll(boxFaces(
            0.44, 0.26, 1.27, 0.28, 0.10, 0.06, const Color(0xFFFEF08A),
            em: 0.95));
        return faces;

      default:
        return boxFaces(0, 0, 0, 1, 1, 1, col);
    }
  }

  @override
  bool shouldRepaint(covariant _QudsGame3DPainter oldDelegate) =>
      !identical(oldDelegate.scene, scene);
}
