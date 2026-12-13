import 'dart:async';

import 'package:flutter/material.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

import '../kernel/circuit_kernel.dart';
import '../kernel/circuit_kernel_flutter.dart';
import '../kernel/circuit_model.dart';
import '../kernel/circuit_presets.dart';
import 'calculation_steps_widget.dart';
import 'circuit_board_widget.dart';
import 'circuit_scope_widget.dart';
import 'component_inspector_widget.dart';
import 'quds_code_editor_pane.dart';

/// Complete standalone Quds Circuit Lab workbench built 100% on top of
/// `QudsKernel` + `QudsFlutterKernel` + `QudsEditorEngine`.
class QudsCircuitWorkbench extends StatefulWidget {
  const QudsCircuitWorkbench({
    super.key,
    this.initialHost,
  });

  final QudsCircuitKernelHost? initialHost;

  @override
  State<QudsCircuitWorkbench> createState() => _QudsCircuitWorkbenchState();
}

class _QudsCircuitWorkbenchState extends State<QudsCircuitWorkbench>
    with SingleTickerProviderStateMixin {
  late final QudsCircuitKernelHost _host;
  late final bool _ownsHost;
  late final QudsFlutterKernel _flutterKernel;
  late final TabController _tabController;

  bool _isArabic = true;
  CircuitBoardTool _activeTool = CircuitBoardTool.select;
  CircuitComponentType? _placeType;
  int _mobileTab = 0;

  static const _paletteComponents = [
    CircuitComponentType.dcSource,
    CircuitComponentType.acSource,
    CircuitComponentType.resistor,
    CircuitComponentType.capacitor,
    CircuitComponentType.inductor,
    CircuitComponentType.diode,
    CircuitComponentType.led,
    CircuitComponentType.switchComp,
    CircuitComponentType.lamp,
    CircuitComponentType.currentSource,
    CircuitComponentType.ground,
  ];

  @override
  void initState() {
    super.initState();
    _ownsHost = widget.initialHost == null;
    _host = widget.initialHost ?? QudsCircuitKernelHost();
    _flutterKernel = createCircuitFlutterKernel(
      _host,
      isArabicGetter: () => _isArabic,
    );
    _tabController = TabController(length: 4, vsync: this);
    if (_host.document.components.isEmpty) {
      unawaited(_host.loadPreset(kCircuitPresets.first));
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    if (_ownsHost) {
      _host.dispose();
    }
    super.dispose();
  }

  void _openPresetsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141E28),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Directionality(
        textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.electric_bolt,
                      color: Color(0xFF38BDF8), size: 20),
                  const SizedBox(width: 8),
                  Text(
                    _isArabic
                        ? 'دارات جاهزة (مكتوبة بلغة قدس)'
                        : 'Built-In Quds Circuit Presets',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: kCircuitPresets.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final p = kCircuitPresets[idx];
                    final selected = p.id == _host.activePresetId;
                    return InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        unawaited(_host.loadPreset(p));
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFF1B2E40)
                              : const Color(0xFF0E1620),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF22303E),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isArabic ? p.titleAr : p.titleEn,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _isArabic ? p.subtitleAr : p.subtitleEn,
                                    style: const TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F293A),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: const Color(0xFF38BDF8)
                                        .withValues(alpha: 0.45)),
                              ),
                              child: Text(
                                p.badge,
                                style: const TextStyle(
                                  color: Color(0xFF38BDF8),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'JetBrainsMono',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaletteItem(CircuitComponentType type, {required bool compact}) {
    final active = _activeTool == CircuitBoardTool.place && _placeType == type;
    final color = _parseHex(type.defaultColorHex);
    final label = type.label(isArabic: _isArabic);

    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 10,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF193247) : const Color(0xFF141E28),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: active ? const Color(0xFF38BDF8) : const Color(0xFF233242),
          width: active ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_iconForType(type), size: 15, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFE2E8F0),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    return Draggable<CircuitComponentType>(
      data: type,
      feedback: Material(
        color: Colors.transparent,
        child: Transform.scale(scale: 1.06, child: chip),
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: chip),
      child: InkWell(
        onTap: () => setState(() {
          if (active) {
            _activeTool = CircuitBoardTool.select;
            _placeType = null;
          } else {
            _activeTool = CircuitBoardTool.place;
            _placeType = type;
          }
        }),
        borderRadius: BorderRadius.circular(10),
        child: chip,
      ),
    );
  }

  Widget _buildToolControls({required bool horizontal}) {
    final ar = _isArabic;
    final items = <Widget>[
      _ToolPill(
        icon: Icons.near_me_outlined,
        label: ar ? 'تحديد / سحب' : 'Select',
        active: _activeTool == CircuitBoardTool.select,
        color: const Color(0xFF38BDF8),
        onTap: () => setState(() {
          _activeTool = CircuitBoardTool.select;
          _placeType = null;
        }),
      ),
      _ToolPill(
        icon: Icons.timeline,
        label: ar ? 'رسم سلك' : 'Wire',
        active: _activeTool == CircuitBoardTool.wire,
        color: const Color(0xFF2DD4BF),
        onTap: () => setState(() {
          _activeTool = _activeTool == CircuitBoardTool.wire
              ? CircuitBoardTool.select
              : CircuitBoardTool.wire;
          _placeType = null;
        }),
      ),
      for (final type in _paletteComponents)
        _buildPaletteItem(type, compact: horizontal),
      _ToolPill(
        icon: Icons.cleaning_services_outlined,
        label: ar ? 'مسح الكل' : 'Clear',
        active: false,
        color: const Color(0xFFFB7185),
        onTap: _host.clearBoardVisual,
      ),
    ];

    if (horizontal) {
      return SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, idx) => items[idx],
        ),
      );
    }

    return Container(
      width: 170,
      decoration: const BoxDecoration(
        color: Color(0xFF0E1620),
        border: Border(right: BorderSide(color: Color(0xFF1F2E3E))),
      ),
      child: ListView.separated(
        padding: const EdgeInsets.all(10),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (_, idx) => items[idx],
      ),
    );
  }

  Widget _buildScopePane() {
    final probed = {
      for (final c in _host.document.components)
        if (c.probed) c.id,
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CircuitScopeWidget(
            transient: _host.transientResult,
            sweep: _host.sweepResult,
            title: _isArabic
                ? 'راسم الإشارة الصفري النسخ (Zero-Copy Scope)'
                : 'Zero-Copy Native Oscilloscope',
            isArabic: _isArabic,
            height: 240,
            probedIds: probed,
            onRunTransient: _host.runTransientNow,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () =>
                    _host.runTransientNow(duration: 0.4, steps: 200),
                icon: const Icon(Icons.waves, size: 16),
                label:
                    Text(_isArabic ? 'محاكاة زمنية 400ms' : 'Transient 400ms'),
              ),
              FilledButton.tonalIcon(
                onPressed: () {
                  final target = _host.selectedComponent ??
                      _host.document.components
                          .where((c) => c.type == CircuitComponentType.resistor)
                          .firstOrNull;
                  if (target != null) {
                    _host.runSweepNow(target.id,
                        from: 1.0, to: 20.0, steps: 20);
                  }
                },
                icon: const Icon(Icons.analytics_outlined, size: 16),
                label: Text(
                    _isArabic ? 'مسح المقاومة (1..20Ω)' : 'Sweep R (1..20Ω)'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPluginHostViewPane() => Padding(
        padding: const EdgeInsets.all(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: QudsKernelHostView(
            flutterKernel: _flutterKernel,
            source: kCircuitTelemetryDashboardQuds,
            entryFile: 'telemetry_plugin.quds',
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _host,
      builder: (context, _) {
        final ar = _isArabic;
        final isWide = MediaQuery.sizeOf(context).width >= 960;

        return Directionality(
          textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            backgroundColor: const Color(0xFF0B1117),
            appBar: AppBar(
              backgroundColor: const Color(0xFF101923),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              titleSpacing: 12,
              title: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/icons/app_icon.png',
                      width: 28,
                      height: 28,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.electric_bolt,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ar ? 'مختبر قدس للدارات' : 'Quds Circuit Lab',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'QudsKernel • ${_host.dcResult.totalCurrent.toStringAsFixed(2)}A • ${_host.dcResult.totalPower.toStringAsFixed(1)}W',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 10.5,
                            fontFamily: 'JetBrainsMono',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: ar ? 'الدارات الجاهزة' : 'Presets',
                  icon: const Icon(Icons.auto_awesome_mosaic_outlined,
                      color: Color(0xFF38BDF8), size: 20),
                  onPressed: _openPresetsSheet,
                ),
                IconButton(
                  tooltip: _host.simulationRunning
                      ? (ar ? 'إيقاف الحركة' : 'Pause Flow')
                      : (ar ? 'تشغيل الحركة' : 'Play Flow'),
                  icon: Icon(
                    _host.simulationRunning
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    color: _host.simulationRunning
                        ? const Color(0xFF34D399)
                        : const Color(0xFF94A3B8),
                    size: 21,
                  ),
                  onPressed: () =>
                      _host.setSimulationRunning(!_host.simulationRunning),
                ),
                IconButton(
                  tooltip: _host.electronFlow
                      ? (ar
                          ? 'التبديل للتيار الاصطلاحي'
                          : 'Switch to Conventional')
                      : (ar
                          ? 'التبديل لتدفق الإلكترونات'
                          : 'Switch to Electron Flow'),
                  icon: Text(
                    _host.electronFlow ? 'e⁻' : '+→',
                    style: const TextStyle(
                      color: Color(0xFFFBBF24),
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      fontFamily: 'JetBrainsMono',
                    ),
                  ),
                  onPressed: () => _host.setElectronFlow(!_host.electronFlow),
                ),
                IconButton(
                  tooltip: ar ? 'تراجع' : 'Undo',
                  icon: Icon(
                    Icons.undo,
                    size: 19,
                    color:
                        _host.canUndo ? Colors.white : const Color(0xFF475569),
                  ),
                  onPressed: _host.canUndo ? _host.undo : null,
                ),
                IconButton(
                  tooltip: ar ? 'إعادة' : 'Redo',
                  icon: Icon(
                    Icons.redo,
                    size: 19,
                    color:
                        _host.canRedo ? Colors.white : const Color(0xFF475569),
                  ),
                  onPressed: _host.canRedo ? _host.redo : null,
                ),
                TextButton(
                  onPressed: () => setState(() => _isArabic = !_isArabic),
                  child: Text(
                    ar ? 'EN' : 'ع',
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            body: isWide ? _buildWideBody() : _buildCompactBody(),
            bottomNavigationBar: isWide
                ? null
                : NavigationBar(
                    height: 60,
                    backgroundColor: const Color(0xFF101923),
                    indicatorColor: const Color(0xFF1A3248),
                    selectedIndex: _mobileTab,
                    onDestinationSelected: (i) =>
                        setState(() => _mobileTab = i),
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.grid_on_outlined),
                        selectedIcon:
                            const Icon(Icons.grid_on, color: Color(0xFF38BDF8)),
                        label: ar ? 'الدارة' : 'Board',
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.code_outlined),
                        selectedIcon:
                            const Icon(Icons.code, color: Color(0xFF38BDF8)),
                        label: ar ? 'كود قدس' : 'Quds Code',
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.show_chart_outlined),
                        selectedIcon: const Icon(Icons.show_chart,
                            color: Color(0xFF38BDF8)),
                        label: ar ? 'الراسم' : 'Scope',
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.widgets_outlined),
                        selectedIcon:
                            const Icon(Icons.widgets, color: Color(0xFF38BDF8)),
                        label: ar ? 'إضافة قدس' : 'Quds UI',
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _buildWideBody() {
    final ar = _isArabic;
    return Row(
      children: [
        _buildToolControls(horizontal: false),
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Expanded(
                  flex: 6,
                  child: InteractiveCircuitBoard(
                    host: _host,
                    isArabic: ar,
                    activeTool: _activeTool,
                    placeType: _placeType,
                    onToolReset: () => setState(() {
                      _activeTool = CircuitBoardTool.select;
                      _placeType = null;
                    }),
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: SingleChildScrollView(
                    child: CalculationStepsWidget(
                      dcResult: _host.dcResult,
                      isArabic: ar,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          width: 410,
          decoration: const BoxDecoration(
            color: Color(0xFF0E1620),
            border: Border(left: BorderSide(color: Color(0xFF1F2E3E))),
          ),
          child: Column(
            children: [
              TabBar(
                controller: _tabController,
                labelColor: const Color(0xFF38BDF8),
                unselectedLabelColor: const Color(0xFF94A3B8),
                indicatorColor: const Color(0xFF38BDF8),
                labelStyle: const TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w700),
                tabs: [
                  Tab(text: ar ? 'الخصائص' : 'Inspect'),
                  Tab(text: ar ? 'كود قدس' : 'Quds'),
                  Tab(text: ar ? 'الراسم' : 'Scope'),
                  Tab(text: ar ? 'إضافة' : 'Plugin'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    SingleChildScrollView(
                      padding: const EdgeInsets.all(10),
                      child: ComponentInspectorWidget(
                        host: _host,
                        isArabic: ar,
                        onSweepTriggered: () => _tabController.animateTo(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: CircuitCodeEditorPane(
                        host: _host,
                        isArabic: ar,
                      ),
                    ),
                    _buildScopePane(),
                    _buildPluginHostViewPane(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCompactBody() {
    final ar = _isArabic;
    return IndexedStack(
      index: _mobileTab,
      children: [
        // Tab 0: Interactive Schematic + Palette + Inspector + Live Equations
        Column(
          children: [
            _buildToolControls(horizontal: true),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                children: [
                  InteractiveCircuitBoard(
                    host: _host,
                    isArabic: ar,
                    activeTool: _activeTool,
                    placeType: _placeType,
                    height: 330,
                    onToolReset: () => setState(() {
                      _activeTool = CircuitBoardTool.select;
                      _placeType = null;
                    }),
                  ),
                  const SizedBox(height: 10),
                  ComponentInspectorWidget(
                    host: _host,
                    isArabic: ar,
                    onSweepTriggered: () => setState(() => _mobileTab = 2),
                  ),
                  const SizedBox(height: 10),
                  CalculationStepsWidget(
                    dcResult: _host.dcResult,
                    isArabic: ar,
                  ),
                ],
              ),
            ),
          ],
        ),
        // Tab 1: Live Bidirectional Quds Code Editor
        Padding(
          padding: const EdgeInsets.all(10),
          child: CircuitCodeEditorPane(
            host: _host,
            isArabic: ar,
            onRunCompleted: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 2),
                  content: Text(ar
                      ? 'تم تفسير كود قدس وتحديث الدارة والمحاكاة بنجاح!'
                      : 'Quds script executed — schematic & simulation updated!'),
                ),
              );
            },
          ),
        ),
        // Tab 2: Zero-Copy Oscilloscope & Sweep
        _buildScopePane(),
        // Tab 3: Live QudsKernelHostView Plugin Dashboard
        _buildPluginHostViewPane(),
      ],
    );
  }

  static IconData _iconForType(CircuitComponentType type) => switch (type) {
        CircuitComponentType.dcSource => Icons.battery_charging_full,
        CircuitComponentType.acSource => Icons.waves,
        CircuitComponentType.currentSource => Icons.arrow_circle_right_outlined,
        CircuitComponentType.resistor => Icons.linear_scale,
        CircuitComponentType.capacitor => Icons.pause,
        CircuitComponentType.inductor => Icons.all_inclusive,
        CircuitComponentType.diode => Icons.play_arrow,
        CircuitComponentType.led => Icons.lightbulb_outline,
        CircuitComponentType.switchComp => Icons.toggle_on_outlined,
        CircuitComponentType.lamp => Icons.wb_sunny_outlined,
        CircuitComponentType.ground => Icons.vertical_align_bottom,
        CircuitComponentType.wire => Icons.timeline,
      };

  static Color _parseHex(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    }
    return const Color(0xFF38BDF8);
  }
}

class _ToolPill extends StatelessWidget {
  const _ToolPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF193247) : const Color(0xFF141E28),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? color : const Color(0xFF233242),
              width: active ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? Colors.white : const Color(0xFFE2E8F0),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
