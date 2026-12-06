// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../.dart_tool/quds/out/lib/main.dart' as ide_app;

const _artifactDir =
    '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13';

Future<void> _loadRealFonts() async {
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

Future<void> _capture(
  WidgetTester tester,
  GlobalKey key,
  String filename,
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
    final img = await boundary.toImage(pixelRatio: 1.5);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  final dir = Directory(_artifactDir);
  if (dir.existsSync()) {
    File('$_artifactDir/$filename').writeAsBytesSync(bytes!);
  }
}

void main() {
  test('Desktop runner titles & Quds IDE Windows/macOS icons are configured',
      () {
    final winMain = File('windows/runner/main.cpp').readAsStringSync();
    expect(winMain, contains('L"Quds IDE"'));
    expect(winMain, isNot(contains('L"quds_ide"')));

    final winRc = File('windows/runner/Runner.rc').readAsStringSync();
    expect(winRc, contains('VALUE "ProductName", "Quds IDE"'));
    expect(winRc, contains('VALUE "FileDescription", "Quds IDE"'));

    final win32 = File('windows/runner/win32_window.cpp').readAsStringSync();
    expect(win32, contains('WM_SETICON'));
    expect(win32, contains('ICON_SMALL'));
    expect(win32, contains('hIconSm'));

    final icoBytes =
        File('windows/runner/resources/app_icon.ico').readAsBytesSync();
    // Valid ICO header: 00 00 01 00 + >= 7 icon resolutions (16..256)
    expect(icoBytes.length, greaterThan(40000));
    expect(icoBytes[2], equals(1));
    expect(icoBytes[4], greaterThanOrEqualTo(7));

    final linuxApp = File('linux/runner/my_application.cc').readAsStringSync();
    expect(linuxApp, contains('"Quds IDE"'));

    final macPlist = File('macos/Runner/Info.plist').readAsStringSync();
    expect(macPlist, contains('<string>Quds IDE</string>'));
  });

  testWidgets(
    'Quds IDE v3.5 Compact File Explorer + Resizable & Repositionable VS Code Panels',
    (tester) async {
      await tester.runAsync(() async {
        await _loadRealFonts();
      });

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final shotKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(key: shotKey, child: ide_app.QudsIdeApp()),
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
      await tester.pump(const Duration(milliseconds: 250));

      // 1) Compact File Explorer row heights (<= 26px like VS Code)
      final fileRows = find.byWidgetPredicate((w) {
        final k = w.key;
        return k is ValueKey<String> && k.value.startsWith('ide_file_');
      });
      expect(fileRows, findsWidgets);
      final firstFileSize = tester.getSize(fileRows.first);
      expect(
        firstFileSize.height,
        lessThanOrEqualTo(26.5),
        reason: 'File explorer row height must be compact (<= 26px)',
      );

      final dirRows = find.byWidgetPredicate((w) {
        final k = w.key;
        return k is ValueKey<String> && k.value.startsWith('ide_dir_');
      });
      if (dirRows.evaluate().isNotEmpty) {
        final firstDirSize = tester.getSize(dirRows.first);
        expect(firstDirSize.height, lessThanOrEqualTo(26.5));
      }

      // Screenshot 1: Compact File Explorer + Top-Bar VS Code Layout Toolbar + Panel Dock Controls
      await _capture(
        tester,
        shotKey,
        'quds_ide_v35_01_compact_explorer_and_layout_toolbar.png',
      );

      // 2) Interactive Resizing via Drag Splitters
      final sidebarFinder = find.byKey(const Key('ide_primary_sidebar'));
      final sidebarSplitter = find.byKey(const Key('ide_splitter_sidebar'));
      final panelFinder = find.byKey(const Key('ide_workbench_panel'));
      final panelSplitter = find.byKey(const Key('ide_splitter_panel'));

      expect(sidebarFinder, findsOneWidget);
      expect(sidebarSplitter, findsOneWidget);
      expect(panelFinder, findsOneWidget);
      expect(panelSplitter, findsOneWidget);

      final initialSidebarW = tester.getSize(sidebarFinder).width;
      // Default Arabic sidebar is docked on the right: dragging splitter left (-80px) widens it.
      await tester.drag(sidebarSplitter, const Offset(-80, 0));
      await tester.pump(const Duration(milliseconds: 200));
      final resizedSidebarW = tester.getSize(sidebarFinder).width;
      expect(resizedSidebarW, greaterThan(initialSidebarW + 40));

      // Drag bottom panel splitter upward (-90px) to make it taller
      final initialPanelH = tester.getSize(panelFinder).height;
      await tester.drag(panelSplitter, const Offset(0, -90));
      await tester.pump(const Duration(milliseconds: 200));
      final resizedPanelH = tester.getSize(panelFinder).height;
      expect(resizedPanelH, greaterThan(initialPanelH + 50));

      // Double-tap sidebar splitter resets to default 256px
      await tester.tap(sidebarSplitter);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(sidebarSplitter);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getSize(sidebarFinder).width, closeTo(256.0, 2.0));

      // 3) Interactive Repositioning: Move Primary Side Bar to Left & Dock Panel to Right + Open Split Editor
      expect(tester.getTopLeft(sidebarFinder).dx, greaterThan(600));
      await tester.tap(find.byKey(const Key('ide_sidebar_move_side_btn')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        tester.getTopLeft(sidebarFinder).dx,
        lessThan(120),
        reason: 'Sidebar should now be docked on the left edge',
      );

      // Dock panel to Right edge
      await tester.tap(find.byKey(const Key('ide_panel_dock_right')));
      await tester.pump(const Duration(milliseconds: 250));
      final rightDockedPanelRect = tester.getRect(panelFinder);
      expect(
        rightDockedPanelRect.left,
        greaterThan(750),
        reason: 'Panel should now be docked on the right side',
      );
      expect(
        rightDockedPanelRect.height,
        greaterThan(500),
        reason: 'Side-docked panel should span full workbench height',
      );

      // Resize side-docked panel by dragging its splitter left (-70px)
      final sidePanelSplitter = find.byKey(const Key('ide_splitter_panel'));
      final beforeSideW = rightDockedPanelRect.width;
      await tester.drag(sidePanelSplitter, const Offset(-70, 0));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getSize(panelFinder).width, greaterThan(beforeSideW + 30));

      // Open Split Editor & verify resizable splitter between split editors
      await tester.tap(find.byKey(const Key('ide_ed_split_btn')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.byKey(const Key('ide_splitter_split_editor')),
        findsOneWidget,
      );

      // Screenshot 2: Sidebar moved to Left + Split Editor + Panel docked on Right & resized!
      await _capture(
        tester,
        shotKey,
        'quds_ide_v35_02_sidebar_left_panel_right_resized.png',
      );

      // 4) Open VS Code Customize Layout Popup Menu & capture screenshot
      await tester.tap(find.byKey(const Key('ide_layout_customize_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('موقع اللوحة: أسفل'), findsOneWidget);
      await _capture(
        tester,
        shotKey,
        'quds_ide_v35_03_vscode_customize_layout_menu.png',
      );

      // Click "إعادة ضبط تخطيط الواجهة" (Reset Workbench Layout)
      await tester.tap(find.text('إعادة ضبط تخطيط الواجهة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getTopLeft(sidebarFinder).dx, greaterThan(600));
      expect(tester.getSize(panelFinder).height, closeTo(184.0, 4.0));

      // Verify Panel Maximize / Restore toggle works cleanly
      await tester.tap(find.byKey(const Key('ide_panel_maximize_btn')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.getSize(panelFinder).height, greaterThan(500));
      await tester.tap(find.byKey(const Key('ide_panel_maximize_btn')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.getSize(panelFinder).height, closeTo(184.0, 4.0));
    },
  );
}
