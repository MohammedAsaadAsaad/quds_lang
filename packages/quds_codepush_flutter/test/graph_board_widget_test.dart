import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  testWidgets(
      'QudsGraphBoardWidget renders vertical RTL tree, Bezier edges, and dispatches tap + expand actions cleanly',
      (tester) async {
    final actions = <(String, Map<String, Object?>)>[];
    final renderer = QudsSduiRenderer(
      onAction: (action, [payload = const {}]) async {
        actions.add((action, payload));
      },
    );

    final treeNode = <String, Object?>{
      'type': 'graphBoard',
      'key': 'test_board',
      'height': 460,
      'rtl': true,
      'direction': 'vertical',
      'selectedId': 'n_1',
      'focusNonce': 1,
      'onNodeTap': 'tap_node',
      'onExpandTap': 'expand_node',
      'nodes': [
        {
          'id': 'n_0',
          'parentId': null,
          'kind': 'root',
          'title': 'النبي محمد ﷺ',
          'subtitle': 'مصدر الوحي',
          'badge': '١٤٬٦٨٣',
          'expandable': true,
          'expanded': true,
          'payload': {'idx': 0},
        },
        {
          'id': 'n_1',
          'parentId': 'n_0',
          'kind': 'node',
          'title': 'عائشة أم المؤمنين',
          'subtitle': 'البخاري ٩٠٠ · مسلم ٧٥٠',
          'badge': '١٬٦٥٠',
          'edgeLabel': '١١٪',
          'edgeActive': true,
          'expandable': true,
          'expanded': false,
          'childCountLabel': '٤٢',
          'payload': {'idx': 1},
        },
        {
          'id': 'n_more',
          'parentId': 'n_0',
          'kind': 'more',
          'title': '+ عرض المزيد',
          'subtitle': '٢١٧ صحابياً',
          'payload': {'moreFor': 0},
        },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(builder: (ctx) => renderer.render(ctx, treeNode)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('النبي محمد ﷺ'), findsOneWidget);
    expect(find.text('عائشة أم المؤمنين'), findsOneWidget);
    expect(find.text('+ عرض المزيد'), findsOneWidget);

    await tester.tap(find.text('عائشة أم المؤمنين'));
    await tester.pump();
    expect(actions, isNotEmpty);
    expect(actions.last.$1, 'tap_node');
    expect(actions.last.$2['idx'], 1);

    await tester.tap(find.text('٤٢'));
    await tester.pump();
    expect(actions.last.$1, 'expand_node');
    expect(actions.last.$2['toggleExpand'], true);
  });
}
