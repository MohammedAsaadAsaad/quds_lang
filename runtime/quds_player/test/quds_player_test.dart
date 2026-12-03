// ignore_for_file: avoid_relative_lib_imports
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import '../.dart_tool/quds/out/lib/main.dart';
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

    // Inspect package modal
    await tester.tap(find.byKey(const Key('qapp_inspect_quds_mini_flight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Ed25519'), findsWidgets);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Toggle AR -> EN
    await tester.tap(find.byKey(const Key('player_lang_toggle')));
    await tester.pump();
    expect(find.text('Quds Player'), findsOneWidget);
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

    // Dispose cleanly before test finishes so Isolate exits gracefully
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
  });
}
