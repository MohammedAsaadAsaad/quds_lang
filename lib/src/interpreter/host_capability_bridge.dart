/// Unified Host-Mediated Capability Bridge for Quds `.qapp` packages & services.
///
/// Every sensitive, OS, hardware, hosting, keystore, shared-volume, and
/// inter-package operation invoked by an interpreted `.qapp` via `quds:runtime`
/// flows through [QappHostCapabilityBridge.invoke], which strictly enforces:
/// 1. OS platform availability ([QudsCapabilityCatalog.isSupportedOn])
/// 2. User-granted host permission (`!deniedCapabilities.contains(capability)`)
/// 3. Clean teardown of bound resources (local HTTP servers, alarms, wakelocks)
///    when an instance stops.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import 'capability_catalog.dart';
import 'qapp_isolated_runner.dart';
import 'qapp_service_runner.dart';

/// Platform-specific delegate plugged in by the Host application (e.g. Quds
/// Player on Android/Desktop) for OS UI & hardware bridges.
class QappPlatformCapabilityDelegate {
  const QappPlatformCapabilityDelegate({
    this.onNotify,
    this.onNotifyRich,
    this.onClipboardRead,
    this.onClipboardWrite,
    this.onSetWakeLock,
    this.onAuthenticateBiometric,
    this.onOpenExternalUrl,
    this.onPickSharedFile,
    this.onCheckOsPermission,
    this.onRequestOsPermission,
    this.onHardwareStatus,
    this.onScheduleOsAlarm,
    this.onScheduleOsAlarmRich,
    this.onCancelOsAlarm,
    this.onCancelAllOsAlarms,
    this.onListOsAlarms,
    this.onPlayAlarmSound,
    this.onPlayMediaSeekable,
    this.onStopAlarmSound,
    this.onGetAudioStatus,
    this.onSeekAudio,
    this.onPauseAudio,
    this.onResumeAudio,
    this.onSetAudioSpeed,
    this.onBatteryOptStatus,
    this.onRequestBatteryOpt,
    this.onHaptic,
    this.onShareImageCard,
    this.onRefreshHomeWidgets,
    this.onPinHomeWidget,
    this.onStartPackageService,
    this.onStopPackageService,
    this.onScanQr,
    this.onOpenSystemSettings,
  });

  final Future<Map<String, Object?>> Function(
    String packageId,
    String instanceId,
    int notificationId,
    String title,
    String body,
  )? onNotify;

  final Future<Map<String, Object?>> Function(
    String packageId,
    String instanceId,
    int notificationId,
    String title,
    String body,
    String tapAction,
    Map<String, Object?> tapPayload,
    List<Map<String, Object?>> actions,
  )? onNotifyRich;

  final Future<String?> Function()? onClipboardRead;
  final Future<bool> Function(String text)? onClipboardWrite;
  final Future<bool> Function(String instanceId, bool enabled)? onSetWakeLock;
  final Future<bool> Function(String packageId, String reason)?
      onAuthenticateBiometric;
  final Future<bool> Function(String url)? onOpenExternalUrl;
  final Future<Map<String, Object?>> Function(String packageId)?
      onPickSharedFile;
  final Future<Map<String, Object?>> Function(String capability)?
      onCheckOsPermission;
  final Future<bool> Function(String capability)? onRequestOsPermission;
  final Future<Map<String, Object?>> Function(String capability)?
      onHardwareStatus;
  final Future<Map<String, Object?>> Function(
    String packageId,
    String instanceId,
    String alarmId,
    int triggerAtEpochMs,
    String title,
    String body,
    String soundPath,
    String stopLabel,
    bool repeatDaily,
  )? onScheduleOsAlarm;
  final Future<Map<String, Object?>> Function(
    String packageId,
    String instanceId,
    String alarmId,
    int triggerAtEpochMs,
    String title,
    String body,
    String soundPath,
    String stopLabel,
    bool repeatDaily,
    Map<String, Object?> extras,
  )? onScheduleOsAlarmRich;
  final Future<bool> Function(String packageId, String alarmId)?
      onCancelOsAlarm;
  final Future<int> Function(String packageId)? onCancelAllOsAlarms;
  final Future<List<Map<String, Object?>>> Function(String packageId)?
      onListOsAlarms;
  final Future<Map<String, Object?>> Function(
    String packageId,
    String soundPath,
    String title,
    String body,
    String stopLabel,
  )? onPlayAlarmSound;
  final Future<Map<String, Object?>> Function(
    String packageId,
    String soundPath,
    String title,
    String body,
    String stopLabel,
    int startMs,
  )? onPlayMediaSeekable;
  final Future<bool> Function()? onStopAlarmSound;
  final Future<Map<String, Object?>> Function()? onGetAudioStatus;
  final Future<bool> Function(int positionMs)? onSeekAudio;
  final Future<bool> Function()? onPauseAudio;
  final Future<bool> Function()? onResumeAudio;
  final Future<bool> Function(double speed)? onSetAudioSpeed;
  final Future<Map<String, Object?>> Function()? onBatteryOptStatus;
  final Future<bool> Function()? onRequestBatteryOpt;
  final Future<bool> Function(String style)? onHaptic;
  final Future<Map<String, Object?>> Function(
    String packageId,
    String workDirPath,
    Map<String, Object?> spec,
  )? onShareImageCard;
  final Future<Map<String, Object?>> Function(String packageId)?
      onRefreshHomeWidgets;
  final Future<Map<String, Object?>> Function(
    String packageId,
    Map<String, Object?> config,
  )? onPinHomeWidget;
  final Future<Map<String, Object?>> Function(
    String packageId,
    String instanceId,
    Map<String, String> env,
  )? onStartPackageService;
  final Future<bool> Function(String packageId, String instanceId)?
      onStopPackageService;
  final Future<Map<String, Object?>> Function(String prompt)? onScanQr;
  final Future<bool> Function(String target)? onOpenSystemSettings;
}

class _ActiveLocalServer {
  _ActiveLocalServer({
    required this.instanceId,
    required this.packageId,
    required this.server,
    required this.bindAddress,
    required this.port,
    required this.routes,
  }) : startedAt = DateTime.now();

  final String instanceId;
  final String packageId;
  final HttpServer server;
  final String bindAddress;
  final int port;
  final Map<String, Object?> routes;
  final DateTime startedAt;
  int requestCount = 0;
}

class _ScheduledAlarm {
  _ScheduledAlarm({
    required this.id,
    required this.instanceId,
    required this.fireAt,
    required this.timer,
    required this.command,
  });

  final String id;
  final String instanceId;
  final DateTime fireAt;
  final Timer timer;
  final String command;
}

class _DownloadTaskState {
  _DownloadTaskState({
    required this.taskId,
    required this.url,
    this.isBatch = false,
  });

  final String taskId;
  final String url;
  final bool isBatch;
  String status = 'starting'; // starting | downloading | extracting | done | cancelled | error
  int downloadedBytes = 0;
  int totalBytes = 0;
  int extractedCount = 0;
  int totalEntries = 0;
  bool cancelled = false;
  String error = '';

  Map<String, Object?> toMap() {
    var pct = 0;
    if (status == 'done') {
      pct = 100;
    } else if (isBatch) {
      pct = totalEntries > 0
          ? ((extractedCount / totalEntries) * 100).round().clamp(0, 99)
          : 0;
    } else if (status == 'extracting') {
      final exFrac = totalEntries > 0 ? (extractedCount / totalEntries) : 0.0;
      pct = (80 + (exFrac * 20).round()).clamp(80, 99);
    } else if (totalBytes > 0) {
      pct = ((downloadedBytes / totalBytes) * 80).round().clamp(0, 80);
    }
    return {
      'ok': status != 'error',
      'taskId': taskId,
      'status': status,
      'downloadedBytes': downloadedBytes,
      'totalBytes': totalBytes,
      'extractedCount': extractedCount,
      'totalEntries': totalEntries,
      'percent': pct,
      'error': error,
    };
  }
}

/// Global Host Capability Bridge enforcing all 28 capabilities in
/// [QudsCapabilityCatalog] across Android, Linux, macOS, and Windows.
class QappHostCapabilityBridge {
  QappHostCapabilityBridge._();

  static QappPlatformCapabilityDelegate _delegate =
      const QappPlatformCapabilityDelegate();

  static String? _sharedVolumesRootOverride;
  static String _fallbackClipboard = '';
  static final Map<String, Map<int, _ActiveLocalServer>> _serversByInstance =
      {};
  static final Map<String, Map<String, _ScheduledAlarm>> _alarmsByInstance = {};
  static final Set<String> _wakeLockInstances = {};
  static final List<Map<String, Object?>> _notificationHistory = [];
  static final Map<String, _DownloadTaskState> _downloadTasks = {};

