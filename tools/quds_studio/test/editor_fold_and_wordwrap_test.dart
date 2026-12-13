import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds_studio/editor_widget.dart';
import 'package:quds_studio/studio_power_tools.dart';

RenderEditable _findRenderEditable(WidgetTester tester) {
  RenderEditable? found;
  void visit(RenderObject obj) {
    if (found != null) return;
    if (obj is RenderEditable) {
      found = obj;
      return;
    }
    obj.visitChildren(visit);
  }

  final tfRender =
      tester.renderObject(find.byKey(const Key('quds_code_textfield')));
  visit(tfRender);
  expect(found, isNotNull, reason: 'Expected RenderEditable inside TextField');
  return found!;
}

List<int> _lineStartOffsets(String text) {
  final starts = <int>[0];
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      starts.add(i + 1);
    }
  }
  return starts;
}

void main() {
  testWidgets(
      'Code folding truly collapses rows, shows real source line numbers, '
      'and supports sequential folding + auto-unfold jump', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const source = '''fn alpha():
  a = 1
  b = 2
  c = 3
  return a + b + c

fn beta():
  d = 10
  e = 20
  return d + e

print(alpha() + beta())''';

    final engine = QudsEditorEngine();
    final ctrl = QudsSyntaxTextController(
      text: source,
      engine: engine,
      palette: QudsEditorThemePalette.dark(),
    );
    final focusNode = FocusNode();
    final handle = QudsCodeEditorHandle();
    addTearDown(() {
      ctrl.dispose();
      focusNode.dispose();
    });

    final analysis = engine.analyze(source);
    // Trailing blank lines between alpha() and beta() must NOT be swallowed.
    expect(
      analysis.foldRanges.map((r) => (r.startLine, r.endLine)).toList(),
      containsAll([(1, 5), (7, 10)]),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: QudsCodeEditorView(
            controller: ctrl,
            focusNode: focusNode,
            editorHandle: handle,
            palette: QudsEditorThemePalette.dark(),
            analysis: analysis,
            completions: const [],
            signatureHelp: null,
            breakpoints: const {},
            pausedLine: null,
            isArabic: false,
            vscodeStyle: true,
            showMinimap: false,
            onToggleBreakpoint: (_) {},
            onApplyCompletion: (_) {},
            onApplyQuickFix: (_) {},
            onFormat: () {},
            onToggleComment: () {},
            onSmartTab: (_) {},
            onSmartEnter: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialHeight =
        tester.getSize(find.byKey(const Key('quds_code_textfield'))).height;
    final singleRowH = initialHeight / 12.0;
    expect(handle.totalLines, equals(12));
    for (var ln = 1; ln <= 12; ln++) {
      expect(find.byKey(Key('gutter_line_$ln')), findsOneWidget);
    }

    // 1. Fold fn alpha() (lines 1..5 -> hides 4 lines inline onto line 1)
    await tester.tap(find.byKey(const Key('fold_toggle_1')));
    await tester.pumpAndSettle();

    // Must truly occupy 8 lines (12 - 4), NOT 9 (no phantom extra marker line!)
    expect(ctrl.text.split('\n').length, equals(8));
    expect(handle.totalLines, equals(12));
    expect(handle.foldedCount, equals(1));

    final afterFirstFoldHeight =
        tester.getSize(find.byKey(const Key('quds_code_textfield'))).height;
    expect(
      (initialHeight - afterFirstFoldHeight - 4 * singleRowH).abs(),
      lessThan(1.5),
      reason: 'Folding 4 body lines must reclaim exactly 4 visual rows',
    );

    // Real source line numbers must remain visible (1, then 6..12; 2..5 hidden)
    expect(find.byKey(const Key('gutter_line_1')), findsOneWidget);
    for (var hidden = 2; hidden <= 5; hidden++) {
      expect(find.byKey(Key('gutter_line_$hidden')), findsNothing);
    }
    for (var visible = 6; visible <= 12; visible++) {
      expect(find.byKey(Key('gutter_line_$visible')), findsOneWidget);
    }
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('gutter_line_7')),
              matching: find.byType(Text),
            ),
          )
          .data,
      equals('7'),
    );

    // Moving cursor to `fn beta():` must report true source line 7 in status bar
    final betaOffset = ctrl.text.indexOf('fn beta():');
    ctrl.selection = TextSelection.collapsed(offset: betaOffset);
    await tester.pump();
    expect(handle.cursorLine, equals(7));

    // 2. Fold fn beta() (original lines 7..10 -> hides 3 lines) AFTER alpha is folded
    await tester.tap(find.byKey(const Key('fold_toggle_7')));
    await tester.pumpAndSettle();

    expect(ctrl.text.split('\n').length, equals(5));
    expect(handle.foldedCount, equals(2));
    expect(handle.totalLines, equals(12));
    for (final visible in [1, 6, 7, 11, 12]) {
      expect(find.byKey(Key('gutter_line_$visible')), findsOneWidget);
    }
    for (final hidden in [2, 3, 4, 5, 8, 9, 10]) {
      expect(find.byKey(Key('gutter_line_$hidden')), findsNothing);
    }

    // 3. Jumping to a line hidden inside beta() auto-unfolds beta() and lands on line 9
    handle.jumpToLine(9);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gutter_line_9')), findsOneWidget);
    expect(handle.cursorLine, equals(9));
    expect(handle.foldedCount, equals(1)); // alpha still folded!

    // 4. Unfold all restores byte-for-byte original source
    handle.unfoldAll();
    await tester.pumpAndSettle();
    expect(ctrl.text, equals(source));
    expect(handle.foldedCount, equals(0));
    expect(handle.totalLines, equals(12));
  });

  testWidgets(
      'Word Wrap keeps every gutter line number pixel-aligned with wrapped '
      'TextField lines on narrow mobile viewport', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const wrappedSource =
        'fn compute_circuit_voltage_drop(supply_voltage: double, resistance_one: double, resistance_two: double) -> double:\n'
        '  total_r = resistance_one + resistance_two\n'
        '\n'
        '  # تعليق عربي طويل جداً يختبر التفاف السطر مع اللغة العربية والإنجليزية داخل المحرر\n'
        '  endpoint = "https://example.quds.dev/api/v1/super_long_unbroken_identifier_segment_1234567890_abcdef"\n'
        '  return supply_voltage * (resistance_two / total_r)\n';

    final engine = QudsEditorEngine();
    final ctrl = QudsSyntaxTextController(
      text: wrappedSource,
      engine: engine,
      palette: QudsEditorThemePalette.dark(),
    );
    final focusNode = FocusNode();
    final handle = QudsCodeEditorHandle();
    addTearDown(() {
      ctrl.dispose();
      focusNode.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: QudsCodeEditorView(
            controller: ctrl,
            focusNode: focusNode,
            editorHandle: handle,
            palette: QudsEditorThemePalette.dark(),
            analysis: engine.analyze(wrappedSource),
            completions: const [],
            signatureHelp: null,
            breakpoints: const {},
            pausedLine: null,
            isArabic: true,
            vscodeStyle: true,
            showMinimap: false,
            onToggleBreakpoint: (_) {},
            onApplyCompletion: (_) {},
            onApplyQuickFix: (_) {},
            onFormat: () {},
            onToggleComment: () {},
            onSmartTab: (_) {},
            onSmartEnter: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enable Word Wrap
    handle.toggleWordWrap();
    await tester.pumpAndSettle();
    expect(handle.wordWrap, isTrue);

    final editable = _findRenderEditable(tester);
    final starts = _lineStartOffsets(ctrl.text);
    final totalLines = starts.length;
    expect(totalLines, equals(7));

    // Line 1 is long and MUST wrap onto multiple visual rows
    final line1GutterH =
        tester.getSize(find.byKey(const Key('gutter_line_1'))).height;
    final line2GutterH =
        tester.getSize(find.byKey(const Key('gutter_line_2'))).height;
    expect(
      line1GutterH,
      greaterThan(line2GutterH * 1.5),
      reason: 'Wrapped line 1 gutter row must expand to match wrapped text',
    );

    // Every single logical line's gutter top MUST match RenderEditable's exact caret Y
    for (var i = 0; i < totalLines; i++) {
      final lineNum = i + 1;
      final gutterTop =
          tester.getTopLeft(find.byKey(Key('gutter_line_$lineNum'))).dy;
      final caretRect =
          editable.getLocalRectForCaret(TextPosition(offset: starts[i]));
      final editableLineTop = editable.localToGlobal(caretRect.topLeft).dy;
      expect(
        (gutterTop - editableLineTop).abs(),
        lessThan(1.0),
        reason:
            'Line $lineNum gutter Y ($gutterTop) drifted from editable Y ($editableLineTop)',
      );
    }

    // Total gutter height must match total TextField height (zero trailing gap/overflow)
    final firstGutterTop =
        tester.getTopLeft(find.byKey(const Key('gutter_line_1'))).dy;
    final lastGutterBottom =
        tester.getBottomLeft(find.byKey(Key('gutter_line_$totalLines'))).dy;
    final totalGutterH = lastGutterBottom - firstGutterTop;
    expect(
      (totalGutterH - editable.size.height).abs(),
      lessThan(1.5),
      reason:
          'Total gutter height ($totalGutterH) must equal wrapped editable height (${editable.size.height})',
    );

    // Fold line 1 while Word Wrap is STILL ON and re-verify alignment!
    await tester.tap(find.byKey(const Key('fold_toggle_1')));
    await tester.pumpAndSettle();

    final foldedEditable = _findRenderEditable(tester);
    final foldedStarts = _lineStartOffsets(ctrl.text);
    // Lines 1..6 folded into line 1, leaving line 1 and trailing blank line 7
    expect(foldedStarts.length, equals(2));
    final visibleOrigLines = [1, 7];
    for (var i = 0; i < visibleOrigLines.length; i++) {
      final orig = visibleOrigLines[i];
      final gutterTop =
          tester.getTopLeft(find.byKey(Key('gutter_line_$orig'))).dy;
      final caretRect = foldedEditable
          .getLocalRectForCaret(TextPosition(offset: foldedStarts[i]));
      final editableLineTop =
          foldedEditable.localToGlobal(caretRect.topLeft).dy;
      expect(
        (gutterTop - editableLineTop).abs(),
        lessThan(1.0),
        reason:
            'Folded+wrapped line $orig gutter Y ($gutterTop) drifted from editable Y ($editableLineTop)',
      );
    }
  });

  testWidgets(
      'Word Wrap stays pixel-aligned under RTL Arabic IDE, 1.25x Android '
      'textScaler, OverviewRuler, zoom-in, and 20+ mixed wrapped lines',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(380, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final lines = <String>[
      'use quds:math as math',
      '',
      'fn simulate_long_network_analysis(voltage_source: double, load_resistance: double, internal_ohm: double, samples: int) -> double:',
      '  # اختبار شامل للالتفاف المتعدد مع النصوص العربية والانجليزية الطويلة جداً في بيئة تطوير قدس',
      '  var total_power = 0.0',
      '  for step in 0..samples:',
      '    current_amp = voltage_source / (load_resistance + internal_ohm + step * 0.00125)',
      '    instantaneous_watt = current_amp * current_amp * load_resistance + math.sin(step * 0.15) * 0.0001',
      '    total_power = total_power + instantaneous_watt',
      '',
      '  summary = "Voltage={voltage_source}V | Load={load_resistance}Ohm | Internal={internal_ohm}Ohm | Power={total_power}W"',
      '  print(summary)',
      '  return total_power / samples',
      '',
      'result = simulate_long_network_analysis(12.5, 470.0, 2.2, 64)',
      'print("Final average dissipated power across resistor network = {result}")',
    ];
    final src = lines.join('\n');

    final engine = QudsEditorEngine();
    final ctrl = QudsSyntaxTextController(
      text: src,
      engine: engine,
      palette: QudsEditorThemePalette.dark(),
    );
    final focusNode = FocusNode();
    final handle = QudsCodeEditorHandle();
    addTearDown(() {
      ctrl.dispose();
      focusNode.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.25)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: Scaffold(
          body: QudsCodeEditorView(
            controller: ctrl,
            focusNode: focusNode,
            editorHandle: handle,
            palette: QudsEditorThemePalette.dark(),
            analysis: engine.analyze(src),
            completions: const [],
            signatureHelp: null,
            breakpoints: const {5, 11},
            pausedLine: 8,
            isArabic: true,
            vscodeStyle: true,
            showMinimap: true,
            showOverviewRuler: true,
            onToggleBreakpoint: (_) {},
            onApplyCompletion: (_) {},
            onApplyQuickFix: (_) {},
            onFormat: () {},
            onToggleComment: () {},
            onSmartTab: (_) {},
            onSmartEnter: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    handle.toggleWordWrap();
    handle.zoomIn();
    handle.zoomIn();
    await tester.pumpAndSettle();

    final editable = _findRenderEditable(tester);
    final starts = _lineStartOffsets(ctrl.text);
    expect(starts.length, equals(lines.length));

    for (var i = 0; i < starts.length; i++) {
      final lineNum = i + 1;
      final gutterTop =
          tester.getTopLeft(find.byKey(Key('gutter_line_$lineNum'))).dy;
      final caretRect =
          editable.getLocalRectForCaret(TextPosition(offset: starts[i]));
      final editableLineTop = editable.localToGlobal(caretRect.topLeft).dy;
      expect(
        (gutterTop - editableLineTop).abs(),
        lessThan(1.0),
        reason:
            'Scaled RTL line $lineNum gutter Y ($gutterTop) != editable Y ($editableLineTop)',
      );
    }

    final firstGutterTop =
        tester.getTopLeft(find.byKey(const Key('gutter_line_1'))).dy;
    final lastGutterBottom =
        tester.getBottomLeft(find.byKey(Key('gutter_line_${lines.length}'))).dy;
    expect(
      ((lastGutterBottom - firstGutterTop) - editable.size.height).abs(),
      lessThan(1.5),
    );
  });

  testWidgets(
      'Fold state survives unmount/remount, pill tap unfolds cleanly, '
      'editing a folded badge auto-unfolds losslessly, and mobile chevron does not leak to breakpoints',
      (tester) async {
    tester.view.physicalSize = const Size(824, 1640);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const source = '''fn compute(n: int) -> int:
  var total = 0
  var i = 0
  while i < n:
    total += i
    i += 1
  return total

print(compute(10))''';

    final engine = QudsEditorEngine();
    final ctrl = QudsSyntaxTextController(
      text: source,
      engine: engine,
      palette: QudsEditorThemePalette.dark(),
    );
    final focusNode = FocusNode();
    final handle = QudsCodeEditorHandle();
    final toggledBreakpoints = <int>[];
    addTearDown(() {
      ctrl.dispose();
      focusNode.dispose();
    });

    final analysis = engine.analyze(source);

    Widget buildView() => MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: QudsCodeEditorView(
              controller: ctrl,
              focusNode: focusNode,
              editorHandle: handle,
              palette: QudsEditorThemePalette.dark(),
              analysis: analysis,
              completions: const [],
              signatureHelp: null,
              breakpoints: const {},
              pausedLine: null,
              isArabic: true,
              vscodeStyle: true,
              showMinimap: false,
              onToggleBreakpoint: toggledBreakpoints.add,
              onApplyCompletion: (_) {},
              onApplyQuickFix: (_) {},
              onFormat: () {},
              onToggleComment: () {},
              onSmartTab: (_) {},
              onSmartEnter: () {},
            ),
          ),
        );

    await tester.pumpWidget(buildView());
    await tester.pumpAndSettle();

    // 1. Mobile fold chevron has wide hitbox and never leaks into breakpoint toggle.
    final foldSize = tester.getSize(find.byKey(const Key('fold_toggle_4')));
    expect(foldSize.width, greaterThanOrEqualTo(20.0));
    await tester.tap(find.byKey(const Key('fold_toggle_4')));
    await tester.pumpAndSettle();
    expect(toggledBreakpoints, isEmpty);
    expect(ctrl.foldManager.foldedCount, equals(1));
    expect(ctrl.unfoldedText, equals(source));

    // 2. Unmount QudsCodeEditorView completely (simulating mobile tab switch) and remount.
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: Text('Other Tab'))));
    await tester.pump();
    await tester.pumpWidget(buildView());
    await tester.pumpAndSettle();

    // Fold must still be tracked and cleanly unfoldable after remount!
    expect(ctrl.foldManager.foldedCount, equals(1));
    expect(ctrl.unfoldedText, equals(source));
    expect(find.byKey(const Key('fold_toggle_4')), findsOneWidget);

    // 3. Tapping inside the `# ▸ ... [fold:1]` pill auto-unfolds losslessly.
    final badgeStart = ctrl.text.indexOf('# ▸');
    expect(badgeStart, greaterThan(0));
    ctrl.selection = TextSelection.collapsed(offset: badgeStart + 4);
    await tester.pump();
    expect(ctrl.foldManager.foldedCount, equals(0));
    expect(ctrl.text, equals(source));

    // 4. Fold again and verify QudsSmartEditFormatter auto-unfolds on Backspace/Enter touching badge
    // instead of deleting hidden lines!
    await tester.tap(find.byKey(const Key('fold_toggle_4')));
    await tester.pumpAndSettle();
    expect(ctrl.foldManager.foldedCount, equals(1));
    final foldedText = ctrl.text;
    final formatter =
        QudsSmartEditFormatter(engine, foldManager: ctrl.foldManager);
    final lineEnd = foldedText.indexOf('\n', foldedText.indexOf('[fold:'));
    final afterBackspace = formatter.formatEditUpdate(
      TextEditingValue(
        text: foldedText,
        selection: TextSelection.collapsed(offset: lineEnd),
      ),
      TextEditingValue(
        text: foldedText.replaceRange(lineEnd - 1, lineEnd, ''),
        selection: TextSelection.collapsed(offset: lineEnd - 1),
      ),
    );
    expect(afterBackspace.text, equals(source));
    expect(ctrl.foldManager.foldedCount, equals(0));
  });

  testWidgets(
      'Compact Diagnostics Notification Badge on mobile opens Quick Fix sheet '
      'and QudsSmartEditFormatter preserves active IME composing ranges',
      (tester) async {
    tester.view.physicalSize = const Size(824, 1640);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const badSource = 'count = 10\ncount = 20\nprint(count)\n';
    final engine = QudsEditorEngine();
    final ctrl = QudsSyntaxTextController(
      text: badSource,
      engine: engine,
      palette: QudsEditorThemePalette.dark(),
    );
    final focusNode = FocusNode();
    QudsQuickFix? appliedFix;
    addTearDown(() {
      ctrl.dispose();
      focusNode.dispose();
    });

    final analysis = engine.analyze(badSource);
    expect(analysis.diagnostics, isNotEmpty);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: QudsCodeEditorView(
            controller: ctrl,
            focusNode: focusNode,
            palette: QudsEditorThemePalette.dark(),
            analysis: analysis,
            completions: const [],
            signatureHelp: null,
            breakpoints: const {},
            pausedLine: null,
            isArabic: true,
            vscodeStyle: true,
            showHeaderBar: false,
            showQuickKeys: true,
            showMinimap: false,
            onToggleBreakpoint: (_) {},
            onApplyCompletion: (_) {},
            onApplyQuickFix: (fx) => appliedFix = fx,
            onFormat: () {},
            onToggleComment: () {},
            onSmartTab: (_) {},
            onSmartEnter: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Mobile defaults to compact Diagnostics Notification Badge (no bulky bottom bar)
    expect(find.byKey(const Key('btn_diagnostics_badge')), findsOneWidget);
    expect(find.byKey(const Key('btn_quick_fix')), findsNothing);

    await tester.tap(find.byKey(const Key('btn_diagnostics_badge')));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const Key('diagnostics_quick_fix_sheet')), findsOneWidget);
    expect(find.textContaining('E202'), findsOneWidget);
    expect(find.byKey(const Key('btn_quick_fix')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_quick_fix')));
    await tester.pumpAndSettle();
    expect(appliedFix, isNotNull);

    // Active IME composing range passes through QudsSmartEditFormatter untouched
    final formatter = QudsSmartEditFormatter(engine);
    const oldVal = TextEditingValue(
      text: 'x = ',
      selection: TextSelection.collapsed(offset: 4),
    );
    const composingVal = TextEditingValue(
      text: 'x = "',
      selection: TextSelection.collapsed(offset: 5),
      composing: TextRange(start: 4, end: 5),
    );
    expect(
        formatter.formatEditUpdate(oldVal, composingVal), equals(composingVal));
  });

  testWidgets(
      'Docked Diagnostics panel scrolls tapped line strictly above panel and '
      'stays open with live refreshed diagnostics after Quick Fix',
      (tester) async {
    tester.view.physicalSize = const Size(824, 1640);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final buf = StringBuffer()
      ..writeln('demo_many_warnings() -> int:')
      ..writeln('  var first_val = 10')
      ..writeln('  sum0 = first_val + 1');
    for (var i = 0; i < 36; i++) {
      buf.writeln('  # filler comment line $i for vertical scrolling');
    }
    buf
      ..writeln('  var deep_val = 42')
      ..writeln('  return sum0 + deep_val')
      ..writeln('')
      ..writeln('print(demo_many_warnings())');

    final engine = QudsEditorEngine();
    final ctrl = QudsSyntaxTextController(
      text: buf.toString(),
      engine: engine,
      palette: QudsEditorThemePalette.dark(),
    );
    final focusNode = FocusNode();
    addTearDown(() {
      ctrl.dispose();
      focusNode.dispose();
    });

    var analysis = engine.analyze(ctrl.text, includeWarnings: true);
    ctrl.diagnostics = analysis.diagnostics;
    expect(
      analysis.diagnostics.where((d) => d.code == 'W004').length,
      equals(2),
    );

    late StateSetter hostSetState;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              hostSetState = setState;
              return QudsCodeEditorView(
                controller: ctrl,
                focusNode: focusNode,
                palette: QudsEditorThemePalette.dark(),
                analysis: analysis,
                completions: const [],
                signatureHelp: null,
                breakpoints: const {},
                pausedLine: null,
                isArabic: true,
                vscodeStyle: true,
                showHeaderBar: false,
                showQuickKeys: true,
                showMinimap: false,
                onToggleBreakpoint: (_) {},
                onApplyCompletion: (_) {},
                onApplyQuickFix: (fx) {
                  final updated = engine.applyEdits(ctrl.text, fx.edits);
                  ctrl.value = TextEditingValue(
                    text: updated,
                    selection: TextSelection.collapsed(
                      offset:
                          fx.edits.first.startOffset.clamp(0, updated.length),
                    ),
                  );
                  analysis = engine.analyze(updated, includeWarnings: true);
                  ctrl.diagnostics = analysis.diagnostics;
                  hostSetState(() {});
                },
                onFormat: () {},
                onToggleComment: () {},
                onSmartTab: (_) {},
                onSmartEnter: () {},
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Open inline docked Diagnostics panel via compact notification badge
    await tester.tap(find.byKey(const Key('btn_diagnostics_badge')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('diagnostics_quick_fix_sheet')),
      findsOneWidget,
    );
    expect(focusNode.hasFocus, isFalse);

    // 2. Tap the second diagnostic (line 40: deep_val) -> panel MUST stay open,
    //    keyboard focus MUST stay off, and gutter_line_40 MUST scroll strictly
    //    ABOVE the top edge of diagnostics_quick_fix_sheet!
    final deepLine =
        analysis.diagnostics.lastWhere((d) => d.code == 'W004').line;
    expect(deepLine, greaterThanOrEqualTo(38));

    final panelScrollable = find.descendant(
      of: find.byKey(const Key('diagnostics_quick_fix_sheet')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('diag_item_1')),
      100.0,
      scrollable: panelScrollable.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('diag_item_1')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('diagnostics_quick_fix_sheet')),
      findsOneWidget,
      reason: 'Tapping a diagnostic item must keep the Diagnostics panel open.',
    );
    expect(
      focusNode.hasFocus,
      isFalse,
      reason: 'Tapping a diagnostic item must not pop up the mobile keyboard.',
    );
    final panelTop = tester
        .getTopLeft(find.byKey(const Key('diagnostics_quick_fix_sheet')))
        .dy;
    final lineRect = tester.getRect(find.byKey(Key('gutter_line_$deepLine')));
    expect(
      lineRect.top,
      greaterThanOrEqualTo(0.0),
      reason: 'Target line $deepLine scrolled above top of viewport.',
    );
    expect(
      lineRect.bottom,
      lessThanOrEqualTo(panelTop + 1.0),
      reason:
          'Target line $deepLine bottom (${lineRect.bottom}) must sit strictly ABOVE Diagnostics panel top ($panelTop).',
    );

    // 3. Tap Quick Fix on the first warning -> panel MUST stay open and live-update
    //    from 2 warnings to 1 warning immediately!
    await tester.scrollUntilVisible(
      find.byKey(const Key('btn_quick_fix')),
      -100.0,
      scrollable: panelScrollable.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_quick_fix')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('diagnostics_quick_fix_sheet')),
      findsOneWidget,
      reason: 'Tapping Quick Fix must keep the Diagnostics panel open.',
    );
    expect(
        analysis.diagnostics.where((d) => d.code == 'W004').length, equals(1));
    expect(find.textContaining('1 تحذير'), findsOneWidget);
    expect(find.byKey(const Key('btn_quick_fix')), findsOneWidget);

    // 4. Tap Quick Fix once more to resolve the last warning -> panel stays open
    //    displaying clean confirmation while notification badge disappears!
    await tester.tap(find.byKey(const Key('btn_quick_fix')));
    await tester.pumpAndSettle();

    expect(analysis.diagnostics, isEmpty);
    expect(find.byKey(const Key('btn_diagnostics_badge')), findsNothing);
    expect(
      find.byKey(const Key('diagnostics_quick_fix_sheet')),
      findsOneWidget,
    );
    expect(find.text('سليم ✓'), findsOneWidget);

    // 5. Close button cleanly dismisses the docked panel
    await tester.tap(find.byKey(const Key('btn_close_diagnostics_panel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('diagnostics_quick_fix_sheet')), findsNothing);
  });

  testWidgets(
      'Collapsing deep if/else & ui.page(...) blocks in >50-line virtualized '
      'gutter (wrapped & unwrapped) never throws or grey-screens, and JSON '
      'blocks are foldable too', (tester) async {
    tester.view.physicalSize = const Size(412, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final srcBuf = StringBuffer()
      ..writeln('use quds:ui as ui')
      ..writeln('render(st: Map) -> Map:');
    for (var i = 1; i <= 35; i++) {
      srcBuf.writeln('  v$i = $i');
    }
    srcBuf
      ..writeln('  if st["mode"] == "a":')
      ..writeln('    x = 1')
      ..writeln('    y = 2')
      ..writeln('    z = 3')
      ..writeln('  else if st["mode"] == "b":')
      ..writeln('    x = 4')
      ..writeln('    y = 5')
      ..writeln('  else:')
      ..writeln('    x = 6')
      ..writeln('    y = 7')
      ..writeln('  return ui.page(')
      ..writeln('    title: "Demo",')
      ..writeln('    body: ui.column(')
      ..writeln('      children: [')
      ..writeln('        ui.text("hello"),')
      ..writeln('      ]')
      ..writeln('    )')
      ..writeln('  )');

    final source = srcBuf.toString();
    final engine = QudsEditorEngine();
    final ctrl = QudsSyntaxTextController(
      text: source,
      engine: engine,
      palette: QudsEditorThemePalette.dark(),
    );
    final focusNode = FocusNode();
    final handle = QudsCodeEditorHandle();
    addTearDown(() {
      ctrl.dispose();
      focusNode.dispose();
    });

    final analysis = engine.analyze(source, includeWarnings: true);
    ctrl.diagnostics = analysis.diagnostics;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: QudsCodeEditorView(
            controller: ctrl,
            focusNode: focusNode,
            editorHandle: handle,
            palette: QudsEditorThemePalette.dark(),
            analysis: analysis,
            completions: const [],
            signatureHelp: null,
            breakpoints: const {},
            pausedLine: null,
            isArabic: true,
            vscodeStyle: true,
            showMinimap: false,
            enableStickyScroll: true,
            compactDiagnostics: true,
            onToggleBreakpoint: (_) {},
            onApplyCompletion: (_) {},
            onApplyQuickFix: (_) {},
            onSmartEnter: () {},
            onSmartTab: (_) {},
            onFormat: () {},
            onToggleComment: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollFinder = find
        .descendant(
          of: find.byType(QudsCodeEditorView),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    final sc = tester.widget<SingleChildScrollView>(scrollFinder).controller!;

    // Test collapsing if (L38), else if (L42), else (L45), ui.page( (L48),
    // ui.column( (L50), and children: [ (L51) while scrolled to the bottom!
    for (final wrap in [false, true]) {
      if (handle.wordWrap != wrap) {
        handle.toggleWordWrap();
        await tester.pumpAndSettle();
      }
      for (final targetLine in [38, 42, 45, 48, 50, 51]) {
        sc.jumpTo(sc.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final toggle = find.byKey(Key('fold_toggle_$targetLine'));
        expect(toggle, findsOneWidget,
            reason: 'Line $targetLine must be foldable (wrap=$wrap)');
        await tester.tap(toggle);
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: 'Immediate frame after folding L$targetLine (wrap=$wrap)');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull,
            reason: 'Settled after folding L$targetLine (wrap=$wrap)');
        expect(ctrl.unfoldedText, equals(source));

        // Verify buildTextSpan plain-text length invariant
        final ctx = tester.element(find.byType(QudsCodeEditorView));
        final span = ctrl.buildTextSpan(
          context: ctx,
          style: const TextStyle(fontSize: 13),
          withComposing: true,
        );
        expect(span.toPlainText(), equals(ctrl.text));

        // Verify fold badge numbers are NOT picked up by inline value scrubber
        final badgeIdx = ctrl.text.indexOf('[fold:');
        expect(badgeIdx, greaterThan(0));
        expect(QudsInlineToken.detectAt(ctrl.text, badgeIdx + 6), isNull);

        // Unfold cleanly
        await tester.tap(find.byKey(Key('fold_toggle_$targetLine')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(ctrl.text, equals(source));
      }
    }

    // Verify QudsStickyScrollBar safely deduplicates duplicate-line scopes
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: QudsStickyScrollBar(
            scopes: const [
              QudsStickyScope(
                line: 5,
                endLine: 20,
                kind: 'if',
                headerText: 'if a: if b:',
                depth: 0,
              ),
              QudsStickyScope(
                line: 5,
                endLine: 20,
                kind: 'if',
                headerText: 'if a: if b:',
                depth: 1,
              ),
            ],
            isDark: true,
            onJumpToLine: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Verify non-Quds JSON & Dart fold range computation
    const jsonDoc = '{\n  "a": [\n    1,\n    2\n  ]\n}';
    final jsonAnalysis = analyzeJsonDocument(jsonDoc);
    expect(
      jsonAnalysis.foldRanges.map((r) => (r.startLine, r.endLine)).toList(),
      equals([(1, 6), (2, 5)]),
    );
    const dartDoc = 'void main() {\n  if (true) {\n    print(1);\n  }\n}';
    final dartFolds =
        computeGenericFoldRanges(dartDoc, StudioEditorLanguage.dart);
    expect(
      dartFolds.map((r) => (r.startLine, r.endLine)).toList(),
      equals([(1, 5), (2, 4)]),
    );
  });
}
