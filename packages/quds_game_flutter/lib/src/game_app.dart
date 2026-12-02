import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web_server.dart' show QudsFileCodePushStorage;
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

import 'audio_backend.dart';
import 'camera_controller.dart';
import 'engine3d_widget.dart';

/// Reads a `.quds` source file by relative project path (defaults to `rootBundle.loadString`).
typedef QudsAssetTextLoader = Future<String> Function(String assetPath);

/// Deterministic 32-byte demo publisher seed so signed `.qbc` slots persisted on
/// device storage verify cleanly across full app restarts and reboots.
final Uint8List _defaultPublisherSeed = Uint8List.fromList(const [
  0x51,
  0x75,
  0x64,
  0x73,
  0x48,
  0x6F,
  0x72,
  0x69,
  0x7A,
  0x6F,
  0x6E,
  0x33,
  0x44,
  0x4F,
  0x54,
  0x41,
  0x4B,
  0x65,
  0x79,
  0x50,
  0x75,
  0x62,
  0x32,
  0x30,
  0x32,
  0x36,
  0x56,
  0x32,
  0xAA,
  0xBB,
  0xCC,
  0xDD,
]);

/// Describes a real `.quds` CodePush release folder (e.g. `quds/ota_releases/v1_1_0`).
class QudsGameReleaseSpec {
  const QudsGameReleaseSpec({
    required this.version,
    required this.assetDir,
    required this.titleAr,
    required this.titleEn,
    required this.summaryAr,
    required this.summaryEn,
    required this.highlightsAr,
    required this.levelCount,
    required this.badgeColorHex,
    this.isFaultyDemo = false,
  });

  factory QudsGameReleaseSpec.fromMap(Map<Object?, Object?> raw) {
    final hl = raw['highlightsAr'] is List
        ? [for (final item in raw['highlightsAr'] as List) '$item']
        : const <String>[];
    return QudsGameReleaseSpec(
      version: '${raw['version'] ?? '1.0.0'}',
      assetDir: '${raw['assetDir'] ?? ''}',
      titleAr: '${raw['titleAr'] ?? ''}',
      titleEn: '${raw['titleEn'] ?? ''}',
      summaryAr: '${raw['summaryAr'] ?? ''}',
      summaryEn: '${raw['summaryEn'] ?? ''}',
      highlightsAr: hl,
      levelCount: (raw['levelCount'] as num?)?.toInt() ?? 1,
      badgeColorHex: (raw['badgeColorHex'] as num?)?.toInt() ?? 0xFF06B6D4,
      isFaultyDemo: raw['isFaultyDemo'] == true,
    );
  }

  final String version;
  final String assetDir;
  final String titleAr;
  final String titleEn;
  final String summaryAr;
  final String summaryEn;
  final List<String> highlightsAr;
  final int levelCount;
  final int badgeColorHex;
  final bool isFaultyDemo;
}

/// Snapshot of the latest declarative `quds:ui` screen/HUD trees emitted by `hud.quds`.
class QudsGameUiSnapshot {
  const QudsGameUiSnapshot({
    this.introScreen,
    this.topHud,
    this.bottomControls,
    this.gameOverCard,
    this.theme = const {
      'version': '1.0.0',
      'editionAr': 'الإصدار الأصلي v1.0',
      'editionEn': 'Baseline v1.0',
      'primary': 0xFF06B6D4,
      'accent': 0xFF14B8A6,
      'maxStages': 2,
    },
  });

  final Map<Object?, Object?>? introScreen;
  final Map<Object?, Object?>? topHud;
  final Map<Object?, Object?>? bottomControls;
  final Map<Object?, Object?>? gameOverCard;
  final Map<String, Object?> theme;

  String get version => '${theme['version'] ?? '1.0.0'}';
  int get primaryHex => (theme['primary'] as num?)?.toInt() ?? 0xFF06B6D4;
  int get accentHex => (theme['accent'] as num?)?.toInt() ?? 0xFF14B8A6;
  int get maxStages => (theme['maxStages'] as num?)?.toInt() ?? 2;
}

/// Generic host module (`host:horizon` by default) bridging textures, SFX,
/// haptics, smooth hold-steering, language, and `quds:ui` HUD trees between
/// interpreted `.quds` game files and the Flutter runtime.
class QudsGameHostBridge {
  QudsGameHostBridge({
    required this.textures,
    this.models = const {},
    this.cameraController,
    this.moduleUri = 'host:horizon',
    this.onHaptic,
    this.onSfx,
    this.language = 'ar',
    this.muted = false,
  });

  final Map<String, String> textures;
  final Map<String, String> models;
  final QudsCameraController? cameraController;
  final String moduleUri;
  final void Function(String kind)? onHaptic;
  final void Function(String name)? onSfx;
  String language;
  bool muted;

  String _pendingCommand = '';
  double steerDir = 0.0;
  QudsGameUiSnapshot latestUi = const QudsGameUiSnapshot();

  void enqueueCommand(String cmd) {
    _pendingCommand = cmd;
  }

