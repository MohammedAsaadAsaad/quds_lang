import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('quds:physics & quds:engine3d', () {
    test('rigid-body gravity, plane collision, bounce, and grounded state',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final result = await session.run('''
use quds:physics as phys

w = phys.world("drop", gravity: [0, -20.0, 0], substeps: 4)
w.plane("floor", normal: [0, 1, 0], offset: 0.0, restitution: 0.6)
w.sphere("ball", pos: [0, 4.0, 0], radius: 0.5, restitution: 0.6)

var hitCount = 0
for i in 0..90:
  ev = w.step(0.016)
  hitCount = hitCount + ev.length

b = w.body("ball")
print("y=\${b.y} hits=\$hitCount")
''');
      expect(result.succeeded, isTrue, reason: '${result.error}');
      expect(result.stdout, contains('hits='));
      final b = (await session.run('''
use quds:physics as phys
w = phys.world("drop")
w.body("ball")
''')).value as QudsNamespace;
      expect((b.members['y'] as num).toDouble(), greaterThanOrEqualTo(0.45));
      expect((b.members['y'] as num).toDouble(), lessThan(4.0));
    });

    test('ballisticArc, raycast, overlapSphere, and Hooke spring', () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run('''
use quds:physics as phys

w = phys.world("lab", gravity: [0, -9.81, 0])
w.box("anchor", pos: [0, 5.0, 0], size: [1, 1, 1], fixed: true, tag: "wall")
w.sphere("bob", pos: [0, 2.0, 0], radius: 0.5, tag: "ball")
w.spring("anchor", "bob", restLength: 2.0, stiffness: 60.0, damping: 2.0)

for i in 0..20:
  w.step(0.016)

hit = w.raycast([0, 0, -5], [0, 0, 1], maxDist: 20.0)
near = w.overlapSphere([0, 2.0, 0], 1.5)
arc = phys.ballisticArc([0, 1, 0], [0, 8, 10], steps: 10, dt: 0.1)
dist = phys.distance([0, 0, 0], [3, 4, 0])
norm = phys.normalize([3, 4, 0])
print("near=\${near.length} arc=\${arc.length} dist=\$dist")
[near.length, arc.length, dist, norm[0]]
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final list = res.value as List;
      expect((list[0] as num).toInt(), greaterThanOrEqualTo(1));
      expect((list[1] as num).toInt(), equals(11));
      expect((list[2] as num).toDouble(), closeTo(5.0, 1e-6));
      expect((list[3] as num).toDouble(), closeTo(0.6, 1e-6));
    });

    test('quds:engine3d syncPhysics emits QudsGame3DSceneOutput across frames',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      const code = '''
use quds:physics as phys
use quds:engine3d as e3d

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
fireClicks = e3d.button("fire", caption: "إطلاق")

w = phys.world("arena", gravity: [0, -18.0, 0])
if clk.frame == 0:
  w.plane("ground", normal: [0, 1, 0], offset: 0.0)
  w.box("tower1", pos: [0, 1.0, 10.0], size: [1.5, 2.0, 1.5], tag: "crate", color: "#F59E0B")
  w.sphere("shot", pos: [0, 1.2, 0.0], radius: 0.45, vel: [0, 4.5, 16.0], tag: "ball", color: "#38BDF8")

w.step(clk.dt)

s = e3d.scene("اختبار 3D", sky: ["#030712", "#0B1730", "#1E3A8A"], fog: "#0B1730")
s.followCamera(target: [0, 1.5, 0], offset: [0, 5.5, -10], lookAhead: [0, 1.0, 10])
s.plane("floor", pos: [0, 0, 10], size: [30, 50], color: "#0F172A", gridColor: "#38BDF8")
s.ship("hero", pos: [ptr.x * 4.0, 1.2, 0], rot: [0, 0, -ptr.x * 0.3], color: "#38BDF8", accent: "#F43F5E", glow: true)
s.light(pos: [0, 6, 4], color: "#38BDF8", intensity: 1.8)
s.particles(points: phys.ballisticArc([0, 1.2, 0], [0, 4.5, 16.0], steps: 8), color: "#FDE047")
s.syncPhysics(w, glowTags: ["ball"], emissiveTags: ["ball"])
s.hud("SCORE 100", x: 0.5, y: 0.06, color: "#F8FAFC")
s.hudBar("الطاقة", value: 85, max: 100, color: "#10B981")
s.readout("الأجسام", w.count())
s.render()
''';

      final r0 = await session.run(code);
      expect(r0.succeeded, isTrue, reason: '${r0.error}');
      final scene0 = r0.lastGame3DScene;
      expect(scene0, isNotNull);
      expect(scene0!.kind, equals('game3d'));
      expect(scene0.meshes.length, equals(4)); // floor + hero + tower1 + shot
      expect(scene0.lights.length, equals(1));
      expect(scene0.particles.length, equals(9));
      expect(scene0.hudLabels.length, equals(1));
      expect(scene0.hudBars.length, equals(1));
      expect(scene0.interactiveInputs.any((i) => i.id == 'fire'), isTrue);
      expect(r0.animationSpec, isNotNull);
      expect(r0.animationSpec!.fps, equals(60));

      // Step several frames and confirm the physics projectile moves forward in Z!
      final z0 = scene0.meshes.firstWhere((m) => m.id == 'shot').z;
      await session.updateInteractiveInputs(
        {
          '__quds_pointer': {'x': 0.5, 'y': 0.0, 'down': true},
        },
        source: code,
      );
      late QudsRunResult lastRes;
      for (var f = 1; f <= 15; f++) {
        lastRes = await session.stepFrame(1 / 60, source: code);
        expect(lastRes.succeeded, isTrue, reason: '${lastRes.error}');
      }
      final scene15 = lastRes.lastGame3DScene!;
      final z15 = scene15.meshes.firstWhere((m) => m.id == 'shot').z;
      final heroX = scene15.meshes.firstWhere((m) => m.id == 'hero').x;
      expect(z15, greaterThan(z0 + 2.5));
      expect(heroX, closeTo(2.0, 1e-6));
      expect(scene15.toJson()['kind'], equals('game3d'));
    });
  });
}
