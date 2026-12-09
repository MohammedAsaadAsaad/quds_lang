import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

void main() {
  tearDown(() {
    QappHostCapabilityBridge.setPlatformDelegate(
      const QappPlatformCapabilityDelegate(),
    );
  });

  group('Rich notifications with actions & 2-stage OS permission flow', () {
    test('notify forwards action, payload, and actions to onNotifyRich',
        () async {
      String? capturedPkg;
      String? capturedTapAction;
      Map<String, Object?>? capturedTapPayload;
      List<Map<String, Object?>>? capturedActions;

      QappHostCapabilityBridge.setPlatformDelegate(
        QappPlatformCapabilityDelegate(
          onNotifyRich: (
            pkgId,
            instId,
            notifId,
            title,
            body,
            tapAction,
            tapPayload,
            actions,
          ) async {
            capturedPkg = pkgId;
            capturedTapAction = tapAction;
            capturedTapPayload = tapPayload;
            capturedActions = actions;
            return {
              'ok': true,
              'id': notifId,
              'delivered': true,
              'actionCount': actions.length,
            };
          },
        ),
      );

      final res = await QappHostCapabilityBridge.invoke(
        packageId: 'org.quds.qr_studio',
        instanceId: 'org.quds.qr_studio',
        capability: 'notifications',
        action: 'notify',
        payload: {
          'id': 101,
          'title': 'QR Saved',
          'body': 'Tap to open favorites',
          'action': 'open_favorites',
          'payload': {'tab': 1},
          'actions': [
            {'id': 'open_favorites', 'label': 'Open Favorites'},
            {'id': 'cycle_theme', 'label': 'Next Theme'},
          ],
        },
        workDirPath: '.',
        deniedCapabilities: const <String>{},
      );

      expect(res['ok'], isTrue);
      expect(capturedPkg, 'org.quds.qr_studio');
      expect(capturedTapAction, 'open_favorites');
      expect(capturedTapPayload?['tab'], 1);
      expect(capturedActions, hasLength(2));
      expect(capturedActions![0]['id'], 'open_favorites');
      expect(capturedActions![1]['label'], 'Next Theme');
    });

    test(
        'permission_handler requests host+OS permission even when package grant exists but OS grant is missing',
        () async {
      String? requestedCap;
      String? requestedReason;

      QappHostCapabilityBridge.setPlatformDelegate(
        QappPlatformCapabilityDelegate(
          onCheckOsPermission: (cap) async => {
            'ok': true,
            'capability': cap,
            'platform': 'android',
            'supported': true,
            'requiresOsPermission': true,
            'osGranted': false,
          },
        ),
      );

      final session = QudsSession();
      session.registerHostModule(
        buildQudsChannelsModule(
          packageId: 'org.quds.qr_studio',
          instanceId: 'org.quds.qr_studio',
          platform: 'android',
          workDirPath: '.',
          getDeniedCapabilities: () => const <String>{},
          onCapabilityInvoke: (cap, act, pay) =>
              QappHostCapabilityBridge.invoke(
            packageId: 'org.quds.qr_studio',
            instanceId: 'org.quds.qr_studio',
            capability: cap,
            action: act,
            payload: pay,
            workDirPath: '.',
            deniedCapabilities: const <String>{},
          ),
          onRequestPermission: (cap, reason) {
            requestedCap = cap;
            requestedReason = reason;
          },
        ),
      );

      final run = await session.run('''
use quds:channels as ch

runReq() async -> Map:
  args = Map()
  args["capability"] = "notifications"
  args["reason"] = "Show QR Studio interactive notifications"
  return await ch.invoke("flutter.baseflow.com/permissions/methods", "requestPermission", args)

await runReq()
''');

      expect(run.succeeded, isTrue, reason: '${run.error}');
      final res = run.value as Map<Object?, Object?>;
      expect(res['ok'], isTrue);
      expect(res['hostGranted'], isTrue);
      expect(res['osGranted'], isFalse);
      expect(res['granted'], isFalse);
      expect(res['requested'], isTrue);
      expect(requestedCap, 'notifications');
      expect(requestedReason, contains('interactive notifications'));
    });

    test('quds:ui builds segmentedTabs and lockAspect/showBounds canvas nodes',
        () async {
      final session = QudsSession();
      final res = await session.run('''
use quds:ui as ui

runTest() -> Map:
  c = ui.canvas(height: 240, lockAspect: true, showControls: false, showBounds: false, shapes: [])
  t = ui.segmentedTabs(
    tabs: ["A", "B", "C"],
    activeIndex: 1,
    onChanged: "set_tab",
    swipeable: true,
    draggable: true,
    transitionType: "curtain",
    body: c
  )
  return t

runTest()
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final tree = res.value as Map<Object?, Object?>;
      expect(tree['type'], 'segmentedTabs');
      expect(tree['activeIndex'], 1);
      expect(tree['swipeable'], isTrue);
      expect(tree['draggable'], isTrue);
      expect(tree['transitionType'], 'curtain');
      final body = tree['body'] as Map<Object?, Object?>;
      expect(body['type'], 'canvas');
      expect(body['lockAspect'], isTrue);
      expect(body['showBounds'], isFalse);
    });
  });
}
