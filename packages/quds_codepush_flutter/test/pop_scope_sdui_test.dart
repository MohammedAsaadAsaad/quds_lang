import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  testWidgets(
    'ui.page(canPop, onBack) intercepts Navigator.maybePop() for in-package back navigation and pops once canPop is true',
    (tester) async {
      final actions = <String>[];
      var depth = 2;

      late StateSetter setPageState;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (homeCtx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(homeCtx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StatefulBuilder(
                        builder: (pageCtx, setState) {
                          setPageState = setState;
                          final renderer = QudsSduiRenderer(
                            onAction: (action, [payload = const {}]) async {
                              actions.add(action);
                              if (action == 'system_back' && depth > 0) {
                                setPageState(() {
                                  depth -= 1;
                                });
                              }
                            },
                          );
                          return renderer.render(pageCtx, {
                            'type': 'page',
                            'canPop': depth == 0,
                            'onBack': 'system_back',
                            'body': {
                              'type': 'text',
                              'text': 'Qapp Depth $depth',
                            },
                          });
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Open Qapp'),
              ),
            ),
          ),
        ),
      );

      // Navigate into the simulated Qapp route
      await tester.tap(find.text('Open Qapp'));
      await tester.pumpAndSettle();
      expect(find.text('Qapp Depth 2'), findsOneWidget);

      // 1st maybePop -> intercepted inside Qapp (depth 2 -> 1), does NOT exit!
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      var handled = await nav.maybePop();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(actions, ['system_back']);
      expect(find.text('Qapp Depth 1'), findsOneWidget);
      expect(find.text('Open Qapp'), findsNothing);

      // 2nd maybePop -> intercepted inside Qapp (depth 1 -> 0), still inside Qapp!
      handled = await nav.maybePop();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(actions, ['system_back', 'system_back']);
      expect(find.text('Qapp Depth 0'), findsOneWidget);
      expect(find.text('Open Qapp'), findsNothing);

      // 3rd maybePop -> now at root (canPop: true) -> exits cleanly back to Launcher!
      handled = await nav.maybePop();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(find.text('Open Qapp'), findsOneWidget);
      expect(find.text('Qapp Depth 0'), findsNothing);
    },
  );

  testWidgets(
    'ui.popScope and open ui.dialog(onDismiss) intercept Navigator.maybePop()',
    (tester) async {
      final events = <(String, Map<String, Object?>)>[];
      var dialogOpen = true;

      late StateSetter setPageState;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (homeCtx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(homeCtx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StatefulBuilder(
                        builder: (pageCtx, setState) {
                          setPageState = setState;
                          final renderer = QudsSduiRenderer(
                            onAction: (action, [payload = const {}]) async {
                              events.add((action, payload));
                              if (action == 'close_dlg') {
                                setPageState(() {
                                  dialogOpen = false;
                                });
                              }
                            },
                          );
                          return renderer.render(pageCtx, {
                            'type': 'page',
                            'dialog': {
                              'type': 'dialog',
                              'open': dialogOpen,
                              'title': 'Modal',
                              'onDismiss': 'close_dlg',
                            },
                            'body': {
                              'type': 'popScope',
                              'canPop': false,
                              'onBack': 'inner_back',
                              'payload': {'source': 'scope'},
                              'child': {
                                'type': 'text',
                                'text': 'Scoped Body',
                              },
                            },
                          });
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Launch'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch'));
      await tester.pumpAndSettle();
      expect(find.text('Scoped Body'), findsOneWidget);

      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      // 1st maybePop dismisses open dialog first (without popping route!)
      final firstHandled = await nav.maybePop();
      await tester.pumpAndSettle();
      expect(firstHandled, isTrue);
      expect(events.any((e) => e.$1 == 'close_dlg'), isTrue);
      expect(dialogOpen, isFalse);
      expect(find.text('Scoped Body'), findsOneWidget);
      expect(find.text('Launch'), findsNothing);

      // 2nd maybePop hits nested ui.popScope (still stays inside route!)
      events.clear();
      final secondHandled = await nav.maybePop();
      await tester.pumpAndSettle();
      expect(secondHandled, isTrue);
      expect(events.length, 1);
      expect(events.first.$1, 'inner_back');
      expect(events.first.$2['source'], 'scope');
      expect(find.text('Scoped Body'), findsOneWidget);
      expect(find.text('Launch'), findsNothing);
    },
  );
}
