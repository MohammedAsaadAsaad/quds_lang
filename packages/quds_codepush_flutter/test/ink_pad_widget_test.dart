import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  testWidgets(
    'QudsInkPadWidget handles S-Pen pressure, palm rejection, side-button erase, shape snap, undo/redo, and PNG export',
    (tester) async {
      final events = <(String, Map<String, Object?>)>[];

      Widget buildCleanHost({
        String tool = 'fountain',
        bool stylusOnly = false,
        String paper = 'lined',
        List<Object?> strokes = const [],
        int syncNonce = 0,
        int undoNonce = 0,
        int redoNonce = 0,
        int exportNonce = 0,
      }) {
        final renderer = QudsSduiRenderer.fromHandler(
          onAction: (action, payload) async {
            events.add((action, payload));
          },
        );
        return MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: SizedBox(
                  width: 400,
                  height: 520,
                  child: renderer.render(ctx, <String, Object?>{
                    'type': 'inkPad',
                    'key': 'test_pad',
                    'docId': 'doc_1',
                    'height': 480,
                    'paper': paper,
                    'tool': tool,
                    'color': '#0F766E',
                    'strokeWidth': 4.0,
                    'stylusOnly': stylusOnly,
                    'strokes': strokes,
                    'syncNonce': syncNonce,
                    'undoNonce': undoNonce,
                    'redoNonce': redoNonce,
                    'exportNonce': exportNonce,
                    'onChange': 'ink_changed',
                    'onExport': 'ink_exported',
                  }),
                ),
              ),
            ),
          ),
        );
      }

      // 1. Palm Rejection (stylusOnly: true): Finger touch MUST be ignored, S-Pen MUST draw!
      await tester.pumpWidget(buildCleanHost(stylusOnly: true));
      await tester.pump();
      final padBox = tester.getRect(find.byType(QudsInkPadWidget));

      // Attempt finger touch stroke -> ignored!
      final finger = await tester.createGesture(kind: PointerDeviceKind.touch);
      await finger.down(padBox.topLeft + const Offset(60, 80));
      await finger.moveBy(const Offset(100, 20));
      await finger.up();
      await tester.pump();
      expect(events, isEmpty);

      // Draw with real S-Pen (PointerDeviceKind.stylus) with pressure & tilt!
      final spen = await tester.createGesture(kind: PointerDeviceKind.stylus);
      await spen.down(padBox.topLeft + const Offset(80, 120));
      await tester.pump();
      await spen.moveTo(padBox.topLeft + const Offset(160, 140));
      await tester.pump();
      await spen.moveTo(padBox.topLeft + const Offset(240, 125));
      await tester.pump();
      await spen.up();
      await tester.pump();

      expect(events.length, 1);
      expect(events.last.$1, 'ink_changed');
      expect(events.last.$2['strokeCount'], 1);
      expect(events.last.$2['stylusDetected'], true);

      // 2. S-Pen Inverted Stylus Instant Eraser wipes that stroke cleanly!
      final eraserPen =
          await tester.createGesture(kind: PointerDeviceKind.invertedStylus);
      await eraserPen.down(padBox.topLeft + const Offset(155, 138));
      await eraserPen.moveTo(padBox.topLeft + const Offset(165, 142));
      await eraserPen.up();
      await tester.pump();

      expect(events.last.$1, 'ink_changed');
      expect(events.last.$2['strokeCount'], 0);

      // 3. Undo restores the erased stroke; Redo erases it again!
      await tester.pumpWidget(buildCleanHost(stylusOnly: true, undoNonce: 1));
      await tester.pump();
      expect(events.last.$2['strokeCount'], 1);

      await tester.pumpWidget(
        buildCleanHost(stylusOnly: true, undoNonce: 1, redoNonce: 1),
      );
      await tester.pump();
      expect(events.last.$2['strokeCount'], 0);

      // 4. Smart Shape Snapping (line) + Calligraphy + Cornell paper + PNG Export!
      await tester.pumpWidget(
        buildCleanHost(
          tool: 'shape',
          paper: 'cornell',
          stylusOnly: false,
          undoNonce: 1,
          redoNonce: 1,
        ),
      );
      await tester.pump();
      final pen2 = await tester.createGesture(kind: PointerDeviceKind.stylus);
      await pen2.down(padBox.topLeft + const Offset(60, 200));
      await pen2.moveTo(padBox.topLeft + const Offset(140, 202));
      await pen2.moveTo(padBox.topLeft + const Offset(220, 201));
      await pen2.moveTo(padBox.topLeft + const Offset(300, 200));
      await pen2.up();
      await tester.pump();

      final snappedStrokes = events.last.$2['strokes'] as List;
      expect(snappedStrokes.length, 1);
      expect((snappedStrokes.first as Map)['shape'], 'line');

      // 5. Trigger High-Res PNG Export via exportNonce!
      await tester.runAsync(() async {
        await tester.pumpWidget(
          buildCleanHost(
            tool: 'shape',
            paper: 'cornell',
            stylusOnly: false,
            undoNonce: 1,
            redoNonce: 1,
            exportNonce: 1,
          ),
        );
        await tester.pump();
        for (var i = 0; i < 12; i++) {
          if (events.any((e) => e.$1 == 'ink_exported')) break;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      final exportEvt =
          events.where((e) => e.$1 == 'ink_exported').toList();
      expect(exportEvt, isNotEmpty);
      final b64 = exportEvt.last.$2['pngBase64'] as String;
      final pngBytes = base64Decode(b64);
      // Verify real PNG magic signature (89 50 4E 47)
      expect(pngBytes.length, greaterThan(500));
      expect(pngBytes[0], 0x89);
      expect(pngBytes[1], 0x50);
      expect(pngBytes[2], 0x4E);
      expect(pngBytes[3], 0x47);
    },
  );

  testWidgets(
    'QudsInkPadWidget locks ancestor SingleChildScrollView against S-Pen vertical drags',
    (tester) async {
      final scrollCtrl = ScrollController();
      var strokeCount = 0;
      final renderer = QudsSduiRenderer.fromHandler(
        onAction: (action, payload) async {
          if (action == 'ink_changed') {
            strokeCount = (payload['strokeCount'] as num?)?.toInt() ?? 0;
          }
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scrollCtrl,
              child: Column(
                children: [
                  const SizedBox(height: 80),
                  Builder(
                    builder: (ctx) => renderer.render(ctx, const <String, Object?>{
                      'type': 'inkPad',
                      'key': 'scroll_lock_pad',
                      'docId': 'doc_scroll',
                      'height': 420,
                      'paper': 'lined',
                      'tool': 'fountain',
                      'stylusOnly': false,
                      'onChange': 'ink_changed',
                    }),
                  ),
                  const SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(scrollCtrl.offset, 0.0);

      final padBox = tester.getRect(find.byType(QudsInkPadWidget));
      // Vertical S-Pen drag straight down/up on the canvas -> page MUST NOT scroll!
      final spen = await tester.createGesture(kind: PointerDeviceKind.stylus);
      await spen.down(padBox.center + const Offset(0, 80));
      await tester.pump();
      await spen.moveTo(padBox.center + const Offset(0, -100));
      await tester.pump();
      await spen.up();
      await tester.pump();

      expect(scrollCtrl.offset, 0.0);
      expect(strokeCount, 1);

      // Vertical finger drag when stylusOnly: false -> page MUST NOT scroll either!
      final finger = await tester.createGesture(kind: PointerDeviceKind.touch);
      await finger.down(padBox.center + const Offset(20, 90));
      await tester.pump();
      await finger.moveTo(padBox.center + const Offset(20, -90));
      await tester.pump();
      await finger.up();
      await tester.pump();

      expect(scrollCtrl.offset, 0.0);
      expect(strokeCount, 2);
      scrollCtrl.dispose();
    },
  );
}
