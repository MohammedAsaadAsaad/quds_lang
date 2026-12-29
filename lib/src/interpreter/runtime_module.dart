/// General-purpose `quds:runtime` host module for `.qapp` instances and
/// background services (pure Dart, zero `dart:io` / Flutter dependencies).
///
/// Unified runtime capability surface mediating all 28 capabilities in
/// [QudsCapabilityCatalog] through the trusted Host (Quds Player / Runtime):
/// - Container identity & Docker-style `env` variables
/// - Platform capability discovery (`platform`, `availableCapabilities`, `capabilityInfo`)
/// - Host-enforced permissions (`hasPermission`, `permissions`, `requestPermission`)
/// - Background service IPC (`serviceRunning`, `serviceCall`, `listServices`, `serviceCallTarget`)
/// - Unified OS & Host capabilities (`notify`, `clipboardRead/Write`, `setWakeLock`,
///   `scheduleAlarm`, `httpServerStart/Stop/Status`, `secretSet/Get/Delete/Keys`,
///   `authenticateBiometric`, `volumeWrite/Read/List/Delete`, `pickSharedFile`,
///   `openExternalUrl`, `execProcess`, `checkOsPermission`, `hardwareStatus`).
library;

import 'dart:async';

import 'capability_catalog.dart';
import 'host_bridge.dart';

/// Callback invoked when an interpreted `.qapp` requests a host permission.
/// The host (Quds Player) displays its own trusted permission prompt to the
/// user — the package itself can never self-approve permissions.
typedef QudsPermissionPromptCallback = void Function(
  String capability,
  String reason,
);

/// Callback invoked when a foreground UI isolate calls `runtime.serviceCall`
/// to dispatch a command to its paired background service isolate.
typedef QudsServiceIpcCallback = Future<Map<String, Object?>> Function(
  String command,
  Map<String, Object?> payload,
);

/// Callback routing any host-mediated capability invocation through the
/// trusted Host (which strictly enforces OS availability & user grants).
typedef QudsCapabilityInvokeCallback = Future<Map<String, Object?>> Function(
  String capability,
  String action,
  Map<String, Object?> payload,
);

