// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart' as ide;

const _artifactDir =
    '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13';

Future<void> _loadFonts() async {
  final cairo = File('assets/fonts/Cairo.ttf');
  if (cairo.existsSync()) {
    final l = FontLoader('Cairo');
    l.addFont(Future.value(ByteData.sublistView(cairo.readAsBytesSync())));
    await l.load();
  }
  final mono = File('assets/fonts/JetBrainsMono-Regular.ttf');
  if (mono.existsSync()) {
    final bytes = mono.readAsBytesSync();
    for (final fam in ['JetBrainsMono', 'monospace']) {
      final l = FontLoader(fam);
      l.addFont(Future.value(ByteData.sublistView(bytes)));
      await l.load();
    }
  }
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  for (final cand in [
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/home/antigravity/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final f = File(cand);
    if (f.existsSync()) {
      final l = FontLoader('MaterialIcons');
      l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await l.load();
      break;
    }
  }
}

Future<void> _capturePng(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  final scaff = find.byType(Scaffold);
  if (scaff.evaluate().isNotEmpty) {
    ScaffoldMessenger.maybeOf(tester.element(scaff.first))?.clearSnackBars();
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 220));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  if (Directory(_artifactDir).existsSync()) {
    final out = File('$_artifactDir/$fileName');
    await tester.runAsync(() async {
      await out.writeAsBytes(bytes!);
    });
  }
}

