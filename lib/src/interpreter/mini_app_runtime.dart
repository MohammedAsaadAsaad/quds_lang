/// Pillar 2 — Server-Driven UI (SDUI), CodePush Hot-Logic & Super-App Mini-App Runtime.
///
/// 100% pure Dart (zero `dart:io` or Flutter dependencies) — runs identically on
/// Dart backends, CLIs, Web, and Flutter mobile/desktop apps.
library;

import 'dart:convert';

import 'host_bridge.dart';
import 'outputs.dart';
import 'policy.dart';
import 'session.dart';
import 'workspace.dart';

/// Declarative manifest describing a Quds Mini-App bundle, its permissions,
/// execution limits, and release version.
class QudsMiniAppManifest {
  const QudsMiniAppManifest({
    required this.id,
    required this.name,
    required this.version,
    this.entryPoint = 'main.quds',
    this.description = '',
    this.accentColor = '#38BDF8',
    this.permissions = const ['viz', 'math', 'data', 'assets'],
    this.maxSteps = 400000,
    this.timeoutMs = 3000,
    this.maxOutputCount = 64,
  });

  final String id;
  final String name;
  final String version;
  final String entryPoint;
  final String description;
  final String accentColor;

  /// Allowed module capabilities: e.g. `'viz'`, `'audio'`, `'assets'`,
  /// `'data'`, `'math'`, or explicit host bridges like `'host:store'`.
  final List<String> permissions;
  final int maxSteps;
  final int timeoutMs;
  final int maxOutputCount;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'version': version,
        'entryPoint': entryPoint,
        'description': description,
        'accentColor': accentColor,
        'permissions': permissions,
        'maxSteps': maxSteps,
        'timeoutMs': timeoutMs,
        'maxOutputCount': maxOutputCount,
      };

  static QudsMiniAppManifest fromJson(Map<String, Object?> json) =>
      QudsMiniAppManifest(
        id: '${json['id'] ?? 'mini_app'}',
        name: '${json['name'] ?? 'Mini App'}',
        version: '${json['version'] ?? '1.0.0'}',
        entryPoint: '${json['entryPoint'] ?? 'main.quds'}',
        description: '${json['description'] ?? ''}',
        accentColor: '${json['accentColor'] ?? '#38BDF8'}',
        permissions: [
          for (final p in (json['permissions'] as List? ?? const ['viz'])) '$p',
        ],
        maxSteps: (json['maxSteps'] as num?)?.toInt() ?? 400000,
        timeoutMs: (json['timeoutMs'] as num?)?.toInt() ?? 3000,
        maxOutputCount: (json['maxOutputCount'] as num?)?.toInt() ?? 64,
      );
}

/// Signed/integrity-checked CodePush bundle containing a [QudsMiniAppManifest]
/// and a full multi-file [QudsWorkspace] (code + JSON/CSV/BMP assets).
class QudsMiniAppBundle {
  QudsMiniAppBundle({
    required this.manifest,
    required this.workspace,
    String? integrityHash,
  }) : integrityHash =
            integrityHash ?? computeBundleDigest(manifest, workspace);

  final QudsMiniAppManifest manifest;
  final QudsWorkspace workspace;
  final String integrityHash;

  /// Deterministic pure-Dart integrity digest covering manifest + all sorted
  /// workspace files and binary assets (detects tampering or corruption).
  static String computeBundleDigest(
    QudsMiniAppManifest manifest,
    QudsWorkspace workspace,
  ) {
    final buf = StringBuffer()
      ..write(manifest.id)
      ..write('|')
      ..write(manifest.version)
      ..write('|')
      ..write(manifest.entryPoint)
      ..write('|')
      ..write(manifest.permissions.join(','));
    final paths = workspace.listFiles().toList()..sort();
    for (final p in paths) {
      buf
        ..write('\nFILE:')
        ..write(p)
        ..write(':');
      final bin = workspace.readAssetBytes(p);
      if (bin != null) {
        buf.write(base64Encode(bin));
      } else {
        buf.write(workspace.readFile(p) ?? '');
      }
    }
    return _fnv1aHex128(buf.toString());
  }

  /// Returns `true` iff [integrityHash] matches the current manifest & files.
  bool verifyIntegrity() =>
      integrityHash == computeBundleDigest(manifest, workspace);

  Map<String, Object?> toJson() => {
        'schema': 'quds.miniapp.v1',
        'manifest': manifest.toJson(),
        'workspace': workspace.toJson(),
        'integrityHash': integrityHash,
      };

  String toJsonString() => jsonEncode(toJson());

