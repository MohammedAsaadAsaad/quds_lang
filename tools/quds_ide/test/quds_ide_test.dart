// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:quds/web_server.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';
import 'package:quds_control/quds_control.dart';
import '../.dart_tool/quds/out/lib/ide_project_manager.dart';
import '../.dart_tool/quds/out/lib/main.dart';

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Quds IDE v2.0 creates real disk projects across ALL 9 templates (Standard, 2D/3D Games, Web & API) with ZERO editor errors',
      () async {
    final appKinds = const [
      'sdui_app',
      'canvas_3d_app',
      'ui_app',
      'core_cli',
      'arcade_2d',
      'world_3d',
    ];
    for (final kind in appKinds) {
      final dir = await createDiskProject('test_$kind', 'Test $kind', kind);
      final ws = loadDiskWorkspace(dir.path);
      expect(ws.files.containsKey('main.quds'), isTrue, reason: kind);
      expect(ws.files.containsKey('lib/logic.quds'), isTrue, reason: kind);
      expect(ws.files.containsKey('quds_app.json'), isTrue, reason: kind);

      final engine = QudsEditorEngine(workspace: ws);
      for (final e in ws.files.entries) {
        if (!e.key.endsWith('.quds')) continue;
        final res = engine.analyze(e.value, file: e.key);
        final errors = res.diagnostics
            .where((d) => d.severity == QudsDiagnosticSeverity.error)
            .toList();
        expect(
          errors,
          isEmpty,
          reason: '$kind/${e.key} has errors: ${errors.map((x) => x.message)}',
        );
      }

      // Export executable .qapp with embedded PNG icon + OS icons
      final qappRes = await exportProjectAsQapp(
        dir.path,
        ws,
        '1.2.0',
        kind == 'core_cli' ? 'core' : 'ui',
        false,
        QudsAppManifest.allPlatforms,
        null,
      );
      expect(qappRes.format, 'qapp');
      expect(qappRes.hasIcon, isTrue);
      expect(File(qappRes.filePath).existsSync(), isTrue);
      expect(File('${dir.path}/dist/${ws.name}.ico').existsSync(), isTrue);
      expect(File('${dir.path}/dist/${ws.name}.icns').existsSync(), isTrue);
      expect(
        File('${dir.path}/dist/quds-${ws.name}.desktop').existsSync(),
        isTrue,
      );

      final decodedQapp = QappCodec.decode(
        File(qappRes.filePath).readAsBytesSync(),
        enforceRuntime: QudsRuntimeInfo.currentPlayer,
      );
      expect(decodedQapp.isSigned, isTrue);
      expect(decodedQapp.signatureVerified, isTrue);

      // Export editable .qpkg source bundle
      final qpkgRes = await exportProjectAsQpkg(dir.path, ws, '1.2.0');
      expect(qpkgRes.format, 'qpkg');
      expect(File(qpkgRes.filePath).existsSync(), isTrue);
      final decodedQpkg = QpkgCodec.decode(
        File(qpkgRes.filePath).readAsBytesSync(),
      );
      expect(decodedQpkg.signatureVerified, isTrue);
      expect(
        decodedQpkg.package.bundle.files.containsKey('lib/logic.quds'),
        isTrue,
      );

      dir.deleteSync(recursive: true);
    }

    // Verify all 3 Web templates scaffold real Quds Web projects and boot live QudsHttpServer
    for (final webKind in const ['web_site', 'web_api', 'web_portal']) {
      final dir = await createDiskProject('test_$webKind', 'Test $webKind', webKind);
      final ws = loadDiskWorkspace(dir.path);
      expect(isWebProjectDir(dir.path, ws), isTrue, reason: webKind);
      expect(ws.files.containsKey('quds_web.yaml'), isTrue, reason: webKind);

      final srv = QudsHttpServer(
        rootDir: dir.path,
        host: '127.0.0.1',
        port: 0,
        logRequests: false,
        runStartupOnBoot: true,
      );
      await srv.start();
      try {
        await HttpOverrides.runWithHttpOverrides(() async {
          final client = HttpClient();
          final probePath = webKind == 'web_api' ? '/health' : '/';
          final req = await client.getUrl(Uri.parse('http://127.0.0.1:${srv.port}$probePath'));
          final resp = await req.close();
          expect(resp.statusCode, inInclusiveRange(200, 399), reason: webKind);
          await resp.drain<void>();
          client.close();
        }, _RealHttpOverrides());
      } finally {
        await srv.close(force: true);
      }
      dir.deleteSync(recursive: true);
    }
  });

  test('Quds IDE manages pub.dev dependencies cleanly inside quds_app.json', () async {
    final dir = await createDiskProject('pub_dep_demo', 'Pub Dep Demo', 'canvas_3d_app');
    final ws = loadDiskWorkspace(dir.path);
    expect(readProjectDependencies(ws), isEmpty);

    addProjectDependency(dir.path, ws, 'quds_formula_parser', '^0.2.0');
    addProjectDependency(dir.path, ws, 'collection', '^1.18.0');

    final deps = readProjectDependencies(ws);
    expect(deps['quds_formula_parser'], '^0.2.0');
    expect(deps['collection'], '^1.18.0');

    // Re-load from disk to confirm persistence
    final reloaded = loadDiskWorkspace(dir.path);
    expect(readProjectDependencies(reloaded)['quds_formula_parser'], '^0.2.0');

    removeProjectDependency(dir.path, reloaded, 'collection');
    expect(readProjectDependencies(reloaded).containsKey('collection'), isFalse);
    expect(readProjectDependencies(reloaded).containsKey('quds_formula_parser'), isTrue);

    dir.deleteSync(recursive: true);
  });

  testWidgets(
      'QudsIdeApp renders workbench, 9-template wizard, pub.dev tab, integrated Quds Web Control & pack sheet',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(QudsIdeApp());
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      if (find.byKey(const Key('ide_mode_web_control')).evaluate().isNotEmpty &&
          find.byKey(const Key('ide_run_btn')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump();

    expect(find.byKey(const Key('ide_mode_code')), findsOneWidget);
    expect(find.byKey(const Key('ide_mode_web_control')), findsOneWidget);
    expect(find.byKey(const Key('ide_new_proj_btn')), findsOneWidget);
    expect(find.byKey(const Key('ide_run_btn')), findsOneWidget);
    expect(find.byKey(const Key('ide_pack_btn')), findsOneWidget);

    // 1. Open Multi-Template New Project Dialog and verify all 9 templates exist
    await tester.tap(find.byKey(const Key('ide_new_proj_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    for (final tplId in const [
      'sdui_app',
      'canvas_3d_app',
      'ui_app',
      'core_cli',
      'arcade_2d',
      'world_3d',
      'web_site',
      'web_api',
      'web_portal',
    ]) {
      expect(find.byKey(Key('ide_tpl_$tplId')), findsOneWidget, reason: tplId);
    }
    // Close dialog
    Navigator.of(tester.element(find.byKey(const Key('ide_new_proj_confirm')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 2. Open Pack & Export sheet and verify platform chips
    await tester.tap(find.byKey(const Key('ide_pack_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('ide_plat_windows')), findsOneWidget);
    expect(find.byKey(const Key('ide_plat_linux')), findsOneWidget);
    expect(find.byKey(const Key('ide_plat_android')), findsOneWidget);
    expect(find.byKey(const Key('ide_export_qapp_btn')), findsOneWidget);
    expect(find.byKey(const Key('ide_export_qpkg_btn')), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('ide_export_qapp_btn')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 3. Switch to Integrated Quds Web Control plane inside Quds IDE!
    await tester.tap(find.byKey(const Key('ide_mode_web_control')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(QudsControlHome), findsOneWidget);

    // Switch back to Code IDE
    await tester.tap(find.byKey(const Key('ide_mode_code')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('canvas_3d_app template runs in QappIsolatedRunner and renders live 2D canvas & 3D viewport',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tree = await tester.runAsync(() async {
      final dir = await createDiskProject('preview_canvas_test', 'Preview Test', 'canvas_3d_app');
      try {
        final ws = loadDiskWorkspace(dir.path);
        final runner = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: '${dir.path}/.preview_data',
          initialState: {'ar': true},
        );
        try {
          final resp = await runner.render({'ar': true});
          expect(resp.ok, isTrue, reason: resp.error);
          expect(resp.uiTree, isNotNull);
          final next = await runner.dispatchAction('freq_up', {'ar': true}, const {});
          expect(next.ok, isTrue, reason: next.error);
          return next.uiTree ?? resp.uiTree;
        } finally {
          await runner.dispose();
        }
      } finally {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      }
    });

    expect(tree, isNotNull);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => QudsSduiRenderer.fromHandler(
              onAction: (_, __) async {},
            ).render(ctx, tree!),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(QudsInteractiveCanvasWidget), findsOneWidget);
    expect(find.byType(QudsInteractiveViewport3DWidget), findsOneWidget);
  });

  test('Quds IDE exports platform-restricted (Windows-only) & tagged .qapp manifest accurately', () async {
    final dir = await createDiskProject('win_only_demo', 'Windows Utility', 'core_cli');
    final ws = loadDiskWorkspace(dir.path);
    final res = await exportProjectAsQapp(
      dir.path,
      ws,
      '1.2.0',
      'core',
      false,
      const ['windows'],
      const ['أدوات', 'CLI', 'windows'],
    );
    final bytes = File(res.filePath).readAsBytesSync();
    final info = QappCodec.inspect(bytes);
    expect(info.manifest.supportedPlatforms, equals(['windows']));
    expect(info.manifest.tags, equals(['أدوات', 'CLI', 'windows']));
    expect(
      QappCodec.checkCompatibility(info.manifest, QudsRuntimeInfo.currentPlayer.withPlatform('windows')).compatible,
      isTrue,
    );
    expect(
      QappCodec.checkCompatibility(info.manifest, QudsRuntimeInfo.currentPlayer.withPlatform('android')).unsupportedPlatform,
      isTrue,
    );
    dir.deleteSync(recursive: true);
  });
}
