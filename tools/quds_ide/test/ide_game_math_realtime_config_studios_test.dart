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
  await tester.pump(const Duration(milliseconds: 160));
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

Future<void> _openV31Studio(WidgetTester tester, String itemSubstring) async {
  await tester.tap(find.byKey(const Key('ide_v31_creative_menu')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  final itemFinder = find.descendant(
    of: find.byType(PopupMenuItem<String>),
    matching: find.textContaining(itemSubstring),
  );
  expect(itemFinder, findsWidgets);
  await tester.tap(itemFinder.first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 280));
}

void main() {
  group('Quds IDE v3.1.0 All 8 New Studios — Pure Engine Unit Tests', () {
    test('#1 stepQudsParticles & generateQudsParticlesCode simulate emitters',
        () {
      final preset = qudsParticlePresets.first;
      var parts = <QudsSimParticle>[];
      for (var i = 0; i < 10; i++) {
        parts = stepQudsParticles(
            current: parts, preset: preset, dt: 0.03, seed: 10 + i);
      }
      expect(parts, isNotEmpty);
      final code = generateQudsParticlesCode(preset);
      expect(code, contains('game.particleEmitter'));
    });

    test('#2 createDefaultTilemap, floodFillTilemap & generateQudsTilemapCode',
        () {
      final grid = createDefaultTilemap();
      expect(grid.length, 8);
      expect(grid[0].length, 12);
      floodFillTilemap(grid, 0, 0, QudsTileKind.water);
      expect(grid[0][0], QudsTileKind.water);
      final code = generateQudsTilemapCode(grid);
      expect(code, contains('game.tilemap'));
    });

    test('#3 evaluateMathExpression, numerical integral & root finder', () {
      expect(evaluateMathExpression('2*x^2 + 3', 2.0, 1.0, 1.0),
          closeTo(11.0, 1e-6));
      final area = computeNumericalIntegral('sin(x)', 1.0, 1.0,
          xMin: 0, xMax: 3.14159265);
      expect(area, closeTo(2.0, 0.02));
      final roots = findNumericalRoots('x^2 - 4', 1.0, 1.0);
      expect(roots.length, 2);
      expect(roots.first, closeTo(-2.0, 0.06));
      expect(roots.last, closeTo(2.0, 0.06));
    });

    test('#4 buildCustomQudsSvg produces valid SVG markup', () {
      final svg = buildCustomQudsSvg(
        shape: 'spark',
        bgStartHex: '#0EA5E9',
        bgEndHex: '#7C3AED',
        fgHex: '#FFFFFF',
        cornerRadius: 28,
        strokeWidth: 6,
      );
      expect(svg, contains('<svg'));
      expect(svg, contains('linearGradient'));
      expect(svg, contains('</svg>'));
    });

    test('#5 generateQudsWsStreamCode emits quds:streams subscription', () {
      final code = generateQudsWsStreamCode('ws://localhost:8080/ws', 'orders');
      expect(code, contains('use quds:streams as streams'));
      expect(code, contains('streams.websocket'));
    });

    test('#6 exportI18nLocaleJson exports clean JSON map', () {
      final json = exportI18nLocaleJson([
        QudsI18nEntry(key: 'hello', ar: 'مرحبا', en: 'Hello', fr: 'Bonjour'),
      ], 'ar');
      expect(json, contains('"hello": "مرحبا"'));
    });

    test('#7 generateQudsFsmMatchCode emits exhaustive enum + match', () {
      final code = generateQudsFsmMatchCode(
        'Player',
        const [
          QudsFsmNode(
              id: 'idle',
              label: 'Idle',
              nx: 0.2,
              ny: 0.5,
              color: Color(0xFF38BDF8)),
          QudsFsmNode(
              id: 'run',
              label: 'Run',
              nx: 0.8,
              ny: 0.5,
              color: Color(0xFF34D399)),
        ],
        const [QudsFsmEdge(from: 'idle', to: 'run', event: 'move')],
      );
      expect(code, contains('enum PlayerState:'));
      expect(code, contains('match cur:'));
    });

    test('#8 parseDotEnvText & generateSecureHexSecret work accurately', () {
      final parsed = parseDotEnvText('# comment\nPORT=8080\nKEY=abc=123\n');
      expect(parsed['PORT'], '8080');
      expect(parsed['KEY'], 'abc=123');
      final secret = generateSecureHexSecret(bytes: 16, seed: 7);
      expect(secret.length, 32);
    });
  });

  group('Quds IDE v3.1.0 Desktop E2E + 8 HiDPI Screenshots (1280x800)', () {
    testWidgets(
      'verifies all 8 v3.1 studios & captures 8 crisp desktop PNG screenshots',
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
              .byKey(const Key('ide_v31_creative_menu'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        await tester.pump();
        expect(find.byKey(const Key('ide_v31_creative_menu')), findsOneWidget);

        // SHOT 1: #1 Particle Effects Studio
        await _openV31Studio(tester, 'الجسيمات');
        expect(
            find.byKey(const Key('ide_particles_studio_view')), findsOneWidget);
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_01_particles_studio.png');

        // SHOT 2: #2 2D Tilemap & Level Painter
        await _openV31Studio(tester, 'الخرائط');
        expect(
            find.byKey(const Key('ide_tilemap_editor_view')), findsOneWidget);
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_02_tilemap_editor.png');

        // SHOT 3: #3 Math & Formula Plotter
        await _openV31Studio(tester, 'المعادلات');
        expect(find.byKey(const Key('ide_math_plotter_view')), findsOneWidget);
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_03_math_formula_plotter.png');

        // SHOT 4: #4 Vector Icon & SVG Studio
        await _openV31Studio(tester, 'SVG');
        expect(find.byKey(const Key('ide_svg_studio_view')), findsOneWidget);
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_04_vector_svg_studio.png');

        // SHOT 5: #5 Realtime WebSocket & Streams Lab
        await _openV31Studio(tester, 'WebSocket');
        expect(find.byKey(const Key('ide_ws_lab_view')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_ws_send_btn')));
        await tester.pump(const Duration(milliseconds: 140));
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_05_websocket_realtime_lab.png');

        // SHOT 6: #6 i18n & Localization Manager
        await _openV31Studio(tester, 'الترجمة');
        expect(find.byKey(const Key('ide_i18n_studio_view')), findsOneWidget);
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_06_i18n_localization_studio.png');

        // SHOT 7: #7 Visual State Machine Builder
        await _openV31Studio(tester, 'الحالات');
        expect(find.byKey(const Key('ide_fsm_studio_view')), findsOneWidget);
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_07_state_machine_builder.png');

        // SHOT 8: #8 .env & Ed25519 Vault Config Manager
        await _openV31Studio(tester, '.env');
        expect(find.byKey(const Key('ide_env_vault_view')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ide_env_gen_key_btn')));
        await tester.pump(const Duration(milliseconds: 140));
        await _capturePng(
            tester, captureKey, 'quds_ide_v31_08_env_ed25519_vault.png');
      },
    );
  });
}
