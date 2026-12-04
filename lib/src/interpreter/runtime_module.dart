/// General-purpose `quds:runtime` host module for `.qapp` instances and
/// background services (pure Dart, zero `dart:io` / Flutter dependencies).
///
/// Allows an interpreted `.qapp` (both foreground UI and background service
/// isolates) to:
/// - Inspect its own isolated container identity (`instanceId`, `instanceName`,
///   `packageId`) and per-instance `env` configuration (Docker-style).
/// - Query its live host-enforced permissions (`hasPermission`, `permissions`).
/// - Ask the trusted Host (Quds Player) to display an OS/Host-level permission
///   prompt (`requestPermission(cap, reason: "...")`) — **never** self-granting!
/// - Query & communicate with its paired background service isolate via clean
///   IPC (`serviceRunning()`, `serviceCall(cmd, payload)`).
library;

import 'dart:async';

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

/// Builds the general-purpose `quds:runtime` [QudsHostModule].
QudsHostModule buildQudsRuntimeModule({
  required String packageId,
  required String instanceId,
  String instanceName = '',
  Map<String, String> env = const {},
  required Set<String> Function() getDeniedCapabilities,
  QudsPermissionPromptCallback? onRequestPermission,
  bool Function()? isServiceRunning,
  QudsServiceIpcCallback? onServiceCall,
}) {
  const knownCaps = ['storage', 'workdir', 'network', 'background', 'autostart'];

  bool checkAllowed(String rawCap) {
    final cap = rawCap.trim().toLowerCase();
    if (cap.isEmpty) return false;
    final denied = getDeniedCapabilities();
    return !denied.contains(cap);
  }

  final envCopy = Map<String, String>.unmodifiable(env);
  final b = QudsHostModule.builder(
    'quds:runtime',
    description:
        'Container instance identity, per-instance env config, host-enforced permission queries/requests, and background service IPC.',
  );

  b.function(
    'packageId',
    (pos, named, ctx) => packageId,
    signature: 'packageId() -> String',
    documentation: 'Returns the image/package identifier of this .qapp.',
  );

  b.function(
    'instanceId',
    (pos, named, ctx) => instanceId,
    signature: 'instanceId() -> String',
    documentation:
        'Returns the unique container/instance identifier for this running copy.',
  );

  b.function(
    'instanceName',
    (pos, named, ctx) => instanceName.isNotEmpty ? instanceName : instanceId,
    signature: 'instanceName() -> String',
    documentation: 'Returns the user-visible display name of this instance.',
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
    documentation:
        'Reads a per-instance environment variable (like Docker ENV).',
  );

  b.function(
    'envAll',
    (pos, named, ctx) => Map<String, Object?>.from(envCopy),
    signature: 'envAll() -> Map<String, String>',
    documentation: 'Returns all environment variables configured on this instance.',
  );

  b.function(
    'hasPermission',
    (pos, named, ctx) {
      final cap = pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}';
      return checkAllowed(cap);
    },
    signature: 'hasPermission(capability: String) -> bool',
    documentation:
        'Checks whether a host capability ("storage", "workdir", "network", "background", "autostart") is currently granted by the user.',
  );

  b.function(
    'permissions',
    (pos, named, ctx) => <String, Object?>{
      for (final cap in knownCaps) cap: checkAllowed(cap),
    },
    signature: 'permissions() -> Map<String, bool>',
    documentation:
        'Returns a live map of all host permissions and whether each is granted.',
  );

  b.function(
    'requestPermission',
    (pos, named, ctx) {
      final cap = (pos.isNotEmpty ? '${pos[0]}' : '${named['capability'] ?? ''}')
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
    signature: 'requestPermission(capability: String, reason: String = "") -> bool',
    documentation:
        'Asks the trusted host (Quds Player) to show its own system permission prompt to the user. Returns true immediately if already granted, or false while awaiting host approval.',
  );

  b.function(
    'serviceRunning',
    (pos, named, ctx) => isServiceRunning?.call() ?? false,
    signature: 'serviceRunning() -> bool',
    documentation:
        'Returns true if the background service isolate for this instance is currently active.',
  );

  b.function(
    'serviceCall',
    (pos, named, ctx) async {
      final cmd = pos.isNotEmpty ? '${pos[0]}' : '${named['command'] ?? ''}';
      final rawPayload = pos.length > 1 ? pos[1] : named['payload'];
      final payload = <String, Object?>{};
      if (rawPayload is Map) {
        for (final e in rawPayload.entries) {
          payload['${e.key}'] = e.value;
        }
      }
      if (onServiceCall == null) {
        return <String, Object?>{
          'ok': false,
          'error': 'No background service attached to this instance.',
        };
      }
      return await onServiceCall(cmd, payload);
    },
    signature: 'serviceCall(command: String, payload: Map = {}) -> Map',
    documentation:
        'Sends an IPC command to the paired background service isolate (onServiceCommand) and awaits its structured response.',
  );

  return b.build();
}
