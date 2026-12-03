import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/editor_widget.dart';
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

    testWidgets(
        'Desktop keyboard arrows & Space control QudsGamepadController and support custom rebinding',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        QudsGamepadKeyBindings.instance.resetDefaults();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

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
                isArabic: true,
                onTriggerButton: (b) => triggered.add(b.id),
              ),
            ),
          ),
        ),
      );

      // Default ArrowRight + Space + R trigger directional, A, and Reset!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      expect(triggered, equals(['dpad_right', 'jump', 'reset']));

      // Open Key Bindings customizer dialog and rebind Right -> KeyL
      await tester.tap(find.byKey(const Key('btn_gamepad_key_bindings')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quds_key_bindings_dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('rebind_right')));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();

      expect(
        QudsGamepadKeyBindings.instance.keyFor(QudsGamepadControl.right),
        equals(LogicalKeyboardKey.keyL),
      );

      // Close dialog and verify new custom KeyL triggers dpad_right
      await tester.tap(find.text('تم'));
      await tester.pumpAndSettle();
      triggered.clear();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyL);
      await tester.pump();
      expect(triggered, equals(['dpad_right']));
    });

    testWidgets(
        'Desktop keyboard arrows drive Analog Thumbstick smoothly and do NOT hijack focused TextField',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        QudsGamepadKeyBindings.instance.resetDefaults();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final stickEvents = <(double, double, bool)>[];
      final inputs = const [
        QudsInteractiveInput(
            id: 'jump', kind: 'button', label: '⬆️ قفز', value: 0),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const TextField(key: Key('code_input_guard')),
                const Spacer(),
                QudsGamepadController(
                  buttons: inputs,
                  isDark: true,
                  onTriggerButton: (_) {},
                  onAnalogStick: (x, y, down) => stickEvents.add((x, y, down)),
                ),
              ],
            ),
          ),
        ),
      );

      // Unfocused TextField -> ArrowLeft drives analog stick smoothly
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(stickEvents, isNotEmpty);
      expect(stickEvents.last.$1, lessThan(0));
      expect(stickEvents.last.$3, isTrue);

      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(stickEvents.last.$3, isFalse);

      // Focus TextField -> ArrowLeft must NOT trigger gamepad!
      stickEvents.clear();
      await tester.tap(find.byKey(const Key('code_input_guard')));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(stickEvents, isEmpty);
    });

    testWidgets(
        'QudsCodeEditorView shows cursor-anchored floating completion dropdown on desktop and supports keyboard navigation',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final engine = QudsEditorEngine();
      final ctrl = QudsSyntaxTextController(
        engine: engine,
        palette: QudsEditorThemePalette.dark(),
        text: 'import "quds:viz"\n',
      );
      ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
      final focus = FocusNode();
      addTearDown(() {
        ctrl.dispose();
        focus.dispose();
      });

      QudsCompletionItem? applied;
      const completions = [
        QudsCompletionItem(
          label: 'print',
          insertText: 'print()',
          kind: QudsCompletionKind.function,
          detail: 'Print value',
        ),
        QudsCompletionItem(
          label: 'printf',
          insertText: 'printf()',
          kind: QudsCompletionKind.function,
          detail: 'Formatted print',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QudsCodeEditorView(
              controller: ctrl,
              focusNode: focus,
              palette: QudsEditorThemePalette.dark(),
              analysis: engine.analyze(ctrl.text),
              breakpoints: const {},
              pausedLine: null,
              completions: completions,
              signatureHelp: null,
              onToggleBreakpoint: (_) {},
              onApplyCompletion: (item) => applied = item,
              onApplyQuickFix: (_) {},
              onSmartEnter: () {},
              onSmartTab: (_) {},
              onFormat: () {},
              onToggleComment: () {},
              isArabic: true,
            ),
          ),
        ),
      );

      // Simply focusing on an empty line must NOT open the popup!
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);

      // Actively typing `pri` opens the cursor-anchored floating popup
      await tester.enterText(find.byKey(const Key('quds_code_textfield')),
          'import "quds:viz"\npri');
      ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('desktop_completion_popup')), findsOneWidget);
      expect(find.byKey(const Key('completion_print')), findsOneWidget);
      expect(find.byKey(const Key('completion_printf')), findsOneWidget);

      // ArrowDown selects second item ('printf'), Enter accepts it AND hides the popup immediately!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(applied?.label, equals('printf'));
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);

      // Typing again re-opens the popup; Escape dismisses it cleanly
      await tester.enterText(find.byKey(const Key('quds_code_textfield')),
          'import "quds:viz"\npr');
      ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('desktop_completion_popup')), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);
    });

    testWidgets(
        'Quds Studio editor supports multi-format autocomplete (HTML/QHTML, CSS, JS, YAML, SQL, ENV) with cursor-anchored desktop dropdown',
        (tester) async {
      // 1. Multi-language engine parity + auto-trigger checks across formats
      expect(
        shouldAutoTriggerCompletion('\n', 1, QudsDocumentLanguage.quds),
        isFalse,
      );
      expect(
        shouldAutoTriggerCompletion('   ', 3, QudsDocumentLanguage.html),
        isFalse,
      );
      expect(
        shouldAutoTriggerCompletion('<di', 3, QudsDocumentLanguage.html),
        isTrue,
      );
      expect(
        shouldAutoTriggerCompletion(
            '.box { display: ', 16, QudsDocumentLanguage.css),
        isTrue,
      );
      expect(
        shouldAutoTriggerCompletion(
            'document.', 9, QudsDocumentLanguage.javascript),
        isTrue,
      );

      final htmlComps = completeMultiLanguageDocument(
        '<di',
        3,
        QudsDocumentLanguage.html,
        filePath: 'public/index.html',
      );
      final divItem = htmlComps.firstWhere((c) => c.label == '<div>');
      expect(divItem.insertText, equals('<div></div>'));
      expect(divItem.replaceLength, equals(3));
      expect(divItem.cursorOffset, equals(5));

      final qhtmlComps = completeMultiLanguageDocument(
        '<div q-',
        7,
        QudsDocumentLanguage.qhtml,
        filePath: 'app/index.qhtml',
      );
      expect(qhtmlComps.any((c) => c.label == 'q-get'), isTrue);

      final cssComps = completeMultiLanguageDocument(
        '.box { display: fl',
        18,
        QudsDocumentLanguage.css,
        filePath: 'public/app.css',
      );
      expect(cssComps.any((c) => c.label == 'flex'), isTrue);

      final jsComps = completeMultiLanguageDocument(
        'document.qu',
        11,
        QudsDocumentLanguage.javascript,
        filePath: 'public/app.js',
      );
      expect(jsComps.any((c) => c.label.contains('querySelector')), isTrue);

      final sqlComps = completeMultiLanguageDocument(
        'SEL',
        3,
        QudsDocumentLanguage.sql,
        filePath: 'db/schema.sql',
      );
      expect(sqlComps.any((c) => c.label.startsWith('SELECT')), isTrue);

      final yamlComps = completeMultiLanguageDocument(
        'sta',
        3,
        QudsDocumentLanguage.yaml,
        filePath: 'quds_web.yaml',
      );
      expect(yamlComps.any((c) => c.label.contains('startup')), isTrue);

      // 2. QudsCodeEditorView shows desktop floating dropdown while typing in non-.quds files too (HTML/QHTML)
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final engine = QudsEditorEngine();
      final ctrl = QudsSyntaxTextController(
        engine: engine,
        palette: QudsEditorThemePalette.dark(),
        language: StudioEditorLanguage.qhtml,
        text: '',
      );
      final focus = FocusNode();
      addTearDown(() {
        ctrl.dispose();
        focus.dispose();
      });

      QudsCompletionItem? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QudsCodeEditorView(
              controller: ctrl,
              focusNode: focus,
              palette: QudsEditorThemePalette.dark(),
              analysis: const QudsEditorAnalysis(
                highlights: [],
                diagnostics: [],
                symbols: [],
                foldRanges: [],
                validSyntax: true,
              ),
              breakpoints: const {},
              pausedLine: null,
              completions: htmlComps,
              signatureHelp: null,
              onToggleBreakpoint: (_) {},
              onApplyCompletion: (item) => picked = item,
              onApplyQuickFix: (_) {},
              onSmartEnter: () {},
              onSmartTab: (_) {},
              onFormat: () {},
              onToggleComment: () {},
              isArabic: true,
            ),
          ),
        ),
      );

      focus.requestFocus();
      await tester.pumpAndSettle();
      // Blank file must not show popup automatically
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);

      // Typing `<di` opens the popup; Tab accepts `<div>` and hides the popup immediately!
      await tester.enterText(
          find.byKey(const Key('quds_code_textfield')), '<di');
      ctrl.selection = const TextSelection.collapsed(offset: 3);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('desktop_completion_popup')), findsOneWidget);
      expect(find.byKey(const Key('completion_<div>')), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(picked?.label, equals('<div>'));
      expect(picked?.cursorOffset, equals(5));
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);
    });

    testWidgets(
        'use quds:math:: section completion preserves parent module and Ctrl+X cuts whole line only when nothing is selected',
        (tester) async {
      // 1. Section & member replaceLength preservation
      final secComps = completeMultiLanguageDocument(
        'use quds:math::',
        15,
        QudsDocumentLanguage.quds,
        filePath: 'main.quds',
      );
      final intervalItem = secComps.firstWhere((c) => c.label == 'interval');
      expect(intervalItem.replaceLength, equals(0));
      const src1 = 'use quds:math::';
      final applied1 = src1.replaceRange(
        src1.length - intervalItem.replaceLength!,
        src1.length,
        intervalItem.insertText,
      );
      expect(applied1, equals('use quds:math::interval'));

      final secPrefixComps = completeMultiLanguageDocument(
        'use quds:math::int',
        18,
        QudsDocumentLanguage.quds,
        filePath: 'main.quds',
      );
      final intervalPrefix =
          secPrefixComps.firstWhere((c) => c.label == 'interval');
      expect(intervalPrefix.replaceLength, equals(3));
      const src2 = 'use quds:math::int';
      final applied2 = src2.replaceRange(
        src2.length - intervalPrefix.replaceLength!,
        src2.length,
        intervalPrefix.insertText,
      );
      expect(applied2, equals('use quds:math::interval'));

      // 2. Ctrl+X cuts the full current line when selection is collapsed
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final engine = QudsEditorEngine();
      final ctrl = QudsSyntaxTextController(
        engine: engine,
        palette: QudsEditorThemePalette.dark(),
        text: 'line1 = 1\nline2 = 2\nline3 = 3',
      );
      final focus = FocusNode();
      addTearDown(() {
        ctrl.dispose();
        focus.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QudsCodeEditorView(
              controller: ctrl,
              focusNode: focus,
              palette: QudsEditorThemePalette.dark(),
              analysis: engine.analyze(ctrl.text),
              breakpoints: const {},
              pausedLine: null,
              completions: const [],
              signatureHelp: null,
              onToggleBreakpoint: (_) {},
              onApplyCompletion: (_) {},
              onApplyQuickFix: (_) {},
              onSmartEnter: () {},
              onSmartTab: (_) {},
              onFormat: () {},
              onToggleComment: () {},
              isArabic: true,
            ),
          ),
        ),
      );

      focus.requestFocus();
      await tester.pumpAndSettle();

      // Place caret inside `line2 = 2` with NO selection -> Ctrl+X cuts entire line 2
      ctrl.selection = const TextSelection.collapsed(offset: 14);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(ctrl.text, equals('line1 = 1\nline3 = 3'));

      // Now select ONLY `line1` (0..5) -> our line-cutter must NOT cut the whole line
      ctrl.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      // Line 1's ` = 1` remains intact (either untouched or standard cut removed only `line1`)
      expect(ctrl.text, contains(' = 1\nline3 = 3'));
    });
  });
}