  QudsHostModule toHostModule() {
    final b = QudsHostModule.builder(
      moduleUri,
      description:
          'Native texture, 3D model (.obj/.glb), camera rig, audio, smooth steering, haptic, and quds:ui bridge for Quds 3D games.',
    );

    b.function('tex', (pos, named, _) {
      final name = '${named['name'] ?? (pos.isNotEmpty ? pos[0] : 'road')}';
      return textures[name] ??
          (textures.isNotEmpty ? textures.values.first : '');
    });

    b.function('model', (pos, named, _) {
      final name = '${named['name'] ?? (pos.isNotEmpty ? pos[0] : '')}';
      return models[name] ?? '';
    });

    b.function(
        'camMode', (pos, named, _) => cameraController?.mode.id ?? 'chase');
    b.function('camZoom', (pos, named, _) => cameraController?.zoom ?? 1.0);
    b.function(
      'camLabel',
      (pos, named, _) => (cameraController?.mode ?? QudsCameraMode.chase)
          .label(isArabic: language != 'en'),
    );

    b.function('pollCommand', (pos, named, _) {
      final cmd = _pendingCommand;
      _pendingCommand = '';
      return cmd;
    });

    b.function('steerDir', (pos, named, _) => steerDir);
    b.function('lang', (pos, named, _) => language);
    b.function('muted', (pos, named, _) => muted);

    b.function('haptic', (pos, named, _) {
      final kind = '${named['kind'] ?? (pos.isNotEmpty ? pos[0] : 'light')}';
      onHaptic?.call(kind);
      return null;
    });

    b.function('sfx', (pos, named, _) {
      if (muted) return null;
      final name = '${named['name'] ?? (pos.isNotEmpty ? pos[0] : '')}';
      if (name.isNotEmpty) onSfx?.call(name);
      return null;
    });

    b.function('publishUi', (pos, named, _) {
      final top = pos.isNotEmpty && pos[0] is Map
          ? Map<Object?, Object?>.from(pos[0] as Map)
          : null;
      final bottom = pos.length > 1 && pos[1] is Map
          ? Map<Object?, Object?>.from(pos[1] as Map)
          : null;
      final over = pos.length > 2 && pos[2] is Map
          ? Map<Object?, Object?>.from(pos[2] as Map)
          : null;
      final rawTheme = pos.length > 3 && pos[3] is Map ? pos[3] as Map : null;
      final intro = pos.length > 4 && pos[4] is Map
          ? Map<Object?, Object?>.from(pos[4] as Map)
          : null;
      final theme = <String, Object?>{
        ...latestUi.theme,
        if (rawTheme != null)
          for (final e in rawTheme.entries) '${e.key}': e.value,
      };
      latestUi = QudsGameUiSnapshot(
        introScreen: intro,
        topHud: top,
        bottomControls: bottom,
        gameOverCard: over,
        theme: theme,
      );
      return null;
    });

    return b.build();
  }
}

/// Real in-process CodePush Server + Transport backed by real `.quds` folders,
/// deterministic Ed25519 `.qbc` signing, and compact Delta patches.
class QudsSimulatedGameCodePushServer implements QudsCodePushTransport {
  QudsSimulatedGameCodePushServer._({
    required this.appId,
    required this.keys,
    required this.loadText,
    required this.catalog,
    required Uint8List baselineBytes,
    required QbcBundle baselineBundle,
  }) : _baselineBytes = baselineBytes {
    _rawBundles['1.0.0'] = baselineBundle;
    _bundles['1.0.0'] = baselineBytes;
  }

  static Future<QudsSimulatedGameCodePushServer> create({
    required String appId,
    required String baselineDir,
    required List<QudsGameReleaseSpec> catalog,
    required QudsAssetTextLoader loadText,
    Uint8List? signingSeed,
  }) async {
    final seed = signingSeed ?? _defaultPublisherSeed;
    final keys = QudsEd25519KeyPair(
      seed: seed,
      publicKey: ed25519PublicKeyFromSeed(seed),
    );
    final baselineFiles = await _loadQudsDirectory(loadText, baselineDir);
    final bundle = QbcBundle.compileFromSources(
      entryPoint: 'main.quds',
      files: baselineFiles,
      metadata: {'name': appId, 'version': '1.0.0'},
    );
    final bytes = QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
    return QudsSimulatedGameCodePushServer._(
      appId: appId,
      keys: keys,
      loadText: loadText,
      catalog: catalog,
      baselineBytes: bytes,
      baselineBundle: bundle,
    );
  }

  static Future<Map<String, String>> _loadQudsDirectory(
    QudsAssetTextLoader loadText,
    String dir,
  ) async {
    final mainSrc = await loadText('$dir/main.quds');
    final hudSrc = await loadText('$dir/hud.quds');
    return {'main.quds': mainSrc, 'hud.quds': hudSrc};
  }

  final String appId;
  final QudsEd25519KeyPair keys;
  final QudsAssetTextLoader loadText;
  final List<QudsGameReleaseSpec> catalog;
  final Uint8List _baselineBytes;

  Uint8List get baselineBytes => _baselineBytes;

  final Map<String, QudsCodePushReleaseManifest> _manifests = {};
  final Map<String, Uint8List> _bundles = {};
  final Map<String, QbcBundle> _rawBundles = {};
  String? _activeReleaseId;
  final List<String> telemetryLog = [];

  Future<QbcBundle?> _ensureRawBundle(String version) async {
    final existing = _rawBundles[version];
    if (existing != null) return existing;
    for (final spec in catalog) {
      if (spec.version == version) {
        final files = await _loadQudsDirectory(loadText, spec.assetDir);
        final bundle = QbcBundle.compileFromSources(
          entryPoint: 'main.quds',
          files: files,
          metadata: {'name': appId, 'version': spec.version},
        );
        _rawBundles[version] = bundle;
        return bundle;
      }
    }
    return null;
  }

