import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:qudspad/main.dart';
import 'package:qudspad/qudspad_examples.dart';
import 'package:qudspad/qudspad_share_codec.dart';

void main() {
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

    // Switch to Arabic & Light theme cleanly
    await tester.tap(find.byKey(const Key('qudspad_lang_btn')));
    await tester.pumpAndSettle();
    expect(find.text('تشغيل'), findsOneWidget);

    await tester.tap(find.byKey(const Key('qudspad_theme_btn')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
