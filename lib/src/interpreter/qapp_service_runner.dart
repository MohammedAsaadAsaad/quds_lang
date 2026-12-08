/// Background Service Isolate Runner, Docker-style Multi-Instance Service
/// Registry, Host Permission Request Events, and Cross-Platform OS Auto-Start
/// integration for `.qapp` packages.
///
/// Works on Dart VM & Flutter (Android, iOS, Linux, Windows, macOS).
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'host_capability_bridge.dart';
import 'platform_channel_shim.dart';
import 'policy.dart';
import 'qapp_format.dart';
import 'qapp_isolated_runner.dart';
import 'runtime_module.dart';
import 'session.dart';
import 'values.dart';
import 'workspace.dart';

/// Host-side notification emitted when an interpreted `.qapp` calls
/// `runtime.requestPermission(capability, reason)`.
///
/// The `.qapp` can NEVER grant itself permissions; only the trusted host
/// (Quds Player) presents a system permission dialog to the user and updates
/// the denied capabilities set.
class QappPermissionRequestEvent {
  const QappPermissionRequestEvent({
    required this.packageId,
    required this.instanceId,
    required this.capability,
    this.reason = '',
  });

  final String packageId;
  final String instanceId;
  final String capability;
  final String reason;
}

/// Snapshot metadata for a running background service instance.
class QappServiceInfo {
  const QappServiceInfo({
    required this.instanceId,
    required this.packageId,
    required this.instanceName,
    required this.serviceEntry,
    required this.workDirPath,
    required this.startedAt,
    required this.tickCount,
    required this.restartCount,
    required this.isRunning,
    this.lastError,
    this.env = const {},
  });

  final String instanceId;
  final String packageId;
  final String instanceName;
  final String serviceEntry;
  final String workDirPath;
  final DateTime startedAt;
  final int tickCount;
  final int restartCount;
  final bool isRunning;
  final String? lastError;
  final Map<String, String> env;
}

/// Global registry of active `.qapp` background service isolates indexed by
/// unique `instanceId` (Docker-style: multiple instances of the same image
/// run side by side with isolated `workDir`, `storage.json`, and `env`).
class QappServiceRegistry {
  QappServiceRegistry._();

  static final Map<String, QappServiceRunner> _services = {};
  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  static Stream<void> get onChanged => _changes.stream;

  static void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  static bool isRunning(String instanceId) {
    final s = _services[instanceId];
    return s != null && s.isAlive;
  }

  static QappServiceRunner? get(String instanceId) => _services[instanceId];

  static int activeCount() => _services.values.where((s) => s.isAlive).length;

  static List<QappServiceInfo> activeServices() {
    final out = <QappServiceInfo>[];
    for (final s in _services.values) {
      out.add(s.info());
    }
    out.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return out;
  }

  static List<QappServiceInfo> servicesForPackage(String packageId) =>
      activeServices().where((s) => s.packageId == packageId).toList();

  static void _register(QappServiceRunner runner) {
    _services[runner.instanceId] = runner;
    _notify();
  }

  static void _unregister(QappServiceRunner runner) {
    if (_services[runner.instanceId] == runner) {
      _services.remove(runner.instanceId);
      _notify();
    }
  }

  /// Dispatches an IPC command to a running service instance (invoking its
  /// `onServiceCommand(cmd, payload, ctx)` function).
  static Future<Map<String, Object?>> callService(
    String instanceId,
    String command,
    Map<String, Object?> payload,
  ) async {
    final svc = _services[instanceId];
    if (svc == null || !svc.isAlive) {
      return <String, Object?>{
        'ok': false,
        'error': 'Background service "$instanceId" is not running.',
      };
    }
    return svc.sendCommand(command, payload);
  }

  static Future<void> stopService(String instanceId) async {
    final svc = _services[instanceId];
    if (svc != null) {
      await svc.stop();
    }
  }

  static Future<void> stopPackageServices(String packageId) async {
    final matches =
        _services.values.where((s) => s.packageId == packageId).toList();
    for (final svc in matches) {
      await svc.stop();
    }
  }