/// Builds the general-purpose `quds:runtime` [QudsHostModule].
QudsHostModule buildQudsRuntimeModule({
  required String packageId,
  required String instanceId,
  String instanceName = '',
  String platform = 'linux',
  Map<String, String> env = const {},
  required Set<String> Function() getDeniedCapabilities,
  QudsPermissionPromptCallback? onRequestPermission,
  bool Function()? isServiceRunning,
  QudsServiceIpcCallback? onServiceCall,
  QudsCapabilityInvokeCallback? onCapabilityInvoke,
}) {
  final normPlatform = platform.trim().toLowerCase();

  bool checkAllowed(String rawCap) {
    final cap = rawCap.trim().toLowerCase();
    if (cap.isEmpty) return false;
    final spec = QudsCapabilityCatalog.byId(cap);
    if (spec != null && !spec.isSupportedOn(normPlatform)) {
      return false;
    }
    final denied = getDeniedCapabilities();
    return !denied.contains(cap);
  }

  Future<Map<String, Object?>> callHost(
    String capability,
    String action,
    Map<String, Object?> payload,
  ) async {
    if (onCapabilityInvoke == null) {
      return <String, Object?>{
        'ok': false,
        'capability': capability,
        'error': 'Host capability bridge is not attached.',
      };
    }
    return await onCapabilityInvoke(capability, action, payload);
  }

  Map<String, Object?> toStrMap(Object? raw) {
    final out = <String, Object?>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        out['${e.key}'] = e.value;
      }
    }
    return out;
  }

  final envCopy = Map<String, String>.unmodifiable(env);
  final b = QudsHostModule.builder(
    'quds:runtime',
    description:
        'Unified Quds Runtime container identity, ENV, OS capability catalog, Host-enforced permissions, background IPC, local HTTP server, encrypted Keystore, shared Volumes, and OS bridges.',
  );

  // ── Identity & Docker-style ENV ───────────────────────────────────────────
  b.function(
    'packageId',
    (pos, named, ctx) => packageId,
    signature: 'packageId() -> String',
  );
  b.function(
    'instanceId',
    (pos, named, ctx) => instanceId,
    signature: 'instanceId() -> String',
  );
  b.function(
    'instanceName',
    (pos, named, ctx) => instanceName.isNotEmpty ? instanceName : instanceId,
    signature: 'instanceName() -> String',
  );
  b.function(
    'platform',
    (pos, named, ctx) => normPlatform,
    signature: 'platform() -> String',
  );
  b.function(
    'env',
    (pos, named, ctx) {
      final key = pos.isNotEmpty ? '${pos[0]}' : '${named['key'] ?? ''}';
      final fallback = pos.length > 1
          ? '${pos[1] ?? ''}'
          : '${named['defaultValue'] ?? named['fallback'] ?? ''}';
      return envCopy[key] ?? fallback;
    },
    signature: 'env(key: String, defaultValue: String = "") -> String',
  );
  b.function(
    'envAll',
    (pos, named, ctx) => Map<String, Object?>.from(envCopy),
    signature: 'envAll() -> Map<String, String>',
  );

  // ── Platform Capability Catalog & Host-Trusted Permissions ────────────────
  b.function(
    'availableCapabilities',
    (pos, named, ctx) =>
        [for (final s in QudsCapabilityCatalog.forPlatform(normPlatform)) s.id],
    signature: 'availableCapabilities() -> List<String>',
  );
  b.function(
    'allCapabilities',
    (pos, named, ctx) => [
      for (final s in QudsCapabilityCatalog.all)
        s.toInfoMap(
          platform: normPlatform,
          granted: checkAllowed(s.id),
        ),
    ],
    signature: 'allCapabilities() -> List<Map>',
  );
  b.function(
    'capabilityInfo',
    (pos, named, ctx) {
      final cap = pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}';
      final spec = QudsCapabilityCatalog.byId(cap);
      if (spec == null) {
        return <String, Object?>{'id': cap, 'known': false, 'granted': false};
      }
      return {
        'known': true,
        ...spec.toInfoMap(
            platform: normPlatform, granted: checkAllowed(spec.id)),
      };
    },
    signature: 'capabilityInfo(capability: String) -> Map',
  );
  b.function(
    'hasPermission',
    (pos, named, ctx) {
      final cap = pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}';
      return checkAllowed(cap);
    },
    signature: 'hasPermission(capability: String) -> bool',
  );
  b.function(
    'permissions',
    (pos, named, ctx) => <String, Object?>{
      for (final spec in QudsCapabilityCatalog.all)
        spec.id: checkAllowed(spec.id),
    },
    signature: 'permissions() -> Map<String, bool>',
  );
  b.function(
    'requestPermission',
    (pos, named, ctx) {
      final cap =
          (pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}')
              .trim()
              .toLowerCase();
      final reason = pos.length > 1
          ? '${pos[1] ?? ''}'
          : '${named['reason'] ?? ''}'.trim();
      if (cap.isEmpty) return false;
      if (checkAllowed(cap)) return true;
      onRequestPermission?.call(cap, reason);
      return false;
    },
    signature:
        'requestPermission(capability: String, reason: String = "") -> bool',
  );

  // ── Background Service Lifecycle & IPC (App-Controlled + Cross-Package) ──
  b.function(
    'serviceRunning',
    (pos, named, ctx) => isServiceRunning?.call() ?? false,
    signature: 'serviceRunning() -> bool',
  );
  b.function(
    'serviceStart',
    (pos, named, ctx) {
      final rawEnv = pos.isNotEmpty ? pos[0] : named['env'];
      return callHost('background', 'service_start', {
        'env': toStrMap(rawEnv),
      });
    },
    signature: 'serviceStart(env: Map = {}) -> Future<Map>',
  );
  b.function(
    'serviceStop',
    (pos, named, ctx) => callHost('', 'service_stop', const {}),
    signature: 'serviceStop() -> Future<Map>',
  );
  b.function(
    'serviceStatus',
    (pos, named, ctx) => callHost('', 'service_status', const {}),
    signature: 'serviceStatus() -> Future<Map>',
  );
  b.function(
    'serviceCall',
    (pos, named, ctx) async {
      final cmd = pos.isNotEmpty ? '${pos[0]}' : '${named['command'] ?? ''}';
      final rawPayload = pos.length > 1 ? pos[1] : named['payload'];
      if (onServiceCall == null) {
        return <String, Object?>{
          'ok': false,
          'error': 'No background service attached to this instance.',
        };
      }
      return await onServiceCall(cmd, toStrMap(rawPayload));
    },
    signature: 'serviceCall(command: String, payload: Map = {}) -> Map',
  );
  b.function(
    'listServices',
    (pos, named, ctx) => callHost('ipc.connect', 'ipc_list_services', const {}),
    signature: 'listServices() -> Future<Map>',
  );
  b.function(
    'serviceCallTarget',
    (pos, named, ctx) {
      final target = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['targetInstanceId'] ?? named['target'] ?? ''}';
      final cmd = pos.length > 1 ? '${pos[1]}' : '${named['command'] ?? ''}';
      final rawPayload = pos.length > 2 ? pos[2] : named['payload'];
      return callHost('ipc.connect', 'ipc_call_target', {
        'targetInstanceId': target,
        'command': cmd,
        'payload': toStrMap(rawPayload),
      });
    },
    signature:
        'serviceCallTarget(targetInstanceId: String, command: String, payload: Map = {}) -> Future<Map>',
  );

  // ── System & Lifecycle Capabilities ───────────────────────────────────────
  b.function(
    'notify',
    (pos, named, ctx) {
      final title = pos.isNotEmpty ? '${pos[0]}' : '${named['title'] ?? ''}';
      final body = pos.length > 1 ? '${pos[1]}' : '${named['body'] ?? ''}';
      final id = pos.length > 2 ? pos[2] : named['id'];
      final action = named['action'];
      final payload = named['payload'];
      final actions = named['actions'];
      return callHost('notifications', 'notify', {
        'title': title,
        'body': body,
        if (id is int) 'id': id,
        if (action is String && action.isNotEmpty) 'action': action,
        if (payload is Map) 'payload': toStrMap(payload),
        if (actions is List) 'actions': actions,
      });
    },
    signature:
        'notify(title: String, body: String, id: int = 0, action: String = "", payload: Map = {}, actions: List = []) -> Future<Map>',
  );
  b.function(
    'clipboardRead',
    (pos, named, ctx) => callHost('clipboard.read', 'clipboard_read', const {}),
    signature: 'clipboardRead() -> Future<Map>',
  );
  b.function(
    'clipboardWrite',
    (pos, named, ctx) {
      final text = pos.isNotEmpty ? '${pos[0]}' : '${named['text'] ?? ''}';
      return callHost('clipboard.write', 'clipboard_write', {'text': text});
    },
    signature: 'clipboardWrite(text: String) -> Future<Map>',
  );
  b.function(
    'setWakeLock',
    (pos, named, ctx) {
      final enabled =
          pos.isNotEmpty ? pos[0] == true : named['enabled'] == true;
      return callHost('wakelock', 'wakelock_set', {'enabled': enabled});
    },
    signature: 'setWakeLock(enabled: bool) -> Future<Map>',
  );
  b.function(
    'scheduleAlarm',
    (pos, named, ctx) {
      final id = pos.isNotEmpty ? '${pos[0]}' : '${named['id'] ?? 'alarm_1'}';
      final delaySec = pos.length > 1 ? pos[1] : (named['delaySec'] ?? 5);
      final cmd =
          pos.length > 2 ? '${pos[2]}' : '${named['command'] ?? 'alarm_fired'}';
      final rawPayload = pos.length > 3 ? pos[3] : named['payload'];
      return callHost('alarms', 'alarm_schedule', {
        'id': id,
        'delaySec': delaySec,
        'command': cmd,
        'payload': toStrMap(rawPayload),
      });
    },
    signature:
        'scheduleAlarm(id: String, delaySec: num, command: String = "alarm_fired", payload: Map = {}) -> Future<Map>',
  );
  b.function(
    'cancelAlarm',
    (pos, named, ctx) {
      final id = pos.isNotEmpty ? '${pos[0]}' : '${named['id'] ?? ''}';
      return callHost('alarms', 'alarm_cancel', {'id': id});
    },
    signature: 'cancelAlarm(id: String) -> Future<Map>',
  );
  b.function(
    'cancelAllAlarms',
    (pos, named, ctx) => callHost('alarms', 'alarm_cancel_all', const {}),
    signature: 'cancelAllAlarms() -> Future<Map>',
  );
  b.function(
    'listAlarms',
    (pos, named, ctx) => callHost('alarms', 'alarm_list', const {}),
    signature: 'listAlarms() -> Future<Map>',
  );
  b.function(
    'playSoundFile',
    (pos, named, ctx) {
      final soundFile =
          pos.isNotEmpty ? '${pos[0]}' : '${named['soundFile'] ?? ''}';
      final title = pos.length > 1
          ? '${pos[1]}'
          : '${named['title'] ?? 'Quds Alarm Audio'}';
      final body = pos.length > 2 ? '${pos[2]}' : '${named['body'] ?? ''}';
      final stopLabel =
          pos.length > 3 ? '${pos[3]}' : '${named['stopLabel'] ?? 'إيقاف'}';
      final rawStart = pos.length > 4 ? pos[4] : named['startMs'];
      final startMs = rawStart is num ? rawStart.toInt() : 0;
      return callHost('alarms', 'audio_play_file', {
        'soundFile': soundFile,
        'title': title,
        'body': body,
        'stopLabel': stopLabel,
        'startMs': startMs,
      });
    },
    signature:
        'playSoundFile(soundFile: String, title: String = "Quds Alarm Audio", body: String = "", stopLabel: String = "إيقاف", startMs: int = 0) -> Future<Map>',
  );
  b.function(
    'stopSoundFile',
    (pos, named, ctx) => callHost('alarms', 'audio_stop_file', const {}),
    signature: 'stopSoundFile() -> Future<Map>',
  );
  b.function(
    'getAudioStatus',
    (pos, named, ctx) => callHost('', 'audio_get_status', const {}),
    signature: 'getAudioStatus() -> Future<Map>',
  );
  b.function(
    'seekAudio',
    (pos, named, ctx) {
      final rawMs = pos.isNotEmpty ? pos[0] : (named['positionMs'] ?? 0);
      final ms = rawMs is num ? rawMs.toInt() : 0;
      return callHost('', 'audio_seek', {'positionMs': ms});
    },
    signature: 'seekAudio(positionMs: int) -> Future<Map>',
  );
  b.function(
    'pauseAudio',
    (pos, named, ctx) => callHost('', 'audio_pause', const {}),
    signature: 'pauseAudio() -> Future<Map>',
  );
  b.function(
    'resumeAudio',
    (pos, named, ctx) => callHost('', 'audio_resume', const {}),
    signature: 'resumeAudio() -> Future<Map>',
  );
  b.function(
    'setAudioSpeed',
    (pos, named, ctx) {
      final raw = pos.isNotEmpty ? pos[0] : named['speed'];
      final spd = (raw is num) ? raw.toDouble() : (double.tryParse('$raw') ?? 1.0);
      return callHost('', 'audio_set_speed', {'speed': spd});
    },
    signature: 'setAudioSpeed(speed: double) -> Future<Map>',
  );
  b.function(
    'httpGetText',
    (pos, named, ctx) {
      final url = pos.isNotEmpty ? '${pos[0]}' : '${named['url'] ?? ''}';
      return callHost('', 'http_get_text', {'url': url});
    },
    signature: 'httpGetText(url: String) -> Future<Map>',
  );
  b.function(
    'downloadFile',
    (pos, named, ctx) {
      final url = pos.isNotEmpty ? '${pos[0]}' : '${named['url'] ?? ''}';
      final relPath = pos.length > 1
          ? '${pos[1]}'
          : '${named['relPath'] ?? named['path'] ?? ''}';
      return callHost('', 'download_file', {
        'url': url,
        'relPath': relPath,
      });
    },
    signature: 'downloadFile(url: String, relPath: String) -> Future<Map>',
  );
  b.function(
    'startDownloadZip',
    (pos, named, ctx) {
      final taskId =
          pos.isNotEmpty ? '${pos[0]}' : '${named['taskId'] ?? 'zip_1'}';
      final url = pos.length > 1 ? '${pos[1]}' : '${named['url'] ?? ''}';
      final targetDir =
          pos.length > 2 ? '${pos[2]}' : '${named['targetDir'] ?? ''}';
      final flatten = pos.length > 3
          ? pos[3] == true
          : (named['flatten'] == true);
      return callHost('', 'download_zip_start', {
        'taskId': taskId,
        'url': url,
        'targetDir': targetDir,
        'flatten': flatten,
      });
    },
    signature:
        'startDownloadZip(taskId: String, url: String, targetDir: String, flatten: bool = false) -> Future<Map>',
  );
  b.function(
    'startDownloadBatch',
    (pos, named, ctx) {
      final taskId =
          pos.isNotEmpty ? '${pos[0]}' : '${named['taskId'] ?? 'batch_1'}';
      final rawItems = pos.length > 1 ? pos[1] : named['items'];
      final items = <Map<String, Object?>>[];
      if (rawItems is List) {
        for (final it in rawItems) {
          if (it is Map) {
            items.add({for (final e in it.entries) '${e.key}': e.value});
          }
        }
      }
      return callHost('', 'download_batch_start', {
        'taskId': taskId,
        'items': items,
      });
    },
    signature:
        'startDownloadBatch(taskId: String, items: List) -> Future<Map>',
  );
  b.function(
    'cancelDownload',
    (pos, named, ctx) {
      final taskId =
          pos.isNotEmpty ? '${pos[0]}' : '${named['taskId'] ?? 'zip_1'}';
      return callHost('', 'download_cancel', {'taskId': taskId});
    },
    signature: 'cancelDownload(taskId: String) -> Future<Map>',
  );
  b.function(
    'downloadProgress',
    (pos, named, ctx) {
      final taskId =
          pos.isNotEmpty ? '${pos[0]}' : '${named['taskId'] ?? 'zip_1'}';
      return callHost('', 'download_zip_progress', {'taskId': taskId});
    },
    signature: 'downloadProgress(taskId: String) -> Future<Map>',
  );
  b.function(
    'workDirExists',
    (pos, named, ctx) {
      final relPath =
          pos.isNotEmpty ? '${pos[0]}' : '${named['relPath'] ?? named['path'] ?? ''}';
      return callHost('', 'workdir_file_exists', {'relPath': relPath});
    },
    signature: 'workDirExists(relPath: String) -> Future<Map>',
  );
  b.function(
    'workDirCount',
    (pos, named, ctx) {
      final relDir =
          pos.isNotEmpty ? '${pos[0]}' : '${named['relDir'] ?? named['dir'] ?? ''}';
      final suffix =
          pos.length > 1 ? '${pos[1]}' : '${named['suffix'] ?? ''}';
      return callHost('', 'workdir_dir_count', {
        'relDir': relDir,
        'suffix': suffix,
      });
    },
    signature: 'workDirCount(relDir: String, suffix: String = "") -> Future<Map>',
  );
  b.function(
    'workDirReadText',
    (pos, named, ctx) {
      final relPath = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['relPath'] ?? named['path'] ?? ''}';
      return callHost('', 'workdir_read_text', {'relPath': relPath});
    },
    signature: 'workDirReadText(relPath: String) -> Future<Map>',
  );
  b.function(
    'workDirQueryJson',
    (pos, named, ctx) {
      final relPath = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['relPath'] ?? named['path'] ?? ''}';
      final listKey =
          pos.length > 1 ? '${pos[1]}' : '${named['listKey'] ?? ''}';
      final matchField =
          pos.length > 2 ? '${pos[2]}' : '${named['matchField'] ?? ''}';
      final matchValue =
          pos.length > 3 ? '${pos[3]}' : '${named['matchValue'] ?? ''}';
      return callHost('', 'workdir_query_json', {
        'relPath': relPath,
        'listKey': listKey,
        'matchField': matchField,
        'matchValue': matchValue,
      });
    },
    signature:
        'workDirQueryJson(relPath: String, listKey: String = "", matchField: String = "", matchValue: String = "") -> Future<Map>',
  );
  b.function(
    'workDirDelete',
    (pos, named, ctx) {
      final relPath = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['relPath'] ?? named['path'] ?? ''}';
      return callHost('', 'workdir_delete', {'relPath': relPath});
    },
    signature: 'workDirDelete(relPath: String) -> Future<Map>',
  );
  b.function(
    'workDirSize',
    (pos, named, ctx) {
      final relDir = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['relDir'] ?? named['dir'] ?? ''}';
      return callHost('', 'workdir_size', {'relDir': relDir});
    },
    signature: 'workDirSize(relDir: String = "") -> Future<Map>',
  );
  b.function(
    'nowMs',
    (pos, named, ctx) => DateTime.now().millisecondsSinceEpoch,
    signature: 'nowMs() -> int',
  );
  b.function(
    'todayKey',
    (pos, named, ctx) {
      final n = DateTime.now();
      final m = n.month.toString().padLeft(2, '0');
      final d = n.day.toString().padLeft(2, '0');
      return '${n.year}-$m-$d';
    },
    signature: 'todayKey() -> String',
  );
  b.function(
    'batteryOptimizationStatus',
    (pos, named, ctx) => callHost('', 'battery_opt_status', const {}),
    signature: 'batteryOptimizationStatus() -> Future<Map>',
  );
  b.function(
    'requestUnrestrictedBackground',
    (pos, named, ctx) => callHost('', 'battery_opt_request', const {}),
    signature: 'requestUnrestrictedBackground() -> Future<Map>',
  );
  b.function(
    'requestBatteryOptimizationExemption',
    (pos, named, ctx) => callHost('', 'battery_opt_request', const {}),
    signature: 'requestBatteryOptimizationExemption() -> Future<Map>',
  );
  b.function(
    'haptic',
    (pos, named, ctx) {
      final style =
          pos.isNotEmpty ? '${pos[0]}' : '${named['style'] ?? 'light'}';
      return callHost('', 'haptic', {'style': style});
    },
    signature: 'haptic(style: String = "light") -> Future<Map>',
  );
  b.function(
    'shareImageCard',
    (pos, named, ctx) {
      final rawSpec = pos.isNotEmpty ? pos[0] : (named['spec'] ?? named);
      return callHost('', 'share_image_card', toStrMap(rawSpec));
    },
    signature: 'shareImageCard(spec: Map) -> Future<Map>',
  );
  b.function(
    'refreshHomeWidgets',
    (pos, named, ctx) => callHost('', 'refresh_home_widgets', const {}),
    signature: 'refreshHomeWidgets() -> Future<Map>',
  );
  b.function(
    'pinHomeWidget',
    (pos, named, ctx) {
      final rawCfg = pos.isNotEmpty ? pos[0] : (named['config'] ?? named);
      return callHost('', 'pin_home_widget', toStrMap(rawCfg));
    },
    signature: 'pinHomeWidget(config: Map = {}) -> Future<Map>',
  );
  b.function(
    'scanQr',
    (pos, named, ctx) {
      final prompt = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['prompt'] ?? 'Scan QR Code'}';
      return callHost('', 'scan_qr', {'prompt': prompt});
    },
    signature: 'scanQr(prompt: String = "Scan QR Code") -> Future<Map>',
  );
  b.function(
    'openSystemSettings',
    (pos, named, ctx) {
      final target = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['target'] ?? 'wifi'}';
      return callHost('', 'open_system_settings', {'target': target});
    },
    signature: 'openSystemSettings(target: String = "wifi") -> Future<Map>',
  );

  // ── Local / LAN HTTP Server ───────────────────────────────────────────────
  b.function(
    'httpServerStart',
    (pos, named, ctx) {
      final port = pos.isNotEmpty ? pos[0] : (named['port'] ?? 0);
      final routes = pos.length > 1 ? pos[1] : named['routes'];
      final exposeLan =
          pos.length > 2 ? pos[2] == true : named['exposeLan'] == true;
      final cap = exposeLan ? 'server.lan' : 'server.local';
      return callHost(cap, 'http_server_start', {
        'port': port,
        'routes': toStrMap(routes),
        'exposeLan': exposeLan,
      });
    },
    signature:
        'httpServerStart(port: int, routes: Map = {}, exposeLan: bool = false) -> Future<Map>',
  );
  b.function(
    'httpServerStop',
    (pos, named, ctx) {
      final port = pos.isNotEmpty ? pos[0] : (named['port'] ?? 0);
      return callHost('server.local', 'http_server_stop', {'port': port});
    },
    signature: 'httpServerStop(port: int = 0) -> Future<Map>',
  );
  b.function(
    'httpServerStatus',
    (pos, named, ctx) => callHost('', 'http_server_status', const {}),
    signature: 'httpServerStatus() -> Future<Map>',
  );

  // ── Encrypted Keystore & Biometrics ───────────────────────────────────────
  b.function(
    'secretSet',
    (pos, named, ctx) {
      final key = pos.isNotEmpty ? '${pos[0]}' : '${named['key'] ?? ''}';
      final val = pos.length > 1 ? '${pos[1]}' : '${named['value'] ?? ''}';
      return callHost('keystore', 'secret_set', {'key': key, 'value': val});
    },
    signature: 'secretSet(key: String, value: String) -> Future<Map>',
  );
  b.function(
    'secretGet',
    (pos, named, ctx) {
      final key = pos.isNotEmpty ? '${pos[0]}' : '${named['key'] ?? ''}';
      return callHost('keystore', 'secret_get', {'key': key});
    },
    signature: 'secretGet(key: String) -> Future<Map>',
  );
  b.function(
    'secretDelete',
    (pos, named, ctx) {
      final key = pos.isNotEmpty ? '${pos[0]}' : '${named['key'] ?? ''}';
      return callHost('keystore', 'secret_delete', {'key': key});
    },
    signature: 'secretDelete(key: String) -> Future<Map>',
  );
  b.function(
    'secretKeys',
    (pos, named, ctx) => callHost('keystore', 'secret_keys', const {}),
    signature: 'secretKeys() -> Future<Map>',
  );
  b.function(
    'authenticateBiometric',
    (pos, named, ctx) {
      final reason = pos.isNotEmpty
          ? '${pos[0]}'
          : '${named['reason'] ?? 'Confirm your identity'}';
      return callHost('biometrics', 'biometric_auth', {'reason': reason});
    },
    signature: 'authenticateBiometric(reason: String = "") -> Future<Map>',
  );

  // ── Docker-style Shared Volumes & User-Picked External Files ──────────────
  b.function(
    'volumeWrite',
    (pos, named, ctx) {
      final vol = pos.isNotEmpty ? '${pos[0]}' : '${named['volume'] ?? ''}';
      final path = pos.length > 1 ? '${pos[1]}' : '${named['path'] ?? ''}';
      final content =
          pos.length > 2 ? '${pos[2]}' : '${named['content'] ?? ''}';
      return callHost('volumes.shared', 'volume_write', {
        'volume': vol,
        'path': path,
        'content': content,
      });
    },
    signature:
        'volumeWrite(volume: String, path: String, content: String) -> Future<Map>',
  );
  b.function(
    'volumeRead',
    (pos, named, ctx) {
      final vol = pos.isNotEmpty ? '${pos[0]}' : '${named['volume'] ?? ''}';
      final path = pos.length > 1 ? '${pos[1]}' : '${named['path'] ?? ''}';
      return callHost('volumes.shared', 'volume_read', {
        'volume': vol,
        'path': path,
      });
    },
    signature: 'volumeRead(volume: String, path: String) -> Future<Map>',
  );
  b.function(
    'volumeList',
    (pos, named, ctx) {
      final vol = pos.isNotEmpty ? '${pos[0]}' : '${named['volume'] ?? ''}';
      return callHost('volumes.shared', 'volume_list', {'volume': vol});
    },
    signature: 'volumeList(volume: String) -> Future<Map>',
  );
  b.function(
    'volumeDelete',
    (pos, named, ctx) {
      final vol = pos.isNotEmpty ? '${pos[0]}' : '${named['volume'] ?? ''}';
      final path = pos.length > 1 ? '${pos[1]}' : '${named['path'] ?? ''}';
      return callHost('volumes.shared', 'volume_delete', {
        'volume': vol,
        'path': path,
      });
    },
    signature: 'volumeDelete(volume: String, path: String) -> Future<Map>',
  );
  b.function(
    'pickSharedFile',
    (pos, named, ctx) => callHost('fs.shared', 'pick_shared_file', const {}),
    signature: 'pickSharedFile() -> Future<Map>',
  );

  // ── External Links, Desktop Process Exec & Hardware / OS Probes ───────────
  b.function(
    'openExternalUrl',
    (pos, named, ctx) {
      final url = pos.isNotEmpty ? '${pos[0]}' : '${named['url'] ?? ''}';
      return callHost('intent.open', 'open_external_url', {'url': url});
    },
    signature: 'openExternalUrl(url: String) -> Future<Map>',
  );
  b.function(
    'execProcess',
    (pos, named, ctx) {
      final exe = pos.isNotEmpty ? '${pos[0]}' : '${named['executable'] ?? ''}';
      final rawArgs = pos.length > 1 ? pos[1] : named['args'];
      final args = <String>[
        if (rawArgs is List)
          for (final a in rawArgs) '$a',
      ];
      return callHost('process.exec', 'process_exec', {
        'executable': exe,
        'args': args,
      });
    },
    signature:
        'execProcess(executable: String, args: List = []) -> Future<Map>',
  );
  b.function(
    'checkOsPermission',
    (pos, named, ctx) {
      final cap = pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}';
      return callHost('', 'check_os_permission', {'capability': cap});
    },
    signature: 'checkOsPermission(capability: String) -> Future<Map>',
  );
  b.function(
    'hardwareStatus',
    (pos, named, ctx) {
      final cap = pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}';
      return callHost(cap, 'hardware_status', {'capability': cap});
    },
    signature: 'hardwareStatus(capability: String) -> Future<Map>',
  );
  b.function(
    'invokeCapability',
    (pos, named, ctx) {
      final cap = pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}';
      final act = pos.length > 1 ? '${pos[1]}' : '${named['action'] ?? ''}';
      final rawPayload = pos.length > 2 ? pos[2] : named['payload'];
      return callHost(cap, act, toStrMap(rawPayload));
    },
    signature:
        'invokeCapability(capability: String, action: String, payload: Map = {}) -> Future<Map>',
  );

  return b.build();
}
