// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../.dart_tool/quds/out/lib/main.dart';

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

Future<void> _capture(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 140));
  final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final img = await tester.runAsync(() => b.toImage(pixelRatio: 2.0));
  final bd =
      await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  img!.dispose();
  if (Directory(_artifactDir).existsSync()) {
    File('$_artifactDir/$fileName').writeAsBytesSync(bd!.buffer.asUint8List());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Quds IDE v2.3.0 Mobile Phone Layout (412x915): Clean TopBar, 4-Tab Bottom Nav, Collapsible Folder Tree, Zero Overflow',
    (tester) async {
      await tester.runAsync(_loadFonts);
      tester.view.physicalSize = const Size(824, 1830);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: QudsIdeApp(),
        ),
      );
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        if (find.byKey(const Key('ide_mobile_tab_files')).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pump();

      // 1. Clean Mobile TopBar + 4-Tab Bottom Navigation Bar!
      expect(find.byKey(const Key('ide_mobile_project_switcher')), findsOneWidget);
      expect(find.byKey(const Key('ide_run_btn')), findsOneWidget);
      expect(find.byKey(const Key('ide_pack_btn')), findsOneWidget);
      expect(find.byKey(const Key('ide_mobile_more_menu')), findsOneWidget);
      expect(find.byKey(const Key('ide_mobile_tab_code')), findsOneWidget);
      expect(find.byKey(const Key('ide_mobile_tab_files')), findsOneWidget);
      expect(find.byKey(const Key('ide_mobile_tab_pub')), findsOneWidget);
      expect(find.byKey(const Key('ide_mobile_tab_console')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v23_mobile_editor.png');

      // 2. Tap "الملفات" tab -> Real Collapsible Folder Tree with multi-folder Quds project!
      await tester.tap(find.byKey(const Key('ide_mobile_tab_files')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byKey(const Key('ide_new_folder_btn')), findsOneWidget);
      expect(find.byKey(const Key('ide_new_file_btn')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v23_mobile_file_tree.png');

      // 3. Tap "الحزم" tab -> Pub Explorer & Installed Packages!
      await tester.tap(find.byKey(const Key('ide_mobile_tab_pub')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byKey(const Key('ide_pub_explorer_btn')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v23_mobile_pub_tab.png');

      // 4. Tap "المخرجات" tab -> Full-screen Problems & Console!
      await tester.tap(find.byKey(const Key('ide_mobile_tab_console')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.textContaining('المشاكل'), findsOneWidget);

      // 5. Return to Code tab and start Quds Web server -> prominent "فتح الصفحة الرئيسية" button!
      await tester.tap(find.byKey(const Key('ide_mobile_tab_code')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tap(find.byKey(const Key('ide_run_btn')));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 80));
        if (find.byKey(const Key('ide_web_open_home_btn')).evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.byKey(const Key('ide_web_open_home_btn')), findsOneWidget);
      expect(find.byKey(const Key('ide_web_copy_url_btn')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v231_mobile_web_live.png');
      // Stop live server cleanly before test ends
      await tester.tap(find.byKey(const Key('ide_web_stop_btn')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    },
  );

  testWidgets(
    'Quds IDE v2.3.0 Desktop Layout (1280x800): Collapsible Folder Tree Sidebar + Clean Editor',
    (tester) async {
      await tester.runAsync(_loadFonts);
      tester.view.physicalSize = const Size(2560, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: QudsIdeApp(),
        ),
      );
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        if (find.byKey(const Key('ide_toggle_sidebar_btn')).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pump();

      expect(find.byKey(const Key('ide_toggle_sidebar_btn')), findsOneWidget);
      expect(find.byKey(const Key('ide_new_folder_btn')), findsOneWidget);
      expect(find.byKey(const Key('ide_new_file_btn')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v23_desktop_tree.png');
    },
  );
}