  static Future<void> stopAll() async {
    final all = _services.values.toList();
    for (final svc in all) {
      await svc.stop();
    }
  }
}

/// Dedicated background service Isolate runner for `.qapp` images with
/// `mode: service` or `mode: hybrid`.
///
/// Lifecycle hooks supported in `serviceEntry` (e.g. `service.quds`):
/// - `onServiceStart(ctx)` — invoked once on startup
/// - `onServiceTick(ctx)` — invoked periodically every [tickInterval]
/// - `onServiceCommand(cmd, payload, ctx)` — handles IPC commands from UI or host
/// - `onServiceStop(ctx)` — invoked on graceful shutdown
class QappServiceRunner {
  QappServiceRunner._({
    required this.packageId,
    required this.instanceId,
    required this.instanceName,
    required this.serviceEntry,
    required this.workDirPath,
    required this.env,
    required this.restartPolicy,
    required this.tickInterval,
    required this.workspace,
    required this.deniedCapabilities,
    this.onPermissionRequested,
  }) : startedAt = DateTime.now();

  final String packageId;
  final String instanceId;
  final String instanceName;
  final String serviceEntry;
  final String workDirPath;
  final Map<String, String> env;
  final QudsRestartPolicy restartPolicy;
  final Duration tickInterval;
  final QudsWorkspace workspace;
  Set<String> deniedCapabilities;
  final void Function(QappPermissionRequestEvent event)? onPermissionRequested;

  final DateTime startedAt;
  Isolate? _isolate;
  SendPort? _workerPort;
  ReceivePort? _responsePort;
  ReceivePort? _errorPort;
  ReceivePort? _exitPort;
  StreamSubscription<dynamic>? _responseSub;
  StreamSubscription<dynamic>? _errorSub;
  StreamSubscription<dynamic>? _exitSub;
  Timer? _tickTimer;

  final Map<int, Completer<Map<String, Object?>>> _pending = {};
  int _nextId = 1;
  int _tickCount = 0;
  int _restartCount = 0;
  bool _alive = false;
  bool _stopping = false;
  bool _tickInFlight = false;
  String? _lastError;

  bool get isAlive => _alive && !_stopping;
  int get tickCount => _tickCount;
  int get restartCount => _restartCount;
  String? get lastError => _lastError;

  QappServiceInfo info() => QappServiceInfo(
        instanceId: instanceId,
        packageId: packageId,
        instanceName: instanceName,
        serviceEntry: serviceEntry,
        workDirPath: workDirPath,
        startedAt: startedAt,
        tickCount: _tickCount,
        restartCount: _restartCount,
        isRunning: isAlive,
        lastError: _lastError,
        env: env,
      );

  /// Spawns and starts a background service isolate for [instanceId].
  static Future<QappServiceRunner> start({
    required QudsWorkspace workspace,
    required String packageId,
    required String instanceId,
    required String serviceEntry,
    required String workDirPath,
    String instanceName = '',
    Map<String, String> env = const {},
    Set<String> deniedCapabilities = const {},
    QudsRestartPolicy restartPolicy = QudsRestartPolicy.onFailure,
    Duration? tickInterval,
    void Function(QappPermissionRequestEvent event)? onPermissionRequested,
  }) async {
    // Stop existing service for the same instanceId if already running
    if (QappServiceRegistry.isRunning(instanceId)) {
      await QappServiceRegistry.stopService(instanceId);
    }
    final envIntervalSec = double.tryParse(env['INTERVAL_SEC'] ?? '');
    final resolvedTick = tickInterval ??
        (envIntervalSec != null && envIntervalSec >= 0.5
            ? Duration(milliseconds: (envIntervalSec * 1000).round())
            : const Duration(seconds: 2));

    final runner = QappServiceRunner._(
      packageId: packageId,
      instanceId: instanceId,
      instanceName: instanceName.isNotEmpty ? instanceName : instanceId,
      serviceEntry: serviceEntry,
      workDirPath: workDirPath,
      env: Map<String, String>.unmodifiable(env),
      restartPolicy: restartPolicy,
      tickInterval: resolvedTick,
      workspace: workspace,
      deniedCapabilities: Set<String>.from(deniedCapabilities),
      onPermissionRequested: onPermissionRequested,
    );
    await runner._bootIsolate();
    QappServiceRegistry._register(runner);
    return runner;
  }

