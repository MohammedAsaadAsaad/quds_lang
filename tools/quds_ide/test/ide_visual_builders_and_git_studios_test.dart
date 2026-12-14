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

Future<void> _openStudioFromMenu(
  WidgetTester tester,
  String menuItemText,
) async {
  await tester.tap(find.byKey(const Key('ide_v28_studios_menu')));
  await tester.pumpAndSettle();
  await tester.tap(
    find
        .descendant(
          of: find.byType(PopupMenuItem<String>),
          matching: find.textContaining(menuItemText),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Quds IDE v2.8 — Pure Unit Tests (Features 4, 5, 7)', () {
    test('Feature 5: qudsExtractFunction extracts expression into helper', () {
      const src = 'main():\n  x = 10 + 20\n  print(x)\n';
      final start = src.indexOf('10 + 20');
      final res = qudsExtractFunction(src, start, start + 7, fnName: 'calcSum');
      expect(res, contains('x = calcSum()'));
      expect(res, contains('calcSum():\n  return 10 + 20'));
    });

    test('Feature 5: qudsExtractVariable extracts expression above line', () {
      const src = 'main():\n  print(40 + 2)\n';
      final start = src.indexOf('40 + 2');
      final res = qudsExtractVariable(src, start, start + 6, varName: 'answer');
      expect(res, contains('  answer = 40 + 2\n  print(answer)'));
    });

    test('Feature 5: qudsOrganizeImports deduplicates & groups use statements',
        () {
      const src = '''# Header
use ./local.quds
use package:http/http.dart
use quds:web as web
use quds:math as math
use quds:web as web

main():
  print("ok")
''';
      final res = qudsOrganizeImports(src);
      final qMath = res.indexOf('use quds:math');
      final qWeb = res.indexOf('use quds:web');
      final pkg = res.indexOf('use package:http');
      final loc = res.indexOf('use ./local.quds');
      expect(qMath, greaterThan(0));
      expect(qWeb, greaterThan(qMath));
      expect(pkg, greaterThan(qWeb));
      expect(loc, greaterThan(pkg));
      expect('use quds:web'.allMatches(res).length, equals(1));
    });

    test('Feature 4: discoverQudsWebRoutes finds @web.get and @web.post', () {
      final routes = discoverQudsWebRoutes({
        'routes.quds':
            '@web.post("/patients/create")\n@web.get("/health")\nfn h():\n  return 1',
      });
      expect(routes.length, equals(2));
      expect(routes[0].method, equals('POST'));
      expect(routes[0].path, equals('/patients/create'));
      expect(routes[1].method, equals('GET'));
      expect(routes[1].path, equals('/health'));
    });

    test(
        'Feature 7: parseMergeConflicts & resolveMergeConflictHunk work accurately',
        () {
      const conflict = '''a = 1
<<<<<<< HEAD
port = 8080
=======
port = 9090
>>>>>>> feature/fast
b = 2''';
      final hunks = parseMergeConflicts(conflict);
      expect(hunks.length, equals(1));
      expect(hunks.first.currentLines, equals('port = 8080'));
      expect(hunks.first.incomingLines, equals('port = 9090'));
      final resolved =
          resolveMergeConflictHunk(conflict, hunks.first, 'incoming');
      expect(resolved, contains('port = 9090'));
      expect(resolved, isNot(contains('<<<<<<<')));
    });
  });

  group(
      'Quds IDE v2.8 — Full Desktop 1280x800 E2E & All 10 Next-Gen Screenshots',
      () {
    testWidgets(
      'Verifies all 10 v2.8 Next-Gen Studios, Refactoring & Zen Mode on Desktop 1280x800',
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
        expect(find.byKey(const Key('ide_v28_studios_menu')), findsOneWidget);

        // SHOT 5 FIRST (while code editor is open): Feature 5 — Smart Refactoring Quick Actions Menu
        await tester.tap(find.byKey(const Key('editor_lightbulb_btn')));
        await tester.pump(const Duration(milliseconds: 160));
        expect(
            find.byKey(const Key('quick_action_extract_fn')), findsOneWidget);
        expect(
            find.byKey(const Key('quick_action_extract_var')), findsOneWidget);
        expect(find.byKey(const Key('quick_action_organize_imports')),
            findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_05_smart_refactoring_menu.png',
        );
        // Close menu cleanly via Organize Imports
        await tester
            .tap(find.byKey(const Key('quick_action_organize_imports')));
        await tester.pump(const Duration(milliseconds: 140));

        // SHOT 1: Feature 1 — Visual quds:ui Layout Builder
        await _openStudioFromMenu(tester, 'quds:ui');
        expect(find.byKey(const Key('ide_visual_ui_builder_view')),
            findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_01_visual_ui_builder.png',
        );

        // SHOT 2: Feature 2 — Visual 3D Scene & Level Editor
        await _openStudioFromMenu(tester, '3D Scene');
        expect(
            find.byKey(const Key('ide_3d_scene_editor_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_02_3d_scene_editor.png',
        );

        // SHOT 3: Feature 3 — Live Data & Table Studio
        await _openStudioFromMenu(tester, 'CSV/Table');
        expect(find.byKey(const Key('ide_data_table_studio_view')),
            findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_03_data_table_studio.png',
        );

        // SHOT 4: Feature 4 — API Collections & REST Studio
        await _openStudioFromMenu(tester, 'REST');
        expect(
            find.byKey(const Key('ide_api_collections_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_04_api_collections.png',
        );

        // SHOT 6: Feature 6 — Interactive Quds 1.2 Docs & Live Playground
        await _openStudioFromMenu(tester, '1.2');
        expect(
            find.byKey(const Key('ide_interactive_docs_view')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_docs_run_live_btn')));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
        }
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_06_interactive_docs.png',
        );

        // SHOT 7: Feature 7 — Git Branches & 3-Way Conflict Resolver
        await _openStudioFromMenu(tester, 'Git');
        expect(find.byKey(const Key('ide_git_conflict_resolver_view')),
            findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_07_git_conflict_resolver.png',
        );

        // SHOT 8: Feature 8 — Deterministic .qreplay Replay Studio
        await _openStudioFromMenu(tester, '.qreplay');
        expect(find.byKey(const Key('ide_replay_studio_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_08_replay_studio.png',
        );

        // SHOT 9: Feature 9 — One-Click LAN QR Deploy & CodePush OTA
        await _openStudioFromMenu(tester, 'QR');
        expect(find.byKey(const Key('ide_live_deploy_view')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_codepush_deploy_btn')));
        await tester.pump(const Duration(milliseconds: 140));
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_09_live_qr_deploy.png',
        );

        // SHOT 10: Feature 10a — Keybindings & Saved Workspace Layouts
        await _openStudioFromMenu(tester, 'Zen Mode');
        expect(find.byKey(const Key('ide_keybindings_layouts_view')),
            findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_10_keybindings_layouts.png',
        );

        // SHOT 11: Feature 10b — Distraction-Free Zen Mode!
        await tester.tap(find.byKey(const Key('ide_enter_zen_btn')));
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.byKey(const Key('ide_zen_mode_surface')), findsOneWidget);
        expect(find.byKey(const Key('ide_exit_zen_btn')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v28_11_zen_mode.png',
        );

        // Exit Zen Mode cleanly
        await tester.tap(find.byKey(const Key('ide_exit_zen_btn')));
        await tester.pump(const Duration(milliseconds: 160));
        expect(find.byKey(const Key('ide_activity_bar')), findsOneWidget);
      },
    );
  });
}
