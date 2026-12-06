import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds_studio/editor_widget.dart';

void main() {
  testWidgets(
    'QudsSyntaxTextController underlines exact interpolated-string typo with red wavy decoration and Quick Fix clears it',
    (tester) async {
      final engine = QudsEditorEngine();
      const src = 'score = 42\nmsg = "Score: {scroe}"\nprint(msg)\n';
      final analysis = engine.analyze(src);
      final e200 = analysis.diagnostics.where((d) => d.code == 'E200').toList();
      expect(e200, hasLength(1));
      expect(e200.first.quickFixes, isNotEmpty);

      final ctrl = QudsSyntaxTextController(
        text: src,
        engine: engine,
        palette: QudsEditorThemePalette.dark(),
      )..diagnostics = analysis.diagnostics;

      late TextSpan built;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              built = ctrl.buildTextSpan(
                context: context,
                style: const TextStyle(fontSize: 14),
                withComposing: false,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      final wavyTexts = <String>[];
      void collect(InlineSpan span) {
        if (span is TextSpan) {
          if (span.style?.decorationStyle == TextDecorationStyle.wavy &&
              span.text != null &&
              span.text!.isNotEmpty) {
            wavyTexts.add(span.text!);
          }
          for (final child in span.children ?? const <InlineSpan>[]) {
            collect(child);
          }
        }
      }

      collect(built);
      expect(wavyTexts, equals(['scroe']));

      // Apply 1-click Quick Fix and confirm zero diagnostics remain
      final fixed = engine.applyEdits(src, e200.first.quickFixes.first.edits);
      expect(fixed, 'score = 42\nmsg = "Score: {score}"\nprint(msg)\n');
      expect(engine.analyze(fixed).diagnostics, isEmpty);
      ctrl.dispose();
    },
  );
}
