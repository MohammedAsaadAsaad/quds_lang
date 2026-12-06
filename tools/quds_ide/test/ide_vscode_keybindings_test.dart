// ignore_for_file: avoid_relative_lib_imports
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart' as ide;

Future<void> _sendChord(
  WidgetTester tester,
  List<LogicalKeyboardKey> modifiers,
  LogicalKeyboardKey key,
) async {
  for (final m in modifiers) {
    await tester.sendKeyDownEvent(m);
  }
  await tester.sendKeyDownEvent(key);
  await tester.sendKeyUpEvent(key);
  for (final m in modifiers.reversed) {
    await tester.sendKeyUpEvent(m);
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 120));
}

void main() {
  testWidgets(
      'Quds IDE VS Code Keybindings Parity — editor & workbench shortcuts behave like VS Code',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(ide.QudsIdeApp());
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      if (find.byKey(const Key('quds_code_textfield')).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 200));

    // Focus the primary Quds code editor.
    final tfFinder = find.byKey(const Key('quds_code_textfield'));
    expect(tfFinder, findsOneWidget);
    final tf = tester.widget<TextField>(tfFinder);
    final ctrl = tf.controller! as QudsSyntaxTextController;

    const sample = 'use quds:text as txt\n'
        'use quds:math show sqrt\n'
        '\n'
        'compute(x: int) -> int:\n'
        '  score = x + 1\n'
        '  total = score + score\n'
        '  return total\n';
    ctrl.value = const TextEditingValue(
      text: sample,
      selection: TextSelection.collapsed(offset: 0),
    );
    tf.focusNode!.requestFocus();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tf.focusNode!.hasFocus, isTrue);

    // 1. Ctrl+Enter: Insert Line Below WITHOUT splitting current line
    final scoreLineStart = ctrl.text.indexOf('  score = x + 1');
    ctrl.selection = TextSelection.collapsed(offset: scoreLineStart + 5);
    await tester.pump();
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft],
      LogicalKeyboardKey.enter,
    );
    expect(ctrl.text, contains('  score = x + 1\n  \n  total = score + score'));

    // 2. Ctrl+Shift+K: Delete that newly inserted blank line
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyK,
    );
    expect(ctrl.text, contains('  score = x + 1\n  total = score + score'));

    // 3. Ctrl+Shift+Enter: Insert Line Above
    final totalIdx = ctrl.text.indexOf('  total = score + score');
    ctrl.selection = TextSelection.collapsed(offset: totalIdx + 4);
    await tester.pump();
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.enter,
    );
    expect(ctrl.text, contains('  score = x + 1\n  \n  total = score + score'));
    // Clean up blank line again
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyK,
    );

    // 4. Ctrl+Shift+L: Select ALL occurrences of `score` (3 hits)
    final scoreWordIdx = ctrl.text.indexOf('score');
    ctrl.selection = TextSelection.collapsed(offset: scoreWordIdx + 2);
    await tester.pump();
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyL,
    );
    expect(ctrl.multiSelections.length, equals(3));
    // Esc clears multi-selection cleanly
    await _sendChord(tester, const [], LogicalKeyboardKey.escape);
    expect(ctrl.multiSelections, isEmpty);

    // 5. Ctrl+Shift+[ / Ctrl+Shift+]: Fold & Unfold block at caret
    final fnIdx = ctrl.text.indexOf('compute(x: int)');
    ctrl.selection = TextSelection.collapsed(offset: fnIdx + 2);
    await tester.pump();
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.bracketLeft,
    );
    expect(ctrl.text, contains('[fold:'));
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.bracketRight,
    );
    expect(ctrl.text, isNot(contains('[fold:')));
    expect(ctrl.text, contains('return total'));

    // 6. Shift+Alt+O: Organize Imports removes unused `quds:text`
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.altLeft],
      LogicalKeyboardKey.keyO,
    );
    expect(ctrl.text, isNot(contains('use quds:text as txt')));

    // 7. Ctrl+Shift+Z must NOT trigger Zen Mode (stays reserved for native Redo!)
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyZ,
    );
    expect(find.byKey(const Key('ide_zen_mode_surface')), findsNothing);

    // 8. Ctrl+Alt+Z toggles Zen Mode on and off
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.altLeft],
      LogicalKeyboardKey.keyZ,
    );
    expect(find.byKey(const Key('ide_zen_mode_surface')), findsOneWidget);
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.altLeft],
      LogicalKeyboardKey.keyZ,
    );
    expect(find.byKey(const Key('ide_zen_mode_surface')), findsNothing);

    // 9. Ctrl+Shift+M toggles Problems panel; Ctrl+` switches to Terminal/Shell
    // Problems panel starts open on tab 0 -> first Ctrl+Shift+M hides it,
    // second Ctrl+Shift+M opens it again.
    expect(find.byType(QudsWorkspaceProblemsPanel), findsOneWidget);
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyM,
    );
    expect(find.byType(QudsWorkspaceProblemsPanel), findsNothing);
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyM,
    );
    expect(find.byType(QudsWorkspaceProblemsPanel), findsOneWidget);

    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft],
      LogicalKeyboardKey.backquote,
    );
    expect(find.byType(QudsWorkspaceProblemsPanel), findsNothing);

    // 10. Shift+F12 opens Find All References & Call Hierarchy (not Peek!)
    final computeIdx = ctrl.text.indexOf('compute');
    ctrl.selection = TextSelection.collapsed(offset: computeIdx + 2);
    await tester.pump();
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.f12,
    );
    expect(find.byType(QudsReferencesAndHierarchyPanel), findsOneWidget);

    // 11. Ctrl+Shift+O opens Go to Symbol overlay (VS Code behavior)
    await _sendChord(
      tester,
      const [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyO,
    );
    expect(find.byType(QudsQuickOpenDialog), findsOneWidget);
    await _sendChord(tester, const [], LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 150));

    // 12. Keybindings catalog covers core VS Code entries accurately
    expect(qudsDefaultKeybindings.length, greaterThanOrEqualTo(45));
    expect(
      qudsDefaultKeybindings.any((e) => e.keys == 'Ctrl+Shift+M'),
      isTrue,
    );
    expect(
      qudsDefaultKeybindings.any((e) => e.keys == 'Ctrl+`'),
      isTrue,
    );
    expect(
      qudsDefaultKeybindings.any((e) => e.keys == 'Ctrl+Shift+L'),
      isTrue,
    );
  });
}
