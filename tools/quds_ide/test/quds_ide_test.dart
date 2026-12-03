// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import '../.dart_tool/quds/out/lib/ide_project_manager.dart';
import '../.dart_tool/quds/out/lib/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Quds IDE creates real disk projects across all 4 templates with ZERO editor errors and exports signed .qapp (with OS icons) & editable .qpkg',
      () async {
    for (final kind in const ['ui_app', 'arcade_2d', 'world_3d', 'core_cli']) {
      final dir = await createDiskProject('test_$kind', 'Test $kind', kind);
      final ws = loadDiskWorkspace(dir.path);
      expect(ws.files.containsKey('main.quds'), isTrue);
      expect(ws.files.containsKey('lib/logic.quds'), isTrue);
      expect(ws.files.containsKey('quds_app.json'), isTrue);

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

      // Export executable .qapp with embedded PNG icon + Windows .ico + macOS .icns + Linux .desktop
      final qappRes = await exportProjectAsQapp(
        dir.path,
        ws,
        '1.2.0',
        kind == 'core_cli' ? 'core' : 'ui',
        false,
        QudsAppManifest.allPlatforms,
      );
      expect(qappRes.format, 'qapp');
      expect(qappRes.hasIcon, isTrue);
      expect(File(qappRes.filePath).existsSync(), isTrue);
      expect(File('${dir.path}/dist/${ws.name}.ico').existsSync(), isTrue);
      expect(File('${dir.path}/dist/${ws.name}.icns').existsSync(), isTrue);
      expect(File('${dir.path}/dist/quds-${ws.name}.desktop').existsSync(),
          isTrue);

      // Verify .qapp decodes cleanly on QudsRuntimeInfo.currentPlayer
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
      expect(decodedQpkg.package.bundle.files.containsKey('lib/logic.quds'),
          isTrue);

      dir.deleteSync(recursive: true);
    }
  });

  testWidgets('QudsIdeApp renders workbench, project explorer, multi-tab editor & pack sheet cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(QudsIdeApp());
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      if (find.byKey(const Key('ide_file_main.quds')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump();

    expect(find.byKey(const Key('ide_run_btn')), findsOneWidget);
    expect(find.byKey(const Key('ide_pack_btn')), findsOneWidget);
    expect(find.byKey(const Key('ide_file_main.quds')), findsOneWidget);
    expect(find.byKey(const Key('ide_file_lib/logic.quds')), findsOneWidget);

    // Open lib/logic.quds in a second tab
    await tester.tap(find.byKey(const Key('ide_file_lib/logic.quds')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Open dual .qapp / .qpkg pack sheet & verify manifest platform selector chips
    await tester.tap(find.byKey(const Key('ide_pack_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('ide_plat_windows')), findsOneWidget);
    expect(find.byKey(const Key('ide_plat_linux')), findsOneWidget);
    expect(find.byKey(const Key('ide_plat_android')), findsOneWidget);
    expect(find.byKey(const Key('ide_export_qapp_btn')), findsOneWidget);
    expect(find.byKey(const Key('ide_export_qpkg_btn')), findsOneWidget);
  });

  test('Quds IDE exports platform-restricted (Windows-only) .qapp manifest accurately', () async {
    final dir = await createDiskProject('win_only_demo', 'Windows Utility', 'core_cli');
    final ws = loadDiskWorkspace(dir.path);
    final res = await exportProjectAsQapp(dir.path, ws, '1.2.0', 'core', false, const ['windows']);
    final bytes = File(res.filePath).readAsBytesSync();
    final info = QappCodec.inspect(bytes);
    expect(info.manifest.supportedPlatforms, equals(['windows']));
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
