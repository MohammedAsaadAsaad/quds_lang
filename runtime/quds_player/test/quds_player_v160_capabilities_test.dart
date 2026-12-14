// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';

import '../.dart_tool/quds/out/lib/player_home_page.dart';
import '../.dart_tool/quds/out/lib/player_settings_store.dart';
import '../.dart_tool/quds/out/lib/qapp_library_store.dart';
import '../.dart_tool/quds/out/lib/quds_ui_app_page.dart';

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
    final outFile = File('$_artifactDir/$fileName');
    outFile.writeAsBytesSync(byteData!.buffer.asUint8List());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'v1.6.0 E2E: Unified 28-Capability Permissions Hub, Dynamic Security Tab & Live Capability Labs',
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
    final decodedMap = <String, QappDecodeResult>{};
    for (final id in labIds) {
      final bytes = File('$_labCatalogDir/$id.qapp').readAsBytesSync();
      decodedMap[id] = QappCodec.decode(bytes);
      final rec = (await tester.runAsync(() => installQappFromBytes(bytes)))!;
      expect(rec.info.isSigned, isTrue, reason: id);
      expect(rec.info.signatureVerified, isTrue, reason: id);
      expect(rec.info.hasEmbeddedIcon, isTrue, reason: id);
      installed[id] = rec;
    }

    final settings = QudsPlayerSettings();
    settings.isArabic = true;
    settings.isDark = false;

    // Security check: sensitive capabilities MUST default to denied!
    expect(settings.isCapabilityAllowed('quds_cap_webhost_lab', 'server.local'), isFalse);
    expect(settings.isCapabilityAllowed('quds_cap_vault_volumes_lab', 'keystore'), isFalse);
    expect(settings.isCapabilityAllowed('quds_cap_hardware_lab', 'camera'), isFalse);
    expect(settings.isCapabilityAllowed('quds_cap_interpkg_lab', 'ipc.connect'), isFalse);
    expect(settings.isCapabilityAllowed('quds_cap_vault_volumes_lab', 'storage'), isTrue);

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
      if (find.byKey(const Key('qapp_card_quds_cap_system_lab')).evaluate().isNotEmpty ||
          find.byKey(const Key('qapp_card_quds_cap_webhost_lab')).evaluate().isNotEmpty) {
        break;
      }
    }

    // 1. Open Unified Permissions Hub from Launcher Control Center!
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final hubBtn = find.byKey(const Key('player_permissions_hub_btn'));
    expect(hubBtn, findsOneWidget);
    await tester.tap(hubBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byKey(const Key('quds_permissions_hub_sheet')), findsOneWidget);
    expect(find.text('مركز الصلاحيات الموحّد'), findsOneWidget);
    expect(find.byKey(const Key('perm_hub_group_all')), findsOneWidget);
    expect(find.byKey(const Key('perm_hub_group_network')), findsOneWidget);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v160_permissions_hub_os.png');

    // Switch to Tab 2: By Package
    await tester.tap(find.byKey(const Key('perm_hub_tab_pkg')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await _captureBoundary(tester, boundaryKey, 'quds_player_v160_permissions_hub_pkg.png');

    // Close Hub sheet
    Navigator.of(tester.element(find.byKey(const Key('quds_permissions_hub_sheet')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // 2. Open Long-Press Properties -> Security Tab on quds_cap_webhost_lab
    final webTile = find.byKey(const Key('qapp_card_quds_cap_webhost_lab'));
    if (webTile.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        webTile,
        240.0,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(webTile);
    await tester.longPress(webTile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('qapp_tab_perms')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_cap_quds_cap_webhost_lab_server.local')), findsOneWidget);
    expect(find.byKey(const Key('qapp_perms_show_all')), findsOneWidget);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v160_props_security.png');

    // Close Properties sheet
    Navigator.of(tester.element(find.byKey(const Key('qapp_tab_perms')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // 3. Launch quds_cap_webhost_lab.qapp LIVE in QudsUiAppPage & approve server.local via Host Dialog!
    final webRec = installed['quds_cap_webhost_lab']!;
    final webWs = decodedMap['quds_cap_webhost_lab']!.package.toWorkspace();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0D9488),
              brightness: Brightness.light,
            ),
          ),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: QudsUiAppPage(
              title: webRec.info.manifest.displayName(isArabic: true),
              accentColor: const Color(0xFF0D9488),
              workspace: webWs,
              workDirPath: webRec.workDirPath,
              isArabic: true,
              packageId: 'quds_cap_webhost_lab',
              instanceId: 'quds_cap_webhost_lab',
              instanceName: 'مختبر الخادم المحلي',
              env: webRec.info.manifest.defaultEnv,
              deniedCapabilities: settings.deniedSetFor('quds_cap_webhost_lab'),
              onPermissionDecision: (cap, allow) async {
                settings.setCapabilityAllowed('quds_cap_webhost_lab', cap, allow);
                return settings.deniedSetFor('quds_cap_webhost_lab');
              },
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 18; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 60));
      if (find.text('طلب server.local').evaluate().isNotEmpty) break;
    }

    // Request server.local -> approve via trusted Host Dialog!
    final askLocalBtn = find.text('طلب server.local');
    expect(askLocalBtn, findsOneWidget);
    await tester.ensureVisible(askLocalBtn);
    await tester.tap(askLocalBtn);
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byKey(const Key('quds_host_perm_allow')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const Key('quds_host_perm_allow')), findsOneWidget);
    await tester.tap(find.byKey(const Key('quds_host_perm_allow')));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(settings.isCapabilityAllowed('quds_cap_webhost_lab', 'server.local'), isTrue);

    // Start REAL local HTTP server!
    final startLocalBtn = find.text('تشغيل خادم محلي (127.0.0.1)');
    await tester.ensureVisible(startLocalBtn);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(startLocalBtn);
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 60));
      if (find.textContaining('http://127.0.0.1:').evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('http://127.0.0.1:'), findsWidgets);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v160_webhost_lab.png');

    // 4. Launch quds_cap_vault_volumes_lab.qapp LIVE with keystore + volumes.shared!
    settings.setCapabilityAllowed('quds_cap_vault_volumes_lab', 'keystore', true);
    settings.setCapabilityAllowed('quds_cap_vault_volumes_lab', 'volumes.shared', true);
    final vaultRec = installed['quds_cap_vault_volumes_lab']!;
    final vaultWs = decodedMap['quds_cap_vault_volumes_lab']!.package.toWorkspace();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFFD97706),
              brightness: Brightness.light,
            ),
          ),
          home: Directionality(
            key: const ValueKey('vault_lab_page'),
            textDirection: TextDirection.rtl,
            child: QudsUiAppPage(
              title: vaultRec.info.manifest.displayName(isArabic: true),
              accentColor: const Color(0xFFD97706),
              workspace: vaultWs,
              workDirPath: vaultRec.workDirPath,
              isArabic: true,
              packageId: 'quds_cap_vault_volumes_lab',
              instanceId: 'quds_cap_vault_volumes_lab',
              instanceName: 'مختبر الخزنة',
              env: vaultRec.info.manifest.defaultEnv,
              deniedCapabilities: settings.deniedSetFor('quds_cap_vault_volumes_lab'),
              onPermissionDecision: (cap, allow) async {
                settings.setCapabilityAllowed('quds_cap_vault_volumes_lab', cap, allow);
                return settings.deniedSetFor('quds_cap_vault_volumes_lab');
              },
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 60));
      if (find.text('حفظ مشفّر').evaluate().isNotEmpty) break;
    }

    final saveSecBtn = find.text('حفظ مشفّر');
    await tester.ensureVisible(saveSecBtn);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(saveSecBtn);
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    final readSecBtn = find.text('قراءة وفك التشفير');
    await tester.ensureVisible(readSecBtn);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(readSecBtn);
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('quds-secret-2026').evaluate().isNotEmpty) break;
    }
    expect(find.text('quds-secret-2026'), findsWidgets);
    await _captureBoundary(tester, boundaryKey, 'quds_player_v160_vault_lab.png');

    // 5. Launch quds_cap_hardware_lab.qapp LIVE!
    settings.setCapabilityAllowed('quds_cap_hardware_lab', 'camera', true);
    final hwRec = installed['quds_cap_hardware_lab']!;
    final hwWs = decodedMap['quds_cap_hardware_lab']!.package.toWorkspace();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFFE11D48),
              brightness: Brightness.light,
            ),
          ),
          home: Directionality(
            key: const ValueKey('hw_lab_page'),
            textDirection: TextDirection.rtl,
            child: QudsUiAppPage(
              title: hwRec.info.manifest.displayName(isArabic: true),
              accentColor: const Color(0xFFE11D48),
              workspace: hwWs,
              workDirPath: hwRec.workDirPath,
              isArabic: true,
              packageId: 'quds_cap_hardware_lab',
              instanceId: 'quds_cap_hardware_lab',
              instanceName: 'مختبر العتاد',
              env: hwRec.info.manifest.defaultEnv,
              deniedCapabilities: settings.deniedSetFor('quds_cap_hardware_lab'),
              onPermissionDecision: (cap, allow) async {
                settings.setCapabilityAllowed('quds_cap_hardware_lab', cap, allow);
                return settings.deniedSetFor('quds_cap_hardware_lab');
              },
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 60));
      if (find.textContaining('مختبر العتاد').evaluate().isNotEmpty) break;
    }
    await _captureBoundary(tester, boundaryKey, 'quds_player_v160_hardware_lab.png');

    // Teardown cleanly
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await QappServiceRegistry.stopAll();
      await QappProcessRegistry.terminateAll(reason: 'test_done');
      await QappHostCapabilityBridge.releaseAllResources();
      for (final id in labIds) {
        await removeInstalledQapp(installed[id]!);
      }
    });
  });
}
