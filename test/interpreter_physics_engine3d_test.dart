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
s.box("hero", pos: [ptr.x * 4.0, 1.2, 0], rot: [0, 0, -ptr.x * 0.3], size: [1.4, 0.6, 2.2], color: "#38BDF8", accent: "#F43F5E", glow: true)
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

    test(
        'world.sphereCast, world.allStopped, and cushion bounce events work for Billiards',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      final res = await session.run(r'''
use quds:physics as phys

w = phys.world(
  "pool_test",
  gravity: [0.0, 0.0, 0.0],
  damping: 0.98,
  substeps: 8,
  bounds: [-5.0, 5.0, -8.0, 8.0, -1.0, 1.0]
)
w.sphere("cue", [0.0, -2.0, 0.0], radius: 0.4, mass: 1.0, restitution: 0.95, tag: "cue")
w.sphere("target", [0.0, 2.0, 0.0], radius: 0.4, mass: 1.0, restitution: 0.95, tag: "obj")

# 1. Straight shot sphereCast hits target at ghost center y = 1.2 (2.0 - 0.8)
hit = w.sphereCast([0.0, -2.0, 0.0], [0.0, 1.0, 0.0], 0.4, maxDist: 20.0, excludeId: "cue")
print("hit={hit.hit} kind={hit.kind} id={hit.id} gy={hit.y.toStringAsFixed(2)} tdy={hit.targetDy.toStringAsFixed(2)}")

# 2. Bank shot sphereCast hits right cushion at x = 4.6 and reflects left (targetDx < 0)
bank = w.sphereCast([0.0, -2.0, 0.0], [1.0, 0.0, 0.0], 0.4, maxDist: 20.0, excludeId: "cue")
print("bank={bank.kind} gx={bank.x.toStringAsFixed(2)} rdx={bank.targetDx.toStringAsFixed(2)}")

# 3. allStopped snaps micro-velocities cleanly
w.setVel("cue", [0.05, 0.0, 0.0])
print("stopped={w.allStopped(threshold: 0.14, sleep: true)}")

# 4. Fast cushion impact emits a cushion CollisionEvent
w.setVel("cue", [30.0, 0.0, 0.0])
var cushionHits = 0
for step in 0..<25:
  evs = w.step(0.016)
  for ev in evs:
    if ev.tagB == "cushion":
      cushionHits += 1
print("cushionHits={cushionHits > 0}")
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, [
        'hit=true kind=body id=target gy=1.20 tdy=1.00',
        'bank=bound gx=4.60 rdx=-1.00',
        'stopped=true',
        'cushionHits=true',
      ]);
    });

    test(
        'stacked resting boxes with zero normal velocity do not throw on friction clamp',
        () async {
      final session = QudsSession();
      final res = await session.run('''
use quds:physics as phys
w = phys.world("stack_test", gravity: [0.0, -9.8, 0.0], substeps: 6)
w.plane("ground", normal: [0.0, 1.0, 0.0], offset: 0.0)
w.box("a", [0.0, 0.5, 0.0], size: [1.0, 1.0, 1.0], mass: 2.0, friction: 0.65)
w.box("b", [0.0, 1.48, 0.0], size: [1.0, 1.0, 1.0], mass: 1.5, friction: 0.65)
w.setVel("b", [0.4, 0.0, 0.0])
for i in 0..<20:
  w.step(0.016)
print("ok")
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, ['ok']);
    });

    test(
        'e3d.store, e3d.pressed, scene.shake, viz.store, viz.pressed & 2D scene.syncPhysics work across frames',
        () async {
      // 1. 3D store + edge-triggered pressed + cameraShake
      final s3d = QudsSession();
      const src3d = '''
use quds:engine3d as e3d
clk = e3d.animate(fps: 60)
st = e3d.store(score: 0, taps: 0)
if e3d.pressed("fire", caption: "Fire"):
  st.score += 100
  st.taps += 1
if e3d.pressed("reset", caption: "Reset"):
  st.reset()
sc = e3d.scene(title: "Test")
if st.taps > 0:
  sc.shake(0.65)
sc.render()
print("{st.score}|{st.taps}")
''';
      final r0 = await s3d.run(src3d, preferBytecode: true);
      expect(r0.succeeded, isTrue, reason: '${r0.error}');
      expect(r0.printedLines, ['0|0']);
      expect(r0.lastGame3DScene!.cameraShake, equals(0.0));

      // Frame 1: click "fire" -> pressed returns true ONCE
      s3d.patchInteractiveInputs({'fire': 1});
      final r1 = await s3d.stepFrame(1 / 60, source: src3d);
      expect(r1.succeeded, isTrue, reason: '${r1.error}');
      expect(r1.printedLines, ['100|1']);
      expect(r1.lastGame3DScene!.cameraShake, closeTo(0.65, 1e-6));

      // Frame 2: same click count -> pressed returns false, score persists!
      final r2 = await s3d.stepFrame(1 / 60, source: src3d);
      expect(r2.succeeded, isTrue, reason: '${r2.error}');
      expect(r2.printedLines, ['100|1']);

      // Frame 3: click "reset" -> st.reset() restores defaults!
      s3d.patchInteractiveInputs({'reset': 1});
      final r3 = await s3d.stepFrame(1 / 60, source: src3d);
      expect(r3.succeeded, isTrue, reason: '${r3.error}');
      expect(r3.printedLines, ['0|0']);
      await s3d.dispose();

      // 2. 2D viz.store + viz.pressed + scene.syncPhysics
      final s2d = QudsSession();
      const src2d = '''
use quds:viz as viz
use quds:physics as phys
st = viz.store(points: 5)
if viz.pressed("add", label: "+10"):
  st.points += 10
w = phys.world("sync2d", gravity: [0.0, 0.0, 0.0])
w.reset()
w.sphere("ball", [1.0, 2.0, 0.0], radius: 0.4, color: "#EF4444")
w.box("wall", [0.0, -3.0, 0.0], size: [4.0, 0.5, 1.0], fixed: true, color: "#475569")
sc = viz.scene(title: "Sync2D", bounds: [-5.0, 5.0, -5.0, 5.0])
sc.syncPhysics(w, gloss: true, dropShadow: true)
sc.render()
print("pts={st.points}")
''';
      final v0 = await s2d.run(src2d, preferBytecode: true);
      expect(v0.succeeded, isTrue, reason: '${v0.error}');
      expect(v0.printedLines, ['pts=5']);
      final ids = {for (final p in v0.lastGeometryScene!.primitives) p.id};
      expect(ids.contains('phys_sh_ball'), isTrue);
      expect(ids.contains('phys_ball'), isTrue);
      expect(ids.contains('phys_hi_ball'), isTrue);
      expect(ids.contains('phys_wall'), isTrue);
      await s2d.dispose();
    });

    test(
        '3D mesh primitives and syncPhysics preserve material, roughness, and metallic properties',
        () async {
      final s = QudsSession();
      const src = '''
use quds:engine3d as e3d
use quds:physics as phys

w = phys.world("mat_world", gravity: [0.0, 0.0, 0.0])
w.reset()
w.sphere("cue", [0.0, 0.36, 0.0], radius: 0.36, color: "#F8FAFC")

sc = e3d.scene(title: "Materials")
sc.plane("felt", pos: [0.0, 0.0, 0.0], size: [9.0, 16.0], color: "#0C6F47", material: "felt", roughness: 0.88)
sc.box("rail", pos: [-4.9, 0.34, 0.0], size: [0.9, 0.72, 18.0], color: "#5A2A14", material: "wood", roughness: 0.26)
sc.ring("rim", pos: [0.0, 0.08, 0.0], rot: [1.5708, 0.0, 0.0], radius: 0.64, thickness: 0.09, color: "#D97706", material: "metal", metallic: 0.9, roughness: 0.18)
sc.syncPhysics(w, material: "glossy", roughness: 0.10)
sc.render()
''';
      final res = await s.run(src, preferBytecode: true);
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final meshes = {for (final m in res.lastGame3DScene!.meshes) m.id: m};
      expect(meshes['felt']!.material, equals('felt'));
      expect(meshes['felt']!.roughness, closeTo(0.88, 1e-6));
      expect(meshes['rail']!.material, equals('wood'));
      expect(meshes['rail']!.roughness, closeTo(0.26, 1e-6));
      expect(meshes['rim']!.material, equals('metal'));
      expect(meshes['rim']!.metallic, closeTo(0.9, 1e-6));
      expect(meshes['rim']!.rx, closeTo(1.5708, 1e-4));
      expect(meshes['cue']!.material, equals('glossy'));
      expect(meshes['cue']!.roughness, closeTo(0.10, 1e-6));
      await s.dispose();
    });

    test(
        'all 6 code-shortening features (body materials/attach, presets, initOnce, aim/move/onHit/inZones, overlay, and @e3d decorators) work across frames on Bytecode VM',
        () async {
      final s = QudsSession();
      const src = '''
use quds:engine3d as e3d
use quds:physics as phys

ptr = e3d.pointer()
st = e3d.store(score: 0, hits: 0, setups: 0, zoneHits: 0, loopCount: 0)
world = phys.world("short_test", gravity: [0.0, 0.0, 0.0], bounds: [-5.0, 5.0, 0.0, 2.0, -5.0, 5.0])

@e3d.once
setupWorld():
  st.setups += 1
  world.reset()
  world.sphere("ball", [0.0, 0.4, 0.0], r: 0.4, color: "#F8FAFC", material: "glossy", roughness: 0.08, tag: "ball")
  world.sphere("bumper", [1.0, 0.4, 0.0], r: 0.5, fixed: true, color: "#EC4899", material: "metal", metallic: 0.9, tag: "bumper")

aim = e3d.aimControl("a1", ptr, defaultPower: 70.0)
mv = e3d.moveControl("m1", ptr, scaleX: 4.0, clampX: 3.0)

@e3d.on("fire", caption: "🔥 Fire")
onFire():
  world.setVel("ball", [12.0, 0.0, 0.0])
  st.score += 10

onBumper(ev: Object):
  st.hits += 1

@e3d.loop(fps: 60)
tick(dt: double):
  st.loopCount += 1
  world.onHit("ball", "bumper", onBumper)
  world.step(dt)
  world.keepY(0.4)
  hits = world.inZones([[0.0, 0.0]], r: 0.6)
  if hits.length > 0:
    st.zoneHits += 1

sc = e3d.scene("Short Test", preset: "hall")
sc.attach(world)
sc.overlay(
  title: "Score: {st.score}",
  subtitle: "Hits: {st.hits}",
  bar: ["Power", aim.power, 100.0, "#F59E0B"],
  stats: [["Score", st.score, "#10B981"], ["Setups", st.setups, "#38BDF8"]],
  hint: "Drag to aim"
)
sc.render()
print("{st.setups}|{st.score}|{st.hits}|{st.zoneHits}|{st.loopCount}")
''';
      final f0 = await s.run(src, preferBytecode: true);
      expect(f0.succeeded, isTrue, reason: 'f0: ${f0.error}');
      expect(f0.usedBytecodeVm, isTrue);
      expect(f0.printedLines, ['1|0|0|1|1']);

      final sc0 = f0.lastGame3DScene!;
      // Preset "hall" automatically populates dual overhead lamps & dark hall sky
      expect(sc0.lights.length, equals(2));
      expect(sc0.skyColors, equals(['#060913', '#0F172A', '#1E293B']));
      // Overlay auto-populated title, subtitle, hint, bar, and 2 readouts
      expect(sc0.hudLabels.length, equals(3));
      expect(sc0.hudBars.length, equals(1));
      expect(sc0.readings.length, equals(2));
      // Body-level materials preserved through scene.attach(world)
      final meshes = {for (final m in sc0.meshes) m.id: m};
      expect(meshes['ball']!.material, equals('glossy'));
      expect(meshes['ball']!.roughness, closeTo(0.08, 1e-6));
      expect(meshes['bumper']!.material, equals('metal'));
      expect(meshes['bumper']!.metallic, closeTo(0.9, 1e-6));

      // Tap "fire" -> @e3d.on("fire") launches ball into bumper; @e3d.once does NOT re-run!
      s.patchInteractiveInputs({'fire': 1});
      QudsRunResult last = f0;
      for (var i = 0; i < 6; i++) {
        last = await s.stepFrame(1 / 60, source: src);
        expect(last.succeeded, isTrue, reason: 'frame $i: ${last.error}');
      }
      final parts = last.printedLines.last.split('|').map(int.parse).toList();
      expect(parts[0], equals(1)); // @e3d.once ran exactly once
      expect(parts[1], equals(10)); // @e3d.on("fire") ran exactly once
      expect(
          parts[2], greaterThanOrEqualTo(1)); // world.onHit fired on collision!
      expect(parts[4], equals(7)); // @e3d.loop ran every frame
      await s.dispose();
    });
  });
}