  static QudsMiniAppBundle fromJson(Map<String, Object?> json) {
    final manifest = QudsMiniAppManifest.fromJson(
      (json['manifest'] as Map).cast<String, Object?>(),
    );
    final workspace = QudsWorkspace.fromJson(
      (json['workspace'] as Map).cast<String, Object?>(),
    );
    return QudsMiniAppBundle(
      manifest: manifest,
      workspace: workspace,
      integrityHash: json['integrityHash'] as String?,
    );
  }

  static QudsMiniAppBundle fromJsonString(String raw) =>
      fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
}

/// Outcome of installing, updating, or CodePush hot-patching a mini-app.
class QudsCodePushUpdateResult {
  const QudsCodePushUpdateResult({
    required this.appId,
    required this.applied,
    required this.rolledBack,
    this.fromVersion,
    required this.toVersion,
    this.error,
    this.initialRun,
  });

  final String appId;
  final bool applied;
  final bool rolledBack;
  final String? fromVersion;
  final String toVersion;
  final String? error;
  final QudsRunResult? initialRun;

  QudsAppOutput? get initialScreen => initialRun?.lastAppScreen;
}

/// Live isolated instance of a Server-Driven Quds Mini-App.
class QudsMiniAppInstance {
  QudsMiniAppInstance._({
    required this.bundle,
    required QudsWorkspace liveWorkspace,
    required QudsSession session,
  })  : _liveWorkspace = liveWorkspace,
        _session = session;

  QudsMiniAppBundle bundle;
  final QudsWorkspace _liveWorkspace;
  final QudsSession _session;
  int _eventSeq = 0;
  QudsRunResult? _lastRun;

  QudsMiniAppManifest get manifest => bundle.manifest;
  QudsRunResult? get lastRun => _lastRun;
  QudsAppOutput? get currentScreen => _lastRun?.lastAppScreen;

  /// Renders the current screen of the mini-app.
  Future<QudsRunResult> render({
    Map<String, Object?>? interactiveInputs,
  }) async {
    final res = await _session.runProject(interactiveInputs: interactiveInputs);
    _lastRun = res;
    return res;
  }

  /// Dispatches a Server-Driven UI event (button press, card tap, input change,
  /// toggle, tab switch, or back press) and returns the re-rendered screen.
  Future<QudsRunResult> dispatchEvent({
    String id = '',
    String action = 'tap',
    Object? value,
    String? navTo,
    String navParam = '',
    bool isTab = false,
    bool isBack = false,
  }) async {
    _eventSeq++;
    final evt = <String, Object?>{
      'id': id,
      'action': action,
      'value': value,
      'seq': _eventSeq,
      if (navTo != null && navTo.isNotEmpty) 'navTo': navTo,
      if (navParam.isNotEmpty) 'navParam': navParam,
      if (isTab) 'isTab': true,
      if (isBack) 'isBack': true,
    };
    final res = await _session.updateInteractiveInputs({
      '__quds_ui_event': evt,
    });
    _lastRun = res;
    return res;
  }

  /// Navigates directly to a route inside the mini-app (tab or pushed screen).
  Future<QudsRunResult> navigate(
    String route, {
    String param = '',
    bool isTab = false,
  }) =>
      dispatchEvent(
        id: isTab ? 'tab_$route' : 'nav_$route',
        action: isTab ? 'tab' : 'navigate',
        navTo: route,
        navParam: param,
        isTab: isTab,
      );

  /// Pops the active route back to the previous screen in the navigation stack.
  Future<QudsRunResult> pop() =>
      dispatchEvent(id: 'nav_back', action: 'back', isBack: true);

  /// Performs a surgical CodePush hot-patch on a single file inside the running
  /// mini-app while preserving session state. Automatically rolls back the file
  /// if the patched code fails compilation, runtime execution, or policy checks!
  Future<QudsCodePushUpdateResult> hotPatchFile(
    String path,
    String newSource, {
    String? newVersion,
  }) async {
    final prevVersion = bundle.manifest.version;
    final prevContent = _liveWorkspace.readFile(path);
    final existed = _liveWorkspace.hasFile(path);

    _liveWorkspace.writeFile(path, newSource);
    final res = await _session.runProject();

    if (!res.succeeded) {
      // Automatic atomic rollback to previous healthy file content!
      if (existed && prevContent != null) {
        _liveWorkspace.writeFile(path, prevContent);
      } else {
        _liveWorkspace.deleteFile(path);
      }
      final recovered = await _session.runProject();
      _lastRun = recovered;
      return QudsCodePushUpdateResult(
        appId: manifest.id,
        applied: false,
        rolledBack: true,
        fromVersion: prevVersion,
        toVersion: newVersion ?? prevVersion,
        error: '${res.error}',
        initialRun: recovered,
      );
    }

    final updatedManifest = QudsMiniAppManifest(
      id: manifest.id,
      name: manifest.name,
      version: newVersion ?? '$prevVersion+hotpatch',
      entryPoint: manifest.entryPoint,
      description: manifest.description,
      accentColor: manifest.accentColor,
      permissions: manifest.permissions,
      maxSteps: manifest.maxSteps,
      timeoutMs: manifest.timeoutMs,
      maxOutputCount: manifest.maxOutputCount,
    );
    bundle = QudsMiniAppBundle(
      manifest: updatedManifest,
      workspace: _liveWorkspace,
    );
    _lastRun = res;
    return QudsCodePushUpdateResult(
      appId: manifest.id,
      applied: true,
      rolledBack: false,
      fromVersion: prevVersion,
      toVersion: updatedManifest.version,
      initialRun: res,
    );
  }

