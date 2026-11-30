import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/project_templates.dart';
import 'package:quds_studio/projects_calc_quds.dart';
import 'package:quds_studio/projects_scientific_comprehensive.dart';
import 'package:quds_studio/viz_widgets.dart';

void main() {
  testWidgets(
    'ALL 50 Games + 4 Scientific Labs + 100% Quds Calculator paint on QudsGeometryCanvas with ZERO exceptions and rich visible primitives',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final targets = <StudioProjectTemplate>[
        ...studioGameTemplates,
        ...comprehensiveScientificTemplates,
        qudsCalcProTemplate,
      ];
      expect(targets, hasLength(55));

      final paintFailures = <String>[];

      for (final tpl in targets) {
        final ws = tpl.builder();
        final entrySrc = ws.readFile(ws.entryPoint);
        final scene = await tester.runAsync(() async {
          final session = QudsSession(
            policy: QudsExecutionPolicy.standard(
              maxSteps: 600000,
              timeout: const Duration(seconds: 12),
            ),
          )..attachWorkspace(ws);
          final initRes = await session.runProject(preferBytecode: true);
          if (!initRes.succeeded || initRes.lastGeometryScene == null) {
            paintFailures.add(
              '${tpl.id}: init failed (${initRes.error ?? "no geometry scene"})',
            );
            await session.dispose();
            return null;
          }
          final stepRes = await session.stepFrame(
            1.0 / 60.0,
            source: entrySrc,
            file: ws.entryPoint,
          );
          final sc = stepRes.succeeded && stepRes.lastGeometryScene != null
              ? stepRes.lastGeometryScene!
              : initRes.lastGeometryScene!;
          await session.dispose();
          return sc;
        });

        if (scene == null) continue;

        if (scene.primitives.length < 5) {
          paintFailures.add(
            '${tpl.id}: too few primitives (${scene.primitives.length})',
          );
        }
        if (tpl.id == 'game_nebula_boss_rush' && scene.primitives.length < 20) {
          paintFailures.add(
            'game_nebula_boss_rush expected >=20 rich primitives, got ${scene.primitives.length}',
          );
        }

        // Actually mount & paint the scene on a real 390x700 phone canvas!
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 700,
                child: QudsGeometryCanvas(
                  key: ValueKey('paint_${tpl.id}'),
                  scene: scene,
                  onDragPoint: (_, __, ___) {},
                  isDark: true,
                ),
              ),
            ),
          ),
        );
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
            'Paint failures (${paintFailures.length}/55):\n${paintFailures.join('\n')}',
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
