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

import 'codepush_simulator.dart';
import 'engine3d_widget.dart';

const MethodChannel _nativeChannel = MethodChannel('quds.horizon/native');

void main() {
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
  runApp(const QudsHorizon3DApp());
}

class QudsHorizon3DApp extends StatefulWidget {
  const QudsHorizon3DApp({
    super.key,
    this.assetTextLoader,
    this.storageOverride,
  });

  /// Optional override used by tests; defaults to Flutter `rootBundle.loadString`.
  final QudsAssetTextLoader? assetTextLoader;

  /// Optional storage override for tests; on Android uses persistent `QudsFileCodePushStorage`.
  final QudsCodePushStorage? storageOverride;

  @override
  State<QudsHorizon3DApp> createState() => _QudsHorizon3DAppState();
}

class _QudsHorizon3DAppState extends State<QudsHorizon3DApp> {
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
      title: 'أفق القدس 3D',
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
        fontFamily: 'Cairo',
        scaffoldBackgroundColor: const Color(0xFF020617),
      ),
      home: _HorizonGameScreen(
        isArabic: _isArabic,
        assetTextLoader: widget.assetTextLoader,
        storageOverride: widget.storageOverride,
        onToggleLanguage: _toggleLanguage,
        onThemeChanged: _updateTheme,
      ),
    );
  }
}

class _HorizonGameScreen extends StatefulWidget {
  const _HorizonGameScreen({
    required this.isArabic,
    required this.onToggleLanguage,
    required this.onThemeChanged,
    this.assetTextLoader,
    this.storageOverride,
  });

  final bool isArabic;
  final VoidCallback onToggleLanguage;
  final void Function(Color primary, Color accent) onThemeChanged;
  final QudsAssetTextLoader? assetTextLoader;
  final QudsCodePushStorage? storageOverride;

  @override
  State<_HorizonGameScreen> createState() => _HorizonGameScreenState();
}

