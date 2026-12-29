/// Isolated worker sandbox (`dart:isolate`) with full application lifecycle &
/// process management for `.qapp` execution.
///
/// Runs each `.qapp` package inside its own dedicated `Isolate` with:
/// - Separate memory heap & event loop (a crash, unhandled exception, or
///   infinite loop in one `.qapp` NEVER crashes or freezes the host Quds Player
///   or any other running `.qapp`).
/// - Dedicated per-app working directory (`workDirPath`) + persistent
///   `quds:storage` backed by `<workDir>/storage.json`.
/// - Complete application lifecycle (`created` → `started` → `resumed` →
///   `paused` → `stopped` → `destroyed`) with optional hooks (`onCreate`,
///   `onStart`, `onResume`, `onPause`, `onStop`, `onDestroy`, and unified
///   `onLifecycle(event, state, payload)`).
/// - Global [QappProcessRegistry] tracking every active `.qapp` runner and
///   detached Desktop window process so updates or uninstalls gracefully
///   terminate running instances first.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../source.dart';
import 'capability_audit.dart';
import 'host_bridge.dart';
import 'host_capability_bridge.dart';
import 'kernel.dart';
import 'platform_channel_shim.dart';
import 'policy.dart';
import 'qapp_service_runner.dart';
import 'runtime_module.dart';
import 'session.dart';
import 'storage_module.dart';
import 'values.dart';
import 'workdir_module.dart';
import 'workspace.dart';

/// Standard lifecycle phases for every `.qapp` application from launch to exit
/// or forced termination.
enum QappLifecycleState {
  /// Worker booted & workspace loaded; triggers `onCreate`.
  created,

  /// Application entering active session; triggers `onStart`.
  started,

  /// Application visible & interactive in foreground; triggers `onResume`.
  resumed,

  /// Application moving out of foreground / losing focus; triggers `onPause`.
  paused,

  /// Application hidden / suspended in background; triggers `onStop`.
  stopped,

  /// Application exiting or terminated (exit / update / uninstall / crash);
  /// triggers `onDestroy`.
  destroyed,
}

/// Structured lifecycle transition event emitted by [QappIsolatedRunner].
class QappLifecycleEvent {
  const QappLifecycleEvent({
    required this.appId,
    required this.state,
    required this.timestamp,
    this.previousState,
    this.reason = '',
    this.hookInvoked = false,
    this.error,
  });

  final String appId;
  final QappLifecycleState state;
  final QappLifecycleState? previousState;
  final String reason;
  final DateTime timestamp;
  final bool hookInvoked;
  final String? error;
}

/// Timestamped runtime or lifecycle log entry recorded for a `.qapp` package.
class QappRuntimeLogEntry {
  const QappRuntimeLogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
  });

  final DateTime timestamp;
  final String level; // 'lifecycle' | 'info' | 'warn' | 'error'
  final String message;

  String formatLine() {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    return '[$hh:$mm:$ss] [${level.toUpperCase()}] $message';
  }

  Map<String, Object?> toJson() => {
        'ts': timestamp.toIso8601String(),
        'level': level,
        'message': message,
      };

  static QappRuntimeLogEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final ts = DateTime.tryParse('${raw['ts'] ?? ''}') ?? DateTime.now();
    final level = '${raw['level'] ?? 'info'}';
    final msg = '${raw['message'] ?? ''}';
    if (msg.isEmpty) return null;
    return QappRuntimeLogEntry(timestamp: ts, level: level, message: msg);
  }
}

/// Persistent per-app runtime & lifecycle log ring buffer (`<workDir>/.quds_runtime.log`).
class QappRuntimeLogStore {
  QappRuntimeLogStore._();

  static const int _maxEntries = 100;
  static const String logFileName = '.quds_runtime.log';
  static final Map<String, List<QappRuntimeLogEntry>> _memory = {};

  /// Records a runtime or lifecycle event for [appId] and persists it when
  /// [workDirPath] is provided.
  static void record(
    String appId, {
    required String level,
    required String message,
    String? workDirPath,
  }) {
    if (appId.isEmpty || message.trim().isEmpty) return;
    final entry = QappRuntimeLogEntry(
      timestamp: DateTime.now(),
      level: level,
      message: message.trim(),
    );
    final list = _memory.putIfAbsent(appId, () => <QappRuntimeLogEntry>[]);
    list.add(entry);
    if (list.length > _maxEntries) {
      list.removeRange(0, list.length - _maxEntries);
    }
    if (workDirPath != null && workDirPath.trim().isNotEmpty) {
      try {
        final dir = Directory(workDirPath);
        if (!dir.existsSync()) dir.createSync(recursive: true);
        final f = File('$workDirPath/$logFileName');
        final existing = <QappRuntimeLogEntry>[];
        if (f.existsSync()) {
          final decoded = jsonDecode(f.readAsStringSync());
          if (decoded is List) {
            for (final item in decoded) {
              final parsed = QappRuntimeLogEntry.fromJson(item);
              if (parsed != null) existing.add(parsed);
            }
          }
        }
        existing.add(entry);
        if (existing.length > _maxEntries) {
          existing.removeRange(0, existing.length - _maxEntries);
        }
        f.writeAsStringSync(
          jsonEncode([for (final e in existing) e.toJson()]),
        );
      } catch (_) {}
    }
  }

  /// Reads all stored logs for [appId] (combining persisted `<workDir>` log
  /// with in-memory entries).
  static List<QappRuntimeLogEntry> readLogs(
    String appId, {
    String? workDirPath,
  }) {
    if (workDirPath != null && workDirPath.trim().isNotEmpty) {
      try {
        final f = File('$workDirPath/$logFileName');
        if (f.existsSync()) {
          final decoded = jsonDecode(f.readAsStringSync());
          if (decoded is List) {
            final loaded = <QappRuntimeLogEntry>[];
            for (final item in decoded) {
              final parsed = QappRuntimeLogEntry.fromJson(item);
              if (parsed != null) loaded.add(parsed);
            }
            if (loaded.isNotEmpty) {
              _memory[appId] = loaded;
              return List<QappRuntimeLogEntry>.unmodifiable(loaded);
            }
          }
        }
      } catch (_) {}
    }
    return List<QappRuntimeLogEntry>.unmodifiable(
      _memory[appId] ?? const <QappRuntimeLogEntry>[],
    );
  }

