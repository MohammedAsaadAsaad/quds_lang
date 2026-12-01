/// Built-in `quds:physics` 2D & 3D Rigid-Body Physics Engine for the embedded
/// Quds Interpreter (pure Dart, zero `dart:io` dependencies, 60fps-ready).
///
/// Dramatically reduces boilerplate in 2D & 3D Quds games and physics labs by
/// providing persistent multi-substep rigid-body worlds, sphere/box/plane
/// collisions, Hooke springs, raycasting, overlap queries, and ballistic arcs.
library;

import 'dart:math' as math;

import '../source.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'values.dart';

/// One rigid body (sphere or axis-aligned box) inside a [QudsPhysicsWorld].
class QudsPhysicsBody {
  QudsPhysicsBody({
    required this.id,
    required this.shape, // 'sphere' | 'box'
    required this.x,
    required this.y,
    required this.z,
    this.vx = 0.0,
    this.vy = 0.0,
    this.vz = 0.0,
    this.fx = 0.0,
    this.fy = 0.0,
    this.fz = 0.0,
    this.radius = 0.5,
    this.w = 1.0,
    this.h = 1.0,
    this.d = 1.0,
    this.mass = 1.0,
    this.restitution = 0.55,
    this.friction = 0.25,
    this.isStatic = false,
    this.tag = '',
    this.color,
    this.accent,
    this.material = 'auto',
    this.roughness,
    this.metallic,
    this.emissive,
    this.glow,
    this.texture,
  });

  final String id;
  final String shape;
  double x;
  double y;
  double z;
  double vx;
  double vy;
  double vz;
  double fx;
  double fy;
  double fz;
  double radius;
  double w;
  double h;
  double d;
  double mass;
  double restitution;
  double friction;
  bool isStatic;
  String tag;
  String? color;
  String? accent;
  String material;
  double? roughness;
  double? metallic;
  double? emissive;
  bool? glow;
  String? texture;
  bool grounded = false;
  bool alive = true;

  double get invMass => (isStatic || mass <= 0.0) ? 0.0 : 1.0 / mass;

  double get speed => math.sqrt(vx * vx + vy * vy + vz * vz);

  QudsNamespace toQudsMap() =>
      QudsNamespace('PhysicsBody($id)', <String, Object?>{
        'id': id,
        'shape': shape,
        'x': x,
        'y': y,
        'z': z,
        'vx': vx,
        'vy': vy,
        'vz': vz,
        'radius': radius,
        'w': w,
        'h': h,
        'd': d,
        'mass': mass,
        'fixed': isStatic,
        'tag': tag,
        'speed': speed,
        'grounded': grounded,
        'alive': alive,
        'material': material,
        if (color != null) 'color': color,
        if (accent != null) 'accent': accent,
        if (roughness != null) 'roughness': roughness,
        if (metallic != null) 'metallic': metallic,
        if (emissive != null) 'emissive': emissive,
        if (glow != null) 'glow': glow,
        if (texture != null) 'texture': texture,
      });
}

class QudsPhysicsPlane {
  QudsPhysicsPlane({
    required this.id,
    required this.nx,
    required this.ny,
    required this.nz,
    required this.offset,
    this.restitution = 0.5,
    this.friction = 0.3,
    this.tag = 'ground',
  });

  final String id;
  final double nx;
  final double ny;
  final double nz;
  final double offset;
  final double restitution;
  final double friction;
  final String tag;
}

class QudsPhysicsSpring {
  QudsPhysicsSpring({
    required this.idA,
    required this.idB,
    required this.restLength,
    required this.stiffness,
    required this.damping,
  });

  final String idA;
  final String idB;
  final double restLength;
  final double stiffness;
  final double damping;
}

/// Persistent 2D/3D Rigid-Body Physics World.
class QudsPhysicsWorld {
  QudsPhysicsWorld({
    required this.id,
    this.gx = 0.0,
    this.gy = -9.81,
    this.gz = 0.0,
    this.damping = 0.996,
    this.substeps = 4,
    this.bounds,
  });

  final String id;
  double gx;
  double gy;
  double gz;
  double damping;
  int substeps;
  List<double>? bounds; // [minX, maxX, minY, maxY, minZ, maxZ]

  final Map<String, QudsPhysicsBody> bodies = <String, QudsPhysicsBody>{};
  final Map<String, QudsPhysicsPlane> planes = <String, QudsPhysicsPlane>{};
  final List<QudsPhysicsSpring> springs = <QudsPhysicsSpring>[];
  final Map<String, (String, String, QudsCallable, double)> hitHandlers =
      <String, (String, String, QudsCallable, double)>{};

  void reset() {
    bodies.clear();
    planes.clear();
    springs.clear();
  }

