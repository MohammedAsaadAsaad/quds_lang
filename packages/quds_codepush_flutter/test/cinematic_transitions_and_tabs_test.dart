import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  testWidgets(
    'ui.canvas hides bounds when showControls is false and uses AspectRatio when lockAspect is true',
    (tester) async {
      final renderer =
          QudsSduiRenderer(onAction: (_, [__ = const {}]) async {});
      final node = <Object?, Object?>{
        'type': 'canvas',
        'height': 240,
        'xMin': -1.0,
        'xMax': 30.0,
        'yMin': -1.0,
        'yMax': 30.0,
        'lockAspect': true,
        'showControls': false,
        'showGrid': false,
        'showAxes': false,
        'shapes': <Object?>[
          {
            'kind': 'rect',
            'x': 0,
            'y': 0,
            'width': 7,
            'height': 7,
            'radius': 10,
            'fill': '#0F766E',
            'strokeWidth': 0,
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
      await tester.pumpAndSettle();

      expect(find.textContaining('X:['), findsNothing);
      expect(find.byType(AspectRatio), findsOneWidget);
    },
  );

  testWidgets(
    'all 6 cinematic custom transitions (curtain, dissolve, blinds, iris, flip3d, wave) animate cleanly',
    (tester) async {
      final renderer =
          QudsSduiRenderer(onAction: (_, [__ = const {}]) async {});
      final presets = [
        'curtain',
        'dissolve',
        'blinds',
        'iris',
        'flip3d',
        'wave',
      ];
      var step = 0;

      for (final preset in presets) {
        step++;
        final node = <Object?, Object?>{
          'type': 'transition',
          'routeKey': 'route_${preset}_$step',
          'transitionType': preset,
          'durationMs': 240,
          'child': {
            'type': 'text',
            'text': 'Stage $preset',
          },
        };
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(builder: (ctx) => renderer.render(ctx, node)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 90));
        await tester.pumpAndSettle();
        expect(find.text('Stage $preset'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'segmentedTabs supports tapping, dragging the tab pill, and swiping tab content',
    (tester) async {
      final selectedIndices = <int>[];
      final renderer = QudsSduiRenderer(
        onAction: (action, [payload = const {}]) async {
          if (action == 'set_tab' && payload['index'] is int) {
            selectedIndices.add(payload['index'] as int);
          }
        },
      );

      Map<Object?, Object?> buildTree(int active) => {
            'type': 'segmentedTabs',
            'key': 'demo_tabs',
            'tabs': [
              {'title': 'Studio', 'icon': 'sparkle'},
              {'title': 'Favorites', 'icon': 'star'},
              {'title': 'Host', 'icon': 'verified'},
            ],
            'activeIndex': active,
            'onChanged': 'set_tab',
            'swipeable': true,
            'draggable': true,
            'transitionType': 'curtain',
            'body': {
              'type': 'box',
              'height': 180,
              'bg': '#FFFFFF',
              'child': {'type': 'text', 'text': 'Tab Body $active'},
            },
          };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, buildTree(0))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Tap second tab
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();
      expect(selectedIndices, contains(1));

      // 2. Rebuild at active=1, drag the tab pill right to tab 2
      selectedIndices.clear();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, buildTree(1))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final favCenter = tester.getCenter(find.text('Favorites'));
      final hostCenter = tester.getCenter(find.text('Host'));
      await tester.dragFrom(favCenter, hostCenter - favCenter);
      await tester.pumpAndSettle();
      expect(selectedIndices, contains(2));

      // 3. Rebuild at active=2, swipe body right (in LTR -> goes back to tab 1)
      selectedIndices.clear();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, buildTree(2))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('Tab Body 2'), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(selectedIndices, contains(1));
    },
  );
}
