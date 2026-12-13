import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';

import 'platform_storage.dart';

/// Host callback invoked when Quds OTA code calls `host.call("actionName", args)`.
typedef QudsHostActionHandler = FutureOr<Object?> Function(
  Map<String, Object?> args,
);

/// Declarative, minimal configuration for [QudsCodePushController] and
/// [QudsCodePushApp].
class QudsCodePushConfig {
  const QudsCodePushConfig({
    required this.appId,
    this.channel = 'prod',
    this.nativeVersion = '1.0.0',
    this.hostApiVersion = 1,
    this.deviceId = 'default-device',
    this.serverUrl,
    this.trustedPublicKeyBase64,
    this.trustedPublicKeyBytes,
    this.baselineAsset,
    this.baselineBytes,
    this.devSource,
    this.storageDirectory,
    this.checkOnBoot = true,
    this.autoApplyUpdates = false,
    this.initialState = const {},
  });

  final String appId;
  final String channel;
  final String nativeVersion;
  final int hostApiVersion;
  final String deviceId;

  /// Base URL of the `QudsCodePushServer` (optional when running offline or
  /// in local `devSource` mode).
  final Uri? serverUrl;

  /// Base64URL-encoded 32-byte Ed25519 public key pinned in the app.
  final String? trustedPublicKeyBase64;

  /// Raw 32-byte Ed25519 public key (alternative to [trustedPublicKeyBase64]).
  final Uint8List? trustedPublicKeyBytes;

  /// Flutter asset path to the bundled baseline `.qbc` (e.g. `assets/ota/baseline.qbc`).
  final String? baselineAsset;

  /// Direct bytes of the bundled baseline `.qbc` (useful in tests or embedded apps).
  final Uint8List? baselineBytes;

  /// Optional raw `.quds` source for instant local development without signing/server.
  final String? devSource;

  /// Optional custom directory for persistent A/B slots on mobile/desktop.
  final String? storageDirectory;

  /// Automatically checks for OTA updates in the background right after boot.
  final bool checkOnBoot;

  /// When `true`, immediately switches to a newly downloaded & verified update
  /// without waiting for the next launch or user banner click.
  final bool autoApplyUpdates;

  /// Initial state map passed into `render(state)` on first boot.
  final Map<String, Object?> initialState;

  Uint8List resolvePublicKey() {
    if (trustedPublicKeyBytes != null) return trustedPublicKeyBytes!;
    if (trustedPublicKeyBase64 != null && trustedPublicKeyBase64!.isNotEmpty) {
      return decodeBase64UrlStrict(trustedPublicKeyBase64!.trim());
    }
    return Uint8List(32);
  }
}

/// Reactive controller managing OTA lifecycle (A/B boot, background Delta/Range
/// sync, 3-layer verification, automatic ErrorBoundary rollback) and live
/// `quds:ui` Server-Driven UI rendering.
class QudsCodePushController extends ChangeNotifier {
  QudsCodePushController({
    required this.config,
    Map<String, QudsHostActionHandler> hostActions = const {},
    QudsCodePushStorage? storage,
    QudsCodePushTransport? transport,
    this.policy,
    this.kernel,
  })  : _hostActions = Map<String, QudsHostActionHandler>.from(hostActions),
        _customStorage = storage,
        _customTransport = transport,
        _state = Map<String, Object?>.from(config.initialState);

  final QudsCodePushConfig config;
  final Map<String, QudsHostActionHandler> _hostActions;
  final QudsCodePushStorage? _customStorage;
  final QudsCodePushTransport? _customTransport;
  final QudsExecutionPolicy? policy;
  final QudsKernel? kernel;

  final QudsSharedCompileCache _compileCache = QudsSharedCompileCache();

  QudsCodePushClient? _client;
  QudsSession? _session;
  Map<String, Object?> _state;
  Map<Object?, Object?>? _currentTree;

  bool _booting = false;
  bool _ready = false;
  bool _checkingUpdate = false;
  bool _rolledBack = false;
  String _activeSlot = 'baseline';
  String? _activeReleaseId;
  String? _stagedReleaseId;
  String? _rolledBackFromReleaseId;
  String? _lastError;
  String? _toastMessage;
  int _renderGeneration = 0;