  /// Installs the Host platform delegate (called by Quds Player on startup).
  static void setPlatformDelegate(QappPlatformCapabilityDelegate delegate) {
    _delegate = delegate;
  }

  /// Overrides the root directory for Docker-style named shared volumes.
  static void setSharedVolumesRoot(String? dirPath) {
    _sharedVolumesRootOverride = dirPath;
  }

  /// Recent notifications posted by `.qapp` packages (helpful for Desktop & tests).
  static List<Map<String, Object?>> get recentNotifications =>
      List<Map<String, Object?>>.unmodifiable(_notificationHistory);

  /// Active local HTTP servers bound across all instances.
  static List<Map<String, Object?>> activeServers() {
    final out = <Map<String, Object?>>[];
    for (final map in _serversByInstance.values) {
      for (final s in map.values) {
        out.add({
          'instanceId': s.instanceId,
          'packageId': s.packageId,
          'address': s.bindAddress,
          'port': s.port,
          'url':
              'http://${s.bindAddress == '0.0.0.0' ? '127.0.0.1' : s.bindAddress}:${s.port}',
          'requests': s.requestCount,
          'startedAt': s.startedAt.toIso8601String(),
        });
      }
    }
    return out;
  }

  /// Releases all resources (local HTTP servers, scheduled alarms, wakelocks)
  /// owned by [instanceId].
  static Future<void> releaseInstanceResources(String instanceId) async {
    final svrs = _serversByInstance.remove(instanceId);
    if (svrs != null) {
      for (final s in svrs.values) {
        try {
          await s.server.close(force: true);
        } catch (_) {}
      }
    }
    final alarms = _alarmsByInstance.remove(instanceId);
    if (alarms != null) {
      for (final a in alarms.values) {
        a.timer.cancel();
      }
    }
    if (_wakeLockInstances.remove(instanceId)) {
      try {
        await _delegate.onSetWakeLock?.call(instanceId, false);
      } catch (_) {}
    }
  }

  /// Releases ALL host capability resources across all instances.
  static Future<void> releaseAllResources() async {
    final ids = <String>{
      ..._serversByInstance.keys,
      ..._alarmsByInstance.keys,
      ..._wakeLockInstances,
    };
    for (final id in ids) {
      await releaseInstanceResources(id);
    }
  }

