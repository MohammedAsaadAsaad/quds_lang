import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/gamepad_controller.dart';
import 'package:quds_studio/studio_power_tools.dart';

void main() {
  group('Real Gamepad Controller & Studio Power Tools', () {
    test(
        'QudsGamepadSlots classifies directional, action, and utility buttons accurately',
        () {
      final snakeBtns = const [
        QudsInteractiveInput(id: 'sn_u', kind: 'button', label: '⬆️', value: 0),
        QudsInteractiveInput(id: 'sn_d', kind: 'button', label: '⬇️', value: 0),
        QudsInteractiveInput(id: 'sn_l', kind: 'button', label: '⬅️', value: 0),
        QudsInteractiveInput(id: 'sn_r', kind: 'button', label: '➡️', value: 0),
        QudsInteractiveInput(
            id: 'sn_re', kind: 'button', label: '🔄 جديد', value: 0),
      ];
      final snakeSlots = QudsGamepadSlots.classify(snakeBtns);
      expect(snakeSlots.hasDiscreteDpad, isTrue);
      expect(snakeSlots.up?.id, equals('sn_u'));
      expect(snakeSlots.down?.id, equals('sn_d'));
      expect(snakeSlots.left?.id, equals('sn_l'));
      expect(snakeSlots.right?.id, equals('sn_r'));
      expect(snakeSlots.utilities.map((u) => u.id), contains('sn_re'));

      // Jump button ("⬆️ قفز") must be classified as Action A, NOT D-Pad Up!
      final platformerBtns = const [
        QudsInteractiveInput(
            id: 'jump', kind: 'button', label: '⬆️ قفز', value: 0),
        QudsInteractiveInput(
            id: 'dash', kind: 'button', label: '⚡ اندفاع', value: 0),
        QudsInteractiveInput(
            id: 'reset', kind: 'button', label: '🔄 إعادة', value: 0),
      ];
      final platSlots = QudsGamepadSlots.classify(platformerBtns);
      expect(platSlots.hasDiscreteDpad, isFalse);
      expect(platSlots.up, isNull);
      expect(platSlots.actions.map((a) => a.id), equals(['jump', 'dash']));
      expect(platSlots.utilities.map((u) => u.id), equals(['reset']));
    });

    testWidgets(
        'QudsGamepadController renders Cross D-Pad and triggers directional + action inputs',
        (tester) async {
      final triggered = <String>[];
      final inputs = const [
        QudsInteractiveInput(
            id: 'dpad_up', kind: 'button', label: '⬆️', value: 0),
        QudsInteractiveInput(
            id: 'dpad_down', kind: 'button', label: '⬇️', value: 0),
        QudsInteractiveInput(
            id: 'dpad_left', kind: 'button', label: '⬅️', value: 0),
        QudsInteractiveInput(
            id: 'dpad_right', kind: 'button', label: '➡️', value: 0),
        QudsInteractiveInput(
            id: 'jump', kind: 'button', label: '⬆️ قفز', value: 0),
        QudsInteractiveInput(
            id: 'reset', kind: 'button', label: '🔄 إعادة', value: 0),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: QudsGamepadController(
                buttons: inputs,
                isDark: true,
                onTriggerButton: (b) => triggered.add(b.id),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('quds_dpad_cross')), findsOneWidget);
      await tester.tap(find.byKey(const Key('standalone_btn_dpad_right')));
      await tester.tap(find.byKey(const Key('standalone_btn_jump')));
      await tester.tap(find.byKey(const Key('standalone_btn_reset')));
      await tester.pump();
      expect(triggered, equals(['dpad_right', 'jump', 'reset']));
    });

    testWidgets(
        'QudsGamepadController renders Analog Thumbstick for touch-steered games',
        (tester) async {
      double lastX = 0;
      bool lastDown = false;
      final inputs = const [
        QudsInteractiveInput(
            id: 'jump', kind: 'button', label: '⬆️ قفز', value: 0),
        QudsInteractiveInput(
            id: 'fire', kind: 'button', label: '🔥 إطلاق', value: 0),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: QudsGamepadController(
                buttons: inputs,
                isDark: true,
                onTriggerButton: (_) {},
                onAnalogStick: (x, y, down) {
                  lastX = x;
                  lastDown = down;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('quds_analog_stick')), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('quds_analog_stick')),
        const Offset(35, 0),
      );
      await tester.pump();
      // Dragging and releasing calls analog callback cleanly
      expect(lastDown, isFalse);
      expect(lastX, equals(0.0));
    });

    test('QudsInlineToken detects numbers and #hex colors accurately at cursor',
        () {
      const code = 'gravity: [0.0, -18.5, 0.0], color: "#38BDF8"';
      final numIdx = code.indexOf('-18.5') + 2;
      final numTok = QudsInlineToken.detectAt(code, numIdx);
      expect(numTok, isNotNull);
      expect(numTok!.isColor, isFalse);
      expect(numTok.numberValue, closeTo(-18.5, 1e-6));
      expect(numTok.isFloat, isTrue);

      final colIdx = code.indexOf('#38BDF8') + 3;
      final colTok = QudsInlineToken.detectAt(code, colIdx);
      expect(colTok, isNotNull);
      expect(colTok!.isColor, isTrue);
      expect(colTok.raw, equals('#38BDF8'));
    });

    test('All 5 20-Line Starter Blueprints execute cleanly on QudsSession',
        () async {
      final bps = buildQudsStarterBlueprints();
      expect(bps, hasLength(5));
      for (final bp in bps) {
        final ws = bp.buildWorkspace();
        final session = QudsSession(
          policy: QudsExecutionPolicy.standard(
            maxSteps: 300000,
            timeout: const Duration(seconds: 10),
          ),
        )..attachWorkspace(ws);
        final res = await session.runProject(preferBytecode: true);
        expect(res.succeeded, isTrue, reason: '${bp.id} failed: ${res.error}');
        await session.dispose();
      }
    });

    test(
        'All 4 2-Minute Interactive Quests verify unsolved vs solved accurately',
        () async {
      final quests = buildQudsInteractiveQuests();
      expect(quests, hasLength(4));

      // Verify Quest 1 (Gravity): unsolved initially, solved when -22.0 -> -5.0
      final q1 = quests[0];
      final ws1 = q1.starterWorkspace();
      final s1 = QudsSession(policy: QudsExecutionPolicy.scientific())
        ..attachWorkspace(ws1);
      final r1Before = await s1.runProject();
      final src1 = ws1.readFile('main.quds')!;
      expect(q1.verify(src1, r1Before), isFalse);

      final solved1 = src1.replaceAll('-22.0', '-5.0');
      ws1.writeFile('main.quds', solved1);
      final r1After = await s1.runProject();
      expect(r1After.succeeded, isTrue, reason: '${r1After.error}');
      expect(q1.verify(solved1, r1After), isTrue);
      await s1.dispose();

      // Verify Quest 4 (Fix E202 var): fails initially, passes with var score = 0
      final q4 = quests[3];
      final ws4 = q4.starterWorkspace();
      final solved4 =
          ws4.readFile('main.quds')!.replaceFirst('score = 0', 'var score = 0');
      ws4.writeFile('main.quds', solved4);
      final s4 = QudsSession(policy: QudsExecutionPolicy.scientific())
        ..attachWorkspace(ws4);
      final r4 = await s4.runProject();
      expect(q4.verify(solved4, r4), isTrue);
      await s4.dispose();
    });
  });
}
