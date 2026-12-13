// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart';

Future<void> _loadFonts() async {
  final cairo = File('assets/fonts/Cairo.ttf');
  if (cairo.existsSync()) {
    final l = FontLoader('Cairo');
    l.addFont(Future.value(ByteData.sublistView(cairo.readAsBytesSync())));
    await l.load();
  }
  final mono = File('assets/fonts/JetBrainsMono-Regular.ttf');
  if (mono.existsSync()) {
    final l = FontLoader('JetBrainsMono');
    l.addFont(Future.value(ByteData.sublistView(mono.readAsBytesSync())));
    await l.load();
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

const _sampleCubeObj = '''
v -1 -1 -1
v  1 -1 -1
v  1  1 -1
v -1  1 -1
v -1 -1  1
v  1 -1  1
v  1  1  1
v -1  1  1
vt 0 0
vt 1 0
vt 1 1
vt 0 1
f 1/1 2/2 3/3 4/4
f 5/1 6/2 7/3 8/4
f 1/1 2/2 6/3 5/4
f 2/1 3/2 7/3 6/4
f 3/1 4/2 8/3 7/4
f 4/1 1/2 5/3 8/4
''';

Future<void> _capturePng(
  WidgetTester tester,
  GlobalKey key,
  String outPath,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 140));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final img = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.5));
  final bytes = await tester
      .runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  img!.dispose();
  final f = File(outPath);
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  group('Quds IDE v2.6 — Pure Unit Tests (Points 2, 4, 6, 11, 13, 14)', () {
    test('Point 6: Rainbow Bracket Pair Colorization assigns depth colors', () {
      const src = 'x = f([a, {b: (1 + 2)}]) # ignored ([{}])';
      final colors = computeRainbowBracketColors(src, isDark: true);
      expect(colors.length, greaterThanOrEqualTo(8));
      // Matching outer '(' and ')' share the same color
      final openParen = src.indexOf('(');
      final closeParen = src.lastIndexOf(')', src.indexOf('#'));
      expect(colors[openParen], isNotNull);
      expect(colors[openParen], equals(colors[closeParen]));
      // Nested '[' has a different color from outer '('
      final openBracket = src.indexOf('[');
      expect(colors[openBracket], isNot(equals(colors[openParen])));
    });

    test('Point 2: Lossless QudsFoldManager folds & restores nested blocks',
        () {
      const original = '''fn main():
  if true:
    x = 1
    y = 2
  print(x)''';
      final fm = QudsFoldManager();
      final foldedInner = fm.foldRange(original, 2, 4);
      expect(foldedInner, isNotNull);
      expect(foldedInner!, contains('[fold:1]'));
      expect(foldedInner.split('\n').length, equals(3));
      expect(fm.computeOriginalLineNumbers(foldedInner), equals([1, 2, 5]));
      expect(fm.totalOriginalLines(foldedInner), equals(5));
      expect(fm.isHeaderFolded(foldedInner, 2), isTrue);

      final outerDispRange = fm.displayRangeForOriginal(foldedInner, 1, 5);
      expect(outerDispRange, equals((1, 3)));
      final foldedOuter =
          fm.foldRange(foldedInner, outerDispRange!.$1, outerDispRange.$2);
      expect(foldedOuter, isNotNull);
      expect(foldedOuter!.split('\n').length, equals(1));
      expect(foldedOuter, contains('(4 lines)'));
      expect(fm.computeOriginalLineNumbers(foldedOuter), equals([1]));
      expect(fm.totalOriginalLines(foldedOuter), equals(5));
      expect(fm.foldedCount, equals(2));

      final restored = fm.unfoldAll(foldedOuter, clearStore: true);
      expect(restored, equals(original));
      expect(fm.foldedCount, equals(0));
    });

    test('Point 4: computeQudsInlayHints infers types for untyped bindings',
        () {
      const code = '''count = 42
ratio = 3.14
title = "Quds"
flag = true
items = [1, 2, 3]
explicit: int = 99''';
      final hints = computeQudsInlayHints(code);
      expect(hints[1], equals(': int'));
      expect(hints[2], equals(': double'));
      expect(hints[3], equals(': String'));
      expect(hints[4], equals(': bool'));
      expect(hints[5], equals(': List'));
      expect(hints.containsKey(6), isFalse);
    });

    test('Point 11: computeLineDiff calculates accurate LCS diff', () {
      final diff = computeLineDiff('a\nb\nc', 'a\nx\nc\nd');
      expect(diff.where((l) => l.kind == 'context').length, equals(2));
      expect(diff.where((l) => l.kind == 'removed').map((l) => l.text), ['b']);
      expect(
          diff.where((l) => l.kind == 'added').map((l) => l.text), ['x', 'd']);
    });

    test('Point 14: Quds Smart Snippets catalog has 12 curated templates', () {
      expect(qudsSmartSnippets.length, equals(12));
      for (final s in qudsSmartSnippets) {
        expect(s.trigger, isNotEmpty);
        expect(s.code.trim(), isNotEmpty);
      }
    });

    testWidgets('Point 13: QudsObj3dInspectorWidget parses cube .obj & orbits',
        (tester) async {
      await tester.runAsync(_loadFonts);
      tester.view.physicalSize = const Size(1920, 1240);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final objKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: objKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark().copyWith(
              textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Cairo'),
            ),
            home: const Scaffold(
              body: QudsObj3dInspectorWidget(
                filePath: 'assets/cube.obj',
                objSource: _sampleCubeObj,
                isDark: true,
                isArabic: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ide_obj_3d_inspector')), findsOneWidget);
      expect(find.text('8 V'), findsOneWidget);
      expect(find.text('12 Tri'), findsOneWidget);
      expect(find.text('UV ✓'), findsOneWidget);

      await tester.tap(find.byKey(const Key('obj_mode_wire')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('obj_mode_uv')));
      await tester.pump();
      await tester.drag(
          find.byKey(const Key('obj_orbit_canvas')), const Offset(40, 20));
      await tester.pump();
      const artDir =
          '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13';
      await _capturePng(
        tester,
        objKey,
        '$artDir/quds_ide_v26_obj3d_inspector.png',
      );
    });
  });

  group('Quds IDE v2.6 — Full Workbench E2E & Visual Verification', () {
    testWidgets(
      'All 15 Pro IDE Features work smoothly on Desktop 1280x800',
      (tester) async {
        await tester.runAsync(_loadFonts);
        tester.view.physicalSize = const Size(2560, 1600);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final captureKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(key: captureKey, child: QudsIdeApp()),
        );
        for (var i = 0; i < 24; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          if (find.byKey(const Key('ide_activity_bar')).evaluate().isNotEmpty) {
            break;
          }
        }
        await tester.pump();

        expect(find.byKey(const Key('ide_activity_bar')), findsOneWidget);

        // Point 1: Split Editor
        await tester.tap(find.byKey(const Key('ide_ed_split_btn')));
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('ide_split_editor_pane')), findsOneWidget);

        // Point 7: Side-by-Side Live Preview (UI + HTTP API tester)
        await tester.tap(find.byKey(const Key('ide_ed_preview_btn')));
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.byKey(const Key('ide_live_preview_panel')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_preview_tab_web')));
        await tester.pump(const Duration(milliseconds: 180));

        // Screenshot 1: Split Editor + Live Preview + VS Code Dark+
        const artDir =
            '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13';
        await _capturePng(
          tester,
          captureKey,
          '$artDir/quds_ide_v26_split_and_preview.png',
        );

        // Close split & live preview
        await tester.tap(find.byKey(const Key('ide_split_close_btn')));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tap(find.byKey(const Key('ide_preview_close_btn')));
        await tester.pump(const Duration(milliseconds: 120));

        // Point 4: Lightbulb Quick Actions menu
        expect(find.byKey(const Key('editor_lightbulb_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('editor_lightbulb_btn')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(
            find.byKey(const Key('editor_quick_actions_menu')), findsOneWidget);
        await tester.tap(find.byKey(const Key('editor_lightbulb_btn')));
        await tester.pump(const Duration(milliseconds: 120));

        // Point 8: Run & Debug sidebar + Breakpoint + Watch Expression
        await tester.tap(find.byKey(const Key('gutter_line_2')));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tap(find.byKey(const Key('ide_act_debug')));
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.byKey(const Key('ide_debug_sidebar')), findsOneWidget);
        await tester.enterText(
            find.byKey(const Key('ide_dbg_watch_input')), 'score * 2');
        await tester.tap(find.byKey(const Key('ide_dbg_watch_add_btn')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(
            find.byKey(const Key('ide_dbg_watch_score * 2')), findsOneWidget);

        // Point 9: Interactive Quds REPL evaluating live expression
        await tester.tap(find.byKey(const Key('ide_bottom_tab_3')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('ide_repl_terminal')), findsOneWidget);
        await tester.enterText(
            find.byKey(const Key('ide_repl_input')), '2 + 2 * 10');
        await tester.tap(find.byKey(const Key('ide_repl_run_btn')));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          if (find.textContaining('22').evaluate().isNotEmpty) break;
        }
        expect(find.textContaining('22'), findsWidgets);

        // Screenshot 2: Run & Debug Sidebar + Breakpoint + Watch + Live REPL
        await _capturePng(
          tester,
          captureKey,
          '$artDir/quds_ide_v26_debug_and_repl.png',
        );

        // Point 15: Live Profiler & Capability Audit Tab
        await tester.tap(find.byKey(const Key('ide_bottom_tab_4')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(
            find.byKey(const Key('ide_profiler_audit_view')), findsOneWidget);

        // Point 14: Quds Smart Snippets & UI Palette (insert snippet -> modifies file!)
        await tester.tap(find.byKey(const Key('ide_act_snippets')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('ide_snippets_sidebar')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_snippet_insert_ui_card')));
        await tester.pump(const Duration(milliseconds: 220));

        // Point 11: Source Control & Git Diff Viewer (file was modified by snippet!)
        await tester.tap(find.byKey(const Key('ide_act_scm')));
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.byKey(const Key('ide_source_control_sidebar')),
            findsOneWidget);
        // Tap modified file row in SCM to open Diff Viewer
        final scmRows = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('ide_scm_file_'),
        );
        expect(scmRows, findsWidgets);
        await tester.tap(scmRows.first);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('ide_diff_viewer')), findsOneWidget);

        // Switch Diff Viewer to Side-by-Side mode and capture Screenshot 3!
        await tester.tap(find.byKey(const Key('diff_toggle_mode_btn')));
        await tester.pump(const Duration(milliseconds: 180));
        await _capturePng(
          tester,
          captureKey,
          '$artDir/quds_ide_v26_source_control_diff.png',
        );

        // Commit checkpoint clears modified files cleanly
        await tester.enterText(
            find.byKey(const Key('ide_scm_commit_msg')), 'v2.6 test commit');
        await tester.tap(find.byKey(const Key('ide_scm_commit_btn')));
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.byKey(const Key('ide_diff_viewer')), findsNothing);

        // Point 3: Search & Replace in Files
        await tester.tap(find.byKey(const Key('ide_act_search')));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.byKey(const Key('ide_global_toggle_replace')));
        await tester.pump(const Duration(milliseconds: 120));
        expect(
            find.byKey(const Key('ide_global_replace_input')), findsOneWidget);
        expect(find.byKey(const Key('ide_global_replace_all_btn')),
            findsOneWidget);

        // Point 12: Open External Folder dialog
        await tester.tap(find.byKey(const Key('ide_act_explorer')));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.byKey(const Key('ide_open_folder_btn')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('ide_open_folder_input')), findsOneWidget);
      },
    );
  });
}
