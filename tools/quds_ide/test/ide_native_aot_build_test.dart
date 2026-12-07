// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../.dart_tool/quds/out/lib/ide_native_aot_builder.dart' as aot;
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
  String filename, {
  bool clearSnacks = true,
}) async {
  if (clearSnacks) {
    final scaff = find.byType(Scaffold);
    if (scaff.evaluate().isNotEmpty) {
      ScaffoldMessenger.maybeOf(tester.element(scaff.first))?.clearSnackBars();
    }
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
  test('Native AOT toolchain detection & compatibility guards work cleanly',
      () async {
    final tc = await aot.detectIdeAotToolchain();
    expect(tc.isDesktop, isTrue);
    expect(tc.dartPath, isNotNull);
    expect(tc.canBuildExe(), isTrue);
    expect(tc.canBuildWasm(), isTrue);
    expect(tc.dartVersion, isNotEmpty);

    final tmp = Directory.systemTemp.createTempSync('quds_ide_aot_guard_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    // UI VM-only module should produce clear guidance for exe target
    final uiErr = aot.checkSourceAotCompatibility(
      'use quds:ui as ui\nrender(d: Map) -> Map = ui.page(title: "x")\n',
      tmp.path,
      'exe',
      true,
    );
    expect(uiErr, isNotNull);
    expect(uiErr, contains('quds:ui'));
    expect(uiErr, contains('.qapp'));

    // Flutter target without pubspec.yaml should produce clear guidance
    final flErr = aot.checkSourceAotCompatibility(
      'main():\n  print "hi"\n',
      tmp.path,
      'flutter_desktop',
      false,
    );
    expect(flErr, isNotNull);
    expect(flErr, contains('pubspec.yaml'));

    // Standard Quds math/console program is fully AOT compatible
    final okErr = aot.checkSourceAotCompatibility(
      'use quds:math show sqrt\nmain():\n  print sqrt(144.0)\n',
      tmp.path,
      'exe',
      false,
    );
    expect(okErr, isNull);
  });

  test(
    'End-to-end Native AOT exe + WasmGC compilation and execution from Quds IDE builder',
    () async {
      final tmp = Directory.systemTemp.createTempSync('quds_ide_aot_e2e_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      File('${tmp.path}/main.quds').writeAsStringSync('''
use quds:math show sqrt

fib(n: int) -> int:
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

main():
  print "QUDS_AOT_OK fib(10)={fib(10)} sqrt(144)={sqrt(144.0)}"
''');

      // 1) Compile real Native AOT Executable
      final exeRes = await aot.buildProjectNativeAot(
        tmp.path,
        'main.quds',
        'exe',
        false,
        true,
        'hello_quds_aot',
      );
      expect(exeRes.success, isTrue, reason: exeRes.errorMessage);
      expect(File(exeRes.outputPath).existsSync(), isTrue);
      expect(exeRes.sizeBytes, greaterThan(100000));

      // Execute the freshly compiled Native AOT binary!
      final runRes = await aot.runCompiledAotExecutable(exeRes.outputPath);
      expect(runRes.exitCode, equals(0), reason: runRes.stderrText);
      expect(
          runRes.stdoutText, contains('QUDS_AOT_OK fib(10)=55 sqrt(144)=12.0'));

      // 2) Compile real WasmGC + HTML runner
      final wasmRes = await aot.buildProjectNativeAot(
        tmp.path,
        'main.quds',
        'wasm',
        false,
        true,
        'hello_quds_wasm',
      );
      expect(wasmRes.success, isTrue, reason: wasmRes.errorMessage);
      expect(File(wasmRes.outputPath).existsSync(), isTrue);
      expect(wasmRes.sizeBytes, greaterThan(1000));
      expect(wasmRes.htmlRunnerPath, endsWith('hello_quds_wasm.html'));
      expect(File(wasmRes.htmlRunnerPath).existsSync(), isTrue);
      final html = File(wasmRes.htmlRunnerPath).readAsStringSync();
      expect(html, contains('hello_quds_wasm.wasm'));
      expect(html, contains('hello_quds_wasm.mjs'));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'Quds IDE Build Dropdown Menu & Live Native AOT Compilation Showcase',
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
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        if (find.byKey(const Key('ide_build_dropdown')).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pump(const Duration(milliseconds: 250));

      // Snapshot existing projects so we clean up our temporary test project afterwards
      final projRoot = Directory('${Directory.systemTemp.path}/QudsProjects');
      final existingProjPaths = projRoot.existsSync()
          ? projRoot.listSync().map((e) => e.path).toSet()
          : <String>{};
      addTearDown(() {
        if (projRoot.existsSync()) {
          for (final ent in projRoot.listSync()) {
            if (!existingProjPaths.contains(ent.path)) {
              try {
                ent.deleteSync(recursive: true);
              } catch (_) {}
            }
          }
        }
      });

      // Create a fresh Core CLI project (pure Quds — directly Native AOT compilable!)
      await tester.tap(find.byKey(const Key('ide_new_proj_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.byKey(const Key('ide_tpl_core_cli')));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tap(find.byKey(const Key('ide_new_proj_confirm')));
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
      }

      // Verify compact split control (no extra prominent AOT toolbar buttons)
      expect(find.byKey(const Key('ide_pack_btn')), findsOneWidget);
      expect(find.byKey(const Key('ide_build_dropdown')), findsOneWidget);
      final dropSize =
          tester.getSize(find.byKey(const Key('ide_build_dropdown')));
      expect(dropSize.height, lessThanOrEqualTo(30.0));
      expect(dropSize.width, lessThanOrEqualTo(32.0));

      // 1) Open the compact Build dropdown menu & capture Screenshot 1
      await tester.tap(find.byKey(const Key('ide_build_dropdown')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('البناء الأصلي (Native AOT)'), findsOneWidget);
      expect(find.text('ملف تنفيذي أصلي (AOT Exe)'), findsOneWidget);
      expect(find.text('حزمة ويب أسمبلي (WasmGC + HTML)'), findsOneWidget);
      expect(find.text('إعدادات البناء الأصلي وفحص الأدوات…'), findsOneWidget);
      expect(find.text('تحزيم .qapp / .qpkg لـ Quds Player…'), findsOneWidget);

      await _capture(
        tester,
        shotKey,
        'quds_ide_aot_01_build_dropdown_menu.png',
      );

      // 2) Choose "Native AOT Targets & Toolchain..." from dropdown
      await tester.tap(find.text('إعدادات البناء الأصلي وفحص الأدوات…'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
      }

      expect(find.byKey(const Key('ide_aot_build_dialog')), findsOneWidget);
      expect(find.byKey(const Key('ide_aot_target_select')), findsOneWidget);
      expect(find.byKey(const Key('ide_aot_start_build_btn')), findsOneWidget);

      // Run a REAL Native AOT Exe build right from inside the IDE dialog!
      await tester.tap(find.byKey(const Key('ide_aot_start_build_btn')));
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        if (find
            .byKey(const Key('ide_aot_run_exe_btn'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
      expect(find.byKey(const Key('ide_aot_result_card')), findsOneWidget);
      expect(find.byKey(const Key('ide_aot_run_exe_btn')), findsOneWidget);

      // Test-run the freshly compiled Native AOT binary right from the dialog!
      await tester.tap(find.byKey(const Key('ide_aot_run_exe_btn')));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        if (find.textContaining('exit=0').evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.textContaining('exit=0'), findsOneWidget);

      // Capture Screenshot 2: Native AOT Build Dialog with real compiled binary & live test-run output
      await _capture(
        tester,
        shotKey,
        'quds_ide_aot_02_native_aot_dialog_and_result.png',
      );

      // Close dialog and capture Screenshot 3: IDE Console with real AOT build & execution logs
      Navigator.of(
              tester.element(find.byKey(const Key('ide_aot_build_dialog'))))
          .pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('[AOT OK]'), findsWidgets);

      // Scroll bottom console to reveal the latest [AOT OK] & [AOT RUN] lines
      final panelScrollable = find
          .descendant(
            of: find.byKey(const Key('ide_workbench_panel')),
            matching: find.byType(Scrollable),
          )
          .last;
      await tester.scrollUntilVisible(
        find.textContaining('[AOT RUN] exit=0'),
        120.0,
        scrollable: panelScrollable,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('[AOT RUN] exit=0'), findsWidgets);

      await _capture(
        tester,
        shotKey,
        'quds_ide_aot_03_console_aot_output.png',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
