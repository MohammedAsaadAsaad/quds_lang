/// Pillar 3 — Capability-Scoped Plugin & Extensions Host Engine.
///
/// 100% pure Dart (zero `dart:io` or Flutter dependencies) — lets any Dart or
/// Flutter host application load, sandbox, hot-reload, and execute third-party
/// `.quds` plugins through typed hook pipelines (`waterfall`, `broadcast`,
/// `firstMatch`) with fault isolation and circuit breakers.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'host_bridge.dart';
import 'module_loader.dart';
import 'policy.dart';
import 'qapp_format.dart';
import 'qpkg_format.dart';
import 'session.dart';
import 'workspace.dart';

/// How a hook invocation aggregates results across subscribed plugins.
enum QudsPluginHookMode {
  /// Passes each plugin's return value as the next plugin's payload input.
  waterfall,

  /// Invokes all subscribed plugins with the same payload and collects results.
  broadcast,

  /// Stops at the first plugin returning a non-null result.
  firstMatch,
}

/// Declarative plugin manifest describing hooks, priority, resource limits,
/// runtime compatibility, and requested host capabilities.
class QudsPluginManifest {
  const QudsPluginManifest({
    required this.id,
    required this.name,
    required this.version,
    this.author = '',
    this.description = '',
    this.entryPoint = 'main.quds',
    required this.hooks,
    this.requestedCapabilities = const [],
    this.priority = 0,
    this.maxSteps = 100000,
    this.timeoutMs = 1500,
    this.compatibility = const QudsRuntimeCompatibility(minRuntime: '1.0.0'),
    this.iconPath,
    this.targetKernel,
    this.minKernelVersion,
  });

  final String id;
  final String name;
  final String version;
  final String author;
  final String description;
  final String entryPoint;

  /// Hook function names exported by this plugin (e.g. `['onPrice', 'onAudit']`).
  final List<String> hooks;

  /// Requested libraries / host capabilities (e.g. `['host:pricing', 'quds:math']`).
  final List<String> requestedCapabilities;

  /// Higher priority runs first in waterfall / firstMatch pipelines.
  final int priority;
  final int maxSteps;
  final int timeoutMs;

  /// Runtime SemVer & bytecode ABI compatibility constraints.
  final QudsRuntimeCompatibility compatibility;

  /// Optional relative icon path inside assets (e.g. `'assets/icon.png'`).
  final String? iconPath;

  /// Optional custom host kernel ID required by this plugin (e.g. `'quds_matlab'`).
  final String? targetKernel;

  /// Optional minimum SemVer version of [targetKernel].
  final String? minKernelVersion;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'version': version,
        'author': author,
        'description': description,
        'entryPoint': entryPoint,
        'hooks': hooks,
        'requestedCapabilities': requestedCapabilities,
        'priority': priority,
        'maxSteps': maxSteps,
        'timeoutMs': timeoutMs,
        'compatibility': compatibility.toJson(),
        if (iconPath != null) 'iconPath': iconPath,
        if (targetKernel != null && targetKernel!.trim().isNotEmpty)
          'targetKernel': targetKernel!.trim(),
        if (minKernelVersion != null && minKernelVersion!.trim().isNotEmpty)
          'minKernelVersion': minKernelVersion!.trim(),
      };

  static QudsPluginManifest fromJson(Map<String, Object?> json) =>
      QudsPluginManifest(
        id: '${json['id'] ?? 'plugin'}',
        name: '${json['name'] ?? 'Plugin'}',
        version: '${json['version'] ?? '1.0.0'}',
        author: '${json['author'] ?? ''}',
        description: '${json['description'] ?? ''}',
        entryPoint: '${json['entryPoint'] ?? 'main.quds'}',
        hooks: [
          for (final h in (json['hooks'] as List? ?? const [])) '$h',
        ],
        requestedCapabilities: [
          for (final c in (json['requestedCapabilities'] as List? ?? const []))
            '$c',
        ],
        priority: (json['priority'] as num?)?.toInt() ?? 0,
        maxSteps: (json['maxSteps'] as num?)?.toInt() ?? 100000,
        timeoutMs: (json['timeoutMs'] as num?)?.toInt() ?? 1500,
        compatibility: json['compatibility'] is Map
            ? QudsRuntimeCompatibility.fromJson(
                Map<String, Object?>.from(json['compatibility'] as Map),
              )
            : const QudsRuntimeCompatibility(minRuntime: '1.0.0'),
        iconPath: json['iconPath'] as String?,
        targetKernel: (json['targetKernel'] is String &&
                (json['targetKernel'] as String).trim().isNotEmpty)
            ? (json['targetKernel'] as String).trim()
            : null,
        minKernelVersion: (json['minKernelVersion'] is String &&
                (json['minKernelVersion'] as String).trim().isNotEmpty)
            ? (json['minKernelVersion'] as String).trim()
            : null,
      );
}

