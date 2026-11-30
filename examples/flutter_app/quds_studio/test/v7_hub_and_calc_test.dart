import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/calculator_pro_page.dart';
import 'package:quds_studio/games_hub_page.dart';
import 'package:quds_studio/project_templates.dart';
import 'package:quds_studio/projects_scientific_comprehensive.dart';
import 'package:quds_studio/viz_widgets.dart';

void main() {
  group('Quds 2D GPU Graphics Engine (v7.0)', () {
    test('scene.rect + radial fillGradient + glow + shadow + styled label run and serialize', () async {
      const code = '''
use quds:viz as viz

s = viz.scene(title: "GPU Test", grid: false, axes: false, bounds: [-10.0, 10.0, -6.0, 6.0])
s.rect("bg", 0, 0, 20, 12, fillGradient: ["#0F172A", "#1E293B"], radius: 0.5)
s.rect("card", 0, 0, 8, 4, fillGradient: ["#38BDF8", "#0284C7"], stroke: "#BAE6FD", strokeWidth: 2.0, radius: 0.8, glow: true, dropShadow: true)
s.circle("orb", [4, 2], 1.5, fillGradient: ["#FDE047", "#F59E0B"], stroke: "#FEF08A", strokeWidth: 2.0, glow: true, dropShadow: true)
s.polygon("tri", [[0, -3], [2, -1], [-2, -1]], fillGradient: ["#EC4899", "#9333EA"], stroke: "#F9A8D4", strokeWidth: 1.8, glow: true, dropShadow: true)
s.label("lbl", [0, 4.5], "QUDS GPU", color: "#FFFFFF", fontSize: 16, bold: true, align: "center", bg: "#0F172ACC")
s.render()
''';
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(maxSteps: 100000),
      );
      final res = await session.run(code);
      expect(res.succeeded, isTrue, reason: 'GPU script failed: ${res.error}');
      final scene = res.lastGeometryScene;
      expect(scene, isNotNull);
      expect(scene!.primitives, hasLength(5));
      expect(scene.primitives.first, isA<QudsGeoRect>());
      final rect = scene.primitives[1] as QudsGeoRect;
      expect(rect.fillGradient, ['#38BDF8', '#0284C7']);
      expect(rect.glow, isTrue);
      expect(rect.shadow, isTrue);
      expect(rect.radius, 0.8);
      final lbl = scene.primitives[4] as QudsGeoLabel;
      expect(lbl.bold, isTrue);
      expect(lbl.align, 'center');
      expect(lbl.bg, '#0F172ACC');

      // JSON round-trip & SVG export
      final rt = QudsGeometrySceneOutput.fromJson(scene.toJson());
      expect(rt.primitives, hasLength(5));
      expect((rt.primitives[1] as QudsGeoRect).fillGradient, ['#38BDF8', '#0284C7']);
      final svg = rt.toSvg();
      expect(svg, contains('<rect'));
      expect(svg, contains('QUDS GPU'));
    });

    testWidgets('QudsGeometryCanvas paints upgraded GPU primitives cleanly', (tester) async {
      final scene = QudsGeometrySceneOutput(
        title: 'GPU Widget Paint',
        bounds: const QudsGeoBounds(minX: -8, maxX: 8, minY: -6, maxY: 6),
        showGrid: false,
        showAxes: false,
        primitives: const [
          QudsGeoRect(
            id: 'r1',
            x: 0,
            y: 0,
            width: 12,
            height: 8,
            radius: 0.6,
            fillGradient: ['#0F172A', '#1E3A8A'],
            stroke: '#38BDF8',
            strokeWidth: 2.0,
            glow: true,
            shadow: true,
          ),
          QudsGeoCircle(
            id: 'c1',
            cx: 0,
            cy: 0,
            radius: 2.2,
            fillGradient: ['#FDE047', '#F97316'],
            glow: true,
            shadow: true,
          ),
          QudsGeoLabel(
            id: 'l1',
            x: 0,
            y: 2.8,
            text: 'STAGE 1',
            color: '#FFFFFF',
            fontSize: 15,
            bold: true,
            align: 'center',
            bg: '#0F172ACC',
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 280,
              child: QudsGeometryCanvas(
                scene: scene,
                onDragPoint: (_, __, ___) {},
                isDark: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('Quds Calc Pro Evaluator & UI', () {
    test('Standard + Scientific math evaluation accuracy', () {
      final deg = QudsCalcEvaluator(degrees: true);
      final rad = QudsCalcEvaluator(degrees: false);
      final fx = QudsCalcEvaluator(degrees: false, xValue: 3.0);

      expect(deg.evaluate('12 + 34 * 2'), closeTo(80.0, 1e-9));
      expect(deg.evaluate('(12 + 34) * 2'), closeTo(92.0, 1e-9));
      expect(deg.evaluate('2(3 + 4)'), closeTo(14.0, 1e-9));
      expect(deg.evaluate('sin(30)'), closeTo(0.5, 1e-9));
      expect(deg.evaluate('cos(60)'), closeTo(0.5, 1e-9));
      expect(deg.evaluate('tan(45)'), closeTo(1.0, 1e-9));
      expect(rad.evaluate('sin(π/2)'), closeTo(1.0, 1e-9));
      expect(deg.evaluate('log(1000)'), closeTo(3.0, 1e-9));
      expect(deg.evaluate('ln(e)'), closeTo(1.0, 1e-9));
      expect(deg.evaluate('5!'), closeTo(120.0, 1e-9));
      expect(deg.evaluate('2^10'), closeTo(1024.0, 1e-9));
      expect(deg.evaluate('√(144)'), closeTo(12.0, 1e-9));
      expect(fx.evaluate('x^2 + 2*x + 1'), closeTo(16.0, 1e-9));
    });

    testWidgets('QudsCalculatorProPage supports Standard, Scientific, Graph & Converter tabs',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: QudsCalculatorProPage(isArabic: true, isDark: true),
        ),
      );
      await tester.pumpAndSettle();

      // Standard mode: 7 * 8 = 56
      await tester.tap(find.text('7'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('×'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('8'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('='));
      await tester.pumpAndSettle();
      expect(find.text('56'), findsWidgets);

      // Toggle to Scientific mode
      await tester.tap(find.byKey(const Key('calc_tab_scientific')));
      await tester.pumpAndSettle();
      expect(find.text('sin'), findsOneWidget);

      // Switch to Graph tab & Converter tab
      await tester.tap(find.byKey(const Key('calc_tab_graph')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('calc_tab_converter')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Comprehensive Scientific Labs & Websites Taxonomy', () {
    test('All 4 Comprehensive Scientific Labs + Quds Calc Pro execute cleanly on VM', () async {
      final labs = [...comprehensiveScientificTemplates, qudsCalcProTemplate];
      expect(labs, hasLength(5));
      for (final tpl in labs) {
        final ws = tpl.builder();
        expect(ws.assetCount, greaterThan(0), reason: '${tpl.id} must have assets');
        final session = QudsSession(
          policy: QudsExecutionPolicy.standard(
            maxSteps: 400000,
            timeout: const Duration(seconds: 10),
          ),
        )..attachWorkspace(ws);
        final res = await session.runProject(preferBytecode: true);
        expect(res.succeeded, isTrue, reason: '${tpl.id} failed: ${res.error}');
        expect(res.lastGeometryScene, isNotNull, reason: '${tpl.id} should render a GPU scene');
      }
    });

    test('Websites are separated into WorkspaceSection.webSites', () {
      final sites = [
        for (final tpl in studioProjectTemplates)
          if (resolveWorkspaceSection(tpl) == WorkspaceSection.webSites) tpl,
      ];
      expect(sites.length, greaterThanOrEqualTo(7));
      expect(sites.any((t) => t.id == 'quds_med_web_server'), isTrue);
      expect(sites.any((t) => t.id == 'quds_web_ecommerce'), isTrue);
    });

    test('Games Hub has 50 distinct games balanced across all 6 genres', () {
      final games = studioGameTemplates;
      expect(games.length, 50);
      final ids = games.map((g) => g.id).toSet();
      expect(ids.length, 50, reason: 'All 50 game IDs must be unique');
      final byGenre = <GameGenre, int>{
        for (final g in GameGenre.values)
          g: games.where((t) => resolveGameGenre(t) == g).length,
      };
      expect(byGenre[GameGenre.actionSpace], 10);
      expect(byGenre[GameGenre.puzzlesLogic], 10);
      expect(byGenre[GameGenre.boardStrategy], 8);
      expect(byGenre[GameGenre.racingPlatformer], 8);
      expect(byGenre[GameGenre.defensePhysics], 7);
      expect(byGenre[GameGenre.arcadeMind], 7);
    });

    testWidgets('QudsGamesHubPage renders categorized games and filters cleanly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: QudsGamesHubPage(
            isArabic: true,
            isDark: true,
            onOpenInEditor: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('games_hub_search')), findsOneWidget);
      expect(find.byKey(const Key('games_genre_all')), findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
    });
  });
}