  /// Unified entry point invoked by `_qappWorkerEntry` / `_serviceWorkerEntry`
  /// via Isolate IPC whenever a `.qapp` calls any host-mediated capability in
  /// `quds:runtime`.
  static Future<Map<String, Object?>> invoke({
    required String packageId,
    required String instanceId,
    required String workDirPath,
    required Set<String> deniedCapabilities,
    required String capability,
    required String action,
    required Map<String, Object?> payload,
  }) async {
    final cap = capability.trim().toLowerCase();
    final os = Platform.operatingSystem.toLowerCase();

    // 1. Platform support check (skip only for read-only metadata queries)
    if (cap.isNotEmpty) {
      final spec = QudsCapabilityCatalog.byId(cap);
      if (spec != null && !spec.isSupportedOn(os)) {
        return {
          'ok': false,
          'unsupportedPlatform': true,
          'capability': cap,
          'platform': os,
          'error':
              'Capability "$cap" is not supported on "$os" (supported: ${spec.supportedPlatforms.join(", ")}).',
        };
      }
      // 2. Host permission check (enforced strictly outside the isolate!)
      if (deniedCapabilities.contains(cap)) {
        return {
          'ok': false,
          'denied': true,
          'capability': cap,
          'error':
              'Permission denied: capability "$cap" is not granted by Quds Player. Call runtime.requestPermission("$cap", reason).',
        };
      }
    }

    try {
      switch (action) {
        // ── Notifications ──────────────────────────────────────────────────
        case 'notify':
          final title = '${payload['title'] ?? packageId}'.trim();
          final body = '${payload['body'] ?? ''}'.trim();
          final notifId = (payload['id'] is int)
              ? payload['id'] as int
              : (DateTime.now().millisecondsSinceEpoch % 100000);
          final tapAction = '${payload['action'] ?? ''}'.trim();
          final tapPayload = payload['payload'] is Map
              ? <String, Object?>{
                  for (final e in (payload['payload'] as Map).entries)
                    '${e.key}': e.value,
                }
              : <String, Object?>{};
          final richActions = <Map<String, Object?>>[];
          final rawActions = payload['actions'];
          if (rawActions is List) {
            for (final item in rawActions) {
              if (item is Map) {
                richActions.add({
                  for (final e in item.entries) '${e.key}': e.value,
                });
              }
            }
          }
          final entry = <String, Object?>{
            'id': notifId,
            'packageId': packageId,
            'instanceId': instanceId,
            'title': title,
            'body': body,
            if (tapAction.isNotEmpty) 'action': tapAction,
            if (richActions.isNotEmpty) 'actions': richActions,
            'ts': DateTime.now().toIso8601String(),
          };
          _notificationHistory.add(entry);
          if (_notificationHistory.length > 50) {
            _notificationHistory.removeAt(0);
          }
          QappRuntimeLogStore.record(
            instanceId,
            level: 'info',
            message: 'Notification #$notifId: $title — $body',
            workDirPath: workDirPath,
          );
          if (_delegate.onNotifyRich != null) {
            return await _delegate.onNotifyRich!(
              packageId,
              instanceId,
              notifId,
              title,
              body,
              tapAction,
              tapPayload,
              richActions,
            );
          }
          if (_delegate.onNotify != null) {
            return await _delegate.onNotify!(
              packageId,
              instanceId,
              notifId,
              title,
              body,
            );
          }
          if (Platform.isLinux &&
              !Platform.environment.containsKey('FLUTTER_TEST')) {
            try {
              await Process.run('notify-send', [title, body]);
            } catch (_) {}
          }
          return {'ok': true, 'id': notifId, 'delivered': true};

        // ── Clipboard ──────────────────────────────────────────────────────
        case 'clipboard_read':
          if (_delegate.onClipboardRead != null) {
            final txt = await _delegate.onClipboardRead!();
            return {'ok': true, 'text': txt ?? ''};
          }
          return {'ok': true, 'text': _fallbackClipboard};

        case 'clipboard_write':
          final text = '${payload['text'] ?? ''}';
          _fallbackClipboard = text;
          if (_delegate.onClipboardWrite != null) {
            final saved = await _delegate.onClipboardWrite!(text);
            return {'ok': saved, 'length': text.length};
          }
          return {'ok': true, 'length': text.length};

        // ── WakeLock ───────────────────────────────────────────────────────
        case 'wakelock_set':
          final enabled = payload['enabled'] == true;
          if (enabled) {
            _wakeLockInstances.add(instanceId);
          } else {
            _wakeLockInstances.remove(instanceId);
          }
          var ok = true;
          if (_delegate.onSetWakeLock != null) {
            ok = await _delegate.onSetWakeLock!(instanceId, enabled);
          }
          return {'ok': ok, 'enabled': enabled};

        // ── Scheduled Alarms (In-Memory + OS-Persistent) ───────────────────
        case 'alarm_schedule':
          final alarmId =
              '${payload['id'] ?? 'alarm_${DateTime.now().millisecondsSinceEpoch}'}';
          final delaySec = (payload['delaySec'] is num)
              ? (payload['delaySec'] as num).toDouble().clamp(0.2, 604800.0)
              : 5.0;
          final command = '${payload['command'] ?? 'alarm_fired'}';
          final cmdPayload = payload['payload'] is Map
              ? {
                  for (final e in (payload['payload'] as Map).entries)
                    '${e.key}': e.value,
                }
              : <String, Object?>{};
          final liveChronometer = cmdPayload['liveChronometer'] == true ||
              payload['liveChronometer'] == true;
          final chronometerCountDown =
              cmdPayload['chronometerCountDown'] == true ||
                  payload['chronometerCountDown'] == true;
          final rawChronoBase = cmdPayload['chronometerBaseEpochMs'] ??
              cmdPayload['chronometerBaseMs'] ??
              payload['chronometerBaseEpochMs'] ??
              payload['chronometerBaseMs'];
          final rawTimeout = cmdPayload['timeoutMs'] ?? payload['timeoutMs'];
          final timeoutMs =
              rawTimeout is num && rawTimeout > 0 ? rawTimeout.toInt() : 0;
          final subText =
              '${cmdPayload['subText'] ?? payload['subText'] ?? ''}'.trim();
          final afterTitle =
              '${cmdPayload['afterTitle'] ?? payload['afterTitle'] ?? ''}'
                  .trim();
          final afterBody =
              '${cmdPayload['afterBody'] ?? payload['afterBody'] ?? ''}'.trim();
          final afterSubText =
              '${cmdPayload['afterSubText'] ?? payload['afterSubText'] ?? ''}'
                  .trim();
          final rawAfterTimeout =
              cmdPayload['afterTimeoutMs'] ?? payload['afterTimeoutMs'];
          final afterTimeoutMs = rawAfterTimeout is num && rawAfterTimeout > 0
              ? rawAfterTimeout.toInt()
              : 0;
          final persistent = cmdPayload['persistent'] == true ||
              payload['persistent'] == true ||
              liveChronometer ||
              (cmdPayload['soundFile'] != null &&
                  '${cmdPayload['soundFile']}'.trim().isNotEmpty);
          final alarmTitle =
              '${cmdPayload['title'] ?? payload['title'] ?? 'Quds Alarm'}';
          final alarmBody = '${cmdPayload['body'] ?? payload['body'] ?? ''}';
          final stopLabel =
              '${cmdPayload['stopLabel'] ?? payload['stopLabel'] ?? 'إيقاف'}';
          final repeatDaily = cmdPayload['repeatDaily'] == true ||
              payload['repeatDaily'] == true;
          final rawSound =
              '${cmdPayload['soundFile'] ?? payload['soundFile'] ?? ''}'.trim();
          final resolvedSound =
              _resolveSandboxedAssetPath(workDirPath, rawSound);

          final instAlarms = _alarmsByInstance.putIfAbsent(
            instanceId,
            () => <String, _ScheduledAlarm>{},
          );
          instAlarms.remove(alarmId)?.timer.cancel();
          final fireAt = DateTime.now()
              .add(Duration(milliseconds: (delaySec * 1000).round()));
          final chronometerBaseMs = (rawChronoBase is num && rawChronoBase > 0)
              ? rawChronoBase.toInt()
              : fireAt.millisecondsSinceEpoch;
          final richExtras = <String, Object?>{
            'liveChronometer': liveChronometer,
            'chronometerCountDown': chronometerCountDown,
            'chronometerBaseMs': chronometerBaseMs,
            'timeoutMs': timeoutMs,
            'subText': subText,
            'afterTitle': afterTitle,
            'afterBody': afterBody,
            'afterSubText': afterSubText,
            'afterTimeoutMs': afterTimeoutMs,
          };

          Map<String, Object?>? osAlarmRes;
          if (persistent && _delegate.onScheduleOsAlarmRich != null) {
            osAlarmRes = await _delegate.onScheduleOsAlarmRich!(
              packageId,
              instanceId,
              alarmId,
              fireAt.millisecondsSinceEpoch,
              alarmTitle,
              alarmBody,
              resolvedSound,
              stopLabel,
              repeatDaily,
              richExtras,
            );
          } else if (persistent && _delegate.onScheduleOsAlarm != null) {
            osAlarmRes = await _delegate.onScheduleOsAlarm!(
              packageId,
              instanceId,
              alarmId,
              fireAt.millisecondsSinceEpoch,
              alarmTitle,
              alarmBody,
              resolvedSound,
              stopLabel,
              repeatDaily,
            );
          }

          final osHandled = osAlarmRes != null && osAlarmRes['ok'] == true;
          final timer = Zone.root.createTimer(
            Duration(milliseconds: (delaySec * 1000).round()),
            () async {
              instAlarms.remove(alarmId);
              if (osHandled) return;
              QappRuntimeLogStore.record(
                instanceId,
                level: 'lifecycle',
                message: 'Alarm "$alarmId" fired -> command "$command"',
                workDirPath: workDirPath,
              );
              if (QappServiceRegistry.isRunning(instanceId)) {
                await QappServiceRegistry.callService(
                  instanceId,
                  command,
                  {'alarmId': alarmId, ...cmdPayload},
                );
              }
            },
          );
          instAlarms[alarmId] = _ScheduledAlarm(
            id: alarmId,
            instanceId: instanceId,
            fireAt: fireAt,
            timer: timer,
            command: command,
          );
          return {
            'ok': true,
            'id': alarmId,
            'delaySec': delaySec,
            'fireAt': fireAt.toIso8601String(),
            'persistent': osHandled,
            'soundResolved': resolvedSound.isNotEmpty,
            if (osAlarmRes != null) ...osAlarmRes,
          };

        case 'alarm_cancel':
          final alarmId = '${payload['id'] ?? ''}';
          final removed = _alarmsByInstance[instanceId]?.remove(alarmId);
          removed?.timer.cancel();
          var osCancelled = false;
          if (_delegate.onCancelOsAlarm != null && alarmId.isNotEmpty) {
            osCancelled = await _delegate.onCancelOsAlarm!(packageId, alarmId);
          }
          return {
            'ok': true,
            'cancelled': removed != null || osCancelled,
            'osCancelled': osCancelled,
          };

        case 'alarm_cancel_all':
          final removedAll = _alarmsByInstance.remove(instanceId);
          var memCount = 0;
          if (removedAll != null) {
            for (final a in removedAll.values) {
              a.timer.cancel();
              memCount++;
            }
          }
          var osCount = 0;
          if (_delegate.onCancelAllOsAlarms != null) {
            osCount = await _delegate.onCancelAllOsAlarms!(packageId);
          }
          return {
            'ok': true,
            'cancelledCount': osCount > memCount ? osCount : memCount,
            'osCancelledCount': osCount,
            'memCancelledCount': memCount,
          };

        case 'alarm_list':
          final byId = <String, Map<String, Object?>>{};
          for (final a in (_alarmsByInstance[instanceId]?.values ??
              const <_ScheduledAlarm>[])) {
            byId[a.id] = {
              'id': a.id,
              'command': a.command,
              'fireAt': a.fireAt.toIso8601String(),
              'persistent': false,
            };
          }
          var osCount = 0;
          if (_delegate.onListOsAlarms != null) {
            final osAlarms = await _delegate.onListOsAlarms!(packageId);
            osCount = osAlarms.length;
            for (final oa in osAlarms) {
              final id = '${oa['id'] ?? ''}';
              if (id.isEmpty) continue;
              final triggerMs = (oa['triggerAtEpochMs'] as num?)?.toInt() ?? 0;
              byId[id] = {
                ...?(byId[id]),
                ...oa,
                'id': id,
                'persistent': true,
                if (triggerMs > 0)
                  'fireAt': DateTime.fromMillisecondsSinceEpoch(triggerMs)
                      .toIso8601String(),
              };
            }
          }
          return {
            'ok': true,
            'alarms': byId.values.toList(),
            'count': byId.length,
            'osCount': osCount,
          };

        case 'audio_play_file':
          final rawSound = '${payload['soundFile'] ?? ''}'.trim();
          final startMs = (payload['startMs'] is num)
              ? (payload['startMs'] as num).toInt().clamp(0, 1 << 30)
              : 0;
          final isRemoteUrl =
              rawSound.startsWith('https://') || rawSound.startsWith('http://');
          final resolvedSound = isRemoteUrl
              ? rawSound
              : _resolveSandboxedAssetPath(workDirPath, rawSound);
          if (resolvedSound.isEmpty) {
            return {
              'ok': false,
              'error': 'Audio file "$rawSound" not found inside app workDir.',
            };
          }
          if (_delegate.onPlayMediaSeekable != null) {
            return await _delegate.onPlayMediaSeekable!(
              packageId,
              resolvedSound,
              '${payload['title'] ?? 'Quds Audio'}',
              '${payload['body'] ?? ''}',
              '${payload['stopLabel'] ?? 'إيقاف'}',
              startMs,
            );
          }
          if (_delegate.onPlayAlarmSound != null) {
            return await _delegate.onPlayAlarmSound!(
              packageId,
              resolvedSound,
              '${payload['title'] ?? 'Quds Audio'}',
              '${payload['body'] ?? ''}',
              '${payload['stopLabel'] ?? 'إيقاف'}',
            );
          }
          return {
            'ok': true,
            'played': true,
            'soundPath': resolvedSound,
            'startMs': startMs,
            'simulated': true,
          };

        case 'audio_stop_file':
          if (_delegate.onStopAlarmSound != null) {
            final ok = await _delegate.onStopAlarmSound!();
            return {'ok': ok, 'stopped': ok};
          }
          return {'ok': true, 'stopped': true};

        case 'audio_get_status':
          if (_delegate.onGetAudioStatus != null) {
            return await _delegate.onGetAudioStatus!();
          }
          return {
            'ok': true,
            'playing': false,
            'paused': false,
            'preparing': false,
            'completed': false,
            'stopped': false,
            'stopReason': 'none',
            'positionMs': 0,
            'durationMs': 0,
            'soundPath': '',
          };

        case 'audio_seek':
          final posMs = (payload['positionMs'] is num)
              ? (payload['positionMs'] as num).toInt().clamp(0, 1 << 30)
              : 0;
          if (_delegate.onSeekAudio != null) {
            final ok = await _delegate.onSeekAudio!(posMs);
            return {'ok': ok, 'positionMs': posMs};
          }
          return {'ok': true, 'positionMs': posMs, 'simulated': true};

        case 'audio_pause':
          if (_delegate.onPauseAudio != null) {
            final ok = await _delegate.onPauseAudio!();
            return {'ok': ok, 'paused': ok};
          }
          return {'ok': true, 'paused': true, 'simulated': true};

        case 'audio_resume':
          if (_delegate.onResumeAudio != null) {
            final ok = await _delegate.onResumeAudio!();
            return {'ok': ok, 'playing': ok};
          }
          return {'ok': true, 'playing': true, 'simulated': true};

        case 'audio_set_speed':
          final spd = (payload['speed'] is num)
              ? (payload['speed'] as num).toDouble().clamp(0.5, 2.0)
              : 1.0;
          if (_delegate.onSetAudioSpeed != null) {
            final ok = await _delegate.onSetAudioSpeed!(spd);
            return {'ok': ok, 'speed': spd};
          }
          return {'ok': true, 'speed': spd, 'simulated': true};

        // ── Sandboxed HTTP Fetch, Single-File & Background ZIP Downloader ──
        case 'http_get_text':
          final url = '${payload['url'] ?? ''}'.trim();
          return await _httpGetText(url);

        case 'download_file':
          final url = '${payload['url'] ?? ''}'.trim();
          final relPath = '${payload['relPath'] ?? ''}'.trim();
          return await _downloadFileToWorkDir(workDirPath, url, relPath);

        case 'download_zip_start':
          final taskId = '${payload['taskId'] ?? 'zip_1'}'.trim();
          final url = '${payload['url'] ?? ''}'.trim();
          final targetDir = '${payload['targetDir'] ?? ''}'.trim();
          final flatten = payload['flatten'] == true;
          return _startDownloadZipTask(
            packageId: packageId,
            workDirPath: workDirPath,
            taskId: taskId.isEmpty ? 'zip_1' : taskId,
            url: url,
            targetDir: targetDir,
            flatten: flatten,
          );

        case 'download_batch_start':
          final taskId = '${payload['taskId'] ?? 'batch_1'}'.trim();
          final rawItems = payload['items'];
          final items = <Map<String, String>>[];
          if (rawItems is List) {
            for (final it in rawItems) {
              if (it is Map) {
                final u = '${it['url'] ?? ''}'.trim();
                final rp = '${it['relPath'] ?? ''}'.trim();
                if (u.isNotEmpty && rp.isNotEmpty) {
                  items.add({'url': u, 'relPath': rp});
                }
              }
            }
          }
          return _startDownloadBatchTask(
            packageId: packageId,
            workDirPath: workDirPath,
            taskId: taskId.isEmpty ? 'batch_1' : taskId,
            items: items,
          );

        case 'download_cancel':
          final taskId = '${payload['taskId'] ?? 'zip_1'}'.trim();
          final key = '$packageId::${taskId.isEmpty ? 'zip_1' : taskId}';
          final st = _downloadTasks[key];
          if (st != null) {
            st.cancelled = true;
            if (st.status == 'starting' ||
                st.status == 'downloading' ||
                st.status == 'extracting') {
              st.status = 'cancelled';
            }
            return {'ok': true, 'cancelled': true, ...st.toMap()};
          }
          return {'ok': true, 'cancelled': false, 'status': 'idle'};

        case 'download_zip_progress':
          final taskId = '${payload['taskId'] ?? 'zip_1'}'.trim();
          final key = '$packageId::${taskId.isEmpty ? 'zip_1' : taskId}';
          final st = _downloadTasks[key];
          if (st == null) {
            return {
              'ok': true,
              'taskId': taskId,
              'status': 'idle',
              'downloadedBytes': 0,
              'totalBytes': 0,
              'extractedCount': 0,
              'totalEntries': 0,
              'percent': 0,
              'error': '',
            };
          }
          return st.toMap();

        case 'workdir_file_exists':
          if (workDirPath.trim().isEmpty) {
            return {'ok': true, 'exists': false, 'bytes': 0};
          }
          final relPath = _safeRelFilePath('${payload['relPath'] ?? ''}');
          final f = File('$workDirPath/$relPath');
          if (!f.existsSync()) {
            return {'ok': true, 'exists': false, 'bytes': 0};
          }
          final len = f.lengthSync();
          return {'ok': true, 'exists': len > 0, 'bytes': len};

        case 'workdir_dir_count':
          if (workDirPath.trim().isEmpty) {
            return {'ok': true, 'count': 0};
          }
          final rawDir = '${payload['relDir'] ?? ''}'.trim();
          final suffix = '${payload['suffix'] ?? ''}'.trim().toLowerCase();
          final dirPath = (rawDir.isEmpty || rawDir == '.')
              ? workDirPath
              : '$workDirPath/${_safeRelFilePath(rawDir)}';
          final dir = Directory(dirPath);
          if (!dir.existsSync()) {
            return {'ok': true, 'count': 0};
          }
          var count = 0;
          for (final ent in dir.listSync(recursive: false, followLinks: false)) {
            if (ent is File) {
              final name = ent.uri.pathSegments.isNotEmpty
                  ? ent.uri.pathSegments.last.toLowerCase()
                  : '';
              if (name.isEmpty || name.startsWith('.') || name.endsWith('.part')) {
                continue;
              }
              if (suffix.isEmpty || name.endsWith(suffix)) {
                count++;
              }
            }
          }
          return {'ok': true, 'count': count};

        case 'workdir_read_text':
          if (workDirPath.trim().isEmpty) {
            return {'ok': true, 'exists': false, 'text': ''};
          }
          final relPath = _safeRelFilePath('${payload['relPath'] ?? ''}');
          if (relPath.isEmpty) {
            return {'ok': false, 'exists': false, 'text': '', 'error': 'Invalid path'};
          }
          final f = File('$workDirPath/$relPath');
          if (!f.existsSync()) {
            return {'ok': true, 'exists': false, 'text': ''};
          }
          try {
            final txt = await f.readAsString();
            return {'ok': true, 'exists': true, 'text': txt};
          } catch (e) {
            return {'ok': false, 'exists': false, 'text': '', 'error': '$e'};
          }

        case 'workdir_query_json':
          if (workDirPath.trim().isEmpty) {
            return {'ok': true, 'exists': false, 'found': false};
          }
          final qRelPath = _safeRelFilePath('${payload['relPath'] ?? ''}');
          if (qRelPath.isEmpty) {
            return {'ok': false, 'exists': false, 'found': false, 'error': 'Invalid path'};
          }
          final qf = File('$workDirPath/$qRelPath');
          if (!qf.existsSync()) {
            return {'ok': true, 'exists': false, 'found': false};
          }
          try {
            final decoded = jsonDecode(await qf.readAsString());
            final listKey = '${payload['listKey'] ?? ''}'.trim();
            final matchField = '${payload['matchField'] ?? ''}'.trim();
            final matchVal = '${payload['matchValue'] ?? ''}'.trim();
            List<Object?>? list;
            if (decoded is List) {
              list = decoded;
            } else if (decoded is Map) {
              if (listKey.isNotEmpty && decoded[listKey] is List) {
                list = decoded[listKey] as List<Object?>;
              } else if (matchField.isEmpty) {
                return {'ok': true, 'exists': true, 'found': true, 'item': decoded};
              }
            }
            if (list != null) {
              for (final el in list) {
                if (el is Map && '${el[matchField] ?? ''}' == matchVal) {
                  return {'ok': true, 'exists': true, 'found': true, 'item': el};
                }
              }
            }
            return {'ok': true, 'exists': true, 'found': false};
          } catch (e) {
            return {'ok': false, 'exists': true, 'found': false, 'error': '$e'};
          }

        case 'workdir_delete':
          if (workDirPath.trim().isEmpty) {
            return {'ok': false, 'deleted': false};
          }
          final relPath = _safeRelFilePath('${payload['relPath'] ?? ''}');
          if (relPath.isEmpty) {
            return {'ok': false, 'deleted': false, 'error': 'Invalid path'};
          }
          final targetPath = '$workDirPath/$relPath';
          try {
            final d = Directory(targetPath);
            if (d.existsSync()) {
              d.deleteSync(recursive: true);
              return {'ok': true, 'deleted': true};
            }
            final f = File(targetPath);
            if (f.existsSync()) {
              f.deleteSync();
              return {'ok': true, 'deleted': true};
            }
            return {'ok': true, 'deleted': false};
          } catch (e) {
            return {'ok': false, 'deleted': false, 'error': '$e'};
          }

        case 'workdir_size':
          if (workDirPath.trim().isEmpty) {
            return {'ok': true, 'bytes': 0, 'files': 0};
          }
          final rawDir = '${payload['relDir'] ?? ''}'.trim();
          final dirPath = (rawDir.isEmpty || rawDir == '.')
              ? workDirPath
              : '$workDirPath/${_safeRelFilePath(rawDir)}';
          final dir = Directory(dirPath);
          if (!dir.existsSync()) {
            return {'ok': true, 'bytes': 0, 'files': 0};
          }
          var totalBytes = 0;
          var fileCount = 0;
          try {
            for (final ent in dir.listSync(recursive: true, followLinks: false)) {
              if (ent is File) {
                fileCount++;
                totalBytes += ent.lengthSync();
              }
            }
          } catch (_) {}
          return {'ok': true, 'bytes': totalBytes, 'files': fileCount};

        case 'battery_opt_status':
          if (_delegate.onBatteryOptStatus != null) {
            return await _delegate.onBatteryOptStatus!();
          }
          return {
            'ok': true,
            'unrestricted': true,
            'platform': os,
          };

        case 'battery_opt_request':
          if (_delegate.onRequestBatteryOpt != null) {
            final ok = await _delegate.onRequestBatteryOpt!();
            return {'ok': ok, 'requested': true};
          }
          return {'ok': true, 'requested': false, 'unrestricted': true};

        case 'haptic':
          final style = '${payload['style'] ?? 'light'}';
          if (_delegate.onHaptic != null) {
            final ok = await _delegate.onHaptic!(style);
            return {'ok': ok, 'style': style};
          }
          return {'ok': true, 'style': style};

        case 'share_image_card':
          if (_delegate.onShareImageCard != null) {
            return await _delegate.onShareImageCard!(
              packageId,
              workDirPath,
              payload,
            );
          }
          return {
            'ok': false,
            'unsupported': true,
            'error': 'Image card sharing is not attached to this host.',
          };

        case 'refresh_home_widgets':
          if (_delegate.onRefreshHomeWidgets != null) {
            return await _delegate.onRefreshHomeWidgets!(packageId);
          }
          return {'ok': true, 'refreshed': false};

        case 'pin_home_widget':
          if (_delegate.onPinHomeWidget != null) {
            return await _delegate.onPinHomeWidget!(packageId, payload);
          }
          return {'ok': false, 'supported': false};

        case 'scan_qr':
          final prompt = '${payload['prompt'] ?? 'Scan QR Code'}';
          if (_delegate.onScanQr != null) {
            return await _delegate.onScanQr!(prompt);
          }
          return {'ok': false, 'unsupported': true, 'error': 'QR scanner unavailable on this host'};

        case 'open_system_settings':
          final target = '${payload['target'] ?? 'wifi'}';
          if (_delegate.onOpenSystemSettings != null) {
            final ok = await _delegate.onOpenSystemSettings!(target);
            return {'ok': ok, 'target': target};
          }
          return {'ok': false, 'target': target};

        // ── Local / LAN HTTP Server ────────────────────────────────────────
        case 'http_server_start':
          final reqPort = payload['port'] is int
              ? payload['port'] as int
              : int.tryParse('${payload['port'] ?? 0}') ?? 0;
          final exposeLan = cap == 'server.lan' || payload['exposeLan'] == true;
          if (exposeLan && deniedCapabilities.contains('server.lan')) {
            return {
              'ok': false,
              'denied': true,
              'capability': 'server.lan',
              'error': 'LAN exposure requires "server.lan" capability.',
            };
          }
          final rawRoutes = payload['routes'];
          final routes = <String, Object?>{
            if (rawRoutes is Map)
              for (final e in rawRoutes.entries) '${e.key}': e.value,
          };
          final bindAddr = exposeLan
              ? InternetAddress.anyIPv4
              : InternetAddress.loopbackIPv4;
          final instServers = _serversByInstance.putIfAbsent(
            instanceId,
            () => <int, _ActiveLocalServer>{},
          );
          // Close existing server on same port for this instance if restarting
          if (reqPort > 0 && instServers.containsKey(reqPort)) {
            await instServers.remove(reqPort)!.server.close(force: true);
          }
          final server =
              await HttpServer.bind(bindAddr, reqPort, shared: false);
          final actualPort = server.port;
          final active = _ActiveLocalServer(
            instanceId: instanceId,
            packageId: packageId,
            server: server,
            bindAddress: bindAddr.address,
            port: actualPort,
            routes: routes,
          );
          instServers[actualPort] = active;
          server.listen((HttpRequest req) async {
            active.requestCount++;
            final path = req.uri.path;
            final routeVal = active.routes[path] ??
                active.routes['*'] ??
                {
                  'ok': true,
                  'packageId': packageId,
                  'instanceId': instanceId,
                  'path': path,
                  'requests': active.requestCount,
                };
            req.response.headers.set('X-Quds-Package', packageId);
            req.response.headers.set('X-Quds-Instance', instanceId);
            if (routeVal is String) {
              final isHtml = routeVal.trimLeft().startsWith('<');
              req.response.headers.contentType =
                  isHtml ? ContentType.html : ContentType.text;
              req.response.write(routeVal);
            } else {
              req.response.headers.contentType = ContentType.json;
              req.response.write(jsonEncode(routeVal));
            }
            await req.response.close();
          });
          QappRuntimeLogStore.record(
            instanceId,
            level: 'lifecycle',
            message: 'HTTP server started on ${bindAddr.address}:$actualPort',
            workDirPath: workDirPath,
          );
          return {
            'ok': true,
            'port': actualPort,
            'address': bindAddr.address,
            'url': 'http://127.0.0.1:$actualPort',
            'exposeLan': exposeLan,
            'routes': routes.keys.toList(),
          };

        case 'http_server_stop':
          final port = payload['port'] is int
              ? payload['port'] as int
              : int.tryParse('${payload['port'] ?? 0}') ?? 0;
          final instServers = _serversByInstance[instanceId];
          var stopped = 0;
          if (instServers != null) {
            if (port > 0) {
              final s = instServers.remove(port);
              if (s != null) {
                await s.server.close(force: true);
                stopped = 1;
              }
            } else {
              for (final s in instServers.values) {
                await s.server.close(force: true);
                stopped++;
              }
              instServers.clear();
            }
          }
          return {'ok': true, 'stopped': stopped};

        case 'http_server_status':
          final list = [
            for (final s in (_serversByInstance[instanceId]?.values ??
                const <_ActiveLocalServer>[]))
              {
                'port': s.port,
                'address': s.bindAddress,
                'url': 'http://127.0.0.1:${s.port}',
                'requests': s.requestCount,
                'routes': s.routes.keys.toList(),
              },
          ];
          return {'ok': true, 'running': list.isNotEmpty, 'servers': list};

        // ── Encrypted Keystore ─────────────────────────────────────────────
        case 'secret_set':
          final key = '${payload['key'] ?? ''}'.trim();
          final val = '${payload['value'] ?? ''}';
          if (key.isEmpty) {
            return {'ok': false, 'error': 'Secret key cannot be empty.'};
          }
          final vault = _readKeystore(workDirPath, packageId);
          vault[key] = val;
          _writeKeystore(workDirPath, packageId, vault);
          return {'ok': true, 'key': key, 'count': vault.length};

        case 'secret_get':
          final key = '${payload['key'] ?? ''}'.trim();
          final vault = _readKeystore(workDirPath, packageId);
          final exists = vault.containsKey(key);
          return {'ok': true, 'exists': exists, 'value': vault[key]};

        case 'secret_delete':
          final key = '${payload['key'] ?? ''}'.trim();
          final vault = _readKeystore(workDirPath, packageId);
          final removed = vault.remove(key) != null;
          _writeKeystore(workDirPath, packageId, vault);
          return {'ok': true, 'removed': removed, 'count': vault.length};

        case 'secret_keys':
          final vault = _readKeystore(workDirPath, packageId);
          return {'ok': true, 'keys': vault.keys.toList()..sort()};

        // ── Biometrics / Host Identity Check ───────────────────────────────
        case 'biometric_auth':
          final reason = '${payload['reason'] ?? 'Verify your identity'}';
          if (_delegate.onAuthenticateBiometric != null) {
            final verified =
                await _delegate.onAuthenticateBiometric!(packageId, reason);
            return {'ok': verified, 'authenticated': verified};
          }
          return {
            'ok': true,
            'authenticated': true,
            'mode': 'host_simulated',
          };

        // ── Shared Volumes (Docker-style cross-instance / cross-package) ──
        case 'volume_write':
          final vol = _safeVolumeName('${payload['volume'] ?? ''}');
          final relPath = _safeRelFilePath('${payload['path'] ?? ''}');
          final content = '${payload['content'] ?? ''}';
          final file = File(
              '${_resolveSharedVolumeDir(workDirPath, vol).path}/$relPath');
          if (!file.parent.existsSync()) {
            file.parent.createSync(recursive: true);
          }
          file.writeAsStringSync(content);
          return {
            'ok': true,
            'volume': vol,
            'path': relPath,
            'bytes': utf8.encode(content).length,
          };

        case 'volume_read':
          final vol = _safeVolumeName('${payload['volume'] ?? ''}');
          final relPath = _safeRelFilePath('${payload['path'] ?? ''}');
          final file = File(
              '${_resolveSharedVolumeDir(workDirPath, vol).path}/$relPath');
          if (!file.existsSync()) {
            return {'ok': true, 'exists': false, 'content': null};
          }
          return {
            'ok': true,
            'exists': true,
            'content': file.readAsStringSync(),
          };

        case 'volume_list':
          final vol = _safeVolumeName('${payload['volume'] ?? ''}');
          final dir = _resolveSharedVolumeDir(workDirPath, vol);
          final files = <String>[];
          if (dir.existsSync()) {
            final prefix = dir.path.replaceAll('\\', '/');
            for (final entity in dir.listSync(recursive: true)) {
              if (entity is File) {
                final full = entity.path.replaceAll('\\', '/');
                files.add(full.startsWith('$prefix/')
                    ? full.substring(prefix.length + 1)
                    : full);
              }
            }
            files.sort();
          }
          return {'ok': true, 'volume': vol, 'files': files};

        case 'volume_delete':
          final vol = _safeVolumeName('${payload['volume'] ?? ''}');
          final relPath = _safeRelFilePath('${payload['path'] ?? ''}');
          final file = File(
              '${_resolveSharedVolumeDir(workDirPath, vol).path}/$relPath');
          var deleted = false;
          if (file.existsSync()) {
            file.deleteSync();
            deleted = true;
          }
          return {'ok': true, 'deleted': deleted};

        // ── User-Picked External File (fs.shared) ──────────────────────────
        case 'pick_shared_file':
          if (_delegate.onPickSharedFile != null) {
            return await _delegate.onPickSharedFile!(packageId);
          }
          return {
            'ok': false,
            'cancelled': true,
            'error': 'No file picker UI attached to this host.',
          };

        // ── App-Controlled Background Service Lifecycle ────────────────────
        case 'service_start':
          final rawEnv = payload['env'];
          final envMap = <String, String>{
            if (rawEnv is Map)
              for (final e in rawEnv.entries) '${e.key}': '${e.value}',
          };
          if (QappServiceRegistry.isRunning(instanceId)) {
            final cur = QappServiceRegistry.get(instanceId);
            return {
              'ok': true,
              'running': true,
              'alreadyRunning': true,
              'instanceId': instanceId,
              'ticks': cur?.tickCount ?? 0,
            };
          }
          if (_delegate.onStartPackageService != null) {
            return await _delegate.onStartPackageService!(
              packageId,
              instanceId,
              envMap,
            );
          }
          return {
            'ok': false,
            'running': false,
            'error':
                'Host does not expose app-initiated background service startup.',
          };

        case 'service_stop':
          var stopped = false;
          if (_delegate.onStopPackageService != null) {
            stopped =
                await _delegate.onStopPackageService!(packageId, instanceId);
          } else if (QappServiceRegistry.isRunning(instanceId)) {
            await QappServiceRegistry.stopService(instanceId);
            stopped = true;
          }
          return {
            'ok': true,
            'stopped': stopped,
            'running': QappServiceRegistry.isRunning(instanceId),
            'instanceId': instanceId,
          };

        case 'service_status':
          final svc = QappServiceRegistry.get(instanceId);
          final running = QappServiceRegistry.isRunning(instanceId);
          return {
            'ok': true,
            'running': running,
            'instanceId': instanceId,
            'ticks': svc?.tickCount ?? 0,
            'hasBackgroundPermission':
                !deniedCapabilities.contains('background'),
          };

        // ── Inter-Package Service Discovery & IPC (ipc.connect) ────────────
        case 'ipc_list_services':
          final list = [
            for (final s in QappServiceRegistry.activeServices())
              {
                'instanceId': s.instanceId,
                'packageId': s.packageId,
                'instanceName': s.instanceName,
                'isRunning': s.isRunning,
                'ticks': s.tickCount,
              },
          ];
          return {'ok': true, 'services': list};

        case 'ipc_call_target':
          final targetId = '${payload['targetInstanceId'] ?? ''}'.trim();
          final cmd = '${payload['command'] ?? ''}'.trim();
          final rawArgs = payload['payload'];
          final args = <String, Object?>{
            if (rawArgs is Map)
              for (final e in rawArgs.entries) '${e.key}': e.value,
          };
          if (targetId.isEmpty || cmd.isEmpty) {
            return {
              'ok': false,
              'error': 'targetInstanceId and command are required.',
            };
          }
          return await QappServiceRegistry.callService(targetId, cmd, args);

        // ── Open External URL (intent.open) ────────────────────────────────
        case 'open_external_url':
          final url = '${payload['url'] ?? ''}'.trim();
          final uri = Uri.tryParse(url);
          if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
            return {
              'ok': false,
              'error': 'Only validated http:// or https:// URLs are permitted.',
            };
          }
          if (_delegate.onOpenExternalUrl != null) {
            final opened = await _delegate.onOpenExternalUrl!(url);
            return {'ok': opened, 'url': url};
          }
          if (Platform.isLinux &&
              !Platform.environment.containsKey('FLUTTER_TEST')) {
            await Process.start('xdg-open', [url],
                mode: ProcessStartMode.detached);
            return {'ok': true, 'url': url};
          }
          return {'ok': true, 'url': url, 'simulated': true};

        // ── Desktop Process Execution (process.exec) ───────────────────────
        case 'process_exec':
          final exe = '${payload['executable'] ?? ''}'.trim();
          final rawArgs = payload['args'];
          final args = <String>[
            if (rawArgs is List)
              for (final a in rawArgs) '$a',
          ];
          if (exe.isEmpty) {
            return {'ok': false, 'error': 'Executable name is required.'};
          }
          final procRes =
              await Process.run(exe, args).timeout(const Duration(seconds: 6));
          return {
            'ok': procRes.exitCode == 0,
            'exitCode': procRes.exitCode,
            'stdout': '${procRes.stdout}',
            'stderr': '${procRes.stderr}',
          };

        // ── OS Permission & Hardware Status Probes ─────────────────────────
        case 'check_os_permission':
          final targetCap =
              '${payload['capability'] ?? cap}'.trim().toLowerCase();
          if (_delegate.onCheckOsPermission != null) {
            return await _delegate.onCheckOsPermission!(targetCap);
          }
          final spec = QudsCapabilityCatalog.byId(targetCap);
          return {
            'ok': true,
            'capability': targetCap,
            'platform': os,
            'supported': spec?.isSupportedOn(os) ?? false,
            'requiresOsPermission': spec?.requiresOsPermission ?? false,
            'osGranted': true,
          };

        case 'hardware_status':
          final targetCap =
              '${payload['capability'] ?? cap}'.trim().toLowerCase();
          if (_delegate.onHardwareStatus != null) {
            return await _delegate.onHardwareStatus!(targetCap);
          }
          final spec = QudsCapabilityCatalog.byId(targetCap);
          return {
            'ok': true,
            'capability': targetCap,
            'platform': os,
            'available': spec?.isSupportedOn(os) ?? false,
            'granted': !deniedCapabilities.contains(targetCap),
            'detail': 'Host capability bridge ready on $os',
          };

        default:
          return {
            'ok': false,
            'error': 'Unknown host capability action: $action'
          };
      }
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
  }

