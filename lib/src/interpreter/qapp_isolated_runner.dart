/// Isolated worker sandbox (`dart:isolate`) for `.qapp` execution.
///
/// Runs each `.qapp` package inside its own dedicated `Isolate` with:
/// - Separate memory heap & event loop (a crash, unhandled exception, or
///   infinite loop in one `.qapp` NEVER crashes or freezes the host Quds Player
///   or any other running `.qapp`).
/// - Dedicated per-app working directory (`workDirPath`) injected as
///   `__quds_work_dir` and `__quds_app_id`.
/// - Hard per-request watchdog timeout that forcefully terminates a runaway
///   `.qapp` isolate (`Isolate.immediate`) and surfaces a clean recovery state.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'policy.dart';
import 'session.dart';
import 'storage_module.dart';
import 'workspace.dart';

/// Opens the native Desktop OS file browser dialog (Linux zenity/kdialog,
/// macOS Finder via osascript, Windows OpenFileDialog via PowerShell) filtered
/// to `.qapp` packages, returning the selected file path or `null` if cancelled.
Future<String?> pickQappFileDesktop() async {
  try {
    if (Platform.isLinux) {
      final res = await Process.run('zenity', [
        '--file-selection',
        '--title=Select Quds .qapp Package',
        '--file-filter=Quds App (*.qapp) | *.qapp',
      ]);
      if (res.exitCode == 0) {
        final out = '${res.stdout}'.trim();
        if (out.isNotEmpty) return out;
      }
      return null;
    }
    if (Platform.isMacOS) {
      final res = await Process.run('osascript', [
        '-e',
        'POSIX path of (choose file with prompt "Select Quds .qapp package")',
      ]);
      if (res.exitCode == 0) {
        final out = '${res.stdout}'.trim();
        if (out.isNotEmpty) return out;
      }
      return null;
    }
    if (Platform.isWindows) {
      const ps =
          r"Add-Type -AssemblyName System.Windows.Forms; $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Filter = 'Quds App (*.qapp)|*.qapp|All files (*.*)|*.*'; if ($d.ShowDialog() -eq 'OK') { Write-Output $d.FileName }";
      final res =
          await Process.run('powershell', ['-NoProfile', '-Command', ps]);
      if (res.exitCode == 0) {
        final out = '${res.stdout}'.trim();
        if (out.isNotEmpty) return out;
      }
      return null;
    }
  } catch (_) {}
  return null;
}

