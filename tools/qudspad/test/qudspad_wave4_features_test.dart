import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qudspad/main.dart';

void main() {
  testWidgets(
      'QudsPad Dart -> Quds tab converts Dart to Quds 1.4 and loads into editor',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsPadApp());
    await tester.pumpAndSettle();

    // Switch to Dart -> Quds tab
    await tester.tap(find.byKey(const Key('qudspad_tab_dart_to_quds')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('qudspad_d2q_badge')), findsOneWidget);
    final outWidget = tester
        .widget<SelectableText>(find.byKey(const Key('qudspad_d2q_output')));
    expect(outWidget.data, contains('@Json'));
    expect(outWidget.data, contains('value class User:'));

    // Tap Load & Run -> switches back to Console & runs converted Quds!
    await tester.tap(find.byKey(const Key('qudspad_d2q_load_btn')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Ali'), findsWidgets);
  });

  testWidgets('QudsPad Profile tab displays hot .quds lines after run',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const QudsPadApp(
        initialSource: '''
var s = 0
for i in 1..20:
  s = s + i
print(s)
''',
      ),
    );
    await tester.pumpAndSettle();

    final profileTab = find.byKey(const Key('qudspad_tab_profile'));
    await tester.ensureVisible(profileTab);
    await tester.pumpAndSettle();
    await tester.tap(profileTab);
    await tester.pumpAndSettle();

    expect(find.text('Hot .quds Lines'), findsOneWidget);
    expect(find.textContaining('20x'), findsWidgets);
  });

  testWidgets('QudsPad embedMode renders sleek compact embed toolbar',
      (tester) async {
    tester.view.physicalSize = const Size(800, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsPadApp(embedMode: true));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('qudspad_embed_bar')), findsOneWidget);
    expect(find.byKey(const Key('qudspad_run_btn')), findsOneWidget);
    expect(find.byKey(const Key('qudspad_examples_menu')), findsNothing);
  });
}
