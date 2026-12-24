import 'dart:io';

import 'package:quds/src/interpreter/host_capability_bridge.dart';
import 'package:test/test.dart';

void main() {
  group('QappHostCapabilityBridge OS persistent alarms', () {
    late Directory tmpDir;

    setUp(() {
      tmpDir = Directory.systemTemp.createTempSync('quds_alarms_bridge_');
    });

    tearDown(() {
      QappHostCapabilityBridge.setPlatformDelegate(
        const QappPlatformCapabilityDelegate(),
      );
      if (tmpDir.existsSync()) {
        tmpDir.deleteSync(recursive: true);
      }
    });

    test(
        'alarm_list merges OS-persisted alarms and alarm_cancel_all clears all',
        () async {
      final osStore = <String, Map<String, Object?>>{};
      QappHostCapabilityBridge.setPlatformDelegate(
        QappPlatformCapabilityDelegate(
          onScheduleOsAlarm: (pkg, inst, id, triggerMs, title, body, sound,
              stopLabel, repeatDaily) async {
            osStore['$pkg::$id'] = {
              'id': id,
              'triggerAtEpochMs': triggerMs,
              'title': title,
              'repeatDaily': repeatDaily,
              'persistent': true,
            };
            return {'ok': true, 'osScheduled': true};
          },
          onListOsAlarms: (pkg) async {
            final prefix = '$pkg::';
            return [
              for (final e in osStore.entries)
                if (e.key.startsWith(prefix)) e.value,
            ];
          },
          onCancelAllOsAlarms: (pkg) async {
            final prefix = '$pkg::';
            final keys =
                osStore.keys.where((k) => k.startsWith(prefix)).toList();
            for (final k in keys) {
              osStore.remove(k);
            }
            return keys.length;
          },
        ),
      );

      // Simulate an alarm already persisted on OS from a previous app session
      osStore['org.quds.test_alarms::d0_fajr'] = {
        'id': 'd0_fajr',
        'triggerAtEpochMs':
            DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch,
        'title': 'Fajr',
        'repeatDaily': false,
        'persistent': true,
      };

      // Schedule a second persistent alarm in the current session
      final sched = await QappHostCapabilityBridge.invoke(
        packageId: 'org.quds.test_alarms',
        instanceId: 'inst_1',
        workDirPath: tmpDir.path,
        capability: 'alarms',
        action: 'alarm_schedule',
        deniedCapabilities: const <String>{},
        payload: {
          'id': 'd1_fajr',
          'delaySec': 3600,
          'command': 'fire',
          'payload': {'persistent': true, 'title': 'Fajr Tomorrow'},
        },
      );
      expect(sched['ok'], isTrue);
      expect(sched['persistent'], isTrue);

      // List must return BOTH the pre-existing OS alarm and the newly scheduled one
      final listed = await QappHostCapabilityBridge.invoke(
        packageId: 'org.quds.test_alarms',
        instanceId: 'inst_1',
        workDirPath: tmpDir.path,
        capability: 'alarms',
        action: 'alarm_list',
        deniedCapabilities: const <String>{},
        payload: const {},
      );
      expect(listed['ok'], isTrue);
      expect(listed['count'], 2);
      expect(listed['osCount'], 2);

      // Cancel all must clear both OS and in-memory alarms
      final cleared = await QappHostCapabilityBridge.invoke(
        packageId: 'org.quds.test_alarms',
        instanceId: 'inst_1',
        workDirPath: tmpDir.path,
        capability: 'alarms',
        action: 'alarm_cancel_all',
        deniedCapabilities: const <String>{},
        payload: const {},
      );
      expect(cleared['ok'], isTrue);
      expect(cleared['osCancelledCount'], 2);

      final afterClear = await QappHostCapabilityBridge.invoke(
        packageId: 'org.quds.test_alarms',
        instanceId: 'inst_1',
        workDirPath: tmpDir.path,
        capability: 'alarms',
        action: 'alarm_list',
        deniedCapabilities: const <String>{},
        payload: const {},
      );
      expect(afterClear['count'], 0);
      expect(afterClear['osCount'], 0);
    });

    test(
        'alarm_schedule forwards liveChronometer and post-audio follow-up fields to onScheduleOsAlarmRich',
        () async {
      Map<String, Object?>? capturedExtras;
      QappHostCapabilityBridge.setPlatformDelegate(
        QappPlatformCapabilityDelegate(
          onScheduleOsAlarmRich: (pkg, inst, id, triggerMs, title, body, sound,
              stopLabel, repeatDaily, extras) async {
            capturedExtras = extras;
            return {'ok': true, 'osScheduled': true};
          },
        ),
      );

      final targetBaseMs = DateTime.now()
          .add(const Duration(minutes: 30))
          .millisecondsSinceEpoch;
      final res = await QappHostCapabilityBridge.invoke(
        packageId: 'org.quds.test_alarms',
        instanceId: 'inst_2',
        workDirPath: tmpDir.path,
        capability: 'alarms',
        action: 'alarm_schedule',
        deniedCapabilities: const <String>{},
        payload: {
          'id': 'live_countdown_1',
          'delaySec': 10,
          'command': 'fire',
          'payload': {
            'liveChronometer': true,
            'chronometerCountDown': true,
            'chronometerBaseEpochMs': targetBaseMs,
            'timeoutMs': 1800000,
            'subText': 'متبقي على الموعد',
            'afterTitle': 'بعد انتهاء الصوت',
            'afterBody': 'مضى على التنبيه',
            'afterSubText': 'التنبيه السابق',
            'afterTimeoutMs': 1800000,
          },
        },
      );
      expect(res['ok'], isTrue);
      expect(res['persistent'], isTrue);
      expect(capturedExtras, isNotNull);
      expect(capturedExtras!['liveChronometer'], isTrue);
      expect(capturedExtras!['chronometerCountDown'], isTrue);
      expect(capturedExtras!['chronometerBaseMs'], targetBaseMs);
      expect(capturedExtras!['timeoutMs'], 1800000);
      expect(capturedExtras!['subText'], 'متبقي على الموعد');
      expect(capturedExtras!['afterTitle'], 'بعد انتهاء الصوت');
      expect(capturedExtras!['afterTimeoutMs'], 1800000);
    });

    test('share_image_card delegates declarative poster spec to host',
        () async {
      Map<String, Object?>? receivedSpec;
      QappHostCapabilityBridge.setPlatformDelegate(
        QappPlatformCapabilityDelegate(
          onShareImageCard: (pkgId, workDir, spec) async {
            receivedSpec = spec;
            return {'ok': true, 'shared': true, 'bytes': 4096};
          },
        ),
      );

      final res = await QappHostCapabilityBridge.invoke(
        packageId: 'org.quds.test_card',
        instanceId: 'inst_3',
        workDirPath: tmpDir.path,
        capability: '',
        action: 'share_image_card',
        deniedCapabilities: const <String>{},
        payload: {
          'title': 'Schedule Card',
          'rows': [
            {'label': 'Row 1', 'value': '12:00'},
          ],
        },
      );
      expect(res['ok'], isTrue);
      expect(res['shared'], isTrue);
      expect(receivedSpec?['title'], 'Schedule Card');
    });
  });
}