/// Spawns a separate Desktop OS process & independent window for [qappPath]
/// by invoking the current Quds Player executable with `--launch <qappPath>`.
///
/// Returns `true` when a detached window process was launched on Linux,
/// Windows, or macOS, and `false` on mobile platforms or inside `flutter_test`
/// (where callers gracefully fall back to in-app navigation).
Future<bool> launchQappInSeparateDesktopWindow(String qappPath) async {
  if (!(Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
    return false;
  }
  final exe = Platform.resolvedExecutable;
  if (exe.isEmpty) return false;
  final lowerExe = exe.toLowerCase();
  if (lowerExe.contains('flutter_tester') ||
      lowerExe.endsWith('/dart') ||
      lowerExe.endsWith('\\dart.exe') ||
      Platform.environment.containsKey('FLUTTER_TEST')) {
    return false;
  }
  try {
    await Process.start(
      exe,
      ['--launch', qappPath],
      mode: ProcessStartMode.detached,
    );
    return true;
  } catch (_) {
    return false;
  }
}

/// Structured response returned from an isolated `.qapp` operation.
class QappIsolatedResponse {
  const QappIsolatedResponse({
    required this.ok,
    this.crashed = false,
    this.timedOut = false,
    this.error,
    this.uiTree,
    this.state,
    this.printedLines = const [],
  });

  final bool ok;
  final bool crashed;
  final bool timedOut;
  final String? error;
  final Map<Object?, Object?>? uiTree;
  final Map<String, Object?>? state;
  final List<String> printedLines;
}

/// Manages a dedicated `Isolate` process sandbox for a single running `.qapp`.
class QappIsolatedRunner {
  QappIsolatedRunner._({
    required this.appId,
    required this.workDirPath,
    required this.actionTimeout,
    required Isolate isolate,
    required SendPort workerPort,
    required ReceivePort responsePort,
    required ReceivePort errorPort,
    required ReceivePort exitPort,
    required this.bootPrintedLines,
  })  : _isolate = isolate,
        _workerPort = workerPort,
        _responsePort = responsePort,
        _errorPort = errorPort,
        _exitPort = exitPort {
    _responseSub = _responsePort.listen(_onWorkerMessage);
    _errorSub = _errorPort.listen((dynamic err) {
      _markCrashed('Isolated app crashed: $err');
    });
    _exitSub = _exitPort.listen((_) {
      if (!_disposed && !_crashed) {
        _markCrashed('Isolated app process terminated unexpectedly.');
      }
    });
  }

  final String appId;
  final String workDirPath;
  final Duration actionTimeout;
  final List<String> bootPrintedLines;

  final Isolate _isolate;
  final SendPort _workerPort;
  final ReceivePort _responsePort;
  final ReceivePort _errorPort;
  final ReceivePort _exitPort;

  late final StreamSubscription<dynamic> _responseSub;
  late final StreamSubscription<dynamic> _errorSub;
  late final StreamSubscription<dynamic> _exitSub;

  final Map<int, Completer<QappIsolatedResponse>> _pending = {};
  int _nextId = 1;
  bool _crashed = false;
  bool _disposed = false;
  String? _crashReason;

  bool get isAlive => !_disposed && !_crashed;
  bool get hasCrashed => _crashed;
  String? get crashReason => _crashReason;

  /// Spawns a brand-new isolated worker for [workspace] with its own
  /// persistent [workDirPath].
  static Future<QappIsolatedRunner> spawn({
    required QudsWorkspace workspace,
    required String workDirPath,
    Duration actionTimeout = const Duration(seconds: 4),
    int maxSteps = 600000,
    int maxCallDepth = 128,
    int maxCollectionLength = 50000,
  }) async {
    final handshakePort = ReceivePort();
    final responsePort = ReceivePort();
    final errorPort = ReceivePort();
    final exitPort = ReceivePort();

    final bootCompleter = Completer<Map<Object?, Object?>>();
    late final StreamSubscription<dynamic> sub;
    sub = handshakePort.listen((dynamic msg) {
      if (!bootCompleter.isCompleted && msg is Map<Object?, Object?>) {
        bootCompleter.complete(msg);
      }
    });

    final isolate = await Isolate.spawn<Map<String, Object?>>(
      _qappWorkerEntry,
      {
        'handshake': handshakePort.sendPort,
        'replyTo': responsePort.sendPort,
        'workspaceJson': workspace.toJson(),
        'workDir': workDirPath,
        'appId': workspace.name,
        'maxSteps': maxSteps,
        'maxCallDepth': maxCallDepth,
        'maxCollectionLength': maxCollectionLength,
      },
      paused: false,
      errorsAreFatal: false,
      onError: errorPort.sendPort,
      onExit: exitPort.sendPort,
      debugName: 'quds_qapp_${workspace.name}',
    );

    Map<Object?, Object?> bootMsg;
    try {
      bootMsg = await bootCompleter.future.timeout(actionTimeout);
    } on TimeoutException {
      isolate.kill(priority: Isolate.immediate);
      await sub.cancel();
      handshakePort.close();
      responsePort.close();
      errorPort.close();
      exitPort.close();
      throw StateError(
        'Isolated .qapp boot timed out after ${actionTimeout.inMilliseconds}ms.',
      );
    } finally {
      await sub.cancel();
      handshakePort.close();
    }

    if (bootMsg['ok'] != true || bootMsg['port'] is! SendPort) {
      isolate.kill(priority: Isolate.immediate);
      responsePort.close();
      errorPort.close();
      exitPort.close();
      throw StateError('${bootMsg['error'] ?? 'Failed to boot .qapp isolate'}');
    }

    final rawPrinted = bootMsg['printed'];
    final printed = rawPrinted is List
        ? [for (final line in rawPrinted) '$line']
        : const <String>[];

    return QappIsolatedRunner._(
      appId: workspace.name,
      workDirPath: workDirPath,
      actionTimeout: actionTimeout,
      isolate: isolate,
      workerPort: bootMsg['port'] as SendPort,
      responsePort: responsePort,
      errorPort: errorPort,
      exitPort: exitPort,
      bootPrintedLines: printed,
    );
  }

  /// Renders the `quds:ui` tree by calling `render(state)` inside the isolated worker.
  Future<QappIsolatedResponse> render(Map<String, Object?> state) => _send({
        'cmd': 'render',
        'state': _sanitizeMap(state),
      });

  /// Dispatches an interactive UI action into `onAction(action, state, payload)`
  /// and returns both the updated state and freshly rendered UI tree.
  Future<QappIsolatedResponse> dispatchAction(
    String action,
    Map<String, Object?> state,
    Map<String, Object?> payload,
  ) =>
      _send({
        'cmd': 'action',
        'action': action,
        'state': _sanitizeMap(state),
        'payload': _sanitizeMap(payload),
      });

  Future<QappIsolatedResponse> _send(Map<String, Object?> request) async {
    if (_disposed) {
      return const QappIsolatedResponse(
        ok: false,
        crashed: true,
        error: 'Isolated app runner has already been disposed.',
      );
    }
    if (_crashed) {
      return QappIsolatedResponse(
        ok: false,
        crashed: true,
        error: _crashReason ?? 'Isolated app process crashed.',
      );
    }
    final id = _nextId++;
    final completer = Completer<QappIsolatedResponse>();
    _pending[id] = completer;
    _workerPort.send({...request, 'id': id});

    try {
      return await completer.future.timeout(actionTimeout);
    } on TimeoutException {
      _pending.remove(id);
      _markCrashed(
        'App hung for >${actionTimeout.inSeconds}s and was terminated safely.',
        timedOut: true,
      );
      return QappIsolatedResponse(
        ok: false,
        crashed: true,
        timedOut: true,
        error: _crashReason,
      );
    }
  }

  void _onWorkerMessage(dynamic msg) {
    if (msg is! Map<Object?, Object?>) return;
    final id = msg['id'];
    if (id is! int) return;
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;

    final ok = msg['ok'] == true;
    final rawTree = msg['tree'];
    final rawState = msg['state'];
    final rawPrinted = msg['printed'];
    completer.complete(
      QappIsolatedResponse(
        ok: ok,
        crashed: msg['crashed'] == true,
        error: msg['error'] as String?,
        uiTree: rawTree is Map<Object?, Object?> ? rawTree : null,
        state: rawState is Map
            ? {for (final e in rawState.entries) '${e.key}': e.value}
            : null,
        printedLines:
            rawPrinted is List ? [for (final p in rawPrinted) '$p'] : const [],
      ),
    );
  }

  void _markCrashed(String reason, {bool timedOut = false}) {
    if (_crashed) return;
    _crashed = true;
    _crashReason = reason;
    try {
      _isolate.kill(priority: Isolate.immediate);
    } catch (_) {}
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.complete(
          QappIsolatedResponse(
            ok: false,
            crashed: true,
            timedOut: timedOut,
            error: reason,
          ),
        );
      }
    }
    _pending.clear();
  }

  /// Terminates the isolated worker immediately and releases all ports.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      _workerPort.send(const {'cmd': 'dispose'});
    } catch (_) {}
    try {
      _isolate.kill(priority: Isolate.immediate);
    } catch (_) {}
    await _responseSub.cancel();
    await _errorSub.cancel();
    await _exitSub.cancel();
    _responsePort.close();
    _errorPort.close();
    _exitPort.close();
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.complete(
          const QappIsolatedResponse(
            ok: false,
            error: 'Isolated app runner disposed.',
          ),
        );
      }
    }
    _pending.clear();
  }
}

