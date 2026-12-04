// ignore_for_file: avoid_relative_lib_imports
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';
import 'package:quds_studio/audio_engine.dart';
import 'package:quds_studio/standalone_app_page.dart';
import '../.dart_tool/quds/out/lib/main.dart';
import '../.dart_tool/quds/out/lib/player_home_page.dart';
import '../.dart_tool/quds/out/lib/player_settings_store.dart';
import '../.dart_tool/quds/out/lib/qapp_library_store.dart';
import '../.dart_tool/quds/out/lib/quds_ui_app_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Quds Player seeds 3 signed .qapp packages with embedded PNG icons, verifies compatibility & pins OS icon launchers',
      () async {
    final apps = await loadInstalledQapps();
    expect(apps.length, greaterThanOrEqualTo(3));

    for (final rec in apps) {
      expect(rec.info.isSigned, isTrue, reason: '${rec.info.manifest.id} unsigned');
      expect(rec.info.signatureVerified, isTrue);
      expect(rec.compatibility.compatible, isTrue);
      expect(rec.iconPng, isNotNull, reason: '${rec.info.manifest.id} missing embedded PNG icon');
      expect(rec.iconPng!.length, greaterThan(100));

      // Verify OS shortcut/icon generation on host platform
      final pinMsg = await pinQappOsShortcut(rec, false);
      expect(pinMsg, isNotEmpty);

      // Verify each .qapp workspace executes cleanly on QudsSession
      final decoded = QappCodec.decode(
        rec.bytes,
        enforceRuntime: QudsRuntimeInfo.currentPlayer,
      );
      final ws = decoded.package.toWorkspace();
      final session = QudsSession();
      session.attachWorkspace(ws);
      final res = await session.run(
        ws.readFile(ws.entryPoint)!,
        file: ws.entryPoint,
        interactiveInputs: const {
          '__quds_anim_t': 0.1,
          '__quds_anim_dt': 0.016,
          '__quds_anim_frame': 2,
        },
      );
      expect(res.succeeded, isTrue, reason: '${rec.info.manifest.id} failed: ${res.error}');
      await session.dispose();
    }

    // Verify importing an incompatible future-runtime .qapp is flagged accurately
    final futurePkg = QappPackage.build(
      manifest: const QudsAppManifest(
        id: 'future_only_app',
        name: 'Future Only App',
        version: '3.0.0',
        compatibility: QudsRuntimeCompatibility(minRuntime: '9.0.0'),
      ),
      files: const {'main.quds': 'x = 1\n'},
    );
    final futureBytes = QappCodec.encode(futurePkg);
    final imported = await installQappFromInput(
      'QAPP_B64:${base64Encode(futureBytes)}',
    );
    expect(imported.compatibility.compatible, isFalse);
    expect(imported.compatibility.needsRuntimeUpgrade, isTrue);
    await removeInstalledQapp(imported);
  });

  testWidgets('QudsPlayerApp renders installed .qapp cards with embedded icons and inspects packages',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(QudsPlayerApp());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      if (find.byKey(const Key('qapp_card_quds_mini_flight')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump();

    expect(find.byKey(const Key('qapp_card_quds_mini_flight')), findsOneWidget);
    expect(find.byKey(const Key('qapp_card_quds_prism_optics')), findsOneWidget);
    expect(find.byKey(const Key('qapp_card_quds_orbital_3d')), findsOneWidget);

    // Long-press app icon -> opens Package Options & Details Card!
    await tester.longPress(find.byKey(const Key('qapp_card_quds_mini_flight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_options_sheet')), findsOneWidget);
    expect(find.textContaining('Ed25519'), findsWidgets);
    expect(find.byKey(const Key('qapp_launch_quds_mini_flight')), findsOneWidget);
    expect(find.byKey(const Key('qapp_pin_quds_mini_flight')), findsOneWidget);
    expect(find.byKey(const Key('qapp_delete_quds_mini_flight')), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('qapp_options_sheet')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Toggle AR -> EN -> AR (persisted settings cleanly restored)
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.tap(find.byKey(const Key('player_lang_toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('Quds Player'), findsOneWidget);
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.tap(find.byKey(const Key('player_lang_toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('مشغّل قدس'), findsOneWidget);
  });

  testWidgets('QudsUiAppPage runs multi-screen quds_pulse_desk.qapp in a separate Isolate responsively on Mobile (390px) and Desktop (1280px)',
      (tester) async {
    final apps = await tester.runAsync(loadInstalledQapps);
    expect(apps, isNotNull);
    final pulse = apps!.firstWhere((a) => a.info.manifest.id == 'quds_pulse_desk');
    expect(Directory(pulse.workDirPath).existsSync(), isTrue);
    final decoded = QappCodec.decode(pulse.bytes, enforceRuntime: hostRuntimeInfo());
    final ws = decoded.package.toWorkspace();

    // 1. Mobile viewport (390x844) -> Bottom navigation bar + drill-down navigation
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: QudsUiAppPage(
          title: 'نبض الأعمال',
          accentColor: const Color(0xFF14B8A6),
          workspace: ws,
          workDirPath: pulse.workDirPath,
          isArabic: true,
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.byKey(const ValueKey('nav_mobile_tasks')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const ValueKey('nav_mobile_dashboard')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav_mobile_tasks')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav_mobile_finance')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav_mobile_settings')), findsOneWidget);

    // Navigate Mobile -> Tasks -> Finance -> Settings across isolated worker
    await tester.tap(find.byKey(const ValueKey('nav_mobile_tasks')));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.textContaining('إدارة المهام').evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('إدارة المهام'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('nav_mobile_finance')));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.textContaining('إيراد').evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('إيراد'), findsWidgets);

    // 2. Resize live to Desktop viewport (1280x800) -> Desktop Sidebar Rail + Split View!
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump();
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
      if (find.byKey(const ValueKey('nav_desktop_tasks')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const ValueKey('nav_desktop_dashboard')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav_desktop_tasks')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav_desktop_tasks')));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.textContaining('عرض منقسم للديسكتوب').evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('عرض منقسم للديسكتوب'), findsOneWidget);

    // Verify ZERO host top chrome overlay is shown on QudsUiAppPage
    expect(find.byKey(const Key('quds_ui_back_btn')), findsNothing);

    // Switch to Settings & toggle AR -> EN inside quds_pulse_desk, verifying Directionality flips to LTR!
    await tester.tap(find.byKey(const ValueKey('nav_desktop_settings')));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
      if (find.byKey(const ValueKey('toggle_ar')).evaluate().isNotEmpty) break;
    }
    expect(find.byKey(const ValueKey('toggle_ar')), findsOneWidget);
    expect(Directionality.of(tester.element(find.byKey(const ValueKey('toggle_ar')))), TextDirection.rtl);

    await tester.tap(find.byKey(const ValueKey('toggle_ar')));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
      if (find.text('Settings & Runtime Inspector').evaluate().isNotEmpty) break;
    }
    expect(find.text('Settings & Runtime Inspector'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('Settings & Runtime Inspector'))), TextDirection.ltr);

    // Close QudsUiAppPage completely and REOPEN it -> language MUST remain English (LTR) via quds:storage!
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 220)));
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        builder: (ctx, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: QudsUiAppPage(
          title: 'نبض الأعمال',
          accentColor: const Color(0xFF14B8A6),
          workspace: ws,
          workDirPath: pulse.workDirPath,
          isArabic: true,
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.text('Quds Pulse Desk').evaluate().isNotEmpty) break;
    }
    expect(find.text('Quds Pulse Desk'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('Quds Pulse Desk'))), TextDirection.ltr);

    // Clean up persisted storage back to default & dispose Isolate cleanly
    final storageFile = File('${pulse.workDirPath}/storage.json');
    if (storageFile.existsSync()) storageFile.deleteSync();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 220)));
    await tester.pump();
  });

  testWidgets('Delete button shows confirmation dialog and permanently removes .qapp without re-seeding',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Install a dedicated temporary .qapp package to test delete confirmation & permanent removal
    final demoPkg = QappPackage.build(
      manifest: const QudsAppManifest(
        id: 'temp_delete_me',
        name: 'Temp Delete App',
        nameAr: 'تطبيق مؤقت للحذف',
        version: '1.0.0',
      ),
      files: const {'main.quds': 'x = 1\n'},
    );
    final demoBytes = QappCodec.encode(demoPkg);
    await tester.runAsync(() => installQappFromBytes(demoBytes));

    await tester.pumpWidget(QudsPlayerApp());
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      if (find.byKey(const Key('qapp_card_temp_delete_me')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump();
    expect(find.byKey(const Key('qapp_card_temp_delete_me')), findsOneWidget);

    // Long-press desktop icon -> open Options Card -> tap Uninstall -> MUST show confirmation dialog!
    await tester.ensureVisible(find.byKey(const Key('qapp_card_temp_delete_me')));
    await tester.longPress(find.byKey(const Key('qapp_card_temp_delete_me')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_options_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('qapp_delete_temp_delete_me')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('qapp_delete_confirm')), findsOneWidget);
    expect(find.byKey(const Key('qapp_delete_cancel')), findsOneWidget);

    // Cancel keeps the package intact
    await tester.tap(find.byKey(const Key('qapp_delete_cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('qapp_card_temp_delete_me')), findsOneWidget);

    // Confirm permanently deletes the package
    await tester.longPress(find.byKey(const Key('qapp_card_temp_delete_me')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('qapp_delete_temp_delete_me')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('qapp_delete_confirm')));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.byKey(const Key('qapp_card_temp_delete_me')).evaluate().isEmpty) break;
    }
    expect(find.byKey(const Key('qapp_card_temp_delete_me')), findsNothing);

    // Also verify deleting a seeded app (quds_orbital_3d) does NOT re-seed it on reload!
    final beforeList = await tester.runAsync(loadInstalledQapps);
    final orbital = beforeList!.where((a) => a.info.manifest.id == 'quds_orbital_3d').toList();
    if (orbital.isNotEmpty) {
      await tester.runAsync(() => removeInstalledQapp(orbital.first));
      final afterList = await tester.runAsync(loadInstalledQapps);
      expect(afterList!.any((a) => a.info.manifest.id == 'quds_orbital_3d'), isFalse);
      // Restore clean state for any subsequent test runs by removing sentinel
      final sentinel = File('${File(orbital.first.filePath).parent.path}/.seeded_v2');
      if (sentinel.existsSync()) sentinel.deleteSync();
    }
  });

  testWidgets(
      'Radiant Light-Mode Scientific Calculator v2.0 (quds_prism_calc.qapp with bundled pub.dev quds_formula_parser) runs calc, 2D & 3D graphing on Mobile & Desktop',
      (tester) async {
    final calcFile = File(
      '/home/antigravity/MohammedAsaadAsaad/quds_examples/qapp_packages/quds_prism_calc/dist/quds_prism_calc.qapp',
    );
    if (!calcFile.existsSync()) return;

    final raw = calcFile.readAsBytesSync();
    final decoded = QappCodec.decode(raw, enforceRuntime: hostRuntimeInfo());
    final ws = decoded.package.toWorkspace();
    expect(
      ws.files.keys,
      contains('packages/quds_formula_parser/lib/quds_formula_parser.quds'),
    );
    final tmpWork = Directory.systemTemp.createTempSync('quds_calc_widget_');
    addTearDown(() {
      if (tmpWork.existsSync()) tmpWork.deleteSync(recursive: true);
    });

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: QudsUiAppPage(
          title: 'آلة قدس العلمية',
          accentColor: const Color(0xFF2563EB),
          workspace: ws,
          workDirPath: tmpWork.path,
          isArabic: true,
        ),
      ),
    );
    for (var i = 0; i < 120; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.byKey(const ValueKey('calc_key_7')).evaluate().isNotEmpty) break;
    }
    expect(find.byKey(const ValueKey('calc_key_7')), findsOneWidget);
    // Verify Light Theme applied even inside Dark parent MaterialApp!
    expect(
      Theme.of(tester.element(find.byKey(const ValueKey('calc_key_7'))))
          .brightness,
      Brightness.light,
    );
    expect(find.byKey(const Key('quds_ui_back_btn')), findsNothing);

    // Evaluate 7 * 8 = 56 via bundled pub.dev quds_formula_parser
    for (final step in [
      ('calc_key_7', '7'),
      ('calc_key_mul', '7*'),
      ('calc_key_8', '7*8'),
      ('calc_key_eval', '56'),
    ]) {
      await tester.ensureVisible(find.byKey(ValueKey(step.$1)));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(step.$1)));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        if (find.text(step.$2).evaluate().isNotEmpty) break;
      }
      expect(find.text(step.$2), findsWidgets,
          reason: 'After tapping ${step.$1}');
    }

    // Switch to 2D Multi-Function Graphing tab -> QudsInteractiveCanvasWidget
    await tester.tap(find.byKey(const ValueKey('calc_nav_mobile_graph2d')));
    for (var i = 0; i < 80; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.byType(QudsInteractiveCanvasWidget).evaluate().isNotEmpty) break;
    }
    expect(find.byType(QudsInteractiveCanvasWidget), findsOneWidget);
    expect(find.text('f1: Sin(x)'), findsOneWidget);
    expect(find.text('f2: Cos(x) * 0.8'), findsOneWidget);

    // Switch to 3D Multi-Surface Graphing tab -> QudsInteractiveViewport3DWidget
    await tester.tap(find.byKey(const ValueKey('calc_nav_mobile_graph3d')));
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.byType(QudsInteractiveViewport3DWidget).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byType(QudsInteractiveViewport3DWidget), findsOneWidget);
    expect(find.text('z1: Sin(Sqrt(x^2 + y^2)) * 2'), findsOneWidget);
    expect(find.text('z2: 0.14 * (x^2 - y^2)'), findsOneWidget);

    // Switch to Desktop (1280x800) & navigate to Units screen
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.byKey(const ValueKey('calc_nav_desktop_units'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const ValueKey('calc_nav_desktop_units')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calc_nav_desktop_units')));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.text('محوّل الوحدات العلمي').evaluate().isNotEmpty) break;
    }
    expect(find.text('محوّل الوحدات العلمي'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 220)),
    );
    await tester.pump();
  });

  testWidgets('Installing a .qapp shows Pre-Install Review Dialog with publisher & details before committing install',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final kp = generateEd25519KeyPair();
    final pkg = QappPackage.build(
      manifest: const QudsAppManifest(
        id: 'review_gate_demo',
        name: 'Review Gate App',
        nameAr: 'تطبيق اختبار المعاينة',
        version: '2.4.0',
        author: 'Al-Quds Verified Publisher',
        description: 'Sample package verifying pre-install review screen',
        descriptionAr: 'حزمة اختبار للتحقق من شاشة المعاينة قبل التثبيت',
        requiredCapabilities: ['quds:math@1', 'quds:storage@1'],
      ),
      files: const {'main.quds': 'x = 42\n'},
    );
    final b64 = 'QAPP_B64:${base64Encode(QappCodec.encode(pkg, signingSeed: kp.seed))}';

    await tester.pumpWidget(QudsPlayerApp());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      if (find.byKey(const Key('qapp_card_quds_mini_flight')).evaluate().isNotEmpty) break;
    }
    await tester.pump();

    // 1. Open Paste dialog, enter QAPP_B64, and tap Inspect Package -> MUST open Review Dialog, NOT install yet!
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.tap(find.byKey(const Key('player_paste_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('player_import_field')), b64);
    await tester.tap(find.byKey(const Key('player_import_confirm')));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.byKey(const Key('qapp_preinstall_dialog')).evaluate().isNotEmpty) break;
    }

    expect(find.byKey(const Key('qapp_preinstall_dialog')), findsOneWidget);
    expect(find.textContaining('تطبيق اختبار المعاينة'), findsWidgets);
    expect(find.textContaining('Al-Quds Verified Publisher'), findsOneWidget);
    expect(find.textContaining('quds:storage@1'), findsOneWidget);
    expect(find.textContaining('Ed25519'), findsWidgets);

    // 2. Cancel MUST leave the app uninstalled!
    await tester.tap(find.byKey(const Key('qapp_preinstall_cancel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('qapp_card_review_gate_demo')), findsNothing);

    // 3. Re-open Review Dialog and tap Confirm Install -> installs cleanly!
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.tap(find.byKey(const Key('player_paste_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('player_import_field')), b64);
    await tester.tap(find.byKey(const Key('player_import_confirm')));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.byKey(const Key('qapp_preinstall_confirm')).evaluate().isNotEmpty) break;
    }
    await tester.tap(find.byKey(const Key('qapp_preinstall_confirm')));
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.byKey(const Key('qapp_card_review_gate_demo')).evaluate().isNotEmpty) break;
    }
    expect(find.byKey(const Key('qapp_card_review_gate_demo')), findsOneWidget);

    // Clean up test package
    final list = await tester.runAsync(loadInstalledQapps);
    for (final a in list!) {
      if (a.info.manifest.id == 'review_gate_demo') {
        await tester.runAsync(() => removeInstalledQapp(a));
      }
    }
  });

  testWidgets('Pre-Install Review detects upgrade/same/downgrade versions and terminates running app on update',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String makeB64(String ver) {
      final pkg = QappPackage.build(
        manifest: QudsAppManifest(
          id: 'ver_lifecycle_app',
          name: 'Version Test App',
          nameAr: 'تطبيق اختبار الإصدارات',
          version: ver,
          author: 'Quds QA Team',
        ),
        files: const {'main.quds': 'x = 1\n'},
      );
      return 'QAPP_B64:${base64Encode(QappCodec.encode(pkg))}';
    }

    // Install baseline v2.0.0
    final installedV2 = await tester.runAsync(() => installQappFromInput(makeB64('2.0.0')));
    expect(installedV2, isNotNull);
    addTearDown(() async {
      await QappProcessRegistry.terminateApp('ver_lifecycle_app', reason: 'cleanup');
      final f = File(installedV2!.filePath);
      if (f.existsSync()) f.deleteSync();
      final w = Directory(installedV2.workDirPath);
      if (w.existsSync()) w.deleteSync(recursive: true);
    });

    // Verify SemVer relation directly for same (2.0.0), upgrade (3.1.0), and downgrade (1.5.0)
    final pSame = await tester.runAsync(() => inspectQappForInstall(makeB64('2.0.0')));
    expect(pSame!.versionRelation, 'same');
    final pUp = await tester.runAsync(() => inspectQappForInstall(makeB64('3.1.0')));
    expect(pUp!.versionRelation, 'upgrade');
    final pDown = await tester.runAsync(() => inspectQappForInstall(makeB64('1.5.0')));
    expect(pDown!.versionRelation, 'downgrade');

    // Start a live isolated worker for ver_lifecycle_app to simulate it currently running!
    final ws = QudsWorkspace(name: 'ver_lifecycle_app', entryPoint: 'main.quds');
    ws.writeFile('main.quds', 'x = 1\n');
    final tmpWork = Directory.systemTemp.createTempSync('quds_upd_run_');
    addTearDown(() {
      if (tmpWork.existsSync()) tmpWork.deleteSync(recursive: true);
    });
    final liveRunner = await tester.runAsync(
      () => QappIsolatedRunner.spawn(workspace: ws, workDirPath: tmpWork.path),
    );
    expect(QappProcessRegistry.isRunning('ver_lifecycle_app'), isTrue);

    await tester.pumpWidget(QudsPlayerApp());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      if (find.byKey(const Key('qapp_card_ver_lifecycle_app')).evaluate().isNotEmpty) break;
    }

    // Inspect v1.5.0 (downgrade) -> MUST show older-version warning + running-app banner!
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.tap(find.byKey(const Key('player_paste_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.enterText(find.byKey(const Key('player_import_field')), makeB64('1.5.0'));
    await tester.tap(find.byKey(const Key('player_import_confirm')));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.byKey(const Key('qapp_preinstall_version_banner')).evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('أقدم من المثبّت حالياً'), findsOneWidget);
    expect(find.byKey(const Key('qapp_preinstall_running_banner')), findsOneWidget);
    await tester.tap(find.byKey(const Key('qapp_preinstall_cancel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Inspect v3.1.0 (upgrade) -> MUST show upgrade banner & terminate running app on confirm!
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.tap(find.byKey(const Key('player_paste_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.enterText(find.byKey(const Key('player_import_field')), makeB64('3.1.0'));
    await tester.tap(find.byKey(const Key('player_import_confirm')));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.byKey(const Key('qapp_preinstall_version_banner')).evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('ترقية إصدار'), findsOneWidget);
    expect(find.byKey(const Key('qapp_preinstall_running_banner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('qapp_preinstall_confirm')));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
      if (!QappProcessRegistry.isRunning('ver_lifecycle_app') &&
          find.textContaining('v3.1.0').evaluate().isNotEmpty) {
        break;
      }
    }

    // Running instance MUST be terminated cleanly with lifecycleState == destroyed!
    expect(QappProcessRegistry.isRunning('ver_lifecycle_app'), isFalse);
    expect(liveRunner!.lifecycleState, QappLifecycleState.destroyed);

    // Long-press the upgraded icon to verify v3.1.0 appears in Package Options Card
    await tester.longPress(find.byKey(const Key('qapp_card_ver_lifecycle_app')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_options_sheet')), findsOneWidget);
    expect(find.text('v3.1.0'), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('qapp_options_sheet')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Clean up test app
    final all = await tester.runAsync(loadInstalledQapps);
    for (final a in all!) {
      if (a.info.manifest.id == 'ver_lifecycle_app') {
        expect(a.info.manifest.version, '3.1.0');
        await tester.runAsync(() => removeInstalledQapp(a));
      }
    }
  });

  testWidgets('Quds Player v1.3 desktop controls: Search, Favorites, Sort, Theme, Icon Size, WorkDir Browser, Clear Data, Logs & Task Manager',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() async {
      await tester.runAsync(() => savePlayerSettings(QudsPlayerSettings()));
    });

    // Seed a sample file inside quds_mini_flight's workDir to test stats/browser/clear-data
    final apps = await tester.runAsync(loadInstalledQapps);
    final flight = apps!.firstWhere((a) => a.info.manifest.id == 'quds_mini_flight');
    final sampleNote = File('${flight.workDirPath}/note.txt');
    sampleNote.writeAsStringSync('Hello from Quds WorkDir!');
    QappRuntimeLogStore.record(
      'quds_mini_flight',
      level: 'lifecycle',
      message: 'create (boot)',
      workDirPath: flight.workDirPath,
    );

    // Spawn a mock running app so Task Manager shows 1 active process
    final ws = QudsWorkspace(name: 'quds_mini_flight', entryPoint: 'main.quds');
    ws.writeFile('main.quds', 'x = 1\n');
    final liveRunner = await tester.runAsync(
      () => QappIsolatedRunner.spawn(workspace: ws, workDirPath: flight.workDirPath),
    );
    expect(QappProcessRegistry.totalRunningCount(), greaterThanOrEqualTo(1));

    await tester.pumpWidget(QudsPlayerApp());
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      if (find.byKey(const Key('qapp_card_quds_mini_flight')).evaluate().isNotEmpty) break;
    }

    // 1. Search filters desktop icons immediately
    await tester.enterText(find.byKey(const Key('player_search_field')), 'prism');
    await tester.pump();
    expect(find.byKey(const Key('qapp_card_quds_prism_optics')), findsOneWidget);
    expect(find.byKey(const Key('qapp_card_quds_mini_flight')), findsNothing);
    await tester.enterText(find.byKey(const Key('player_search_field')), '');
    await tester.pump();
    expect(find.byKey(const Key('qapp_card_quds_mini_flight')), findsOneWidget);

    // 2. Toggle Light Theme + Icon Size (via Control Center) + Sort A-Z (via Filters panel)
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('player_theme_toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const Key('player_menu_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('player_icon_size_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const Key('player_filters_btn')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('player_sort_alpha')));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    final saved = await tester.runAsync(loadPlayerSettings);
    expect(saved!.isDark, isFalse);
    expect(saved.iconSize, 'large');
    expect(saved.sortBy, 'alpha');

    // 3. Long-press quds_mini_flight -> Favorite + Capability switch + WorkDir Browser + Runtime Logs
    await tester.longPress(find.byKey(const Key('qapp_card_quds_mini_flight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_options_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('qapp_fav_quds_mini_flight')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('qapp_workdir_quds_mini_flight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_workdir_sheet')), findsOneWidget);
    expect(find.text('note.txt'), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('qapp_workdir_sheet')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Open Runtime Log Sheet
    await tester.longPress(find.byKey(const Key('qapp_card_quds_mini_flight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('qapp_logs_quds_mini_flight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_runtime_log_sheet')), findsOneWidget);
    expect(find.textContaining('create (boot)'), findsWidgets);
    Navigator.of(tester.element(find.byKey(const Key('qapp_runtime_log_sheet')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // 4. Task Manager stops running process cleanly
    await tester.tap(find.byKey(const Key('player_tasks_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('qapp_task_manager_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('task_manager_stop_all')));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (!QappProcessRegistry.isRunning('quds_mini_flight')) break;
    }
    expect(QappProcessRegistry.isRunning('quds_mini_flight'), isFalse);
    expect(liveRunner!.lifecycleState, QappLifecycleState.destroyed);
    Navigator.of(tester.element(find.byKey(const Key('qapp_task_manager_sheet')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // 5. Clear App Data erases note.txt while keeping quds_mini_flight installed
    expect(sampleNote.existsSync(), isTrue);
    final cleared = clearAppWorkDirData(flight.workDirPath);
    expect(cleared, greaterThanOrEqualTo(1));
    expect(sampleNote.existsSync(), isFalse);
    expect(File(flight.filePath).existsSync(), isTrue);
  });

  test('Batch ZIP extraction reads real .qapp catalog & Capability Enforcement blocks denied storage/workdir at runtime',
      () async {
    // 1. Verify Pure-Dart ZIP extractor unpacks the real 121-package ZIP catalog if present
    final catalogZip = File(
      '/home/antigravity/MohammedAsaadAsaad/quds_examples/qapp_packages/quds_all_121_packages.zip',
    );
    if (catalogZip.existsSync()) {
      final entries = extractQappEntriesFromZipBytes(catalogZip.readAsBytesSync());
      expect(entries.length, greaterThanOrEqualTo(100));
      final firstInfo = QappCodec.inspect(entries.first);
      expect(firstInfo.manifest.id, isNotEmpty);
    }

    // 2. Verify Capability Enforcement blocks quds:storage and quds:workdir when user disables them!
    final tmpWork = Directory.systemTemp.createTempSync('quds_cap_enforce_');
    addTearDown(() {
      if (tmpWork.existsSync()) tmpWork.deleteSync(recursive: true);
    });

    final storageWs = QudsWorkspace(name: 'cap_test_storage', entryPoint: 'main.quds');
    storageWs.writeFile(
      'main.quds',
      'use quds:storage as storage\n'
      'render(state: dynamic) -> String:\n'
      '  storage.set("k", "v")\n'
      '  return "ok"\n',
    );
    final runnerStorageDenied = await QappIsolatedRunner.spawn(
      workspace: storageWs,
      workDirPath: tmpWork.path,
      deniedCapabilities: const {'storage'},
    );
    final storageResp = await runnerStorageDenied.render({});
    expect(storageResp.ok, isFalse);
    expect(storageResp.error, contains('Permission denied'));
    await runnerStorageDenied.dispose();

    final wdWs = QudsWorkspace(name: 'cap_test_workdir', entryPoint: 'main.quds');
    wdWs.writeFile(
      'main.quds',
      'use quds:workdir as wd\n'
      'render(state: dynamic) -> String:\n'
      '  wd.writeText("secret.txt", "blocked")\n'
      '  return "ok"\n',
    );
    final runnerWdDenied = await QappIsolatedRunner.spawn(
      workspace: wdWs,
      workDirPath: tmpWork.path,
      deniedCapabilities: const {'workdir'},
    );
    final wdResp = await runnerWdDenied.render({});
    expect(wdResp.ok, isFalse);
    expect(wdResp.error, contains('Permission denied'));
    expect(File('${tmpWork.path}/secret.txt').existsSync(), isFalse);
    await runnerWdDenied.dispose();
  });

  testWidgets('Regression: ai_agent_sandbox.qapp (host:ai_tools) runs cleanly & QudsStandaloneAppPage stops all audio immediately on Back',
      (tester) async {
    // 1. Verify ai_agent_sandbox.qapp runs inside QudsStandaloneAppPage with ZERO Unknown import errors!
    final aiFile = File(
      '/home/antigravity/MohammedAsaadAsaad/quds_examples/qapp_packages/catalog/apps/ai_agent_sandbox.qapp',
    );
    if (aiFile.existsSync()) {
      final decoded = QappCodec.decode(
        aiFile.readAsBytesSync(),
        enforceRuntime: hostRuntimeInfo(),
      );
      final ws = decoded.package.toWorkspace();
      await tester.pumpWidget(
        MaterialApp(
          home: QudsStandaloneAppPage(
            title: 'AI Sandbox',
            isArabic: true,
            isDark: true,
            workspace: ws,
            showTopBar: false,
          ),
        ),
      );
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(find.textContaining('Unknown import'), findsNothing);
      expect(find.textContaining('E900'), findsNothing);
    }

    // 2. Verify pushing a continuous-audio .qapp and pressing Back stops all audio IMMEDIATELY on deactivate/dispose!
    final audioWs = QudsWorkspace(name: 'hum_exit_test', entryPoint: 'main.quds');
    audioWs.writeFile(
      'main.quds',
      'use quds:viz as viz\n'
      'use quds:audio as audio\n'
      'clk = viz.animate(fps: 60)\n'
      'audio.hum("engine", freq: 180.0, volume: 0.4, wave: "saw", active: true)\n'
      'sc = viz.scene(title: "Audio Test", bounds: [-2.0, 2.0, -2.0, 2.0])\n'
      'sc.circle("c", [0.0, 0.0], 1.0)\n'
      'sc.render()\n',
    );
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: const Scaffold(body: Center(child: Text('HOME_SCREEN'))),
      ),
    );
    navKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => QudsStandaloneAppPage(
          title: 'Hum Test',
          isArabic: true,
          isDark: true,
          workspace: audioWs,
          showTopBar: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final genBeforePop = QudsAudioEngine.instance.stopGeneration;

    // Press Back -> MUST immediately increment stopGeneration & silence all hums!
    navKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('HOME_SCREEN'), findsOneWidget);
    expect(QudsAudioEngine.instance.stopGeneration, greaterThan(genBeforePop));
    expect(QudsAudioEngine.instance.activeHumCount, 0);
  });

  test(
      'QudsPlayerSettings supports infinitely nested folders, cycle safety, recursive up-to-4 preview cap, safe deletion & manifest+custom tags',
      () {
    final s = QudsPlayerSettings();
    final rootTools = s.createFolder('الأدوات', null, '#38BDF8');
    final subMath = s.createFolder('الرياضيات', rootTools.id, '#14B8A6');
    final sub3d = s.createFolder('رسوم 3D', subMath.id, '#8B5CF6');

    // Breadcrumbs trace root -> الأدوات -> الرياضيات -> رسوم 3D
    final crumbs = s.folderBreadcrumbs(sub3d.id);
    expect(crumbs.map((f) => f.name).toList(), ['الأدوات', 'الرياضيات', 'رسوم 3D']);

    // Cycle safety: cannot move parent into its own descendant or itself!
    expect(s.moveFolder(rootTools.id, sub3d.id), isFalse);
    expect(s.moveFolder(rootTools.id, rootTools.id), isFalse);

    // Put 2 apps in rootTools, 2 in subMath, 2 in sub3d (6 apps total in subtree)
    final allApps = ['a1', 'a2', 'a3', 'a4', 'a5', 'a6'];
    s.moveAppToFolder('a1', rootTools.id);
    s.moveAppToFolder('a2', rootTools.id);
    s.moveAppToFolder('a3', subMath.id);
    s.moveAppToFolder('a4', subMath.id);
    s.moveAppToFolder('a5', sub3d.id);
    s.moveAppToFolder('a6', sub3d.id);

    // Preview MUST cap at 4 icons max, gathering recursively via BFS!
    final preview4 = s.collectPreviewAppIds(rootTools.id, allApps, 4);
    expect(preview4.length, 4);
    expect(preview4, equals(['a1', 'a2', 'a3', 'a4']));
    expect(s.countAppsRecursive(rootTools.id, allApps), 6);

    // Even a parent folder with ONLY subfolders still previews up to 4 icons from children
    final emptyParent = s.createFolder('الحاوية', null, '#14B8A6');
    final leafSub = s.createFolder('فرعي', emptyParent.id, '#14B8A6');
    s.moveAppToFolder('a6', leafSub.id);
    expect(s.collectPreviewAppIds(emptyParent.id, allApps, 4), equals(['a6']));

    // Deleting a middle folder promotes its child apps AND child subfolders safely up to parent!
    s.deleteFolder(subMath.id);
    expect(s.findFolder(subMath.id), isNull);
    expect(s.findFolder(sub3d.id)?.parentId, rootTools.id);
    expect(s.folderOfApp('a3'), rootTools.id);
    expect(s.folderOfApp('a4'), rootTools.id);
    expect(s.folderOfApp('a5'), sub3d.id);

    // Tags: manifest tags + custom tags + removal (even hiding a manifest tag)
    final manifestTags = ['رياضيات', '3D'];
    expect(s.effectiveTagsFor('a1', manifestTags), equals(['رياضيات', '3D']));
    s.addCustomTags('a1', '#مفضّل، أدوات , 3d');
    expect(s.effectiveTagsFor('a1', manifestTags), equals(['رياضيات', '3D', 'مفضّل', 'أدوات']));
    expect(s.appHasTag('a1', manifestTags, '3d'), isTrue);
    s.removeTag('a1', 'رياضيات', manifestTags);
    expect(s.effectiveTagsFor('a1', manifestTags), equals(['3D', 'مفضّل', 'أدوات']));
  });

  testWidgets(
      'QudsPlayerApp v1.4.0 creates nested folders, renders up-to-4 icon folder preview, navigates breadcrumbs, and filters by #tags',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = QudsPlayerSettings();
    final fMain = settings.createFolder('مجلد العلوم', null, '#38BDF8');
    final fSub = settings.createFolder('مختبرات فرعية', fMain.id, '#8B5CF6');
    settings.moveAppToFolder('quds_prism_optics', fMain.id);
    settings.moveAppToFolder('quds_orbital_3d', fSub.id);
    settings.addCustomTags('quds_mini_flight', 'ممتع, 2D');

    await tester.pumpWidget(
      MaterialApp(
        home: QudsPlayerHomePage(
          isArabic: true,
          isDark: true,
          settings: settings,
          onToggleLanguage: () {},
          onToggleTheme: () {},
          onSettingsChanged: () {},
        ),
      ),
    );

    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      if (find.byKey(Key('qapp_folder_${fMain.id}')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump();

    // 1. Root desktop shows folder tile with preview box (and hides apps that live inside folders!)
    expect(find.byKey(Key('qapp_folder_${fMain.id}')), findsOneWidget);
    expect(find.byKey(Key('qapp_folder_preview_${fMain.id}')), findsOneWidget);
    expect(find.byKey(const Key('qapp_card_quds_prism_optics')), findsNothing);
    expect(find.byKey(const Key('qapp_card_quds_mini_flight')), findsOneWidget);

    // 2. Tap folder -> enters folder, displays breadcrumb bar, shows direct app AND nested subfolder!
    await tester.tap(find.byKey(Key('qapp_folder_${fMain.id}')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('player_crumb_root')), findsOneWidget);
    expect(find.byKey(Key('qapp_folder_${fSub.id}')), findsOneWidget);
    expect(find.byKey(const Key('qapp_card_quds_prism_optics')), findsOneWidget);

    // 3. Tap nested subfolder -> navigates deeper & shows quds_orbital_3d!
    await tester.tap(find.byKey(Key('qapp_folder_${fSub.id}')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('qapp_card_quds_orbital_3d')), findsOneWidget);
    expect(find.byKey(Key('player_crumb_${fSub.id}')), findsOneWidget);

    // 4. Tap Root breadcrumb -> returns to top-level Home!
    await tester.tap(find.byKey(const Key('player_crumb_root')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(Key('qapp_folder_${fMain.id}')), findsOneWidget);

    // 5. Expand Filters panel & filter by custom tag "#ممتع" -> finds quds_mini_flight cleanly!
    await tester.tap(find.byKey(const Key('player_filters_btn')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const Key('player_tag_ممتع')), findsOneWidget);
    await tester.tap(find.byKey(const Key('player_tag_ممتع')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('qapp_card_quds_mini_flight')), findsOneWidget);
    expect(find.byKey(const Key('qapp_card_quds_orbital_3d')), findsNothing);
  });
}