  List<QudsNamespace> step(double dt) {
    final safeDt = dt.clamp(0.0001, 0.05);
    final steps = substeps.clamp(1, 12);
    final subDt = safeDt / steps;
    final bodyList = [
      for (final b in bodies.values)
        if (b.alive) b,
    ];
    for (final b in bodyList) {
      b.grounded = false;
    }

    final events = <QudsNamespace>[];
    final seenPairs = <String>{};

    void recordEvent(
      String idA,
      String idB,
      String tagA,
      String tagB,
      double impact,
      double nx,
      double ny,
      double nz,
      double px,
      double py,
      double pz,
    ) {
      final key = idA.compareTo(idB) <= 0 ? '$idA|$idB' : '$idB|$idA';
      if (seenPairs.add(key)) {
        events.add(QudsNamespace('CollisionEvent', <String, Object?>{
          'a': idA,
          'b': idB,
          'tagA': tagA,
          'tagB': tagB,
          'impact': impact,
          'nx': nx,
          'ny': ny,
          'nz': nz,
          'x': px,
          'y': py,
          'z': pz,
        }));
      }
    }

    final subDamp = math.pow(damping.clamp(0.85, 1.0), 1.0 / steps).toDouble();

    for (var s = 0; s < steps; s++) {
      // 1. Apply Hooke springs
      for (final sp in springs) {
        final a = bodies[sp.idA];
        final b = bodies[sp.idB];
        if (a == null || b == null || !a.alive || !b.alive) continue;
        final dx = b.x - a.x;
        final dy = b.y - a.y;
        final dz = b.z - a.z;
        final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
        if (dist < 1e-6) continue;
        final nx = dx / dist;
        final ny = dy / dist;
        final nz = dz / dist;
        final stretch = dist - sp.restLength;
        final rvx = b.vx - a.vx;
        final rvy = b.vy - a.vy;
        final rvz = b.vz - a.vz;
        final relVel = rvx * nx + rvy * ny + rvz * nz;
        final forceMag = sp.stiffness * stretch + sp.damping * relVel;
        if (!a.isStatic) {
          a.fx += nx * forceMag;
          a.fy += ny * forceMag;
          a.fz += nz * forceMag;
        }
        if (!b.isStatic) {
          b.fx -= nx * forceMag;
          b.fy -= ny * forceMag;
          b.fz -= nz * forceMag;
        }
      }

      // 2. Semi-Implicit Euler integration
      for (final b in bodyList) {
        if (b.isStatic) continue;
        final invM = b.invMass;
        b.vx = (b.vx + (gx + b.fx * invM) * subDt) * subDamp;
        b.vy = (b.vy + (gy + b.fy * invM) * subDt) * subDamp;
        b.vz = (b.vz + (gz + b.fz * invM) * subDt) * subDamp;
        b.x += b.vx * subDt;
        b.y += b.vy * subDt;
        b.z += b.vz * subDt;
        b.fx = 0.0;
        b.fy = 0.0;
        b.fz = 0.0;
      }

      // 3. Body <-> Plane collisions
      for (final b in bodyList) {
        if (b.isStatic) continue;
        for (final pl in planes.values) {
          final signedDist =
              b.x * pl.nx + b.y * pl.ny + b.z * pl.nz - pl.offset;
          final extent = b.shape == 'sphere'
              ? b.radius
              : (b.w * 0.5 * pl.nx.abs() +
                  b.h * 0.5 * pl.ny.abs() +
                  b.d * 0.5 * pl.nz.abs());
          final pen = extent - signedDist;
          if (pen > 0.0) {
            b.x += pl.nx * pen;
            b.y += pl.ny * pen;
            b.z += pl.nz * pen;
            final vn = b.vx * pl.nx + b.vy * pl.ny + b.vz * pl.nz;
            if (pl.ny > 0.55) {
              b.grounded = true;
            }
            if (vn < 0.0) {
              final e = math.min(b.restitution, pl.restitution);
              final j = -(1.0 + e) * vn;
              b.vx += pl.nx * j;
              b.vy += pl.ny * j;
              b.vz += pl.nz * j;
              // Tangential friction
              final tvx =
                  b.vx - pl.nx * (b.vx * pl.nx + b.vy * pl.ny + b.vz * pl.nz);
              final tvy =
                  b.vy - pl.ny * (b.vx * pl.nx + b.vy * pl.ny + b.vz * pl.nz);
              final tvz =
                  b.vz - pl.nz * (b.vx * pl.nx + b.vy * pl.ny + b.vz * pl.nz);
              final mu = (b.friction + pl.friction) * 0.5;
              final drag = (1.0 - mu * subDt * 12.0).clamp(0.5, 1.0);
              b.vx = b.vx - tvx * (1.0 - drag);
              b.vy = b.vy - tvy * (1.0 - drag);
              b.vz = b.vz - tvz * (1.0 - drag);
              if (-vn > 0.6) {
                recordEvent(
                  b.id,
                  pl.id,
                  b.tag,
                  pl.tag,
                  -vn,
                  pl.nx,
                  pl.ny,
                  pl.nz,
                  b.x - pl.nx * extent,
                  b.y - pl.ny * extent,
                  b.z - pl.nz * extent,
                );
              }
            }
          }
        }
      }

      // 4. Pairwise Body <-> Body collisions
      final count = bodyList.length;
      for (var i = 0; i < count; i++) {
        final a = bodyList[i];
        for (var j = i + 1; j < count; j++) {
          final b = bodyList[j];
          if (a.isStatic && b.isStatic) continue;

          if (a.shape == 'sphere' && b.shape == 'sphere') {
            _resolveSphereSphere(a, b, recordEvent);
          } else if (a.shape == 'sphere' && b.shape == 'box') {
            _resolveSphereBox(a, b, recordEvent);
          } else if (a.shape == 'box' && b.shape == 'sphere') {
            _resolveSphereBox(b, a, recordEvent);
          } else {
            _resolveBoxBox(a, b, recordEvent);
          }
        }
      }

      // 5. Optional world bounds clamping
      final bnd = bounds;
      if (bnd != null && bnd.length >= 6) {
        final minX = bnd[0], maxX = bnd[1];
        final minY = bnd[2], maxY = bnd[3];
        final minZ = bnd[4], maxZ = bnd[5];
        for (final b in bodyList) {
          if (b.isStatic) continue;
          final hx = b.shape == 'sphere' ? b.radius : b.w * 0.5;
          final hy = b.shape == 'sphere' ? b.radius : b.h * 0.5;
          final hz = b.shape == 'sphere' ? b.radius : b.d * 0.5;
          if (b.x - hx < minX) {
            b.x = minX + hx;
            if (b.vx < 0) {
              final imp = -b.vx;
              b.vx = imp * b.restitution;
              if (imp > 0.4) {
                recordEvent(b.id, 'bound_minX', b.tag, 'cushion', imp, 1, 0, 0,
                    minX, b.y, b.z);
              }
            }
          } else if (b.x + hx > maxX) {
            b.x = maxX - hx;
            if (b.vx > 0) {
              final imp = b.vx;
              b.vx = -imp * b.restitution;
              if (imp > 0.4) {
                recordEvent(b.id, 'bound_maxX', b.tag, 'cushion', imp, -1, 0, 0,
                    maxX, b.y, b.z);
              }
            }
          }
          if (b.y - hy < minY) {
            b.y = minY + hy;
            b.grounded = true;
            if (b.vy < 0) {
              final imp = -b.vy;
              b.vy = imp * b.restitution;
              if (imp > 0.4) {
                recordEvent(b.id, 'bound_minY', b.tag, 'cushion', imp, 0, 1, 0,
                    b.x, minY, b.z);
              }
            }
          } else if (b.y + hy > maxY) {
            b.y = maxY - hy;
            if (b.vy > 0) {
              final imp = b.vy;
              b.vy = -imp * b.restitution;
              if (imp > 0.4) {
                recordEvent(b.id, 'bound_maxY', b.tag, 'cushion', imp, 0, -1, 0,
                    b.x, maxY, b.z);
              }
            }
          }
          if (b.z - hz < minZ) {
            b.z = minZ + hz;
            if (b.vz < 0) {
              final imp = -b.vz;
              b.vz = imp * b.restitution;
              if (imp > 0.4) {
                recordEvent(b.id, 'bound_minZ', b.tag, 'cushion', imp, 0, 0, 1,
                    b.x, b.y, minZ);
              }
            }
          } else if (b.z + hz > maxZ) {
            b.z = maxZ - hz;
            if (b.vz > 0) {
              final imp = b.vz;
              b.vz = -imp * b.restitution;
              if (imp > 0.4) {
                recordEvent(b.id, 'bound_maxZ', b.tag, 'cushion', imp, 0, 0, -1,
                    b.x, b.y, maxZ);
              }
            }
          }
        }
      }
    }

    return events;
  }

