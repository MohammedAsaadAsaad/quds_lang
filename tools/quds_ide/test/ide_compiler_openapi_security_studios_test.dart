// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart' as ide;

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

Future<void> _capturePng(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 180));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  if (Directory(_artifactDir).existsSync()) {
    final out = File('$_artifactDir/$fileName');
    await tester.runAsync(() async {
      await out.writeAsBytes(bytes!);
    });
  }
}

Future<void> _openV29Studio(WidgetTester tester, String itemSubstring) async {
  await tester.tap(find.byKey(const Key('ide_v29_power_menu')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  final itemFinder = find.descendant(
    of: find.byType(PopupMenuItem<String>),
    matching: find.textContaining(itemSubstring),
  );
  expect(itemFinder, findsWidgets);
  await tester.tap(itemFinder.first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('Quds IDE v2.9.0 Power Studios — Pure Engine Unit Tests', () {
    test('#2 inspectQudsSource produces real AST, Universal Bytecode & Dart',
        () {
      const sample = '''
add(a: int, b: int) -> int:
  return a + b

main() -> void:
  total = add(15, 27)
  print(total)
''';
      final res = inspectQudsSource(sample, fileName: 'math.quds');
      expect(res.astNodes, isNotEmpty);
      expect(res.astNodes.any((n) => n.kind == 'FunctionDecl'), isTrue);
      expect(res.bytecodeRows, isNotEmpty);
      expect(res.regCount, greaterThan(0));
      expect(res.compiledDart, contains('void main()'));
      expect(res.compiledDart, contains('add'));
    });

    test('#4 buildOpenApi31Spec & generateTypedQudsApiClient cover @web routes',
        () {
      final files = {
        'app/routes.quds': '''
use quds:web as web

@web.get("/api/health")
health(req: Object, res: Object):
  return map:
    "ok": true

@web.post("/api/patients")
@web.requireFields(["name", "hr"])
createPatient(req: Object, res: Object):
  return map:
    "ok": true
''',
      };
      final spec = buildOpenApi31Spec(files);
      expect(spec['openapi'], '3.1.0');
      final paths = spec['paths'] as Map<String, Object?>;
      expect(paths.containsKey('/api/health'), isTrue);
      expect(paths.containsKey('/api/patients'), isTrue);

      final client = generateTypedQudsApiClient(files);
      expect(client, contains('class ApiClient:'));
      expect(client, contains('http.get'));
      expect(client, contains('http.post'));
    });

    test('#5 auditQudsWorkspaceSecurity detects capabilities & secrets', () {
      final report = auditQudsWorkspaceSecurity({
        'app/server.quds': '''
use quds:web as web
use quds:vault as vault
api_key = "sk_live_999888777666555"
@web.get("/ping")
ping():
  return "ok"
''',
      });
      expect(
          report.capabilities.any((c) => c.capability == 'web.server'), isTrue);
      expect(report.capabilities.any((c) => c.capability == 'vault.secrets'),
          isTrue);
      expect(report.secrets, isNotEmpty);
      expect(report.score, lessThan(100));
      expect(report.recommendedPermissionsJson, contains('"web.server"'));
    });

    test('#6 generateQudsSpriteCode emits valid quds:game animation config',
        () {
      final code = generateQudsSpriteCode(
        assetPath: 'assets/hero.png',
        cols: 4,
        rows: 2,
        fps: 12,
        loopMode: 'loop',
        hitbox: const Rect.fromLTWH(16, 12, 32, 46),
      );
      expect(code, contains('use quds:game as game'));
      expect(code, contains('columns: 4'));
      expect(code, contains('fps: 12'));
    });

    test('#8 evaluateQudsRegex & generateQudsMockData work for AR/EN & Quds',
        () {
      final eval = evaluateQudsRegex(
        pattern: r'@web\.(get|post)\("([^"]+)"\)',
        sample: '@web.get("/a")\n@web.post("/b")',
      );
      expect(eval.error, isNull);
      expect(eval.matches.length, 2);
      expect(eval.matches.first.groups, ['get', '/a']);

      final mockQuds = generateQudsMockData(
        preset: 'invoices',
        count: 3,
        asQuds: true,
        arabic: true,
      );
      expect(mockQuds, contains('mock_invoices = ['));
      expect(mockQuds, contains('INV-202601'));
    });

    test('#10 computeQudsProjectHealth & applyEditorMacro transform code', () {
      final health = computeQudsProjectHealth({
        'main.quds': 'use quds:ui as ui\n# comment\nx = 1\n',
        'web.quds': 'use quds:web as web\ny = 2\n',
      });
      expect(health.grade, 'A+');
      expect(health.qudsFiles, 2);
      expect(health.sdkImports, containsAll(['quds:ui', 'quds:web']));

      final transformed = applyEditorMacro(
        'use quds:web as web  \nuse quds:core as core\nx = 1  ',
        const [
          QudsMacroStep.trimTrailingSpaces,
          QudsMacroStep.sortImportLines,
          QudsMacroStep.ensureFinalNewline,
        ],
      );
      expect(transformed.startsWith('use quds:core as core\nuse quds:web'),
          isTrue);
      expect(transformed.endsWith('\n'), isTrue);
    });
  });

  group('Quds IDE v2.9.0 Desktop E2E + 7 HiDPI Screenshots (1280x800)', () {
    testWidgets(
      'verifies all 6 v2.9 Power Studios & captures 7 desktop PNGs',
      (WidgetTester tester) async {
        await tester.runAsync(_loadFonts);
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final captureKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: captureKey,
            child: ide.QudsIdeApp(),
          ),
        );

        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          if (find
              .byKey(const Key('ide_v29_power_menu'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        await tester.pump();
        expect(find.byKey(const Key('ide_v29_power_menu')), findsOneWidget);

        // SHOT 1: #2 AST + Universal Bytecode + Compiled Dart Inspector
        await _openV29Studio(tester, 'AST');
        expect(find.byKey(const Key('ide_compiler_inspector_view')),
            findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v29_01_compiler_ast_bytecode_dart.png',
        );

        // SHOT 2: #4 OpenAPI 3.1 / Swagger Contract Studio
        await _openV29Studio(tester, 'OpenAPI');
        expect(
            find.byKey(const Key('ide_openapi_studio_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v29_02_openapi_swagger_studio.png',
        );

        // SHOT 3: #5 Security & Capability Audit Studio
        await _openV29Studio(tester, 'الأمان');
        expect(
            find.byKey(const Key('ide_security_audit_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v29_03_security_capability_audit.png',
        );

        // SHOT 4: #6 2D Sprite Sheet Slicer & Animation Timeline Studio
        await _openV29Studio(tester, 'Sprite');
        expect(find.byKey(const Key('ide_sprite_studio_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v29_04_2d_sprite_animation_studio.png',
        );

        // SHOT 5: #8a Regex Lab (Live Matches & Capture Groups)
        await _openV29Studio(tester, 'Regex');
        expect(find.byKey(const Key('ide_regex_mock_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v29_05_regex_lab.png',
        );

        // SHOT 6: #8b Smart Arabic/English Mock Data Studio
        await tester.tap(find.text('بيانات وهمية'));
        await tester.pump(const Duration(milliseconds: 180));
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v29_06_mock_data_studio.png',
        );

        // SHOT 7: #10 Project Health Dashboard, Task Runner & Editor Macros
        await _openV29Studio(tester, 'الماكرو');
        expect(
            find.byKey(const Key('ide_project_health_view')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_macro_play_btn')));
        await tester.pump(const Duration(milliseconds: 160));
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v29_07_project_health_macros.png',
        );
      },
    );
  });
}