  Future<QudsCodePushReleaseManifest> publishSpec(
    QudsGameReleaseSpec spec,
  ) async {
    final files = await _loadQudsDirectory(loadText, spec.assetDir);
    final bundle = QbcBundle.compileFromSources(
      entryPoint: 'main.quds',
      files: files,
      metadata: {'name': appId, 'version': spec.version},
    );
    final bytes = QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
    final manifest = QudsCodePushReleaseManifest(
      appId: appId,
      channel: 'prod',
      releaseId: spec.version,
      version: spec.version,
      minNativeVersion: '1.0.0',
      rolloutPercent: 100,
      activationMode: QudsCodePushActivationMode.immediateHotSwap,
      bundleSha256: qudsSha256Hex(bytes),
      bundleSizeBytes: bytes.length,
      fileHashes: bundle.computeFileHashes(),
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    ).sign(keys.seed);

    _rawBundles[spec.version] = bundle;
    _manifests[spec.version] = manifest;
    _bundles[spec.version] = bytes;
    _activeReleaseId = spec.version;
    return manifest;
  }

  void clearActiveRemoteRelease() {
    _activeReleaseId = null;
  }

  @override
  Future<QudsCodePushCheckResponse> checkUpdate({
    required String appId,
    required String channel,
    required String nativeVersion,
    required int hostApiVersion,
    required String deviceId,
    String? currentReleaseId,
    Set<String> blacklistedReleases = const {},
  }) async {
    final id = _activeReleaseId;
    if (id == null ||
        id == currentReleaseId ||
        blacklistedReleases.contains(id)) {
      return const QudsCodePushCheckResponse(updateAvailable: false);
    }
    final manifest = _manifests[id];
    if (manifest == null) {
      return const QudsCodePushCheckResponse(updateAvailable: false);
    }
    final canDelta = currentReleaseId != null &&
        (currentReleaseId == '1.0.0' ||
            catalog.any((s) => s.version == currentReleaseId));
    return QudsCodePushCheckResponse(
      updateAvailable: true,
      manifest: manifest,
      downloadPath: '/releases/$id.qbc',
      deltaPath: canDelta ? '/delta/$currentReleaseId/$id' : null,
    );
  }

  @override
  Future<Uint8List> downloadReleaseBytes({
    required String appId,
    required String releaseId,
    int rangeStartByte = 0,
  }) async {
    final bytes = _bundles[releaseId];
    if (bytes == null) return Uint8List(0);
    if (rangeStartByte <= 0) return bytes;
    if (rangeStartByte >= bytes.length) return Uint8List(0);
    return Uint8List.sublistView(bytes, rangeStartByte);
  }

  @override
  Future<QudsCodePushDeltaPatch?> downloadDeltaPatch({
    required String appId,
    required String fromReleaseId,
    required String toReleaseId,
  }) async {
    final fromB = await _ensureRawBundle(fromReleaseId);
    final toB = await _ensureRawBundle(toReleaseId);
    if (fromB == null || toB == null) return null;
    return QudsCodePushDeltaPatch.compute(
      fromReleaseId: fromReleaseId,
      toReleaseId: toReleaseId,
      base: fromB,
      target: toB,
    );
  }

  @override
  Future<void> reportBootOutcome({
    required String appId,
    required String channel,
    required String releaseId,
    required String deviceId,
    required bool succeeded,
    String? errorMessage,
  }) async {
    final tag = succeeded ? 'BOOT_OK' : 'ROLLBACK';
    telemetryLog.insert(
      0,
      '[$tag] v$releaseId${errorMessage != null ? ' — $errorMessage' : ''}',
    );
  }
}

/// One-call launcher designed to be invoked directly from a pure `.quds`
/// `lib/main.quds` entry point (`quds build` compiles it cleanly!).
void launchQudsCodePushGame({
  required String appId,
  required String title,
  required String baselineDir,
  required String splashAsset,
  required String iconAsset,
  required Map<String, String> textures,
  required List<QudsGameReleaseSpec> releases,
  Map<String, String> models = const {},
  String hostModuleUri = 'host:horizon',
  String nativeChannelName = 'quds.horizon/native',
  String fontFamily = 'Cairo',
}) {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF020617),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(
    QudsCodePushGameApp(
      appId: appId,
      title: title,
      baselineDir: baselineDir,
      splashAsset: splashAsset,
      iconAsset: iconAsset,
      textureAssets: textures,
      modelAssets: models,
      releases: releases,
      hostModuleUri: hostModuleUri,
      nativeChannelName: nativeChannelName,
      fontFamily: fontFamily,
    ),
  );
}

/// Full-featured Flutter runtime widget that executes pure `.quds` 3D games
/// (`quds:engine3d` + `quds:ui`) with persistent Ed25519 CodePush OTA slots,
/// Delta Patching, Auto-Rollback, and native SFX/BGM audio.
class QudsCodePushGameApp extends StatefulWidget {
  const QudsCodePushGameApp({
    super.key,
    required this.appId,
    required this.title,
    required this.baselineDir,
    required this.splashAsset,
    required this.iconAsset,
    required this.textureAssets,
    required this.releases,
    this.modelAssets = const {},
    this.hostModuleUri = 'host:horizon',
    this.nativeChannelName = 'quds.horizon/native',
    this.fontFamily = 'Cairo',
    this.assetTextLoader,
    this.storageOverride,
    this.audioBackend,
    this.cameraController,
  });