/// Execution record for a single plugin during a hook dispatch.
class QudsPluginInvocationRecord {
  const QudsPluginInvocationRecord({
    required this.pluginId,
    required this.hookName,
    required this.succeeded,
    required this.elapsed,
    this.value,
    this.error,
    this.skippedByCircuitBreaker = false,
    this.circuitTripped = false,
  });

  final String pluginId;
  final String hookName;
  final bool succeeded;
  final Duration elapsed;
  final Object? value;
  final String? error;
  final bool skippedByCircuitBreaker;
  final bool circuitTripped;

  Map<String, Object?> toJson() => {
        'pluginId': pluginId,
        'hookName': hookName,
        'succeeded': succeeded,
        'elapsedMs': elapsed.inMicroseconds / 1000.0,
        if (error != null) 'error': error,
        'skippedByCircuitBreaker': skippedByCircuitBreaker,
        'circuitTripped': circuitTripped,
      };
}

/// Aggregated result returned by [QudsPluginHost.dispatchHook].
class QudsPluginHookResult {
  const QudsPluginHookResult({
    required this.hookName,
    required this.mode,
    required this.finalValue,
    required this.records,
  });

  final String hookName;
  final QudsPluginHookMode mode;
  final Object? finalValue;
  final List<QudsPluginInvocationRecord> records;

  int get succeededCount => records.where((r) => r.succeeded).length;
  int get failedCount =>
      records.where((r) => !r.succeeded && !r.skippedByCircuitBreaker).length;
  List<Object?> get values => [
        for (final r in records)
          if (r.succeeded) r.value,
      ];
}

/// Live runtime telemetry & circuit-breaker state for one installed plugin.
class QudsPluginMetrics {
  int invocations = 0;
  int successes = 0;
  int failures = 0;
  int consecutiveFailures = 0;
  bool circuitOpen = false;
  Duration totalElapsed = Duration.zero;
  String? lastError;

  Map<String, Object?> toJson() => {
        'invocations': invocations,
        'successes': successes,
        'failures': failures,
        'consecutiveFailures': consecutiveFailures,
        'circuitOpen': circuitOpen,
        'totalElapsedMs': totalElapsed.inMicroseconds / 1000.0,
        if (lastError != null) 'lastError': lastError,
      };
}

class _InstalledPlugin {
  _InstalledPlugin({
    required this.manifest,
    required this.grantedCapabilities,
    required this.session,
    this.source,
    this.workspace,
    this.assets = const {},
    this.qpkgInfo,
  });

  QudsPluginManifest manifest;
  final Set<String> grantedCapabilities;
  QudsSession session;
  String? source;
  QudsWorkspace? workspace;
  final Map<String, Uint8List> assets;
  final QpkgDecodeResult? qpkgInfo;
  bool enabled = true;
  bool initialized = false;
  final QudsPluginMetrics metrics = QudsPluginMetrics();
}

/// Sandboxed, fault-isolated Plugin & Extensions Host Engine.
///
/// Supports both raw `.quds` plugins ([installPlugin]) and cryptographically
/// verified `.qpkg` signed universal plugin packages ([loadQpkg]) with
/// capability-based security, atomic zero-downtime hot-swap, embedded asset
/// access, and circuit breakers.
class QudsPluginHost {
  QudsPluginHost({
    this.maxConsecutiveFaults = 3,
    List<Uint8List> trustedPublicKeys = const [],
    this.requireSignedQpkg = false,
  }) : _trustedPublicKeys = [
          for (final k in trustedPublicKeys) Uint8List.fromList(k),
        ];

  /// Consecutive failures before automatically tripping a plugin's circuit breaker.
  final int maxConsecutiveFaults;

  /// When `true`, [loadQpkg] rejects unsigned `.qpkg` packages even when
  /// [trustedPublicKeys] is empty.
  final bool requireSignedQpkg;

  final List<Uint8List> _trustedPublicKeys;
  final QudsSharedCompileCache _compileCache = QudsSharedCompileCache();
  final Map<String, QudsHostModule> _capabilities = {};
  final Map<String, _InstalledPlugin> _plugins = {};

  /// Registers a trusted Ed25519 public key (32 bytes) for verifying signed
  /// `.qpkg` plugins.
  void addTrustedPublicKey(Uint8List publicKey) {
    if (publicKey.length != 32) {
      throw ArgumentError('Ed25519 public key must be exactly 32 bytes.');
    }
    _trustedPublicKeys.add(Uint8List.fromList(publicKey));
  }