  // ── Encrypted Keystore Helpers (SHA-256 CTR + Integrity MAC) ─────────────
  static Uint8List _deriveKey(String packageId, Uint8List salt) {
    final hostTag = Platform.localHostname;
    final material = utf8.encode('quds_keystore_v1|$hostTag|$packageId|');
    return qudsSha256Bytes(Uint8List.fromList([...material, ...salt]));
  }

  static Uint8List _xorStream(Uint8List data, Uint8List key, Uint8List nonce) {
    final out = Uint8List(data.length);
    var offset = 0;
    var blockIdx = 0;
    while (offset < data.length) {
      final ctr = ByteData(4)..setUint32(0, blockIdx, Endian.big);
      final blockKey = qudsSha256Bytes(
        Uint8List.fromList([...key, ...nonce, ...ctr.buffer.asUint8List()]),
      );
      final take = min<int>(blockKey.length, data.length - offset);
      for (var i = 0; i < take; i++) {
        out[offset + i] = data[offset + i] ^ blockKey[i];
      }
      offset += take;
      blockIdx++;
    }
    return out;
  }

  static Map<String, String> _readKeystore(String workDirPath, String pkgId) {
    if (workDirPath.trim().isEmpty) return <String, String>{};
    final f = File('$workDirPath/.quds_keystore.enc');
    if (!f.existsSync()) return <String, String>{};
    try {
      final raw = jsonDecode(f.readAsStringSync());
      if (raw is! Map) return <String, String>{};
      final salt = base64Decode('${raw['s'] ?? ''}');
      final nonce = base64Decode('${raw['n'] ?? ''}');
      final cipher = base64Decode('${raw['c'] ?? ''}');
      final mac = '${raw['m'] ?? ''}';
      final key = _deriveKey(pkgId, salt);
      final expectedMac = base64Encode(
        qudsSha256Bytes(Uint8List.fromList([...key, ...nonce, ...cipher])),
      );
      if (mac != expectedMac) return <String, String>{};
      final plainBytes = _xorStream(cipher, key, nonce);
      final decoded = jsonDecode(utf8.decode(plainBytes));
      if (decoded is Map) {
        return {
          for (final e in decoded.entries) '${e.key}': '${e.value ?? ''}'
        };
      }
    } catch (_) {}
    return <String, String>{};
  }

