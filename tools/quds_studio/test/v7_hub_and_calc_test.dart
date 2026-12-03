import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/games_hub_page.dart';
import 'package:quds_studio/main.dart';
import 'package:quds_studio/project_templates.dart';
import 'package:quds_studio/projects_calc_quds.dart';
import 'package:quds_studio/projects_scientific_comprehensive.dart';
import 'package:quds_studio/standalone_app_page.dart';
import 'package:quds_studio/viz_widgets.dart';

void main() {
  group('Quds 2D GPU Graphics Engine (v7.0+)', () {
    test(
      'scene.rect + radial fillGradient + glow + dropShadow + styled label run and serialize',
      () async {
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
        expect(res.succeeded, isTrue,
            reason: 'GPU script failed: ${res.error}');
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
        expect((rt.primitives[1] as QudsGeoRect).fillGradient,
            ['#38BDF8', '#0284C7']);
        final svg = rt.toSvg();
        expect(svg, contains('<rect'));
        expect(svg, contains('QUDS GPU'));
      },
    );

    testWidgets('QudsGeometryCanvas paints upgraded GPU primitives cleanly',
        (tester) async {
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

  group('100% Pure Interpreted Quds Calculator (quds_calc_pro)', () {
    test(
        'Pure-Quds engine/parser.quds and engine/converter.quds evaluate all math, trig, bases & units accurately',
        () async {
      final ws = buildQudsCalcProWorkspace();
      ws.writeFile('main.quds', r'''
use engine.parser as p
use engine.converter as c

r1 = p.evalExpr("12 + 34 * 2", true, 0.0, 0.0)
r2 = p.evalExpr("(12 + 34) * 2", true, 0.0, 0.0)
r3 = p.evalExpr("2(3 + 4)", true, 0.0, 0.0)
r4 = p.evalExpr("sin(30)", true, 0.0, 0.0)
r5 = p.evalExpr("cos(60)", true, 0.0, 0.0)
r6 = p.evalExpr("tan(45)", true, 0.0, 0.0)
r7 = p.evalExpr("sin(π/2)", false, 0.0, 0.0)
r8 = p.evalExpr("log(1000)", true, 0.0, 0.0)
r9 = p.evalExpr("ln(e)", true, 0.0, 0.0)
r10 = p.evalExpr("5!", true, 0.0, 0.0)
r11 = p.evalExpr("2^10", true, 0.0, 0.0)
r12 = p.evalExpr("√(144)", true, 0.0, 0.0)
r13 = p.evalExpr("x^2 + 2*x + 1", false, 3.0, 0.0)

uTemp = c.convertUnit(2, 100.0, 0, 1)
uLen = c.convertUnit(0, 1.0, 1, 0)
bHex = c.toBaseString(255.0, 16)
bBin = c.toBaseString(255.0, 2)
bOct = c.toBaseString(255.0, 8)

print "{p.formatCalcNum(r1[1])}|{p.formatCalcNum(r2[1])}|{p.formatCalcNum(r3[1])}|{p.formatCalcNum(r4[1])}|{p.formatCalcNum(r5[1])}|{p.formatCalcNum(r6[1])}|{p.formatCalcNum(r7[1])}|{p.formatCalcNum(r8[1])}|{p.formatCalcNum(r9[1])}|{p.formatCalcNum(r10[1])}|{p.formatCalcNum(r11[1])}|{p.formatCalcNum(r12[1])}|{p.formatCalcNum(r13[1])}"
print "{p.formatCalcNum(uTemp)}|{p.formatCalcNum(uLen)}|{bHex}|{bBin}|{bOct}"
''');
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(
          maxSteps: 400000,
          timeout: const Duration(seconds: 10),
        ),
      )..attachWorkspace(ws);
      final res = await session.runProject(
        preferBytecode: true,
      );
      expect(res.succeeded, isTrue,
          reason: 'Pure-Quds parser/converter failed: ${res.error}');
      expect(res.printedLines, hasLength(2));
      expect(res.printedLines[0], '80|92|14|0.5|0.5|1|1|3|1|120|1024|12|16');
      expect(res.printedLines[1], '212|1000|FF|11111111|377');
      await session.dispose();
    });

    test(
        'Pure-Quds 60fps Calculator responds to finger taps across Standard, Scientific, Graph & Converter tabs',
        () async {
      final ws = buildQudsCalcProWorkspace();
      final entrySrc = ws.readFile(ws.entryPoint);
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(
          maxSteps: 600000,
          timeout: const Duration(seconds: 12),
        ),
      )..attachWorkspace(ws);

      Future<QudsRunResult> tapAt(double x, double y) async {
        session.patchInteractiveInputs({
          '__quds_pointer': {
            'x': x,
            'y': y,
            'down': true,
            'tapX': x,
            'tapY': y,
            'taps': 1,
            'vx': 0.0,
            'vy': 0.0,
            'active': true,
          },
        });
        final rDown = await session.stepFrame(
          1.0 / 60.0,
          source: entrySrc,
          file: ws.entryPoint,
        );
        expect(rDown.succeeded, isTrue,
            reason: 'Tap down ($x,$y) failed: ${rDown.error}');
        session.patchInteractiveInputs({
          '__quds_pointer': {
            'x': x,
            'y': y,
            'down': false,
            'tapX': x,
            'tapY': y,
            'taps': 1,
            'vx': 0.0,
            'vy': 0.0,
            'active': true,
          },
        });
        final rUp = await session.stepFrame(
          1.0 / 60.0,
          source: entrySrc,
          file: ws.entryPoint,
        );
        expect(rUp.succeeded, isTrue,
            reason: 'Tap up ($x,$y) failed: ${rUp.error}');
        return rUp;
      }

      final init = await session.runProject(preferBytecode: true);
      expect(init.succeeded, isTrue,
          reason: 'Calc initial run failed: ${init.error}');
      expect(init.lastGeometryScene, isNotNull);
      expect(init.lastGeometryScene!.interactiveTouch, isTrue);

      // Standard mode: tap 7 (-3.52, -0.92), × (3.53, -0.92), 8 (-1.17, -0.92), = (3.53, -6.98)
      await tapAt(-3.52, -0.92); // 7
      await tapAt(3.53, -0.92); // ×
      await tapAt(-1.17, -0.92); // 8
      final eqRes = await tapAt(3.53, -6.98); // =
      final resReading = eqRes.lastGeometryScene!.readings
          .firstWhere((r) => r.label == 'النتيجة');
      expect(resReading.value, '56');

      // Switch to Scientific tab (-1.2, 7.75), tap C (-3.80, -2.31), sin (0.0, 1.56), 3 (0.0, -6.18), 0 (-1.90, -7.47), = (3.80, -7.47)
      await tapAt(-1.2, 7.75); // Scientific tab
      await tapAt(-3.80, -2.31); // C
      await tapAt(0.0, 1.56); // sin(
      await tapAt(0.0, -6.18); // 3
      await tapAt(-1.90, -7.47); // 0
      final sciEq =
          await tapAt(3.80, -7.47); // = (auto-closes or evaluates sin(30))
      expect(sciEq.succeeded, isTrue);

      // Switch to Graph f(x) tab (1.2, 7.75) -> must emit glowing curve!
      final graphRes = await tapAt(1.2, 7.75);
      final curves = graphRes.lastGeometryScene!.primitives
          .whereType<QudsGeoCurve>()
          .toList();
      expect(curves, isNotEmpty,
          reason: 'Graph tab must render f(x) QudsGeoCurve');

      // Switch to Converter tab (3.6, 7.75) & tap Programmer Bases pill (4.0, 6.25)
      await tapAt(3.6, 7.75);
      final baseRes = await tapAt(4.0, 6.25);
      final labels = baseRes.lastGeometryScene!.primitives
          .whereType<QudsGeoLabel>()
          .map((l) => l.text)
          .join(' ');
      expect(labels, contains('HEX:'));
      expect(labels, contains('BIN:'));
      await session.dispose();
    });

    testWidgets(
        'QudsStandaloneAppPage launches 100% pure-Quds Calculator cleanly with </> source button',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var openedCode = false;
      await tester.pumpWidget(
        MaterialApp(
          home: QudsStandaloneAppPage(
            title: qudsCalcProTemplate.nameAr,
            isArabic: true,
            isDark: true,
            workspace: qudsCalcProTemplate.builder(),
            icon: qudsCalcProTemplate.icon,
            accentColor: qudsCalcProTemplate.accentColor,
            onOpenSourceCode: () => openedCode = true,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
      expect(find.byKey(const Key('btn_standalone_open_code')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_standalone_open_code')));
      await tester.pump();
      expect(openedCode, isTrue);
    });
  });

  group('Comprehensive Scientific Labs, Websites & 50-Game Hub', () {
    test(
        'All 4 Comprehensive Scientific Labs + Quds Calc Pro execute cleanly on VM',
        () async {
      final labs = [...comprehensiveScientificTemplates, qudsCalcProTemplate];
      expect(labs, hasLength(5));
      for (final tpl in labs) {
        final ws = tpl.builder();
        expect(ws.assetCount, greaterThan(0),
            reason: '${tpl.id} must have assets');
        final session = QudsSession(
          policy: QudsExecutionPolicy.standard(
            maxSteps: 400000,
            timeout: const Duration(seconds: 10),
          ),
        )..attachWorkspace(ws);
        final res = await session.runProject(preferBytecode: true);
        expect(res.succeeded, isTrue, reason: '${tpl.id} failed: ${res.error}');
        expect(res.lastGeometryScene, isNotNull,
            reason: '${tpl.id} should render a GPU scene');
        await session.dispose();
      }
    });

    test('Websites are separated into WorkspaceSection.webSites', () {
      final sites = [
        for (final tpl in studioProjectTemplates)
          if (resolveWorkspaceSection(tpl) == WorkspaceSection.webSites) tpl,
      ];
      expect(sites.length, greaterThanOrEqualTo(9));
      expect(sites.any((t) => t.id == 'quds_med_web_server'), isTrue);
      expect(sites.any((t) => t.id == 'quds_web_ecommerce'), isTrue);
      expect(sites.any((t) => t.id == 'quds_web_bootstrap_portal'), isTrue);
      expect(sites.any((t) => t.id == 'quds_web_whatsapp'), isTrue);
    });

    test(
        'Games Hub has 72 distinct games balanced across all 7 genres (including 14 True 3D)',
        () {
      final games = studioGameTemplates;
      expect(games.length, 72);
      final ids = games.map((g) => g.id).toSet();
      expect(ids.length, 72, reason: 'All 72 game IDs must be unique');
      final byGenre = <GameGenre, int>{
        for (final g in GameGenre.values)
          g: games.where((t) => resolveGameGenre(t) == g).length,
      };
      expect(byGenre[GameGenre.games3d], 14);
      expect(byGenre[GameGenre.actionSpace], 10);
      expect(byGenre[GameGenre.puzzlesLogic], 10);
      expect(byGenre[GameGenre.boardStrategy], 9);
      expect(byGenre[GameGenre.racingPlatformer], 10);
      expect(byGenre[GameGenre.defensePhysics], 10);
      expect(byGenre[GameGenre.arcadeMind], 9);
    });

    testWidgets(
        'QudsGamesHubPage renders categorized games and filters cleanly',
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
      expect(find.textContaining('72'), findsWidgets);
    });

    testWidgets(
      'Tapping Code button from Games Hub, Fullscreen Game, and Calc Pro never causes black screen and opens Editor directly on mobile',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const QudsStudioApp(
            key: ValueKey('code_navigation_regression_test'),
            autoRunInitial: false,
            autoPlayAnimations: false,
          ),
        );
        await tester.pumpAndSettle();

        // Flow 1: Studio -> Games Hub -> tap </> Code on first game card (3D Cyber Neon Racer)
        final gamesBtn = find.byKey(const Key('btn_open_games_hub'));
        await tester.ensureVisible(gamesBtn);
        await tester.tap(gamesBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('games_hub_search')), findsOneWidget);

        final firstGame = studioGameTemplates.first;
        final codeBtn = find.byKey(Key('game_card_code_${firstGame.id}'));
        await tester.ensureVisible(codeBtn);
        await tester.tap(codeBtn);
        await tester.pumpAndSettle();

        // Must return cleanly to QudsStudioPage (NEVER black screen) with Mobile Nav & Editor visible!
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('mobile_bottom_nav')), findsOneWidget);
        expect(find.byKey(const Key('preset_quick_bar')), findsOneWidget);
        final nav1 = tester.widget<NavigationBar>(
          find.byKey(const Key('mobile_bottom_nav')),
        );
        expect(nav1.selectedIndex, 0);

        // Flow 2: Studio -> Games Hub -> Play 3D Game Fullscreen -> verify QudsGame3DCanvas -> tap </> Open Code
        await tester.ensureVisible(gamesBtn);
        await tester.tap(gamesBtn);
        await tester.pumpAndSettle();
        final playBtn = find.byKey(Key('game_card_play_${firstGame.id}'));
        await tester.ensureVisible(playBtn);
        await tester.tap(playBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
            find.byKey(const Key('quds_standalone_app_page')), findsOneWidget);
        expect(find.byKey(const Key('quds_game3d_canvas')), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_standalone_open_code')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('mobile_bottom_nav')), findsOneWidget);
        expect(find.byKey(const Key('quds_standalone_app_page')), findsNothing);

        // Flow 3: Studio -> Calc Pro -> tap </> Open Code
        final calcBtn = find.byKey(const Key('btn_open_calc_pro'));
        await tester.ensureVisible(calcBtn);
        await tester.tap(calcBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
            find.byKey(const Key('quds_standalone_app_page')), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_standalone_open_code')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('mobile_bottom_nav')), findsOneWidget);
        final nav3 = tester.widget<NavigationBar>(
          find.byKey(const Key('mobile_bottom_nav')),
        );
        expect(nav3.selectedIndex, 0);
      },
    );
  });
}
