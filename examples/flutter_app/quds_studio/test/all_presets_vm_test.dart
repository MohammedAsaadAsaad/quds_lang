import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/ai_agent_lab.dart';
import 'package:quds_studio/presets.dart';
import 'package:quds_studio/project_templates.dart';

void main() {
  test(
    'Every single Quds Studio preset executes cleanly on the Universal Register Bytecode VM',
    () async {
      // Verify curated, distinct catalog count & complete 26-category coverage
      expect(studioPresets.length, greaterThanOrEqualTo(320));
      for (final cat in StudioCategory.values) {
        final count = studioPresets.where((p) => p.category == cat).length;
        expect(count, greaterThan(0), reason: 'Category ${cat.name} is empty');
      }

      // Check unique preset IDs
      final ids = <String>{};
      for (final p in studioPresets) {
        expect(ids.add(p.id), isTrue, reason: 'Duplicate preset id: ${p.id}');
      }

      final failures = <String>[];
      var vmAcceleratedCount = 0;

      for (final p in studioPresets) {
        // Skip systemBridge-only capability preset that expects host bridge
        if (p.defaultPolicy == StudioPolicyMode.systemBridge) continue;
        // Skip heavy CPU benchmark presets here (covered in widget_test.dart with benchmark policy)
        if (p.category == StudioCategory.benchmarks) continue;

        final session = QudsSession(policy: QudsExecutionPolicy.standard());
        final res = await session.run(
          p.code,
          file: p.fileName,
          preferBytecode: true,
        );
        if (!res.succeeded) {
          failures.add('${p.id} (${p.fileName}) frame 0 FAILED: ${res.error}');
        } else {
          if (res.usedBytecodeVm) vmAcceleratedCount++;
          if (p.isAnimated) {
            final step = await session.stepFrame(
              0.033,
              time: 0.5,
              frame: 1,
              source: p.code,
              file: p.fileName,
            );
            if (!step.succeeded) {
              failures.add(
                '${p.id} (${p.fileName}) anim frame 1 FAILED: ${step.error}',
              );
            }
          }
        }
        await session.dispose();
      }

      // ignore: avoid_print
      print(
        'Verified ${studioPresets.length} distinct Quds Studio presets across ${StudioCategory.values.length} categories ($vmAcceleratedCount VM-accelerated)!',
      );
      expect(
        failures,
        isEmpty,
        reason:
            'Preset VM failures (${failures.length}):\n${failures.join('\n')}',
      );
      expect(vmAcceleratedCount, greaterThanOrEqualTo(300));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test(
    'All 112 multi-folder Quds projects with assets/ execute cleanly on Register VM and round-trip .qproj v2 JSON',
    () async {
      expect(studioProjectTemplates, hasLength(112));

      const multiScreenAppIds = {
        'quds_smart_store_app',
        'quds_smart_clinic_app',
        'quds_superapp_codepush_hub',
        'med_emergency_triage_app',
      };

      const touchGameIds = {
        'neon_brick_breaker',
        'sky_flappy_jet',
        'space_defender_touch',
        'slingshot_physics_angry',
        'finger_paint_kaleidoscope',
        'smart_calc_budget_app',
        'med_surgical_robot_arm',
      };

      const arcadePuzzleTouchIds = {
        'game_xo_minimax',
        'game_tetris_bricks',
        'game_turbo_car_race',
        'game_2048_puzzle',
        'game_15_sliding_puzzle',
        'game_neon_snake',
        'game_lights_out_puzzle',
        'game_memory_match',
        'game_minesweeper_puzzle',
        'game_connect_four_ai',
      };

      for (final tpl in studioProjectTemplates) {
        final ws = tpl.builder();
        expect(ws.assetCount, greaterThan(0),
            reason: 'Project ${tpl.id} must include assets/');
        final deps = ws.analyzeDependencies();
        expect(deps.hasCycles, isFalse, reason: 'Project ${tpl.id} has cycles');
        expect(deps.hasUnresolvedImports, isFalse,
            reason:
                'Project ${tpl.id} has unresolved imports: ${deps.unresolvedImports}');

        // Round-trip through .qproj v2 JSON (including binary BMP assets)
        final restored = QudsWorkspace.fromJsonString(ws.toJsonString());
        final policy = tpl.usesBenchmarkPolicy
            ? QudsExecutionPolicy.standard(
                maxSteps: 180000000,
                maxCollectionLength: 500000,
                timeout: const Duration(seconds: 30),
              )
            : (tpl.usesSystemBridgePolicy
                ? QudsExecutionPolicy.systemBridge(
                    capabilities: [
                      QudsCapability.custom('ai.orders.read'),
                      QudsCapability.custom('ai.sensors.read'),
                    ],
                    maxSteps: 500000,
                    timeout: const Duration(seconds: 10),
                  )
                : QudsExecutionPolicy.standard(
                    maxSteps: 400000,
                    timeout: const Duration(seconds: 10),
                  ));
        final session = QudsSession(
          policy: policy,
          hostModules: [buildAiToolsHostModule()],
        )..attachWorkspace(restored);
        final res = await session.runProject(preferBytecode: true);
        expect(res.succeeded, isTrue,
            reason: 'Project ${tpl.id} failed: ${res.error}');
        expect(res.outputs.isNotEmpty || res.printedLines.isNotEmpty, isTrue,
            reason: 'Project ${tpl.id} produced no outputs or stdout');

        if (multiScreenAppIds.contains(tpl.id)) {
          expect(res.lastAppScreen, isNotNull,
              reason: '${tpl.id} must emit QudsAppOutput');
          expect(res.lastAppScreen!.tabs.length, greaterThanOrEqualTo(4));
          final secondTabId = '${res.lastAppScreen!.tabs[1]['id']}';
          final navRes = await session.runProject(
            interactiveInputs: {
              '__quds_ui_event': {
                'id': 'tab_$secondTabId',
                'action': 'tab',
                'navTo': secondTabId,
                'isTab': true,
                'isBack': false,
                'seq': 1,
              },
            },
            preferBytecode: true,
          );
          expect(navRes.succeeded, isTrue,
              reason: '${tpl.id} tab nav failed: ${navRes.error}');
          expect(navRes.lastAppScreen!.route, equals(secondTabId));
          expect(navRes.audioOutputs, isNotEmpty,
              reason: '${tpl.id} must emit audio SFX on navigation');
          if (tpl.id == 'quds_smart_store_app') {
            final prodRes = await session.runProject(
              interactiveInputs: {
                '__quds_ui_event': {
                  'id': 'cat_p1',
                  'action': 'card_tap',
                  'navTo': 'product',
                  'navParam': 'p1',
                  'isTab': false,
                  'isBack': false,
                  'seq': 2,
                },
              },
              preferBytecode: true,
            );
            expect(prodRes.succeeded, isTrue,
                reason: 'product screen failed: ${prodRes.error}');
            expect(prodRes.lastAppScreen!.route, equals('product'));
            expect(prodRes.lastAppScreen!.canBack, isTrue);
          }
        } else if (tpl.id == 'heavy_vm_lab') {
          expect(res.outputs.whereType<QudsTableOutput>(), hasLength(1));
        } else if (tpl.id == 'ai_agent_sandbox') {
          expect(res.outputs.whereType<QudsTableOutput>(), hasLength(1));
          expect(res.outputs.whereType<QudsPlot2DOutput>(), hasLength(1));
          expect(res.lastForm, isNotNull);
        } else if (touchGameIds.contains(tpl.id)) {
          expect(res.lastGeometryScene, isNotNull,
              reason: '${tpl.id} must emit interactive touch scene');
          expect(res.lastGeometryScene!.interactiveTouch, isTrue,
              reason:
                  '${tpl.id} must enable interactiveTouch via viz.pointer()');
          expect(res.outputs.whereType<QudsImageOutput>(), hasLength(1),
              reason: '${tpl.id} must render its BMP sprite/banner asset');

          // Simulate live finger tap & drag across frames
          session.patchInteractiveInputs({
            '__quds_pointer': {
              'x': 2.2,
              'y': -1.0,
              'down': true,
              'tapX': 2.2,
              'tapY': -1.0,
              'taps': 1,
              'vx': 4.0,
              'vy': 1.5,
              'active': true,
            },
          });
          final f1 = await session.stepFrame(
            1.0 / 60.0,
            source: restored.readFile(restored.entryPoint),
            file: restored.entryPoint,
          );
          expect(f1.succeeded, isTrue,
              reason: '${tpl.id} finger-down frame failed: ${f1.error}');

          session.patchInteractiveInputs({
            '__quds_pointer': {
              'x': 2.9,
              'y': -0.4,
              'down': false,
              'tapX': 2.2,
              'tapY': -1.0,
              'taps': 1,
              'vx': 0.0,
              'vy': 0.0,
              'active': true,
            },
          });
          final f2 = await session.stepFrame(
            1.0 / 60.0,
            source: restored.readFile(restored.entryPoint),
            file: restored.entryPoint,
          );
          expect(f2.succeeded, isTrue,
              reason: '${tpl.id} finger-release frame failed: ${f2.error}');
        } else if (arcadePuzzleTouchIds.contains(tpl.id)) {
          expect(res.lastGeometryScene, isNotNull,
              reason: '${tpl.id} must emit interactive touch game scene');
          expect(res.lastGeometryScene!.interactiveTouch, isTrue,
              reason:
                  '${tpl.id} must enable interactiveTouch via viz.pointer()');

          session.patchInteractiveInputs({
            '__quds_pointer': {
              'x': 0.0,
              'y': 0.0,
              'down': true,
              'tapX': 0.0,
              'tapY': 0.0,
              'taps': 1,
              'vx': 0.0,
              'vy': 0.0,
              'active': true,
            },
          });
          final f1 = await session.stepFrame(
            1.0 / 30.0,
            source: restored.readFile(restored.entryPoint),
            file: restored.entryPoint,
          );
          expect(f1.succeeded, isTrue,
              reason: '${tpl.id} touch-tap frame failed: ${f1.error}');
        } else if (const {
          'v4_turbo_engine',
          'cnc_robotic_arm',
          'jet_turbine_cfd',
          'smart_power_grid',
          'cardiac_ecg_monitor',
        }.contains(tpl.id)) {
          expect(res.lastGeometryScene, isNotNull,
              reason: '${tpl.id} must emit live animated geometry scene');
          expect(res.animationSpec, isNotNull,
              reason: '${tpl.id} must emit 60fps animation spec');
          expect(res.outputs.whereType<QudsImageOutput>(), hasLength(1),
              reason: '${tpl.id} must render its BMP blueprint asset');
          if (tpl.id == 'v4_turbo_engine' || tpl.id == 'jet_turbine_cfd') {
            expect(
              res.audioOutputs.any((a) => a.action == 'hum'),
              isTrue,
              reason: '${tpl.id} must emit continuous reactive audio.hum',
            );
          }
        } else if (tpl.id == 'quds_shop_pos') {
          expect(restored.hasAnyFile('assets/last_receipt.json'), isTrue);
          expect(res.outputs.whereType<QudsImageOutput>(), hasLength(1));
          expect(res.lastForm, isNotNull);
        } else if (tpl.id == 'quds_extensions_host') {
          expect(restored.hasAnyFile('assets/audit.json'), isTrue);
          expect(res.lastForm, isNotNull);
        } else if (tpl.id == 'pixel_asset_studio') {
          expect(res.outputs.whereType<QudsImageOutput>(), hasLength(2));
        } else if (tpl.id == 'sales_analytics_hub') {
          expect(res.lastPlot, isNotNull);
        }

        await session.dispose();
      }
    },
  );
}