  void _applyPairImpulse(
    QudsPhysicsBody a,
    QudsPhysicsBody b,
    double nx,
    double ny,
    double nz,
    double pen,
    double px,
    double py,
    double pz,
    void Function(String, String, String, String, double, double, double,
            double, double, double, double)
        recordEvent,
  ) {
    final invA = a.invMass;
    final invB = b.invMass;
    final invSum = invA + invB;
    if (invSum <= 0.0) return;

    // Positional correction
    const percent = 0.82;
    const slop = 0.002;
    final corr = math.max(pen - slop, 0.0) / invSum * percent;
    a.x -= nx * corr * invA;
    a.y -= ny * corr * invA;
    a.z -= nz * corr * invA;
    b.x += nx * corr * invB;
    b.y += ny * corr * invB;
    b.z += nz * corr * invB;

    if (ny > 0.55 && !b.isStatic) b.grounded = true;
    if (ny < -0.55 && !a.isStatic) a.grounded = true;

    final rvx = b.vx - a.vx;
    final rvy = b.vy - a.vy;
    final rvz = b.vz - a.vz;
    final velAlongNormal = rvx * nx + rvy * ny + rvz * nz;
    if (velAlongNormal > 0.0) return;

    final e = math.min(a.restitution, b.restitution);
    final j = -(1.0 + e) * velAlongNormal / invSum;
    final ix = j * nx;
    final iy = j * ny;
    final iz = j * nz;

    a.vx -= ix * invA;
    a.vy -= iy * invA;
    a.vz -= iz * invA;
    b.vx += ix * invB;
    b.vy += iy * invB;
    b.vz += iz * invB;

    // Coulomb friction impulse
    final rvx2 = b.vx - a.vx;
    final rvy2 = b.vy - a.vy;
    final rvz2 = b.vz - a.vz;
    final vn2 = rvx2 * nx + rvy2 * ny + rvz2 * nz;
    var tx = rvx2 - nx * vn2;
    var ty = rvy2 - ny * vn2;
    var tz = rvz2 - nz * vn2;
    final tLen = math.sqrt(tx * tx + ty * ty + tz * tz);
    if (tLen > 1e-6 && j > 1e-9) {
      tx /= tLen;
      ty /= tLen;
      tz /= tLen;
      final jt = -(rvx2 * tx + rvy2 * ty + rvz2 * tz) / invSum;
      final mu = math.max(0.0, (a.friction + b.friction) * 0.5);
      final maxF = j * mu;
      if (maxF > 0.0) {
        final clampedJt = jt.clamp(-maxF, maxF);
        a.vx -= tx * clampedJt * invA;
        a.vy -= ty * clampedJt * invA;
        a.vz -= tz * clampedJt * invA;
        b.vx += tx * clampedJt * invB;
        b.vy += ty * clampedJt * invB;
        b.vz += tz * clampedJt * invB;
      }
    }

    recordEvent(
      a.id,
      b.id,
      a.tag,
      b.tag,
      -velAlongNormal,
      nx,
      ny,
      nz,
      px,
      py,
      pz,
    );
  }

