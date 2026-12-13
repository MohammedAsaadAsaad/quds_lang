import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

class _TestSignal {
  _TestSignal(this.samples, this.label);
  final Float64List samples;
  final String label;
}

QudsFlutterKernel _buildTestFlutterKernel() {
  final builder = QudsKernelBuilder('test_signal_kernel', version: '1.0.0');

  builder.defineModule('host:dsp', (mod, ctx) {
    mod.function('makeWave', (pos, named, _) {
      final freq = (named['freq'] ?? (pos.isNotEmpty ? pos[0] : 2.0)) as num;
      final n = 64;
      final arr = Float64List(n);
      for (var i = 0; i < n; i++) {
        arr[i] = math.sin(2.0 * math.pi * freq.toDouble() * i / n);
      }
      return ctx.handles.put<_TestSignal>(
        'TestSignal',
        _TestSignal(arr, 'Wave ${freq.toInt()}Hz'),
      );
    });
  });

  final fk = QudsFlutterKernel(builder.build());

  fk.registerWidget(
    'lab:scope',
    (ctx) {
      final sig = ctx.resolveHandle<_TestSignal>('signal');
      final onReset = ctx.strProp('onReset');
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            sig == null
                ? 'No Signal'
                : 'Scope:${sig.label}:${sig.samples.length}',
          ),
          if (onReset != null)
            ElevatedButton(
              onPressed: () => ctx.dispatch(onReset, {'from': 'scope'}),
              child: const Text('Reset Scope'),
            ),
        ],
      );
    },
    descriptor: const QudsWidgetDescriptor(
      name: 'lab:scope',
      description: 'Native zero-copy test oscilloscope',
      props: [
        QudsWidgetPropSpec(name: 'signal', type: 'Handle', required: true),
        QudsWidgetPropSpec(name: 'onReset', type: 'String'),
      ],
    ),
  );

  fk.registerWidget(
    'lab:split',
    (ctx) {
      final label = ctx.strProp('header') ?? 'Split';
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Header:$label'),
          Row(
            children: [
              for (final w in ctx.renderChildren()) Expanded(child: w),
            ],
          ),
        ],
      );
    },
    descriptor: const QudsWidgetDescriptor(
      name: 'lab:split',
      acceptsChildren: true,
    ),
  );

  return fk;
}

