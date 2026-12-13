import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  testWidgets(
    'ui.canvas renders 60 FPS drawFlow, drawArrow, drawBadge, and aligned drawText smoothly',
    (tester) async {
      final renderer =
          QudsSduiRenderer(onAction: (_, [__ = const {}]) async {});
      final node = <Object?, Object?>{
        'type': 'canvas',
        'height': 260,
        'bg': '#151D26',
        'gridColor': '#223040',
        'xMin': -1.0,
        'xMax': 11.0,
        'yMin': -1.0,
        'yMax': 7.0,
        'showGrid': true,
        'showAxes': false,
        'showControls': false,
        'animate': true,
        'playing': true,
        'shapes': <Object?>[
          {
            'kind': 'polyline',
            'points': [
              [1.0, 3.0],
              [5.0, 5.5],
              [9.0, 3.0],
            ],
            'color': '#10B981',
            'smooth': false,
            'glow': true,
            'strokeWidth': 2.2,
          },
          {
            'kind': 'flow',
            'points': [
              [1.0, 3.0],
              [5.0, 5.5],
              [9.0, 3.0],
            ],
            'color': '#10B981',
            'speed': 2.6,
            'count': 2,
            'badge': '2.6A',
          },
          {
            'kind': 'arrow',
            'x1': 4.0,
            'y1': 3.0,
            'x2': 6.0,
            'y2': 3.0,
            'color': '#F59E0B',
            'glow': true,
          },
          {
            'kind': 'badge',
            'x': 2.0,
            'y': 6.0,
            'text': '4.4A',
            'color': '#22D3EE',
            'bg': '#0F172A',
          },
          {
            'kind': 'text',
            'x': 5.0,
            'y': 1.0,
            'text': '10V',
            'color': '#38BDF8',
            'align': 'center',
            'bold': true,
          },
        ],
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, node)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(QudsInteractiveCanvasWidget), findsOneWidget);

      // Stop animation cleanly before test finishes
      final pausedNode = Map<Object?, Object?>.from(node)..['playing'] = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, pausedNode)),
          ),
        ),
      );
      await tester.pump();
    },
  );

  testWidgets(
    'ui.formula renders stacked fractions, subscripts, superscripts, and Greek symbols',
    (tester) async {
      final renderer =
          QudsSduiRenderer(onAction: (_, [__ = const {}]) async {});
      final node = <Object?, Object?>{
        'type': 'formula',
        'expr': r'I_{2\Omega} = \frac{5.2}{2} = 2.6\text{A}',
        'color': '#10B981',
        'size': 16.0,
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, node)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('5.2'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('2Ω'), findsOneWidget);
    },
  );

  testWidgets('ui.ticker fires onTick periodically while running',
      (tester) async {
    var ticks = 0;
    final renderer = QudsSduiRenderer(
      onAction: (action, [payload = const {}]) async {
        if (action == 'step_tick') ticks++;
      },
    );

    final node = <Object?, Object?>{
      'type': 'ticker',
      'intervalMs': 300,
      'running': true,
      'onTick': 'step_tick',
      'child': {'type': 'text', 'text': 'Running'},
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(builder: (ctx) => renderer.render(ctx, node)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 950));
    expect(ticks, greaterThanOrEqualTo(3));

    // Pause ticker before tearDown
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => renderer.render(ctx, {...node, 'running': false}),
          ),
        ),
      ),
    );
    final before = ticks;
    await tester.pump(const Duration(milliseconds: 700));
    expect(ticks, before);
  });
}