  void _resolveSphereSphere(
    QudsPhysicsBody a,
    QudsPhysicsBody b,
    void Function(String, String, String, String, double, double, double,
            double, double, double, double)
        recordEvent,
  ) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final dz = b.z - a.z;
    final rSum = a.radius + b.radius;
    final distSq = dx * dx + dy * dy + dz * dz;
    if (distSq >= rSum * rSum) return;
    final dist = math.sqrt(distSq);
    final nx = dist > 1e-6 ? dx / dist : 0.0;
    final ny = dist > 1e-6 ? dy / dist : 1.0;
    final nz = dist > 1e-6 ? dz / dist : 0.0;
    final pen = rSum - dist;
    _applyPairImpulse(
      a,
      b,
      nx,
      ny,
      nz,
      pen,
      a.x + nx * a.radius,
      a.y + ny * a.radius,
      a.z + nz * a.radius,
      recordEvent,
    );
  }

  void _resolveSphereBox(
    QudsPhysicsBody sph,
    QudsPhysicsBody box,
    void Function(String, String, String, String, double, double, double,
            double, double, double, double)
        recordEvent,
  ) {
    final hx = box.w * 0.5;
    final hy = box.h * 0.5;
    final hz = box.d * 0.5;
    final cx = sph.x.clamp(box.x - hx, box.x + hx);
    final cy = sph.y.clamp(box.y - hy, box.y + hy);
    final cz = sph.z.clamp(box.z - hz, box.z + hz);
    final dx = sph.x - cx;
    final dy = sph.y - cy;
    final dz = sph.z - cz;
    final distSq = dx * dx + dy * dy + dz * dz;
    if (distSq >= sph.radius * sph.radius) return;

    double nx, ny, nz, pen;
    if (distSq > 1e-10) {
      final dist = math.sqrt(distSq);
      nx = dx / dist;
      ny = dy / dist;
      nz = dz / dist;
      pen = sph.radius - dist;
    } else {
      // Center is inside box: push along shallowest axis
      final ox = hx - (sph.x - box.x).abs();
      final oy = hy - (sph.y - box.y).abs();
      final oz = hz - (sph.z - box.z).abs();
      if (oy <= ox && oy <= oz) {
        nx = 0.0;
        ny = sph.y >= box.y ? 1.0 : -1.0;
        nz = 0.0;
        pen = oy + sph.radius;
      } else if (ox <= oz) {
        nx = sph.x >= box.x ? 1.0 : -1.0;
        ny = 0.0;
        nz = 0.0;
        pen = ox + sph.radius;
      } else {
        nx = 0.0;
        ny = 0.0;
        nz = sph.z >= box.z ? 1.0 : -1.0;
        pen = oz + sph.radius;
      }
    }
    // Normal points from box -> sph, so pass (box, sph)
    _applyPairImpulse(
      box,
      sph,
      nx,
      ny,
      nz,
      pen,
      cx,
      cy,
      cz,
      recordEvent,
    );
  }

  void _resolveBoxBox(
    QudsPhysicsBody a,
    QudsPhysicsBody b,
    void Function(String, String, String, String, double, double, double,
            double, double, double, double)
        recordEvent,
  ) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final dz = b.z - a.z;
    final ox = (a.w + b.w) * 0.5 - dx.abs();
    if (ox <= 0.0) return;
    final oy = (a.h + b.h) * 0.5 - dy.abs();
    if (oy <= 0.0) return;
    final oz = (a.d + b.d) * 0.5 - dz.abs();
    if (oz <= 0.0) return;

    double nx = 0.0, ny = 0.0, nz = 0.0, pen;
    if (oy <= ox && oy <= oz) {
      ny = dy >= 0.0 ? 1.0 : -1.0;
      pen = oy;
    } else if (ox <= oz) {
      nx = dx >= 0.0 ? 1.0 : -1.0;
      pen = ox;
    } else {
      nz = dz >= 0.0 ? 1.0 : -1.0;
      pen = oz;
    }
    _applyPairImpulse(
      a,
      b,
      nx,
      ny,
      nz,
      pen,
      (a.x + b.x) * 0.5,
      (a.y + b.y) * 0.5,
      (a.z + b.z) * 0.5,
      recordEvent,
    );
  }

  /// Casts a 3D ray against all active spheres and boxes and returns closest hit.
  QudsNamespace raycast(
    double ox,
    double oy,
    double oz,
    double dx,
    double dy,
    double dz,
    double maxDist,
  ) {
    final len = math.sqrt(dx * dx + dy * dy + dz * dz);
    if (len < 1e-8) {
      return QudsNamespace('RaycastHit', const <String, Object?>{'hit': false});
    }
    final ux = dx / len, uy = dy / len, uz = dz / len;
    var bestT = maxDist;
    QudsPhysicsBody? bestBody;
    var bestNx = 0.0, bestNy = 1.0, bestNz = 0.0;

    for (final b in bodies.values) {
      if (!b.alive) continue;
      if (b.shape == 'sphere') {
        final ocx = ox - b.x, ocy = oy - b.y, ocz = oz - b.z;
        final bCoef = ocx * ux + ocy * uy + ocz * uz;
        final cCoef = ocx * ocx + ocy * ocy + ocz * ocz - b.radius * b.radius;
        final disc = bCoef * bCoef - cCoef;
        if (disc < 0.0) continue;
        final t = -bCoef - math.sqrt(disc);
        if (t > 1e-4 && t < bestT) {
          bestT = t;
          bestBody = b;
          final hx = ox + ux * t - b.x;
          final hy = oy + uy * t - b.y;
          final hz = oz + uz * t - b.z;
          final hl = math.sqrt(hx * hx + hy * hy + hz * hz);
          if (hl > 1e-6) {
            bestNx = hx / hl;
            bestNy = hy / hl;
            bestNz = hz / hl;
          }
        }
      } else {
        // Slab AABB ray intersection
        final minX = b.x - b.w * 0.5, maxX = b.x + b.w * 0.5;
        final minY = b.y - b.h * 0.5, maxY = b.y + b.h * 0.5;
        final minZ = b.z - b.d * 0.5, maxZ = b.z + b.d * 0.5;
        var tMin = 0.0;
        var tMax = bestT;
        var nx = 0.0, ny = 0.0, nz = 0.0;

        bool slab(double o, double d, double mn, double mx, int axis) {
          if (d.abs() < 1e-8) {
            return o >= mn && o <= mx;
          }
          var t1 = (mn - o) / d;
          var t2 = (mx - o) / d;
          var sign = -1.0;
          if (t1 > t2) {
            final tmp = t1;
            t1 = t2;
            t2 = tmp;
            sign = 1.0;
          }
          if (t1 > tMin) {
            tMin = t1;
            nx = axis == 0 ? sign : 0.0;
            ny = axis == 1 ? sign : 0.0;
            nz = axis == 2 ? sign : 0.0;
          }
          if (t2 < tMax) tMax = t2;
          return tMin <= tMax;
        }

        if (slab(ox, ux, minX, maxX, 0) &&
            slab(oy, uy, minY, maxY, 1) &&
            slab(oz, uz, minZ, maxZ, 2)) {
          if (tMin > 1e-4 && tMin < bestT) {
            bestT = tMin;
            bestBody = b;
            bestNx = nx;
            bestNy = ny;
            bestNz = nz;
          }
        }
      }
    }

    if (bestBody == null) {
      return QudsNamespace('RaycastHit', const <String, Object?>{'hit': false});
    }
    return QudsNamespace('RaycastHit', <String, Object?>{
      'hit': true,
      'id': bestBody.id,
      'tag': bestBody.tag,
      'dist': bestT,
      'x': ox + ux * bestT,
      'y': oy + uy * bestT,
      'z': oz + uz * bestT,
      'nx': bestNx,
      'ny': bestNy,
      'nz': bestNz,
    });
  }

  /// Checks whether all alive dynamic bodies are slower than [threshold],
  /// optionally zeroing micro-velocities for crisp table-game settling.
  bool allStopped({double threshold = 0.14, bool sleep = true}) {
    var stopped = true;
    for (final b in bodies.values) {
      if (!b.alive || b.isStatic) continue;
      final spd = b.speed;
      if (spd > threshold) {
        stopped = false;
      } else if (sleep && spd > 0.0) {
        b.vx = 0.0;
        b.vy = 0.0;
        b.vz = 0.0;
      }
    }
    return stopped;
  }

  /// Swept-sphere cast against alive sphere bodies and world bounds.
  /// Ideal for 2D/3D Billiards, Carrom, and Golf ghost-ball & deflection aiming.
  QudsNamespace sphereCast(
    double ox,
    double oy,
    double oz,
    double dx,
    double dy,
    double dz,
    double radius,
    double maxDist, {
    String? excludeId,
  }) {
    final len = math.sqrt(dx * dx + dy * dy + dz * dz);
    if (len < 1e-8) {
      return QudsNamespace('SphereCastHit', const <String, Object?>{
        'hit': false,
        'kind': 'none',
      });
    }
    final ux = dx / len, uy = dy / len, uz = dz / len;
    var bestT = maxDist;
    var hitKind = 'none';
    var hitId = '';
    var hitTag = '';
    var bestNx = 0.0, bestNy = 0.0, bestNz = 0.0;

    // 1. Test against table / world bounds (shrunk by sphere radius)
    final bnd = bounds;
    if (bnd != null && bnd.length >= 6) {
      final minX = bnd[0] + radius, maxX = bnd[1] - radius;
      final minY = bnd[2] + radius, maxY = bnd[3] - radius;
      final minZ = bnd[4] + radius, maxZ = bnd[5] - radius;

      void testPlane(double coord, double dir, double limit, double nx,
          double ny, double nz) {
        if (dir.abs() < 1e-8) return;
        final t = (limit - coord) / dir;
        if (t > 1e-4 && t < bestT) {
          // Verify other axes stay roughly inside bounds
          final px = ox + ux * t;
          final py = oy + uy * t;
          final pz = oz + uz * t;
          if (px >= minX - 0.05 &&
              px <= maxX + 0.05 &&
              py >= minY - 0.05 &&
              py <= maxY + 0.05 &&
              pz >= minZ - 0.05 &&
              pz <= maxZ + 0.05) {
            bestT = t;
            hitKind = 'bound';
            hitId = 'cushion';
            hitTag = 'cushion';
            bestNx = nx;
            bestNy = ny;
            bestNz = nz;
          }
        }
      }

      if (ux < 0) testPlane(ox, ux, minX, 1, 0, 0);
      if (ux > 0) testPlane(ox, ux, maxX, -1, 0, 0);
      if (uy < 0) testPlane(oy, uy, minY, 0, 1, 0);
      if (uy > 0) testPlane(oy, uy, maxY, 0, -1, 0);
      if (uz < 0) testPlane(oz, uz, minZ, 0, 0, 1);
      if (uz > 0) testPlane(oz, uz, maxZ, 0, 0, -1);
    }

    // 2. Test against alive sphere bodies (inflated radius = radius + b.radius)
    for (final b in bodies.values) {
      if (!b.alive || b.id == excludeId || b.shape != 'sphere') continue;
      final sumR = radius + b.radius;
      final ocx = ox - b.x, ocy = oy - b.y, ocz = oz - b.z;
      final bCoef = ocx * ux + ocy * uy + ocz * uz;
      final cCoef = ocx * ocx + ocy * ocy + ocz * ocz - sumR * sumR;
      final disc = bCoef * bCoef - cCoef;
      if (disc < 0.0) continue;
      final t = -bCoef - math.sqrt(disc);
      if (t > 1e-4 && t < bestT) {
        bestT = t;
        hitKind = 'body';
        hitId = b.id;
        hitTag = b.tag;
        final hx = (ox + ux * t) - b.x;
        final hy = (oy + uy * t) - b.y;
        final hz = (oz + uz * t) - b.z;
        final hl = math.sqrt(hx * hx + hy * hy + hz * hz);
        if (hl > 1e-6) {
          bestNx = hx / hl;
          bestNy = hy / hl;
          bestNz = hz / hl;
        }
      }
    }

    if (hitKind == 'none') {
      return QudsNamespace('SphereCastHit', <String, Object?>{
        'hit': false,
        'kind': 'none',
        'dist': maxDist,
        'x': ox + ux * maxDist,
        'y': oy + uy * maxDist,
        'z': oz + uz * maxDist,
        'nx': 0.0,
        'ny': 0.0,
        'nz': 0.0,
        'targetDx': ux,
        'targetDy': uy,
        'targetDz': uz,
        'cueDx': ux,
        'cueDy': uy,
        'cueDz': uz,
      });
    }

    final gx = ox + ux * bestT;
    final gy = oy + uy * bestT;
    final gz = oz + uz * bestT;

    // For a body hit, target travels along (-nx, -ny, -nz); cue deflects tangentially.
    // For a bound hit, reflected cue vector is u - 2*(u.n)*n.
    double tdx, tdy, tdz;
    double cdx, cdy, cdz;
    if (hitKind == 'body') {
      tdx = -bestNx;
      tdy = -bestNy;
      tdz = -bestNz;
      final dotN = ux * bestNx + uy * bestNy + uz * bestNz;
      final tx = ux - dotN * bestNx;
      final ty = uy - dotN * bestNy;
      final tz = uz - dotN * bestNz;
      final tl = math.sqrt(tx * tx + ty * ty + tz * tz);
      if (tl > 1e-5) {
        cdx = tx / tl;
        cdy = ty / tl;
        cdz = tz / tl;
      } else {
        cdx = 0.0;
        cdy = 0.0;
        cdz = 0.0;
      }
    } else {
      final dotN = ux * bestNx + uy * bestNy + uz * bestNz;
      tdx = ux - 2.0 * dotN * bestNx;
      tdy = uy - 2.0 * dotN * bestNy;
      tdz = uz - 2.0 * dotN * bestNz;
      cdx = tdx;
      cdy = tdy;
      cdz = tdz;
    }

    return QudsNamespace('SphereCastHit', <String, Object?>{
      'hit': true,
      'kind': hitKind,
      'id': hitId,
      'tag': hitTag,
      'dist': bestT,
      'x': gx,
      'y': gy,
      'z': gz,
      'nx': bestNx,
      'ny': bestNy,
      'nz': bestNz,
      'targetDx': tdx,
      'targetDy': tdy,
      'targetDz': tdz,
      'cueDx': cdx,
      'cueDy': cdy,
      'cueDz': cdz,
    });
  }
}

