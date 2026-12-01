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
}