  Future<void> _bootIsolate() async {
    final handshake = ReceivePort();
    final responsePort = ReceivePort();
    final errorPort = ReceivePort();
    final exitPort = ReceivePort();

    final bootCompleter = Completer<Map<Object?, Object?>>();
    late final StreamSubscription<dynamic> sub;
    sub = handshake.listen((dynamic msg) {
      if (!bootCompleter.isCompleted && msg is Map<Object?, Object?>) {
        bootCompleter.complete(msg);
      }
    });

    final isolate = await Isolate.spawn<Map<String, Object?>>(
      _serviceWorkerEntry,
      {
        'handshake': handshake.sendPort,
        'replyTo': responsePort.sendPort,
        'workspaceJson': workspace.toJson(),
        'serviceEntry': serviceEntry,
        'workDir': workDirPath,
        'packageId': packageId,
        'instanceId': instanceId,
        'instanceName': instanceName,
        'env': env,
        'deniedCapabilities': deniedCapabilities.toList(),
      },
      paused: false,
      errorsAreFatal: false,
      onError: errorPort.sendPort,
      onExit: exitPort.sendPort,
    );

    Map<Object?, Object?> bootMsg;
    final bootTimer = Zone.root.createTimer(const Duration(seconds: 12), () {
      if (!bootCompleter.isCompleted) {
        bootCompleter
            .complete({'ok': false, 'error': 'Service boot timed out.'});
      }
    });
    try {
      bootMsg = await bootCompleter.future;
    } finally {
      bootTimer.cancel();
      await sub.cancel();
      handshake.close();
    }

    if (bootMsg['ok'] != true) {
      isolate.kill(priority: Isolate.immediate);
      responsePort.close();
      errorPort.close();
      exitPort.close();
      _lastError = '${bootMsg['error'] ?? 'Service boot failed'}';
      QappRuntimeLogStore.record(
        instanceId,
        level: 'error',
        message: 'Service boot failed: $_lastError',
        workDirPath: workDirPath,
      );
      throw StateError(_lastError!);
    }

    _isolate = isolate;
    _workerPort = bootMsg['port'] as SendPort;
    _responsePort = responsePort;
    _errorPort = errorPort;
    _exitPort = exitPort;
    _alive = true;
    _lastError = null;

    _responseSub = responsePort.listen(_onMessage);
    _errorSub = errorPort.listen((dynamic err) {
      _handleCrash('Service crashed: $err');
    });
    _exitSub = exitPort.listen((_) {
      if (!_stopping && _alive) {
        _handleCrash('Service isolate exited unexpectedly.');
      }
    });

    QappRuntimeLogStore.record(
      instanceId,
      level: 'lifecycle',
      message: 'service started ($serviceEntry)',
      workDirPath: workDirPath,
    );

    // Invoke optional onServiceStart(ctx)
    await _send({'cmd': 'start'});

    // Start periodic tick timer (uses Zone.root to stay clean in test zones)
    _tickTimer?.cancel();
    _tickTimer = Zone.root.createPeriodicTimer(tickInterval, (_) async {
      if (!_alive || _stopping || _tickInFlight) return;
      _tickInFlight = true;
      try {
        final res = await _send({'cmd': 'tick'});
        if (res['ok'] == true) {
          _tickCount++;
          QappServiceRegistry._notify();
        }
      } finally {
        _tickInFlight = false;
      }
    });
  }

  void updateDeniedCapabilities(Set<String> denied) {
    deniedCapabilities = Set<String>.from(denied);
    if (isAlive) {
      _workerPort?.send({
        'cmd': 'update_permissions',
        'deniedCapabilities': deniedCapabilities.toList(),
      });
    }
  }

