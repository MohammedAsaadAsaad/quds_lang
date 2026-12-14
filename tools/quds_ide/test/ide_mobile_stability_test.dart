// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/web_server.dart';
import 'package:quds_studio/editor_widget.dart';
import 'package:quds_studio/standalone_app_page.dart';

import '../.dart_tool/quds/out/lib/ide_project_manager.dart' as pm;
import '../.dart_tool/quds/out/lib/ide_ui_preview_page.dart';
import '../.dart_tool/quds/out/lib/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory isolatedRoot;
  setUp(() {
    isolatedRoot = Directory.systemTemp.createTempSync('quds_ide_mobile_test_');
    pm.IdeProjectPaths.rootOverride = isolatedRoot.path;
  });
  tearDown(() {
    pm.IdeProjectPaths.rootOverride = '';
    if (isolatedRoot.existsSync()) {
      isolatedRoot.deleteSync(recursive: true);
    }
  });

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
    expect(
      find.byKey(const Key('diagnostics_quick_fix_sheet')),
      findsOneWidget,
      reason: 'Diagnostics panel stays open showing clean state until closed.',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Mobile IDE Quick Fix stays instantaneous with 60 installed pub package '
      'files, keeps panel open with live updates, scrolls above panel, and '
      'cursor moves never cancel pending debounced analysis', (tester) async {
    tester.view.physicalSize = const Size(824, 1680);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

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
    await tester.pump(const Duration(milliseconds: 220));

    final editor = tester.widget<QudsCodeEditorView>(
      find.byType(QudsCodeEditorView).first,
    );
    final ws = editor.controller.engine.session?.projectWorkspace;
    expect(ws, isNotNull);

    // Install 60 simulated third-party pub.dev package `.quds` files with
    // mutual relative imports + transitive barrel exports under `packages/`.
    final exportBuf = StringBuffer();
    for (var i = 0; i < 60; i++) {
      final dep = i > 0 ? 'use "mod_${i - 1}.quds" as d$i\n' : '';
      ws!.writeFile('packages/quds_formula_parser/lib/src/mod_$i.quds', '''
$dep
# TODO: package comment $i
pkgFn$i(n: int) -> int:
  var tmp = n + $i
  return tmp
''');
      if (i < 10) {
        exportBuf.writeln('export "src/mod_$i.quds"');
      }
    }
    ws!.writeFile(
      'packages/quds_formula_parser/lib/quds_formula_parser.quds',
      '''
${exportBuf.toString()}
class FormulaParser:
  parse(expr: String) -> String = expr
''',
    );

    const mainSrc = '''
use quds:math as math
use "packages/quds_formula_parser/lib/quds_formula_parser.quds" as par

_pair(k1: String, v1: dynamic) -> Map:
  m = Map()
  m[k1] = v1
  f = par.FormulaParser()
  f.toString()
  return m

_sample2D(freq: double) -> List:
  var pts1: List = []
  var pts2: List = []
  var i = 0
  while i < 10:
    x = -3.0 + i * 0.5
    pts1.add([x, math.sin(x * freq)])
    pts2.add([x, math.cos(x * freq)])
    i += 1
  return [pts1, pts2]

# spacer lines to verify scrolling above panel
# spacer 1
# spacer 2
# spacer 3
# spacer 4
# spacer 5
# spacer 6
# spacer 7
# spacer 8
# spacer 9
# spacer 10
# spacer 11
# spacer 12
# spacer 13
# spacer 14
# spacer 15
# spacer 16
# spacer 17
# spacer 18
# spacer 19
# spacer 20

_sample3D(freq: double) -> List:
  var rows: List = []
  var ix = 0
  while ix < 4:
    var row: List = []
    row.add([ix, freq])
    rows.add(row)
    ix += 1
  return rows

print(_pair("a", _sample2D(1.2)))
print(_sample3D(1.0))
''';
    editor.controller.value = const TextEditingValue(
      text: mainSrc,
      selection: TextSelection.collapsed(offset: 0),
    );
    await tester.pump(const Duration(milliseconds: 260));

    expect(find.byKey(const Key('btn_diagnostics_badge')), findsOneWidget);

    // 1. Open inline Diagnostics panel -> shows 4 W004 warnings
    await tester.tap(find.byKey(const Key('btn_diagnostics_badge')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('diagnostics_quick_fix_sheet')),
      findsOneWidget,
    );
    expect(find.textContaining('4 تحذير'), findsOneWidget);

    // 2. Scroll the Diagnostics list to the 3rd W004 warning (`var rows`, line 45)
    //    and tap it -> panel stays open, no focus, and scrolls line 45 strictly
    //    ABOVE the Diagnostics panel!
    final panelScrollable = find.descendant(
      of: find.byKey(const Key('diagnostics_quick_fix_sheet')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('diag_item_2')),
      120.0,
      scrollable: panelScrollable.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('diag_item_2')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('diagnostics_quick_fix_sheet')),
      findsOneWidget,
    );
    expect(editor.focusNode.hasFocus, isFalse);
    final panelTop = tester
        .getTopLeft(find.byKey(const Key('diagnostics_quick_fix_sheet')))
        .dy;
    final rowLineRect = tester.getRect(find.byKey(const Key('gutter_line_45')));
    expect(rowLineRect.top, greaterThanOrEqualTo(0.0));
    expect(rowLineRect.bottom, lessThanOrEqualTo(panelTop + 1.0));

    // 3. Scroll back to top of Diagnostics list and apply all 4 Quick Fixes
    //    sequentially without closing panel -> must be instantaneous (zero
    //    freeze), zero stale W004 items, live count 4->3->2->1->0!
    await tester.scrollUntilVisible(
      find.byKey(const Key('btn_quick_fix')),
      -120.0,
      scrollable: panelScrollable.first,
    );
    await tester.pumpAndSettle();
    final sw = Stopwatch()..start();
    for (var remaining = 3; remaining >= 0; remaining--) {
      await tester.tap(find.byKey(const Key('btn_quick_fix')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('diagnostics_quick_fix_sheet')),
        findsOneWidget,
        reason: 'Diagnostics panel must remain open after Quick Fix.',
      );
      if (remaining > 0) {
        expect(find.textContaining('$remaining تحذير'), findsOneWidget);
      } else {
        expect(find.byKey(const Key('btn_diagnostics_badge')), findsNothing);
        expect(find.text('سليم ✓'), findsOneWidget);
      }
    }
    sw.stop();
    expect(
      sw.elapsedMilliseconds,
      lessThan(2500),
      reason:
          '4 sequential Quick Fixes with 60 packages/ files took ${sw.elapsedMilliseconds}ms',
    );
    expect(editor.controller.text, isNot(contains('var pts1')));
    expect(editor.controller.text, isNot(contains('var pts2')));
    expect(editor.controller.text, isNot(contains('var rows')));
    expect(editor.controller.text, isNot(contains('var row:')));

    // Close panel cleanly
    await tester.tap(find.byKey(const Key('btn_close_diagnostics_panel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('diagnostics_quick_fix_sheet')), findsNothing);

    // 4. Cursor-move debounce regression: edit text to introduce E202, then
    //    move cursor 40ms later -> pending 140ms analysis MUST STILL fire!
    final nextBroken = '${editor.controller.text}\nbad_x = 1\nbad_x = 2\n';
    editor.controller.value = TextEditingValue(
      text: nextBroken,
      selection: TextSelection.collapsed(offset: nextBroken.length),
    );
    await tester.pump(const Duration(milliseconds: 40));
    // Simulate Android IME / focus cursor adjustment mid-debounce
    editor.controller.selection = const TextSelection.collapsed(offset: 10);
    await tester.pump(const Duration(milliseconds: 220));

    expect(
      find.byKey(const Key('btn_diagnostics_badge')),
      findsOneWidget,
      reason:
          'Moving the cursor mid-debounce must NEVER cancel pending analysis.',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Project preview routing classifies sc.render()/s.render() as viz/3d '
      '(never Undefined variable render) and embeds QudsStandaloneAppPage',
      (tester) async {
    final createdDirs = <Directory>[];
    addTearDown(() {
      for (final d in createdDirs) {
        if (d.existsSync()) d.deleteSync(recursive: true);
      }
    });

    Future<Directory> makeProj(String id, String kind) async {
      final dir = await tester.runAsync(
        () => pm.createDiskProject(id, 'Test $kind', kind),
      );
      expect(dir, isNotNull);
      createdDirs.add(dir!);
      return dir;
    }

    // 1. Projects with sc.render() / s.render() MUST NOT be classified as SDUI
    for (final kind in ['arcade_2d', 'world_3d', 'wave_default']) {
      final dir = await makeProj('v375_viz_$kind', kind);
      final ws = pm.loadDiskWorkspace(dir.path);
      expect(
        pm.isDeclarativeUiProject(ws),
        isFalse,
        reason: '$kind calls sc.render()/s.render() and must not be SDUI!',
      );
    }

    // 2. Real declarative quds:ui projects with top-level render(st) ARE SDUI
    for (final kind in ['sdui_app', 'canvas_3d_app', 'uv_3d_shader']) {
      final dir = await makeProj('v375_ui_$kind', kind);
      final ws = pm.loadDiskWorkspace(dir.path);
      expect(
        pm.isDeclarativeUiProject(ws),
        isTrue,
        reason: '$kind defines top-level render(st) and MUST be SDUI!',
      );
    }

    // 3. Flutter AOT project resolves lib/main.quds and is NOT SDUI
    final aotDir = await makeProj('v375_aot', 'flutter_aot_app');
    final aotWs = pm.loadDiskWorkspace(aotDir.path);
    expect(aotWs.entryPoint, equals('lib/main.quds'));
    expect(pm.isDeclarativeUiProject(aotWs), isFalse);

    // 4. IdeLivePreviewPanel on default Wave Lab (sc.render()) must embed
    //    QudsStandaloneAppPage cleanly — ZERO "Undefined variable 'render'"!
    final waveDir = await makeProj('v375_wave_panel', 'wave_default');
    final waveWs = pm.loadDiskWorkspace(waveDir.path);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdeLivePreviewPanel(
            title: 'مشروع قدس جديد',
            workspace: waveWs,
            projectDirPath: waveDir.path,
            isArabic: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(QudsStandaloneAppPage), findsOneWidget);
    expect(find.textContaining('Undefined variable'), findsNothing);
    expect(tester.takeException(), isNull);

    // 5. IdeLivePreviewPanel on Flutter AOT & Core CLI shows clean guidance,
    //    never raw __qapp_isolated__#render error!
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdeLivePreviewPanel(
            title: 'AOT',
            workspace: aotWs,
            projectDirPath: aotDir.path,
            isArabic: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Native AOT'), findsOneWidget);
    expect(find.textContaining('Undefined variable'), findsNothing);

    final cliDir = await makeProj('v375_cli', 'core_cli');
    final cliWs = pm.loadDiskWorkspace(cliDir.path);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdeLivePreviewPanel(
            title: 'CLI',
            workspace: cliWs,
            projectDirPath: cliDir.path,
            isArabic: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Core / CLI'), findsOneWidget);
    expect(find.textContaining('Undefined variable'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test(
      'Embedded Quds Web server stays fast across multi-round Keep-Alive requests and declares Android Foreground Service',
      () async {
    // 1. Verify Android manifest & foreground service are properly configured so
    //    Samsung One UI / Android Cached Apps Freezer never stalls Chrome tabs.
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.permission.FOREGROUND_SERVICE'));
    expect(
        manifest, contains('android.permission.FOREGROUND_SERVICE_DATA_SYNC'));
    expect(manifest, contains('android.permission.WAKE_LOCK'));
    expect(manifest, contains('android:name=".QudsWebForegroundService"'));
    expect(
      File(
        'android/app/src/main/kotlin/dev/quds/quds_ide/QudsWebForegroundService.kt',
      ).existsSync(),
      isTrue,
    );

    // 2. Verify QudsHttpServer serves consecutive Keep-Alive bursts (including
    //    204 /favicon.ico, 200 /health, 304 If-None-Match) without any stall.
    final dir = Directory.systemTemp.createTempSync('quds_ide_web_ka_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    scaffoldQudsWebProject(dir.path, mode: QudsWebMode.full);
    final srv = QudsHttpServer(
      rootDir: dir.path,
      host: '127.0.0.1',
      port: 0,
      logRequests: false,
      runStartupOnBoot: true,
    );
    await srv.start();
    addTearDown(() => srv.close(force: true));

    await HttpOverrides.runWithHttpOverrides(() async {
      final client = HttpClient()..maxConnectionsPerHost = 6;
      addTearDown(() => client.close(force: true));
      final base = 'http://127.0.0.1:${srv.port}';
      String? etag;

      for (var round = 0; round < 4; round++) {
        final results = await Future.wait([
          for (final path in [
            '/',
            '/css/app.css',
            '/_quds/live.js',
            '/favicon.ico',
            '/health',
          ])
            () async {
              final req = await client.getUrl(Uri.parse('$base$path'));
              if (path == '/' && etag != null) {
                req.headers.set('if-none-match', etag!);
              }
              final resp =
                  await req.close().timeout(const Duration(seconds: 5));
              await resp.drain<void>();
              if (path == '/' && resp.headers.value('etag') != null) {
                etag = resp.headers.value('etag');
              }
              return resp.statusCode;
            }(),
        ]);
        expect(results[0], round == 0 ? 200 : 304);
        expect(results[1], 200);
        expect(results[2], 200);
        expect(results[3], 204);
        expect(results[4], 200);
      }
    }, _RealHttpOverrides());
  });
}

class _RealHttpOverrides extends HttpOverrides {}
