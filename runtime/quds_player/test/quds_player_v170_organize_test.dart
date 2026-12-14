// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter_isolate.dart';

import '../.dart_tool/quds/out/lib/player_home_page.dart';
import '../.dart_tool/quds/out/lib/player_settings_store.dart';
import '../.dart_tool/quds/out/lib/qapp_library_store.dart';

const _artifactDir =
    '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13';
const _labCatalogDir =
    '/home/antigravity/MohammedAsaadAsaad/quds_examples/qapp_packages/catalog/capabilities_lab';

Future<void> _loadTestFonts() async {
  final cairoFile = File('assets/fonts/Cairo.ttf');
  if (cairoFile.existsSync()) {
    final loader = FontLoader('Cairo');
    loader.addFont(
      Future.value(ByteData.sublistView(cairoFile.readAsBytesSync())),
    );
    await loader.load();
  }
  final monoFile = File('assets/fonts/JetBrainsMono-Regular.ttf');
  if (monoFile.existsSync()) {
    final loader = FontLoader('JetBrainsMono');
    loader.addFont(
      Future.value(ByteData.sublistView(monoFile.readAsBytesSync())),
    );
    await loader.load();
  }
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  for (final cand in [
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/home/antigravity/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final f = File(cand);
    if (f.existsSync()) {
      final loader = FontLoader('MaterialIcons');
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await loader.load();
      break;
    }
  }
}

Future<void> _captureBoundary(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String fileName,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 140));
  final boundary =
      boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final img = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final byteData =
      await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  img!.dispose();
  if (Directory(_artifactDir).existsSync()) {
    File('$_artifactDir/$fileName')
        .writeAsBytesSync(byteData!.buffer.asUint8List());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'v1.7.0 E2E: Uncluttered 2-Row Launcher, Control Center, Collapsible Filters & Drag-to-Folder Organize Mode',
      (tester) async {
    if (!Directory(_labCatalogDir).existsSync()) return;
    await tester.runAsync(_loadTestFonts);
    tester.view.physicalSize = const Size(860, 1680);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final labIds = [
      'quds_cap_system_lab',
      'quds_cap_webhost_lab',
      'quds_cap_vault_volumes_lab',
      'quds_cap_hardware_lab',
      'quds_cap_interpkg_lab',
    ];
    final installed = <String, InstalledQappRecord>{};
    for (final id in labIds) {
      final bytes = File('$_labCatalogDir/$id.qapp').readAsBytesSync();
      installed[id] = (await tester.runAsync(() => installQappFromBytes(bytes)))!;
    }

    final settings = QudsPlayerSettings();
    settings.isArabic = true;
    settings.isDark = false;

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0284C7),
              brightness: Brightness.light,
            ),
          ),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: QudsPlayerHomePage(
              isArabic: true,
              isDark: false,
              settings: settings,
              onToggleLanguage: () {},
              onToggleTheme: () {},
              onSettingsChanged: () {},
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      if (find.byKey(const Key('qapp_card_quds_cap_system_lab')).evaluate().isNotEmpty) {
        break;
      }
    }

    // 1. Clean uncluttered home screen: Filters panel & Organize banner are collapsed by default!
    expect(find.byKey(const Key('player_filters_panel')), findsNothing);
    expect(find.byKey(const Key('player_organize_banner')), findsNothing);
    expect(find.text('مشغّل قدس'), findsOneWidget);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v170_clean_home.png');

    // 2. Toggle Collapsible Filters & Sort panel -> screenshot
    await tester.tap(find.byKey(const Key('player_filters_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('player_filters_panel')), findsOneWidget);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v170_filters_open.png');
    // Collapse back
    await tester.tap(find.byKey(const Key('player_filters_btn')));
    await tester.pump(const Duration(milliseconds: 150));

    // 3. Open Launcher Control Center -> screenshot -> close
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('player_control_center_sheet')), findsOneWidget);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v170_control_center.png');
    Navigator.of(tester.element(find.byKey(const Key('player_control_center_sheet')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 4. Enable Organize Mode -> verify banner & drag handles -> screenshot
    await tester.tap(find.byKey(const Key('player_organize_mode_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byKey(const Key('player_organize_banner')), findsOneWidget);
    expect(find.byKey(const Key('qapp_drag_quds_cap_system_lab')), findsOneWidget);
    expect(find.byKey(const Key('qapp_drop_app_quds_cap_webhost_lab')), findsOneWidget);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v170_organize_mode.png');

    // 5. DRAG App A (quds_cap_system_lab) ONTO App B (quds_cap_webhost_lab) ->
    // MUST auto-create a folder containing BOTH apps!
    expect(settings.folders, isEmpty);
    final srcCenter = tester.getCenter(find.byKey(const Key('qapp_drag_quds_cap_system_lab')));
    final dstCenter = tester.getCenter(find.byKey(const Key('qapp_drop_app_quds_cap_webhost_lab')));
    final gesture = await tester.startGesture(srcCenter);
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.moveTo(dstCenter);
    await tester.pump(const Duration(milliseconds: 140));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(settings.folders, hasLength(1));
    final autoFld = settings.folders.first;
    expect(autoFld.name, 'صلاحيات'); // Smart shared-tag folder name!
    expect(settings.folderOfApp('quds_cap_system_lab'), autoFld.id);
    expect(settings.folderOfApp('quds_cap_webhost_lab'), autoFld.id);
    expect(find.byKey(Key('qapp_folder_${autoFld.id}')), findsOneWidget);

    // 6. DRAG App C (quds_cap_vault_volumes_lab) ONTO the newly created Folder -> moves inside!
    final appCCenter = tester.getCenter(find.byKey(const Key('qapp_drag_quds_cap_vault_volumes_lab')));
    final fldCenter = tester.getCenter(find.byKey(Key('qapp_drop_folder_${autoFld.id}')));
    final g2 = await tester.startGesture(appCCenter);
    await tester.pump(const Duration(milliseconds: 80));
    await g2.moveTo(fldCenter);
    await tester.pump(const Duration(milliseconds: 140));
    await g2.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(settings.folderOfApp('quds_cap_vault_volumes_lab'), autoFld.id);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v170_auto_folder_created.png');

    // 7. Exit Organize Mode cleanly
    await tester.tap(find.byKey(const Key('organize_done_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('player_organize_banner')), findsNothing);

    // Cleanup
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await QappServiceRegistry.stopAll();
      await QappProcessRegistry.terminateAll(reason: 'v170_test_done');
      await QappHostCapabilityBridge.releaseAllResources();
      for (final id in labIds) {
        await removeInstalledQapp(installed[id]!);
      }
    });
  });
}
