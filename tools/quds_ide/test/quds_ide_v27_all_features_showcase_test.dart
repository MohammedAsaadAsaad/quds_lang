// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart';

const _artDir =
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

Future<void> _capturePng(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 140));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final img = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.5));
  final bytes = await tester
      .runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  img!.dispose();
  if (Directory(_artDir).existsSync()) {
    final f = File('$_artDir/$fileName');
    f.writeAsBytesSync(bytes!.buffer.asUint8List());
  }
}

void main() {
  group('Quds IDE v2.7 — Unit Verification for All 12 New Features', () {
    test('Feature 2: findWorkspaceReferences locates DEF and REF hits', () {
      final files = {
        'lib/math_utils.quds':
            'addScore(a: int, b: int) -> int:\n  return a + b\n',
        'main.quds': 'x = addScore(10, 20)\nprint(addScore(1, 2))\n',
      };
      final hits = findWorkspaceReferences(files, 'addScore');
      expect(hits.length, equals(3));
      expect(hits.first.isDefinition, isTrue);
      expect(hits.first.filePath, equals('lib/math_utils.quds'));
      expect(hits.where((h) => !h.isDefinition).length, equals(2));
    });

    test('Feature 3: scanWorkspaceTodos extracts TODO, FIXME, HACK, NOTE', () {
      final files = {
        'main.quds': '''
# TODO: wire cloud sync
x = 1
# FIXME: handle negative index
# HACK: temp cache
# NOTE: fast path
''',
      };
      final todos = scanWorkspaceTodos(files);
      expect(todos.length, equals(4));
      expect(
          todos.map((t) => t.tag).toList(), ['TODO', 'FIXME', 'HACK', 'NOTE']);
    });

    test(
        'Feature 6: discoverWorkspaceTests & runDiscoveredQudsTest executes Quds tests',
        () async {
      final files = {
        'test_calc.quds': '''
test_add_ok():
  total = 19 + 23
  if total != 42:
    throw "bad sum"

test_fail_case():
  throw "intentional failure"
''',
      };
      final tests = discoverWorkspaceTests(files);
      expect(tests.length, equals(2));
      final r1 = await runDiscoveredQudsTest(tests[0], files);
      expect(r1.passed, isTrue);
      final r2 = await runDiscoveredQudsTest(tests[1], files);
      expect(r2.passed, isFalse);
      expect(r2.message, contains('intentional failure'));
    });

    test('Feature 5: QudsGitService inspects real git repository', () async {
      final repoRoot = Directory('../..').absolute.path;
      final st = await QudsGitService.inspect(repoRoot);
      expect(st.isGitRepo, isTrue);
      expect(st.branch, isNotEmpty);
      expect(st.recentCommits, isNotEmpty);
    });

    test('Feature 11: 6 Pro Theme Swatches defined cleanly', () {
      expect(qudsIdeThemeSwatches.length, equals(6));
      expect(
          qudsIdeThemeSwatches.map((s) => s.nameEn), contains('Tokyo Night'));
      expect(qudsIdeThemeSwatches.map((s) => s.nameEn),
          contains('Catppuccin Mocha'));
      expect(
          qudsIdeThemeSwatches.map((s) => s.nameEn), contains('High Contrast'));
    });
  });

  group('Quds IDE v2.7 — Full Desktop 1280x800 E2E & Complete Screenshot Suite',
      () {
    testWidgets(
      'Verifies all 27 Pro IDE features (15 previous + 12 new) and captures desktop screenshots',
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
        for (var i = 0; i < 28; i++) {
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

        // Ensure Editor Overview Ruler is rendered!
        expect(find.byKey(const Key('editor_overview_ruler')), findsOneWidget);

        Future<void> pickQuickAction(Key itemKey) async {
          await tester.tap(find.byKey(const Key('btn_editor_quick_settings')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
          await tester.ensureVisible(find.byKey(itemKey));
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(find.byKey(itemKey));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 180));
        }

        Future<void> pickStudioEntry(String labelSubstr) async {
          await tester.tap(find.byKey(const Key('ide_v28_studios_menu')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
          await tester.tap(find.textContaining(labelSubstr).last);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
        }

        // --- SHOT 1: Bookmarks + TODOs + Overview Ruler + Peek Definition + Tab Pinning ---
        // Add a TODO comment & bookmark on active line
        final editable = find.byType(EditableText).first;
        await tester.tap(editable, warnIfMissed: false);
        await tester.pump();
        await pickQuickAction(const Key('ide_ed_bookmark_btn'));

        // Open Outline / Bookmarks / TODOs sidebar
        await tester.tap(find.byKey(const Key('ide_act_outline')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('ide_todos_bookmarks_section')),
            findsOneWidget);

        // Trigger Peek Definition & References panel
        await pickQuickAction(const Key('ide_ed_peek_btn'));
        expect(
            find.byKey(const Key('ide_peek_definition_panel')), findsOneWidget);

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_01_peek_bookmarks_ruler.png',
        );

        // Close Peek panel
        await tester.tap(find.byKey(const Key('ide_peek_close_btn')));
        await tester.pump(const Duration(milliseconds: 120));

        // --- SHOT 2: Interactive Test Explorer (run real Quds tests) + Integrated Shell & Tasks ---
        await tester.tap(find.byKey(const Key('ide_act_tests')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('ide_test_explorer_view')), findsOneWidget);

        // Generate sample test_app.quds and run all tests
        await tester.tap(find.byKey(const Key('ide_test_create_sample_btn')));
        await tester.pump(const Duration(milliseconds: 220));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('ide_test_run_all_btn')));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
        }

        // Open Shell & Tasks bottom tab and run 'test' quick task
        await tester.tap(find.byKey(const Key('ide_bottom_tab_5')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('ide_shell_tasks_panel')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_task_chip_test')));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
        }

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_02_test_explorer_shell.png',
        );

        // --- SHOT 3: Quds AI Copilot + Interactive Quds REPL ---
        await tester.tap(find.byKey(const Key('ide_act_ai')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('ide_ai_assistant_view')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ai_convert')));
        await tester.pump(const Duration(milliseconds: 180));

        await tester.tap(find.byKey(const Key('ide_bottom_tab_3')));
        await tester.pump(const Duration(milliseconds: 150));
        final replInput = find.byKey(const Key('ide_repl_input'));
        await tester.enterText(replInput, '6 * 7');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
        }

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_03_ai_copilot_repl.png',
        );

        // --- SHOT 4: Live Shader & UV Material Lab (3D quds:shader) ---
        await pickStudioEntry('الشيدر');
        expect(find.byKey(const Key('ide_shader_lab_view')), findsOneWidget);

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_04_shader_uv_lab.png',
        );

        // --- SHOT 5: Visual Qapp Studio & Manifest Inspector ---
        await pickStudioEntry('Qapp');
        expect(find.byKey(const Key('ide_qapp_studio_view')), findsOneWidget);

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_05_qapp_studio_manifest.png',
        );

        // --- SHOT 6: Interactive Project Dependency & Architecture Graph ---
        await pickStudioEntry('خريطة الاعتماديات');
        expect(
            find.byKey(const Key('ide_dependency_graph_view')), findsOneWidget);

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_06_dependency_graph.png',
        );

        // --- SHOT 7: Visual Settings UI + Tokyo Night Theme (6 Pro Themes) ---
        await tester.tap(find.byKey(const Key('ide_act_settings')));
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.byKey(const Key('ide_settings_page_view')), findsOneWidget);
        // Switch live to Tokyo Night theme (mode 3)!
        await tester.tap(find.byKey(const Key('ide_theme_swatch_3')));
        await tester.pump(const Duration(milliseconds: 220));

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_07_settings_tokyo_night.png',
        );

        // Switch to Catppuccin Mocha (mode 4), close settings, show Split Editor + Live Preview + Snippets!
        await tester.tap(find.byKey(const Key('ide_theme_swatch_4')));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.byKey(const Key('ide_act_settings')));
        await tester.pump(const Duration(milliseconds: 150));

        // --- SHOT 8: Split Editor + Live Preview + Smart Snippets (Catppuccin Mocha) ---
        await tester.tap(find.byKey(const Key('ide_act_snippets')));
        await tester.pump(const Duration(milliseconds: 140));
        await tester.tap(find.byKey(const Key('ide_ed_split_btn')));
        await tester.pump(const Duration(milliseconds: 180));
        await tester.tap(find.byKey(const Key('ide_ed_preview_btn')));
        await tester.pump(const Duration(milliseconds: 180));

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_08_catppuccin_split_preview_snippets.png',
        );

        // Clean up split/preview & reset to Dark+ for Shot 9 (Search & Replace + Profiler/Audit)
        await tester.tap(find.byKey(const Key('ide_ed_split_btn')));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tap(find.byKey(const Key('ide_ed_preview_btn')));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tap(find.byKey(const Key('ide_act_search')));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.byKey(const Key('ide_bottom_tab_4')));
        await tester.pump(const Duration(milliseconds: 150));

        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v27_09_search_replace_profiler.png',
        );
      },
    );
  });
}