  List<Uint8List> get trustedPublicKeys =>
      List.unmodifiable(_trustedPublicKeys);

  /// Registers a host capability module (e.g. `host:pricing`, `host:audit`)
  /// that plugins may access ONLY when both requested and explicitly granted.
  void registerCapability(QudsHostModule module) {
    _capabilities[module.uri] = module;
  }

  List<QudsPluginManifest> get installedPlugins => [
        for (final p in _plugins.values) p.manifest,
      ];

  QudsPluginMetrics? metricsOf(String pluginId) => _plugins[pluginId]?.metrics;

  QpkgDecodeResult? qpkgInfoOf(String pluginId) => _plugins[pluginId]?.qpkgInfo;

  Uint8List? getPluginAsset(String pluginId, String assetPath) =>
      _plugins[pluginId]?.assets[assetPath];

  String? getPluginTextAsset(String pluginId, String assetPath) {
    final bytes = getPluginAsset(pluginId, assetPath);
    return bytes == null ? null : utf8.decode(bytes);
  }

  List<String> listPluginAssets(String pluginId) {
    final assets = _plugins[pluginId]?.assets;
    if (assets == null) return const [];
    return assets.keys.toList()..sort();
  }

  bool isEnabled(String pluginId) => _plugins[pluginId]?.enabled ?? false;

  /// Verifies and loads a signed or unsigned `.qpkg` universal plugin package.
  ///
  /// Verification pipeline:
  /// 1. `QPKG1` container framing + SHA-256 payload integrity
  /// 2. Ed25519 signature authenticity & [trustedPublicKeys] check
  /// 3. Embedded `.qbc` bytecode verification via [QudsBytecodeVerifier]
  /// 4. Capability policy enforcement (when [strictCapabilities] is `true`,
  ///    rejects any plugin requesting capabilities outside [grantedCapabilities])
  /// 5. Atomic hot-swap: if [pluginId] is already installed and [allowHotSwap]
  ///    is `true`, the new version is initialized FIRST; on failure, the old
  ///    plugin remains live uninterrupted!
  Future<QudsRunResult> loadQpkg(
    Uint8List qpkgBytes, {
    Set<String>? grantedCapabilities,
    bool strictCapabilities = false,
    bool allowHotSwap = true,
    QudsRuntimeInfo? enforceRuntime,
  }) async {
    final decoded = QpkgCodec.decode(
      qpkgBytes,
      trustedPublicKeys: _trustedPublicKeys.isEmpty ? null : _trustedPublicKeys,
      requireSignature: requireSignedQpkg || _trustedPublicKeys.isNotEmpty,
      verifyEmbeddedBytecode: true,
    );

    final pkg = decoded.package;
    final manifest = pkg.manifest;

    if (enforceRuntime != null) {
      final compat = manifest.compatibility;
      if (QappCodec.compareSemVer(
            enforceRuntime.runtimeVersion,
            compat.minRuntime,
          ) <
          0) {
        throw QpkgException(
          'QPKG07',
          'Plugin `${manifest.id}` requires Quds Runtime >= ${compat.minRuntime} '
              '(installed: ${enforceRuntime.runtimeVersion}).',
        );
      }
      if (compat.bytecodeAbi > enforceRuntime.bytecodeAbi) {
        throw QpkgException(
          'QPKG07',
          'Plugin `${manifest.id}` bytecode ABI v${compat.bytecodeAbi} is newer than '
              'installed runtime ABI v${enforceRuntime.bytecodeAbi}.',
        );
      }
    }

    if (strictCapabilities) {
      final allowed = grantedCapabilities ?? const <String>{};
      final denied = [
        for (final req in manifest.requestedCapabilities)
          if (!allowed.contains(req)) req,
      ];
      if (denied.isNotEmpty) {
        throw QpkgException(
          'QPKG06',
          'Plugin `${manifest.id}` requested ungranted capabilities: ${denied.join(', ')}.',
        );
      }
    }

    final existing = _plugins[manifest.id];
    if (existing != null && !allowHotSwap) {
      throw StateError(
        'Plugin "${manifest.id}" is already installed and allowHotSwap=false.',
      );
    }

    final effectiveCaps = <String>{
      for (final c in manifest.requestedCapabilities)
        if (grantedCapabilities == null || grantedCapabilities.contains(c)) c,
    };

    final session = _buildScopedSession(manifest, effectiveCaps);
    QudsWorkspace? workspace;
    String? entrySource;
    QudsRunResult initRes;

    if (pkg.bundle.files.length > 1) {
      workspace = QudsWorkspace(
        name: manifest.id,
        entryPoint: manifest.entryPoint,
        files: Map<String, String>.from(pkg.bundle.files),
      );
      session.attachWorkspace(workspace);
      initRes = await session.runProject();
    } else {
      entrySource = pkg.bundle.files[manifest.entryPoint]!;
      initRes = await session.run(
        entrySource,
        file:
            '__qpkg__/${manifest.id}/${manifest.version}/${manifest.entryPoint}',
      );
    }

    // Atomic hot-swap rollback safety: keep previous healthy version running if
    // the newly loaded .qpkg fails initialization!
    if (!initRes.succeeded && existing != null) {
      await session.dispose();
      return initRes;
    }

    final entry = _InstalledPlugin(
      manifest: manifest,
      grantedCapabilities: effectiveCaps,
      session: session,
      source: entrySource,
      workspace: workspace,
      assets: pkg.assets,
      qpkgInfo: decoded,
    );
    entry.initialized = initRes.succeeded;
    if (!initRes.succeeded) {
      entry.metrics.failures++;
      entry.metrics.consecutiveFailures++;
      entry.metrics.lastError = '${initRes.error}';
    }

    _plugins[manifest.id] = entry;
    if (existing != null) {
      await existing.session.dispose();
    }
    return initRes;
  }

