import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web_server.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

Uint8List _compileSignedUiBundle(String source, Uint8List signingSeed) {
  final bundle = QbcBundle.compileFromSources(
    entryPoint: 'app.quds',
    files: {'app.quds': source},
  );
  return QbcCodec.encodeBundle(bundle, signingSeed: signingSeed);
}

void main() {
  setUpAll(() {
    // Allow real loopback HTTP to localhost QudsCodePushServer inside flutter test.
    HttpOverrides.global = null;
  });

  testWidgets(
    'QudsCodePushApp.quick boots devSource instantly and supports live hot-reload',
    (tester) async {
      await tester.pumpWidget(
        QudsCodePushApp.quick(
          appId: 'quick_demo',
          checkOnBoot: false,
          devSource: '''
use quds:ui as ui

render(data: Map) -> Map:
  n = data["n"] ?? 0
  return ui.page(
    title: "Quick Quds App",
    body: ui.column(
      padding: 16,
      gap: 12,
      children: [
        ui.text("Count: {n}"),
        ui.button(label: "Bump", primary: true, onTap: "bump"),
      ],
    ),
  )

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "bump":
    data["n"] = (data["n"] ?? 0) + 1
  return data
''',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();

      expect(find.text('Quick Quds App'), findsOneWidget);
      expect(find.text('Count: 0'), findsOneWidget);

      await tester.tap(find.text('Bump'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      expect(find.text('Count: 1'), findsOneWidget);
    },
  );

  testWidgets(
    'QudsCodePushController + QudsDynamicScreen boots baseline, handles taps & host actions, hot-applies live signed OTA v1.1.0, and auto-rolls back broken v1.2.0',
    (tester) async {
      final keys = generateEd25519KeyPair();
      final tmpDir = Directory.systemTemp.createTempSync('quds_cp_flutter_');
      final server = QudsCodePushServer(
        dataDir: '${tmpDir.path}/server',
        adminToken: 'secret-token',
      );
      final serverUri = (await tester.runAsync(() => server.start(port: 0)))!;

      void publishUiRelease({
        required String version,
        required String source,
      }) {
        final bundle = QbcBundle.compileFromSources(
          entryPoint: 'app.quds',
          files: {'app.quds': source},
          metadata: {'version': version},
        );
        final bytes = QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
        final manifest = QudsCodePushReleaseManifest(
          appId: 'shop_demo',
          channel: 'prod',
          releaseId: version,
          version: version,
          minNativeVersion: '1.0.0',
          rolloutPercent: 100,
          activationMode: QudsCodePushActivationMode.onNextRestart,
          bundleSha256: qudsSha256Hex(bytes),
          bundleSizeBytes: bytes.length,
          fileHashes: bundle.computeFileHashes(),
          createdAtIso: DateTime.now().toUtc().toIso8601String(),
        ).sign(keys.seed);
        server.publishRelease(manifest: manifest, qbcBytes: bytes);
      }

      try {
        // 1. Baseline v1.0.0 compiled into bundled .qbc
        final baselineQbc = _compileSignedUiBundle('''
use quds:ui as ui

render(data: Map) -> Map:
  qty = data["qty"] ?? 1
  badgeProps = map:
    "tag": "VIP"
  return ui.page(
    title: "Quds Shop v1",
    body: ui.column(
      padding: 16,
      gap: 12,
      children: [
        ui.banner(title: "Baseline Welcome", tone: "info"),
        ui.card(
          title: "Annual Plan",
          subtitle: "Qty: {qty}",
          trailing: ui.button(label: "+1", primary: true, onTap: "inc"),
        ),
        ui.button(label: "Checkout", onTap: "checkout"),
        ui.custom(name: "promo_badge", props: badgeProps),
      ],
    ),
  )

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "inc":
    data["qty"] = (data["qty"] ?? 1) + 1
  else if action == "checkout":
    args = map:
      "qty": data["qty"] ?? 1
    host.call("checkout", args)
  return data
''', keys.seed);

        Map<String, Object?>? checkoutPayload;
        final controller = QudsCodePushController(
          config: QudsCodePushConfig(
            appId: 'shop_demo',
            channel: 'prod',
            nativeVersion: '1.0.0',
            deviceId: 'flutter-device-1',
            serverUrl: serverUri,
            trustedPublicKeyBytes: keys.publicKey,
            baselineBytes: baselineQbc,
            checkOnBoot: false,
          ),
          storage: QudsMemoryCodePushStorage(),
          transport: QudsHttpCodePushTransport(baseUri: serverUri),
          hostActions: {
            'checkout': (args) {
              checkoutPayload = args;
              return true;
            },
          },
        );

        await tester.runAsync(() => controller.start());
        expect(controller.isReady, isTrue, reason: '${controller.lastError}');

        await tester.pumpWidget(
          MaterialApp(
            home: QudsDynamicScreen(
              controller: controller,
              customWidgets: {
                'promo_badge': (ctx, props, _) =>
                    Text('CUSTOM:${props['tag']}'),
              },
            ),
          ),
        );
        await tester.pump();

        // Baseline UI + custom widget rendered cleanly!
        expect(find.text('Quds Shop v1'), findsOneWidget);
        expect(find.text('Baseline Welcome'), findsOneWidget);
        expect(find.text('Qty: 1'), findsOneWidget);
        expect(find.text('CUSTOM:VIP'), findsOneWidget);

        // Tap "+1" -> Quds onAction updates state & Flutter re-renders!
        await tester.tap(find.text('+1'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump();
        expect(find.text('Qty: 2'), findsOneWidget);

        // Tap "Checkout" -> Quds calls Flutter host.call("checkout", ...)!
        await tester.tap(find.text('Checkout'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump();
        expect(checkoutPayload?['qty'], 2);

        // 2. Publish signed v1.1.0 OTA update to live QudsCodePushServer!
        publishUiRelease(
          version: '1.1.0',
          source: '''
use quds:ui as ui

render(data: Map) -> Map:
  qty = data["qty"] ?? 1
  return ui.page(
    title: "Quds Shop v1.1 OTA",
    body: ui.column(
      padding: 16,
      gap: 12,
      children: [
        ui.banner(title: "LIVE OTA 1.1.0!", tone: "accent"),
        ui.metric(label: "Cart Qty", value: "{qty}"),
      ],
    ),
  )
''',
        );

        // Check for update -> staged banner appears with "Apply now"!
        await tester.runAsync(() => controller.checkForUpdate());
        await tester.pump();
        expect(controller.hasStagedUpdate, isTrue);
        expect(find.text('Apply now'), findsOneWidget);

        // Apply staged update -> hot-switches live UI to v1.1.0 while keeping state!
        final applied =
            await tester.runAsync(() => controller.applyPendingUpdate());
        await tester.pump();
        expect(
          applied,
          isTrue,
          reason:
              'active=${controller.activeReleaseId} slot=${controller.activeSlot} rolledBack=${controller.rolledBack} err=${controller.lastError}',
        );
        expect(find.text('Quds Shop v1.1 OTA'), findsOneWidget);
        expect(find.text('LIVE OTA 1.1.0!'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(controller.activeReleaseId, '1.1.0');

        // 3. Publish a broken v1.2.0 whose render() crashes at runtime!
        publishUiRelease(
          version: '1.2.0',
          source: '''
render(data: Map) -> Map:
  x = 1 ~/ 0
  return map:
    "type": "text"
    "text": "{x}"
''',
        );

        await tester.runAsync(() => controller.checkForUpdate());
        await tester.pump();
        expect(controller.stagedReleaseId, '1.2.0');

        // Applying broken v1.2.0 triggers instant Auto-Rollback back to v1.1.0!
        await tester.runAsync(() => controller.applyPendingUpdate());
        await tester.pump();
        expect(controller.rolledBack, isTrue);
        expect(controller.rolledBackFromReleaseId, '1.2.0');
        expect(controller.activeReleaseId, '1.1.0');
        expect(find.text('Quds Shop v1.1 OTA'), findsOneWidget);
        expect(find.text('LIVE OTA 1.1.0!'), findsOneWidget);

        controller.dispose();
      } finally {
        await tester.runAsync(() => server.close(force: true));
        tmpDir.deleteSync(recursive: true);
      }
    },
  );

  testWidgets(
    'quds:ui enterprise SDUI controls (listView, textField, switchInput, slider, tabs, animatedBox, dialog)',
    (tester) async {
      await tester.pumpWidget(
        QudsCodePushApp.quick(
          appId: 'enterprise_sdui_demo',
          initialState: const {
            'enabled': false,
            'volume': 40.0,
            'query': '',
            'showDialog': false,
          },
          devSource: '''
use quds:ui as ui

render(data: Map) -> Map:
  enabled = data["enabled"] == true
  vol = data["volume"] ?? 40.0
  q = data["query"] ?? ""
  dlgOpen = data["showDialog"] == true

  var dlg = null
  if dlgOpen:
    dlg = ui.dialog(
      key: "confirm_dialog",
      title: "Confirm Action",
      content: ui.text(text: "Volume is {vol.toInt()}%"),
      onDismiss: "close_dialog",
      actions: [
        ui.button(label: "Close", primary: true, onTap: "close_dialog"),
      ],
    )

  tab1 = map:
    "label": "Controls"
    "content": ui.listView(
      key: "controls_list",
      gap: 10,
      padding: 12,
      children: [
        ui.animatedBox(
          key: "status_box",
          durationMs: 200,
          padding: 12,
          radius: 12,
          bg: 0xFF1E293B,
          child: ui.text(text: "Query: {q} | Enabled: {enabled}", color: 0xFFFFFFFF),
        ),
        ui.textField(
          key: "search",
          label: "Search",
          value: q,
          prefixIcon: "search",
          onChanged: "set_query",
        ),
        ui.switchInput(
          key: "main_switch",
          value: enabled,
          onChanged: "set_enabled",
        ),
        ui.slider(
          key: "vol_slider",
          label: "Volume",
          value: vol,
          min: 0.0,
          max: 100.0,
          divisions: 10,
          onChanged: "set_vol",
        ),
        ui.button(
          label: "Open Dialog",
          primary: true,
          onTap: "open_dialog",
        ),
      ],
    )

  tab2 = map:
    "label": "Summary"
    "content": ui.center(child: ui.text(text: "Tab 2 Active"))

  return ui.page(
    title: "Enterprise SDUI",
    dialog: dlg,
    body: ui.tabs(
      key: "main_tabs",
      height: 460,
      tabs: [tab1, tab2],
    ),
  )

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "set_enabled":
    data["enabled"] = payload["value"] == true
  else if action == "set_vol":
    data["volume"] = payload["value"]
  else if action == "set_query":
    data["query"] = payload["value"]
  else if action == "open_dialog":
    data["showDialog"] = true
  else if action == "close_dialog":
    data["showDialog"] = false
  return data
''',
        ),
      );

      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('Enterprise SDUI').evaluate().isNotEmpty) break;
      }

      expect(find.text('Enterprise SDUI'), findsOneWidget);
      expect(find.byKey(const Key('controls_list')), findsOneWidget);
      expect(find.byKey(const Key('status_box')), findsOneWidget);
      expect(find.byKey(const Key('main_switch')), findsOneWidget);
      expect(find.byKey(const Key('vol_slider')), findsOneWidget);

      Future<void> settleAction() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();
      }

      // Toggle standalone Switch
      await tester.tap(find.byKey(const Key('main_switch')));
      await settleAction();
      expect(find.text('Query:  | Enabled: true'), findsOneWidget);

      // Open & dismiss declarative modal Dialog
      await tester.tap(find.text('Open Dialog'));
      await settleAction();
      expect(find.byKey(const Key('confirm_dialog')), findsOneWidget);
      expect(find.text('Volume is 40%'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await settleAction();
      expect(find.byKey(const Key('confirm_dialog')), findsNothing);

      // Switch to second Tab
      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();
      expect(find.text('Tab 2 Active'), findsOneWidget);
    },
  );

  testWidgets(
    'QudsSduiRenderer enforces explicit RTL->LTR switch, Light theme inside Dark host, and built-in/custom ui.transition',
    (tester) async {
      var isRtl = true;
      var screen = 'home';
      var transPreset = 'slide';

      Widget buildHarness() => MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            builder: (ctx, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
            home: StatefulBuilder(
              builder: (ctx, setState) {
                final tree = <Object?, Object?>{
                  'type': 'page',
                  'theme': 'light',
                  'rtl': isRtl,
                  'bg': '#F4F7FC',
                  'body': <Object?, Object?>{
                    'type': 'transition',
                    'routeKey': screen,
                    'transitionType': transPreset,
                    'durationMs': 180,
                    'curve': 'easeOutBack',
                    if (transPreset == 'custom') 'beginOffsetX': 0.1,
                    if (transPreset == 'custom') 'beginScale': 0.92,
                    'child': <Object?, Object?>{
                      'type': 'column',
                      'children': [
                        <Object?, Object?>{
                          'type': 'text',
                          'text': 'Screen:$screen',
                        },
                        <Object?, Object?>{
                          'type': 'button',
                          'label': 'SwitchLTR',
                          'onTap': 'ltr',
                        },
                        <Object?, Object?>{
                          'type': 'button',
                          'label': 'CustomRoute',
                          'onTap': 'custom_route',
                        },
                      ],
                    },
                  },
                };
                return QudsSduiRenderer.fromHandler(
                  onAction: (action, _) async {
                    setState(() {
                      if (action == 'ltr') {
                        isRtl = false;
                      } else if (action == 'custom_route') {
                        screen = 'settings';
                        transPreset = 'custom';
                      }
                    });
                  },
                ).render(ctx, tree);
              },
            ),
          );

      await tester.pumpWidget(buildHarness());
      await tester.pumpAndSettle();

      // Initially RTL + Light Theme (even though parent MaterialApp is Dark + RTL)
      final screenTextEl = tester.element(find.text('Screen:home'));
      expect(Directionality.of(screenTextEl), TextDirection.rtl);
      expect(Theme.of(screenTextEl).brightness, Brightness.light);

      // Switch rtl: false -> MUST explicitly become TextDirection.ltr!
      await tester.tap(find.text('SwitchLTR'));
      await tester.pumpAndSettle();
      final afterLtrEl = tester.element(find.text('Screen:home'));
      expect(Directionality.of(afterLtrEl), TextDirection.ltr);

      // Switch route with custom developer-defined ui.transition
      await tester.tap(find.text('CustomRoute'));
      await tester.pump(const Duration(milliseconds: 90));
      expect(find.byType(AnimatedSwitcher), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Screen:settings'), findsOneWidget);
    },
  );

  testWidgets(
    'ui.canvas and ui.viewport3d render generic 2D/3D primitives with interactive gestures',
    (tester) async {
      Map<String, Object?>? lastViewport;
      Map<String, Object?>? lastCamera;

      final tree = <Object?, Object?>{
        'type': 'page',
        'theme': 'light',
        'scroll': true,
        'body': {
          'type': 'column',
          'padding': 12,
          'gap': 12,
          'children': [
            {
              'type': 'canvas',
              'height': 240,
              'xMin': -5.0,
              'xMax': 5.0,
              'yMin': -3.0,
              'yMax': 3.0,
              'onViewportChange': 'viewport_changed',
              'legend': [
                {'label': 'Curve A', 'color': '#2563EB'},
                {'label': 'Curve B', 'color': '#DC2626'},
              ],
              'shapes': [
                {
                  'kind': 'polyline',
                  'label': 'Curve A',
                  'color': '#2563EB',
                  'points': [
                    [-4.0, -2.0],
                    [0.0, 0.5],
                    [4.0, 2.0],
                  ],
                },
                {
                  'kind': 'circle',
                  'cx': 0.0,
                  'cy': 0.5,
                  'pixelRadius': 5.0,
                  'color': '#DC2626',
                  'fill': '#DC2626',
                },
              ],
            },
            {
              'type': 'viewport3d',
              'height': 260,
              'onCameraChange': 'camera_changed',
              'legend': [
                {'label': 'Surface 1', 'color': '#2563EB'},
              ],
              'meshes': [
                {
                  'kind': 'grid',
                  'color': '#2563EB',
                  'palette': 'ocean',
                  'rows': [
                    [
                      [-1.0, -1.0, 0.2],
                      [1.0, -1.0, 0.8],
                    ],
                    [
                      [-1.0, 1.0, 0.6],
                      [1.0, 1.0, -0.3],
                    ],
                  ],
                },
              ],
            },
          ],
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => QudsSduiRenderer.fromHandler(
              onAction: (action, payload) async {
                if (action == 'viewport_changed') lastViewport = payload;
                if (action == 'camera_changed') lastCamera = payload;
              },
            ).render(ctx, tree),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(QudsInteractiveCanvasWidget), findsOneWidget);
      expect(find.byType(QudsInteractiveViewport3DWidget), findsOneWidget);
      expect(find.text('Curve A'), findsOneWidget);
      expect(find.text('Surface 1'), findsOneWidget);

      // Zoom in on 2D canvas -> fires debounced onViewportChange
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pump(const Duration(milliseconds: 350));
      expect(lastViewport, isNotNull);
      expect((lastViewport!['xMax'] as double), lessThan(5.0));

      // Orbit drag on 3D viewport -> fires onCameraChange
      await tester.drag(
        find.byType(QudsInteractiveViewport3DWidget),
        const Offset(60, -20),
      );
      await tester.pump();
      expect(lastCamera, isNotNull);
      expect(lastCamera!['yaw'], isA<double>());
    },
  );

  testWidgets(
    'ui.canvas renders smooth monotone/parametric splines + rounded shapes and ui.viewport3d renders Wavefront .obj + .mtl',
    (tester) async {
      const sampleObj = '''
mtllib gem.mtl
v 0 1 0
v -1 0 -1
v 1 0 -1
v 1 0 1
v -1 0 1
v 0 -1 0
usemtl TopMat
f 1 2 3
f 1 3 4
f 1 4 5
f 1 5 2
usemtl BotMat
f 6 3 2
f 6 4 3
f 6 5 4
f 6 2 5
''';
      const sampleMtl = '''
newmtl TopMat
Kd 0.15 0.65 0.98
newmtl BotMat
Kd 0.95 0.45 0.12
''';

      final tree = <Object?, Object?>{
        'type': 'page',
        'theme': 'dark',
        'scroll': true,
        'body': {
          'type': 'column',
          'padding': 12,
          'gap': 12,
          'children': [
            {
              'type': 'canvas',
              'height': 220,
              'xMin': -4.0,
              'xMax': 4.0,
              'yMin': -2.0,
              'yMax': 2.0,
              'shapes': [
                {
                  'kind': 'polyline',
                  'smooth': true,
                  'glow': true,
                  'fillArea': true,
                  'color': '#38BDF8',
                  'width': 2.6,
                  'points': [
                    [-3.5, -0.8],
                    [-2.0, 0.9],
                    [-0.5, -0.4],
                    [1.0, 1.3],
                    [2.5, 0.2],
                    [3.5, 1.1],
                  ],
                },
                {
                  'kind': 'rect',
                  'x': -3.2,
                  'y': 1.5,
                  'w': 1.2,
                  'h': 0.7,
                  'radius': 8.0,
                  'color': '#F59E0B',
                  'fill': '#F59E0B',
                  'opacity': 0.35,
                },
                {
                  'kind': 'ellipse',
                  'cx': 1.8,
                  'cy': -1.0,
                  'rx': 0.9,
                  'ry': 0.45,
                  'color': '#10B981',
                  'width': 2.0,
                },
                {
                  'kind': 'arc',
                  'cx': -1.5,
                  'cy': -1.0,
                  'radius': 0.6,
                  'startAngle': 0.0,
                  'sweepAngle': 4.2,
                  'color': '#F43F5E',
                  'width': 2.4,
                },
              ],
            },
            {
              'type': 'viewport3d',
              'height': 260,
              'smooth': true,
              'models': [
                {
                  'kind': 'model3d',
                  'obj': sampleObj,
                  'mtl': sampleMtl,
                  'color': '#38BDF8',
                  'scale': 1.4,
                  'smooth': true,
                },
              ],
            },
          ],
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => QudsSduiRenderer.fromHandler(
              onAction: (_, __) async {},
            ).render(ctx, tree),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(QudsInteractiveCanvasWidget), findsOneWidget);
      expect(find.byType(QudsInteractiveViewport3DWidget), findsOneWidget);
    },
  );

  testWidgets(
    'ui.viewport3d maps quds:shader procedural textures onto Wavefront .obj (explicit vt + spherical UV) and meshGrid surfaces',
    (tester) async {
      final session = QudsSession();
      final res = await session.run('''
use "quds:ui" as ui
use "quds:shader" as shader

marble = shader.preset("marble", width: 32, height: 32)
ocean = shader.preset("ocean", width: 32, height: 32)

objWithVt = """
v -1 -1 0
v  1 -1 0
v  1  1 0
v -1  1 0
v  0  0 1.4
vt 0 0
vt 1 0
vt 1 1
vt 0 1
vt 0.5 0.5
f 1/1 2/2 5/5
f 2/2 3/3 5/5
f 3/3 4/4 5/5
f 4/4 1/1 5/5
"""

objNoVt = """
v 0 1 0
v -1 0 0
v 0 0 1
v 1 0 0
v 0 0 -1
v 0 -1 0
f 1 2 3
f 1 3 4
f 1 4 5
f 1 5 2
f 6 3 2
f 6 4 3
f 6 5 4
f 6 2 5
"""

gridRows = [
  [[-1.0, -1.0, 0.0], [1.0, -1.0, 0.3]],
  [[-1.0, 1.0, 0.2], [1.0, 1.0, -0.1]],
]

ui.page(
  title: "UV Texture Lab",
  scroll: true,
  body: ui.column(
    children: [
      ui.banner(title: "Info Tone Check", message: "Crisp blue info banner", tone: "info"),
      ui.row(
        gap: 8.0,
        wrap: true,
        children: [
          ui.expanded(child: ui.text("Wrapped expanded safe")),
        ],
      ),
      ui.viewport3d(
        height: 280,
        smooth: true,
        models: [
          ui.model3d(obj: objWithVt, texture: marble, pos: [-1.2, 0.0, 0.0]),
          ui.model3d(obj: objNoVt, texture: ocean, pos: [1.2, 0.0, 0.0]),
        ],
        meshes: [
          ui.meshGrid(gridRows, texture: ocean, opacity: 0.95),
        ],
      ),
    ],
  ),
)
''');
      expect(res.succeeded, isTrue, reason: 'Quds eval failed: ${res.error}');
      final tree = res.value as Map<Object?, Object?>;

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => QudsSduiRenderer.fromHandler(
                onAction: (_, __) async {},
              ).render(ctx, tree),
            ),
          ),
        );
        // Allow async ui.decodeImageFromList to finish decoding PNG shader textures.
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pump();

      // Orbit-drag to force repaint with decoded ui.ImageShader textures.
      await tester.drag(
        find.byType(QudsInteractiveViewport3DWidget),
        const Offset(45, -18),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(QudsInteractiveViewport3DWidget), findsOneWidget);
      expect(find.text('Info Tone Check'), findsOneWidget);
      expect(find.text('Crisp blue info banner'), findsOneWidget);
      expect(find.text('Wrapped expanded safe'), findsOneWidget);
    },
  );
}
