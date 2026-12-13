// ignore_for_file: avoid_relative_lib_imports
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'Mobile stability: zero idle frame loop, no sticky-scroll oscillation, fast 330-line scroll & wrap',
      (tester) async {
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(QudsIdeApp());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      if (find.byKey(const Key('quds_code_textfield')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 250));

    // 1. Idle IDE must NOT keep scheduling infinite animation frames
    // (offstage QudsControlHome animations are gated by lazy mount + TickerMode).
    var scheduledAfterIdle = 0;
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 33));
      if (tester.binding.hasScheduledFrame) {
        scheduledAfterIdle++;
      }
    }
    expect(
      scheduledAfterIdle,
      equals(0),
      reason: 'Idle mobile IDE must not schedule continuous frames.',
    );

    // 2. Load a 330-line Quds file with nested scopes (triggers Sticky Scroll,
    // inlay hints, diff gutter, and fold ranges).
    final editor = tester
        .widget<QudsCodeEditorView>(find.byType(QudsCodeEditorView).first);
    final buf = StringBuffer();
    buf.writeln('use quds:math as math');
    buf.writeln('');
    buf.writeln('class CircuitEngine:');
    buf.writeln('  solve(n: int) -> double:');
    buf.writeln('    var total = 0.0');
    buf.writeln('    for i in 1..n:');
    buf.writeln('      if i > 0:');
    for (var i = 0; i < 160; i++) {
      buf.writeln(
        '        val_$i = math.sin(i * 0.15) + math.cos(i * 0.25) + $i * 1.5  # long comment for mobile wrapping line $i',
      );
      buf.writeln('        total = total + val_$i');
    }
    buf.writeln('    return total');
    final initialLargeText = buf.toString();
    editor.controller.text = initialLargeText;
    await tester.pump(const Duration(milliseconds: 250));

    // 3. Measure 15 real vertical scroll drags with wrap=OFF and verify
    // scroll advances monotonically with zero Sticky Scroll oscillation.
    final vScrollFinder = find.descendant(
      of: find.byType(QudsCodeEditorView).first,
      matching: find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical,
      ),
    );
    final vScroll = tester.widget<SingleChildScrollView>(vScrollFinder.first);
    final sc = vScroll.controller!;

    final swNoWrap = Stopwatch()..start();
    var prevOffset = sc.offset;
    for (var step = 0; step < 15; step++) {
      await tester.dragFrom(const Offset(200, 420), const Offset(0, -120));
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        sc.offset,
        greaterThanOrEqualTo(prevOffset - 1.0),
        reason: 'Vertical scroll must not oscillate backwards on step $step.',
      );
      prevOffset = sc.offset;
    }
    swNoWrap.stop();
    expect(sc.offset, greaterThan(400.0));
    // Verify scroll stays rock-steady after settling (no layout-resize feedback loop).
    final settledBefore = sc.offset;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 33));
    }
    expect((sc.offset - settledBefore).abs(), lessThan(1.0));
    expect(
      swNoWrap.elapsedMilliseconds,
      lessThan(3000),
      reason:
          '15 scroll drags (wrap=OFF, 330 lines) took ${swNoWrap.elapsedMilliseconds}ms',
    );

    // 4. Toggle Word Wrap ON and verify fast smooth scrolling with zero overflow/freeze.
    editor.editorHandle!.toggleWordWrap();
    await tester.pump(const Duration(milliseconds: 60));

    final swWrap = Stopwatch()..start();
    for (var step = 0; step < 15; step++) {
      await tester.dragFrom(const Offset(200, 420), const Offset(0, -120));
      await tester.pump(const Duration(milliseconds: 16));
    }
    swWrap.stop();
    expect(
      swWrap.elapsedMilliseconds,
      lessThan(2000),
      reason:
          '15 scroll drags (wrap=ON, 330 lines) took ${swWrap.elapsedMilliseconds}ms',
    );

    // 5. Cursor-only selection updates must remain instant and leave text untouched.
    editor.controller.selection = const TextSelection.collapsed(offset: 12);
    await tester.pump(const Duration(milliseconds: 30));
    expect(editor.controller.text, equals(initialLargeText));

    // 6. Rapid edits + debounced analysis while wrap=ON must complete cleanly with zero errors.
    final swType = Stopwatch()..start();
    for (var k = 0; k < 5; k++) {
      final cur = editor.controller.text;
      editor.controller.value = TextEditingValue(
        text: '$cur\nx_$k = $k',
        selection: TextSelection.collapsed(offset: cur.length + 7),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 250));
    swType.stop();
    expect(editor.controller.text, contains('x_4 = 4'));
    expect(tester.takeException(), isNull);
  });
}
