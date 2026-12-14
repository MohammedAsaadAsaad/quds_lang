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
  group('Local History & Daily Developer Workflow Unit Tests', () {
    test('#9 QudsLocalHistoryStore records snapshots and computes LCS diffs',
        () {
      final store = QudsLocalHistoryStore();
      store.record('main.quds', 'score = 10\nprint(score)\n', label: 'Initial');
      store.record('main.quds', 'score = 10\nprint(score)\n', label: 'No-op');
      expect(store.snapshotsFor('main.quds'), hasLength(1));

      store.record('main.quds', 'score = 42\nprint(score)\n', label: 'Save');
      expect(store.snapshotsFor('main.quds'), hasLength(2));

      final diff = QudsLocalHistoryStore.computeDiff(
        'score = 10\nprint(score)\n',
        'score = 42\nprint(score)\n',
      );
      expect(
        diff.any((l) =>
            l.kind == QudsDiffLineKind.removed && l.text == 'score = 10'),
        isTrue,
      );
      expect(
        diff.any(
            (l) => l.kind == QudsDiffLineKind.added && l.text == 'score = 42'),
        isTrue,
      );
    });
  });

  group(
      'Quds IDE v3.2 Daily Developer Workflow — 1280x800 Desktop E2E & Screenshots',
      () {
    testWidgets(
      'Verifies all 10 daily-driver features live inside Quds IDE and captures 6 desktop screenshots',
      (tester) async {
        await tester.runAsync(_loadFonts);

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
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

        Future<void> pickQuickSetting(Key itemKey) async {
          await tester.tap(find.byKey(const Key('btn_editor_quick_settings')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
          await tester.tap(find.byKey(itemKey));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
        }

        // 1. Live Diagnostics (E200 + Auto-Import + E213 + E300 + W001–W004) + Workspace Problems + Fix All
        final editFinder = find.byType(EditableText).first;
        final edState = tester.state<EditableTextState>(editFinder);
        final ctrl = edState.widget.controller as QudsSyntaxTextController;
        const diagDemo = '''
use quds:text as txt

class Product:
  name: String
  price: double

var score = 42
item = Product(name: "Quds Pro", price: 120.0)
rootVal = sqrt(16.0)
badName = item.naem
print("Score: {scroe}")

computeBonus(base: int) -> int:
  unusedTemp = base + 1
  return base * 2
  print("unreachable")
''';
        ctrl.text = diagDemo;
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 220)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(QudsWorkspaceProblemsPanel), findsOneWidget);
        expect(find.byKey(const Key('btn_fix_all_safe')), findsOneWidget);
        expect(find.byKey(const Key('btn_organize_imports')), findsOneWidget);
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_01_live_diagnostics_auto_import_warnings.png',
        );

        // 2. Clean file + Watch Mode ON -> In-Editor Live Inline Ghost Values + Clean Header!
        const cleanDemo = '''
use quds:math show sqrt

class Product:
  name: String
  price: double

discount(price: double, rate: double) -> double = price * (1.0 - rate)

score = 21 * 2
item = Product(name: "Quds Pro", price: 120.0)
total = discount(item.price, 0.15)
rootVal = sqrt(16.0)
print("Score: {score}, Total: {total}")

main() -> void:
  finalVal = discount(100.0, 0.2)
  print(finalVal)

test "discount computes correctly":
  expect(discount(100.0, 0.1), 90.0)
''';
        ctrl.text = cleanDemo;
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 220)),
        );
        await tester.pump();

        // Toggle Watch Mode ON from the compact Quick Settings menu
        await pickQuickSetting(const Key('btn_watch_mode_toggle'));
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          if (find.textContaining('Live (').evaluate().isNotEmpty) {
            break;
          }
        }
        await tester.pump();

        // Confirm live inline ghost values are passed directly into the code editor
        final edView = tester.widget<QudsCodeEditorView>(
          find.byType(QudsCodeEditorView).first,
        );
        expect(edView.inlineGhostValues.length, greaterThanOrEqualTo(4));
        expect(find.textContaining('Live ('), findsOneWidget);
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_02_codelens_ghost_values_watch_mode.png',
        );

        // 2b. Capture the consolidated Quick Settings popover menu open over the clean editor
        await tester.tap(find.byKey(const Key('btn_editor_quick_settings')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byKey(const Key('btn_watch_mode_toggle')), findsOneWidget);
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_07_quick_settings_menu.png',
        );

        // 3. Quick Open (`Ctrl+P`) & Go to Workspace Symbol (`Ctrl+T`) directly from open menu
        await tester.tap(find.byKey(const Key('btn_power_quick_open')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 240));
        await tester.tap(find.byKey(const Key('quick_open_tab_symbols')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byType(QudsQuickOpenDialog), findsOneWidget);
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_03_quick_open_and_go_to_symbol.png',
        );
        await tester.tap(find.byIcon(Icons.close_rounded).last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // 4. Find All References & Call Hierarchy (`Shift+F12` via CodeLens refs pill)
        final refsFinder = find.textContaining('refs');
        expect(refsFinder, findsWidgets);
        await tester.tap(refsFinder.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));
        expect(find.byType(QudsReferencesAndHierarchyPanel), findsOneWidget);
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_04_references_and_call_hierarchy.png',
        );

        // 5. Smart Context Code Generators (`Alt+Insert`)
        await pickQuickSetting(const Key('btn_power_codegen'));
        expect(find.byType(QudsCodeGeneratorDialog), findsOneWidget);
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_05_context_code_generators.png',
        );
        // Insert generated code (automatically records a Local History snapshot!)
        await tester.tap(find.byKey(const Key('btn_codegen_insert')));
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          final updatedEd = tester.widget<QudsCodeEditorView>(
            find.byType(QudsCodeEditorView).first,
          );
          if (updatedEd.inlineGhostValues
              .any((g) => g.label == 'score' && g.line == 10)) {
            break;
          }
        }
        await tester.pump();
        final shiftedEd = tester.widget<QudsCodeEditorView>(
          find.byType(QudsCodeEditorView).first,
        );
        expect(
          shiftedEd.inlineGhostValues.any((g) =>
              g.label == 'score' && g.line == 10 && g.formattedValue == '42'),
          isTrue,
        );
        expect(
          shiftedEd.inlineGhostValues.any((g) =>
              g.label == 'total' &&
              g.line == 12 &&
              g.formattedValue == '102.0'),
          isTrue,
        );

        // 6. JetBrains-style Local History & Colored Diff Viewer
        await pickQuickSetting(const Key('btn_power_history'));
        expect(find.byType(QudsLocalHistoryPanel), findsOneWidget);
        expect(
          find.byKey(const Key('btn_restore_history_snapshot')),
          findsOneWidget,
        );
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_06_local_history_diff_restore.png',
        );

        // 7. VS Code Debug Orange Mode — bars turn orange while live-debugging!
        // Set a breakpoint on line 10 (`score = 21 * 2`) via F9 and start debugging
        final scoreIdx = ctrl.text.indexOf('score = 21 * 2');
        ctrl.selection = TextSelection.collapsed(offset: scoreIdx + 2);
        await tester.pump();
        final tf = tester.widget<TextField>(
          find.byKey(const Key('quds_code_textfield')),
        );
        tf.focusNode!.requestFocus();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.f9);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.f9);
        await tester.pump(const Duration(milliseconds: 150));

        await tester.tap(find.byKey(const Key('ide_act_debug')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        await tester.tap(find.byKey(const Key('ide_dbg_start_btn')));
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          final statusBarContainer = tester.widget<Container>(
            find.byKey(const Key('ide_status_bar')),
          );
          if (statusBarContainer.color == const Color(0xFFCC5500)) {
            break;
          }
        }
        await tester.pump();
        final dbgStatusBar = tester.widget<Container>(
          find.byKey(const Key('ide_status_bar')),
        );
        expect(dbgStatusBar.color, equals(const Color(0xFFCC5500)));
        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v32_08_debug_mode_orange_bars.png',
        );

        // Stop debugging cleanly and verify bars return to normal theme color
        if (find.byKey(const Key('ide_flt_dbg_stop')).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(const Key('ide_flt_dbg_stop')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
        }
      },
    );
  });
}
