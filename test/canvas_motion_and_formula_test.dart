import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('General-purpose 2D canvas motion, formula, and ticker SDUI primitives',
      () {
    test('quds:ui builds drawFlow, drawArrow, drawBadge, formula, and ticker',
        () async {
      final session = QudsSession();
      final res = await session.run(r'''
use quds:ui as ui

buildScene() -> Map:
  flow = ui.drawFlow(
    points: [[0.0, 0.0], [5.0, 5.0]],
    color: "#10B981",
    speed: 2.6,
    count: 3,
    badge: "2.6A"
  )
  arr = ui.drawArrow(x1: 0.0, y1: 0.0, x2: 2.0, y2: 1.0, color: "#38BDF8", glow: true)
  bdg = ui.drawBadge(x: 2.5, y: 2.5, text: "4.4A", color: "#FFFFFF", bg: "#0F172A")
  c = ui.canvas(
    height: 280,
    bg: "#151D26",
    gridColor: "#223040",
    animate: true,
    playing: true,
    shapes: [flow, arr, bdg]
  )
  eq = ui.formula("I_[2\\Omega] = \\frac[5.2][2] = 2.6A", color: "#10B981", size: 16.0)
  return ui.ticker(
    intervalMs: 2500,
    running: true,
    onTick: "next_step",
    child: ui.column([c, eq])
  )

buildScene()
''');

      expect(res.succeeded, isTrue, reason: '${res.error}');
      final ticker = res.value as Map<Object?, Object?>;
      expect(ticker['type'], 'ticker');
      expect(ticker['intervalMs'], 2500);
      expect(ticker['onTick'], 'next_step');
      final col = ticker['child'] as Map<Object?, Object?>;
      final children = col['children'] as List<Object?>;
      final canvas = children[0] as Map<Object?, Object?>;
      expect(canvas['animate'], isTrue);
      expect(canvas['gridColor'], '#223040');
      final shapes = canvas['shapes'] as List<Object?>;
      expect((shapes[0] as Map)['kind'], 'flow');
      expect((shapes[0] as Map)['badge'], '2.6A');
      expect((shapes[1] as Map)['kind'], 'arrow');
      expect((shapes[2] as Map)['kind'], 'badge');
      final formula = children[1] as Map<Object?, Object?>;
      expect(formula['type'], 'formula');
      expect('${formula['expr']}', contains(r'\frac[5.2][2]'));
    });
  });
}
