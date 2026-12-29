import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  testWidgets('ui.qrCode renders scannable QR painter without errors', (tester) async {
    final renderer = QudsSduiRenderer(onAction: (_, [__ = const {}]) async {});
    final tree = <Object?, Object?>{
      'type': 'center',
      'child': {
        'type': 'qrCode',
        'data': 'quds-lan://192.168.43.1:41975',
        'size': 180,
        'fg': '#0F172A',
        'bg': '#FFFFFF',
      },
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(builder: (ctx) => renderer.render(ctx, tree)),
        ),
      ),
    );
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('ui.reorderableRow dispatches onReorder on horizontal drag and onFlickUp on upward drag', (tester) async {
    final events = <Map<String, Object?>>[];
    final renderer = QudsSduiRenderer(
      onAction: (action, [payload = const {}]) async {
        events.add({'action': action, ...payload});
      },
    );

    final tree = <Object?, Object?>{
      'type': 'reorderableRow',
      'key': 'test_strip',
      'itemWidth': 60,
      'height': 100,
      'gap': 8,
      'fitWidth': true,
      'onReorder': 'did_reorder',
      'onFlickUp': 'did_flick',
      'flickThreshold': 40,
      'flickLabel': 'THROW',
      'children': [
        {'type': 'box', 'width': 60, 'height': 80, 'bg': '#FFFFFF', 'child': {'type': 'text', 'text': 'C0'}},
        {'type': 'box', 'width': 60, 'height': 80, 'bg': '#FFFFFF', 'child': {'type': 'text', 'text': 'C1'}},
        {'type': 'box', 'width': 60, 'height': 80, 'bg': '#FFFFFF', 'child': {'type': 'text', 'text': 'C2'}},
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: Builder(builder: (ctx) => renderer.render(ctx, tree)),
            ),
          ),
        ),
      ),
    );

    // 1. Horizontal drag C0 right -> reorders from 0 to 2
    final c0 = find.text('C0');
    await tester.drag(c0, const Offset(140, 0));
    await tester.pumpAndSettle();
    expect(
      events.any((e) => e['action'] == 'did_reorder' && e['oldIndex'] == 0 && (e['newIndex'] as int) > 0),
      isTrue,
      reason: 'Expected did_reorder event, got $events',
    );

    // 2. Upward flick C1 -> triggers did_flick
    events.clear();
    final c1 = find.text('C1');
    await tester.drag(c1, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(
      events.any((e) => e['action'] == 'did_flick' && e['index'] == 1),
      isTrue,
      reason: 'Expected did_flick event, got $events',
    );
  });

  testWidgets('ui.reorderableRow supports 15 overlapping tappable items on 360px mobile width with smooth multi-frame drag, flick-up, and tap', (tester) async {
    final events = <Map<String, Object?>>[];
    final renderer = QudsSduiRenderer(
      onAction: (action, [payload = const {}]) async {
        events.add({'action': action, ...payload});
      },
    );

    final tree = <Object?, Object?>{
      'type': 'reorderableRow',
      'key': 'dense_hand',
      'itemWidth': 56,
      'height': 108,
      'gap': 4,
      'fitWidth': true,
      'onReorder': 'did_reorder',
      'onFlickUp': 'did_flick',
      'flickThreshold': 40,
      'flickLabel': 'THROW',
      'children': [
        for (var i = 0; i < 15; i++)
          {
            'type': 'box',
            'width': 56,
            'height': 84,
            'bg': '#FFFFFF',
            'onTap': 'tap_item',
            'payload': {'idx': i},
            'child': {'type': 'text', 'text': 'X$i'},
          },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              child: Builder(builder: (ctx) => renderer.render(ctx, tree)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Multi-frame horizontal drag starting on left side (item 1) rightward by 90px
    final rowRect = tester.getRect(find.byType(SizedBox).first);
    final startPos = Offset(rowRect.left + 32, rowRect.center.dy);
    final g1 = await tester.startGesture(startPos);
    await tester.pump(const Duration(milliseconds: 20));
    await g1.moveBy(const Offset(15, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await g1.moveBy(const Offset(35, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await g1.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await g1.up();
    await tester.pumpAndSettle();
    expect(
      events.any((e) => e['action'] == 'did_reorder' && (e['newIndex'] as int) > (e['oldIndex'] as int)),
      isTrue,
      reason: 'Expected multi-frame horizontal did_reorder on 15-item 360px row, got $events',
    );

    // 2. Multi-frame upward flick on center item
    events.clear();
    final flickStart = Offset(rowRect.center.dx, rowRect.center.dy);
    final g2 = await tester.startGesture(flickStart);
    await tester.pump(const Duration(milliseconds: 20));
    await g2.moveBy(const Offset(0, -25));
    await tester.pump(const Duration(milliseconds: 20));
    await g2.moveBy(const Offset(0, -45));
    await tester.pump(const Duration(milliseconds: 20));
    await g2.up();
    await tester.pumpAndSettle();
    expect(
      events.any((e) => e['action'] == 'did_flick'),
      isTrue,
      reason: 'Expected multi-frame upward did_flick on 15-item 360px row, got $events',
    );

    // 3. Quick tap on rightmost item (X14) still dispatches child onTap cleanly
    events.clear();
    await tester.tap(find.text('X14'));
    await tester.pumpAndSettle();
    expect(
      events.any((e) => e['action'] == 'tap_item' && e['idx'] == 14),
      isTrue,
      reason: 'Expected child onTap on quick tap, got $events',
    );
  });
}