  bool get isBooting => _booting;
  bool get isReady => _ready;
  bool get isCheckingUpdate => _checkingUpdate;
  bool get rolledBack => _rolledBack;
  String get activeSlot => _activeSlot;
  String? get activeReleaseId => _activeReleaseId;
  String? get stagedReleaseId => _stagedReleaseId;
  bool get hasStagedUpdate =>
      _stagedReleaseId != null && _stagedReleaseId != _activeReleaseId;
  String? get rolledBackFromReleaseId => _rolledBackFromReleaseId;
  String? get lastError => _lastError;
  String? get toastMessage => _toastMessage;
  int get renderGeneration => _renderGeneration;
  Map<String, Object?> get state => Map.unmodifiable(_state);
  Map<Object?, Object?>? get currentTree => _currentTree;
  QudsCodePushClient? get client => _client;

  /// Registers or overrides a Flutter host action callable from Quds via
  /// `host.call("name", args)`.
  void registerHostAction(String name, QudsHostActionHandler handler) {
    _hostActions[name] = handler;
  }

  void clearToast() {
    if (_toastMessage != null) {
      _toastMessage = null;
      notifyListeners();
    }
  }

  /// Boots the active verified OTA release (or bundled baseline / local dev
  /// source), renders the initial UI tree, and optionally kicks off background
  /// update checking.
  Future<void> start() async {
    if (_booting) return;
    _booting = true;
    _lastError = null;
    notifyListeners();

    try {
      if (config.devSource != null) {
        await reloadDevSource(config.devSource!);
        _booting = false;
        notifyListeners();
        return;
      }

      final baselineBytes = await _loadBaselineBytes();
      final storage = _customStorage ??
          createDefaultCodePushStorage(
            appId: config.appId,
            directoryPath: config.storageDirectory,
          );
      final transport = _customTransport ??
          (config.serverUrl != null
              ? createDefaultCodePushTransport(config.serverUrl!)
              : createDefaultCodePushTransport(Uri.parse('http://localhost')));

      _client = QudsCodePushClient(
        appId: config.appId,
        channel: config.channel,
        nativeVersion: config.nativeVersion,
        hostApiVersion: config.hostApiVersion,
        deviceId: config.deviceId,
        trustedPublicKey: config.resolvePublicKey(),
        storage: storage,
        transport: transport,
        bundledBaselineQbc: baselineBytes,
      );

      await _bootActiveSlot();
    } catch (e) {
      _lastError = '$e';
      _ready = false;
    } finally {
      _booting = false;
      notifyListeners();
    }

    if (config.checkOnBoot &&
        (config.serverUrl != null || _customTransport != null)) {
      unawaited(checkForUpdate());
    }
  }

  /// Instant hot-reload from raw `.quds` source (used in local dev mode).
  Future<void> reloadDevSource(String source) async {
    final nextSession = _createSession();
    final runRes = await nextSession.run(source, file: 'ota/app.quds');
    if (!runRes.succeeded) {
      await nextSession.dispose();
      _lastError = '${runRes.error}';
      notifyListeners();
      return;
    }
    final tree = await _evaluateRender(nextSession, _state);
    final prev = _session;
    _session = nextSession;
    _currentTree = tree;
    _activeSlot = 'dev';
    _activeReleaseId = 'dev-live';
    _ready = true;
    _lastError = null;
    _renderGeneration++;
    notifyListeners();
    await prev?.dispose();
  }

  /// Checks the CodePush server, downloads any staged update (Delta + HTTP
  /// `Range` resumable), and verifies SHA-256 + Ed25519 + Bytecode Verifier.
  Future<QudsCodePushSyncResult?> checkForUpdate() async {
    final c = _client;
    if (c == null || _checkingUpdate) return null;
    _checkingUpdate = true;
    notifyListeners();
    try {
      final res = await c.checkAndStageUpdate();
      if (res.updated && res.releaseId != null) {
        _stagedReleaseId = res.releaseId;
        if (config.autoApplyUpdates) {
          await applyPendingUpdate();
        }
      }
      return res;
    } catch (e) {
      _lastError = '$e';
      return null;
    } finally {
      _checkingUpdate = false;
      notifyListeners();
    }
  }

