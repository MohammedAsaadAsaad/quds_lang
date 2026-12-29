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
}