void main() {
  testWidgets(
      'QudsFlutterKernel renders zero-copy native handle widget, nested children, and dispatches actions',
      (tester) async {
    final fk = _buildTestFlutterKernel();
    addTearDown(fk.dispose);

    final handle = fk.kernel.handles.put<_TestSignal>(
      'TestSignal',
      _TestSignal(Float64List.fromList([0.0, 1.0, 0.0, -1.0]), 'ZeroCopy4'),
    );

    final dispatched = <(String, Map<String, Object?>)>[];
    final renderer = fk.createRenderer(
      onAction: (action, [payload = const {}]) async {
        dispatched.add((action, payload));
      },
    );

    final tree = <Object?, Object?>{
      'type': 'page',
      'title': 'Kernel Test',
      'body': {
        'type': 'column',
        'children': [
          {
            'type': 'custom',
            'name': 'lab:scope',
            'props': {'signal': handle, 'onReset': 'do_reset'},
          },
          {
            'type': 'custom',
            'name': 'lab:split',
            'props': {'header': 'Dual'},
            'children': [
              {'type': 'text', 'text': 'Left Child'},
              {
                'type': 'button',
                'label': 'Child Action',
                'onTap': 'child_tap',
              },
            ],
          },
        ],
      },
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(builder: (context) => renderer.render(context, tree)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scope:ZeroCopy4:4'), findsOneWidget);
    expect(find.text('Header:Dual'), findsOneWidget);
    expect(find.text('Left Child'), findsOneWidget);
    expect(find.text('Child Action'), findsOneWidget);

    await tester.tap(find.text('Reset Scope'));
    await tester.tap(find.text('Child Action'));
    await tester.pumpAndSettle();

    expect(dispatched.length, 2);
    expect(dispatched[0].$1, 'do_reset');
    expect(dispatched[0].$2['from'], 'scope');
    expect(dispatched[1].$1, 'child_tap');
  });

  testWidgets('unregistered custom widget renders declarative fallback cleanly',
      (tester) async {
    final renderer = QudsSduiRenderer(
      onAction: (_, [__ = const {}]) async {},
      widgetRegistry: QudsWidgetRegistry(),
    );

    final tree = <Object?, Object?>{
      'type': 'page',
      'title': 'Fallback Test',
      'body': {
        'type': 'custom',
        'name': 'nonexistent:radar',
        'props': {'range': 100},
        'fallback': {
          'type': 'card',
          'title': 'Graceful Fallback',
          'subtitle': 'Radar unavailable on this host',
        },
      },
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(builder: (context) => renderer.render(context, tree)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Graceful Fallback'), findsOneWidget);
    expect(find.text('Radar unavailable on this host'), findsOneWidget);
  });

  testWidgets(
      'QudsKernelHostView runs standalone workspace mixing native Flutter kernel widgets and pure-Quds ui.defineWidget',
      (tester) async {
    final fk = _buildTestFlutterKernel();
    addTearDown(fk.dispose);

    final ws = QudsWorkspace(
      name: 'host_view_demo',
      files: {
        'widgets/badge_box.quds': '''
use quds:ui as ui

_badgeBox(props: Map, children: List) -> Map:
  title = props["title"] ?? "Box"
  val = props["value"] ?? "0"
  return ui.card(
    title: "{title}",
    subtitle: "PureQuds:{val}",
    body: ui.column(children: children),
  )

ui.defineWidget("pkg:badge_box", _badgeBox)
''',
        'main.quds': '''
use quds:ui as ui
use host:dsp as dsp
use widgets.badge_box

initState() -> Map:
  return map:
    "freq": 3

onAction(action: String, state: Map, payload: Map) -> Map:
  f = state["freq"] ?? 3
  if action == "bump":
    return map:
      "freq": f + 1
  if action == "reset":
    return map:
      "freq": 1
  return state

render(state: Map) -> Map:
  f = state["freq"] ?? 3
  sig = dsp.makeWave(f)
  return ui.page(
    title: "Standalone Host",
    body: ui.column(
      gap: 8,
      children: [
        ui.custom("lab:scope", signal: sig, onReset: "reset"),
        ui.custom(
          "lab:split",
          header: "Metrics",
          children: [
            ui.widget("pkg:badge_box", title: "Frequency", value: "{f}Hz"),
            ui.widget(
              "missing:gauge",
              fallback: ui.text("FallbackGauge:{f}"),
            ),
          ],
        ),
        ui.button(label: "Bump Freq", primary: true, onTap: "bump"),
      ],
    ),
  )
''',
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: QudsKernelHostView(
          flutterKernel: fk,
          workspace: ws,
          entryFile: 'main.quds',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify native zero-copy handle widget + pure-Quds widget + fallback widget all rendered!
    expect(find.text('Scope:Wave 3Hz:64'), findsOneWidget);
    expect(find.text('Header:Metrics'), findsOneWidget);
    expect(find.text('Frequency'), findsOneWidget);
    expect(find.text('PureQuds:3Hz'), findsOneWidget);
    expect(find.text('FallbackGauge:3'), findsOneWidget);

    // Tap interactive Quds button -> increments freq from 3 to 4
    await tester.tap(find.text('Bump Freq'));
    await tester.pumpAndSettle();
    expect(find.text('Scope:Wave 4Hz:64'), findsOneWidget);
    expect(find.text('PureQuds:4Hz'), findsOneWidget);
    expect(find.text('FallbackGauge:4'), findsOneWidget);

    // Tap native Flutter widget's Reset button -> dispatches "reset" back to Quds -> freq = 1
    await tester.tap(find.text('Reset Scope'));
    await tester.pumpAndSettle();
    expect(find.text('Scope:Wave 1Hz:64'), findsOneWidget);
    expect(find.text('PureQuds:1Hz'), findsOneWidget);
    expect(find.text('FallbackGauge:1'), findsOneWidget);
  });
}
