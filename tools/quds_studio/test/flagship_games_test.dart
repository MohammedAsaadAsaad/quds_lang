import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/projects_games_flagship.dart';

void main() {
  test(
    'All 5 Flagship Multi-Stage Games run smoothly across all 5 stages with rich vector scenes and zero errors',
    () async {
      expect(flagshipMultiStageGameTemplates, hasLength(5));

      const nextButtonIds = <String, String>{
        'game_star_vanguard_odyssey': 'next_stage_btn',
        'game_prism_laser_citadel': 'prism_next',
        'game_quds_citadel_defense': 'td_next',
        'game_crystal_cavern_climber': 'cc_next',
        'game_golden_archer_siege': 'ar_next',
      };

      for (final tpl in flagshipMultiStageGameTemplates) {
        final ws = tpl.builder();
        final session = QudsSession(
          policy: QudsExecutionPolicy.standard(
            maxSteps: 400000,
            timeout: const Duration(seconds: 10),
          ),
        )..attachWorkspace(ws);
        final entrySrc = ws.readFile(ws.entryPoint);
        final nextBtnId = nextButtonIds[tpl.id]!;
        final seenTitles = <String>{};

        // Initial run (Stage 1)
        final initRes = await session.runProject(preferBytecode: true);
        expect(
          initRes.succeeded,
          isTrue,
          reason: '${tpl.id} failed initial run: ${initRes.error}',
        );
        expect(initRes.lastGeometryScene, isNotNull);
        expect(initRes.lastGeometryScene!.interactiveTouch, isTrue);
        if (initRes.lastGeometryScene!.title != null) {
          seenTitles.add(initRes.lastGeometryScene!.title!);
        }

        // Advance Stage 1 -> Stage 5, executing 3 animated frames per stage!
        for (var stage = 1; stage <= 5; stage++) {
          if (stage > 1) {
            session.patchInteractiveInputs({nextBtnId: stage - 1});
          }
          for (var f = 0; f < 3; f++) {
            final res = await session.stepFrame(
              1.0 / 60.0,
              source: entrySrc,
              file: ws.entryPoint,
            );
            expect(
              res.succeeded,
              isTrue,
              reason: '${tpl.id} failed on stage $stage frame $f: ${res.error}',
            );
            final scene = res.lastGeometryScene;
            expect(scene, isNotNull, reason: '${tpl.id} must emit a scene');
            expect(
              scene!.primitives.length,
              greaterThanOrEqualTo(15),
              reason:
                  '${tpl.id} stage $stage should render rich multi-layer art',
            );
            expect(
              scene.readings.length,
              greaterThanOrEqualTo(3),
              reason: '${tpl.id} stage $stage should emit live HUD readouts',
            );
            if (scene.title != null) {
              seenTitles.add(scene.title!);
            }
          }
        }

        // Every single flagship game must display 5 distinct stage titles!
        expect(
          seenTitles.length,
          5,
          reason:
              '${tpl.id} should display 5 distinct stage titles, got: $seenTitles',
        );
      }
    },
  );

  test(
    'Prism Laser Citadel Stage 1 solves cleanly when rotating both mirrors by touch',
    () async {
      final ws = buildPrismLaserCitadelWorkspace();
      final entrySrc = ws.readFile(ws.entryPoint);
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(
          maxSteps: 400000,
          timeout: const Duration(seconds: 10),
        ),
      )..attachWorkspace(ws);

      // Frame 1: initial unsolved state (0/1 cores)
      var res = await session.runProject(preferBytecode: true);
      expect(res.succeeded, isTrue);
      expect(
        res.lastGeometryScene!.readings.any((r) => r.value.contains('0/1')),
        isTrue,
      );

      // Tap mirror 1 at (row=5, col=4) -> world x = 1.2, y = -2.4
      session.patchInteractiveInputs({
        '__quds_pointer': {
          'x': 1.2,
          'y': -2.4,
          'down': false,
          'tapX': 1.2,
          'tapY': -2.4,
          'taps': 1,
          'vx': 0.0,
          'vy': 0.0,
          'active': true,
        },
      });
      res = await session.stepFrame(
        1.0 / 30.0,
        source: entrySrc,
        file: ws.entryPoint,
      );
      expect(res.succeeded, isTrue);

      // Tap mirror 2 at (row=1, col=4) -> world x = 1.2, y = 2.4
      session.patchInteractiveInputs({
        '__quds_pointer': {
          'x': 1.2,
          'y': 2.4,
          'down': false,
          'tapX': 1.2,
          'tapY': 2.4,
          'taps': 2,
          'vx': 0.0,
          'vy': 0.0,
          'active': true,
        },
      });
      res = await session.stepFrame(
        1.0 / 30.0,
        source: entrySrc,
        file: ws.entryPoint,
      );
      expect(res.succeeded, isTrue);

      // Core (1/1) is now illuminated and stage 1 is solved!
      expect(
        res.lastGeometryScene!.readings.any((r) => r.value.contains('1/1')),
        isTrue,
      );
    },
  );

  test(
    'Golden Archer Siege: shooting arrows & hitting targets mutates tg[3] = 0 without int-to-double TypeError',
    () async {
      final tpl = flagshipMultiStageGameTemplates
          .firstWhere((t) => t.id == 'game_golden_archer_siege');
      final ws = tpl.builder();
      final entrySrc = ws.readFile(ws.entryPoint);
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(
          maxSteps: 600000,
          timeout: const Duration(seconds: 15),
        ),
      )..attachWorkspace(ws);

      var res = await session.runProject(preferBytecode: true);
      expect(res.succeeded, isTrue, reason: '${res.error}');

      // Select explosive fire arrow (btnFire) so splash radius hits multiple targets
      session.patchInteractiveInputs({'ar_t2': 1});
      res = await session.stepFrame(1.0 / 60.0,
          source: entrySrc, file: ws.entryPoint);
      expect(res.succeeded, isTrue, reason: '${res.error}');

      // Aim & drag toward first target (2.4, -2.0) from bow (-4.6, -1.7)
      // vx = (aimX - (-4.6)) * 2.55, vy = (aimY - (-1.7)) * 2.55
      // To hit (2.4, -2.0) in ~0.9s: vx ~ 7.6 -> aimX ~ -1.6; vy ~ 4.0 -> aimY ~ -0.1
      session.patchInteractiveInputs({
        '__quds_pointer': {
          'x': -1.6,
          'y': -0.1,
          'down': true,
          'tapX': -1.6,
          'tapY': -0.1,
          'taps': 1,
          'vx': 0.0,
          'vy': 0.0,
          'active': true,
        },
      });
      res = await session.stepFrame(1.0 / 60.0,
          source: entrySrc, file: ws.entryPoint);
      expect(res.succeeded, isTrue, reason: '${res.error}');

      // Release finger to launch fire arrow!
      session.patchInteractiveInputs({
        '__quds_pointer': {
          'x': -1.6,
          'y': -0.1,
          'down': false,
          'tapX': -1.6,
          'tapY': -0.1,
          'taps': 1,
          'vx': 0.0,
          'vy': 0.0,
          'active': true,
        },
      });

      // Step 80 frames until arrow flies across and impacts target + triggers tg[3] = 0!
      for (var f = 0; f < 80; f++) {
        res = await session.stepFrame(1.0 / 60.0,
            source: entrySrc, file: ws.entryPoint);
        expect(res.succeeded, isTrue,
            reason: 'Golden Archer frame $f failed: ${res.error}');
      }
      // Verify at least one target was destroyed (score > 0)!
      final scoreReading = res.lastGeometryScene!.readings
          .firstWhere((r) => r.label.contains('النقاط'));
      expect(int.parse(scoreReading.value), greaterThan(0));
      await session.dispose();
    },
  );
}
