import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('quds:viz 6 features, quds:game package, and real image textures', () {
    test(
        'Core quds:engine3d keeps only general-purpose primitives (no game prefabs)',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      const code = '''
use quds:engine3d as e3d
s = e3d.scene("pure")
s.car("bad", pos: [0, 0, 0])
''';
      final r = await session.run(code);
      expect(r.succeeded, isFalse,
          reason:
              'Core quds:engine3d must not bake game-specific prefabs like car/hero/ship/tree/coin');
    });

    test(
        'quds:viz supports all 6 code-shortening features + sprites + textures across frames',
        () async {
      final ws = QudsWorkspace(name: 'viz_tex_test');
      ws.writeAssetBytes(
        'assets/hero.bmp',
        generateQudsProceduralTextureBmp('hero', size: 32),
      );
      ws.writeAssetBytes(
        'assets/brick.bmp',
        generateQudsProceduralTextureBmp('brick', size: 32),
      );
      final session = QudsSession(
        policy: QudsExecutionPolicy.scientific(),
        projectWorkspace: ws,
      );

      const code = '''
use quds:viz as viz
use quds:physics as phys

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(score: 0, initCount: 0, taps: 0)
legacyVal = viz.state("legacyKey", 42)

@viz.state
defState():
  return map:
    "hp": 100

@viz.once
setup():
  st.initCount += 1

@viz.on("boost", caption: "Boost")
onBoost():
  st.taps += 1
  st.score += 50

@viz.loop(fps: 60)
tick(dt: double):
  st.score += 1

w = phys.world("w2d", gravity: [0.0, -10.0, 0.0])
setupWorld():
  w.reset()
  w.box("wall", [0.0, -3.0, 0.0], size: [6.0, 1.0, 1.0], fixed: true, texture: "assets/brick.bmp")
st.initOnce(setupWorld)

aim = viz.aimControl("a1", ptr, origin: [0.0, 0.0])
mv = viz.moveControl("m1", ptr, minX: -5.0, maxX: 5.0)

sc = viz.scene(preset: "meadow", bounds: [-8.0, 8.0, -6.0, 6.0])
sc.sprite("hero_sp", [mv.x, 1.0], 1.5, 1.5, image: "assets/hero.bmp", flipX: true)
sc.rect("crate_r", [2.0, 0.0], 1.2, 1.2, texture: "assets/brick.bmp")
sc.attach(w, step: true, dt: clk.dt)
sc.overlay(
  title: "Score {st.score}",
  subtitle: "HP {defState.hp} L={legacyVal}",
  bar: ["Energy", 75, 100, "#22C55E"],
  stats: [["Score", st.score, "#FACC15"]]
)
sc.render()
''';

      final r0 = await session.run(code);
      expect(r0.succeeded, isTrue, reason: '${r0.error}');
      final scene0 = r0.lastGeometryScene;
      expect(scene0, isNotNull);
      expect(scene0!.backgroundGradient, isNotEmpty);
      expect(scene0.hudLabels.length, equals(2));
      expect(scene0.hudBars.length, equals(1));
      expect(scene0.readings.length, equals(1));
      expect(scene0.textures.containsKey('assets/hero.bmp'), isTrue);
      expect(scene0.textures.containsKey('assets/brick.bmp'), isTrue);
      expect(scene0.textures['assets/hero.bmp'],
          startsWith('data:image/bmp;base64,'));
      expect(scene0.primitives.any((p) => p is QudsGeoSprite), isTrue);

      // JSON round-trip and SVG export preserve sprite + textures + HUD!
      final rt = QudsGeometrySceneOutput.fromJson(scene0.toJson());
      expect(rt.textures.length, equals(2));
      expect(rt.hudLabels.length, equals(2));
      expect(rt.hudBars.length, equals(1));
      expect(rt.primitives.any((p) => p is QudsGeoSprite), isTrue);
      expect(rt.toSvg(), contains('<image '));

      // Frame 1 with button click triggers @viz.on once, does NOT re-run @viz.once!
      session.patchInteractiveInputs({'boost': 1});
      final r1 = await session.stepFrame(1 / 60);
      expect(r1.succeeded, isTrue, reason: '${r1.error}');
      expect(r1.lastGeometryScene!.hudLabels.first.text, equals('Score 52'));
    });

    test(
        'quds:game unifies 3D & 2D games, real image textures, and composable prefabs',
        () async {
      final ws = QudsWorkspace(name: 'game_pkg_test');
      final session = QudsSession(
        policy: QudsExecutionPolicy.scientific(),
        projectWorkspace: ws,
      );

      const code3d = '''
use quds:game as game
use quds:assets as assets

@game.once
makeAssets():
  game.makeTexture("assets/brick.bmp", "brick", size: 32)
  assets.savePixelGrid("assets/badge.bmp", [["#EF4444", "#FACC15"], ["#38BDF8", "#10B981"]], scale: 4)

g = game.create("Textured 3D Demo", mode: "3d", preset: "meadow")
g.camera(pos: [0.0, 5.0, -10.0], target: [0.0, 1.0, 5.0])
g.plane("ground", pos: [0.0, 0.0, 4.0], size: [20.0, 20.0], texture: "assets/brick.bmp", uvScale: 3.0)
g.box("emblem", pos: [0.0, 1.0, 4.0], size: [2.0, 2.0, 2.0], texture: "assets/badge.bmp")
g.car("racer", pos: [-3.0, 0.0, 4.0], color: "#EF4444")
g.hero("player", pos: [3.0, 0.0, 4.0])
g.tree("pine", pos: [6.0, 0.0, 8.0])
g.coin("gold", pos: [0.0, 2.5, 4.0])
g.sfx("coin")
g.overlay(title: "3D Prefabs & Textures", stats: [["Textures", 2, "#38BDF8"]])
g.render()
''';

      final r = await session.run(code3d);
      expect(r.succeeded, isTrue, reason: '${r.error}');
      final sc3d = r.lastGame3DScene;
      expect(sc3d, isNotNull);
      expect(sc3d!.textures.containsKey('assets/brick.bmp'), isTrue);
      expect(sc3d.textures.containsKey('assets/badge.bmp'), isTrue);
      expect(ws.hasAnyFile('assets/brick.bmp'), isTrue);
      expect(ws.hasAnyFile('assets/badge.bmp'), isTrue);

      // Every single mesh emitted by quds:game prefabs is a pure general-purpose primitive!
      const corePrimitives = {
        'box',
        'sphere',
        'cylinder',
        'cone',
        'pyramid',
        'plane',
        'ring',
      };
      for (final m in sc3d.meshes) {
        expect(corePrimitives.contains(m.kind), isTrue,
            reason: 'Expected core primitive, got ${m.kind} (${m.id})');
      }
      expect(sc3d.meshes.length, greaterThan(20));
      expect(r.outputs.any((o) => o is QudsAudioOutput), isTrue);
    });
  });
}