  /// Sends an IPC command (`onServiceCommand(cmd, payload, ctx)`) to this
  /// background service isolate and awaits its response map.
  Future<Map<String, Object?>> sendCommand(
    String command, [
    Map<String, Object?> payload = const {},
  ]) {
    if (!isAlive) {
      return Future.value({
        'ok': false,
        'error': 'Background service "$instanceId" is stopped.',
      });
    }
    return _send({
      'cmd': 'command',
      'command': command,
      'payload': payload,
    });
  }

  Future<Map<String, Object?>> _send(Map<String, Object?> req) async {
    if (!_alive || _workerPort == null) {
      return {'ok': false, 'error': 'Service is not alive.'};
    }
    final id = _nextId++;
    final completer = Completer<Map<String, Object?>>();
    _pending[id] = completer;
    final t = Zone.root.createTimer(const Duration(seconds: 8), () {
      _pending.remove(id);
      if (!completer.isCompleted) {
        completer.complete({'ok': false, 'error': 'Service IPC timed out.'});
      }
    });
    _workerPort!.send({...req, 'id': id});
    try {
      return await completer.future;
    } finally {
      t.cancel();
      _pending.remove(id);
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! Map<Object?, Object?>) return;
    if (raw['hostEvent'] == 'permission_request') {
      final ev = QappPermissionRequestEvent(
        packageId: packageId,
        instanceId: instanceId,
        capability: '${raw['capability'] ?? ''}',
        reason: '${raw['reason'] ?? ''}',
      );
      onPermissionRequested?.call(ev);
      return;
    }
    if (raw['hostEvent'] == 'capability_call') {
      final replyPort = raw['replyPort'];
      final cap = '${raw['capability'] ?? ''}';
      final act = '${raw['action'] ?? ''}';
      final rawPayload = raw['payload'];
      final payload = <String, Object?>{
        if (rawPayload is Map)
          for (final e in rawPayload.entries) '${e.key}': e.value,
      };
      if (replyPort is SendPort) {
        QappHostCapabilityBridge.invoke(
          packageId: packageId,
          instanceId: instanceId,
          workDirPath: workDirPath,
          deniedCapabilities: deniedCapabilities,
          capability: cap,
          action: act,
          payload: payload,
        ).then((res) {
          replyPort.send(res);
        }).catchError((Object e) {
          replyPort.send({'ok': false, 'error': '$e'});
        });
      }
      return;
    }
    final id = raw['id'];
    if (id is! int) return;
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;
    final out = <String, Object?>{};
    for (final e in raw.entries) {
      out['${e.key}'] = e.value;
    }
    completer.complete(out);
  }

  void _handleCrash(String reason) {
    if (_stopping) return;
    _alive = false;
    _lastError = reason;
    _tickTimer?.cancel();
    _tickTimer = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete({'ok': false, 'error': reason});
    }
    _pending.clear();
    QappRuntimeLogStore.record(
      instanceId,
      level: 'error',
      message: reason,
      workDirPath: workDirPath,
    );
    QappServiceRegistry._notify();

    final shouldRestart = (restartPolicy == QudsRestartPolicy.always ||
            restartPolicy == QudsRestartPolicy.onFailure) &&
        _restartCount < 5;
    if (shouldRestart) {
      _restartCount++;
      final backoff = Duration(seconds: _restartCount * 2);
      Zone.root.createTimer(backoff, () async {
        if (_stopping) return;
        try {
          await _cleanupIsolate();
          await _bootIsolate();
          QappServiceRegistry._notify();
        } catch (_) {}
      });
    }
  }

  Future<void> _cleanupIsolate() async {
    await _responseSub?.cancel();
    await _errorSub?.cancel();
    await _exitSub?.cancel();
    _responsePort?.close();
    _errorPort?.close();
    _exitPort?.close();
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _workerPort = null;
  }

  /// Gracefully stops the background service (`onServiceStop(ctx)`) and kills its isolate.
  Future<void> stop() async {
    if (_stopping) return;
    _stopping = true;
    _tickTimer?.cancel();
    _tickTimer = null;
    if (_alive && _workerPort != null) {
      try {
        await _send({'cmd': 'stop'});
        _workerPort!.send({'cmd': 'dispose'});
      } catch (_) {}
    }
    _alive = false;
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.complete({'ok': false, 'error': 'Service stopped.'});
      }
    }
    _pending.clear();
    await _cleanupIsolate();
    await QappHostCapabilityBridge.releaseInstanceResources(instanceId);
    QappRuntimeLogStore.record(
      instanceId,
      level: 'lifecycle',
      message: 'service stopped cleanly',
      workDirPath: workDirPath,
    );
    QappServiceRegistry._unregister(this);
  }
}