  /// Installs a `.quds` plugin (single [source] or multi-file [workspace]) with
  /// strict capability scoping.
  ///
  /// Only capabilities present in BOTH `manifest.requestedCapabilities` AND
  /// [grantedCapabilities] (if provided) are exposed to the plugin's sandbox.
  Future<QudsRunResult> installPlugin(
    QudsPluginManifest manifest, {
    String? source,
    QudsWorkspace? workspace,
    Set<String>? grantedCapabilities,
  }) async {
    if (source == null && workspace == null) {
      throw ArgumentError('Either source or workspace must be provided.');
    }
    await uninstallPlugin(manifest.id);

    final effectiveCaps = <String>{
      for (final c in manifest.requestedCapabilities)
        if (grantedCapabilities == null || grantedCapabilities.contains(c)) c,
    };
    final session = _buildScopedSession(manifest, effectiveCaps);
    if (workspace != null) {
      session.attachWorkspace(QudsWorkspace.fromJson(workspace.toJson()));
    }
    final entry = _InstalledPlugin(
      manifest: manifest,
      grantedCapabilities: effectiveCaps,
      session: session,
      source: source,
      workspace: workspace,
    );

    final initRes = workspace != null
        ? await session.runProject()
        : await session.run(source!, file: manifest.entryPoint);

    entry.initialized = initRes.succeeded;
    if (!initRes.succeeded) {
      entry.metrics.failures++;
      entry.metrics.consecutiveFailures++;
      entry.metrics.lastError = '${initRes.error}';
    }
    _plugins[manifest.id] = entry;
    return initRes;
  }

  /// Hot-reloads a plugin's code without disturbing other plugins.
  Future<QudsRunResult> hotReloadPlugin(
    String pluginId, {
    String? source,
    QudsWorkspace? workspace,
  }) async {
    final existing = _plugins[pluginId];
    if (existing == null) {
      throw StateError('Plugin "$pluginId" is not installed.');
    }
    return installPlugin(
      existing.manifest,
      source: source ?? existing.source,
      workspace: workspace ?? existing.workspace,
      grantedCapabilities: existing.grantedCapabilities,
    );
  }

  void setEnabled(String pluginId, bool enabled) {
    final p = _plugins[pluginId];
    if (p != null) p.enabled = enabled;
  }

  void resetCircuitBreaker(String pluginId) {
    final p = _plugins[pluginId];
    if (p != null) {
      p.metrics.circuitOpen = false;
      p.metrics.consecutiveFailures = 0;
    }
  }

  Future<void> uninstallPlugin(String pluginId) async {
    final removed = _plugins.remove(pluginId);
    if (removed != null) {
      await removed.session.dispose();
    }
  }

