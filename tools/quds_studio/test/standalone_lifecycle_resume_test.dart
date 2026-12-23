import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/standalone_app_page.dart';

void main() {
  testWidgets(
      'QudsStandaloneAppPage pauses animation on background and resumes automatically on AppLifecycleState.resumed',
      (tester) async {
    const source = '''
use quds:viz as viz
clk = viz.animate(fps: 30)
sc = viz.scene(title: "Tick Test", bounds: [-10.0, 10.0, -10.0, 10.0])
sc.point("p", clk.time, 0.0)
sc.render()
print "t={clk.time.toStringAsFixed(3)}"
''';

    await tester.pumpWidget(
      const MaterialApp(
        home: QudsStandaloneAppPage(
          title: 'Tick Test',
          accentColor: Color(0xFF00F5FF),
          source: source,
          isArabic: false,
          isDark: true,
          showTopBar: true,
        ),
      ),
    );

    // Let initial launch complete and animation start.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    // Pause icon should be visible while animation is actively playing.
    expect(find.byIcon(Icons.pause_circle_rounded), findsOneWidget);

    // Simulate leaving the app (inactive -> paused).
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    // Ticker should be stopped while backgrounded (Play icon shown).
    expect(find.byIcon(Icons.play_circle_rounded), findsOneWidget);

    // Simulate returning to the app (resumed).
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    // Animation should automatically resume (Pause icon shown again).
    expect(find.byIcon(Icons.pause_circle_rounded), findsOneWidget);

    // Manual pause should NOT be overridden by subsequent background -> resume.
    await tester.tap(find.byIcon(Icons.pause_circle_rounded));
    await tester.pump();
    expect(find.byIcon(Icons.play_circle_rounded), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byIcon(Icons.play_circle_rounded), findsOneWidget);
  });
}
