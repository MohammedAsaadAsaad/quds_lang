import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:qudspad/main.dart';
import 'package:qudspad/qudspad_code_editor.dart';
import 'package:qudspad/qudspad_examples.dart';
import 'package:qudspad/qudspad_share_codec.dart';
import 'package:qudspad/qudspad_workbench_page.dart';

void main() {
  test(
      'QudsSmartIndentFormatter preserves block indent and auto-indents after :',
      () {
    final formatter = QudsSmartIndentFormatter();

    // 1. Enter inside an indented block preserves 2-space block indentation
    const src1 = 'main() -> void:\n  print("Doubled")\n  print("Total")';
    final pos1 = src1.indexOf('\n  print("Total")');
    final res1 = formatter.formatEditUpdate(
      TextEditingValue(
        text: src1,
        selection: TextSelection.collapsed(offset: pos1),
      ),
      TextEditingValue(
        text: '${src1.substring(0, pos1)}\n${src1.substring(pos1)}',
        selection: TextSelection.collapsed(offset: pos1 + 1),
      ),
    );
    expect(
      res1.text,
      equals('main() -> void:\n  print("Doubled")\n  \n  print("Total")'),
    );
    expect(res1.selection.baseOffset, equals(pos1 + 3));

    // 2. Enter right after a `:` block header adds +2 spaces
    const src2 = 'main() -> void:\n  if true:';
    final res2 = formatter.formatEditUpdate(
      const TextEditingValue(
        text: src2,
        selection: TextSelection.collapsed(offset: src2.length),
      ),
      const TextEditingValue(
        text: '$src2\n',
        selection: TextSelection.collapsed(offset: src2.length + 1),
      ),
    );
    expect(res2.text, equals('$src2\n    '));
    expect(res2.selection.baseOffset, equals(src2.length + 5));

    // 3. Typing `:` on `    else` auto-dedents to `  else:`
    const src3 = 'main() -> void:\n  if x > 0:\n    print(x)\n    else';
    final res3 = formatter.formatEditUpdate(
      const TextEditingValue(
        text: src3,
        selection: TextSelection.collapsed(offset: src3.length),
      ),
      const TextEditingValue(
        text: '$src3:',
        selection: TextSelection.collapsed(offset: src3.length + 1),
      ),
    );
    expect(
      res3.text,
      equals('main() -> void:\n  if x > 0:\n    print(x)\n  else:'),
    );

    // 4. Smart backspace inside leading indentation removes 2 spaces
    const src4 = 'main() -> void:\n    ';
    final res4 = formatter.formatEditUpdate(
      const TextEditingValue(
        text: src4,
        selection: TextSelection.collapsed(offset: src4.length),
      ),
      TextEditingValue(
        text: src4.substring(0, src4.length - 1),
        selection: TextSelection.collapsed(offset: src4.length - 1),
      ),
    );
    expect(res4.text, equals('main() -> void:\n  '));
    expect(res4.selection.baseOffset, equals(src4.length - 2));
  });

  test('URL share codec round-trips Quds snippets cleanly', () {
    const sample = 'main() -> void:\n  print("مرحباً Quds!")\n';
    final url = buildQudsPadShareUrl(
      Uri.parse('https://mohammedasaadasaad.github.io/quds_lang/'),
      sample,
    );
    expect(url, contains('#code='));
    final decoded = extractShareCodeFromUri(Uri.parse(url));
    expect(decoded, equals(sample));
  });

  test('All curated QudsPad examples run with zero runtime or preview errors',
      () async {
    for (final ex in qudsPadExamples) {
      final preview = previewQudsAsDart(ex.source, fileName: '${ex.id}.quds');
      expect(
        preview.errors,
        isEmpty,
        reason: 'Dart preview syntax errors in ${ex.id}: ${preview.errors}',
      );
      expect(preview.dartCode, isNotEmpty);

      final session = QudsSession(
        policy: QudsExecutionPolicy.scientific(),
        hostModules: [
          buildQudsVizModule(),
          buildQudsDecoratorsModule(),
          buildQudsPhysicsModule(),
          buildQudsEngine3DModule(),
          buildQudsDataModule(),
          buildQudsPenModule(),
          buildQudsUiModule(),
        ],
      );
      var runnable = ex.source;
      if (RegExp(r'^main\s*\(\s*\)\s+async\b', multiLine: true)
          .hasMatch(runnable)) {
        runnable = '$runnable\nawait main()\n';
      } else if (RegExp(r'^main\s*\(\s*\)', multiLine: true)
          .hasMatch(runnable)) {
        runnable = '$runnable\nmain()\n';
      }
      final res = await session.run(runnable, file: '${ex.id}.quds');
      expect(
        res.succeeded,
        isTrue,
        reason: 'Example "${ex.id}" failed: ${res.error}',
      );
      expect(
        res.printedLines,
        isNotEmpty,
        reason: 'Example "${ex.id}" produced no console output',
      );
    }
  });

  testWidgets(
      'QudsPad boots with Hello World, runs immediately, and switches tabs cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsPadApp());
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Hello World output is shown immediately
    expect(find.textContaining('Hello, World! Welcome to Quds.'), findsWidgets);
    expect(find.textContaining('Total   : 30'), findsOneWidget);

    // Switch to Generated Dart tab
    await tester.tap(find.byKey(const Key('qudspad_tab_dart')));
    await tester.pumpAndSettle();
    expect(find.textContaining('String greet(String name)'), findsOneWidget);
    expect(find.byKey(const Key('qudspad_conciseness_badge')), findsOneWidget);

    // Value Class example generates full copyWith / == / hashCode / toJson preview
    final invoiceEx = qudsPadExamples.firstWhere(
      (e) => e.id == 'value_class_pattern',
    );
    final invoiceDart = previewQudsAsDart(invoiceEx.source);
    expect(invoiceDart.dartCode, contains('Invoice copyWith('));
    expect(invoiceDart.dartCode, contains('bool operator ==(Object other)'));
    expect(invoiceDart.dartCode, contains('Map<String, dynamic> toJson()'));

    // Switch to Arabic & Light theme cleanly
    await tester.tap(find.byKey(const Key('qudspad_lang_btn')));
    await tester.pumpAndSettle();
    expect(find.text('تشغيل'), findsOneWidget);

    await tester.tap(find.byKey(const Key('qudspad_theme_btn')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('3D and 2D viewports respond to drag, zoom, reset, and sliders',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 1. 3D Scene viewport: shared viz slider + drag orbit + zoom in/reset
    final scene3d = qudsPadExamples.firstWhere((e) => e.id == 'scene_3d');
    await tester.pumpWidget(
      MaterialApp(
        home: QudsPadWorkbenchPage(initialSource: scene3d.source),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.text('Camera Orbit (rad)'), findsOneWidget);
    expect(find.byKey(const Key('qudspad_3d_viewport')), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    await tester.drag(
      find.byKey(const Key('qudspad_3d_viewport')),
      const Offset(90, -40),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('qudspad_3d_zoom_in')));
    await tester.pumpAndSettle();
    expect(find.text('122%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('qudspad_3d_reset')));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);

    // 2. 2D Chart viewport: drag pan + zoom in/reset
    final vizChart = qudsPadExamples.firstWhere((e) => e.id == 'viz_chart');
    await tester.pumpWidget(
      MaterialApp(
        home: QudsPadWorkbenchPage(
          key: const ValueKey('2d'),
          initialSource: vizChart.source,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.byKey(const Key('qudspad_2d_viewport')), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('qudspad_2d_viewport')),
      const Offset(70, 35),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('qudspad_2d_zoom_in')));
    await tester.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('qudspad_2d_reset')));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