  /// Hot-switches to the newly staged & verified OTA slot immediately.
  ///
  /// If the new release fails boot OR throws during initial `render(state)`,
  /// automatically rolls back to the last verified healthy release!
  Future<bool> applyPendingUpdate() async {
    if (_client == null) return false;
    await _bootActiveSlot();
    _stagedReleaseId = null;
    notifyListeners();
    return !_rolledBack && _ready;
  }

  /// Dispatches a user interaction (`onTap`, `onChanged`, `onSubmit`) into the
  /// Quds OTA screen's `onAction(action, state, payload)` handler and re-renders.
  Future<void> dispatchAction(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    final s = _session;
    if (s == null || action.isEmpty) return;

    if (action.startsWith('host:')) {
      final hostName = action.substring('host:'.length);
      await _invokeHostAction(hostName, payload);
      return;
    }

    try {
      if (s.workspace.containsKey('onAction')) {
        s.setVariable('__cp_action', action);
        s.setVariable('__cp_state', _toQudsMap(_state));
        s.setVariable('__cp_payload', _toQudsMap(payload));
        final res = await s.run(
          'onAction(__cp_action, __cp_state, __cp_payload)',
          file: '__codepush__#onAction',
        );
        if (!res.succeeded) {
          await _handleRuntimeCrash('onAction("$action") failed: ${res.error}');
          return;
        }
        if (res.value is Map) {
          _state = _fromQudsMap(res.value as Map);
        }
      }

      final nextTree = await _evaluateRender(s, _state);
      _currentTree = nextTree;
      _lastError = null;
      _renderGeneration++;
      notifyListeners();
    } catch (e) {
      await _handleRuntimeCrash('Action "$action" crashed: $e');
    }
  }

  /// Updates a single state key directly (e.g. controlled TextField edits) and
  /// re-renders the current Quds screen.
  Future<void> updateStateKey(String key, Object? value) async {
    _state[key] = value;
    final s = _session;
    if (s == null) return;
    try {
      _currentTree = await _evaluateRender(s, _state);
      _renderGeneration++;
      notifyListeners();
    } catch (e) {
      await _handleRuntimeCrash('State update render crashed: $e');
    }
  }

  /// Called by [QudsDynamicScreen]'s ErrorBoundary if a widget rendering error
  /// occurs for an active OTA release — triggers immediate rollback to the last
  /// healthy slot!
  Future<void> handleWidgetRenderCrash(Object error) async {
    await _handleRuntimeCrash('Flutter render error: $error');
  }

  Future<void> _bootActiveSlot() async {
    final c = _client!;
    final nextSession = _createSession();
    final bootRes = await c.bootIntoSession(
      nextSession,
      autoConfirm: false,
    );

    if (!bootRes.runResult.succeeded) {
      await nextSession.dispose();
      _lastError = '${bootRes.runResult.error}';
      _ready = false;
      notifyListeners();
      return;
    }

    try {
      final tree = await _evaluateRender(nextSession, _state);
      // Initial render succeeded — confirm boot so slot becomes `lastGoodSlot`!
      await c.confirmBoot();
      final prev = _session;
      _session = nextSession;
      _currentTree = tree;
      _activeSlot = bootRes.activeSlot;
      _activeReleaseId = bootRes.releaseId;
      _rolledBack = bootRes.rolledBack;
      _rolledBackFromReleaseId = bootRes.rolledBackFromReleaseId;
      _ready = true;
      _lastError = null;
      _renderGeneration++;
      notifyListeners();
      await prev?.dispose();
    } catch (renderErr) {
      // Newly activated release loaded syntactically but crashed inside render()!
      // Roll back immediately to lastGoodSlot / baseline and re-boot cleanly!
      await nextSession.dispose();
      if (bootRes.activeSlot != 'baseline') {
        final badId = bootRes.releaseId;
        await c.rollbackActiveRelease(
          reason: 'Initial render(state) failed: $renderErr',
        );
        final fallbackSession = _createSession();
        final fallbackBoot = await c.bootIntoSession(
          fallbackSession,
          autoConfirm: true,
        );
        if (fallbackBoot.runResult.succeeded) {
          final safeTree = await _evaluateRender(fallbackSession, _state);
          final prev = _session;
          _session = fallbackSession;
          _currentTree = safeTree;
          _activeSlot = fallbackBoot.activeSlot;
          _activeReleaseId = fallbackBoot.releaseId;
          _rolledBack = true;
          _rolledBackFromReleaseId = badId;
          _ready = true;
          _lastError = 'Auto-rolled back from $badId: $renderErr';
          _renderGeneration++;
          notifyListeners();
          await prev?.dispose();
          return;
        }
        await fallbackSession.dispose();
      }
      _lastError = 'Render failed: $renderErr';
      _ready = false;
      notifyListeners();
    }
  }

