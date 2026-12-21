import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  group('QUDS-178: multi-variable for-in destructuring', () {
    const aotSource = r'''
main():
  var s = -99.0
  layers = [
    (8, 92.0, 26.0, "#8f3274", 0.0),
    (8, 72.0, 22.0, "#c2509d", 0.2),
    (6, 48.0, 16.0, "#f080cb", 0.45),
  ]
  var totalN = 0
  var sumS = 0.0
  for (n, L, W, c, s) in layers:
    totalN += n
    sumS += s
  var unparen = 0.0
  for n, L, _, _, s in layers:
    unparen += L + s
  print "{totalN}|{sumS.toStringAsFixed(2)}|{unparen.toStringAsFixed(2)}|{s.toStringAsFixed(1)}"
''';

    test('compiles and runs in Dart AOT without clobbering outer bindings',
        () async {
      final result = compile(aotSource);
      final dir = await Directory.systemTemp.createTemp('quds_for_destr_');
      try {
        final dartFile = File('${dir.path}/main.dart');
        await dartFile.writeAsString(result.dart);
        final proc = await Process.run('dart', ['run', dartFile.path]);
        expect(proc.exitCode, 0, reason: '${proc.stderr}');
        expect((proc.stdout as String).trim(), '22|0.65|212.65|-99.0');
      } finally {
        await dir.delete(recursive: true);
      }
    });

    for (final preferBytecode in [true, false]) {
      test(
          'runs in interpreter (${preferBytecode ? "Register VM" : "AST"}) for records and lists',
          () async {
        final session = QudsSession(policy: QudsExecutionPolicy.scientific());
        final res = await session.run(
          '''
$aotSource
rows = [[1, 2, 3], [4, 5, 6]]
var rowSum = 0
for [a, b, c] in rows:
  rowSum += a + b + c
main()
print rowSum
''',
          preferBytecode: preferBytecode,
        );
        expect(res.succeeded, isTrue, reason: '${res.error}');
        expect(res.printedLines, equals(['22|0.65|212.65|-99.0', '21']));
      });
    }
  });

  group('NumPy-style vectorized Float64Array operations', () {
    for (final preferBytecode in [true, false]) {
      test(
          'supports arange, linspace, zeros, ones, full, broadcasting, and vectorized dart:math (${preferBytecode ? "Register VM" : "AST"})',
          () async {
        final session = QudsSession(policy: QudsExecutionPolicy.scientific());
        final res = await session.run(
          r'''
use dart:math

var a = 2.0 + Float64Array.arange(5) * 0.5
b = Float64Array.full(5, 1.0)
c = Float64Array.linspace(0.0, 2.0, 5)
z = Float64Array.zeros(5)
o = Float64Array.ones(5)

diff = a - b
scaled = 2.0 * diff + o - z
div = scaled / 2.0
sq = (c ** 2.0) + (-b)
trig = sin(a) * sin(a) + cos(a) * cos(a)

var acc = Float64Array.zeros(5)
acc += c * 10.0

print "{a.length}|{diff[0].toStringAsFixed(1)}|{diff[4].toStringAsFixed(1)}"
print "{div[2].toStringAsFixed(2)}|{sq[4].toStringAsFixed(1)}"
print "{trig.mean().toStringAsFixed(4)}|{acc.sum().toStringAsFixed(1)}"
print "{c.min().toStringAsFixed(1)}|{c.max().toStringAsFixed(1)}|{Float64Array([3.0, 4.0]).norm().toStringAsFixed(1)}"
''',
          preferBytecode: preferBytecode,
        );
        expect(res.succeeded, isTrue, reason: '${res.error}');
        expect(
          res.printedLines,
          equals([
            '5|1.0|3.0',
            '2.50|3.0',
            '1.0000|50.0',
            '0.0|2.0|5.0',
          ]),
        );
      });
    }
  });

  group(
      'Generative Art Demos (Turtle Spiral, Lotus Bloom, 150 Double Pendulums)',
      () {
    test('Demo 1: Rainbow Hexagonal Spiral with quds:pen bgColor, lime, glow',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      const code = r'''
use quds:pen as pen

pen.bgColor("black")
colors = ["red", "orange", "yellow", "lime", "cyan", "violet"]
pen.width(2.0)
for i in 0..<180:
  pen.color(colors[i % 6])
  pen.forward(i * 2.0)
  pen.right(59.0)

pen.render(title: "Rainbow Hexagonal Spiral", animate: true, duration: 5.0, showPen: false, glow: true, hud: false)
''';
      final frames = await session.runTimeline(code, frames: 3, dt: 1.5);
      expect(frames, hasLength(3));
      for (final f in frames) {
        expect(f.succeeded, isTrue, reason: '${f.error}');
        final scene = f.lastGeometryScene!;
        expect(scene.backgroundColor, '#000000');
      }
      final curves = frames.last.lastGeometryScene!.primitives
          .whereType<QudsGeoCurve>()
          .toList();
      expect(curves.length, greaterThan(50));
      expect(curves.any((c) => c.color == '#00FF00' && c.glow), isTrue);
    });

    test('Demo 2: Animated Lotus Bloom using quds:pen + multi-var for-in + **',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      const code = r'''
use dart:math
use quds:pen as pen
use quds:viz as viz

clk = viz.animate(fps: 60, duration: 4.0, loop: true)
t = clk.progress

layers = [
  (8, 92.0, 26.0, "#8f3274", 0.0),
  (8, 72.0, 22.0, "#c2509d", 0.2),
  (6, 48.0, 16.0, "#f080cb", 0.45),
]

pen.bgColor("#04060e")
pen.width(0.8)

drawPetal(ang: double, L: double, W: double, col: String):
  pen.up()
  pen.goto(0.0, 0.0)
  pen.color(col)
  pen.fillColor(col)
  pen.beginFill()
  for k in 0..32:
    u = pi * k / 32.0
    r = L * sin(u)
    w = W * sin(u) * cos(u) * (1.0 - 0.3 * sin(u))
    px = r * cos(ang) - w * sin(ang)
    py = r * sin(ang) + w * cos(ang)
    pen.goto(px, py)
  pen.endFill()

g = t ** 0.9
for n, L, W, col, startAt in layers:
  var p = (t - startAt) / (1.0 - startAt)
  if p < 0.0:
    p = 0.0
  if p > 1.0:
    p = 1.0
  if p > 0.0:
    for i in 0..<n:
      ang = 2.0 * pi * i / n + startAt * 1.4
      drawPetal(ang, L * (p ** 0.7), W * p, col)

pen.up()
pen.goto(0.0, 0.0)
if g > 0.05:
  pen.dot(14.0 * g, "#ffd746", glow: true)

pen.render(title: "Lotus Bloom", bounds: [-120.0, 120.0, -120.0, 120.0], fps: 60, showPen: false, hud: false)
''';
      final frames = await session.runTimeline(code, frames: 4, dt: 1.0);
      expect(frames, hasLength(4));
      for (final f in frames) {
        expect(f.succeeded, isTrue, reason: '${f.error}');
        expect(f.lastGeometryScene?.backgroundColor, '#04060e');
      }
      // At t=3.0s (frame 3), all 3 layers (8 + 8 + 6 = 22 petals) should be rendered
      final polys = frames[3]
          .lastGeometryScene!
          .primitives
          .whereType<QudsGeoPolygon>()
          .toList();
      expect(polys.length, 22);
      expect(polys.first.fill, '#8f3274');
      expect(
        frames[3].lastGeometryScene!.primitives.whereType<QudsGeoCircle>(),
        isNotEmpty,
      );
    });

    test(
        'Demo 3: Double Pendulum Chaos (150 pendulums) with NumPy-style Float64Array physics',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      const code = r'''
use dart:math
use quds:viz as viz

clk = viz.animate(fps: 60)
N = 150
dt = 0.008
g = 9.81

st = viz.store(
  "double_pendulum",
  a: 2.0 + Float64Array.arange(N) * 0.001,
  b: Float64Array.full(N, 2.0),
  u: Float64Array.zeros(N),
  v: Float64Array.zeros(N),
  t: 0.0,
  trails: [for _ in 0..<N: []],
)

var a = st.a
var b = st.b
var u = st.u
var v = st.v
var simT = st.t
trails = st.trails

for _ in 0..<3:
  D = a - b
  s = sin(D)
  c = cos(D)
  q = 3.0 - cos(2.0 * D)
  A = (-3.0 * g * sin(a) - g * sin(a - 2.0 * b) - 2.0 * s * (v * v + u * u * c)) / q
  B = (2.0 * s * (2.0 * u * u + 2.0 * g * cos(a) + v * v * c)) / q
  u += A * dt
  v += B * dt
  a += u * dt
  b += v * dt
  simT += dt

x = sin(a) + sin(b)
y = -cos(a) - cos(b)

st.a = a
st.b = b
st.u = u
st.v = v
st.t = simT

sc = viz.scene(
  title: "Double Pendulum Chaos",
  bg: "#000000",
  grid: false,
  axes: false,
  bounds: [-2.3, 2.3, -2.3, 2.3],
)

for i in 0..<N:
  tr = trails[i]
  tr.add([x[i], y[i]])
  if tr.length > 24:
    tr.removeAt(0)
  hue = 95.0 + 45.0 * (i / N)
  col = viz.hsl(hue, 0.92, 0.56)
  if tr.length >= 2:
    sc.trail("tr_{i}", tr, color: col, strokeWidth: 1.4, glow: true)
  sc.point("tip_{i}", x[i], y[i], color: col, radius: 2.2)

sc.hud("DOUBLE PENDULUM CHAOS", x: 0.5, y: 0.06, color: "#F8FAFC")
sc.hud("t = {simT.toStringAsFixed(2)} s", x: 0.08, y: 0.94, color: "#94A3B8")
sc.render()
print "{x.length}|{simT.toStringAsFixed(3)}|{(a[149] - a[0]).abs().toStringAsFixed(4)}"
''';
      final frames = await session.runTimeline(code, frames: 6, dt: 1.0 / 60.0);
      expect(frames.first.succeeded, isTrue, reason: '${frames.first.error}');
      expect(frames, hasLength(6));
      for (final f in frames) {
        expect(f.succeeded, isTrue, reason: '${f.error}');
      }
      final lastScene = frames.last.lastGeometryScene!;
      expect(lastScene.backgroundColor, '#000000');
      expect(lastScene.primitives.whereType<QudsGeoCurve>().length, 150);
      expect(lastScene.primitives.whereType<QudsGeoPoint>().length, 150);
      // Verify simulation advanced time across frames (6 frames * 3 substeps * 0.008 = 0.144s)
      expect(frames.last.printedLines.single, startsWith('150|0.144|'));
    });
  });
}