Map<Object?, Object?> _sanitizeMap(Map<Object?, Object?> src) {
  final out = <Object?, Object?>{};
  for (final e in src.entries) {
    out[e.key] = _sanitizeValue(e.value);
  }
  return out;
}

Object? _sanitizeValue(Object? v) {
  if (v == null || v is num || v is bool || v is String) return v;
  if (v is List) return [for (final x in v) _sanitizeValue(x)];
  if (v is Map) return _sanitizeMap(v);
  return '$v';
}

Future<void> _qappWorkerEntry(Map<String, Object?> init) async {
  final handshake = init['handshake'] as SendPort;
  final replyTo = init['replyTo'] as SendPort;
  final wsJson = Map<String, Object?>.from(init['workspaceJson'] as Map);
  final workDir = '${init['workDir'] ?? ''}';
  final appId = '${init['appId'] ?? 'quds_app'}';
  final maxSteps = (init['maxSteps'] as int?) ?? 600000;
  final maxCallDepth = (init['maxCallDepth'] as int?) ?? 128;
  final maxCollectionLength = (init['maxCollectionLength'] as int?) ?? 50000;

  final inbox = ReceivePort();
  QudsSession? session;
  try {
    final ws = QudsWorkspace.fromJson(wsJson);
    session = QudsSession(
      policy: QudsExecutionPolicy.standard(
        maxSteps: maxSteps,
        maxCallDepth: maxCallDepth,
        maxCollectionLength: maxCollectionLength,
      ),
    );
    session.attachWorkspace(ws);
    if (workDir.isNotEmpty) {
      final storageFile = File('$workDir/storage.json');
      session.registerHostModule(
        buildQudsStorageModule(
          loadJson: () =>
              storageFile.existsSync() ? storageFile.readAsStringSync() : null,
          saveJson: (raw) {
            if (!storageFile.parent.existsSync()) {
              storageFile.parent.createSync(recursive: true);
            }
            storageFile.writeAsStringSync(raw);
          },
        ),
      );
    }
    session.setVariable('__quds_work_dir', workDir);
    session.setVariable('__quds_app_id', appId);
    final entrySrc = ws.readFile(ws.entryPoint) ?? '';
    final bootRes = await session.run(entrySrc, file: ws.entryPoint);
    if (!bootRes.succeeded) {
      await session.dispose();
      inbox.close();
      handshake.send({
        'ok': false,
        'error': '${bootRes.error}',
      });
      return;
    }
    handshake.send({
      'ok': true,
      'port': inbox.sendPort,
      'printed': bootRes.printedLines,
    });
  } catch (e) {
    await session?.dispose();
    inbox.close();
    handshake.send({'ok': false, 'error': '$e'});
    return;
  }

  final activeSession = session;
  await for (final dynamic raw in inbox) {
    if (raw is! Map<Object?, Object?>) continue;
    final cmd = raw['cmd'];
    if (cmd == 'dispose') {
      await activeSession.dispose();
      inbox.close();
      return;
    }
    final id = raw['id'] as int? ?? 0;
    try {
      if (cmd == 'render') {
        final st = _sanitizeMap(
          (raw['state'] as Map<Object?, Object?>?) ?? const {},
        );
        st['_workDir'] = workDir;
        st['_appId'] = appId;
        activeSession.setVariable('__qp_state', st);
        final r = await activeSession.run(
          'render(__qp_state)',
          file: '__qapp_isolated__#render',
        );
        if (!r.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${r.error}'});
        } else {
          replyTo.send({
            'id': id,
            'ok': true,
            'tree': _sanitizeValue(r.value),
            'printed': r.printedLines,
          });
        }
      } else if (cmd == 'action') {
        final action = '${raw['action'] ?? ''}';
        final st = _sanitizeMap(
          (raw['state'] as Map<Object?, Object?>?) ?? const {},
        );
        st['_workDir'] = workDir;
        st['_appId'] = appId;
        final payload = _sanitizeMap(
          (raw['payload'] as Map<Object?, Object?>?) ?? const {},
        );
        activeSession.setVariable('__qp_action', action);
        activeSession.setVariable('__qp_state', st);
        activeSession.setVariable('__qp_payload', payload);
        final actRes = await activeSession.run(
          'onAction(__qp_action, __qp_state, __qp_payload)',
          file: '__qapp_isolated__#onAction',
        );
        if (!actRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${actRes.error}'});
          continue;
        }
        final nextState = actRes.value is Map
            ? _sanitizeMap(actRes.value as Map<Object?, Object?>)
            : st;
        nextState['_workDir'] = workDir;
        nextState['_appId'] = appId;
        activeSession.setVariable('__qp_state', nextState);
        final renRes = await activeSession.run(
          'render(__qp_state)',
          file: '__qapp_isolated__#render',
        );
        if (!renRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${renRes.error}'});
          continue;
        }
        replyTo.send({
          'id': id,
          'ok': true,
          'state': nextState,
          'tree': _sanitizeValue(renRes.value),
          'printed': [...actRes.printedLines, ...renRes.printedLines],
        });
      }
    } catch (e) {
      replyTo.send({
        'id': id,
        'ok': false,
        'crashed': true,
        'error': '$e',
      });
    }
  }
}