/// Builds the built-in `quds:physics` [QudsHostModule].
QudsHostModule buildQudsPhysicsModule({
  Map<String, Object?>? persistentState,
}) {
  final stateStore = persistentState ?? <String, Object?>{};
  final builder = QudsHostModule.builder(
    'quds:physics',
    description:
        'Built-in 2D/3D Rigid-Body Physics Engine (worlds, spheres, boxes, planes, springs, collisions, raycasts & ballistic arcs).',
  );

  (double, double, double) vec3(Object? raw, SourceSpan span,
      {double dx = 0.0, double dy = 0.0, double dz = 0.0}) {
    if (raw == null) return (dx, dy, dz);
    if (raw is List) {
      final x = raw.isNotEmpty ? _num(raw[0], span) : dx;
      final y = raw.length > 1 ? _num(raw[1], span) : dy;
      final z = raw.length > 2 ? _num(raw[2], span) : dz;
      return (x, y, z);
    }
    if (raw is Map) {
      final x = raw['x'] != null ? _num(raw['x'], span) : dx;
      final y = raw['y'] != null ? _num(raw['y'], span) : dy;
      final z = raw['z'] != null ? _num(raw['z'], span) : dz;
      return (x, y, z);
    }
    throw QudsRuntimeException(
      'Expected [x, y] or [x, y, z] vector in quds:physics.',
      span,
    );
  }

  QudsNamespace wrapWorld(QudsPhysicsWorld world) {
    late final QudsNamespace obj;
    obj = QudsNamespace('PhysicsWorld(${world.id})', <String, Object?>{
      '__quds_physics_world__': world,
      'id': world.id,
      'reset': QudsNativeFunction('world.reset', (p, n, c) {
        world.reset();
        return obj;
      }),
      'setGravity': QudsNativeFunction('world.setGravity', (p, n, c) {
        if (p.length >= 3) {
          world.gx = _num(p[0], c.span);
          world.gy = _num(p[1], c.span);
          world.gz = _num(p[2], c.span);
        } else if (p.length == 2) {
          world.gx = _num(p[0], c.span);
          world.gy = _num(p[1], c.span);
        } else if (p.length == 1) {
          final g = vec3(p[0], c.span);
          world.gx = g.$1;
          world.gy = g.$2;
          world.gz = g.$3;
        }
        return obj;
      }),
      'sphere': QudsNativeFunction('world.sphere', (p, n, c) {
        final id = '${p[0]}';
        final existing = world.bodies[id];
        if (existing != null && n['replace'] != true) {
          return existing.toQudsMap();
        }
        final pos = vec3(n['pos'] ?? (p.length > 1 ? p[1] : null), c.span);
        final vel = vec3(n['vel'], c.span);
        final r =
            _num(n['radius'] ?? n['r'] ?? (p.length > 2 ? p[2] : 0.5), c.span);
        final b = QudsPhysicsBody(
          id: id,
          shape: 'sphere',
          x: pos.$1,
          y: pos.$2,
          z: pos.$3,
          vx: vel.$1,
          vy: vel.$2,
          vz: vel.$3,
          radius: r,
          w: r * 2,
          h: r * 2,
          d: r * 2,
          mass: _num(n['mass'] ?? 1.0, c.span),
          restitution: _num(n['restitution'] ?? 0.6, c.span),
          friction: _num(n['friction'] ?? 0.22, c.span),
          isStatic: (n['fixed'] as bool?) ?? (n['static'] as bool?) ?? false,
          tag: (n['tag'] as String?) ?? '',
          color: n['color'] as String?,
          accent: (n['accent'] as String?) ?? (n['accentColor'] as String?),
          material: (n['material'] as String?) ?? 'auto',
          roughness: n['roughness'] is num
              ? (n['roughness'] as num).toDouble().clamp(0.04, 1.0)
              : null,
          metallic: n['metallic'] is num
              ? (n['metallic'] as num).toDouble().clamp(0.0, 1.0)
              : null,
          emissive: n['emissive'] is num
              ? (n['emissive'] as num).toDouble().clamp(0.0, 1.0)
              : null,
          glow: n['glow'] as bool?,
          texture: (n['texture'] as String?) ?? (n['image'] as String?),
        );
        world.bodies[id] = b;
        return b.toQudsMap();
      }),
      'box': QudsNativeFunction('world.box', (p, n, c) {
        final id = '${p[0]}';
        final existing = world.bodies[id];
        if (existing != null && n['replace'] != true) {
          return existing.toQudsMap();
        }
        final pos = vec3(n['pos'] ?? (p.length > 1 ? p[1] : null), c.span);
        final size = vec3(
          n['size'] ?? (p.length > 2 ? p[2] : null),
          c.span,
          dx: 1.0,
          dy: 1.0,
          dz: 1.0,
        );
        final vel = vec3(n['vel'], c.span);
        final b = QudsPhysicsBody(
          id: id,
          shape: 'box',
          x: pos.$1,
          y: pos.$2,
          z: pos.$3,
          vx: vel.$1,
          vy: vel.$2,
          vz: vel.$3,
          w: size.$1,
          h: size.$2,
          d: size.$3,
          radius: math.max(size.$1, math.max(size.$2, size.$3)) * 0.5,
          mass: _num(n['mass'] ?? 1.0, c.span),
          restitution: _num(n['restitution'] ?? 0.35, c.span),
          friction: _num(n['friction'] ?? 0.35, c.span),
          isStatic: (n['fixed'] as bool?) ?? (n['static'] as bool?) ?? false,
          tag: (n['tag'] as String?) ?? '',
          color: n['color'] as String?,
          accent: (n['accent'] as String?) ?? (n['accentColor'] as String?),
          material: (n['material'] as String?) ?? 'auto',
          roughness: n['roughness'] is num
              ? (n['roughness'] as num).toDouble().clamp(0.04, 1.0)
              : null,
          metallic: n['metallic'] is num
              ? (n['metallic'] as num).toDouble().clamp(0.0, 1.0)
              : null,
          emissive: n['emissive'] is num
              ? (n['emissive'] as num).toDouble().clamp(0.0, 1.0)
              : null,
          glow: n['glow'] as bool?,
          texture: (n['texture'] as String?) ?? (n['image'] as String?),
        );
        world.bodies[id] = b;
        return b.toQudsMap();
      }),
      'plane': QudsNativeFunction('world.plane', (p, n, c) {
        final id = '${p[0]}';
        final norm = vec3(
          n['normal'] ?? (p.length > 1 ? p[1] : null),
          c.span,
          dx: 0.0,
          dy: 1.0,
          dz: 0.0,
        );
        final len = math
            .sqrt(norm.$1 * norm.$1 + norm.$2 * norm.$2 + norm.$3 * norm.$3);
        final nx = len > 1e-6 ? norm.$1 / len : 0.0;
        final ny = len > 1e-6 ? norm.$2 / len : 1.0;
        final nz = len > 1e-6 ? norm.$3 / len : 0.0;
        final offset = _num(n['offset'] ?? (p.length > 2 ? p[2] : 0.0), c.span);
        world.planes[id] = QudsPhysicsPlane(
          id: id,
          nx: nx,
          ny: ny,
          nz: nz,
          offset: offset,
          restitution: _num(n['restitution'] ?? 0.45, c.span),
          friction: _num(n['friction'] ?? 0.35, c.span),
          tag: (n['tag'] as String?) ?? 'ground',
        );
        return obj;
      }),
      'spring': QudsNativeFunction('world.spring', (p, n, c) {
        final idA = '${p[0]}';
        final idB = '${p[1]}';
        final rest =
            _num(n['restLength'] ?? (p.length > 2 ? p[2] : 2.0), c.span);
        final k = _num(n['k'] ?? n['stiffness'] ?? 35.0, c.span);
        final damp = _num(n['damping'] ?? 2.0, c.span);
        world.springs.add(QudsPhysicsSpring(
          idA: idA,
          idB: idB,
          restLength: rest,
          stiffness: k,
          damping: damp,
        ));
        return obj;
      }),
      'applyForce': QudsNativeFunction('world.applyForce', (p, n, c) {
        final b = world.bodies['${p[0]}'];
        if (b != null && !b.isStatic) {
          final f = vec3(p[1], c.span);
          b.fx += f.$1;
          b.fy += f.$2;
          b.fz += f.$3;
        }
        return obj;
      }),
      'applyImpulse': QudsNativeFunction('world.applyImpulse', (p, n, c) {
        final b = world.bodies['${p[0]}'];
        if (b != null && !b.isStatic) {
          final imp = vec3(p[1], c.span);
          final invM = b.invMass;
          b.vx += imp.$1 * invM;
          b.vy += imp.$2 * invM;
          b.vz += imp.$3 * invM;
        }
        return obj;
      }),
      'impulse': QudsNativeFunction('world.impulse', (p, n, c) {
        final b = world.bodies['${p[0]}'];
        if (b != null && !b.isStatic) {
          final imp = vec3(p[1], c.span);
          final invM = b.invMass;
          b.vx += imp.$1 * invM;
          b.vy += imp.$2 * invM;
          b.vz += imp.$3 * invM;
        }
        return obj;
      }),
      'setVel': QudsNativeFunction('world.setVel', (p, n, c) {
        final b = world.bodies['${p[0]}'];
        if (b != null) {
          final v = vec3(p[1], c.span);
          b.vx = v.$1;
          b.vy = v.$2;
          b.vz = v.$3;
        }
        return obj;
      }),
      'setVelocity': QudsNativeFunction('world.setVelocity', (p, n, c) {
        final b = world.bodies['${p[0]}'];
        if (b != null) {
          final v = vec3(p[1], c.span);
          b.vx = v.$1;
          b.vy = v.$2;
          b.vz = v.$3;
        }
        return obj;
      }),
      'setPos': QudsNativeFunction('world.setPos', (p, n, c) {
        final b = world.bodies['${p[0]}'];
        if (b != null) {
          final pos = vec3(p[1], c.span);
          b.x = pos.$1;
          b.y = pos.$2;
          b.z = pos.$3;
        }
        return obj;
      }),
      'setPosition': QudsNativeFunction('world.setPosition', (p, n, c) {
        final b = world.bodies['${p[0]}'];
        if (b != null) {
          final pos = vec3(p[1], c.span);
          b.x = pos.$1;
          b.y = pos.$2;
          b.z = pos.$3;
        }
        return obj;
      }),
      'remove': QudsNativeFunction('world.remove', (p, n, c) {
        world.bodies.remove('${p[0]}');
        return obj;
      }),
      'body': QudsNativeFunction('world.body', (p, n, c) {
        return world.bodies['${p[0]}']?.toQudsMap();
      }),
      'bodies': QudsNativeFunction('world.bodies', (p, n, c) {
        final tagFilter = n['tag'] as String?;
        return [
          for (final b in world.bodies.values)
            if (b.alive && (tagFilter == null || b.tag == tagFilter))
              b.toQudsMap(),
        ];
      }),
      'count': QudsNativeFunction('world.count', (p, n, c) {
        final tagFilter = n['tag'] as String?;
        var cnt = 0;
        for (final b in world.bodies.values) {
          if (b.alive && (tagFilter == null || b.tag == tagFilter)) cnt++;
        }
        return cnt;
      }),
      'onHit': QudsNativeFunction('world.onHit', (p, n, c) {
        // Forms:
        //   world.onHit("ball", "bumper", handler, minImpact: 0.5)
        //   world.onHit("bumper", handler, minImpact: 0.5)  // matches either side
        //   world.onHit(handler, minImpact: 0.5)            // matches any collision
        var tagA = '*';
        var tagB = '*';
        QudsCallable? fn;
        if (p.length >= 3 && p[2] is QudsCallable) {
          tagA = '${p[0]}';
          tagB = '${p[1]}';
          fn = p[2] as QudsCallable;
        } else if (p.length >= 2 && p[1] is QudsCallable) {
          tagA = '${p[0]}';
          tagB = '*';
          fn = p[1] as QudsCallable;
        } else if (p.length == 1 && p[0] is QudsCallable) {
          fn = p[0] as QudsCallable;
        } else if (n['handler'] is QudsCallable || n['fn'] is QudsCallable) {
          tagA = (n['tagA'] as String?) ?? (n['tag'] as String?) ?? '*';
          tagB = (n['tagB'] as String?) ?? '*';
          fn = (n['handler'] ?? n['fn']) as QudsCallable;
        }
        if (fn == null) {
          throw QudsRuntimeException(
            'world.onHit(...) expects a callback function.',
            c.span,
          );
        }
        final minImpact = _num(n['minImpact'] ?? 0.0, c.span);
        world.hitHandlers['$tagA|$tagB'] = (tagA, tagB, fn, minImpact);
        return obj;
      }),
      'clearHits': QudsNativeFunction('world.clearHits', (p, n, c) {
        world.hitHandlers.clear();
        return obj;
      }),
      'keepY': QudsNativeFunction('world.keepY', (p, n, c) {
        final y = _num(n['y'] ?? (p.isNotEmpty ? p[0] : 0.0), c.span);
        final tagFilter = n['tag'] as String?;
        for (final b in world.bodies.values) {
          if (!b.alive || b.isStatic) continue;
          if (tagFilter != null && b.tag != tagFilter) continue;
          b.y = y;
          b.vy = 0.0;
        }
        return obj;
      }),
      'inZones': QudsNativeFunction('world.inZones', (p, n, c) {
        final rawZones = n['zones'] ?? (p.isNotEmpty ? p[0] : null);
        final radius =
            _num(n['radius'] ?? n['r'] ?? (p.length > 1 ? p[1] : 0.72), c.span);
        final tagFilter = n['tag'] as String?;
        final rSq = radius * radius;
        final matches = <QudsNamespace>[];
        if (rawZones is List) {
          final snapshot = [
            for (final b in world.bodies.values)
              if (b.alive && (tagFilter == null || b.tag == tagFilter)) b,
          ];
          for (final b in snapshot) {
            for (var zi = 0; zi < rawZones.length; zi++) {
              final z = rawZones[zi];
              if (z is! List || z.length < 2) continue;
              final zx = _num(z[0], c.span);
              final zz = _num(z.length >= 3 ? z[2] : z[1], c.span);
              final dx = b.x - zx;
              final dz = b.z - zz;
              if (dx * dx + dz * dz <= rSq) {
                matches.add(QudsNamespace('ZoneHit', <String, Object?>{
                  'body': b.toQudsMap(),
                  'id': b.id,
                  'tag': b.tag,
                  'zone': zi,
                  'x': zx,
                  'z': zz,
                }));
                break;
              }
            }
          }
        }
        return matches;
      }),
      'onEnterZone': QudsNativeFunction('world.onEnterZone', (p, n, c) async {
        final rawZones = n['zones'] ?? (p.isNotEmpty ? p[0] : null);
        final radius = _num(
            n['radius'] ??
                n['r'] ??
                (p.length > 1 && p[1] is num ? p[1] : 0.72),
            c.span);
        final tagFilter = n['tag'] as String?;
        QudsCallable? fn;
        if (n['onEnter'] is QudsCallable) {
          fn = n['onEnter'] as QudsCallable;
        } else if (n['fn'] is QudsCallable) {
          fn = n['fn'] as QudsCallable;
        } else {
          for (final arg in p) {
            if (arg is QudsCallable) {
              fn = arg;
              break;
            }
          }
        }
        final rSq = radius * radius;
        final matches = <QudsNamespace>[];
        if (rawZones is List) {
          final snapshot = [
            for (final b in world.bodies.values)
              if (b.alive && (tagFilter == null || b.tag == tagFilter)) b,
          ];
          for (final b in snapshot) {
            for (var zi = 0; zi < rawZones.length; zi++) {
              final z = rawZones[zi];
              if (z is! List || z.length < 2) continue;
              final zx = _num(z[0], c.span);
              final zz = _num(z.length >= 3 ? z[2] : z[1], c.span);
              final dx = b.x - zx;
              final dz = b.z - zz;
              if (dx * dx + dz * dz <= rSq) {
                final bMap = b.toQudsMap();
                final hit = QudsNamespace('ZoneHit', <String, Object?>{
                  'body': bMap,
                  'id': b.id,
                  'tag': b.tag,
                  'zone': zi,
                  'x': zx,
                  'z': zz,
                });
                matches.add(hit);
                if (fn != null) {
                  await c.invokeCallable(fn, [bMap, zi], const {}, c.span);
                }
                break;
              }
            }
          }
        }
        return matches;
      }),
      'step': QudsNativeFunction('world.step', (p, n, c) {
        final dt = _num(p.isNotEmpty ? p[0] : 0.0167, c.span);
        final events = world.step(dt);
        if (world.hitHandlers.isEmpty || events.isEmpty) {
          return events;
        }
        return () async {
          for (final ev in events) {
            final tA = '${ev.members['tagA'] ?? ''}';
            final tB = '${ev.members['tagB'] ?? ''}';
            final imp = (ev.members['impact'] as num?)?.toDouble() ?? 0.0;
            for (final entry in world.hitHandlers.values) {
              final (fA, fB, fn, minImp) = entry;
              if (imp < minImp) continue;
              final matches = (fA == '*' && fB == '*') ||
                  (fA == '*' && (tA == fB || tB == fB)) ||
                  (fB == '*' && (tA == fA || tB == fA)) ||
                  (tA == fA && tB == fB) ||
                  (tA == fB && tB == fA);
              if (matches) {
                await c.invokeCallable(fn, [ev], const {}, c.span);
              }
            }
          }
          return events;
        }();
      }),
      'raycast': QudsNativeFunction('world.raycast', (p, n, c) {
        final o = vec3(p[0], c.span);
        final d = vec3(p[1], c.span);
        final maxDist =
            _num(n['maxDist'] ?? (p.length > 2 ? p[2] : 100.0), c.span);
        return world.raycast(o.$1, o.$2, o.$3, d.$1, d.$2, d.$3, maxDist);
      }),
      'overlapSphere': QudsNativeFunction('world.overlapSphere', (p, n, c) {
        final center = vec3(p[0], c.span);
        final r = _num(p[1], c.span);
        final rSq = r * r;
        final hits = <String>[];
        for (final b in world.bodies.values) {
          if (!b.alive) continue;
          final dx = b.x - center.$1;
          final dy = b.y - center.$2;
          final dz = b.z - center.$3;
          final rad = r + b.radius;
          if (dx * dx + dy * dy + dz * dz <= rad * rad ||
              dx * dx + dy * dy + dz * dz <= rSq) {
            hits.add(b.id);
          }
        }
        return hits;
      }),
      'allStopped': QudsNativeFunction('world.allStopped', (p, n, c) {
        final thresh =
            _num(n['threshold'] ?? (p.isNotEmpty ? p[0] : 0.14), c.span);
        final sleep = (n['sleep'] as bool?) ?? true;
        return world.allStopped(threshold: thresh, sleep: sleep);
      }),
      'sphereCast': QudsNativeFunction('world.sphereCast', (p, n, c) {
        final o = vec3(p[0], c.span);
        final d = vec3(p[1], c.span);
        final r = _num(n['radius'] ?? (p.length > 2 ? p[2] : 0.35), c.span);
        final maxDist =
            _num(n['maxDist'] ?? (p.length > 3 ? p[3] : 40.0), c.span);
        final excludeId = n['excludeId'] as String?;
        return world.sphereCast(
          o.$1,
          o.$2,
          o.$3,
          d.$1,
          d.$2,
          d.$3,
          r,
          maxDist,
          excludeId: excludeId,
        );
      }),
    });
    return obj;
  }

  builder.function(
    'world',
    (pos, named, ctx) {
      final id = pos.isNotEmpty ? '${pos[0]}' : 'default';
      final storeKey = '__quds_physics_world_$id';
      final existing = stateStore[storeKey];
      if (existing is QudsPhysicsWorld && named['reset'] != true) {
        return wrapWorld(existing);
      }
      final g = vec3(
        named['gravity'],
        ctx.span,
        dx: 0.0,
        dy: -9.81,
        dz: 0.0,
      );
      final rawBounds = named['bounds'];
      final bounds = rawBounds is List
          ? [for (final v in rawBounds) _num(v, ctx.span)]
          : null;
      final w = QudsPhysicsWorld(
        id: id,
        gx: g.$1,
        gy: g.$2,
        gz: g.$3,
        damping: _num(named['damping'] ?? 0.996, ctx.span),
        substeps: (named['substeps'] as num?)?.toInt() ?? 4,
        bounds: bounds,
      );
      stateStore[storeKey] = w;
      return wrapWorld(w);
    },
    signature:
        'world(id: String = "default", gravity: List = [0,-9.81,0], damping: double = 0.996, substeps: int = 4) -> PhysicsWorld',
    documentation:
        'Creates or retrieves a persistent 2D/3D rigid-body physics world across animation frames.',
  );

  builder.function(
    'ballisticArc',
    (pos, named, ctx) {
      final o = vec3(pos[0], ctx.span);
      final v = vec3(pos[1], ctx.span);
      final g = vec3(named['gravity'], ctx.span, dx: 0.0, dy: -9.81, dz: 0.0);
      final steps = ((named['steps'] as num?)?.toInt() ?? 20).clamp(2, 120);
      final dt = _num(named['dt'] ?? 0.08, ctx.span);
      final pts = <List<double>>[];
      for (var i = 0; i <= steps; i++) {
        final t = i * dt;
        final x = o.$1 + v.$1 * t + 0.5 * g.$1 * t * t;
        final y = o.$2 + v.$2 * t + 0.5 * g.$2 * t * t;
        final z = o.$3 + v.$3 * t + 0.5 * g.$3 * t * t;
        pts.add([x, y, z]);
      }
      return pts;
    },
    signature:
        'ballisticArc(origin: List, vel: List, gravity: List = [0,-9.81,0], steps: int = 20, dt: double = 0.08) -> List',
    documentation:
        'Computes a 3D/2D parabolic ballistic trajectory preview for aiming & slingshot games.',
  );

  builder.function(
    'distance',
    (pos, named, ctx) {
      final a = vec3(pos[0], ctx.span);
      final b = vec3(pos[1], ctx.span);
      final dx = b.$1 - a.$1;
      final dy = b.$2 - a.$2;
      final dz = b.$3 - a.$3;
      return math.sqrt(dx * dx + dy * dy + dz * dz);
    },
    signature: 'distance(a: List, b: List) -> double',
    documentation: 'Euclidean distance between two 2D/3D points.',
  );

  builder.function(
    'lerp',
    (pos, named, ctx) {
      final a = _num(pos[0], ctx.span);
      final b = _num(pos[1], ctx.span);
      final t = _num(pos[2], ctx.span);
      return a + (b - a) * t;
    },
    signature: 'lerp(a: double, b: double, t: double) -> double',
    documentation: 'Linear interpolation between a and b by t.',
  );

  builder.function(
    'clamp',
    (pos, named, ctx) {
      final v = _num(pos[0], ctx.span);
      final lo = _num(pos[1], ctx.span);
      final hi = _num(pos[2], ctx.span);
      return v.clamp(lo, hi).toDouble();
    },
    signature: 'clamp(v: double, lo: double, hi: double) -> double',
    documentation: 'Clamps v within [lo, hi].',
  );

  builder.function(
    'normalize',
    (pos, named, ctx) {
      final v = vec3(pos[0], ctx.span);
      final len = math.sqrt(v.$1 * v.$1 + v.$2 * v.$2 + v.$3 * v.$3);
      if (len < 1e-8) return <double>[0.0, 0.0, 0.0];
      return <double>[v.$1 / len, v.$2 / len, v.$3 / len];
    },
    signature: 'normalize(v: List) -> List<double>',
    documentation: 'Returns the unit 3D vector.',
  );

  return builder.build();
}

double _num(Object? v, SourceSpan span) {
  if (v is num) return v.toDouble();
  throw QudsRuntimeException(
    'Expected a numeric value in quds:physics, got ${v.runtimeType}.',
    span,
  );
}