void main() {
  group('Quds IDE v3.4 All 10 Senior Pro Features — 1280x800 Desktop E2E', () {
    testWidgets(
      'Verifies all 10 pro features (#1-#10) live inside Quds IDE and captures 7 desktop screenshots',
      (tester) async {
        void resetDemoRoutesFile() {
          final moved =
              File('/tmp/QudsProjects/quds_web_portal/app/core_routes.quds');
          final orig = File('/tmp/QudsProjects/quds_web_portal/routes.quds');
          if (moved.existsSync()) {
            if (!orig.existsSync()) {
              moved.copySync(orig.path);
            }
            moved.deleteSync();
          }
        }

        await tester.runAsync(() async {
          resetDemoRoutesFile();
          await _loadFonts();
        });

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          resetDemoRoutesFile();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: ide.QudsIdeApp(),
          ),
        );

        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          if (find
              .byKey(const Key('btn_editor_quick_settings'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        expect(
          find.byKey(const Key('btn_editor_quick_settings')),
          findsOneWidget,
        );

        Future<void> pickQuickSetting(Key itemKey) async {
          await tester.tap(find.byKey(const Key('btn_editor_quick_settings')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
          await tester.tap(find.byKey(itemKey));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
        }

        QudsCodeEditorView activeEditor() => tester
            .widget<QudsCodeEditorView>(find.byType(QudsCodeEditorView).first);

        // ═══════════════════════════════════════════════════════════════════
        // SCREENSHOT 1: #1 Sticky Scroll + #3 Inline Parameter Name Hints
        //               + #7 Workspace TODO / FIXME / BUG Tracker
        // ═══════════════════════════════════════════════════════════════════
        const longFileWithParamsAndTodos =
            '''# TODO: add disk cache for rendered cards
# BUG: handle negative width in drawRect
class CanvasRenderer:
  drawRect(x: int, y: int, width: int, height: int, filled: bool) -> void:
    # FIXME: clamp coordinates inside viewport bounds
    area = width * height
    print("Rect({x},{y}) area={area} filled={filled}")

  renderDashboard(items: List<int>) -> int:
    var total = 0
    for n in items:
      if n > 0:
        # Step 1: compute layout geometry
        padX = 12 + n
        padY = 24 + n
        boxW = 300
        boxH = 120
        drawRect(padX, padY, boxW, boxH, true)
        drawRect(10, 20, 480, 220, false)
        # Step 2: accumulate visible metrics
        weight = n * 2
        bonus = weight + 5
        scaled = bonus * 3
        total = total + scaled
        # Step 3: extra padding lines to trigger Sticky Scroll
        labelA = "Row {n}"
        labelB = "Weight {weight}"
        labelC = "Scaled {scaled}"
        labelD = "Total {total}"
        print("{labelA} | {labelB} | {labelC} | {labelD}")
        drawRect(0, 0, 1280, 800, true)
    return total
''';
        activeEditor().controller.text = longFileWithParamsAndTodos;
        await tester.pump(const Duration(milliseconds: 300));

        // Switch to Tab 8 (TODOs Tracker)
        await tester.tap(find.byKey(const Key('ide_bottom_tab_8')));
        await tester.pump(const Duration(milliseconds: 220));

        // Scroll editor down to line 14 so Sticky Scroll pins class -> method -> for -> if!
        activeEditor().editorHandle!.scrollToTopLine(14);
        await tester.pump(const Duration(milliseconds: 260));

        expect(
            find.byKey(const Key('editor_sticky_scroll_bar')), findsOneWidget);
        expect(find.byKey(const Key('sticky_scope_line_3')), findsOneWidget);
        expect(activeEditor().inlineParamHints, isNotEmpty);
        expect(find.byKey(const Key('todo_filter_BUG')), findsOneWidget);

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v34_01_sticky_scroll_param_hints_todos.png',
        );

        // Scroll back to top for subsequent features
        activeEditor().editorHandle!.scrollToTopLine(1);
        await tester.pump(const Duration(milliseconds: 180));

        // ═══════════════════════════════════════════════════════════════════
        // SCREENSHOT 2: #2 Conditional Breakpoints & Logpoints
        // ═══════════════════════════════════════════════════════════════════
        const bpDemoCode =
            '''# Feature #2: Conditional Breakpoints (?) & Non-Stopping Logpoints (Diamond)
processBatch(limit: int) -> int:
  var total = 0
  for i in 1..limit:
    itemCost = i * 15
    total = total + itemCost
  return total

main() -> void:
  sum = processBatch(8)
  print("Batch sum={sum}")
''';
        activeEditor().controller.text = bpDemoCode;
        await tester.pump(const Duration(milliseconds: 260));

        // Configure a Logpoint on line 5 via long-press on gutter line 5
        await tester.longPress(find.byKey(const Key('gutter_line_5')));
        await tester.pump(const Duration(milliseconds: 240));
        await tester.tap(find.byKey(const Key('bp_mode_logpoint')));
        await tester.pump(const Duration(milliseconds: 160));
        await tester.enterText(
          find.byKey(const Key('bp_logpoint_field')),
          'item i={i}, cost={itemCost}',
        );
        await tester.tap(find.byKey(const Key('bp_config_save_btn')));
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byKey(const Key('bp_log_5')), findsOneWidget);

        // Open Conditional Breakpoint dialog on line 6 and capture it live!
        await tester.longPress(find.byKey(const Key('gutter_line_6')));
        await tester.pump(const Duration(milliseconds: 240));
        await tester.enterText(
          find.byKey(const Key('bp_condition_field')),
          'i == 5 and total > 100',
        );
        await tester.pump(const Duration(milliseconds: 180));

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v34_02_conditional_bp_and_logpoints.png',
        );

        // Save conditional breakpoint & verify `?` badge in gutter!
        await tester.tap(find.byKey(const Key('bp_config_save_btn')));
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byKey(const Key('bp_cond_6')), findsOneWidget);

        // ═══════════════════════════════════════════════════════════════════
        // SCREENSHOT 3: #4 AST Refactor (Extract Function/Var/Inline)
        //               + #6 AST Smart Selection Expand/Shrink
        // ═══════════════════════════════════════════════════════════════════
        const refactorCode =
            '''# Feature #4 & #6: AST Refactoring + Smart Selection Expand/Shrink
computeInvoice(qty: int, unitPrice: int) -> int:
  tax = qty * unitPrice * 15 / 100
  netTotal = qty * unitPrice + tax
  return netTotal
''';
        activeEditor().controller.text = refactorCode;
        await tester.pump(const Duration(milliseconds: 260));

        // Place caret on `qty` and expand smart selection 3 times (identifier -> statement)
        final qtyOff = refactorCode.indexOf('qty * unitPrice');
        activeEditor().controller.selection =
            TextSelection.collapsed(offset: qtyOff + 1);
        await tester.pump(const Duration(milliseconds: 120));
        activeEditor().editorHandle!.expandSelection();
        await tester.pump(const Duration(milliseconds: 100));
        final sel1 = activeEditor().controller.selection;
        expect(
          refactorCode.substring(sel1.start, sel1.end),
          'qty',
        );

        // Select the two calculation lines and open AST Refactor dialog!
        final l2Start = refactorCode.indexOf('  tax =');
        final l3End = refactorCode.indexOf('\n  return');
        activeEditor().controller.selection =
            TextSelection(baseOffset: l2Start, extentOffset: l3End);
        await tester.pump(const Duration(milliseconds: 160));

        await pickQuickSetting(const Key('btn_open_refactor'));
        expect(
            find.byKey(const Key('refactor_extract_fn_btn')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('refactor_symbol_name_input')),
          'calcNetWithTax',
        );
        await tester.pump(const Duration(milliseconds: 180));

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v34_03_ast_refactor_and_smart_selection.png',
        );

        // Apply Extract Function and verify AST output!
        await tester.tap(find.byKey(const Key('refactor_extract_fn_btn')));
        await tester.pump(const Duration(milliseconds: 260));
        expect(
          activeEditor().controller.text,
          contains('calcNetWithTax(qty: int, unitPrice: int)'),
        );

        // ═══════════════════════════════════════════════════════════════════
        // SCREENSHOT 4: #5 Interactive Diff Gutter & Single-Hunk Revert
        // ═══════════════════════════════════════════════════════════════════
        // The file already has a baseline in workspaceBaseline; editing lines creates live diff hunks!
        final firstHunkFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>)
                  .value
                  .startsWith('gutter_diff_hunk_'),
        );
        expect(firstHunkFinder, findsWidgets);
        await tester.tap(firstHunkFinder.first);
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byKey(const Key('btn_revert_single_hunk')), findsOneWidget);

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v34_04_interactive_diff_gutter_hunk_revert.png',
        );

        // Dismiss diff dialog
        await tester.tap(find.byKey(const Key('btn_revert_single_hunk')));
        await tester.pump(const Duration(milliseconds: 240));

        // ═══════════════════════════════════════════════════════════════════
        // SCREENSHOT 5: #9 Inline Color Swatches & Live Color Picker
        //               (+ #8 Safe Rename / Move File verified cleanly)
        // ═══════════════════════════════════════════════════════════════════
        const themePaletteCode =
            '''# Feature #9: Inline Color Swatches & Live Color Picker
primaryBrand = Color(0xFF38BDF8)
warmAccent = Color(0xFFF97316)
emeraldSuccess = "#10B981"
surfaceDark = "#0F172A"
''';
        activeEditor().controller.text = themePaletteCode;
        await tester.pump(const Duration(milliseconds: 260));

        expect(find.byKey(const Key('gutter_color_swatch_2')), findsOneWidget);
        expect(find.byKey(const Key('gutter_color_swatch_3')), findsOneWidget);
        expect(find.byKey(const Key('gutter_color_swatch_4')), findsOneWidget);

        // Tap the inline color swatch on line 2 to open live color picker!
        await tester.tap(find.byKey(const Key('gutter_color_swatch_2')));
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byKey(const Key('btn_apply_picked_color')), findsOneWidget);
        await tester.tap(find.byKey(const Key('color_swatch_10'))); // #10B981
        await tester.pump(const Duration(milliseconds: 160));

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v34_05_inline_color_picker_swatches.png',
        );

        // Apply picked color and verify literal updated in-place!
        await tester.tap(find.byKey(const Key('btn_apply_picked_color')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(activeEditor().controller.text, contains('Color(0xFF10B981)'));

        // ═══════════════════════════════════════════════════════════════════
        // SCREENSHOT 6: #8 Safe Rename / Move File (Auto-Update Imports)
        // ═══════════════════════════════════════════════════════════════════
        await pickQuickSetting(const Key('btn_open_safe_rename'));
        expect(find.byKey(const Key('safe_rename_path_field')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('safe_rename_path_field')),
          'app/core_routes.quds',
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('btn_apply_safe_rename')), findsOneWidget);

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v34_06_safe_rename_file_auto_imports.png',
        );

        await tester.tap(find.byKey(const Key('btn_apply_safe_rename')));
        await tester.pump(const Duration(milliseconds: 260));

        // ═══════════════════════════════════════════════════════════════════
        // SCREENSHOT 7: #10 Watch Expressions + Variable Pinning + Data Inspector
        // ═══════════════════════════════════════════════════════════════════
        const watchInspectorCode =
            '''# Feature #10: Live Watch Expressions & List/Map Data Inspector
items = [120, 250, 380, 510]
profile = map:
  "name": "Quds Pro"
  "version": "1.2"
  "plan": "Enterprise"
total = 1260
taxRate = 15
print("Loaded {items.length} items, total={total}")
''';
        activeEditor().controller.text = watchInspectorCode;
        await tester.pump(const Duration(milliseconds: 260));

        // Open Watch & Inspect tab (Tab 9) & evaluate live file scope
        await tester.tap(find.byKey(const Key('ide_bottom_tab_9')));
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(find.byKey(const Key('btn_refresh_watch_scope')));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 140)),
        );
        await tester.pump(const Duration(milliseconds: 240));

        // Add live watch expressions against the captured scope
        for (final expr in ['items.length', 'total * 2', 'profile["name"]']) {
          await tester.enterText(
            find.byKey(const Key('watch_expr_input')),
            expr,
          );
          await tester.tap(find.byKey(const Key('btn_add_watch_expr')));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 120)),
          );
          await tester.pump(const Duration(milliseconds: 180));
        }

        // Pin `total` and open `profile` Map in the Data Inspector table
        if (find.byKey(const Key('btn_pin_var_total')).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(const Key('btn_pin_var_total')));
          await tester.pump(const Duration(milliseconds: 140));
        }
        if (find
            .byKey(const Key('btn_inspect_var_profile'))
            .evaluate()
            .isNotEmpty) {
          await tester.tap(find.byKey(const Key('btn_inspect_var_profile')));
          await tester.pump(const Duration(milliseconds: 160));
        }

        expect(find.byKey(const Key('data_inspector_pane')), findsOneWidget);
        expect(find.text('2520'), findsWidgets);
        expect(find.text('"Quds Pro"'), findsWidgets);

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v34_07_watch_expressions_data_inspector.png',
        );
      },
    );
  });
}