  /// Dispatches [hookName] across all enabled plugins subscribed to that hook
  /// (ordered by `manifest.priority` descending).
  Future<QudsPluginHookResult> dispatchHook(
    String hookName,
    Object? payload, {
    QudsPluginHookMode mode = QudsPluginHookMode.waterfall,
  }) async {
    final subscribers = _plugins.values
        .where((p) => p.enabled && p.manifest.hooks.contains(hookName))
        .toList()
      ..sort((a, b) => b.manifest.priority.compareTo(a.manifest.priority));

    var currentValue = payload;
    final records = <QudsPluginInvocationRecord>[];

    for (final plugin in subscribers) {
      final id = plugin.manifest.id;
      if (plugin.metrics.circuitOpen) {
        records.add(QudsPluginInvocationRecord(
          pluginId: id,
          hookName: hookName,
          succeeded: false,
          elapsed: Duration.zero,
          skippedByCircuitBreaker: true,
          error: 'Circuit breaker open after repeated faults.',
        ));
        continue;
      }
      if (!plugin.initialized) {
        records.add(QudsPluginInvocationRecord(
          pluginId: id,
          hookName: hookName,
          succeeded: false,
          elapsed: Duration.zero,
          error: plugin.metrics.lastError ?? 'Plugin failed to initialize.',
        ));
        continue;
      }

      final sw = Stopwatch()..start();
      plugin.metrics.invocations++;
      try {
        final invokeInput =
            mode == QudsPluginHookMode.waterfall ? currentValue : payload;
        plugin.session.setVariable('__hook_payload', invokeInput);
        final res = await plugin.session.run(
          '$hookName(__hook_payload)',
          file: '${plugin.manifest.id}::$hookName',
        );
        sw.stop();
        plugin.metrics.totalElapsed += sw.elapsed;

        if (!res.succeeded) {
          plugin.metrics.failures++;
          plugin.metrics.consecutiveFailures++;
          plugin.metrics.lastError = '${res.error}';
          final tripped =
              plugin.metrics.consecutiveFailures >= maxConsecutiveFaults;
          if (tripped) plugin.metrics.circuitOpen = true;
          records.add(QudsPluginInvocationRecord(
            pluginId: id,
            hookName: hookName,
            succeeded: false,
            elapsed: sw.elapsed,
            error: '${res.error}',
            circuitTripped: tripped,
          ));
          continue;
        }

        plugin.metrics.successes++;
        plugin.metrics.consecutiveFailures = 0;
        records.add(QudsPluginInvocationRecord(
          pluginId: id,
          hookName: hookName,
          succeeded: true,
          elapsed: sw.elapsed,
          value: res.value,
        ));

        if (mode == QudsPluginHookMode.waterfall && res.value != null) {
          currentValue = res.value;
        } else if (mode == QudsPluginHookMode.firstMatch && res.value != null) {
          currentValue = res.value;
          break;
        }
      } catch (e) {
        sw.stop();
        plugin.metrics.failures++;
        plugin.metrics.consecutiveFailures++;
        plugin.metrics.lastError = '$e';
        final tripped =
            plugin.metrics.consecutiveFailures >= maxConsecutiveFaults;
        if (tripped) plugin.metrics.circuitOpen = true;
        records.add(QudsPluginInvocationRecord(
          pluginId: id,
          hookName: hookName,
          succeeded: false,
          elapsed: sw.elapsed,
          error: '$e',
          circuitTripped: tripped,
        ));
      }
    }

    return QudsPluginHookResult(
      hookName: hookName,
      mode: mode,
      finalValue: mode == QudsPluginHookMode.broadcast
          ? [
              for (final r in records)
                if (r.succeeded) r.value
            ]
          : currentValue,
      records: List.unmodifiable(records),
    );
  }

  QudsSession _buildScopedSession(
    QudsPluginManifest manifest,
    Set<String> effectiveCaps,
  ) {
    final allowed = <String>{
      'quds:core',
      'quds:collection',
      'quds:text',
      'quds:json',
      'dart:math',
      'dart:core',
    };
    for (final cap in effectiveCaps) {
      if (cap == 'math') {
        allowed.add('quds:math');
      } else if (cap == 'data') {
        allowed.add('quds:data');
      } else if (cap == 'viz') {
        allowed.add('quds:viz');
      } else {
        allowed.add(cap);
      }
    }

    final policy = QudsExecutionPolicy(
      name: 'plugin:${manifest.id}',
      maxSteps: manifest.maxSteps,
      timeout: Duration(milliseconds: manifest.timeoutMs),
      maxCallDepth: 64,
      maxCollectionLength: 20000,
      maxOutputCount: 32,
      allowedLibraries: allowed,
    );

    final session = QudsSession(
      policy: policy,
      allowTopLevelRebind: true,
      sharedCompileCache: _compileCache,
    );
    for (final cap in effectiveCaps) {
      final mod = _capabilities[cap];
      if (mod != null) {
        session.registerHostModule(mod);
      }
    }
    return session;
  }

  Future<void> dispose() async {
    for (final p in _plugins.values) {
      await p.session.dispose();
    }
    _plugins.clear();
  }
}
