/// Full-screen standalone app & game runner for Quds projects and presets.
///
/// Supports BOTH:
/// 1. **Complete Multi-Screen Native Applications** (`viz.app(...)` -> [QudsAppOutput])
///    with Bottom NavigationBar, route stack, Back navigation, cards, BMP assets,
///    inputs, toggles, chips, and reactive sound effects driven 100% by Quds!
/// 2. **60FPS Finger/Touch Interactive Games & Machine Simulations** (`viz.scene` +
///    `viz.pointer()` + `quds:audio`) running edge-to-edge on Register VM.
library;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:quds/interpreter.dart';

import 'ai_agent_lab.dart' show buildAiToolsHostModule;
import 'app_screen_renderer.dart';
import 'audio_engine.dart';
import 'engine3d_widget.dart';
import 'gamepad_controller.dart';
import 'studio_web_server.dart'
    show buildStudioCryptoHostModule, buildStudioStoreHostModule;
import 'viz2_widgets.dart';
import 'viz_widgets.dart';

class QudsStandaloneAppPage extends StatefulWidget {
  const QudsStandaloneAppPage({
    super.key,
    required this.title,
    required this.isArabic,
    required this.isDark,
    this.workspace,
    this.source,
    this.fileName = 'main.quds',
    this.icon = Icons.apps_rounded,
    this.accentColor = const Color(0xFF38BDF8),
    this.usesSystemBridge = false,
    this.usesBenchmarkPolicy = false,
    this.compactControls = false,
    this.showTopBar = true,
    this.lineStyle = const QudsLineStyleSettings(),
    this.onOpenSourceCode,
    this.onConfigureSession,
  });

  final String title;
  final bool isArabic;
  final bool isDark;
  final QudsWorkspace? workspace;
  final String? source;
  final String fileName;
  final IconData icon;
  final Color accentColor;
  final bool usesSystemBridge;
  final bool usesBenchmarkPolicy;
  final bool compactControls;
  final bool showTopBar;
  final QudsLineStyleSettings lineStyle;
  final VoidCallback? onOpenSourceCode;
  final void Function(QudsSession session)? onConfigureSession;

  @override
  State<QudsStandaloneAppPage> createState() => _QudsStandaloneAppPageState();
}

