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

  testWidgets(
      'Mobile code folding: zero idle frame loop, no false dirty/error, survives tab switches, '
      'nested fold + Quick Fix + bottom foldAll with Word Wrap',
      (tester) async {
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(QudsIdeApp());
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      if (find.byKey(const Key('quds_code_textfield')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 300));

    final editor0 = tester
        .widget<QudsCodeEditorView>(find.byType(QudsCodeEditorView).first);
    const src = '''use quds:math as math

_sample3D(freq: double) -> List:
  var rows: List = []
  var ix = 0
  while ix < 13:
    x = -3.6 + (7.2 * ix) / 12.0
    var row: List = []
    var iy = 0
    while iy < 13:
      y = -3.6 + (7.2 * iy) / 12.0
      r = math.sqrt(x * x + y * y)
      z = math.sin(r * freq) * 1.8
      row.add([x, y, z])
      iy += 1
    rows.add(row)
    ix += 1
  return rows

render(st: Map) -> int:
  var total = 0
  var k = 0
  while k < 10:
    total += k
    k += 1
  return total
''';
    editor0.controller.text = src;
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Fold `while ix < 13:` (line 6): must collapse 11 lines cleanly,
    // leave zero scheduled frames, and introduce zero syntax errors.
    await tester.tap(find.byKey(const Key('fold_toggle_6')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(editor0.controller.foldManager.foldedCount, equals(1));
    expect(editor0.controller.unfoldedText, equals(src));
    expect(
      tester
          .widget<QudsCodeEditorView>(find.byType(QudsCodeEditorView).first)
          .analysis
          .hasErrors,
      isFalse,
    );
    var scheduledAfterFold = 0;
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 33));
      if (tester.binding.hasScheduledFrame) scheduledAfterFold++;
    }
    expect(
      scheduledAfterFold,
      equals(0),
      reason: 'Collapsed editor must not keep scheduling continuous frames.',
    );

    // 2. Switch across mobile bottom tabs (Files -> Console -> Code) and confirm
    // the collapsed block survives 100% intact and unfolds losslessly!
    await tester.tap(find.byKey(const Key('ide_mobile_tab_files')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('ide_mobile_tab_console')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('ide_mobile_tab_code')));
    await tester.pump(const Duration(milliseconds: 50));

    expect(editor0.controller.foldManager.foldedCount, equals(1));
    expect(editor0.controller.unfoldedText, equals(src));
    await tester.tap(find.byKey(const Key('fold_toggle_6')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(editor0.controller.foldManager.foldedCount, equals(0));
    expect(editor0.controller.text, equals(src));

    // 3. Nested fold (`while iy` line 10, then `while ix` line 6, then `_sample3D` line 3)
    // and verify Quick Fix while folded cleanly unfolds and fixes without corrupting code.
    await tester.tap(find.byKey(const Key('fold_toggle_10')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('fold_toggle_6')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('fold_toggle_3')));
    await tester.pump();
    expect(editor0.controller.foldManager.foldedCount, equals(3));
    expect(editor0.controller.unfoldedText, equals(src));

    final badgeBtn = find.byKey(const Key('btn_diagnostics_badge'));
    if (badgeBtn.evaluate().isNotEmpty) {
      await tester.tap(badgeBtn);
      await tester.pumpAndSettle();
      final qfBtn = find.byKey(const Key('btn_quick_fix'));
      if (qfBtn.evaluate().isNotEmpty) {
        await tester.tap(qfBtn);
        await tester.pumpAndSettle();
        expect(editor0.controller.text, isNot(contains('[fold:')));
        expect(editor0.controller.text, contains('while ix < 13:'));
        expect(editor0.controller.text, contains('while iy < 13:'));
      } else {
        Navigator.of(tester
                .element(find.byKey(const Key('diagnostics_quick_fix_sheet'))))
            .pop();
        await tester.pumpAndSettle();
      }
    }

    // 4. Fold All with Word Wrap ON must complete cleanly with zero exceptions.
    editor0.controller.text = src;
    await tester.pump(const Duration(milliseconds: 200));
    editor0.editorHandle!.toggleWordWrap();
    await tester.pump(const Duration(milliseconds: 60));
    editor0.editorHandle!.foldAll();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(editor0.controller.foldManager.foldedCount, greaterThan(0));
    expect(editor0.controller.unfoldedText, equals(src));

    editor0.editorHandle!.unfoldAll();
    await tester.pump();
    expect(editor0.controller.text, equals(src));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Mobile stability: soft-keyboard resize storm, IME composing, '
      'AppLifecycle pause/resume, and compact Diagnostics Notification Badge',
      (tester) async {
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetViewInsets();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(QudsIdeApp());
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      if (find.byKey(const Key('quds_code_textfield')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 300));

    final editor = tester
        .widget<QudsCodeEditorView>(find.byType(QudsCodeEditorView).first);

    // Load a realistic multi-scope file with an intentional fixable E202 error.
    final buf = StringBuffer();
    buf.writeln('count = 10');
    buf.writeln('count = 20');
    buf.writeln('print(count)');
    buf.writeln('');
    buf.writeln('render_frame(dt: double) -> double:');
    buf.writeln('  var acc = 0.0');
    for (var i = 0; i < 60; i++) {
      buf.writeln('  acc += dt * ${i + 1}.0  # حساب عربي للإطار $i');
    }
    buf.writeln('  return acc');
    buf.writeln('print(render_frame(0.016))');
    editor.controller.text = buf.toString();
    await tester.pump(const Duration(milliseconds: 300));

    // A. Compact Diagnostics Notification Badge replaces the bulky full-width
    //    Quick Fix banner on mobile (zero extra vertical bar below quick-keys).
    expect(find.byKey(const Key('btn_diagnostics_badge')), findsOneWidget);
    expect(
      find.byKey(const Key('btn_quick_fix')),
      findsNothing,
      reason:
          'Bulky bottom Quick Fix banner must be replaced by badge on mobile.',
    );
    expect(find.byKey(const Key('ide_mobile_tab_code')), findsOneWidget);

    // B. Focus editor & simulate a 16-frame Android soft-keyboard open animation
    //    (adjustResize viewInsets 0 -> 640 physical px = 320 logical px) + close.
    editor.focusNode.requestFocus();
    await tester.pump(const Duration(milliseconds: 50));
    expect(editor.focusNode.hasFocus, isTrue);

    final swKb = Stopwatch()..start();
    for (var step = 1; step <= 16; step++) {
      tester.view.viewInsets = FakeViewPadding(bottom: step * 40.0);
      await tester.pump(const Duration(milliseconds: 16));
    }
    swKb.stop();
    expect(
      swKb.elapsedMilliseconds,
      lessThan(2500),
      reason:
          '16-frame keyboard open resize storm took ${swKb.elapsedMilliseconds}ms',
    );
    // While keyboard is raised on mobile, bottom nav hides to give +56px more code.
    expect(find.byKey(const Key('ide_mobile_tab_code')), findsNothing);
    expect(find.byKey(const Key('editor_sticky_scroll_bar')), findsNothing);
    expect(tester.takeException(), isNull);

    // Active Android IME composing range must pass through QudsSmartEditFormatter
    // untouched (never mutates/restarts composition into a loop).
    final formatter = QudsSmartEditFormatter(
      editor.controller.engine,
      foldManager: editor.controller.foldManager,
    );
    const composingOld = TextEditingValue(
      text: 'msg = ',
      selection: TextSelection.collapsed(offset: 6),
    );
    const composingNew = TextEditingValue(
      text: 'msg = (',
      selection: TextSelection.collapsed(offset: 7),
      composing: TextRange(start: 6, end: 7),
    );
    final formattedComposing =
        formatter.formatEditUpdate(composingOld, composingNew);
    expect(formattedComposing, equals(composingNew));

    // Animate keyboard back down cleanly and confirm bottom nav returns.
    for (var step = 12; step >= 0; step--) {
      tester.view.viewInsets = FakeViewPadding(bottom: step * 50.0);
      await tester.pump(const Duration(milliseconds: 16));
    }
    tester.view.resetViewInsets();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const Key('ide_mobile_tab_code')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // C. AppLifecycleState pause/hide/resume cycle (leaving app and returning):
    //    must cleanly detach focus on background so Android onResume never hangs
    //    waiting on a stale InputConnection, and resume with zero frame loop.
    editor.focusNode.requestFocus();
    await tester.pump(const Duration(milliseconds: 50));
    expect(editor.focusNode.hasFocus, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 60));

    expect(
      editor.focusNode.hasFocus,
      isFalse,
      reason:
          'Mobile editor must detach IME focus cleanly when app backgrounds.',
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 120));

    var scheduledAfterResume = 0;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 33));
      if (tester.binding.hasScheduledFrame) {
        scheduledAfterResume++;
      }
    }
    expect(
      scheduledAfterResume,
      equals(0),
      reason: 'Resumed mobile IDE must not enter a continuous frame loop.',
    );
    expect(tester.takeException(), isNull);

    // Refocus and edit after resume must remain completely responsive.
    editor.focusNode.requestFocus();
    await tester.pump(const Duration(milliseconds: 40));
    expect(editor.focusNode.hasFocus, isTrue);

    // D. Tap Diagnostics Notification Badge -> opens Diagnostics & Quick Fix sheet
    //    -> tap Quick Fix -> fixes E202 -> badge disappears!
    await tester.tap(find.byKey(const Key('btn_diagnostics_badge')));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const Key('diagnostics_quick_fix_sheet')), findsOneWidget);
    expect(find.textContaining('E202'), findsOneWidget);
    expect(find.byKey(const Key('btn_quick_fix')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_quick_fix')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 250));

    expect(editor.controller.text, contains('var count = 10'));
    expect(find.byKey(const Key('btn_diagnostics_badge')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