Future<void> _serviceWorkerEntry(Map<String, Object?> init) async {
  final handshake = init['handshake'] as SendPort;
  final replyTo = init['replyTo'] as SendPort;
  final wsJson = Map<String, Object?>.from(init['workspaceJson'] as Map);
  final serviceEntry = '${init['serviceEntry'] ?? 'service.quds'}';
  final workDir = '${init['workDir'] ?? ''}';
  final packageId = '${init['packageId'] ?? 'quds_service'}';
  final instanceId = '${init['instanceId'] ?? packageId}';
  final instanceName = '${init['instanceName'] ?? instanceId}';
  final env = <String, String>{
    if (init['env'] is Map)
      for (final e in (init['env'] as Map).entries)
        '${e.key}': '${e.value ?? ''}',
  };
  final deniedCaps = <String>{
    if (init['deniedCapabilities'] is List)
      for (final c in (init['deniedCapabilities'] as List)) '$c',
  };

  final inbox = ReceivePort();
  QudsSession? session;
  final serviceState = <String, Object?>{
    '_workDir': workDir,
    '_packageId': packageId,
    '_instanceId': instanceId,
    '_instanceName': instanceName,
    '_env': Map<String, Object?>.from(env),
    '_tick': 0,
  };

  try {
    final ws = QudsWorkspace.fromJson(wsJson);
    session = QudsSession(
      policy: QudsExecutionPolicy.standard(
        maxSteps: 4000000,
        maxCallDepth: 128,
        timeout: const Duration(seconds: 10),
      ),
    );
    session.attachWorkspace(ws);
    attachPerAppWorkDirModules(
      session,
      workDir,
      deniedCapabilities: deniedCaps,
    );
    Future<Map<String, Object?>> invokeHostCap(
      String capability,
      String action,
      Map<String, Object?> payload,
    ) async {
      final rp = ReceivePort();
      replyTo.send({
        'hostEvent': 'capability_call',
        'replyPort': rp.sendPort,
        'capability': capability,
        'action': action,
        'payload': _cleanSvcMap(payload),
      });
      try {
        final ans = await rp.first.timeout(
          const Duration(seconds: 12),
          onTimeout: () => <String, Object?>{
            'ok': false,
            'capability': capability,
            'error': 'Host capability call timed out.',
          },
        );
        if (ans is Map) {
          return {for (final e in ans.entries) '${e.key}': e.value};
        }
        return {'ok': true, 'value': ans};
      } finally {
        rp.close();
      }
    }

    void requestHostPerm(String cap, String reason) {
      replyTo.send({
        'hostEvent': 'permission_request',
        'capability': cap,
        'reason': reason,
      });
    }

    session.registerHostModule(
      buildQudsRuntimeModule(
        packageId: packageId,
        instanceId: instanceId,
        instanceName: instanceName,
        platform: Platform.operatingSystem,
        env: env,
        getDeniedCapabilities: () => deniedCaps,
        isServiceRunning: () => true,
        onRequestPermission: requestHostPerm,
        onCapabilityInvoke: invokeHostCap,
      ),
    );
    session.registerHostModule(
      buildQudsChannelsModule(
        packageId: packageId,
        instanceId: instanceId,
        platform: Platform.operatingSystem,
        workDirPath: workDir,
        getDeniedCapabilities: () => deniedCaps,
        onCapabilityInvoke: invokeHostCap,
        onRequestPermission: requestHostPerm,
        onStorageOp: makeFileSharedPrefsHandler(workDir),
      ),
    );
    final src = ws.readFile(serviceEntry) ?? '';
    final bootRes = await session.run(src, file: serviceEntry);
    if (!bootRes.succeeded) {
      await session.dispose();
      inbox.close();
      handshake.send({'ok': false, 'error': '${bootRes.error}'});
      return;
    }
    handshake.send({'ok': true, 'port': inbox.sendPort});
  } catch (e) {
    await session?.dispose();
    inbox.close();
    handshake.send({'ok': false, 'error': '$e'});
    return;
  }

  final active = session;
  await for (final dynamic raw in inbox) {
    if (raw is! Map<Object?, Object?>) continue;
    final cmd = raw['cmd'];
    if (cmd == 'dispose') {
      await active.dispose();
      inbox.close();
      return;
    }
    if (cmd == 'update_permissions') {
      deniedCaps
        ..clear()
        ..addAll([
          if (raw['deniedCapabilities'] is List)
            for (final c in (raw['deniedCapabilities'] as List)) '$c',
        ]);
      attachPerAppWorkDirModules(
        active,
        workDir,
        deniedCapabilities: deniedCaps,
      );
      continue;
    }

    final id = raw['id'] as int? ?? 0;
    try {
      if (cmd == 'start') {
        if (active.getVariable('onServiceStart') != null) {
          active.setVariable('__qs_ctx', serviceState);
          final r = await active.run(
            'onServiceStart(__qs_ctx)',
            file: '__qapp_service__#start',
          );
          if (!r.succeeded) {
            replyTo.send({'id': id, 'ok': false, 'error': '${r.error}'});
            continue;
          }
          final val = await _unwrapServiceAsync(r.value);
          if (val is Map) {
            serviceState.addAll(_cleanSvcMap(val));
          }
        }
        replyTo.send({'id': id, 'ok': true});
      } else if (cmd == 'tick') {
        serviceState['_tick'] = ((serviceState['_tick'] as int?) ?? 0) + 1;
        if (active.getVariable('onServiceTick') != null) {
          active.setVariable('__qs_ctx', serviceState);
          final r = await active.run(
            'onServiceTick(__qs_ctx)',
            file: '__qapp_service__#tick',
          );
          if (!r.succeeded) {
            replyTo.send({'id': id, 'ok': false, 'error': '${r.error}'});
            continue;
          }
          final val = await _unwrapServiceAsync(r.value);
          if (val is Map) {
            serviceState.addAll(_cleanSvcMap(val));
          }
        }
        replyTo.send({'id': id, 'ok': true, 'tick': serviceState['_tick']});
      } else if (cmd == 'command') {
        final command = '${raw['command'] ?? ''}';
        final payload = raw['payload'] is Map
            ? _cleanSvcMap(raw['payload'] as Map)
            : <String, Object?>{};
        if (active.getVariable('onServiceCommand') == null) {
          replyTo.send({
            'id': id,
            'ok': false,
            'error':
                'Service does not define onServiceCommand(cmd, payload, ctx).',
          });
          continue;
        }
        active.setVariable('__qs_cmd', command);
        active.setVariable('__qs_payload', payload);
        active.setVariable('__qs_ctx', serviceState);
        final r = await active.run(
          'onServiceCommand(__qs_cmd, __qs_payload, __qs_ctx)',
          file: '__qapp_service__#command',
        );
        if (!r.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${r.error}'});
          continue;
        }
        final val = await _unwrapServiceAsync(r.value);
        final data = val is Map
            ? _cleanSvcMap(val)
            : <String, Object?>{'value': _cleanSvcVal(val)};
        replyTo.send({'id': id, 'ok': true, 'data': data});
      } else if (cmd == 'stop') {
        if (active.getVariable('onServiceStop') != null) {
          active.setVariable('__qs_ctx', serviceState);
          final r = await active.run(
            'onServiceStop(__qs_ctx)',
            file: '__qapp_service__#stop',
          );
          await _unwrapServiceAsync(r.value);
        }
        replyTo.send({'id': id, 'ok': true});
      }
    } catch (e) {
      replyTo.send({'id': id, 'ok': false, 'error': '$e'});
    }
  }
}