class _QudsStandaloneAppPageState extends State<QudsStandaloneAppPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late QudsSession _session;
  final ValueNotifier<QudsRunResult?> _result = ValueNotifier(null);

  Ticker? _ticker;
  Duration? _lastTickElapsed;
  bool _animPlaying = false;
  bool _pausedByLifecycle = false;
  bool _manuallyPaused = false;
  bool _running = false;
  bool _updating = false;
  bool _pageActive = true;
  bool _showControlsPanel = false;
  double _measuredFps = 0.0;
  int _uiEventSeq = 0;
  Map<String, Object?>? _pendingPatch;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initSession();
    _launch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      QudsAudioEngine.instance.stopAll();
      if (_animPlaying) {
        _pausedByLifecycle = true;
        _stopTicker();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!mounted || !_pageActive || _manuallyPaused) return;
      final res = _result.value;
      final anim = res?.animationSpec;
      final shouldResume = _pausedByLifecycle ||
          (!_animPlaying &&
              (res?.succeeded ?? false) &&
              anim != null &&
              anim.autoPlay);
      if (shouldResume) {
        _pausedByLifecycle = false;
        _startTicker(targetFps: anim?.fps);
        _stepFrame(0.016);
      }
    }
  }

  @override
  void activate() {
    super.activate();
    _pageActive = true;
    if (_pausedByLifecycle && !_manuallyPaused && mounted) {
      _pausedByLifecycle = false;
      _startTicker(targetFps: _result.value?.animationSpec?.fps);
    }
  }

  @override
  void deactivate() {
    _pageActive = false;
    if (_animPlaying) {
      _pausedByLifecycle = true;
    }
    _stopTicker();
    QudsAudioEngine.instance.stopAll();
    super.deactivate();
  }

  @override
  void dispose() {
    _pageActive = false;
    WidgetsBinding.instance.removeObserver(this);
    _stopTicker();
    QudsAudioEngine.instance.stopAll();
    _session.stop();
    _session.dispose();
    _result.dispose();
    super.dispose();
  }

  bool _workspaceReferences(String needle) {
    final src = widget.source;
    if (src != null && src.contains(needle)) return true;
    final ws = widget.workspace;
    if (ws != null) {
      for (final content in ws.files.values) {
        if (content.contains(needle)) return true;
      }
    }
    return false;
  }

  void _initSession() {
    final needsAiTools =
        widget.usesSystemBridge || _workspaceReferences('host:ai_tools');
    final needsSensors =
        widget.usesSystemBridge || _workspaceReferences('host:sensors');
    final needsStore = _workspaceReferences('host:store');
    final needsCrypto = _workspaceReferences('host:crypto');

    final extraCaps = <QudsCapability>[
      if (needsAiTools) ...[
        QudsCapability.custom('ai.orders.read'),
        QudsCapability.custom('ai.sensors.read'),
      ],
      if (needsSensors) QudsCapability.custom('sensors.read'),
    ];

    final policy = widget.usesBenchmarkPolicy
        ? QudsExecutionPolicy.standard(
            maxSteps: 180000000,
            maxCallDepth: 256,
            maxCollectionLength: 500000,
            timeout: const Duration(seconds: 30),
          ).copyWith(yieldEveryNSteps: 4000, capabilities: extraCaps)
        : QudsExecutionPolicy.standard(
            maxSteps: 600000,
            maxCallDepth: 128,
            maxCollectionLength: 50000,
            timeout: const Duration(seconds: 12),
          ).copyWith(
            yieldEveryNSteps: 3000,
            capabilities: extraCaps,
          );

    final hostModules = <QudsHostModule>[];
    if (needsAiTools) {
      hostModules.add(
        buildAiToolsHostModule(auditLog: <String>[]),
      );
    }
    if (needsSensors) {
      hostModules.add(
        QudsHostModule.builder(
          'host:sensors',
          description: 'Simulated laboratory hardware sensor bridge.',
        )
            .function(
              'readCelsius',
              (pos, named, ctx) =>
                  23.4 + ((pos.isNotEmpty ? (pos[0] as num) : 1) * 1.1),
              capability: 'sensors.read',
              signature: 'readCelsius(channel: int) -> double',
              documentation: 'Reads temperature in Celsius from a lab channel.',
            )
            .build(),
      );
    }
    if (needsStore) {
      hostModules.add(buildStudioStoreHostModule());
    }
    if (needsCrypto) {
      hostModules.add(buildStudioCryptoHostModule());
    }

    _session = QudsSession(
      policy: policy,
      projectWorkspace: widget.workspace,
      hostModules: hostModules,
      allowTopLevelRebind: true,
    );
    widget.onConfigureSession?.call(_session);
  }

  String _execSource() =>
      widget.workspace?.readFile(widget.workspace!.entryPoint) ??
      (widget.source ?? '');

  String _execFile() => widget.workspace?.entryPoint ?? widget.fileName;

  void _dispatchAudio(QudsRunResult res) {
    if (!_pageActive || !mounted) return;
    if (res.succeeded && res.audioOutputs.isNotEmpty) {
      QudsAudioEngine.instance.processOutputs(res.audioOutputs);
    }
  }

  Future<void> _launch() async {
    if (_running || !_pageActive) return;
    _stopTicker();
    _pausedByLifecycle = false;
    _manuallyPaused = false;
    QudsAudioEngine.instance.stopAll();
    _session.resetAnimation();
    _uiEventSeq = 0;
    setState(() => _running = true);
    try {
      if (widget.workspace != null) {
        _session.precompileWorkspace();
      }
      final res = widget.workspace != null
          ? await _session.runProject(preferBytecode: true)
          : await _session.run(
              _execSource(),
              file: _execFile(),
              preferBytecode: true,
            );
      if (!mounted || !_pageActive) return;
      _result.value = res;
      _dispatchAudio(res);
      final anim = res.animationSpec;
      if (res.succeeded && anim != null && anim.autoPlay) {
        final life = WidgetsBinding.instance.lifecycleState;
        if (life == null || life == AppLifecycleState.resumed) {
          _startTicker(targetFps: anim.fps);
        } else {
          _pausedByLifecycle = true;
        }
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  void _stopTicker() {
    _ticker?.stop();
    _ticker?.dispose();
    _ticker = null;
    _lastTickElapsed = null;
    _animPlaying = false;
  }

  void _startTicker({int? targetFps}) {
    _stopTicker();
    final fps = (targetFps ?? widget.lineStyle.targetFps).clamp(1, 120);
    setState(() => _animPlaying = true);
    _lastTickElapsed = null;
    _ticker = createTicker((elapsed) {
      if (!mounted || !_animPlaying || !_pageActive) return;
      final prev = _lastTickElapsed;
      if (prev == null) {
        _lastTickElapsed = elapsed;
        return;
      }
      final deltaUs = (elapsed - prev).inMicroseconds;
      final minFrameUs = (1000000 / fps).round();
      if (deltaUs < minFrameUs - 1200) return;
      if (_updating || _running) return;
      _lastTickElapsed = elapsed;
      final dt = (deltaUs / 1000000.0).clamp(0.004, 0.05);
      final instFps = 1.0 / dt;
      _measuredFps =
          _measuredFps <= 0 ? instFps : (_measuredFps * 0.85 + instFps * 0.15);
      _stepFrame(dt);
    })
      ..start();
  }

  Future<void> _stepFrame(double dt) async {
    if (_updating || _running || !_pageActive) return;
    _updating = true;
    try {
      final res = await _session.stepFrame(
        dt,
        source: _execSource(),
        file: _execFile(),
      );
      if (!mounted || !_pageActive) return;
      _result.value = res;
      _dispatchAudio(res);
    } finally {
      _updating = false;
    }
  }

  void _handlePointerEvent(Map<String, Object?> pointerState) {
    if (_animPlaying) {
      _session.patchInteractiveInputs({'__quds_pointer': pointerState});
      return;
    }
    _updateInteractive({'__quds_pointer': pointerState});
  }

  void _dispatchMultiScreenEvent({
    required String id,
    required String action,
    Object? value,
    String? navTo,
    String? navParam,
    bool isBack = false,
    bool isTab = false,
  }) {
    _uiEventSeq++;
    _updateInteractive({
      '__quds_ui_event': {
        'id': id,
        'action': action,
        'value': value,
        if (navTo != null) 'navTo': navTo,
        if (navParam != null) 'navParam': navParam,
        'isBack': isBack,
        'isTab': isTab,
        'seq': _uiEventSeq,
      },
    });
  }

  Future<void> _updateInteractive(Map<String, Object?> patch) async {
    if (_running || !_pageActive) return;
    _pendingPatch = {...?_pendingPatch, ...patch};
    if (_updating) return;
    _updating = true;
    try {
      while (_pendingPatch != null && mounted && _pageActive && !_running) {
        final next = _pendingPatch!;
        _pendingPatch = null;
        final res = widget.workspace != null
            ? await _session.runProject(
                interactiveInputs: next,
                preferBytecode: true,
              )
            : await _session.updateInteractiveInputs(
                next,
                source: _execSource(),
                file: _execFile(),
              );
        if (!mounted || !_pageActive) return;
        _result.value = res;
        _dispatchAudio(res);
      }
    } finally {
      _updating = false;
    }
  }

  Future<void> _restartApp() async {
    _stopTicker();
    _pausedByLifecycle = false;
    _manuallyPaused = false;
    QudsAudioEngine.instance.stopAll();
    _pendingPatch = null;
    await _launch();
  }

  void _togglePlayPause() {
    if (_animPlaying) {
      _manuallyPaused = true;
      _pausedByLifecycle = false;
      QudsAudioEngine.instance.stopAllHums();
      setState(_stopTicker);
    } else {
      _manuallyPaused = false;
      _pausedByLifecycle = false;
      _startTicker(targetFps: _result.value?.animationSpec?.fps);
    }
  }

  void _openDetailsSheet(
    BuildContext context, {
    QudsPlot2DOutput? plot,
    List<QudsImageOutput> images = const [],
    QudsFormOutput? form,
    List<QudsTableOutput> tables = const [],
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor:
          widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.35,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(14),
            children: [
              Row(
                children: [
                  Icon(Icons.analytics_rounded,
                      size: 18, color: widget.accentColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isArabic
                          ? 'البيانات والرسوم والمخططات المرفقة'
                          : 'Attached Charts, Blueprints & Tables',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (plot != null) ...[
                SizedBox(
                  height: 240,
                  child: QudsPlotCanvas(
                    plot: plot,
                    isDark: widget.isDark,
                    lineStyle: widget.lineStyle,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              for (final img in images) ...[
                QudsImageOutputCard(image: img, isDark: widget.isDark),
                const SizedBox(height: 10),
              ],
              if (form != null) ...[
                QudsFormOutputCard(form: form, isDark: widget.isDark),
                const SizedBox(height: 10),
              ],
              for (final tbl in tables) ...[
                QudsTableCard(table: tbl),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF060B16) : const Color(0xFFF1F5F9);
    final barBg =
        widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFFFFFFF);
    final borderCol =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1);

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        key: const Key('quds_standalone_app_page'),
        backgroundColor: bg,
        body: SafeArea(
          child: ValueListenableBuilder<QudsRunResult?>(
            valueListenable: _result,
            builder: (context, res, _) {
              final appScreen = res?.lastAppScreen;
              final game3d = res?.lastGame3DScene;
              final scene = res?.lastGeometryScene;
              final surface3d = res?.lastSurface3D;
              final vectorField = res?.lastVectorField;
              final graph = res?.lastGraph;
              final form = res?.lastForm;
              final plots =
                  res?.outputs.whereType<QudsPlot2DOutput>().toList() ??
                      const [];
              final plot = plots.isNotEmpty ? plots.first : null;
              final animSpec = res?.animationSpec;
              final images =
                  res?.outputs.whereType<QudsImageOutput>().toList() ??
                      const [];
              final tables =
                  res?.outputs.whereType<QudsTableOutput>().toList() ??
                      const [];
              final readings = game3d?.readings ??
                  scene?.readings ??
                  const <QudsTelemetryReading>[];

              // Deduplicate interactive inputs by id
              final inputMap = <String, QudsInteractiveInput>{};
              for (final list in [
                game3d?.interactiveInputs,
                scene?.interactiveInputs,
                surface3d?.interactiveInputs,
                vectorField?.interactiveInputs,
                graph?.interactiveInputs,
                form?.interactiveInputs,
                for (final p in plots) p.interactiveInputs,
              ]) {
                if (list == null) continue;
                for (final item in list) {
                  inputMap[item.id] = item;
                }
              }
              final allInputs = inputMap.values.toList();
              final buttonInputs =
                  allInputs.where((i) => i.kind == 'button').toList();
              final nonButtonInputs = allInputs
                  .where(
                      (i) => i.kind != 'button' && i.kind != 'draggablePoint')
                  .toList();

              final hasSecondaryCards = (plot != null && scene != null) ||
                  images.isNotEmpty ||
                  form != null ||
                  tables.isNotEmpty;

              final isImmersiveCanvas = game3d != null ||
                  scene != null ||
                  surface3d != null ||
                  vectorField != null ||
                  graph != null;

              final activeTitle = appScreen?.title ?? widget.title;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Minimal Native App Top Bar
                  if (widget.showTopBar)
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: barBg,
                        border: Border(
                          bottom: BorderSide(color: borderCol),
                        ),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            key: const Key('btn_exit_standalone_app'),
                            visualDensity: VisualDensity.compact,
                            tooltip: widget.isArabic
                                ? 'إغلاق التطبيق والعودة للاستوديو'
                                : 'Close App & Return to Studio',
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () {
                              QudsAudioEngine.instance.stopAllHums();
                              Navigator.of(context).pop();
                            },
                          ),
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: widget.accentColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              widget.icon,
                              size: 15,
                              color: widget.accentColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              activeTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (_animPlaying && _measuredFps > 1)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    '${_measuredFps.round()} FPS',
                                    style: const TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (widget.onOpenSourceCode != null)
                            IconButton(
                              key: const Key('btn_standalone_open_code'),
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              tooltip: widget.isArabic
                                  ? 'عرض وتعديل كود قدس (.quds)'
                                  : 'View & Edit Quds Source (.quds)',
                              icon: const Icon(
                                Icons.code_rounded,
                                size: 18,
                                color: Color(0xFF38BDF8),
                              ),
                              onPressed: () {
                                QudsAudioEngine.instance.stopAllHums();
                                widget.onOpenSourceCode!();
                              },
                            ),
                          // Global User-Togglable Sound ON/OFF Control
                          ValueListenableBuilder<bool>(
                            valueListenable: QudsAudioEngine.instance.enabled,
                            builder: (_, soundOn, __) => IconButton(
                              key: const Key('btn_standalone_sound_toggle'),
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              tooltip: soundOn
                                  ? (widget.isArabic
                                      ? 'كتم الصوت'
                                      : 'Mute Sound')
                                  : (widget.isArabic
                                      ? 'تفعيل الصوت'
                                      : 'Enable Sound'),
                              icon: Icon(
                                soundOn
                                    ? Icons.volume_up_rounded
                                    : Icons.volume_off_rounded,
                                size: 18,
                                color: soundOn
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF94A3B8),
                              ),
                              onPressed: QudsAudioEngine.instance.toggleEnabled,
                            ),
                          ),
                          if (animSpec != null)
                            IconButton(
                              key: const Key('btn_standalone_play_pause'),
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              tooltip: _animPlaying
                                  ? (widget.isArabic ? 'إيقاف مؤقت' : 'Pause')
                                  : (widget.isArabic ? 'تشغيل' : 'Play'),
                              icon: Icon(
                                _animPlaying
                                    ? Icons.pause_circle_rounded
                                    : Icons.play_circle_rounded,
                                size: 20,
                                color: widget.accentColor,
                              ),
                              onPressed: _togglePlayPause,
                            ),
                          IconButton(
                            key: const Key('btn_standalone_reset'),
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              minimumSize: const Size(32, 32),
                              padding: EdgeInsets.zero,
                            ),
                            tooltip:
                                widget.isArabic ? 'إعادة من البداية' : 'Reset',
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            onPressed: _restartApp,
                          ),
                          if (isImmersiveCanvas && hasSecondaryCards)
                            IconButton(
                              key: const Key('btn_standalone_details'),
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              tooltip: widget.isArabic
                                  ? 'المخططات والبيانات'
                                  : 'Charts & Assets',
                              icon: const Icon(Icons.analytics_outlined,
                                  size: 18),
                              onPressed: () => _openDetailsSheet(
                                context,
                                plot: plot,
                                images: images,
                                form: form,
                                tables: tables,
                              ),
                            ),
                          if (nonButtonInputs.isNotEmpty)
                            IconButton(
                              key: const Key('btn_standalone_controls'),
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              tooltip: widget.isArabic
                                  ? 'إعدادات التطبيق'
                                  : 'App Controls',
                              icon: Icon(
                                _showControlsPanel
                                    ? Icons.tune_rounded
                                    : Icons.display_settings_rounded,
                                size: 18,
                                color: _showControlsPanel
                                    ? widget.accentColor
                                    : null,
                              ),
                              onPressed: () => setState(
                                () => _showControlsPanel = !_showControlsPanel,
                              ),
                            ),
                        ],
                      ),
                    ),

                  // Live Telemetry HUD Strip (Score, Lives, Speed, BPM, etc.)
                  if (readings.isNotEmpty && appScreen == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
                      child: QudsTelemetryHudBar(
                        readings: readings,
                        isDark: widget.isDark,
                      ),
                    ),

                  // Collapsible Sliders / Controls Drawer
                  if (_showControlsPanel && nonButtonInputs.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                      padding: const EdgeInsets.all(8),
                      constraints: const BoxConstraints(maxHeight: 200),
                      decoration: BoxDecoration(
                        color: barBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderCol),
                      ),
                      child: SingleChildScrollView(
                        child: QudsInteractiveControlsBar(
                          inputs: nonButtonInputs,
                          onChanged: (id, val) => _updateInteractive({id: val}),
                        ),
                      ),
                    ),

                  // Main Full-Screen App Body
                  Expanded(
                    child: _running && res == null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(
                                  color: widget.accentColor,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  widget.isArabic
                                      ? 'جاري تشغيل التطبيق بمحرك قدس...'
                                      : 'Launching Quds App...',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          )
                        : res != null && !res.succeeded
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Text(
                                    '${res.error}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFFEF4444),
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              )
                            : appScreen != null
                                // TRUE MULTI-SCREEN INTERPRETER-DRIVEN APP!
                                ? QudsMultiScreenAppView(
                                    screen: appScreen,
                                    isDark: widget.isDark,
                                    isArabic: widget.isArabic,
                                    workspace: widget.workspace,
                                    onEvent: _dispatchMultiScreenEvent,
                                  )
                                : isImmersiveCanvas
                                    ? Padding(
                                        padding: const EdgeInsets.all(6),
                                        child: _buildImmersiveCanvas(
                                          game3d: game3d,
                                          scene: scene,
                                          surface3d: surface3d,
                                          vectorField: vectorField,
                                          graph: graph,
                                        ),
                                      )
                                    : SingleChildScrollView(
                                        key: const Key('standalone_app_scroll'),
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        padding: const EdgeInsets.all(10),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            if (nonButtonInputs.isNotEmpty &&
                                                !_showControlsPanel) ...[
                                              QudsInteractiveControlsBar(
                                                inputs: nonButtonInputs,
                                                onChanged: (id, val) =>
                                                    _updateInteractive(
                                                        {id: val}),
                                              ),
                                              const SizedBox(height: 10),
                                            ],
                                            for (final p in plots) ...[
                                              SizedBox(
                                                height: plots.length == 1
                                                    ? 340
                                                    : 270,
                                                child: QudsPlotCanvas(
                                                  plot: p,
                                                  isDark: widget.isDark,
                                                  lineStyle: widget.lineStyle,
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                            ],
                                            for (final img in images) ...[
                                              QudsImageOutputCard(
                                                image: img,
                                                isDark: widget.isDark,
                                              ),
                                              const SizedBox(height: 10),
                                            ],
                                            if (form != null) ...[
                                              QudsFormOutputCard(
                                                form: form,
                                                isDark: widget.isDark,
                                              ),
                                              const SizedBox(height: 10),
                                            ],
                                            for (final tbl in tables) ...[
                                              QudsTableCard(table: tbl),
                                              const SizedBox(height: 10),
                                            ],
                                          ],
                                        ),
                                      ),
                  ),

                  // Bottom Real Gamepad Controller Deck (D-Pad / Thumbstick + ABXY + Utilities)
                  if (buttonInputs.isNotEmpty && appScreen == null)
                    Builder(builder: (context) {
                      final slots = QudsGamepadSlots.classify(buttonInputs);
                      final isGameScene = game3d != null ||
                          slots.hasDiscreteDpad ||
                          (scene != null && scene.interactiveTouch);
                      if (isGameScene && !widget.compactControls) {
                        final hasTouchSteer = game3d != null ||
                            (scene != null && scene.interactiveTouch);
                        return QudsGamepadController(
                          buttons: buttonInputs,
                          isDark: widget.isDark,
                          isArabic: widget.isArabic,
                          showAnalogStickWhenNoDpad: hasTouchSteer,
                          onTriggerButton: (btn) {
                            final prev = btn.value is num
                                ? (btn.value as num).toInt()
                                : 0;
                            final patch = {btn.id: prev + 1};
                            if (_animPlaying) {
                              _session.patchInteractiveInputs(patch);
                            } else {
                              _updateInteractive(patch);
                            }
                          },
                          onAnalogStick: hasTouchSteer
                              ? (nx, ny, down) {
                                  final patch = buildGamepadSteeringPatch(
                                    nx: nx,
                                    ny: ny,
                                    down: down,
                                    scene2d: game3d == null ? scene : null,
                                  );
                                  if (_animPlaying) {
                                    _session.patchInteractiveInputs(patch);
                                  } else {
                                    _updateInteractive(patch);
                                  }
                                }
                              : null,
                        );
                      }
                      return Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                        decoration: BoxDecoration(
                          color: barBg,
                          border: Border(top: BorderSide(color: borderCol)),
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final btn in buttonInputs)
                              FilledButton.tonal(
                                key: Key('standalone_btn_${btn.id}'),
                                onPressed: () {
                                  final prev = btn.value is num
                                      ? (btn.value as num).toInt()
                                      : 0;
                                  _updateInteractive({btn.id: prev + 1});
                                },
                                child: Text(btn.label ?? btn.id),
                              ),
                          ],
                        ),
                      );
                    }),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildImmersiveCanvas({
    QudsGame3DSceneOutput? game3d,
    QudsGeometrySceneOutput? scene,
    QudsSurface3DOutput? surface3d,
    QudsVectorFieldOutput? vectorField,
    QudsGraphOutput? graph,
  }) {
    if (game3d != null) {
      return QudsGame3DCanvas(
        scene: game3d,
        onPointerEvent: _handlePointerEvent,
      );
    }
    if (scene != null) {
      return QudsGeometryCanvas(
        scene: scene,
        isDark: widget.isDark,
        lineStyle: widget.lineStyle,
        padding: 10.0,
        onPointerEvent: _handlePointerEvent,
        onDragPoint: (id, x, y) => _updateInteractive({
          id: {'x': x, 'y': y},
        }),
      );
    }
    if (surface3d != null && vectorField != null) {
      return Column(
        children: [
          Expanded(
            flex: 6,
            child: QudsSurface3DCanvas(
              surface: surface3d,
              isDark: widget.isDark,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            flex: 4,
            child: QudsVectorFieldCanvas(
              field: vectorField,
              isDark: widget.isDark,
            ),
          ),
        ],
      );
    }
    if (surface3d != null) {
      return QudsSurface3DCanvas(surface: surface3d, isDark: widget.isDark);
    }
    if (vectorField != null) {
      return QudsVectorFieldCanvas(field: vectorField, isDark: widget.isDark);
    }
    return QudsGraphCanvas(graph: graph!, isDark: widget.isDark);
  }
}
