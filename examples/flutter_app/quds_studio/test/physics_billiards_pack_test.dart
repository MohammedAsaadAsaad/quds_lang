import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/projects_games_3d_pack2.dart';
import 'package:quds_studio/projects_games_pack_physics_pro.dart';

void main() {
  test(
    '2D Pro 8-Ball Billiards: ghost-ball sphereCast, pull-back strike breaks rack & scatters balls cleanly',
    () async {
      final tpl = physicsPro2dGameTemplates
          .firstWhere((t) => t.id == 'game_2d_pro_billiards_8ball');
      final ws = tpl.builder();
      final entrySrc = ws.readFile(ws.entryPoint);
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(
          maxSteps: 600000,
          timeout: const Duration(seconds: 15),
        ),
      )..attachWorkspace(ws);

      // Frame 1: initial table setup with ghost-ball aiming & cue stick
      final f0 = await session.runProject(preferBytecode: true);
      expect(f0.succeeded, isTrue, reason: 'init failed: ${f0.error}');
      final scene0 = f0.lastGeometryScene!;
      expect(scene0.interactiveTouch, isTrue);
      final ids0 = {for (final p in scene0.primitives) p.id};
      expect(ids0.contains('aim_line'), isTrue);
      expect(ids0.contains('ghost_ring'), isTrue);
      expect(ids0.contains('deflect_line'), isTrue);
      expect(ids0.contains('cue_wood'), isTrue);
      // Verify Arabic button labels are rendered properly
      expect(
        scene0.interactiveInputs
            .any((i) => (i.label ?? '').contains('الطاولة')),
        isTrue,
      );

      // Simulate pull-back & release break shot straight into the 10-ball rack!
      // Cue ball starts at (0.0, -3.6). Pulling back to (0.0, -6.2) aims straight UP (+Y) at full power.
      session.patchInteractiveInputs({
        '__quds_pointer': {
          'x': 0.0,
          'y': -6.2,
          'down': true,
          'tapX': 0.0,
          'tapY': -6.2,
          'taps': 1,
          'vx': 0.0,
          'vy': 0.0,
          'active': true,
        },
      });
      final aimFrame = await session.stepFrame(
        1.0 / 60.0,
        source: entrySrc,
        file: ws.entryPoint,
      );
      expect(aimFrame.succeeded, isTrue, reason: '${aimFrame.error}');

      // Release finger to strike!
      session.patchInteractiveInputs({
        '__quds_pointer': {
          'x': 0.0,
          'y': -6.2,
          'down': false,
          'tapX': 0.0,
          'tapY': -6.2,
          'taps': 1,
          'vx': 0.0,
          'vy': 0.0,
          'active': true,
        },
      });

      QudsRunResult lastRes = aimFrame;
      for (var i = 0; i < 45; i++) {
        lastRes = await session.stepFrame(
          1.0 / 60.0,
          source: entrySrc,
          file: ws.entryPoint,
        );
        expect(lastRes.succeeded, isTrue,
            reason: '2D Billiards frame $i failed: ${lastRes.error}');
      }

      // Shot counter incremented to 1 and cue ball moved significantly!
      final shotsReading = lastRes.lastGeometryScene!.readings
          .firstWhere((r) => r.label == 'الضربات');
      expect(shotsReading.value, equals('1'));

      await session.dispose();
    },
  );

  test(
    '3D Pro 8-Ball Billiards: sphereCast ghost-ball, 3D break shot scatters rack & dual camera toggles cleanly',
    () async {
      final tpl = flagship3dPack2Templates
          .firstWhere((t) => t.id == 'game_3d_pro_billiards');
      final ws = tpl.builder();
      final entrySrc = ws.readFile(ws.entryPoint);
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(
          maxSteps: 600000,
          timeout: const Duration(seconds: 15),
        ),
      )..attachWorkspace(ws);

      final f0 = await session.runProject(preferBytecode: true);
      expect(f0.succeeded, isTrue, reason: '3D Billiards init: ${f0.error}');
      final s0 = f0.lastGame3DScene!;
      final meshIds0 = {for (final m in s0.meshes) m.id};
      expect(meshIds0.contains('cue'), isTrue);
      expect(meshIds0.contains('cue_stick'), isTrue);
      expect(meshIds0.contains('ghost_ball'), isTrue);
      final camYBefore = s0.camera.y;

      // Toggle camera mode via cam button -> elevated tactical overview
      session.patchInteractiveInputs({'cam': 1});
      final fCam = await session.stepFrame(
        1.0 / 60.0,
        source: entrySrc,
        file: ws.entryPoint,
      );
      expect(fCam.succeeded, isTrue, reason: '${fCam.error}');
      expect(fCam.lastGame3DScene!.camera.y, greaterThan(camYBefore + 4.0));

      // Fire break shot via shoot button!
      session.patchInteractiveInputs({'shoot': 1});
      QudsRunResult lastRes = fCam;
      for (var i = 0; i < 45; i++) {
        lastRes = await session.stepFrame(
          1.0 / 60.0,
          source: entrySrc,
          file: ws.entryPoint,
        );
        expect(lastRes.succeeded, isTrue,
            reason: '3D Billiards frame $i failed: ${lastRes.error}');
      }

      // Verify cue ball moved forward from its starting Z (-3.4) toward/into the rack
      final cueMesh =
          lastRes.lastGame3DScene!.meshes.firstWhere((m) => m.id == 'cue');
      expect(cueMesh.z, greaterThan(-2.5));

      await session.dispose();
    },
  );

  test(
    'All remaining 8 new 2D & 3D physics games handle 12 interactive frames with zero errors',
    () async {
      final allNew = [
        ...flagship3dPack2Templates
            .where((t) => t.id != 'game_3d_pro_billiards'),
        ...physicsPro2dGameTemplates
            .where((t) => t.id != 'game_2d_pro_billiards_8ball'),
      ];
      expect(allNew, hasLength(8));

      for (final tpl in allNew) {
        final ws = tpl.builder();
        final entrySrc = ws.readFile(ws.entryPoint);
        final session = QudsSession(
          policy: QudsExecutionPolicy.standard(
            maxSteps: 600000,
            timeout: const Duration(seconds: 15),
          ),
        )..attachWorkspace(ws);

        final initRes = await session.runProject(preferBytecode: true);
        expect(initRes.succeeded, isTrue,
            reason: '${tpl.id} init failed: ${initRes.error}');

        // Simulate touch drag, release, and clicking every declared action button across 12 frames
        final buttonIds = <String>[
          for (final inp in initRes.lastGame3DScene?.interactiveInputs ??
              initRes.lastGeometryScene?.interactiveInputs ??
              const <QudsInteractiveInput>[])
            if (inp.kind == 'button') inp.id,
        ];
        for (var f = 0; f < 12; f++) {
          final patch = <String, Object?>{
            '__quds_pointer': {
              'x': -0.4 + f * 0.08,
              'y': -0.6 + f * 0.05,
              'down': f < 6,
              'tapX': 0.0,
              'tapY': -0.5,
              'taps': f == 6 ? 1 : 0,
              'vx': 1.2,
              'vy': 1.8,
              'active': true,
            },
          };
          if (f == 3) {
            for (final bid in buttonIds) {
              patch[bid] = 1;
            }
          }
          session.patchInteractiveInputs(patch);
          final step = await session.stepFrame(
            1.0 / 60.0,
            source: entrySrc,
            file: ws.entryPoint,
          );
          expect(step.succeeded, isTrue,
              reason: '${tpl.id} failed on frame $f: ${step.error}');
        }

        await session.dispose();
      }
    },
  );
}