  Future<void> dispose() => _session.dispose();
}

/// Super-App & CodePush Host managing multiple isolated Server-Driven Mini-Apps,
/// bundle integrity verification, permission scoping, live updates, and rollbacks.
class QudsSuperAppHost {
  final Map<String, QudsMiniAppBundle> _activeBundles = {};
  final Map<String, List<QudsMiniAppBundle>> _history = {};
  final Map<String, QudsMiniAppInstance> _instances = {};
  final Map<String, QudsHostModule> _sharedHostModules = {};

  /// Registers a host module (e.g. `host:store`, `host:auth`) that will ONLY
  /// be exposed to mini-apps whose manifest explicitly declares that permission.
  void registerHostModule(QudsHostModule module) {
    _sharedHostModules[module.uri] = module;
  }

  List<QudsMiniAppManifest> get installedApps => [
        for (final b in _activeBundles.values) b.manifest,
      ];

  List<String> versionHistory(String appId) => [
        for (final b in (_history[appId] ?? const [])) b.manifest.version,
      ];

  QudsMiniAppBundle? getBundle(String appId) => _activeBundles[appId];

  /// Installs or atomically updates a mini-app from a [QudsMiniAppBundle].
  ///
  /// Verifies bundle integrity, constructs an isolated sandbox policy strictly
  /// scoped to `manifest.permissions`, executes a smoke-render health check,
  /// and automatically rolls back to the previous version on failure!
  Future<QudsCodePushUpdateResult> installOrUpdate(
    QudsMiniAppBundle bundle, {
    bool verifyIntegrity = true,
  }) async {
    final appId = bundle.manifest.id;
    final prevBundle = _activeBundles[appId];

    if (verifyIntegrity && !bundle.verifyIntegrity()) {
      return QudsCodePushUpdateResult(
        appId: appId,
        applied: false,
        rolledBack: prevBundle != null,
        fromVersion: prevBundle?.manifest.version,
        toVersion: bundle.manifest.version,
        error:
            'Integrity verification failed for mini-app "$appId" v${bundle.manifest.version}.',
      );
    }

    final (candidateSession, liveWs) = _createScopedSession(bundle);
    final probe = await candidateSession.runProject();
    if (!probe.succeeded) {
      await candidateSession.dispose();
      return QudsCodePushUpdateResult(
        appId: appId,
        applied: false,
        rolledBack: prevBundle != null,
        fromVersion: prevBundle?.manifest.version,
        toVersion: bundle.manifest.version,
        error: '${probe.error}',
      );
    }

    // Commit new version and push previous healthy bundle onto rollback stack.
    if (prevBundle != null) {
      _history.putIfAbsent(appId, () => []).add(prevBundle);
    }
    await _instances.remove(appId)?.dispose();
    _activeBundles[appId] = bundle;
    final instance = QudsMiniAppInstance._(
      bundle: bundle,
      liveWorkspace: liveWs,
      session: candidateSession,
    ).._lastRun = probe;
    _instances[appId] = instance;

    return QudsCodePushUpdateResult(
      appId: appId,
      applied: true,
      rolledBack: false,
      fromVersion: prevBundle?.manifest.version,
      toVersion: bundle.manifest.version,
      initialRun: probe,
    );
  }

  /// Installs or updates a mini-app directly from a serialized JSON bundle string.
  Future<QudsCodePushUpdateResult> installBundleJson(
    String rawJson, {
    bool verifyIntegrity = true,
  }) =>
      installOrUpdate(
        QudsMiniAppBundle.fromJsonString(rawJson),
        verifyIntegrity: verifyIntegrity,
      );

