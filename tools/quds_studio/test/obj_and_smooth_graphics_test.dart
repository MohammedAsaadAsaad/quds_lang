import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/charts_pro_widgets.dart';
import 'package:quds_studio/engine3d_widget.dart';

/// Generates a smooth high-resolution parametric torus Wavefront `.obj` + `.mtl`
/// with two contrasting bands (`GoldBand` and `SapphireBand`) to verify `.obj`,
/// `.mtl`, vertex normals, and smooth Gouraud shading in `Quds Player` / `Quds Studio`.
(String obj, String mtl) _buildSmoothTorusObj({
  int majorSegs = 28,
  int minorSegs = 16,
  double majorR = 1.0,
  double minorR = 0.36,
}) {
  final sb = StringBuffer()..writeln('mtllib torus_gem.mtl');
  for (var i = 0; i < majorSegs; i++) {
    final u = 2 * math.pi * i / majorSegs;
    final cu = math.cos(u), su = math.sin(u);
    for (var j = 0; j < minorSegs; j++) {
      final v = 2 * math.pi * j / minorSegs;
      final cv = math.cos(v), sv = math.sin(v);
      final r = majorR + minorR * cv;
      final x = r * cu;
      final y = minorR * sv;
      final z = r * su;
      sb.writeln(
          'v ${x.toStringAsFixed(5)} ${y.toStringAsFixed(5)} ${z.toStringAsFixed(5)}');
      final nx = cv * cu;
      final ny = sv;
      final nz = cv * su;
      sb.writeln(
          'vn ${nx.toStringAsFixed(5)} ${ny.toStringAsFixed(5)} ${nz.toStringAsFixed(5)}');
    }
  }
  for (var i = 0; i < majorSegs; i++) {
    final iNext = (i + 1) % majorSegs;
    sb.writeln((i % 2 == 0) ? 'usemtl SapphireBand' : 'usemtl GoldBand');
    for (var j = 0; j < minorSegs; j++) {
      final jNext = (j + 1) % minorSegs;
      final a = i * minorSegs + j + 1;
      final b = iNext * minorSegs + j + 1;
      final c = iNext * minorSegs + jNext + 1;
      final d = i * minorSegs + jNext + 1;
      sb.writeln('f $a//$a $b//$b $c//$c $d//$d');
    }
  }
  const mtl = '''
newmtl SapphireBand
Kd 0.14 0.56 0.96
newmtl GoldBand
Kd 0.96 0.68 0.12
''';
  return (sb.toString(), mtl);
}

Future<void> _captureBoundaryPng(
  WidgetTester tester,
  GlobalKey key,
  String? outPath,
) async {
  if (outPath == null || outPath.isEmpty) return;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final data = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  if (data != null) {
    final file = File(outPath);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data.buffer.asUint8List());
  }
}

void main() {
  testWidgets(
    'Quds Studio / Quds Player QudsGame3DCanvas renders Wavefront .obj + .mtl & smooth Gouraud 3D shapes',
    (tester) async {
      final (torusObj, torusMtl) = _buildSmoothTorusObj();
      final workspace = QudsWorkspace(
        files: {
          'assets/torus_gem.obj': torusObj,
          'assets/torus_gem.mtl': torusMtl,
        },
      );

      final session = QudsSession(projectWorkspace: workspace);
      addTearDown(session.dispose);

      final run = await session.run('''
use quds:engine3d as e3d

s = e3d.scene("OBJ & Smooth 3D Lab", preset: "space")
s.camera(pos: [0.0, 4.2, -9.2], lookAt: [0.0, 0.8, 0.0], fov: 56.0)
s.model("torus", path: "assets/torus_gem.obj", pos: [0.0, 1.3, 0.0], scale: 3.4, rot: [0.42, 0.55, 0.18], material: "glossy")
s.sphere("orb", pos: [-3.4, 1.1, 0.4], radius: 1.1, color: "#10B981", material: "glossy")
s.cylinder("pillar", pos: [3.4, 1.1, 0.4], radius: 0.75, height: 2.2, color: "#EC4899", material: "metal")
s.cone("spire", pos: [3.4, 2.8, 0.4], radius: 0.82, height: 1.3, color: "#F59E0B", material: "glossy")
s.render()
''');

      expect(run.succeeded, isTrue, reason: '${run.error}');
      final scene = run.outputs.whereType<QudsGame3DSceneOutput>().last;
      final torus = scene.meshes.firstWhere((m) => m.id == 'torus');
      expect(torus.kind, 'mesh');
      expect(torus.smooth, isTrue);
      expect(torus.normals, isNotNull);
      expect(torus.normals!.length, torus.vertices!.length);
      expect(torus.faceColors, isNotNull);
      expect(torus.faceColors!.toSet().length, greaterThanOrEqualTo(2));

      final orb = scene.meshes.firstWhere((m) => m.id == 'orb');
      expect(orb.segments, greaterThanOrEqualTo(20));

      final boundaryKey = GlobalKey();
      tester.view.physicalSize = const Size(900, 560);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF0B1120),
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: SizedBox(
                  width: 860,
                  height: 520,
                  child: QudsGame3DCanvas(scene: scene, height: 520),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final outDir = Platform.environment['QUDS_VISUAL_OUT'];
      if (outDir != null && outDir.isNotEmpty) {
        await _captureBoundaryPng(
          tester,
          boundaryKey,
          '$outDir/smooth_3d_obj_and_primitives.png',
        );
      }
    },
  );

  testWidgets(
    'QudsProChart2DCanvas (monotone Hermite) and QudsSurface3DCanvas (GPU Gouraud surface) render smoothly',
    (tester) async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final run = await session.run('''
use quds:viz as viz
use quds:math as math

xs = []
ys1 = []
for i in 0..48:
    x = -6.0 + i * 0.25
    xs.add(x)
    ys1.add(math.sin(x * 1.4) * math.exp(-0.04 * x * x) * 2.2)

viz.plot(xs, ys1, title: "Smooth Math Function (Fritsch-Carlson Hermite)", name: "Damped Sine", kind: "area", color: "#38BDF8", xLabel: "x", yLabel: "f(x)")

ripple(x: double, y: double) -> double:
    r = math.sqrt(x * x + y * y)
    return math.sin(r * 1.4) / (0.65 + r * 0.45)

viz.surface3d(ripple, xMin: -5.0, xMax: 5.0, yMin: -5.0, yMax: 5.0, steps: 36, title: "Smooth 3D Sinc Ripple (GPU Gouraud)", colorMap: "plasma", wireframe: false)
''');

      expect(run.succeeded, isTrue, reason: '${run.error}');
      final plot2d = run.outputs.whereType<QudsPlot2DOutput>().last;
      final surface3d = run.outputs.whereType<QudsSurface3DOutput>().last;
      expect(plot2d.series.first.smooth, isTrue);
      expect(surface3d.zs.length, greaterThanOrEqualTo(34));

      final boundaryKey = GlobalKey();
      tester.view.physicalSize = const Size(1100, 560);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            backgroundColor: const Color(0xFF090E1A),
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: SizedBox(
                  width: 1060,
                  height: 500,
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: QudsProChart2DCanvas(
                            plot: plot2d,
                            isDark: true,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: QudsProChart3DCanvas(
                            surface: surface3d,
                            isDark: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final outDir = Platform.environment['QUDS_VISUAL_OUT'];
      if (outDir != null && outDir.isNotEmpty) {
        await _captureBoundaryPng(
          tester,
          boundaryKey,
          '$outDir/smooth_2d_3d_math_charts.png',
        );
      }
    },
  );
}