Future<Object?> _unwrapServiceAsync(Object? value) async {
  var current = value;
  while (current is QudsFuture || current is Future) {
    if (current is QudsFuture) {
      current = await current.future;
    } else if (current is Future) {
      current = await current;
    }
  }
  return current;
}

Map<String, Object?> _cleanSvcMap(Map<Object?, Object?> src) => {
      for (final e in src.entries) '${e.key}': _cleanSvcVal(e.value),
    };

Object? _cleanSvcVal(Object? v) {
  if (v == null || v is num || v is bool || v is String) return v;
  if (v is List) return [for (final item in v) _cleanSvcVal(item)];
  if (v is Map) return _cleanSvcMap(v);
  return '$v';
}

/// Cross-platform OS Boot Auto-Start helper for Quds Player on Desktop
/// (Linux XDG autostart, macOS LaunchAgent, Windows HKCU Run).
/// On Android, Quds Player pairs this with `QudsBootReceiver` +
/// `QudsPlayerForegroundService` via `MethodChannel`.
class QudsOsAutostartHelper {
  QudsOsAutostartHelper._();

  static Future<String> configureDesktopAutoStart({
    required bool enabled,
    String appName = 'Quds Player',
    List<String> args = const ['--autostart-services'],
  }) async {
    final exe = Platform.resolvedExecutable;
    final argLine = args.join(' ');
    try {
      if (Platform.isLinux) {
        final home = Platform.environment['HOME'] ?? '';
        if (home.isEmpty) return 'HOME not set';
        final dir = Directory('$home/.config/autostart');
        final desktopFile = File('${dir.path}/quds_player.desktop');
        if (!enabled) {
          if (await desktopFile.exists()) await desktopFile.delete();
          return 'Disabled Linux OS auto-start';
        }
        await dir.create(recursive: true);
        await desktopFile.writeAsString(
          '[Desktop Entry]\n'
          'Type=Application\n'
          'Name=$appName\n'
          'Comment=Quds Player Background Services Host\n'
          'Exec="$exe" $argLine\n'
          'X-GNOME-Autostart-enabled=true\n',
        );
        return 'Enabled Linux OS auto-start (${desktopFile.path})';
      }
      if (Platform.isMacOS) {
        final home = Platform.environment['HOME'] ?? '';
        if (home.isEmpty) return 'HOME not set';
        final dir = Directory('$home/Library/LaunchAgents');
        final plist = File('${dir.path}/com.quds.player.plist');
        if (!enabled) {
          if (await plist.exists()) await plist.delete();
          return 'Disabled macOS LaunchAgent';
        }
        await dir.create(recursive: true);
        final argXml = args.map((a) => '    <string>$a</string>').join('\n');
        await plist.writeAsString(
          '<?xml version="1.0" encoding="UTF-8"?>\n'
          '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
          '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
          '<plist version="1.0"><dict>\n'
          '  <key>Label</key><string>com.quds.player</string>\n'
          '  <key>ProgramArguments</key><array>\n'
          '    <string>$exe</string>\n'
          '$argXml\n'
          '  </array>\n'
          '  <key>RunAtLoad</key><true/>\n'
          '</dict></plist>\n',
        );
        return 'Enabled macOS LaunchAgent (${plist.path})';
      }
      if (Platform.isWindows) {
        if (!enabled) {
          await Process.run('reg', [
            'delete',
            r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
            '/v',
            'QudsPlayer',
            '/f',
          ]);
          return 'Disabled Windows OS auto-start';
        }
        await Process.run('reg', [
          'add',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
          '/v',
          'QudsPlayer',
          '/t',
          'REG_SZ',
          '/d',
          '"$exe" $argLine',
          '/f',
        ]);
        return 'Enabled Windows OS auto-start';
      }
    } catch (e) {
      return 'OS auto-start error: $e';
    }
    return 'Managed by platform host';
  }
}