  static void _writeKeystore(
    String workDirPath,
    String pkgId,
    Map<String, String> vault,
  ) {
    if (workDirPath.trim().isEmpty) return;
    final dir = Directory(workDirPath);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final rng = Random.secure();
    final salt =
        Uint8List.fromList(List<int>.generate(16, (_) => rng.nextInt(256)));
    final nonce =
        Uint8List.fromList(List<int>.generate(16, (_) => rng.nextInt(256)));
    final key = _deriveKey(pkgId, salt);
    final plain = Uint8List.fromList(utf8.encode(jsonEncode(vault)));
    final cipher = _xorStream(plain, key, nonce);
    final mac = base64Encode(
      qudsSha256Bytes(Uint8List.fromList([...key, ...nonce, ...cipher])),
    );
    final envelope = {
      'v': 1,
      's': base64Encode(salt),
      'n': base64Encode(nonce),
      'c': base64Encode(cipher),
      'm': mac,
    };
    File('$workDirPath/.quds_keystore.enc')
        .writeAsStringSync(jsonEncode(envelope));
  }

  // ── Shared Volume Sandbox Helpers ────────────────────────────────────────
  static String _safeVolumeName(String raw) {
    final clean = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    if (clean.isEmpty || clean == '.' || clean == '..') {
      throw ArgumentError('Invalid shared volume name: "$raw"');
    }
    return clean;
  }