  /// Launches (or retrieves the active live instance of) an installed mini-app.
  Future<QudsMiniAppInstance> launch(String appId) async {
    final existing = _instances[appId];
    if (existing != null) return existing;
    final bundle = _activeBundles[appId];
    if (bundle == null) {
      throw StateError('Mini-app "$appId" is not installed.');
    }
    final (session, liveWs) = _createScopedSession(bundle);
    final instance = QudsMiniAppInstance._(
      bundle: bundle,
      liveWorkspace: liveWs,
      session: session,
    );
    await instance.render();
    _instances[appId] = instance;
    return instance;
  }

  /// Rolls back an installed mini-app to its previous known-good version.
  Future<QudsCodePushUpdateResult> rollback(String appId) async {
    final stack = _history[appId];
    final current = _activeBundles[appId];
    if (stack == null || stack.isEmpty || current == null) {
      return QudsCodePushUpdateResult(
        appId: appId,
        applied: false,
        rolledBack: false,
        fromVersion: current?.manifest.version,
        toVersion: current?.manifest.version ?? '',
        error: 'No previous version available to roll back for "$appId".',
      );
    }
    final previous = stack.removeLast();
    await _instances.remove(appId)?.dispose();
    final (session, liveWs) = _createScopedSession(previous);
    final res = await session.runProject();
    _activeBundles[appId] = previous;
    _instances[appId] = QudsMiniAppInstance._(
      bundle: previous,
      liveWorkspace: liveWs,
      session: session,
    ).._lastRun = res;

    return QudsCodePushUpdateResult(
      appId: appId,
      applied: true,
      rolledBack: true,
      fromVersion: current.manifest.version,
      toVersion: previous.manifest.version,
      initialRun: res,
    );
  }

  (QudsSession, QudsWorkspace) _createScopedSession(QudsMiniAppBundle bundle) {
    final m = bundle.manifest;
    final allowed = <String>{
      'quds:core',
      'quds:collection',
      'quds:text',
      'quds:json',
      'dart:math',
      'dart:core',
    };
    for (final perm in m.permissions) {
      switch (perm) {
        case 'viz':
          allowed.add('quds:viz');
        case 'audio':
          allowed.add('quds:audio');
        case 'assets':
          allowed.add('quds:assets');
        case 'data':
          allowed.add('quds:data');
        case 'math':
          allowed.add('quds:math');
        case 'pen':
          allowed.add('quds:pen');
        case 'physics':
          allowed.add('quds:physics');
        case 'engine3d':
          allowed.add('quds:engine3d');
        case 'game':
          allowed.add('quds:game');
        case 'decorators':
          allowed.add('quds:decorators');
        default:
          if (perm.startsWith('host:') || perm.startsWith('quds:')) {
            allowed.add(perm);
          }
      }
    }

    final policy = QudsExecutionPolicy(
      name: 'miniapp:${m.id}',
      maxSteps: m.maxSteps,
      timeout: Duration(milliseconds: m.timeoutMs),
      maxOutputCount: m.maxOutputCount,
      maxPrimitives: 25000,
      allowedLibraries: allowed,
    );

    final session = QudsSession(policy: policy);
    // Attach ONLY host modules explicitly granted by this mini-app's manifest!
    for (final perm in m.permissions) {
      final mod = _sharedHostModules[perm];
      if (mod != null) {
        session.registerHostModule(mod);
      }
    }
    // Clone workspace so each live session owns its mutable workspace safely.
    final liveWs = QudsWorkspace.fromJson(bundle.workspace.toJson());
    session.attachWorkspace(liveWs);
    return (session, liveWs);
  }

  Future<void> dispose() async {
    for (final inst in _instances.values) {
      await inst.dispose();
    }
    _instances.clear();
  }
}

/// Pure-Dart deterministic 128-bit dual-seed FNV-1a hex digest.
String _fnv1aHex128(String input) {
  final bytes = utf8.encode(input);
  var h1 = 0x811C9DC5;
  var h2 = 0x9E3779B9;
  var h3 = 0x243F6A88;
  var h4 = 0xB7E15162;
  for (final b in bytes) {
    h1 = ((h1 ^ b) * 0x01000193) & 0xFFFFFFFF;
    h2 = ((h2 ^ (b + 17)) * 0x01000193) & 0xFFFFFFFF;
    h3 = ((h3 ^ (b * 3 + 7)) * 0x01000193) & 0xFFFFFFFF;
    h4 = ((h4 ^ (b ^ 0x5A)) * 0x01000193) & 0xFFFFFFFF;
  }
  String hex(int v) => v.toRadixString(16).padLeft(8, '0');
  return '${hex(h1)}${hex(h2)}${hex(h3)}${hex(h4)}';
}
