import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  testWidgets(
      'QudsSduiRenderer renders native DropdownButton popup menu and preserves typed values',
      (tester) async {
    String? firedAction;
    Map<String, Object?>? firedPayload;

    final node = <Object?, Object?>{
      'type': 'column',
      'children': [
        {
          'type': 'dropdown',
          'key': 'hijri_dd',
          'title': 'التاريخ الهجري',
          'value': 0,
          'options': [
            {'value': 0, 'title': 'بلا تعديل (0)'},
            {'value': 1, 'title': 'زيادة يوم (+1)'},
          ],
          'onChanged': 'set_hijri',
        },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => QudsSduiRenderer(
                onAction: (action, [payload = const {}]) async {
                  firedAction = action;
                  firedPayload = payload;
                },
              ).render(context, node),
            ),
          ),
        ),
      ),
    );

    expect(find.text('التاريخ الهجري'), findsOneWidget);
    expect(find.text('بلا تعديل (0)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('hijri_dd')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('زيادة يوم (+1)').last);
    await tester.pumpAndSettle();

    expect(firedAction, 'set_hijri');
    expect(firedPayload?['value'], 1);
  });
}