  static String _safeRelFilePath(String raw) {
    final norm = raw.replaceAll('\\', '/').trim();
    if (norm.isEmpty ||
        norm.startsWith('/') ||
        norm.split('/').any((seg) => seg == '..' || seg.isEmpty)) {
      throw ArgumentError('Invalid relative volume path: "$raw"');
    }
    return norm;
  }

  static Directory _resolveSharedVolumeDir(String workDirPath, String volume) {
    final root = _sharedVolumesRootOverride ??
        (workDirPath.isNotEmpty
            ? '${Directory(workDirPath).parent.path}/__quds_shared_volumes'
            : '${Directory.systemTemp.path}/quds_shared_volumes');
    final dir = Directory('$root/$volume');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static String _resolveSandboxedAssetPath(
      String? workDirPath, String rawFile) {
    if (workDirPath == null || workDirPath.trim().isEmpty) return '';
    final norm = rawFile.replaceAll('\\', '/').trim();
    if (norm.isEmpty ||
        norm.startsWith('/') ||
        norm.split('/').any((seg) => seg == '..' || seg.isEmpty)) {
      return '';
    }
    final direct = File('$workDirPath/$norm');
    if (direct.existsSync()) return direct.path;
    final inAssets = File('$workDirPath/assets/$norm');
    if (inAssets.existsSync()) return inAssets.path;
    return '';
  }

  // ── Generic Sandboxed HTTP & Streaming ZIP Extraction Helpers ────────────
  static Uri? _validatedHttpUri(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  static Future<Map<String, Object?>> _httpGetText(String url) async {
    final uri = _validatedHttpUri(url);
    if (uri == null) {
      return {'ok': false, 'error': 'Invalid HTTP(S) URL: "$url"'};
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..userAgent = 'QudsRuntime/1.0';
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json, text/plain, */*');
      final resp = await req.close().timeout(const Duration(seconds: 25));
      final body = await resp.transform(utf8.decoder).join();
      return {
        'ok': resp.statusCode >= 200 && resp.statusCode < 300,
        'statusCode': resp.statusCode,
        'body': body,
      };
    } catch (e) {
      return {'ok': false, 'statusCode': 0, 'body': '', 'error': '$e'};
    } finally {
      client.close(force: true);
    }
  }

  static Future<Map<String, Object?>> _downloadFileToWorkDir(
    String workDirPath,
    String url,
    String relPath,
  ) async {
    if (workDirPath.trim().isEmpty) {
      return {'ok': false, 'error': 'No app workDir available.'};
    }
    final uri = _validatedHttpUri(url);
    if (uri == null) {
      return {'ok': false, 'error': 'Invalid HTTP(S) URL: "$url"'};
    }
    final safeRel = _safeRelFilePath(relPath);
    final dst = File('$workDirPath/$safeRel');
    final part = File('${dst.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..userAgent = 'QudsRuntime/1.0';
    IOSink? sink;
    try {
      if (!dst.parent.existsSync()) {
        dst.parent.createSync(recursive: true);
      }
      final req = await client.getUrl(uri);
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        await resp.drain<void>();
        return {
          'ok': false,
          'statusCode': resp.statusCode,
          'error': 'HTTP ${resp.statusCode}',
        };
      }
      sink = part.openWrite();
      var total = 0;
      await for (final chunk in resp) {
        sink.add(chunk);
        total += chunk.length;
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (total <= 0) {
        if (part.existsSync()) part.deleteSync();
        return {'ok': false, 'statusCode': resp.statusCode, 'error': 'Empty response'};
      }
      if (dst.existsSync()) dst.deleteSync();
      part.renameSync(dst.path);
      return {
        'ok': true,
        'statusCode': resp.statusCode,
        'path': safeRel,
        'bytes': total,
      };
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (part.existsSync()) part.deleteSync();
      } catch (_) {}
      return {'ok': false, 'statusCode': 0, 'error': '$e'};
    } finally {
      client.close(force: true);
    }
  }

  static Map<String, Object?> _startDownloadZipTask({
    required String packageId,
    required String workDirPath,
    required String taskId,
    required String url,
    required String targetDir,
    required bool flatten,
  }) {
    if (workDirPath.trim().isEmpty) {
      return {'ok': false, 'error': 'No app workDir available.'};
    }
    final uri = _validatedHttpUri(url);
    if (uri == null) {
      return {'ok': false, 'error': 'Invalid HTTP(S) URL: "$url"'};
    }
    final cleanDir = targetDir.trim();
    final safeDir = (cleanDir.isEmpty || cleanDir == '.')
        ? ''
        : _safeRelFilePath(cleanDir);
    final key = '$packageId::$taskId';
    final existing = _downloadTasks[key];
    if (existing != null &&
        (existing.status == 'starting' ||
            existing.status == 'downloading' ||
            existing.status == 'extracting')) {
      return {'started': false, 'alreadyRunning': true, ...existing.toMap()};
    }
    final state = _DownloadTaskState(taskId: taskId, url: url);
    _downloadTasks[key] = state;
    final outRoot = safeDir.isEmpty ? workDirPath : '$workDirPath/$safeDir';
    unawaited(
      _runZipDownloadTask(
        state: state,
        uri: uri,
        workDirPath: workDirPath,
        outRoot: outRoot,
        flatten: flatten,
      ),
    );
    return {'started': true, ...state.toMap()};
  }

  static Future<void> _runZipDownloadTask({
    required _DownloadTaskState state,
    required Uri uri,
    required String workDirPath,
    required String outRoot,
    required bool flatten,
  }) async {
    final safeTag = state.taskId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final tmpZip = File('$workDirPath/.dl_$safeTag.zip.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25)
      ..userAgent = 'QudsRuntime/1.0';
    IOSink? sink;
    try {
      final workDir = Directory(workDirPath);
      if (!workDir.existsSync()) workDir.createSync(recursive: true);
      final targetDirectory = Directory(outRoot);
      if (!targetDirectory.existsSync()) targetDirectory.createSync(recursive: true);

      state.status = 'downloading';
      final req = await client.getUrl(uri);
      final resp = await req.close().timeout(const Duration(seconds: 45));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        await resp.drain<void>();
        state.status = 'error';
        state.error = 'HTTP ${resp.statusCode}';
        return;
      }
      if (resp.contentLength > 0) {
        state.totalBytes = resp.contentLength;
      }
      sink = tmpZip.openWrite();
      await for (final chunk in resp) {
        sink.add(chunk);
        state.downloadedBytes += chunk.length;
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (state.totalBytes <= 0) {
        state.totalBytes = state.downloadedBytes;
      }

      state.status = 'extracting';
      await _extractZipFileToDir(
        zipFile: tmpZip,
        outRoot: outRoot,
        flatten: flatten,
        state: state,
      );
      state.status = 'done';
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      state.status = 'error';
      state.error = '$e';
    } finally {
      client.close(force: true);
      try {
        if (tmpZip.existsSync()) tmpZip.deleteSync();
      } catch (_) {}
    }
  }

  static Future<void> _extractZipFileToDir({
    required File zipFile,
    required String outRoot,
    required bool flatten,
    required _DownloadTaskState state,
  }) async {
    final raf = zipFile.openSync(mode: FileMode.read);
    try {
      final fileLen = raf.lengthSync();
      if (fileLen < 22) {
        throw FormatException('ZIP archive is too small ($fileLen bytes)');
      }
      final tailSize = min<int>(fileLen, 65557);
      raf.setPositionSync(fileLen - tailSize);
      final tail = raf.readSync(tailSize);
      final tailBd = ByteData.sublistView(tail);

      var eocdOff = -1;
      for (var i = tail.length - 22; i >= 0; i--) {
        if (tailBd.getUint32(i, Endian.little) == 0x06054b50) {
          eocdOff = i;
          break;
        }
      }
      if (eocdOff < 0) {
        throw const FormatException('ZIP End-of-Central-Directory not found');
      }

      final cdEntries = tailBd.getUint16(eocdOff + 10, Endian.little);
      final cdSize = tailBd.getUint32(eocdOff + 12, Endian.little);
      final cdOffset = tailBd.getUint32(eocdOff + 16, Endian.little);
      if (cdOffset + cdSize > fileLen) {
        throw const FormatException('Corrupt ZIP Central Directory bounds');
      }

      raf.setPositionSync(cdOffset);
      final cdBytes = raf.readSync(cdSize);
      final cdBd = ByteData.sublistView(cdBytes);

      state.totalEntries = cdEntries;
      var cursor = 0;
      final decoder = ZLibDecoder(raw: true);
      var processed = 0;

      for (var idx = 0; idx < cdEntries && cursor + 46 <= cdBytes.length; idx++) {
        if (cdBd.getUint32(cursor, Endian.little) != 0x02014b50) {
          break;
        }
        final method = cdBd.getUint16(cursor + 10, Endian.little);
        final compSize = cdBd.getUint32(cursor + 20, Endian.little);
        final nameLen = cdBd.getUint16(cursor + 28, Endian.little);
        final extraLen = cdBd.getUint16(cursor + 30, Endian.little);
        final commentLen = cdBd.getUint16(cursor + 32, Endian.little);
        final localHeaderOff = cdBd.getUint32(cursor + 42, Endian.little);

        final nameStart = cursor + 46;
        final nameEnd = nameStart + nameLen;
        if (nameEnd > cdBytes.length) break;
        final rawName = utf8
            .decode(cdBytes.sublist(nameStart, nameEnd), allowMalformed: true)
            .replaceAll('\\', '/');
        cursor = nameEnd + extraLen + commentLen;

        if (rawName.isEmpty ||
            rawName.endsWith('/') ||
            rawName.startsWith('__MACOSX/') ||
            rawName.endsWith('.DS_Store')) {
          continue;
        }

        String relOut;
        if (flatten) {
          final segs = rawName.split('/').where((s) => s.isNotEmpty).toList();
          if (segs.isEmpty) continue;
          relOut = segs.last;
          if (relOut == '.' || relOut == '..' || relOut.startsWith('.')) {
            continue;
          }
        } else {
          final segs = rawName.split('/').where((s) => s.isNotEmpty).toList();
          if (segs.isEmpty || segs.any((s) => s == '..' || s == '.')) {
            continue;
          }
          relOut = segs.join('/');
        }

        if (localHeaderOff + 30 > fileLen) continue;
        raf.setPositionSync(localHeaderOff);
        final lh = raf.readSync(30);
        final lhBd = ByteData.sublistView(lh);
        if (lhBd.getUint32(0, Endian.little) != 0x04034b50) continue;
        final lhNameLen = lhBd.getUint16(26, Endian.little);
        final lhExtraLen = lhBd.getUint16(28, Endian.little);
        final dataOff = localHeaderOff + 30 + lhNameLen + lhExtraLen;
        if (dataOff + compSize > fileLen) continue;

        raf.setPositionSync(dataOff);
        final compBytes = raf.readSync(compSize);
        List<int> outBytes;
        if (method == 0) {
          outBytes = compBytes;
        } else if (method == 8) {
          outBytes = decoder.convert(compBytes);
        } else {
          continue;
        }

        final outFile = File('$outRoot/$relOut');
        if (!outFile.parent.existsSync()) {
          outFile.parent.createSync(recursive: true);
        }
        outFile.writeAsBytesSync(outBytes, flush: false);
        state.extractedCount++;
        processed++;
        if (processed % 12 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }
    } finally {
      raf.closeSync();
    }
  }

  static Map<String, Object?> _startDownloadBatchTask({
    required String packageId,
    required String workDirPath,
    required String taskId,
    required List<Map<String, String>> items,
  }) {
    if (workDirPath.trim().isEmpty) {
      return {'ok': false, 'error': 'No app workDir available.'};
    }
    if (items.isEmpty) {
      return {'ok': false, 'error': 'No items provided for batch download.'};
    }
    final key = '$packageId::$taskId';
    final existing = _downloadTasks[key];
    if (existing != null &&
        !existing.cancelled &&
        (existing.status == 'starting' || existing.status == 'downloading')) {
      return {'started': false, 'alreadyRunning': true, ...existing.toMap()};
    }
    final state = _DownloadTaskState(
      taskId: taskId,
      url: items.first['url'] ?? '',
      isBatch: true,
    )
      ..status = 'downloading'
      ..totalEntries = items.length;
    _downloadTasks[key] = state;
    unawaited(
      _runBatchDownloadTask(
        state: state,
        workDirPath: workDirPath,
        items: items,
      ),
    );
    return {'started': true, ...state.toMap()};
  }

  static Future<void> _runBatchDownloadTask({
    required _DownloadTaskState state,
    required String workDirPath,
    required List<Map<String, String>> items,
  }) async {
    var nextIndex = 0;
    var failedCount = 0;
    String lastErr = '';

    Future<void> worker() async {
      while (!state.cancelled) {
        final idx = nextIndex;
        if (idx >= items.length) return;
        nextIndex = idx + 1;

        final item = items[idx];
        final url = item['url'] ?? '';
        final relPath = item['relPath'] ?? '';
        final safeRel = _safeRelFilePath(relPath);
        if (safeRel.isEmpty) {
          failedCount++;
          lastErr = 'Invalid relPath: $relPath';
          continue;
        }

        final target = File('$workDirPath/$safeRel');
        if (target.existsSync() && target.lengthSync() > 0) {
          state.downloadedBytes += target.lengthSync();
          state.extractedCount++;
          continue;
        }

        var ok = false;
        for (var attempt = 0; attempt < 2 && !state.cancelled; attempt++) {
          final res = await _downloadFileToWorkDir(workDirPath, url, safeRel);
          if (res['ok'] == true) {
            state.downloadedBytes += (res['bytes'] as int? ?? 0);
            state.extractedCount++;
            ok = true;
            break;
          }
          lastErr = '${res['error'] ?? 'Download failed'}';
        }
        if (!ok && !state.cancelled) {
          failedCount++;
        }
      }
    }

    try {
      final workers = <Future<void>>[
        for (var w = 0; w < 4; w++) worker(),
      ];
      await Future.wait(workers);
      if (state.cancelled) {
        state.status = 'cancelled';
      } else if (failedCount > 0 && state.extractedCount < items.length) {
        state.status = 'error';
        state.error =
            lastErr.isNotEmpty ? lastErr : 'Failed $failedCount/${items.length}';
      } else {
        state.status = 'done';
      }
    } catch (e) {
      state.status = 'error';
      state.error = '$e';
    }
  }
}

