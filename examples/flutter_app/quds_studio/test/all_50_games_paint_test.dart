import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/engine3d_widget.dart';
import 'package:quds_studio/project_templates.dart';
import 'package:quds_studio/projects_calc_quds.dart';
import 'package:quds_studio/projects_scientific_comprehensive.dart';
import 'package:quds_studio/viz_widgets.dart';

void main() {
  testWidgets(
    'ALL 72 Games (58 2D + 14 True 3D) + 4 Scientific Labs + 100% Quds Calculator paint on real 2D/3D Canvases with ZERO exceptions',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final targets = <StudioProjectTemplate>[
        ...studioGameTemplates,
        ...comprehensiveScientificTemplates,
        qudsCalcProTemplate,
      ];
      expect(targets, hasLength(77));

      final paintFailures = <String>[];
      var painted2d = 0;
      var painted3d = 0;

      for (final tpl in targets) {
        final ws = tpl.builder();
        final entrySrc = ws.readFile(ws.entryPoint);
        final result = await tester.runAsync(() async {
          final session = QudsSession(
            policy: QudsExecutionPolicy.standard(
              maxSteps: 600000,
              timeout: const Duration(seconds: 12),
            ),
          )..attachWorkspace(ws);
          final initRes = await session.runProject(preferBytecode: true);
          if (!initRes.succeeded ||
              (initRes.lastGeometryScene == null &&
                  initRes.lastGame3DScene == null)) {
            paintFailures.add(
              '${tpl.id}: init failed (${initRes.error ?? "no 2D/3D scene"})',
            );
            await session.dispose();
            return null;
          }
          await session.updateInteractiveInputs(
            {
              '__quds_pointer': {
                'x': 0.45,
                'y': 0.35,
                'down': true,
                'active': true,
                'tapX': 0.45,
                'tapY': 0.35,
                'taps': 1,
                'vx': 1.2,
                'vy': 0.8,
              },
            },
            source: entrySrc,
            file: ws.entryPoint,
          );
          final stepRes = await session.stepFrame(
            1.0 / 60.0,
            source: entrySrc,
            file: ws.entryPoint,
          );
          if (!stepRes.succeeded) {
            paintFailures.add(
              '${tpl.id}: touch-drag frame failed (${stepRes.error})',
            );
            await session.dispose();
            return null;
          }
          final finalRes = (stepRes.lastGeometryScene != null ||
                  stepRes.lastGame3DScene != null)
              ? stepRes
              : initRes;
          await session.dispose();
          return finalRes;
        });

        if (result == null) continue;

        final game3d = result.lastGame3DScene;
        final scene2d = result.lastGeometryScene;

        if (game3d != null) {
          painted3d++;
          if (game3d.meshes.length < 4) {
            paintFailures.add(
              '${tpl.id}: too few 3D meshes (${game3d.meshes.length})',
            );
          }
          for (final hl in game3d.hudLabels) {
            if (hl.text.contains(r'$stage') || hl.text.contains(r'$score')) {
              paintFailures.add(
                '${tpl.id}: broken HUD interpolation -> "${hl.text}"',
              );
            }
          }
          for (final rd in game3d.readings) {
            if (rd.value.contains(r'$')) {
              paintFailures.add(
                '${tpl.id}: broken readout interpolation -> "${rd.value}"',
              );
            }
          }
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 390,
                  height: 700,
                  child: QudsGame3DCanvas(
                    key: ValueKey('paint3d_${tpl.id}'),
                    scene: game3d,
                    onPointerEvent: (_) {},
                  ),
                ),
              ),
            ),
          );
        } else if (scene2d != null) {
          painted2d++;
          if (scene2d.primitives.length < 5) {
            paintFailures.add(
              '${tpl.id}: too few primitives (${scene2d.primitives.length})',
            );
          }
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 390,
                  height: 700,
                  child: QudsGeometryCanvas(
                    key: ValueKey('paint2d_${tpl.id}'),
                    scene: scene2d,
                    onDragPoint: (_, __, ___) {},
                    isDark: true,
                  ),
                ),
              ),
            ),
          );
        }
        await tester.pump();
        final ex = tester.takeException();
        if (ex != null) {
          paintFailures.add('${tpl.id}: PAINT EXCEPTION -> $ex');
        }
      }

      expect(
        paintFailures,
        isEmpty,
        reason:
            'Paint failures (${paintFailures.length}/77):\n${paintFailures.join('\n')}',
      );
      expect(painted3d, equals(14),
          reason: 'All 14 3D games must paint on QudsGame3DCanvas');
      expect(painted2d, equals(63),
          reason: 'All 63 2D games/labs/calc must paint on QudsGeometryCanvas');
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