  factory QudsCodePushGameApp.fromConfig({
    Key? key,
    required String appId,
    required String title,
    required String baselineDir,
    required String splashAsset,
    required String iconAsset,
    required Map<Object?, Object?> textures,
    required List<Object?> releases,
    Map<Object?, Object?> models = const {},
    String hostModuleUri = 'host:horizon',
    String nativeChannelName = 'quds.horizon/native',
    String fontFamily = 'Cairo',
    QudsAssetTextLoader? assetTextLoader,
    QudsCodePushStorage? storageOverride,
    QudsCameraController? cameraController,
  }) {
    final texMap = <String, String>{
      for (final e in textures.entries) '${e.key}': '${e.value}',
    };
    final modelMap = <String, String>{
      for (final e in models.entries) '${e.key}': '${e.value}',
    };
    final specs = <QudsGameReleaseSpec>[
      for (final r in releases)
        if (r is QudsGameReleaseSpec)
          r
        else if (r is Map)
          QudsGameReleaseSpec.fromMap(r),
    ];
    return QudsCodePushGameApp(
      key: key,
      appId: appId,
      title: title,
      baselineDir: baselineDir,
      splashAsset: splashAsset,
      iconAsset: iconAsset,
      textureAssets: texMap,
      modelAssets: modelMap,
      releases: specs,
      hostModuleUri: hostModuleUri,
      nativeChannelName: nativeChannelName,
      fontFamily: fontFamily,
      assetTextLoader: assetTextLoader,
      storageOverride: storageOverride,
      cameraController: cameraController,
    );
  }

  final String appId;
  final String title;
  final String baselineDir;
  final String splashAsset;
  final String iconAsset;
  final Map<String, String> textureAssets;
  final Map<String, String> modelAssets;
  final List<QudsGameReleaseSpec> releases;
  final String hostModuleUri;
  final String nativeChannelName;
  final String fontFamily;
  final QudsAssetTextLoader? assetTextLoader;
  final QudsCodePushStorage? storageOverride;
  final QudsAudioBackend? audioBackend;
  final QudsCameraController? cameraController;

  @override
  State<QudsCodePushGameApp> createState() => _QudsCodePushGameAppState();
}

class _QudsCodePushGameAppState extends State<QudsCodePushGameApp> {
  bool _isArabic = true;
  Color _primary = const Color(0xFF06B6D4);
  Color _accent = const Color(0xFF14B8A6);

  void _updateTheme(Color primary, Color accent) {
    if (_primary == primary && _accent == accent) return;
    setState(() {
      _primary = primary;
      _accent = accent;
    });
  }

  void _toggleLanguage() {
    setState(() => _isArabic = !_isArabic);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _primary,
      secondary: _accent,
      brightness: Brightness.dark,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: widget.title,
      locale: _isArabic ? const Locale('ar') : const Locale('en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        fontFamily: widget.fontFamily,
        scaffoldBackgroundColor: const Color(0xFF020617),
      ),
      home: _QudsGameScreen(
        config: widget,
        isArabic: _isArabic,
        onToggleLanguage: _toggleLanguage,
        onThemeChanged: _updateTheme,
      ),
    );
  }
}

class _QudsGameScreen extends StatefulWidget {
  const _QudsGameScreen({
    required this.config,
    required this.isArabic,
    required this.onToggleLanguage,
    required this.onThemeChanged,
  });

  final QudsCodePushGameApp config;
  final bool isArabic;
  final VoidCallback onToggleLanguage;
  final void Function(Color primary, Color accent) onThemeChanged;

  @override
  State<_QudsGameScreen> createState() => _QudsGameScreenState();
}

