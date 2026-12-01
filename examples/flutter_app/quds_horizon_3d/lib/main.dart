import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

import 'codepush_simulator.dart';
import 'engine3d_widget.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const QudsHorizon3DApp());
}

class QudsHorizon3DApp extends StatefulWidget {
  const QudsHorizon3DApp({super.key});

  @override
  State<QudsHorizon3DApp> createState() => _QudsHorizon3DAppState();
}

class _QudsHorizon3DAppState extends State<QudsHorizon3DApp>
    with SingleTickerProviderStateMixin {
  HorizonSimulatedCodePushServer? _server;
  QudsMemoryCodePushStorage? _storage;
  QudsCodePushClient? _client;
  HorizonHostBridge? _bridge;
  QudsSession? _session;

  QudsGame3DSceneOutput? _scene;
  HorizonUiSnapshot _ui = const HorizonUiSnapshot();
  QudsCodePushState _otaState = const QudsCodePushState();
  Map<String, String> _activeQudsFiles = const {};

  bool _loading = true;
  bool _showTitleOverlay = true;
  bool _isArabic = true;
  bool _frameBusy = false;
  bool _otaBusy = false;
  String? _bannerMessage;
  Color _bannerColor = const Color(0xFF0D9488);
  double _frameMs = 0.0;
  String? _bootError;

  late final Ticker _ticker;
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
  void dispose() {
    _ticker.dispose();
    _session?.dispose();
    super.dispose();
  }

  Future<String> _loadTextureDataUri(String assetPath) async {
    final bd = await rootBundle.load(assetPath);
    final bytes = bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  Future<void> _initRuntime() async {
    try {
      final textures = <String, String>{
        'road': await _loadTextureDataUri('assets/textures/road_dawn.jpg'),
        'hull': await _loadTextureDataUri('assets/textures/hull_jet.jpg'),
        'magma': await _loadTextureDataUri('assets/textures/magma_lava.jpg'),
        'cyber': await _loadTextureDataUri('assets/textures/cyber_grid.jpg'),
      };

      final server =
          await HorizonSimulatedCodePushServer.create(rootBundle.loadString);
      final storage = QudsMemoryCodePushStorage();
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
        language: _isArabic ? 'ar' : 'en',
        onHaptic: _triggerHaptic,
      );

      final session = QudsSession(
        hostModules: [bridge.toHostModule()],
      );

      _server = server;
      _storage = storage;
      _client = client;
      _bridge = bridge;
      _session = session;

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
      // Keep pointer input synced into quds:engine3d before stepping the frame.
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
    if (action == 'open_codepush') {
      _openCodePushConsole();
      return;
    }
    _bridge?.enqueueCommand(action);
  }

  void _showToast(String msg, Color color) {
    if (!mounted) return;
    setState(() {
      _bannerMessage = msg;
      _bannerColor = color;
    });
    Future<void>.delayed(const Duration(seconds: 5), () {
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
      // Wait for any in-flight frame to finish cleanly.
      while (_frameBusy) {
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }

      // 1. Compile real .quds files -> signed .qbc + Ed25519 manifest on server.
      final manifest = await server.publishSpec(spec);

      // 2. Check, download (Delta Patch when available!), verify Ed25519 + SHA-256 + Bytecode.
      final sync = await client.checkAndStageUpdate();
      if (!sync.updated) {
        final msg = _isArabic
            ? 'تعذّر التحديث: ${sync.message}'
            : 'Sync skipped: ${sync.message}';
        _showToast(msg, const Color(0xFFEA580C));
        return msg;
      }

      // 3. Atomic hot-swap into the live QudsSession!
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
        _showTitleOverlay = false;
      });

      if (boot.rolledBack) {
        HapticFeedback.heavyImpact();
        final msg = _isArabic
            ? '🛡️ تم اكتشاف انهيار في v${boot.rolledBackFromReleaseId} — حُظر تلقائياً وتم التراجع إلى v${_ui.version}!'
            : '🛡️ Crash in v${boot.rolledBackFromReleaseId} — blacklisted & auto-rolled back to v${_ui.version}!';
        _showToast(msg, const Color(0xFFDC2626));
        return msg;
      }

      HapticFeedback.mediumImpact();
      final deltaTag = sync.usedDelta
          ? (_isArabic ? 'عبر Delta Patch ذكي' : 'via Smart Delta Patch')
          : (_isArabic ? 'حزمة .qbc موقّعة' : 'Signed .qbc');
      final kb = (manifest.bundleSizeBytes / 1024.0).toStringAsFixed(1);
      final msg = _isArabic
          ? '🚀 تم تفعيل v${spec.version} حياً ($deltaTag · $kb KB · Slot ${boot.activeSlot.toUpperCase()})!'
          : '🚀 Activated v${spec.version} live ($deltaTag · $kb KB · Slot ${boot.activeSlot.toUpperCase()})!';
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
      _showToast(
        _isArabic
            ? '↩️ تمت العودة للإصدار الأصلي v1.0.0 (2 مراحل)'
            : '↩️ Restored Baseline v1.0.0 (2 stages)',
        const Color(0xFF0D9488),
      );
    } finally {
      if (mounted) setState(() => _otaBusy = false);
    }
  }

  void _toggleLanguage() {
    setState(() {
      _isArabic = !_isArabic;
      _bridge?.language = _isArabic ? 'ar' : 'en';
    });
  }

  void _openCodePushConsole() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B1120),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => _CodePushConsoleSheet(
        isArabic: _isArabic,
        activeVersion: _ui.version,
        otaState: _otaState,
        telemetryLog: _server?.telemetryLog ?? const [],
        activeQudsFiles: _activeQudsFiles,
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
      backgroundColor: const Color(0xFF090E1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _LiveQudsSourceSheet(
        isArabic: _isArabic,
        version: _ui.version,
        slot: _otaState.activeSlot,
        files: _activeQudsFiles,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Color(_ui.primaryHex);
    final accent = Color(_ui.accentHex);
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      secondary: accent,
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
        scaffoldBackgroundColor: const Color(0xFF040814),
      ),
      home: Directionality(
        textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          body: _buildBody(context, primary, accent),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, Color primary, Color accent) {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset('assets/textures/hero_icon.jpg',
                  width: 96, height: 96, fit: BoxFit.cover),
            ),
            const SizedBox(height: 16),
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              _isArabic
                  ? 'جارٍ تشغيل محرك قدس 3D وتجميع ملفات .quds...'
                  : 'Booting Quds 3D VM & compiling .quds...',
            ),
          ],
        ),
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

    final renderer = QudsSduiRenderer(onAction: _handleQudsUiAction);

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Live 60 FPS Textured 3D Canvas rendered from quds:engine3d (main.quds)
        if (_scene != null)
          QudsGame3DCanvas(
            scene: _scene!,
            onPointerEvent: (ptr) {
              _latestPointer = ptr;
            },
          ),

        // 2. Top quds:ui HUD rendered live from hud.quds!
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xCC060C18),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.55),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: primary.withValues(alpha: 0.22),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.asset(
                                'assets/textures/hero_icon.jpg',
                                width: 26,
                                height: 26,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _isArabic ? 'أفق القدس 3D' : 'Quds Horizon 3D',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Text(
                              '${_frameMs.toStringAsFixed(1)}ms · Slot ${_otaState.activeSlot.toUpperCase()}',
                              style: TextStyle(
                                fontSize: 11,
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _MiniIconBtn(
                              icon: Icons.code_rounded,
                              tooltip: _isArabic
                                  ? 'كود .quds الحي'
                                  : 'Live .quds Source',
                              onTap: _openQudsSourceViewer,
                            ),
                            const SizedBox(width: 4),
                            _MiniIconBtn(
                              icon: Icons.translate_rounded,
                              tooltip: 'AR / EN',
                              onTap: _toggleLanguage,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_ui.topHud != null)
                          renderer.render(context, _ui.topHud!),
                      ],
                    ),
                  ),
                  if (_bannerMessage != null) ...[
                    const SizedBox(height: 8),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: _bannerColor.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _bannerMessage!,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

        // 3. Bottom quds:ui Control Bar rendered live from hud.quds!
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xCC060C18),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_ui.bottomControls != null)
                      renderer.render(context, _ui.bottomControls!),
                    const SizedBox(height: 4),
                    Text(
                      _isArabic
                          ? 'اسحب على الشاشة لتوجيه المقاتلة 3D • الواجهة والمراحل تُفسَّر مباشرة من ملفات .quds'
                          : 'Drag viewport to steer 3D Starfighter • 3D world & UI interpreted live from .quds files',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // 4. Game Over quds:ui Card rendered directly from hud.quds!
        if (_ui.gameOverCard != null && !_showTitleOverlay)
          Container(
            color: Colors.black.withValues(alpha: 0.62),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: renderer.render(context, _ui.gameOverCard!),
            ),
          ),

        // 5. Launch Splash / Title Overlay over live 3D attract scene
        if (_showTitleOverlay)
          Container(
            color: const Color(0xBB030712),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0F172A), Color(0xFF061621)],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: primary.withValues(alpha: 0.7),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primary.withValues(alpha: 0.3),
                      blurRadius: 28,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Image.asset(
                        'assets/textures/hero_icon.jpg',
                        width: 112,
                        height: 112,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _isArabic ? 'أفق القدس 3D' : 'Quds Horizon 3D',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isArabic
                          ? 'لعبة 3D مكتوبة بالكامل بملفات .quds حقيقية (main.quds + hud.quds)\nمفسّرة حياً مع محاكاة CodePush OTA لإضافة مراحل وتغيير الواجهة!'
                          : '3D Starfighter written in pure .quds files (main.quds + hud.quds)\nInterpreted live with signed .qbc CodePush OTA updates!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.8),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: primary,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          _bridge?.enqueueCommand('restart');
                          setState(() => _showTitleOverlay = false);
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          _isArabic ? 'ابدأ الطيران (v1.0.0)' : 'PLAY (v1.0.0)',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: accent),
                        ),
                        onPressed: () {
                          setState(() => _showTitleOverlay = false);
                          _openCodePushConsole();
                        },
                        icon: const Icon(Icons.rocket_launch_rounded),
                        label: Text(
                          _isArabic
                              ? '🚀 افتح محاكي CodePush OTA مباشرة'
                              : '🚀 Open Live CodePush OTA Console',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        if (_otaBusy)
          Container(
            color: Colors.black.withValues(alpha: 0.65),
            alignment: Alignment.center,
            child: Card(
              color: const Color(0xFF0F172A),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    Text(
                      _isArabic
                          ? 'جارٍ توقيع .qbc وتبديل الـ A/B Slot حياً...'
                          : 'Signing .qbc & hot-swapping A/B slot...',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MiniIconBtn extends StatelessWidget {
  const _MiniIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
      ),
    );
  }
}

class _CodePushConsoleSheet extends StatelessWidget {
  const _CodePushConsoleSheet({
    required this.isArabic,
    required this.activeVersion,
    required this.otaState,
    required this.telemetryLog,
    required this.activeQudsFiles,
    required this.onPushSpec,
    required this.onResetBaseline,
  });

  final bool isArabic;
  final String activeVersion;
  final QudsCodePushState otaState;
  final List<String> telemetryLog;
  final Map<String, String> activeQudsFiles;
  final Future<void> Function(HorizonOtaReleaseSpec spec) onPushSpec;
  final Future<void> Function() onResetBaseline;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      maxChildSize: 0.94,
      minChildSize: 0.5,
      builder: (_, scrollCtrl) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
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
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.rocket_launch_rounded,
                    color: Color(0xFF38BDF8)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isArabic
                        ? 'محاكي Quds CodePush OTA الحي'
                        : 'Quds CodePush Live OTA Simulator',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              isArabic
                  ? 'كل تحديث هنا يقرأ ملفات .quds حقيقية (main.quds + hud.quds)، يجمّعها ويوقّعها بـ Ed25519 إلى .qbc، ويدفعها بـ Delta Patch إلى A/B Slot بدون إعادة تشغيل التطبيق!'
                  : 'Each push compiles real .quds files (main.quds + hud.quds), signs them with Ed25519 into .qbc, and applies a Delta Patch into the inactive A/B slot live!',
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 14),

            // Live A/B Status Strip
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF111C33),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _StatusChip(
                    label: isArabic ? 'الإصدار الحي' : 'Active',
                    value: 'v$activeVersion',
                    color: const Color(0xFF14B8A6),
                  ),
                  _StatusChip(
                    label: 'A/B Slot',
                    value: otaState.activeSlot.toUpperCase(),
                    color: const Color(0xFF38BDF8),
                  ),
                  _StatusChip(
                    label: isArabic ? 'التوقيع' : 'Signature',
                    value: 'Ed25519 ✓',
                    color: const Color(0xFF22C55E),
                  ),
                  if (otaState.blacklistedReleases.isNotEmpty)
                    _StatusChip(
                      label: isArabic ? 'محظور (Blacklist)' : 'Blacklisted',
                      value: otaState.blacklistedReleases.join(', '),
                      color: const Color(0xFFEF4444),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Release Cards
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
                onPressed: onResetBaseline,
                icon: const Icon(Icons.restore_rounded),
                label: Text(
                  isArabic
                      ? '↩️ العودة للإصدار الأصلي v1.0.0 (تصفير الـ Slots والـ Blacklist)'
                      : '↩️ Reset to Baseline v1.0.0 (Clear Slots & Blacklist)',
                ),
              ),

            if (telemetryLog.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                isArabic
                    ? 'سجل CodePush Telemetry الحي:'
                    : 'Live CodePush Telemetry Log:',
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black45,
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
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF10182B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive ? color : color.withValues(alpha: 0.35),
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
                    fontWeight: FontWeight.w800,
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
                    fontWeight: FontWeight.w800,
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
              color: Colors.white.withValues(alpha: 0.82),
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
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
              ),
              onPressed: (isActive || isBlacklisted) ? null : onPush,
              icon: Icon(spec.isFaultyDemo
                  ? Icons.shield_rounded
                  : Icons.system_update_alt_rounded),
              label: Text(
                isBlacklisted
                    ? (isArabic
                        ? 'محظور تلقائياً (أعد التصفير لإعادة التجربة)'
                        : 'Blacklisted (Reset to test again)')
                    : isActive
                        ? (isArabic ? 'مثبّت ويعمل حياً' : 'Installed & Live')
                        : (isArabic
                            ? '🚀 ادفع ملفات .quds الآن (CodePush)'
                            : '🚀 Push .quds Update Live'),
                style: const TextStyle(fontWeight: FontWeight.w800),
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
      initialChildSize: 0.8,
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
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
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
                  borderRadius: BorderRadius.circular(12),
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
