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
const _daemonQappPath =
    '/home/antigravity/MohammedAsaadAsaad/quds_examples/qapp_packages/catalog/apps/quds_task_daemon.qapp';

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
  await tester.pump(const Duration(milliseconds: 120));
  final boundary =
      boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final img = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final byteData = await tester
      .runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  img!.dispose();
  if (Directory(_artifactDir).existsSync()) {
    final outFile = File('$_artifactDir/$fileName');
    outFile.writeAsBytesSync(byteData!.buffer.asUint8List());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'v1.5.0 E2E: Host-Trusted Permission Dialog, Hybrid Background Service IPC, Docker-style Multi-Instance & OS Boot Auto-Start',
      (tester) async {
    if (!File(_daemonQappPath).existsSync()) return;
    await tester.runAsync(_loadTestFonts);
    tester.view.physicalSize = const Size(860, 1680);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final daemonBytes = File(_daemonQappPath).readAsBytesSync();
    final installed =
        (await tester.runAsync(() => installQappFromBytes(daemonBytes)))!;
    expect(installed.info.isSigned, isTrue);
    expect(installed.info.signatureVerified, isTrue);
    expect(installed.info.manifest.mode, QudsAppMode.hybrid);
    expect(installed.info.manifest.effectiveServiceEntry, 'service.quds');
    expect(installed.info.manifest.autoStart, isTrue);
    expect(installed.info.manifest.multiInstance, isTrue);

    final settings = QudsPlayerSettings();
    settings.isArabic = true;
    settings.isDark = false;
    // Security check: background & autostart MUST be denied by default!
    expect(settings.isCapabilityAllowed('quds_task_daemon', 'background'),
        isFalse);
    expect(
        settings.isCapabilityAllowed('quds_task_daemon', 'autostart'), isFalse);
    expect(settings.deniedSetFor('quds_task_daemon'),
        containsAll(['background', 'autostart']));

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
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      if (find
          .byKey(const Key('qapp_card_quds_task_daemon'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const Key('qapp_card_quds_task_daemon')), findsOneWidget);

    // 1. Long-press quds_task_daemon -> create Docker-style cloned instance!
    await tester.longPress(find.byKey(const Key('qapp_card_quds_task_daemon')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_new_instance_quds_task_daemon')),
        findsOneWidget);

    // Also verify Security tab shows background & autostart switches!
    await tester.tap(find.byKey(const Key('qapp_tab_perms')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('qapp_cap_quds_task_daemon_background')),
        findsOneWidget);
    expect(find.byKey(const Key('qapp_cap_quds_task_daemon_autostart')),
        findsOneWidget);

    // Back to Manage tab -> tap New Instance
    await tester.tap(find.byKey(const Key('qapp_tab_manage')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester
        .tap(find.byKey(const Key('qapp_new_instance_quds_task_daemon')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        find.byKey(const Key('qapp_instance_editor_dialog')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('instance_name_field')),
      'عقدة التحليل #2',
    );
    await tester.enterText(
      find.byKey(const Key('instance_env_field')),
      'WORKER_NAME=عقدة التحليل\nENV_PROFILE=staging\nINTERVAL_SEC=3',
    );
    await tester.tap(find.byKey(const Key('instance_save_confirm')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(settings.instancesForPackage('quds_task_daemon'), hasLength(1));
    final cloned = settings.instancesForPackage('quds_task_daemon').first;
    expect(cloned.displayName, 'عقدة التحليل #2');
    expect(cloned.env['ENV_PROFILE'], 'staging');

    // 2. Open Services, Instances & Tasks Manager -> toggle OS Boot Auto-Start & start background service
    await tester.tap(find.byKey(const Key('player_tasks_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('player_os_autostart_switch')), findsOneWidget);

    await tester.tap(find.byKey(const Key('player_os_autostart_switch')));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(settings.osBootAutoStart, isTrue);

    // Services tab shows app-managed monitor (NO "واجهة التحكم" Control UI button!)
    expect(find.text('واجهة التحكم'), findsNothing);
    expect(
        find.byKey(const Key('svc_open_ui_quds_task_daemon')), findsOneWidget);
    // Not running yet, so no Force Stop button is shown
    expect(find.byKey(const Key('svc_toggle_quds_task_daemon')), findsNothing);

    // Grant background permission and start the service from the app itself via runtime.serviceStart()!
    settings.setCapabilityAllowed('quds_task_daemon', 'background', true);
    final startRes =
        await tester.runAsync(() => QappHostCapabilityBridge.invoke(
              packageId: 'quds_task_daemon',
              instanceId: 'quds_task_daemon',
              workDirPath: installed.workDirPath,
              capability: 'background',
              action: 'service_start',
              payload: const {'env': <String, String>{}},
              deniedCapabilities: settings.deniedSetFor('quds_task_daemon'),
            ));
    expect(startRes?['ok'], isTrue);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 40));
      if (QappServiceRegistry.isRunning('quds_task_daemon')) break;
    }
    expect(QappServiceRegistry.isRunning('quds_task_daemon'), isTrue);
    expect(
        settings.isCapabilityAllowed('quds_task_daemon', 'background'), isTrue);

    // Screenshot 1: Services Monitor with OS Boot Auto-Start ON + running Hybrid service!
    await _captureBoundary(
        tester, boundaryKey, 'quds_player_v150_services_manager.png');

    // Switch to Instances tab & screenshot cloned Docker-style container!
    await tester.tap(find.byKey(const Key('svc_mgr_tab_instances')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('عقدة التحليل #2'), findsOneWidget);
    await _captureBoundary(
        tester, boundaryKey, 'quds_player_v150_instances_tab.png');

    // Back to Services tab -> open the app directly ("فتح التطبيق")!
    await tester.tap(find.byKey(const Key('svc_mgr_tab_services')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(
        find.byKey(const Key('svc_toggle_quds_task_daemon')), findsOneWidget);
    await tester.tap(find.byKey(const Key('svc_open_ui_quds_task_daemon')));

    for (var i = 0; i < 25; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 50));
      if (find
          .text('طلب صلاحية بدء التشغيل من المشغّل')
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    expect(find.byType(QudsUiAppPage), findsOneWidget);
    expect(find.text('طلب صلاحية بدء التشغيل من المشغّل'), findsOneWidget);

    // 3. Tap app's button calling runtime.requestPermission("autostart", ...) ->
    // MUST open Quds Player's Trusted Host Permission Dialog!
    await tester.tap(find.text('طلب صلاحية بدء التشغيل من المشغّل'));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
      if (find
          .byKey(const Key('quds_host_permission_dialog'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    expect(
        find.byKey(const Key('quds_host_permission_dialog')), findsOneWidget);
    // Permission is STILL false until the user approves in the Host Dialog!
    expect(
        settings.isCapabilityAllowed('quds_task_daemon', 'autostart'), isFalse);

    // Screenshot 2: Trusted Host Permission Dialog!
    await _captureBoundary(
        tester, boundaryKey, 'quds_player_v150_host_perm_dialog.png');

    // Approve in Host Dialog -> live isolate immediately sees hasPermission("autostart") == true!
    await tester.tap(find.byKey(const Key('quds_host_perm_allow')));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('مفعّلة ✓').evaluate().isNotEmpty) break;
    }
    expect(
        settings.isCapabilityAllowed('quds_task_daemon', 'autostart'), isTrue);
    expect(find.text('مفعّلة ✓'), findsOneWidget);

    // 4. Sync live status from background service via IPC (runtime.serviceCall)
    await tester.ensureVisible(find.text('تحديث الحالة'));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('تحديث الحالة'));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 50));
      if (find
          .textContaining('تمت مزامنة الحالة الحية')
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    expect(find.textContaining('تمت مزامنة الحالة الحية'), findsOneWidget);

    // Screenshot 3: Live Hybrid Control UI after Host Permission Grant + IPC Sync!
    await _captureBoundary(
        tester, boundaryKey, 'quds_player_v150_daemon_live_ui.png');

    await tester.runAsync(() async {
      await QappServiceRegistry.stopAll();
      await QappProcessRegistry.terminateAll(reason: 'test_cleanup');
      await removeInstalledQapp(installed);
    });
  });
}