class _QudsGameScreenState extends State<_QudsGameScreen>
    with SingleTickerProviderStateMixin {
  late final MethodChannel _nativeChannel =
      MethodChannel(widget.config.nativeChannelName);
  late final QudsAudioBackend _audio = widget.config.audioBackend ??
      QudsPlatformAudioBackend(nativeChannel: _nativeChannel);
  late final bool _ownsAudio = widget.config.audioBackend == null;
  late final QudsCameraController _camera =
      widget.config.cameraController ?? QudsCameraController();
  late final bool _ownsCamera = widget.config.cameraController == null;

  QudsSimulatedGameCodePushServer? _server;
  QudsCodePushStorage? _storage;
  QudsCodePushClient? _client;
  QudsGameHostBridge? _bridge;
  QudsSession? _session;

  QudsGame3DSceneOutput? _scene;
  QudsGameUiSnapshot _ui = const QudsGameUiSnapshot();
  QudsCodePushState _otaState = const QudsCodePushState();
  Map<String, String> _activeQudsFiles = const {};

  bool _loading = true;
  bool _muted = false;
  bool _frameBusy = false;
  Future<void>? _activeFrame;
  bool _otaBusy = false;
  String? _bannerMessage;
  Color _bannerColor = const Color(0xFF06B6D4);
  double _frameMs = 0.0;
  String? _bootError;

  late final Ticker _ticker;
  Timer? _toastTimer;
  Duration _lastTick = Duration.zero;
  Map<String, Object?> _latestPointer = const {
    'x': 0.0,
    'y': 0.0,
    'down': false,
    'active': false,
  };

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _initRuntime();
  }

  @override
  void didUpdateWidget(covariant _QudsGameScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isArabic != widget.isArabic) {
      _bridge?.language = widget.isArabic ? 'ar' : 'en';
    }
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _ticker.dispose();
    _setBgm(false);
    if (_ownsAudio) {
      _audio.dispose();
    }
    if (_ownsCamera) {
      _camera.dispose();
    }
    _session?.dispose();
    super.dispose();
  }

  Future<String> _loadTextureDataUri(String assetPath) async {
    final bd = await rootBundle.load(assetPath);
    final bytes = bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
    final mime =
        assetPath.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  Future<QudsCodePushStorage> _resolvePersistentStorage() async {
    if (widget.config.storageOverride != null) {
      return widget.config.storageOverride!;
    }
    try {
      final dir = await _nativeChannel.invokeMethod<String>('getStorageDir');
      if (dir != null && dir.isNotEmpty) {
        return QudsFileCodePushStorage(dir);
      }
    } catch (_) {}
    return QudsFileCodePushStorage(
      '${Directory.systemTemp.path}/${widget.config.appId}_codepush',
    );
  }

  void _playSfx(String name) {
    if (_muted) return;
    _audio.playSfx(name);
  }

  void _setBgm(bool enabled) {
    _audio.setBgm(enabled && !_muted);
  }

  Future<void> _initRuntime() async {
    try {
      final textures = <String, String>{};
      for (final entry in widget.config.textureAssets.entries) {
        textures[entry.key] = await _loadTextureDataUri(entry.value);
      }

      final loader = widget.config.assetTextLoader ?? rootBundle.loadString;
      final models = <String, String>{};
      for (final entry in widget.config.modelAssets.entries) {
        models[entry.key] = await loader(entry.value);
      }

      final server = await QudsSimulatedGameCodePushServer.create(
        appId: widget.config.appId,
        baselineDir: widget.config.baselineDir,
        catalog: widget.config.releases,
        loadText: loader,
      );
      final storage = await _resolvePersistentStorage();
      final client = QudsCodePushClient(
        appId: widget.config.appId,
        nativeVersion: '1.0.0',
        deviceId: 'android-arm64-player',
        trustedPublicKey: server.keys.publicKey,
        storage: storage,
        transport: server,
        bundledBaselineQbc: server.baselineBytes,
        preferDelta: true,
      );

      final bridge = QudsGameHostBridge(
        textures: textures,
        models: models,
        cameraController: _camera,
        moduleUri: widget.config.hostModuleUri,
        language: widget.isArabic ? 'ar' : 'en',
        muted: _muted,
        onHaptic: _triggerHaptic,
        onSfx: _playSfx,
      );

      final session = QudsSession(
        hostModules: [bridge.toHostModule()],
      );

      _server = server;
      _storage = storage;
      _client = client;
      _bridge = bridge;
      _session = session;

      // If the user installed a newer APK over an existing install while on a
      // persisted release (e.g. v1.1.0), keep their upgraded version AND
      // refresh the slot's compiled .qbc so new graphics/fixes apply immediately.
      final preState = await client.loadState();
      if ((preState.activeSlot == 'a' || preState.activeSlot == 'b') &&
          preState.activeReleaseId != null) {
        final match = widget.config.releases
            .where(
                (r) => r.version == preState.activeReleaseId && !r.isFaultyDemo)
            .firstOrNull;
        if (match != null) {
          final existingBytes =
              await storage.readSlotBytes(preState.activeSlot);
          final freshManifest = await server.publishSpec(match);
          final freshBytes = await server.downloadReleaseBytes(
            appId: widget.config.appId,
            releaseId: match.version,
          );
          server.clearActiveRemoteRelease();
          if (existingBytes == null ||
              qudsSha256Hex(existingBytes) != freshManifest.bundleSha256) {
            await storage.writeSlotBytesAtomic(preState.activeSlot, freshBytes);
          }
        }
      }

      final boot = await client.bootIntoSession(
        session,
        healthCheck: (r) =>
            r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
      );
      await _syncActiveFiles();
      final otaState = await client.loadState();

      if (!mounted) return;
      setState(() {
        _scene = boot.runResult.outputs
            .whereType<QudsGame3DSceneOutput>()
            .lastOrNull;
        _ui = bridge.latestUi;
        _otaState = otaState;
        _loading = false;
        if (!boot.runResult.succeeded) {
          _bootError = '${boot.runResult.error}';
        }
      });
      widget.onThemeChanged(Color(_ui.primaryHex), Color(_ui.accentHex));
      if (boot.runResult.audioOutputs.isNotEmpty) {
        _audio.dispatchOutputs(boot.runResult.audioOutputs);
      }
      _setBgm(true);
      _ticker.start();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _bootError = '$err';
      });
    }
  }

  void _triggerHaptic(String kind) {
    switch (kind) {
      case 'heavy':
        HapticFeedback.heavyImpact();
        break;
      case 'medium':
        HapticFeedback.mediumImpact();
        break;
      default:
        HapticFeedback.selectionClick();
        break;
    }
  }

  Future<void> _syncActiveFiles() async {
    final client = _client;
    final storage = _storage;
    final server = _server;
    if (client == null || storage == null || server == null) return;
    final state = await client.loadState();
    Uint8List? bytes;
    if (state.activeSlot == 'a' || state.activeSlot == 'b') {
      bytes = await storage.readSlotBytes(state.activeSlot);
    }
    bytes ??= server.baselineBytes;
    try {
      final decoded =
          QbcCodec.decodeBundle(bytes, verifyEmbeddedBytecode: false);
      _activeQudsFiles = Map<String, String>.from(decoded.bundle.files);
    } catch (_) {
      _activeQudsFiles = const {};
    }
  }

  void _onTick(Duration elapsed) {
    if (_frameBusy || _otaBusy || _session == null) return;
    final rawDt = _lastTick == Duration.zero
        ? (1.0 / 60.0)
        : (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    final dt = rawDt.clamp(0.004, 0.05);
    _activeFrame = _stepGameFrame(dt);
  }

  Future<void> _stepGameFrame(double dt) async {
    final session = _session;
    final bridge = _bridge;
    if (session == null || bridge == null || _frameBusy || _otaBusy) return;

    _frameBusy = true;
    final sw = Stopwatch()..start();
    try {
      final res = await session.updateInteractiveInputs({
        '__quds_pointer': _latestPointer,
        '__quds_anim_t':
            ((session.interactiveInputs['__quds_anim_t'] as num?)?.toDouble() ??
                    0.0) +
                dt,
        '__quds_anim_dt': dt,
        '__quds_anim_frame':
            ((session.interactiveInputs['__quds_anim_frame'] as num?)
                        ?.toInt() ??
                    0) +
                1,
      });
      sw.stop();
      if (!mounted) return;
      if (res.audioOutputs.isNotEmpty) {
        _audio.dispatchOutputs(res.audioOutputs);
      }
      final nextScene =
          res.outputs.whereType<QudsGame3DSceneOutput>().lastOrNull;
      if (nextScene != null) {
        setState(() {
          _scene = nextScene;
          _ui = bridge.latestUi;
          _frameMs = sw.elapsedMicroseconds / 1000.0;
        });
      }
    } catch (_) {
      // Ignore single-frame interruption during hot swap.
    } finally {
      _frameBusy = false;
      _activeFrame = null;
    }
  }

  Future<void> _handleQudsUiAction(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    switch (action) {
      case 'open_codepush':
        _openCodePushConsole();
        return;
      case 'open_code':
        _openQudsSourceViewer();
        return;
      case 'toggle_lang':
        widget.onToggleLanguage();
        return;
      case 'toggle_mute':
        setState(() => _muted = !_muted);
        _bridge?.muted = _muted;
        _audio.muted = _muted;
        _setBgm(!_muted);
        return;
      case 'cycle_cam':
        final next = _camera.cycleMode();
        _triggerHaptic('light');
        _showToast(
          widget.isArabic
              ? '🎥 الكاميرا: ${next.labelAr} — ${next.descAr}'
              : '🎥 Camera: ${next.labelEn} — ${next.descEn}',
          Color(_ui.primaryHex),
        );
        _bridge?.enqueueCommand('cam:${next.id}');
        return;
      case 'open_camera_menu':
        _openCameraSelectorSheet();
        return;
      case 'hold_left':
        _bridge?.steerDir = -1.0;
        return;
      case 'hold_right':
        _bridge?.steerDir = 1.0;
        return;
      case 'release_steer':
        _bridge?.steerDir = 0.0;
        return;
      default:
        _bridge?.enqueueCommand(action);
    }
  }

  void _openCameraSelectorSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => QudsCameraSelectorSheet(
        controller: _camera,
        isArabic: widget.isArabic,
        accentColor: Color(_ui.primaryHex),
        onModeSelected: (mode) {
          _triggerHaptic('light');
          _bridge?.enqueueCommand('cam:${mode.id}');
        },
      ),
    );
  }

  void _showToast(String msg, Color color) {
    if (!mounted) return;
    _toastTimer?.cancel();
    setState(() {
      _bannerMessage = msg;
      _bannerColor = color;
    });
    _toastTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _bannerMessage == msg) {
        setState(() => _bannerMessage = null);
      }
    });
  }

  Future<void> _pushOtaRelease(QudsGameReleaseSpec spec) async {
    final server = _server;
    final client = _client;
    final session = _session;
    final bridge = _bridge;
    if (server == null || client == null || session == null || bridge == null) {
      return;
    }

    setState(() => _otaBusy = true);
    try {
      await _activeFrame;
      final manifest = await server.publishSpec(spec);
      final sync = await client.checkAndStageUpdate();
      if (!sync.updated) {
        _showToast(
          widget.isArabic
              ? 'تعذّر التحديث: ${sync.message}'
              : 'Sync skipped: ${sync.message}',
          const Color(0xFFEA580C),
        );
        return;
      }

      bridge.steerDir = 0.0;
      session.clear();
      final boot = await client.bootIntoSession(
        session,
        healthCheck: (r) =>
            r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
      );
      await _syncActiveFiles();
      final nextState = await client.loadState();

      if (!mounted) return;
      setState(() {
        _scene = boot.runResult.outputs
            .whereType<QudsGame3DSceneOutput>()
            .lastOrNull;
        _ui = bridge.latestUi;
        _otaState = nextState;
      });
      widget.onThemeChanged(Color(_ui.primaryHex), Color(_ui.accentHex));

      if (boot.rolledBack) {
        HapticFeedback.heavyImpact();
        _playSfx('hit');
        _showToast(
          widget.isArabic
              ? '🛡️ تم اكتشاف انهيار في v${boot.rolledBackFromReleaseId} — حُظر تلقائياً وتم التراجع إلى v${_ui.version}!'
              : '🛡️ Crash in v${boot.rolledBackFromReleaseId} — blacklisted & auto-rolled back to v${_ui.version}!',
          const Color(0xFFDC2626),
        );
        return;
      }

      HapticFeedback.mediumImpact();
      _playSfx('codepush');
      final deltaTag = sync.usedDelta
          ? (widget.isArabic ? 'عبر Delta Patch ذكي' : 'via Smart Delta Patch')
          : (widget.isArabic ? 'حزمة .qbc موقّعة' : 'Signed .qbc');
      final kb = (manifest.bundleSizeBytes / 1024.0).toStringAsFixed(1);
      _showToast(
        widget.isArabic
            ? '🚀 تم تفعيل وحفظ v${spec.version} دائماً ($deltaTag · $kb KB · Slot ${boot.activeSlot.toUpperCase()})!'
            : '🚀 Activated & persisted v${spec.version} ($deltaTag · $kb KB · Slot ${boot.activeSlot.toUpperCase()})!',
        Color(spec.badgeColorHex),
      );
    } finally {
      if (mounted) setState(() => _otaBusy = false);
    }
  }

  Future<void> _resetToBaseline() async {
    final server = _server;
    final storage = _storage;
    final session = _session;
    final bridge = _bridge;
    if (server == null ||
        storage == null ||
        session == null ||
        bridge == null) {
      return;
    }
    setState(() => _otaBusy = true);
    try {
      await _activeFrame;
      server.clearActiveRemoteRelease();
      await storage
          .writeStateJsonAtomic(jsonEncode(const QudsCodePushState().toJson()));
      bridge.steerDir = 0.0;
      session.clear();
      final boot = await _client!.bootIntoSession(
        session,
        healthCheck: (r) =>
            r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
      );
      await _syncActiveFiles();
      final nextState = await _client!.loadState();
      if (!mounted) return;
      setState(() {
        _scene = boot.runResult.outputs
            .whereType<QudsGame3DSceneOutput>()
            .lastOrNull;
        _ui = bridge.latestUi;
        _otaState = nextState;
      });
      widget.onThemeChanged(Color(_ui.primaryHex), Color(_ui.accentHex));
      _playSfx('launch');
      _showToast(
        widget.isArabic
            ? '↩️ تمت العودة للإصدار الأصلي v1.0.0'
            : '↩️ Restored Baseline v1.0.0',
        const Color(0xFF06B6D4),
      );
    } finally {
      if (mounted) setState(() => _otaBusy = false);
    }
  }

  void _openCodePushConsole() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF070D1C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) => _CodePushConsoleSheet(
        key: const Key('codepush_console_sheet'),
        isArabic: widget.isArabic,
        activeVersion: _ui.version,
        otaState: _otaState,
        frameMs: _frameMs,
        catalog: widget.config.releases,
        telemetryLog: _server?.telemetryLog ?? const [],
        onPushSpec: (spec) async {
          Navigator.of(sheetCtx).pop();
          await _pushOtaRelease(spec);
        },
        onResetBaseline: () async {
          Navigator.of(sheetCtx).pop();
          await _resetToBaseline();
        },
      ),
    );
  }

  void _openQudsSourceViewer() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF070B16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _LiveQudsSourceSheet(
        isArabic: widget.isArabic,
        version: _ui.version,
        slot: _otaState.activeSlot,
        files: _activeQudsFiles,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final renderer = QudsSduiRenderer(onAction: _handleQudsUiAction);
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFF020617),
        body: _buildBody(context, renderer),
      ),
    );
  }

  Widget _buildBody(BuildContext context, QudsSduiRenderer renderer) {
    if (_loading) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(widget.config.splashAsset, fit: BoxFit.cover),
          Container(color: const Color(0xCC020617)),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset(widget.config.iconAsset,
                      width: 88, height: 88, fit: BoxFit.cover),
                ),
                const SizedBox(height: 18),
                const CircularProgressIndicator(color: Color(0xFF06B6D4)),
                const SizedBox(height: 14),
                Text(
                  widget.isArabic
                      ? 'جارٍ تشغيل محرك قدس 3D واستعادة آخر تحديث محفوظ...'
                      : 'Booting Quds 3D VM & restoring persisted release...',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_bootError != null && _scene == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Boot Error: $_bootError',
              style: const TextStyle(color: Colors.redAccent)),
        ),
      );
    }

    final inMenu = _ui.introScreen != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_scene != null)
          QudsGame3DCanvas(
            scene: _scene!,
            onPointerEvent: (ptr) => _latestPointer = ptr,
          ),
        if (inMenu) renderer.render(context, _ui.introScreen!),
        if (!inMenu && _ui.topHud != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: renderer.render(context, _ui.topHud!),
              ),
            ),
          ),
        if (!inMenu && _ui.bottomControls != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                child: renderer.render(context, _ui.bottomControls!),
              ),
            ),
          ),
        if (!inMenu && _ui.gameOverCard != null)
          Container(
            color: Colors.black.withValues(alpha: 0.68),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: renderer.render(context, _ui.gameOverCard!),
            ),
          ),
        if (_bannerMessage != null)
          Positioned(
            top: inMenu ? 64 : 118,
            left: 16,
            right: 16,
            child: SafeArea(
              bottom: false,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: _bannerColor.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: _bannerColor.withValues(alpha: 0.5),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: Text(
                    _bannerMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (_otaBusy)
          Container(
            color: Colors.black.withValues(alpha: 0.7),
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: const Color(0xFF0B1328),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF06B6D4)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Color(0xFF06B6D4)),
                  const SizedBox(height: 14),
                  Text(
                    widget.isArabic
                        ? 'جارٍ تجميع .quds وتوقيع .qbc وحفظ الـ A/B Slot دائماً...'
                        : 'Compiling .quds, signing .qbc & persisting A/B slot...',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CodePushConsoleSheet extends StatelessWidget {
  const _CodePushConsoleSheet({
    super.key,
    required this.isArabic,
    required this.activeVersion,
    required this.otaState,
    required this.frameMs,
    required this.catalog,
    required this.telemetryLog,
    required this.onPushSpec,
    required this.onResetBaseline,
  });

  final bool isArabic;
  final String activeVersion;
  final QudsCodePushState otaState;
  final double frameMs;
  final List<QudsGameReleaseSpec> catalog;
  final List<String> telemetryLog;
  final Future<void> Function(QudsGameReleaseSpec spec) onPushSpec;
  final Future<void> Function() onResetBaseline;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.55,
      builder: (_, scrollCtrl) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFF06B6D4).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.rocket_launch_rounded,
                      color: Color(0xFF38BDF8), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isArabic
                            ? 'مركز تحديثات Quds CodePush الحي'
                            : 'Quds CodePush Live OTA Center',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        isArabic
                            ? 'تُحفَظ ملفات main.quds و hud.quds الموقّعة على القرص وتبقى بعد إعادة التشغيل!'
                            : 'Signed main.quds & hud.quds bundles persist on device across restarts!',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0E172E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _StatusChip(
                    label: isArabic ? 'الإصدار الحي' : 'Active',
                    value: 'v$activeVersion',
                    color: const Color(0xFF14B8A6),
                  ),
                  _StatusChip(
                    label: 'Slot',
                    value: otaState.activeSlot.toUpperCase(),
                    color: const Color(0xFF38BDF8),
                  ),
                  _StatusChip(
                    label: 'VM',
                    value: '${frameMs.toStringAsFixed(1)} ms',
                    color: const Color(0xFFA855F7),
                  ),
                  const _StatusChip(
                    label: 'Storage',
                    value: 'Disk Persistent ✓',
                    color: Color(0xFF22C55E),
                  ),
                  if (otaState.blacklistedReleases.isNotEmpty)
                    _StatusChip(
                      label: isArabic ? 'محظور' : 'Blacklisted',
                      value: otaState.blacklistedReleases.join(', '),
                      color: const Color(0xFFEF4444),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final spec in catalog) ...[
              _ReleaseCard(
                spec: spec,
                isArabic: isArabic,
                isActive: activeVersion == spec.version,
                isBlacklisted:
                    otaState.blacklistedReleases.contains(spec.version),
                onPush: () => onPushSpec(spec),
              ),
              const SizedBox(height: 12),
            ],
            if (activeVersion != '1.0.0' ||
                otaState.blacklistedReleases.isNotEmpty)
              OutlinedButton.icon(
                key: const Key('reset_baseline_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: onResetBaseline,
                icon: const Icon(Icons.restore_rounded),
                label: Text(
                  isArabic
                      ? 'العودة للإصدار الأصلي v1.0.0 (تصفير الـ Slots والـ Blacklist)'
                      : 'Reset to Baseline v1.0.0 (Clear Slots & Blacklist)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            if (telemetryLog.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                isArabic ? 'سجل Telemetry الحي:' : 'Live Telemetry Log:',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in telemetryLog.take(8))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          line,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: line.contains('[ROLLBACK]')
                                ? const Color(0xFFFCA5A5)
                                : const Color(0xFF86EFAC),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({
    required this.spec,
    required this.isArabic,
    required this.isActive,
    required this.isBlacklisted,
    required this.onPush,
  });

  final QudsGameReleaseSpec spec;
  final bool isArabic;
  final bool isActive;
  final bool isBlacklisted;
  final VoidCallback onPush;

  @override
  Widget build(BuildContext context) {
    final color = Color(spec.badgeColorHex);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF0D162B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isActive ? color : color.withValues(alpha: 0.4),
          width: isActive ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'v${spec.version}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isArabic ? spec.titleAr : spec.titleEn,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
              if (isActive)
                Text(
                  isArabic ? 'نشط الآن ✓' : 'ACTIVE ✓',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isArabic ? spec.summaryAr : spec.summaryEn,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 8),
          for (final h in spec.highlightsAr)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $h',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.white.withValues(alpha: 0.68),
                ),
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: Key('push_${spec.version}'),
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: (isActive || isBlacklisted) ? null : onPush,
              icon: Icon(spec.isFaultyDemo
                  ? Icons.shield_rounded
                  : Icons.system_update_alt_rounded),
              label: Text(
                isBlacklisted
                    ? (isArabic
                        ? 'محظور تلقائياً (أعد التصفير للتجربة مجدداً)'
                        : 'Blacklisted (Reset to test again)')
                    : isActive
                        ? (isArabic ? 'مثبّت ويعمل حياً' : 'Installed & Live')
                        : (isArabic
                            ? 'ادفع ملفات .quds الآن (CodePush)'
                            : 'Push .quds Update Live'),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveQudsSourceSheet extends StatefulWidget {
  const _LiveQudsSourceSheet({
    required this.isArabic,
    required this.version,
    required this.slot,
    required this.files,
  });

  final bool isArabic;
  final String version;
  final String slot;
  final Map<String, String> files;

  @override
  State<_LiveQudsSourceSheet> createState() => _LiveQudsSourceSheetState();
}

class _LiveQudsSourceSheetState extends State<_LiveQudsSourceSheet> {
  String _selectedFile = 'hud.quds';

  @override
  void initState() {
    super.initState();
    if (!widget.files.containsKey(_selectedFile) && widget.files.isNotEmpty) {
      _selectedFile = widget.files.keys.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.files[_selectedFile] ?? '';
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      maxChildSize: 0.94,
      builder: (_, ctrl) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.isArabic
                  ? 'ملفات .quds المفسّرة الحيّة داخل .qbc (v${widget.version} · Slot ${widget.slot.toUpperCase()})'
                  : 'Live Interpreted .quds inside .qbc (v${widget.version} · Slot ${widget.slot.toUpperCase()})',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final name in widget.files.keys)
                  ChoiceChip(
                    label: Text(name),
                    selected: _selectedFile == name,
                    onSelected: (_) => setState(() => _selectedFile = name),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: SingleChildScrollView(
                  controller: ctrl,
                  child: SelectableText(
                    content,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: Color(0xFFBAE6FD),
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
