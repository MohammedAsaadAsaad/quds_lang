import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  group('Quds Player v2.19.0 bookPager, floating popup alignY & ticker alias', () {
    testWidgets('ui.bookPager RTL swipe right triggers onNext and swipe left triggers onPrev with 3D transform', (tester) async {
      final actions = <String>[];
      final renderer = QudsSduiRenderer.fromHandler(
        onAction: (action, payload) async {
          actions.add(action);
        },
      );

      Map<Object?, Object?> buildTree(int page) => {
            'type': 'bookPager',
            'key': 'mushaf_book',
            'pageKey': page,
            'rtl': true,
            'canNext': page < 604,
            'canPrev': page > 1,
            'onNext': 'next_page',
            'onPrev': 'prev_page',
            'bg': '#FBF6E8',
            'child': {'type': 'text', 'text': 'Page $page'},
            'nextChild': {'type': 'text', 'text': 'Page ${page + 1}'},
            'prevChild': {'type': 'text', 'text': 'Page ${page - 1}'},
          };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: 760,
              child: Builder(builder: (ctx) => renderer.render(ctx, buildTree(2))),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Page 2'), findsOneWidget);

      // RTL Arabic book: dragging RIGHT (dx > 0) turns to NEXT page
      await tester.drag(find.text('Page 2'), const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(actions, contains('next_page'));

      // Update to Page 3 (programmatic / settled) then swipe LEFT (dx < 0) -> PREV page
      actions.clear();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: 760,
              child: Builder(builder: (ctx) => renderer.render(ctx, buildTree(3))),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('Page 3'), const Offset(-220, 0));
      await tester.pumpAndSettle();
      expect(actions, contains('prev_page'));
    });

    testWidgets('ui.positioned alignY floats popup without blocking taps outside it', (tester) async {
      final actions = <String>[];
      final renderer = QudsSduiRenderer.fromHandler(
        onAction: (action, payload) async {
          actions.add(action);
        },
      );

      final tree = {
        'type': 'stack',
        'fit': 'expand',
        'children': [
          {
            'type': 'box',
            'bg': '#FBF6E8',
            'onTap': 'bg_tap',
            'child': {'type': 'text', 'text': 'Background'},
          },
          {
            'type': 'positioned',
            'alignX': 0.0,
            'alignY': -0.5,
            'child': {
              'type': 'box',
              'bg': '#0F6A4A',
              'padding': 10,
              'onTap': 'popup_tap',
              'child': {'type': 'text', 'text': 'PopupAction'},
            },
          },
        ],
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: 760,
              child: Builder(builder: (ctx) => renderer.render(ctx, tree)),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('PopupAction'));
      await tester.pump();
      expect(actions, ['popup_tap']);

      // Tap near bottom inside 600px test viewport outside popup -> must pass through to background!
      await tester.tapAt(const Offset(195, 520));
      await tester.pump();
      expect(actions, ['popup_tap', 'bg_tap']);
    });

    testWidgets('ui.ticker fires onTick reliably', (tester) async {
      var ticks = 0;
      final renderer = QudsSduiRenderer.fromHandler(
        onAction: (action, payload) async {
          if (action == 'dl_poll_tick') ticks++;
        },
      );

      final tree = {
        'type': 'ticker',
        'key': 'dl_ticker',
        'intervalMs': 100,
        'running': true,
        'onTick': 'dl_poll_tick',
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, tree)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(ticks, greaterThanOrEqualTo(3));

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