  /// Clears stored logs for [appId] both in memory and on disk.
  static void clearLogs(String appId, {String? workDirPath}) {
    _memory.remove(appId);
    if (workDirPath != null && workDirPath.trim().isNotEmpty) {
      try {
        final f = File('$workDirPath/$logFileName');
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }
}

/// Snapshot metadata for a currently running `.qapp` instance (in-process
/// Isolate or detached Desktop window) displayed by the Task Manager.
class QappRunningProcessInfo {
  const QappRunningProcessInfo({
    required this.appId,
    required this.startedAt,
    required this.lifecycleState,
    this.isDesktopWindow = false,
    this.pid,
  });

  final String appId;
  final DateTime startedAt;
  final QappLifecycleState lifecycleState;
  final bool isDesktopWindow;
  final int? pid;

  Duration get uptime => DateTime.now().difference(startedAt);
}

/// Process & instance registry tracking every running `.qapp` (both in-process
/// isolated runners and detached Desktop OS windows) so updates, uninstalls,
/// and the Task Manager can inspect or cleanly terminate active instances.
class QappProcessRegistry {
  QappProcessRegistry._();

  static final Map<String, Set<QappIsolatedRunner>> _runners = {};
  static final Map<String, Map<int, DateTime>> _desktopPids = {};

  /// Returns `true` if at least one instance of [appId] is currently running.
  static bool isRunning(String appId) {
    final runners = _runners[appId];
    if (runners != null && runners.any((r) => r.isAlive)) return true;
    final pids = _desktopPids[appId];
    return pids != null && pids.isNotEmpty;
  }

  /// Number of currently tracked active instances for [appId].
  static int runningCount(String appId) {
    final activeRunners = _runners[appId]?.where((r) => r.isAlive).length ?? 0;
    final desktopCount = _desktopPids[appId]?.length ?? 0;
    return activeRunners + desktopCount;
  }

  /// Total number of active `.qapp` instances across all apps.
  static int totalRunningCount() {
    var total = 0;
    for (final s in _runners.values) {
      total += s.where((r) => r.isAlive).length;
    }
    for (final m in _desktopPids.values) {
      total += m.length;
    }
    return total;
  }

  /// Snapshot list of all app IDs currently running.
  static List<String> runningAppIds() {
    final ids = <String>{};
    for (final e in _runners.entries) {
      if (e.value.any((r) => r.isAlive)) ids.add(e.key);
    }
    for (final e in _desktopPids.entries) {
      if (e.value.isNotEmpty) ids.add(e.key);
    }
    return ids.toList()..sort();
  }

  /// Detailed snapshot of every running `.qapp` instance for the Task Manager.
  static List<QappRunningProcessInfo> runningInstances() {
    final out = <QappRunningProcessInfo>[];
    for (final e in _runners.entries) {
      for (final r in e.value) {
        if (r.isAlive) {
          out.add(
            QappRunningProcessInfo(
              appId: e.key,
              startedAt: r.startedAt,
              lifecycleState: r.lifecycleState,
            ),
          );
        }
      }
    }
    for (final e in _desktopPids.entries) {
      for (final p in e.value.entries) {
        out.add(
          QappRunningProcessInfo(
            appId: e.key,
            startedAt: p.value,
            lifecycleState: QappLifecycleState.resumed,
            isDesktopWindow: true,
            pid: p.key,
          ),
        );
      }
    }
    out.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return out;
  }

  static void _registerRunner(QappIsolatedRunner runner) {
    _runners
        .putIfAbsent(runner.appId, () => <QappIsolatedRunner>{})
        .add(runner);
  }

  static void _unregisterRunner(QappIsolatedRunner runner) {
    final set = _runners[runner.appId];
    if (set == null) return;
    set.remove(runner);
    if (set.isEmpty) _runners.remove(runner.appId);
  }

  /// Registers a detached Desktop OS window process PID for [appId].
  static void registerDesktopProcess(String appId, int pid) {
    if (appId.isEmpty || pid <= 0) return;
    _desktopPids.putIfAbsent(appId, () => <int, DateTime>{})[pid] =
        DateTime.now();
  }

  /// Unregisters a detached Desktop OS window process PID for [appId].
  static void unregisterDesktopProcess(String appId, int pid) {
    final map = _desktopPids[appId];
    if (map == null) return;
    map.remove(pid);
    if (map.isEmpty) _desktopPids.remove(appId);
  }

  /// Gracefully terminates every running instance of [appId] (firing `onPause`
  /// → `onStop` → `onDestroy` hooks on isolated runners and sending `SIGTERM`
  /// to any detached Desktop OS windows). Returns the number of instances
  /// terminated.
  static Future<int> terminateApp(
    String appId, {
    String reason = 'update',
  }) async {
    var terminated = 0;
    final activeRunners = List<QappIsolatedRunner>.from(
      _runners[appId] ?? const <QappIsolatedRunner>[],
    );
    for (final runner in activeRunners) {
      await runner.terminate(reason: reason);
      terminated++;
    }
    final pids = List<int>.from(_desktopPids[appId]?.keys ?? const <int>[]);
    for (final pid in pids) {
      try {
        Process.killPid(pid, ProcessSignal.sigterm);
      } catch (_) {}
      unregisterDesktopProcess(appId, pid);
      terminated++;
    }
    return terminated;
  }

  /// Gracefully terminates every running `.qapp` across the entire runtime.
  static Future<int> terminateAll({String reason = 'exit'}) async {
    var total = 0;
    for (final id in runningAppIds()) {
      total += await terminateApp(id, reason: reason);
    }
    return total;
  }
}

/// Opens the native Desktop OS file browser dialog for selecting ONE OR MORE
/// `.qapp` packages or `.zip` bundles containing `.qapp` packages.
Future<List<String>> pickQappFilesDesktop() async {
  try {
    if (Platform.isLinux) {
      final res = await Process.run('zenity', [
        '--file-selection',
        '--multiple',
        '--separator=\n',
        '--title=Select Quds .qapp / .zip Package(s)',
        '--file-filter=Quds Packages (*.qapp *.zip) | *.qapp *.zip',
      ]);
      if (res.exitCode == 0) {
        return '${res.stdout}'
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
      return const [];
    }
    if (Platform.isMacOS) {
      final res = await Process.run('osascript', [
        '-e',
        'set fs to choose file with prompt "Select Quds .qapp or .zip packages" with multiple selections allowed',
        '-e',
        'set out to ""',
        '-e',
        'repeat with f in fs',
        '-e',
        'set out to out & POSIX path of f & linefeed',
        '-e',
        'end repeat',
        '-e',
        'return out',
      ]);
      if (res.exitCode == 0) {
        return '${res.stdout}'
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
      return const [];
    }
    if (Platform.isWindows) {
      const ps =
          r"Add-Type -AssemblyName System.Windows.Forms; $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Multiselect = $true; $d.Filter = 'Quds Packages (*.qapp;*.zip)|*.qapp;*.zip|All files (*.*)|*.*'; if ($d.ShowDialog() -eq 'OK') { $d.FileNames | ForEach-Object { Write-Output $_ } }";
      final res =
          await Process.run('powershell', ['-NoProfile', '-Command', ps]);
      if (res.exitCode == 0) {
        return '${res.stdout}'
            .split(RegExp(r'\r?\n'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
      return const [];
    }
  } catch (_) {}
  return const [];
}

/// Opens the native Desktop OS file browser dialog for selecting a single
/// `.qapp` package, returning the selected file path or `null` if cancelled.
Future<String?> pickQappFileDesktop() async {
  final list = await pickQappFilesDesktop();
  return list.isEmpty ? null : list.first;
}

/// Pure-Dart ZIP reader that extracts every `*.qapp` file inside [zipBytes]
/// (supporting both Stored method 0 and Deflate method 8 via `ZLibDecoder(raw: true)`).
List<Uint8List> extractQappEntriesFromZipBytes(Uint8List zipBytes) {
  final out = <Uint8List>[];
  if (zipBytes.length < 22) return out;
  final bd = ByteData.sublistView(zipBytes);

  // Locate End of Central Directory (EOCD) signature 0x06054b50 from the end
  var eocdOffset = -1;
  final minOff = zipBytes.length > 65557 ? zipBytes.length - 65557 : 0;
  for (var i = zipBytes.length - 22; i >= minOff; i--) {
    if (bd.getUint32(i, Endian.little) == 0x06054b50) {
      eocdOffset = i;
      break;
    }
  }
  if (eocdOffset < 0) return out;

  final totalEntries = bd.getUint16(eocdOffset + 10, Endian.little);
  var cdOffset = bd.getUint32(eocdOffset + 16, Endian.little);

  for (var idx = 0; idx < totalEntries; idx++) {
    if (cdOffset + 46 > zipBytes.length) break;
    if (bd.getUint32(cdOffset, Endian.little) != 0x02014b50) break;

    final method = bd.getUint16(cdOffset + 10, Endian.little);
    final compSize = bd.getUint32(cdOffset + 20, Endian.little);
    final nameLen = bd.getUint16(cdOffset + 28, Endian.little);
    final extraLen = bd.getUint16(cdOffset + 30, Endian.little);
    final commentLen = bd.getUint16(cdOffset + 32, Endian.little);
    final localHeaderOff = bd.getUint32(cdOffset + 42, Endian.little);

    final nameStart = cdOffset + 46;
    if (nameStart + nameLen > zipBytes.length) break;
    final entryName = utf8.decode(
      zipBytes.sublist(nameStart, nameStart + nameLen),
      allowMalformed: true,
    );
    cdOffset = nameStart + nameLen + extraLen + commentLen;

    if (!entryName.toLowerCase().endsWith('.qapp') ||
        entryName.contains('__MACOSX/')) {
      continue;
    }
    if (localHeaderOff + 30 > zipBytes.length) continue;
    if (bd.getUint32(localHeaderOff, Endian.little) != 0x04034b50) continue;

    final lNameLen = bd.getUint16(localHeaderOff + 26, Endian.little);
    final lExtraLen = bd.getUint16(localHeaderOff + 28, Endian.little);
    final dataStart = localHeaderOff + 30 + lNameLen + lExtraLen;
    final dataEnd = dataStart + compSize;
    if (dataEnd > zipBytes.length) continue;

    final slice = zipBytes.sublist(dataStart, dataEnd);
    try {
      if (method == 0) {
        out.add(Uint8List.fromList(slice));
      } else if (method == 8) {
        final inflated = ZLibDecoder(raw: true).convert(slice);
        out.add(Uint8List.fromList(inflated));
      }
    } catch (_) {}
  }
  return out;
}

/// Exports/saves a `.qapp` package to a user-selected path on Desktop OS
/// (or copies to `~/Downloads/<suggestedName>` as fallback).
Future<String?> exportQappFileDesktop(
  Uint8List bytes,
  String suggestedName,
) async {
  final safeName =
      suggestedName.endsWith('.qapp') ? suggestedName : '$suggestedName.qapp';
  String? targetPath;
  try {
    if (Platform.isLinux) {
      final res = await Process.run('zenity', [
        '--file-selection',
        '--save',
        '--confirm-overwrite',
        '--filename=$safeName',
        '--title=Export Quds .qapp Package',
      ]);
      if (res.exitCode == 0) {
        final p = '${res.stdout}'.trim();
        if (p.isNotEmpty) targetPath = p;
      }
    } else if (Platform.isMacOS) {
      final res = await Process.run('osascript', [
        '-e',
        'POSIX path of (choose file name with prompt "Export Quds .qapp package" default name "$safeName")',
      ]);
      if (res.exitCode == 0) {
        final p = '${res.stdout}'.trim();
        if (p.isNotEmpty) targetPath = p;
      }
    } else if (Platform.isWindows) {
      final ps =
          "Add-Type -AssemblyName System.Windows.Forms; \$d = New-Object System.Windows.Forms.SaveFileDialog; \$d.FileName = '$safeName'; \$d.Filter = 'Quds App (*.qapp)|*.qapp'; if (\$d.ShowDialog() -eq 'OK') { Write-Output \$d.FileName }";
      final res =
          await Process.run('powershell', ['-NoProfile', '-Command', ps]);
      if (res.exitCode == 0) {
        final p = '${res.stdout}'.trim();
        if (p.isNotEmpty) targetPath = p;
      }
    }
  } catch (_) {}

  if (targetPath == null) {
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    final dlDir = Directory('$home/Downloads');
    if (dlDir.existsSync()) {
      targetPath = '${dlDir.path}/$safeName';
    } else {
      targetPath = '${Directory.systemTemp.path}/$safeName';
    }
  }
  final outFile = File(targetPath);
  if (!outFile.parent.existsSync()) {
    outFile.parent.createSync(recursive: true);
  }
  outFile.writeAsBytesSync(bytes);
  return outFile.path;
}

/// Opens [dirPath] in the native Desktop OS file manager (`xdg-open`, `open`,
/// or `explorer`). Returns `false` on mobile or test environments.
Future<bool> openDirectoryInOsFileManager(String dirPath) async {
  if (!(Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
    return false;
  }
  if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
  try {
    if (Platform.isLinux) {
      await Process.start('xdg-open', [dirPath],
          mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isMacOS) {
      await Process.start('open', [dirPath], mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isWindows) {
      await Process.start('explorer', [dirPath],
          mode: ProcessStartMode.detached);
      return true;
    }
  } catch (_) {}
  return false;
}

/// Spawns a separate Desktop OS process & independent window for [qappPath]
/// by invoking the current Quds Player executable with `--launch <qappPath>`.
///
/// When [appId] is provided, the spawned process PID is tracked inside
/// [QappProcessRegistry] so updating or uninstalling the package cleanly
/// terminates its window first.
Future<bool> launchQappInSeparateDesktopWindow(
  String qappPath, {
  String? appId,
  String? title,
  String? iconPath,
}) async {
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
    final args = <String>['--launch', qappPath];
    if (appId != null && appId.isNotEmpty) {
      args.addAll(['--app-id', appId]);
    }
    if (title != null && title.isNotEmpty) {
      args.addAll(['--title', title]);
    }
    if (iconPath != null && iconPath.isNotEmpty) {
      args.addAll(['--icon', iconPath]);
    }
    final proc = await Process.start(
      exe,
      args,
      mode: ProcessStartMode.detached,
    );
    if (appId != null && appId.isNotEmpty) {
      QappProcessRegistry.registerDesktopProcess(appId, proc.pid);
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// Global host-side live audit trail ring buffer aggregating capability calls
/// and lease actions across all running `.qapp` isolated instances.
class QappAuditHistoryHub {
  QappAuditHistoryHub._();

  static const int _maxEntries = 120;
  static final List<Map<String, Object?>> _entries = <Map<String, Object?>>[];

  static List<Map<String, Object?>> get recentEntries =>
      List<Map<String, Object?>>.unmodifiable(_entries.reversed);

  static void record({
    required String appId,
    required String capability,
    required String action,
    required bool allowed,
    String source = 'runtime',
    String detail = '',
  }) {
    _entries.add(<String, Object?>{
      'ts': DateTime.now().toIso8601String(),
      'appId': appId,
      'capability': capability,
      'action': action,
      'allowed': allowed,
      'source': source,
      'detail': detail,
    });
    if (_entries.length > _maxEntries) {
      _entries.removeRange(0, _entries.length - _maxEntries);
    }
  }

  static void clear() => _entries.clear();
}

/// Structured response returned from an isolated `.qapp` operation.
class QappIsolatedResponse {
  const QappIsolatedResponse({
    required this.ok,
    this.crashed = false,
    this.timedOut = false,
    this.hookInvoked = false,
    this.error,
    this.uiTree,
    this.state,
    this.printedLines = const [],
    this.extra = const {},
  });

  final bool ok;
  final bool crashed;
  final bool timedOut;
  final bool hookInvoked;
  final String? error;
  final Map<Object?, Object?>? uiTree;
  final Map<String, Object?>? state;
  final List<String> printedLines;
  final Map<String, Object?> extra;
}

/// Manages a dedicated `Isolate` process sandbox & lifecycle state machine for
/// a single running `.qapp`.
class QappIsolatedRunner {
  QappIsolatedRunner._({
    required this.appId,
    required this.instanceId,
    required this.instanceName,
    required this.env,
    required this.workDirPath,
    required this.actionTimeout,
    required Isolate isolate,
    required SendPort workerPort,
    required ReceivePort responsePort,
    required ReceivePort errorPort,
    required ReceivePort exitPort,
    required this.bootPrintedLines,
    Set<String> deniedCapabilities = const {},
    QudsKernel? kernel,
    void Function(String reason)? onTerminated,
    void Function(QappPermissionRequestEvent event)? onPermissionRequested,
  })  : startedAt = DateTime.now(),
        _deniedCapabilities = Set<String>.from(deniedCapabilities),
        _kernel = kernel,
        _isolate = isolate,
        _workerPort = workerPort,
        _responsePort = responsePort,
        _errorPort = errorPort,
        _exitPort = exitPort,
        _onTerminated = onTerminated,
        _onPermissionRequested = onPermissionRequested {
    _responseSub = _responsePort.listen(_onWorkerMessage);
    _errorSub = _errorPort.listen((dynamic err) {
      _markCrashed('Isolated app crashed: $err');
    });
    _exitSub = _exitPort.listen((_) {
      if (!_disposed && !_crashed) {
        _markCrashed('Isolated app process terminated unexpectedly.');
      }
    });
    _serviceSub = QappServiceRegistry.onChanged.listen((_) {
      if (isAlive) {
        _workerPort.send({
          'cmd': 'service_state',
          'running': QappServiceRegistry.isRunning(instanceId),
        });
      }
    });
    QappProcessRegistry._registerRunner(this);
  }

  final String appId;
  final String instanceId;
  final String instanceName;
  final Map<String, String> env;
  final String workDirPath;
  final Duration actionTimeout;
  final List<String> bootPrintedLines;
  final DateTime startedAt;

  Set<String> _deniedCapabilities;
  final QudsKernel? _kernel;
  final Isolate _isolate;
  final SendPort _workerPort;
  final ReceivePort _responsePort;
  final ReceivePort _errorPort;
  final ReceivePort _exitPort;
  final void Function(String reason)? _onTerminated;
  final void Function(QappPermissionRequestEvent event)? _onPermissionRequested;

  late final StreamSubscription<dynamic> _responseSub;
  late final StreamSubscription<dynamic> _errorSub;
  late final StreamSubscription<dynamic> _exitSub;
  late final StreamSubscription<void> _serviceSub;

  final Map<int, Completer<QappIsolatedResponse>> _pending = {};
  final StreamController<QappLifecycleEvent> _lifecycleController =
      StreamController<QappLifecycleEvent>.broadcast();
  final StreamController<QappPermissionRequestEvent> _permReqController =
      StreamController<QappPermissionRequestEvent>.broadcast();
  final List<QappLifecycleEvent> _lifecycleHistory = [];

  int _nextId = 1;
  bool _crashed = false;
  bool _disposed = false;
  bool _terminatedNotified = false;
  String? _crashReason;
  QappLifecycleState _lifecycleState = QappLifecycleState.created;
  Map<String, Object?> _lastKnownState = {};

  bool get isAlive =>
      !_disposed &&
      !_crashed &&
      _lifecycleState != QappLifecycleState.destroyed;
  bool get hasCrashed => _crashed;
  String? get crashReason => _crashReason;

  /// Current lifecycle phase of this `.qapp` instance.
  QappLifecycleState get lifecycleState => _lifecycleState;

  /// Ordered history of every lifecycle transition for this instance.
  List<QappLifecycleEvent> get lifecycleHistory =>
      List<QappLifecycleEvent>.unmodifiable(_lifecycleHistory);

  /// Broadcast stream of lifecycle events (`created` .. `destroyed`).
  Stream<QappLifecycleEvent> get lifecycleEvents => _lifecycleController.stream;

  /// Broadcast stream of host-level permission prompt requests emitted when
  /// the interpreted `.qapp` calls `runtime.requestPermission(...)`.
  Stream<QappPermissionRequestEvent> get permissionRequests =>
      _permReqController.stream;

  /// Pushes an updated denied-capabilities set into the live running isolate
  /// immediately after the user approves/revokes a permission in Quds Player.
  void updateDeniedCapabilities(Set<String> deniedCapabilities) {
    _deniedCapabilities = Set<String>.from(deniedCapabilities);
    if (!isAlive) return;
    _workerPort.send({
      'cmd': 'update_permissions',
      'deniedCapabilities': _deniedCapabilities.toList(),
    });
  }

  /// Latest state map returned by boot lifecycle hooks or actions.
  Map<String, Object?> get lastKnownState =>
      Map<String, Object?>.from(_lastKnownState);

  /// Spawns a brand-new isolated worker for [workspace] with its own
  /// persistent [workDirPath] and runs the startup lifecycle sequence
  /// (`created` → `started` → `resumed`).
  static Future<QappIsolatedRunner> spawn({
    required QudsWorkspace workspace,
    required String workDirPath,
    String? instanceId,
    String? instanceName,
    Map<String, String> env = const {},
    Duration actionTimeout = const Duration(seconds: 12),
    int maxSteps = 4000000,
    int maxCallDepth = 128,
    int maxCollectionLength = 50000,
    Map<String, Object?> initialState = const {},
    Set<String> deniedCapabilities = const {},
    QudsKernel? kernel,
    bool autoStartLifecycle = true,
    void Function(String reason)? onTerminated,
    void Function(QappPermissionRequestEvent event)? onPermissionRequested,
  }) async {
    final resolvedInstanceId =
        (instanceId != null && instanceId.trim().isNotEmpty)
            ? instanceId.trim()
            : workspace.name;
    final resolvedInstanceName =
        (instanceName != null && instanceName.trim().isNotEmpty)
            ? instanceName.trim()
            : resolvedInstanceId;
    if (workspace.binaryAssets.isNotEmpty && workDirPath.trim().isNotEmpty) {
      final rootDir = Directory(workDirPath);
      if (!rootDir.existsSync()) {
        rootDir.createSync(recursive: true);
      }
      for (final entry in workspace.binaryAssets.entries) {
        final rel = entry.key.replaceAll('\\', '/').trim();
        if (rel.isEmpty ||
            rel.startsWith('/') ||
            rel.split('/').any((seg) => seg == '..' || seg.isEmpty)) {
          continue;
        }
        final outFile = File('${rootDir.path}/$rel');
        if (!outFile.existsSync() ||
            outFile.lengthSync() != entry.value.length) {
          outFile.parent.createSync(recursive: true);
          outFile.writeAsBytesSync(entry.value, flush: true);
        }
      }
    }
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
        'instanceId': resolvedInstanceId,
        'instanceName': resolvedInstanceName,
        'env': env,
        'serviceRunning': QappServiceRegistry.isRunning(resolvedInstanceId),
        'deniedCapabilities': deniedCapabilities.toList(),
        if (kernel != null) 'kernelSchemaJson': kernel.toSchema().toJson(),
        'maxSteps': maxSteps,
        'maxCallDepth': maxCallDepth,
        'maxCollectionLength': maxCollectionLength,
        'timeoutMs': actionTimeout.inMilliseconds,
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
      final msg =
          'Isolated .qapp boot timed out after ${actionTimeout.inMilliseconds}ms.';
      QappRuntimeLogStore.record(
        workspace.name,
        level: 'error',
        message: msg,
        workDirPath: workDirPath,
      );
      throw StateError(msg);
    } finally {
      await sub.cancel();
      handshakePort.close();
    }

    if (bootMsg['ok'] != true || bootMsg['port'] is! SendPort) {
      isolate.kill(priority: Isolate.immediate);
      responsePort.close();
      errorPort.close();
      exitPort.close();
      final errMsg = '${bootMsg['error'] ?? 'Failed to boot .qapp isolate'}';
      QappRuntimeLogStore.record(
        workspace.name,
        level: 'error',
        message: 'Boot error: $errMsg',
        workDirPath: workDirPath,
      );
      throw StateError(errMsg);
    }

    final rawPrinted = bootMsg['printed'];
    final printed = rawPrinted is List
        ? [for (final line in rawPrinted) '$line']
        : const <String>[];

    final runner = QappIsolatedRunner._(
      appId: workspace.name,
      instanceId: resolvedInstanceId,
      instanceName: resolvedInstanceName,
      env: Map<String, String>.unmodifiable(env),
      workDirPath: workDirPath,
      actionTimeout: actionTimeout,
      isolate: isolate,
      workerPort: bootMsg['port'] as SendPort,
      responsePort: responsePort,
      errorPort: errorPort,
      exitPort: exitPort,
      bootPrintedLines: printed,
      deniedCapabilities: deniedCapabilities,
      kernel: kernel,
      onTerminated: onTerminated,
      onPermissionRequested: onPermissionRequested,
    );
    runner._lastKnownState = Map<String, Object?>.from(initialState);

    if (autoStartLifecycle) {
      await runner.dispatchLifecycle(
        QappLifecycleState.created,
        state: runner._lastKnownState,
        reason: 'boot',
      );
      await runner.dispatchLifecycle(
        QappLifecycleState.started,
        state: runner._lastKnownState,
        reason: 'boot',
      );
      await runner.dispatchLifecycle(
        QappLifecycleState.resumed,
        state: runner._lastKnownState,
        reason: 'boot',
      );
    }

    return runner;
  }

  /// Dispatches a lifecycle transition into the isolated `.qapp`, invoking its
  /// matching optional hook (`onCreate`, `onStart`, `onResume`, `onPause`,
  /// `onStop`, `onDestroy`) and/or unified `onLifecycle(event, state, payload)`.
  Future<QappIsolatedResponse> dispatchLifecycle(
    QappLifecycleState target, {
    Map<String, Object?>? state,
    String reason = '',
  }) async {
    final prev = _lifecycleState;
    final useWorkerState = state == null;
    final effectiveState = state ?? _lastKnownState;
    final eventName = _lifecycleEventName(target);
    final hookName = _lifecycleHookName(target);

    if (_disposed || _crashed) {
      return const QappIsolatedResponse(ok: false, crashed: true);
    }

    final resp = await _send(
      {
        'cmd': 'lifecycle',
        'event': eventName,
        'hook': hookName,
        'reason': reason,
        'useWorkerState': useWorkerState,
        if (!useWorkerState) 'state': _sanitizeMap(effectiveState),
      },
      timeoutOverride: target == QappLifecycleState.destroyed
          ? const Duration(milliseconds: 1200)
          : null,
    );

    if (resp.state != null) {
      _lastKnownState = Map<String, Object?>.from(resp.state!);
    }
    _lifecycleState = target;
    final ev = QappLifecycleEvent(
      appId: appId,
      state: target,
      previousState: prev == target && _lifecycleHistory.isEmpty ? null : prev,
      reason: reason,
      timestamp: DateTime.now(),
      hookInvoked: resp.hookInvoked,
      error: resp.ok ? null : resp.error,
    );
    _lifecycleHistory.add(ev);
    QappRuntimeLogStore.record(
      appId,
      level: resp.ok ? 'lifecycle' : 'error',
      message: resp.ok
          ? '$eventName${reason.isNotEmpty ? ' ($reason)' : ''}${resp.hookInvoked ? ' [hook]' : ''}'
          : '$eventName failed: ${resp.error}',
      workDirPath: workDirPath,
    );
    if (!_lifecycleController.isClosed) {
      _lifecycleController.add(ev);
    }
    return resp;
  }

  /// Renders the `quds:ui` tree by calling `render(state)` inside the isolated worker.
  ///
  /// When [mergeOnly] is true, [state] keys (e.g., viewport dimensions) are merged
  /// into the worker's live resident state without overwriting app mutations.
  Future<QappIsolatedResponse> render(
    Map<String, Object?> state, {
    bool mergeOnly = false,
  }) {
    if (!mergeOnly) {
      _lastKnownState = Map<String, Object?>.from(state);
    }
    return _send({
      'cmd': 'render',
      'mergeOnly': mergeOnly,
      'state': _sanitizeMap(state),
    });
  }

  /// Dispatches an interactive UI action into `onAction(action, state, payload)`
  /// and returns both the updated state and freshly rendered UI tree.
  Future<QappIsolatedResponse> dispatchAction(
    String action,
    Map<String, Object?> state,
    Map<String, Object?> payload,
  ) async {
    final resp = await _send({
      'cmd': 'action',
      'action': action,
      'state': _sanitizeMap(state),
      'payload': _sanitizeMap(payload),
    });
    if (resp.state != null) {
      _lastKnownState = Map<String, Object?>.from(resp.state!);
    }
    return resp;
  }

  /// Fast interactive action dispatch that reuses the worker isolate's
  /// resident state directly (skipping Host->Worker and Worker->Host full
  /// state deep-copy on every 60 FPS animation tick or touch-drag frame).
  Future<QappIsolatedResponse> dispatchActionFast(
    String action,
    Map<String, Object?> payload,
  ) {
    return _send({
      'cmd': 'action_fast',
      'action': action,
      'payload': _sanitizeMap(payload),
    });
  }

  /// Fetches a sanitized snapshot of the worker isolate's authoritative state
  /// (used before checkpoints, lifecycle pauses, or hot restarts).
  Future<Map<String, Object?>> fetchState() async {
    final resp = await _send({'cmd': 'get_state'});
    if (resp.state != null) {
      _lastKnownState = Map<String, Object?>.from(resp.state!);
      return resp.state!;
    }
    return _lastKnownState;
  }

  /// Renders a responsive Home Screen Widget UI tree by calling
  /// `renderHomeWidget(state, widgetInfo)` inside the isolated worker.
  ///
  /// The `.qapp` may return either a direct `ui.*` node map OR an envelope map
  /// with keys `ui`, `nextUpdateMs`, `refreshMinutes`, `rtl`, and `bg`.
  Future<QappIsolatedResponse> renderHomeWidget(
    Map<String, Object?> state,
    Map<String, Object?> widgetInfo,
  ) {
    return _send({
      'cmd': 'render_home_widget',
      'state': _sanitizeMap(state),
      'widgetInfo': _sanitizeMap(widgetInfo),
    });
  }

  /// Queries optional `homeWidgetConfigSchema()` from the `.qapp` so the Host
  /// Widget Configurator can render clear, package-specific settings.
  Future<QappIsolatedResponse> getHomeWidgetConfigSchema() {
    return _send({'cmd': 'home_widget_schema'});
  }

  /// Dispatches an interactive Home Screen Widget button/seek action without
  /// launching the full app by invoking `onHomeWidgetAction(state, widgetInfo,
  /// action, payload)` and returning the updated widget UI tree in one pass.
  Future<QappIsolatedResponse> dispatchHomeWidgetAction(
    Map<String, Object?> state,
    Map<String, Object?> widgetInfo,
    String action, [
    Map<String, Object?> payload = const {},
  ]) {
    return _send({
      'cmd': 'home_widget_action',
      'state': _sanitizeMap(state),
      'widgetInfo': _sanitizeMap(widgetInfo),
      'action': action,
      'payload': _sanitizeMap(payload),
    });
  }

  /// Saves a persistent checkpoint (full VM bindings + UI state) to
  /// `<workDir>/.quds_checkpoint.qck`.
  Future<QappIsolatedResponse> saveCheckpoint(
    Map<String, Object?> state, {
    String label = 'manual',
  }) {
    _lastKnownState = Map<String, Object?>.from(state);
    return _send({
      'cmd': 'save_checkpoint',
      'label': label,
      'state': _sanitizeMap(state),
    });
  }

  /// Restores the last saved checkpoint from `<workDir>/.quds_checkpoint.qck`
  /// and re-renders the UI tree.
  Future<QappIsolatedResponse> restoreCheckpoint() async {
    final resp = await _send({'cmd': 'restore_checkpoint'});
    if (resp.state != null) {
      _lastKnownState = Map<String, Object?>.from(resp.state!);
    }
    return resp;
  }

  /// Returns a live snapshot of capability audit entries (`file:line`) and
  /// active timed/one-time leases for this isolated app.
  Future<QappIsolatedResponse> fetchAuditSnapshot() =>
      _send({'cmd': 'audit_snapshot'});

  /// Grants a dynamic timed (`ttlSeconds`) or use-counted (`maxUses`) lease
  /// for [capability] inside this isolated app.
  Future<QappIsolatedResponse> grantCapabilityLease(
    String capability, {
    int? ttlSeconds,
    int? maxUses,
  }) async {
    final resp = await _send({
      'cmd': 'grant_lease',
      'capability': capability,
      if (ttlSeconds != null) 'ttlSeconds': ttlSeconds,
      if (maxUses != null) 'maxUses': maxUses,
    });
    if (resp.ok) {
      QappAuditHistoryHub.record(
        appId: appId,
        capability: capability,
        action: 'grant_lease',
        allowed: true,
        source: 'player_v2',
        detail: maxUses != null
            ? '1-time ($maxUses uses)'
            : (ttlSeconds != null ? '${ttlSeconds}s TTL' : 'active'),
      );
    }
    return resp;
  }

  /// Revokes a specific lease by [leaseId], or all active leases when [all] is true.
  Future<QappIsolatedResponse> revokeCapabilityLease({
    String? leaseId,
    bool all = false,
  }) async {
    final resp = await _send({
      'cmd': 'revoke_lease',
      if (leaseId != null) 'leaseId': leaseId,
      'all': all,
    });
    if (resp.ok) {
      QappAuditHistoryHub.record(
        appId: appId,
        capability: all ? '*' : (leaseId ?? '*'),
        action: all ? 'revoke_all_leases' : 'revoke_lease',
        allowed: false,
        source: 'player_v2',
        detail: all ? 'all active leases revoked' : 'lease $leaseId revoked',
      );
    }
    return resp;
  }

  /// Gracefully shuts down the `.qapp` by firing remaining teardown lifecycle
  /// events (`paused` → `stopped` → `destroyed(reason)`), releasing the
  /// Isolate, unregistering from [QappProcessRegistry], and notifying any
  /// attached UI host callback.
  Future<void> terminate({
    String reason = 'exit',
    Map<String, Object?>? state,
  }) async {
    if (_disposed) return;
    if (state != null) {
      _lastKnownState = Map<String, Object?>.from(state);
    }
    if (!_crashed && _lifecycleState != QappLifecycleState.destroyed) {
      if (_lifecycleState == QappLifecycleState.resumed) {
        await dispatchLifecycle(
          QappLifecycleState.paused,
          state: state,
          reason: reason,
        );
      }
      if (!_crashed &&
          (_lifecycleState == QappLifecycleState.started ||
              _lifecycleState == QappLifecycleState.paused)) {
        await dispatchLifecycle(
          QappLifecycleState.stopped,
          state: state,
          reason: reason,
        );
      }
      if (!_crashed && _lifecycleState != QappLifecycleState.destroyed) {
        await dispatchLifecycle(
          QappLifecycleState.destroyed,
          state: state,
          reason: reason,
        );
      }
    }
    if (!_terminatedNotified) {
      _terminatedNotified = true;
      try {
        _onTerminated?.call(reason);
      } catch (_) {}
    }
    await _disposeRaw();
  }

  /// Terminates the isolated worker gracefully (firing teardown lifecycle hooks
  /// if not already destroyed) and releases all ports.
  Future<void> dispose() => terminate(reason: 'exit');

  final Map<int, Timer> _pendingTimers = {};

  void _cancelAllTimers() {
    for (final t in _pendingTimers.values) {
      t.cancel();
    }
    _pendingTimers.clear();
  }

  Future<void> _disposeRaw() async {
    if (_disposed) return;
    _disposed = true;
    _cancelAllTimers();
    QappProcessRegistry._unregisterRunner(this);
    try {
      _workerPort.send(const {'cmd': 'dispose'});
    } catch (_) {}
    try {
      _isolate.kill(priority: Isolate.immediate);
    } catch (_) {}
    await _responseSub.cancel();
    await _errorSub.cancel();
    await _exitSub.cancel();
    await _serviceSub.cancel();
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
    if (!_lifecycleController.isClosed) {
      await _lifecycleController.close();
    }
    if (!_permReqController.isClosed) {
      await _permReqController.close();
    }
    if (!QappServiceRegistry.isRunning(instanceId)) {
      await QappHostCapabilityBridge.releaseInstanceResources(instanceId);
    }
  }

  Future<QappIsolatedResponse> _send(
    Map<String, Object?> request, {
    Duration? timeoutOverride,
  }) async {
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

    final limit = timeoutOverride ?? actionTimeout;
    _pendingTimers[id] = Zone.root.createTimer(limit, () {
      _pendingTimers.remove(id);
      final pending = _pending.remove(id);
      if (pending != null && !pending.isCompleted) {
        _markCrashed(
          'App hung for >${limit.inMilliseconds}ms and was terminated safely.',
          timedOut: true,
        );
        pending.complete(
          QappIsolatedResponse(
            ok: false,
            crashed: true,
            timedOut: true,
            error: _crashReason,
          ),
        );
      }
    });

    _workerPort.send({...request, 'id': id});
    try {
      return await completer.future;
    } finally {
      _pendingTimers.remove(id)?.cancel();
    }
  }

  void _onWorkerMessage(dynamic msg) {
    if (msg is! Map<Object?, Object?>) return;
    final hostEvent = msg['hostEvent'];
    if (hostEvent == 'permission_request') {
      final ev = QappPermissionRequestEvent(
        packageId: appId,
        instanceId: instanceId,
        capability: '${msg['capability'] ?? ''}',
        reason: '${msg['reason'] ?? ''}',
      );
      _onPermissionRequested?.call(ev);
      if (!_permReqController.isClosed) {
        _permReqController.add(ev);
      }
      return;
    }
    if (hostEvent == 'service_call') {
      final replyPort = msg['replyPort'];
      final cmd = '${msg['command'] ?? ''}';
      final rawPayload = msg['payload'];
      final payload = <String, Object?>{
        if (rawPayload is Map)
          for (final e in rawPayload.entries) '${e.key}': e.value,
      };
      if (replyPort is SendPort) {
        QappServiceRegistry.callService(instanceId, cmd, payload).then((res) {
          replyPort.send(res);
        }).catchError((Object e) {
          replyPort.send({'ok': false, 'error': '$e'});
        });
      }
      return;
    }
    if (hostEvent == 'capability_call') {
      final replyPort = msg['replyPort'];
      final cap = '${msg['capability'] ?? ''}';
      final act = '${msg['action'] ?? ''}';
      final rawPayload = msg['payload'];
      final payload = <String, Object?>{
        if (rawPayload is Map)
          for (final e in rawPayload.entries) '${e.key}': e.value,
      };
      if (replyPort is SendPort) {
        final allowedCap = !_deniedCapabilities.contains(cap);
        QappAuditHistoryHub.record(
          appId: appId,
          capability: cap,
          action: act,
          allowed: allowedCap,
          source: 'host_bridge',
        );
        QappHostCapabilityBridge.invoke(
          packageId: appId,
          instanceId: instanceId,
          workDirPath: workDirPath,
          deniedCapabilities: _deniedCapabilities,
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
    if (hostEvent == 'kernel_rpc') {
      final replyPort = msg['replyPort'];
      final moduleUri = '${msg['moduleUri'] ?? ''}';
      final member = '${msg['member'] ?? ''}';
      final rawPos = msg['pos'];
      final rawNamed = msg['named'];
      final pos =
          rawPos is List ? List<Object?>.from(rawPos) : const <Object?>[];
      final named = <String, Object?>{
        if (rawNamed is Map)
          for (final e in rawNamed.entries) '${e.key}': e.value,
      };
      if (replyPort is SendPort) {
        final k = _kernel;
        if (k == null) {
          replyPort.send({
            'ok': false,
            'error': 'No QudsKernel attached to this isolated runner.',
          });
          return;
        }
        final allowed = !_deniedCapabilities.contains(moduleUri);
        QappAuditHistoryHub.record(
          appId: appId,
          capability: moduleUri,
          action: member,
          allowed: allowed,
          source: 'kernel_rpc',
        );
        k
            .invokeModuleMember(
          moduleUri,
          member,
          pos,
          named,
          deniedCapabilities: _deniedCapabilities,
        )
            .then((res) {
          replyPort.send({'ok': true, 'value': _sanitizeValue(res)});
        }).catchError((Object e) {
          replyPort.send({'ok': false, 'error': '$e'});
        });
      }
      return;
    }
    final id = msg['id'];
    if (id is! int) return;
    _pendingTimers.remove(id)?.cancel();
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;

    final ok = msg['ok'] == true;
    final rawTree = msg['tree'];
    final rawState = msg['state'];
    final rawPrinted = msg['printed'];
    final rawExtra = msg['extra'];
    completer.complete(
      QappIsolatedResponse(
        ok: ok,
        crashed: msg['crashed'] == true,
        hookInvoked: msg['hookInvoked'] == true,
        error: msg['error'] as String?,
        uiTree: rawTree is Map<Object?, Object?> ? rawTree : null,
        state: rawState is Map
            ? {for (final e in rawState.entries) '${e.key}': e.value}
            : null,
        printedLines:
            rawPrinted is List ? [for (final p in rawPrinted) '$p'] : const [],
        extra: rawExtra is Map
            ? {for (final e in rawExtra.entries) '${e.key}': e.value}
            : const {},
      ),
    );
  }

  void _markCrashed(String reason, {bool timedOut = false}) {
    if (_crashed) return;
    _crashed = true;
    _crashReason = reason;
    _cancelAllTimers();
    final prev = _lifecycleState;
    _lifecycleState = QappLifecycleState.destroyed;
    final ev = QappLifecycleEvent(
      appId: appId,
      state: QappLifecycleState.destroyed,
      previousState: prev,
      reason: timedOut ? 'timeout' : 'crash',
      timestamp: DateTime.now(),
      error: reason,
    );
    _lifecycleHistory.add(ev);
    QappRuntimeLogStore.record(
      appId,
      level: 'error',
      message: '${timedOut ? 'Timeout' : 'Crash'}: $reason',
      workDirPath: workDirPath,
    );
    if (!_lifecycleController.isClosed) {
      _lifecycleController.add(ev);
    }
    QappProcessRegistry._unregisterRunner(this);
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
}

String _lifecycleEventName(QappLifecycleState state) => switch (state) {
      QappLifecycleState.created => 'create',
      QappLifecycleState.started => 'start',
      QappLifecycleState.resumed => 'resume',
      QappLifecycleState.paused => 'pause',
      QappLifecycleState.stopped => 'stop',
      QappLifecycleState.destroyed => 'destroy',
    };

String _lifecycleHookName(QappLifecycleState state) => switch (state) {
      QappLifecycleState.created => 'onCreate',
      QappLifecycleState.started => 'onStart',
      QappLifecycleState.resumed => 'onResume',
      QappLifecycleState.paused => 'onPause',
      QappLifecycleState.stopped => 'onStop',
      QappLifecycleState.destroyed => 'onDestroy',
    };

Map<Object?, Object?> _sanitizeMap(Map<Object?, Object?> src) {
  final out = <Object?, Object?>{};
  for (final e in src.entries) {
    out[e.key] = _sanitizeValue(e.value);
  }
  return out;
}

Object? _sanitizeValue(Object? v) {
  if (v == null || v is num || v is bool || v is String || v is Uint8List) {
    return v;
  }
  if (v is QudsHostHandle) return v.toMap();
  if (v is List) return [for (final x in v) _sanitizeValue(x)];
  if (v is Map) return _sanitizeMap(v);
  return '$v';
}

bool _isSendableValue(Object? v) {
  if (v == null || v is num || v is bool || v is String || v is Uint8List) {
    return true;
  }
  if (v is List) {
    for (var i = 0; i < v.length; i++) {
      if (!_isSendableValue(v[i])) return false;
    }
    return true;
  }
  if (v is Map) {
    for (final e in v.entries) {
      final k = e.key;
      if (k != null && k is! String && k is! num && k is! bool) return false;
      if (!_isSendableValue(e.value)) return false;
    }
    return true;
  }
  return false;
}

/// Returns [v] directly with zero allocations when it is already a pure
/// Isolate-sendable tree; falls back to [_sanitizeValue] otherwise.
Object? _ensureSendable(Object? v) =>
    _isSendableValue(v) ? v : _sanitizeValue(v);

int? _resolveCallableArity(Object? fn) {
  if (fn is QudsUserFunction) return fn.parameters.length;
  if (fn is QudsOverloadSet && fn.overloads.isNotEmpty) {
    return fn.overloads.last.parameters.length;
  }
  if (fn is QudsCallable) return 1;
  return null;
}

/// Disk-backed [QudsWorkDirBackend] strictly jailed inside a single app's
/// working directory (`<workDir>`).
class _IoWorkDirBackend implements QudsWorkDirBackend {
  _IoWorkDirBackend(String rootDirPath)
      : _rootDir = Directory(rootDirPath).absolute {
    if (!_rootDir.existsSync()) {
      _rootDir.createSync(recursive: true);
    }
  }

  final Directory _rootDir;

  @override
  String get rootLabel => _rootDir.path;

  String _resolveSafePath(String raw, {bool allowRoot = false}) {
    final norm = normalizeWorkDirPath(raw, allowRoot: allowRoot);
    final rootPath = _rootDir.path.replaceAll('\\', '/');
    final rootClean = rootPath.endsWith('/')
        ? rootPath.substring(0, rootPath.length - 1)
        : rootPath;
    final full = norm.isEmpty ? rootClean : '$rootClean/$norm';
    final abs = File(full).absolute.path.replaceAll('\\', '/');
    if (abs != rootClean && !abs.startsWith('$rootClean/')) {
      throw ArgumentError('Path "$raw" escapes app workDir sandbox.');
    }
    return full;
  }

  String _relFromFull(String fullPath) {
    final rootClean =
        _rootDir.path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    final norm = fullPath.replaceAll('\\', '/');
    if (norm == rootClean) return '';
    if (norm.startsWith('$rootClean/')) {
      return norm.substring(rootClean.length + 1);
    }
    return norm;
  }

  @override
  List<QudsWorkDirEntry> list(String relativeDir) {
    final dir = Directory(_resolveSafePath(relativeDir, allowRoot: true));
    if (!dir.existsSync()) return const [];
    final out = <QudsWorkDirEntry>[];
    for (final entity in dir.listSync(followLinks: false)) {
      final st = entity.statSync();
      final isDir = st.type == FileSystemEntityType.directory;
      final rel = _relFromFull(entity.path);
      final name = rel.contains('/') ? rel.split('/').last : rel;
      out.add(
        QudsWorkDirEntry(
          name: name,
          path: rel,
          isDir: isDir,
          size: isDir ? 0 : st.size,
          modifiedAtIso: st.modified.toIso8601String(),
        ),
      );
    }
    out.sort((a, b) {
      if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    return out;
  }

  @override
  QudsWorkDirEntry? stat(String relativePath) {
    final full = _resolveSafePath(relativePath, allowRoot: true);
    final st = FileStat.statSync(full);
    if (st.type == FileSystemEntityType.notFound) return null;
    final isDir = st.type == FileSystemEntityType.directory;
    final rel = _relFromFull(full);
    final name =
        rel.isEmpty ? '.' : (rel.contains('/') ? rel.split('/').last : rel);
    return QudsWorkDirEntry(
      name: name,
      path: rel,
      isDir: isDir,
      size: isDir ? 0 : st.size,
      modifiedAtIso: st.modified.toIso8601String(),
    );
  }

  @override
  bool exists(String relativePath) => stat(relativePath) != null;

  @override
  String? readText(String relativePath) {
    final f = File(_resolveSafePath(relativePath));
    if (!f.existsSync()) return null;
    return f.readAsStringSync();
  }

  @override
  bool writeText(String relativePath, String content) {
    final f = File(_resolveSafePath(relativePath));
    if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
    f.writeAsStringSync(content);
    return true;
  }

  @override
  bool appendText(String relativePath, String content) {
    final f = File(_resolveSafePath(relativePath));
    if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
    f.writeAsStringSync(content, mode: FileMode.append);
    return true;
  }

  @override
  List<int>? readBytes(String relativePath) {
    final f = File(_resolveSafePath(relativePath));
    if (!f.existsSync()) return null;
    return f.readAsBytesSync();
  }

  @override
  bool writeBytes(String relativePath, List<int> bytes) {
    final f = File(_resolveSafePath(relativePath));
    if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes);
    return true;
  }

  @override
  bool mkdir(String relativePath) {
    final d = Directory(_resolveSafePath(relativePath));
    d.createSync(recursive: true);
    return true;
  }

  @override
  bool delete(String relativePath) {
    final full = _resolveSafePath(relativePath);
    final st = FileStat.statSync(full);
    if (st.type == FileSystemEntityType.notFound) return false;
    if (st.type == FileSystemEntityType.directory) {
      Directory(full).deleteSync(recursive: true);
    } else {
      File(full).deleteSync();
    }
    return true;
  }

  @override
  bool rename(String oldPath, String newPath) {
    final src = _resolveSafePath(oldPath);
    final dst = _resolveSafePath(newPath);
    final st = FileStat.statSync(src);
    if (st.type == FileSystemEntityType.notFound) return false;
    final dstParent = File(dst).parent;
    if (!dstParent.existsSync()) dstParent.createSync(recursive: true);
    if (st.type == FileSystemEntityType.directory) {
      Directory(src).renameSync(dst);
    } else {
      File(src).renameSync(dst);
    }
    return true;
  }

  @override
  bool copy(String srcPath, String dstPath) {
    final src = File(_resolveSafePath(srcPath));
    if (!src.existsSync()) return false;
    final dst = File(_resolveSafePath(dstPath));
    if (!dst.parent.existsSync()) dst.parent.createSync(recursive: true);
    src.copySync(dst.path);
    return true;
  }
}

QudsHostModule _buildDeniedCapabilityModule(
  String moduleUri,
  String capabilityName,
  List<String> methodNames,
) {
  final b = QudsHostModuleBuilder(moduleUri);
  for (final fn in methodNames) {
    b.function(fn, (_, __, ___) {
      throw StateError(
        'Permission denied: capability "$capabilityName" is disabled for this app by the user.',
      );
    });
  }
  return b.build();
}

/// Attaches disk-backed `quds:storage` (`<workDir>/storage.json`) and sandboxed
/// `quds:workdir` (jailed to `<workDir>`) to [session], enforcing any
/// user-disabled capabilities in [deniedCapabilities] (`storage`, `workdir`, `network`).
void attachPerAppWorkDirModules(
  QudsSession session,
  String workDirPath, {
  Set<String> deniedCapabilities = const {},
}) {
  if (deniedCapabilities.contains('storage')) {
    session.registerHostModule(
      _buildDeniedCapabilityModule('quds:storage', 'storage', const [
        'get',
        'set',
        'has',
        'remove',
        'clear',
        'keys',
        'all',
      ]),
    );
  } else if (workDirPath.trim().isNotEmpty) {
    final storageFile = File('$workDirPath/storage.json');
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

  if (deniedCapabilities.contains('workdir')) {
    session.registerHostModule(
      _buildDeniedCapabilityModule('quds:workdir', 'workdir', const [
        'list',
        'listNames',
        'stat',
        'exists',
        'readText',
        'writeText',
        'appendText',
        'readJson',
        'writeJson',
        'readBytes',
        'writeBytes',
        'mkdir',
        'delete',
        'rename',
        'copy',
        'rootPath',
      ]),
    );
  } else if (workDirPath.trim().isNotEmpty) {
    session.registerHostModule(
      buildQudsWorkDirModule(backend: _IoWorkDirBackend(workDirPath)),
    );
  }

  if (deniedCapabilities.contains('network')) {
    session.registerHostModule(
      _buildDeniedCapabilityModule('quds:http', 'network', const [
        'get',
        'post',
        'put',
        'delete',
        'request',
        'fetch',
      ]),
    );
  }

  if (deniedCapabilities.contains('network.lan')) {
    session.registerHostModule(
      _buildDeniedCapabilityModule('quds:lan', 'network.lan', const [
        'localIps',
        'guessGateway',
        'host',
        'setMeta',
        'scan',
        'rooms',
        'connect',
        'send',
        'broadcast',
        'poll',
        'status',
        'stop',
      ]),
    );
  }
}

Future<void> _qappWorkerEntry(Map<String, Object?> init) async {
  final handshake = init['handshake'] as SendPort;
  final replyTo = init['replyTo'] as SendPort;
  final wsJson = Map<String, Object?>.from(init['workspaceJson'] as Map);
  final workDir = '${init['workDir'] ?? ''}';
  final appId = '${init['appId'] ?? 'quds_app'}';
  final instanceId = '${init['instanceId'] ?? appId}';
  final instanceName = '${init['instanceName'] ?? instanceId}';
  final env = <String, String>{
    if (init['env'] is Map)
      for (final e in (init['env'] as Map).entries)
        '${e.key}': '${e.value ?? ''}',
  };
  final rawDenied = init['deniedCapabilities'];
  final deniedCaps = rawDenied is List
      ? <String>{for (final c in rawDenied) '$c'}
      : <String>{};
  var serviceRunning = init['serviceRunning'] == true;
  final maxSteps = (init['maxSteps'] as int?) ?? 4000000;
  final maxCallDepth = (init['maxCallDepth'] as int?) ?? 128;
  final maxCollectionLength = (init['maxCollectionLength'] as int?) ?? 50000;
  final timeoutMs = (init['timeoutMs'] as int?) ?? 12000;

  final rawKernelSchema = init['kernelSchemaJson'];
  final kernelSchema = rawKernelSchema is Map
      ? QudsKernelSchema.fromJson(
          {for (final e in rawKernelSchema.entries) '${e.key}': e.value},
        )
      : null;

  final inbox = ReceivePort();
  final auditLog = QudsCapabilityAuditLog();
  QudsSession? session;
  try {
    final ws = QudsWorkspace.fromJson(wsJson);
    var workerPolicy = QudsExecutionPolicy.standard(
      maxSteps: maxSteps,
      maxCallDepth: maxCallDepth,
      maxCollectionLength: maxCollectionLength,
      timeout: Duration(milliseconds: timeoutMs),
      auditLog: auditLog,
    );
    if (kernelSchema != null && workerPolicy.allowedLibraries != null) {
      workerPolicy = workerPolicy.copyWith(
        allowedLibraries: {
          ...workerPolicy.allowedLibraries!,
          QudsKernel.reflectionModuleUri,
          for (final m in kernelSchema.modules) m.uri,
        },
      );
    }
    session = QudsSession(policy: workerPolicy);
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
      final lease = auditLog.matchActiveLease(capability, consume: true);
      final allowed = !deniedCaps.contains(capability) || lease != null;
      auditLog.record(
        capability: capability,
        functionName: 'runtime.$action',
        span: SourceSpan(1, 1, 1, file: ws.entryPoint),
        allowed: allowed,
        argsSummary: payload.keys.join(', '),
        leaseId: lease?.id,
      );
      final rp = ReceivePort();
      replyTo.send({
        'hostEvent': 'capability_call',
        'replyPort': rp.sendPort,
        'capability': capability,
        'action': action,
        'payload': _sanitizeMap(payload),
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

    Future<Object?> invokeKernelRpc(
      String moduleUri,
      String member,
      List<Object?> pos,
      Map<String, Object?> named,
    ) async {
      final rp = ReceivePort();
      replyTo.send({
        'hostEvent': 'kernel_rpc',
        'replyPort': rp.sendPort,
        'moduleUri': moduleUri,
        'member': member,
        'pos': [for (final p in pos) _sanitizeValue(p)],
        'named': _sanitizeMap(named),
      });
      try {
        final ans = await rp.first.timeout(
          Duration(milliseconds: timeoutMs),
          onTimeout: () => <String, Object?>{
            'ok': false,
            'error': 'Kernel RPC `$moduleUri::$member` timed out.',
          },
        );
        if (ans is Map) {
          if (ans['ok'] == true) return ans['value'];
          throw StateError('${ans['error'] ?? 'Kernel RPC failed.'}');
        }
        return ans;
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
        packageId: appId,
        instanceId: instanceId,
        instanceName: instanceName,
        platform: Platform.operatingSystem,
        env: env,
        getDeniedCapabilities: () => deniedCaps,
        isServiceRunning: () => serviceRunning,
        onRequestPermission: requestHostPerm,
        onServiceCall: (command, payload) async {
          final rp = ReceivePort();
          replyTo.send({
            'hostEvent': 'service_call',
            'replyPort': rp.sendPort,
            'command': command,
            'payload': _sanitizeMap(payload),
          });
          try {
            final ans = await rp.first.timeout(
              const Duration(seconds: 6),
              onTimeout: () => <String, Object?>{
                'ok': false,
                'error': 'Service IPC call timed out.',
              },
            );
            if (ans is Map) {
              return {for (final e in ans.entries) '${e.key}': e.value};
            }
            return {'ok': true, 'value': ans};
          } finally {
            rp.close();
          }
        },
        onCapabilityInvoke: invokeHostCap,
      ),
    );
    session.registerHostModule(
      buildQudsChannelsModule(
        packageId: appId,
        instanceId: instanceId,
        platform: Platform.operatingSystem,
        workDirPath: workDir,
        getDeniedCapabilities: () => deniedCaps,
        onCapabilityInvoke: invokeHostCap,
        onRequestPermission: requestHostPerm,
        onStorageOp: makeFileSharedPrefsHandler(workDir),
      ),
    );
    if (kernelSchema != null) {
      final reflBuilder = QudsHostModuleBuilder(
        QudsKernel.reflectionModuleUri,
        description:
            'Isolated RPC reflection proxy for kernel `${kernelSchema.kernelId}`.',
      );
      for (final fnName in const [
        'info',
        'id',
        'version',
        'modules',
        'hasModule',
        'capabilities',
        'widgets',
        'hasWidget',
        'hasHandle',
        'releaseHandle',
        'handleCount',
      ]) {
        reflBuilder.function(
          fnName,
          (pos, named, _) => invokeKernelRpc(
            QudsKernel.reflectionModuleUri,
            fnName,
            pos,
            named,
          ),
        );
      }
      session.registerHostModule(reflBuilder.build());
      for (final modSchema in kernelSchema.modules) {
        final mb = QudsHostModuleBuilder(
          modSchema.uri,
          description: modSchema.description,
        );
        for (final doc in modSchema.docs) {
          mb.function(
            doc.name,
            (pos, named, _) => invokeKernelRpc(
              modSchema.uri,
              doc.name,
              pos,
              named,
            ),
            signature: doc.signature,
            documentation: doc.documentation,
            isDecorator: doc.kind == 'decorator',
          );
        }
        session.registerHostModule(mb.build());
      }
    }
    session.setVariable('__quds_work_dir', workDir);
    session.setVariable('__quds_app_id', appId);
    session.setVariable('__quds_instance_id', instanceId);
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
  Map<Object?, Object?> workerState = <String, Object?>{
    '_workDir': workDir,
    '_appId': appId,
  };
  await for (final dynamic raw in inbox) {
    if (raw is! Map<Object?, Object?>) continue;
    final cmd = raw['cmd'];
    if (cmd == 'dispose') {
      await activeSession.dispose();
      inbox.close();
      return;
    }
    if (cmd == 'service_state') {
      serviceRunning = raw['running'] == true;
      continue;
    }
    if (cmd == 'update_permissions') {
      deniedCaps
        ..clear()
        ..addAll([
          if (raw['deniedCapabilities'] is List)
            for (final c in (raw['deniedCapabilities'] as List)) '$c',
        ]);
      attachPerAppWorkDirModules(
        activeSession,
        workDir,
        deniedCapabilities: deniedCaps,
      );
      continue;
    }
    final id = raw['id'] as int? ?? 0;
    try {
      if (cmd == 'lifecycle') {
        final eventName = '${raw['event'] ?? ''}';
        final hookName = '${raw['hook'] ?? ''}';
        final reason = '${raw['reason'] ?? ''}';
        final useWorkerState = raw['useWorkerState'] == true;
        var st = (useWorkerState && workerState.isNotEmpty)
            ? workerState
            : _sanitizeMap(
                (raw['state'] as Map<Object?, Object?>?) ?? const {},
              );
        st['_workDir'] = workDir;
        st['_appId'] = appId;
        st['_lifecycle'] = eventName;

        var hookInvoked = false;
        final printed = <String>[];

        // 1. Named lifecycle hook (onCreate, onStart, onResume, onPause, onStop, onDestroy)
        final specificArity =
            _resolveCallableArity(activeSession.getVariable(hookName));
        if (specificArity != null) {
          hookInvoked = true;
          activeSession.setVariable('__qp_state', st);
          activeSession.setVariable('__qp_reason', reason);
          final callExpr = specificArity <= 0
              ? '$hookName()'
              : (specificArity == 1
                  ? '$hookName(__qp_state)'
                  : '$hookName(__qp_state, __qp_reason)');
          final hookRes = await activeSession.run(
            callExpr,
            file: '__qapp_isolated__#$hookName',
          );
          printed.addAll(hookRes.printedLines);
          if (!hookRes.succeeded) {
            replyTo.send({
              'id': id,
              'ok': false,
              'hookInvoked': true,
              'error': '${hookRes.error}',
              'printed': printed,
            });
            continue;
          }
          final hookVal = await _unwrapAsyncResult(hookRes.value);
          if (hookVal is Map) {
            st = _sanitizeMap(hookVal);
          }
        }

        // 2. Unified onLifecycle(event, state, payload) hook
        final unifiedArity =
            _resolveCallableArity(activeSession.getVariable('onLifecycle'));
        if (unifiedArity != null) {
          hookInvoked = true;
          activeSession.setVariable('__qp_event', eventName);
          activeSession.setVariable('__qp_state', st);
          activeSession.setVariable('__qp_payload', <Object?, Object?>{
            'event': eventName,
            'reason': reason,
            'timestamp': DateTime.now().toIso8601String(),
          });
          final callExpr = unifiedArity <= 1
              ? 'onLifecycle(__qp_event)'
              : (unifiedArity == 2
                  ? 'onLifecycle(__qp_event, __qp_state)'
                  : 'onLifecycle(__qp_event, __qp_state, __qp_payload)');
          final uniRes = await activeSession.run(
            callExpr,
            file: '__qapp_isolated__#onLifecycle',
          );
          printed.addAll(uniRes.printedLines);
          if (!uniRes.succeeded) {
            replyTo.send({
              'id': id,
              'ok': false,
              'hookInvoked': true,
              'error': '${uniRes.error}',
              'printed': printed,
            });
            continue;
          }
          final uniVal = await _unwrapAsyncResult(uniRes.value);
          if (uniVal is Map) {
            st = _sanitizeMap(uniVal);
          }
        }

        st['_workDir'] = workDir;
        st['_appId'] = appId;
        st['_lifecycle'] = eventName;
        workerState = st;
        replyTo.send({
          'id': id,
          'ok': true,
          'hookInvoked': hookInvoked,
          'state': st,
          'printed': printed,
        });
      } else if (cmd == 'get_state') {
        replyTo.send({
          'id': id,
          'ok': true,
          'state': _sanitizeMap(workerState),
        });
      } else if (cmd == 'render') {
        final rawState = raw['state'] as Map<Object?, Object?>?;
        final mergeOnly = raw['mergeOnly'] == true;
        final Map<Object?, Object?> st;
        if (mergeOnly && workerState.isNotEmpty) {
          if (rawState != null) {
            for (final e in rawState.entries) {
              workerState[e.key] = e.value;
            }
          }
          st = workerState;
        } else {
          st = _sanitizeMap(rawState ?? const {});
          workerState = st;
        }
        st['_workDir'] = workDir;
        st['_appId'] = appId;
        activeSession.setVariable('__qp_state', st);
        final r = await activeSession.run(
          'render(__qp_state)',
          file: '__qapp_isolated__#render',
          resetVizQuota: false,
        );
        if (!r.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${r.error}'});
        } else {
          final renVal = await _unwrapAsyncResult(r.value);
          replyTo.send({
            'id': id,
            'ok': true,
            'tree': _ensureSendable(renVal),
            'printed': r.printedLines,
          });
        }
      } else if (cmd == 'action_fast') {
        final action = '${raw['action'] ?? ''}';
        final st = workerState;
        st['_workDir'] = workDir;
        st['_appId'] = appId;
        final rawPay = raw['payload'];
        final payload = rawPay is Map<Object?, Object?>
            ? rawPay
            : <Object?, Object?>{};
        activeSession.setVariable('__qp_action', action);
        activeSession.setVariable('__qp_state', st);
        activeSession.setVariable('__qp_payload', payload);
        final actRes = await activeSession.run(
          'onAction(__qp_action, __qp_state, __qp_payload)',
          file: '__qapp_isolated__#onAction',
          resetVizQuota: false,
        );
        if (!actRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${actRes.error}'});
          continue;
        }
        final actVal = await _unwrapAsyncResult(actRes.value);
        final nextState = actVal is Map<Object?, Object?> ? actVal : st;
        nextState['_workDir'] = workDir;
        nextState['_appId'] = appId;
        final wantPop =
            nextState['_pop'] == true || nextState['_exitApp'] == true;
        final wantMaybePop = nextState['_maybePop'] == true;
        if (wantPop) {
          nextState['_pop'] = false;
          nextState['_exitApp'] = false;
        }
        if (wantMaybePop) {
          nextState['_maybePop'] = false;
        }
        workerState = nextState;
        activeSession.setVariable('__qp_state', nextState);
        final renRes = await activeSession.run(
          'render(__qp_state)',
          file: '__qapp_isolated__#render',
          resetVizQuota: false,
        );
        if (!renRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${renRes.error}'});
          continue;
        }
        final renVal = await _unwrapAsyncResult(renRes.value);
        replyTo.send({
          'id': id,
          'ok': true,
          'tree': _ensureSendable(renVal),
          'extra': {
            'wantPop': wantPop,
            'wantMaybePop': wantMaybePop,
          },
          'printed': [...actRes.printedLines, ...renRes.printedLines],
        });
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
          resetVizQuota: false,
        );
        if (!actRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${actRes.error}'});
          continue;
        }
        final actVal = await _unwrapAsyncResult(actRes.value);
        final nextState = actVal is Map ? _sanitizeMap(actVal) : st;
        nextState['_workDir'] = workDir;
        nextState['_appId'] = appId;
        workerState = nextState;
        activeSession.setVariable('__qp_state', nextState);
        final renRes = await activeSession.run(
          'render(__qp_state)',
          file: '__qapp_isolated__#render',
          resetVizQuota: false,
        );
        if (!renRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${renRes.error}'});
          continue;
        }
        final renVal = await _unwrapAsyncResult(renRes.value);
        replyTo.send({
          'id': id,
          'ok': true,
          'state': nextState,
          'tree': _ensureSendable(renVal),
          'printed': [...actRes.printedLines, ...renRes.printedLines],
        });
      } else if (cmd == 'render_home_widget') {
        final st = _sanitizeMap(
          (raw['state'] as Map<Object?, Object?>?) ?? const {},
        );
        st['_workDir'] = workDir;
        st['_appId'] = appId;
        final wInfo = _sanitizeMap(
          (raw['widgetInfo'] as Map<Object?, Object?>?) ?? const {},
        );
        activeSession.setVariable('__qp_state', st);
        activeSession.setVariable('__qp_winfo', wInfo);
        final r = await activeSession.run(
          'renderHomeWidget(__qp_state, __qp_winfo)',
          file: '__qapp_isolated__#renderHomeWidget',
        );
        if (!r.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${r.error}'});
        } else {
          final renVal = await _unwrapAsyncResult(r.value);
          replyTo.send({
            'id': id,
            'ok': true,
            'tree': _sanitizeValue(renVal),
            'printed': r.printedLines,
          });
        }
      } else if (cmd == 'home_widget_schema') {
        final r = await activeSession.run(
          'homeWidgetConfigSchema()',
          file: '__qapp_isolated__#homeWidgetConfigSchema',
        );
        if (!r.succeeded) {
          replyTo.send({
            'id': id,
            'ok': true,
            'extra': <String, Object?>{},
          });
        } else {
          final val = await _unwrapAsyncResult(r.value);
          replyTo.send({
            'id': id,
            'ok': true,
            'extra': val is Map ? _sanitizeMap(val) : <String, Object?>{},
          });
        }
      } else if (cmd == 'home_widget_action') {
        final st = _sanitizeMap(
          (raw['state'] as Map<Object?, Object?>?) ?? const {},
        );
        st['_workDir'] = workDir;
        st['_appId'] = appId;
        final wInfo = _sanitizeMap(
          (raw['widgetInfo'] as Map<Object?, Object?>?) ?? const {},
        );
        final act = '${raw['action'] ?? ''}';
        final pay = _sanitizeMap(
          (raw['payload'] as Map<Object?, Object?>?) ?? const {},
        );
        activeSession.setVariable('__qp_state', st);
        activeSession.setVariable('__qp_winfo', wInfo);
        activeSession.setVariable('__qp_wact', act);
        activeSession.setVariable('__qp_wpay', pay);
        final actRes = await activeSession.run(
          'onHomeWidgetAction(__qp_state, __qp_winfo, __qp_wact, __qp_wpay)',
          file: '__qapp_isolated__#onHomeWidgetAction',
        );
        if (!actRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${actRes.error}'});
        } else {
          final actVal = await _unwrapAsyncResult(actRes.value);
          final isDirectWidgetTree = actVal is Map &&
              (actVal.containsKey('ui') || actVal.containsKey('type'));
          if (isDirectWidgetTree) {
            replyTo.send({
              'id': id,
              'ok': true,
              'tree': _sanitizeValue(actVal),
              'printed': actRes.printedLines,
            });
          } else {
            if (actVal is Map) {
              activeSession.setVariable('__qp_state', _sanitizeMap(actVal));
            }
            final renRes = await activeSession.run(
              'renderHomeWidget(__qp_state, __qp_winfo)',
              file: '__qapp_isolated__#renderHomeWidget',
            );
            if (!renRes.succeeded) {
              replyTo.send({'id': id, 'ok': false, 'error': '${renRes.error}'});
            } else {
              final renVal = await _unwrapAsyncResult(renRes.value);
              replyTo.send({
                'id': id,
                'ok': true,
                'tree': _sanitizeValue(renVal),
                'printed': [...actRes.printedLines, ...renRes.printedLines],
              });
            }
          }
        }
      } else if (cmd == 'save_checkpoint') {
        final label = '${raw['label'] ?? 'manual'}';
        final st = _sanitizeMap(
          (raw['state'] as Map<Object?, Object?>?) ?? const {},
        );
        final vmBytes = activeSession.saveCheckpoint(label: label);
        final savedAt = DateTime.now().toIso8601String();
        final envelope = jsonEncode({
          'version': 1,
          'label': label,
          'savedAt': savedAt,
          'state': st,
          'vmCheckpoint': base64Encode(vmBytes),
        });
        final dir = Directory(workDir);
        if (!dir.existsSync()) dir.createSync(recursive: true);
        final file = File('$workDir/.quds_checkpoint.qck');
        file.writeAsStringSync(envelope);
        replyTo.send({
          'id': id,
          'ok': true,
          'extra': {
            'label': label,
            'savedAt': savedAt,
            'bytes': envelope.length,
            'vmBytes': vmBytes.length,
            'path': file.path,
          },
        });
      } else if (cmd == 'restore_checkpoint') {
        final file = File('$workDir/.quds_checkpoint.qck');
        if (!file.existsSync()) {
          replyTo.send({
            'id': id,
            'ok': false,
            'error': 'No saved checkpoint found for this app.',
          });
          continue;
        }
        final decoded = jsonDecode(file.readAsStringSync());
        if (decoded is! Map) {
          replyTo.send({
            'id': id,
            'ok': false,
            'error': 'Corrupted checkpoint file.',
          });
          continue;
        }
        final vmB64 = '${decoded['vmCheckpoint'] ?? ''}';
        if (vmB64.isNotEmpty) {
          final vmBytes = Uint8List.fromList(base64Decode(vmB64));
          activeSession.restoreCheckpoint(vmBytes);
        }
        final restoredState = decoded['state'] is Map
            ? _sanitizeMap(decoded['state'] as Map<Object?, Object?>)
            : <Object?, Object?>{};
        restoredState['_workDir'] = workDir;
        restoredState['_appId'] = appId;
        workerState = restoredState;
        activeSession.setVariable('__qp_state', restoredState);
        final renRes = await activeSession.run(
          'render(__qp_state)',
          file: '__qapp_isolated__#render',
        );
        if (!renRes.succeeded) {
          replyTo.send({'id': id, 'ok': false, 'error': '${renRes.error}'});
          continue;
        }
        final renVal = await _unwrapAsyncResult(renRes.value);
        replyTo.send({
          'id': id,
          'ok': true,
          'state': restoredState,
          'tree': _sanitizeValue(renVal),
          'extra': {
            'label': '${decoded['label'] ?? 'manual'}',
            'savedAt': '${decoded['savedAt'] ?? ''}',
          },
        });
      } else if (cmd == 'audit_snapshot') {
        final hasCheckpoint =
            File('$workDir/.quds_checkpoint.qck').existsSync();
        replyTo.send({
          'id': id,
          'ok': true,
          'extra': {
            'totalEntries': auditLog.entries.length,
            'hasCheckpoint': hasCheckpoint,
            'entries': [
              for (final e in auditLog.entries.reversed.take(40)) e.toJson(),
            ],
            'activeLeases': [
              for (final l in auditLog.activeLeases) l.toJson(),
            ],
          },
        });
      } else if (cmd == 'grant_lease') {
        final cap = '${raw['capability'] ?? ''}'.trim();
        final ttlSec = raw['ttlSeconds'] is num
            ? (raw['ttlSeconds'] as num).toInt()
            : null;
        final maxUses =
            raw['maxUses'] is num ? (raw['maxUses'] as num).toInt() : null;
        if (cap.isEmpty) {
          replyTo.send({
            'id': id,
            'ok': false,
            'error': 'Capability name is required for lease.',
          });
          continue;
        }
        final lease = auditLog.grantLease(
          cap,
          ttl:
              (ttlSec != null && ttlSec > 0) ? Duration(seconds: ttlSec) : null,
          maxUses: (maxUses != null && maxUses > 0) ? maxUses : null,
        );
        replyTo.send({
          'id': id,
          'ok': true,
          'extra': {
            'lease': lease.toJson(),
            'activeLeases': [
              for (final l in auditLog.activeLeases) l.toJson(),
            ],
          },
        });
      } else if (cmd == 'revoke_lease') {
        final revokeAll = raw['all'] == true;
        final leaseId = raw['leaseId'] as String?;
        if (revokeAll) {
          auditLog.revokeAll();
        } else if (leaseId != null && leaseId.isNotEmpty) {
          auditLog.revokeLease(leaseId);
        }
        replyTo.send({
          'id': id,
          'ok': true,
          'extra': {
            'revoked': true,
            'activeLeases': [
              for (final l in auditLog.activeLeases) l.toJson(),
            ],
          },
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

Future<Object?> _unwrapAsyncResult(Object? value) async {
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

/// Persistent per-app JSON key-value store jailed strictly inside
/// `<workDirPath>/.quds_shared_prefs.json` for shimmed `shared_preferences`.
QudsShimStorageOp makeFileSharedPrefsHandler(String workDirPath) {
  final file = File('$workDirPath/.quds_shared_prefs.json');

  Map<String, Object?> load() {
    try {
      if (!file.existsSync()) return <String, Object?>{};
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map) {
        return {for (final e in decoded.entries) '${e.key}': e.value};
      }
    } catch (_) {}
    return <String, Object?>{};
  }

  void save(Map<String, Object?> data) {
    try {
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      file.writeAsStringSync(jsonEncode(data));
    } catch (_) {}
  }

  return (String op, Map<String, Object?> args) async {
    final data = load();
    if (op == 'getAll') {
      return {'ok': true, 'values': data};
    }
    if (op == 'get') {
      final k = '${args['key'] ?? ''}';
      return {'ok': true, 'exists': data.containsKey(k), 'value': data[k]};
    }
    if (op == 'setString' ||
        op == 'setInt' ||
        op == 'setBool' ||
        op == 'setDouble') {
      final k = '${args['key'] ?? ''}';
      data[k] = args['value'];
      save(data);
      return {'ok': true, 'key': k};
    }
    if (op == 'remove') {
      final k = '${args['key'] ?? ''}';
      data.remove(k);
      save(data);
      return {'ok': true};
    }
    if (op == 'clear') {
      data.clear();
      save(data);
      return {'ok': true};
    }
    return {'ok': false, 'error': 'Unsupported shared_preferences method: $op'};
  };
}