class _HorizonGameScreenState extends State<_HorizonGameScreen>
    with SingleTickerProviderStateMixin {
  HorizonSimulatedCodePushServer? _server;
  QudsCodePushStorage? _storage;
  QudsCodePushClient? _client;
  HorizonHostBridge? _bridge;
  QudsSession? _session;

  QudsGame3DSceneOutput? _scene;
  HorizonUiSnapshot _ui = const HorizonUiSnapshot();
  QudsCodePushState _otaState = const QudsCodePushState();
  Map<String, String> _activeQudsFiles = const {};

  bool _loading = true;
  bool _muted = false;
  bool _frameBusy = false;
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
  void didUpdateWidget(covariant _HorizonGameScreen oldWidget) {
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
    _session?.dispose();
    super.dispose();
  }

  Future<String> _loadTextureDataUri(String assetPath) async {
    final bd = await rootBundle.load(assetPath);
    final bytes = bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  Future<QudsCodePushStorage> _resolvePersistentStorage() async {
    if (widget.storageOverride != null) return widget.storageOverride!;
    try {
      final dir = await _nativeChannel.invokeMethod<String>('getStorageDir');
      if (dir != null && dir.isNotEmpty) {
        return QudsFileCodePushStorage(dir);
      }
    } catch (_) {
      // Fallback for non-Android platforms (desktop/tests)
    }
    return QudsFileCodePushStorage(
      '${Directory.systemTemp.path}/quds_horizon_3d_codepush',
    );
  }

  void _playSfx(String name) {
    if (_muted) return;
    _nativeChannel.invokeMethod<void>('playSfx', {'name': name}).catchError(
      (_) {},
    );
  }

  void _setBgm(bool enabled) {
    _nativeChannel
        .invokeMethod<void>('setBgm', {'enabled': enabled && !_muted})
        .catchError((_) {});
  }

  Future<void> _initRuntime() async {
    try {
      final textures = <String, String>{
        'road': await _loadTextureDataUri('assets/textures/road_dawn.jpg'),
        'hull': await _loadTextureDataUri('assets/textures/hull_jet.jpg'),
        'magma': await _loadTextureDataUri('assets/textures/magma_lava.jpg'),
        'cyber': await _loadTextureDataUri('assets/textures/cyber_grid.jpg'),
        'armor': await _loadTextureDataUri('assets/textures/obstacle_armor.jpg'),
      };

      final loader = widget.assetTextLoader ?? rootBundle.loadString;
      final server = await HorizonSimulatedCodePushServer.create(loader);
      final storage = await _resolvePersistentStorage();
      final client = QudsCodePushClient(
        appId: 'quds_horizon_3d',
        nativeVersion: '1.0.0',
        deviceId: 'android-arm64-player',
        trustedPublicKey: server.keys.publicKey,
        storage: storage,
        transport: server,
        bundledBaselineQbc: server.baselineBytes,
        preferDelta: true,
      );

      final bridge = HorizonHostBridge(
        textures: textures,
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

      // Boots the persisted A/B CodePush slot if upgraded previously, or baseline v1.0.0!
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
    _stepGameFrame(dt);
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
        _setBgm(!_muted);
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

  Future<String> _pushOtaRelease(HorizonOtaReleaseSpec spec) async {
    final server = _server;
    final client = _client;
    final session = _session;
    final bridge = _bridge;
    if (server == null || client == null || session == null || bridge == null) {
      return 'Runtime not ready';
    }

    setState(() => _otaBusy = true);
    try {
      while (_frameBusy) {
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }

      // 1. Compile real .quds files -> signed .qbc + Ed25519 manifest on server.
      final manifest = await server.publishSpec(spec);

      // 2. Check, download (Delta Patch when available), verify Ed25519 + SHA-256 + Bytecode.
      final sync = await client.checkAndStageUpdate();
      if (!sync.updated) {
        final msg = widget.isArabic
            ? 'تعذّر التحديث: ${sync.message}'
            : 'Sync skipped: ${sync.message}';
        _showToast(msg, const Color(0xFFEA580C));
        return msg;
      }

      // 3. Atomic hot-swap into the live QudsSession & persist confirmed slot on disk!
      bridge.steerDir = 0.0;
      session.clear();
      final boot = await client.bootIntoSession(
        session,
        healthCheck: (r) =>
            r.outputs.whereType<QudsGame3DSceneOutput>().isNotEmpty,
      );
      await _syncActiveFiles();
      final nextState = await client.loadState();

      if (!mounted) return '';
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
        final msg = widget.isArabic
            ? '🛡️ تم اكتشاف انهيار في v${boot.rolledBackFromReleaseId} — حُظر تلقائياً وتم التراجع إلى v${_ui.version}!'
            : '🛡️ Crash in v${boot.rolledBackFromReleaseId} — blacklisted & auto-rolled back to v${_ui.version}!';
        _showToast(msg, const Color(0xFFDC2626));
        return msg;
      }

      HapticFeedback.mediumImpact();
      _playSfx('codepush');
      final deltaTag = sync.usedDelta
          ? (widget.isArabic ? 'عبر Delta Patch ذكي' : 'via Smart Delta Patch')
          : (widget.isArabic ? 'حزمة .qbc موقّعة' : 'Signed .qbc');
      final kb = (manifest.bundleSizeBytes / 1024.0).toStringAsFixed(1);
      final msg = widget.isArabic
          ? '🚀 تم تفعيل وحفظ v${spec.version} دائماً ($deltaTag · $kb KB · Slot ${boot.activeSlot.toUpperCase()})!'
          : '🚀 Activated & persisted v${spec.version} ($deltaTag · $kb KB · Slot ${boot.activeSlot.toUpperCase()})!';
      _showToast(msg, Color(spec.badgeColorHex));
      return msg;
    } finally {
      if (mounted) {
        setState(() => _otaBusy = false);
      }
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
      while (_frameBusy) {
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }
      server.clearActiveRemoteRelease();
      await storage.writeStateJsonAtomic(
          jsonEncode(const QudsCodePushState().toJson()));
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
            ? '↩️ تمت العودة للإصدار الأصلي v1.0.0 (2 مراحل)'
            : '↩️ Restored Baseline v1.0.0 (2 stages)',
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
    // 100% PURE quds:ui renderer — ZERO custom game UI widgets in Dart!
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
          Image.asset('assets/textures/splash_hero.jpg', fit: BoxFit.cover),
          Container(color: const Color(0xCC020617)),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset('assets/textures/hero_icon.jpg',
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
        // 1. Live 60 FPS Textured 3D World rendered from main.quds (quds:engine3d)
        if (_scene != null)
          QudsGame3DCanvas(
            scene: _scene!,
            onPointerEvent: (ptr) {
              _latestPointer = ptr;
            },
          ),

        // 2. 100% Pure quds:ui Intro Screen rendered from hud.quds!
        if (inMenu) renderer.render(context, _ui.introScreen!),

        // 3. 100% Pure quds:ui Top Cockpit HUD rendered from hud.quds!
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

        // 4. 100% Pure quds:ui Hold-to-Steer & Ability Controls rendered from hud.quds!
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

        // 5. 100% Pure quds:ui Game Over Modal rendered from hud.quds!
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

        // 6. Floating CodePush Live Status Toast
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

        // 7. Hot-Swap Busy Overlay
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

// =============================================================================
// LIVE CODEPUSH OTA CONSOLE SHEET
// =============================================================================
class _CodePushConsoleSheet extends StatelessWidget {
  const _CodePushConsoleSheet({
    super.key,
    required this.isArabic,
    required this.activeVersion,
    required this.otaState,
    required this.frameMs,
    required this.telemetryLog,
    required this.onPushSpec,
    required this.onResetBaseline,
  });

  final bool isArabic;
  final String activeVersion;
  final QudsCodePushState otaState;
  final double frameMs;
  final List<String> telemetryLog;
  final Future<void> Function(HorizonOtaReleaseSpec spec) onPushSpec;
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
            for (final spec in horizonOtaCatalog) ...[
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

  final HorizonOtaReleaseSpec spec;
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