  Future<void> _handleRuntimeCrash(String reason) async {
    final c = _client;
    if (c != null && _activeSlot != 'baseline' && _activeSlot != 'dev') {
      final badId = _activeReleaseId;
      await c.rollbackActiveRelease(reason: reason);
      await _bootActiveSlot();
      _rolledBack = true;
      _rolledBackFromReleaseId = badId;
      _lastError = 'Auto-rolled back from $badId: $reason';
      notifyListeners();
      return;
    }
    _lastError = reason;
    notifyListeners();
  }

  Future<Map<Object?, Object?>> _evaluateRender(
    QudsSession session,
    Map<String, Object?> state,
  ) async {
    if (!session.workspace.containsKey('render')) {
      throw StateError(
        'OTA bundle must define `render(state: Map) -> Map:` function.',
      );
    }
    session.setVariable('__cp_state', _toQudsMap(state));
    final res = await session.run(
      'render(__cp_state)',
      file: '__codepush__#render',
    );
    if (!res.succeeded) {
      throw StateError('${res.error}');
    }
    if (res.value is! Map) {
      throw StateError(
        'render(state) must return a UI Map (e.g. ui.page(...)), got ${res.value.runtimeType}.',
      );
    }
    return Map<Object?, Object?>.from(res.value as Map);
  }

  QudsSession _createSession() {
    final basePolicy = policy ??
        QudsExecutionPolicy.standard(
          name: 'codepush:${config.appId}',
          maxSteps: 4000000,
          timeout: const Duration(seconds: 10),
        );
    final effectivePolicy =
        kernel != null ? kernel!.createPolicy(base: basePolicy) : basePolicy;
    final session = QudsSession(
      policy: effectivePolicy,
      sharedCompileCache: _compileCache,
      allowTopLevelRebind: true,
    );
    kernel?.attachToSession(session);
    session.setVariable(
      'host',
      QudsNamespace('host', {
        'call': QudsNativeFunction(
          'host.call',
          (pos, named, ctx) {
            final name =
                pos.isNotEmpty ? '${pos[0]}' : '${named['name'] ?? ''}';
            final rawArgs = pos.length > 1
                ? pos[1]
                : (named['args'] ?? const <Object?, Object?>{});
            final args =
                rawArgs is Map ? _fromQudsMap(rawArgs) : <String, Object?>{};
            return _invokeHostAction(name, args);
          },
        ),
        'toast': QudsNativeFunction(
          'host.toast',
          (pos, named, ctx) {
            _toastMessage =
                pos.isNotEmpty ? '${pos[0]}' : '${named['message'] ?? ''}';
            notifyListeners();
            return true;
          },
          isSync: true,
          usesContext: false,
        ),
      }),
      mutable: false,
    );
    return session;
  }

  Future<Object?> _invokeHostAction(
    String name,
    Map<String, Object?> args,
  ) async {
    final handler = _hostActions[name];
    if (handler == null) return null;
    return await handler(args);
  }

  Future<Uint8List> _loadBaselineBytes() async {
    if (config.baselineBytes != null) return config.baselineBytes!;
    if (config.baselineAsset != null && config.baselineAsset!.isNotEmpty) {
      final data = await rootBundle.load(config.baselineAsset!);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    throw StateError(
      'Either baselineAsset, baselineBytes, or devSource must be configured.',
    );
  }

  static Map<Object?, Object?> _toQudsMap(Map<String, Object?> src) =>
      <Object?, Object?>{
        for (final e in src.entries) e.key: e.value,
      };

  static Map<String, Object?> _fromQudsMap(Map src) => <String, Object?>{
        for (final e in src.entries) '${e.key}': e.value,
      };

  @override
  void dispose() {
    final s = _session;
    _session = null;
    if (s != null) {
      unawaited(s.dispose());
    }
    super.dispose();
  }
}
