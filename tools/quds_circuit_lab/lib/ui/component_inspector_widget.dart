import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kernel/circuit_kernel.dart';
import '../kernel/circuit_model.dart';

/// Live properties inspector for editing the currently selected circuit
/// component — every change immediately re-solves the circuit AND syncs clean
/// Quds 1.2 code!
class ComponentInspectorWidget extends StatefulWidget {
  const ComponentInspectorWidget({
    super.key,
    required this.host,
    required this.isArabic,
    this.onSweepTriggered,
  });

  final QudsCircuitKernelHost host;
  final bool isArabic;
  final VoidCallback? onSweepTriggered;

  @override
  State<ComponentInspectorWidget> createState() =>
      _ComponentInspectorWidgetState();
}

class _ComponentInspectorWidgetState extends State<ComponentInspectorWidget> {
  final TextEditingController _valueCtrl = TextEditingController();
  final TextEditingController _labelCtrl = TextEditingController();
  String? _lastBoundId;

  static const _paletteHex = [
    '#34D399',
    '#38BDF8',
    '#A78BFA',
    '#FBBF24',
    '#FB7185',
    '#22D3EE',
    '#4ADE80',
    '#FDE047',
  ];

  @override
  void dispose() {
    _valueCtrl.dispose();
    _labelCtrl.dispose();
    super.dispose();
  }

  void _syncControllers(CircuitComponent? comp) {
    if (comp == null) {
      _lastBoundId = null;
      return;
    }
    if (_lastBoundId != comp.id) {
      _lastBoundId = comp.id;
      _valueCtrl.text = _fmtNum(comp.value);
      _labelCtrl.text = comp.label;
    }
  }

  @override
  Widget build(BuildContext context) {
    final comp = widget.host.selectedComponent;
    _syncControllers(comp);
    final ar = widget.isArabic;

    if (comp == null) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF141E28),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF233242)),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.tune, color: Color(0xFF38BDF8), size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                ar
                    ? 'انقر على أي عنصر في الدارة لتعديل قيمته أو لونه أو اتجاهه، أو اسحب أطرافه لتوصيله.'
                    : 'Tap any component on the schematic to edit its value, color, or orientation, or drag its endpoints.',
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }

    final sol = widget.host.dcResult.branch(comp.id);
    final (minV, maxV, quickPresets) = _valueRangeFor(comp.type);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF141E28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2A3E52)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header: Component badge + live measurements + quick transform buttons
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _parseHex(comp.colorHex).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _parseHex(comp.colorHex)),
                ),
                child: Text(
                  '${comp.id} • ${comp.type.label(isArabic: ar)}',
                  style: TextStyle(
                    color: _parseHex(comp.colorHex),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              if (!comp.type.isOneTerminal) ...[
                _ActionIconBtn(
                  icon: Icons.rotate_right,
                  tooltip: ar ? 'تدوير 90°' : 'Rotate 90°',
                  onTap: widget.host.rotateSelected90,
                ),
                const SizedBox(width: 4),
                _ActionIconBtn(
                  icon: Icons.swap_horiz,
                  tooltip: ar ? 'عكس القطبية' : 'Flip Polarity',
                  onTap: widget.host.flipSelected,
                ),
                const SizedBox(width: 4),
              ],
              _ActionIconBtn(
                icon: Icons.delete_outline,
                color: const Color(0xFFFB7185),
                tooltip: ar ? 'حذف العنصر' : 'Delete',
                onTap: () => widget.host.deleteComponentVisual(comp.id),
              ),
            ],
          ),

          // Live electrical telemetry strip for this component
          if (sol != null) ...[
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _TelemetryBadge(
                    label: 'I',
                    val: '${sol.current.abs().toStringAsFixed(3)} A',
                    color: const Color(0xFF34D399),
                  ),
                  _TelemetryBadge(
                    label: 'ΔV',
                    val: '${sol.voltageDrop.toStringAsFixed(2)} V',
                    color: const Color(0xFF38BDF8),
                  ),
                  _TelemetryBadge(
                    label: 'P',
                    val: '${sol.power.abs().toStringAsFixed(2)} W',
                    color: const Color(0xFFFBBF24),
                  ),
                ],
              ),
            ),
          ],

          // Switch toggle control
          if (comp.type == CircuitComponentType.switchComp) ...[
            const SizedBox(height: 10),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                ar ? 'حالة المفتاح (مغلق / مفتوح)' : 'Switch Contact Closed',
                style: const TextStyle(color: Colors.white, fontSize: 12.5),
              ),
              value: comp.closed,
              activeThumbColor: const Color(0xFF4ADE80),
              onChanged: (v) => widget.host.updateComponentVisual(
                comp.copyWith(closed: v),
              ),
            ),
          ],

          // Primary parameter editor (Slider + direct numeric input + quick chips)
          if (comp.type.hasEditableValue) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  ar
                      ? 'القيمة (${comp.type.defaultUnit})'
                      : 'Value (${comp.type.defaultUnit})',
                  style: const TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 96,
                  height: 32,
                  child: TextField(
                    controller: _valueCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontFamily: 'JetBrainsMono',
                    ),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      filled: true,
                      fillColor: const Color(0xFF0D141C),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF334155)),
                      ),
                    ),
                    onSubmitted: (raw) {
                      final parsed = double.tryParse(raw.trim());
                      if (parsed != null && parsed > 0) {
                        widget.host.updateComponentVisual(
                          comp.copyWith(
                            value: parsed,
                            label: comp.label.endsWith(comp.type.defaultUnit)
                                ? ''
                                : comp.label,
                          ),
                        );
                      }
                    },
                  ),
                ),
                const Spacer(),
                if (comp.type == CircuitComponentType.resistor ||
                    comp.type == CircuitComponentType.dcSource)
                  TextButton.icon(
                    onPressed: () {
                      final hi = math.max(comp.value * 3.0, 20.0);
                      final lo = math.max(0.5, comp.value * 0.25);
                      widget.host.runSweepNow(
                        comp.id,
                        from: lo,
                        to: hi,
                        steps: 20,
                      );
                      widget.onSweepTriggered?.call();
                    },
                    icon: const Icon(Icons.analytics_outlined, size: 15),
                    label: Text(
                      ar ? 'مسح' : 'Sweep',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Slider(
                value: comp.value.clamp(minV, maxV),
                min: minV,
                max: maxV,
                activeColor: _parseHex(comp.colorHex),
                onChanged: (v) {
                  final rounded = double.parse(v.toStringAsFixed(1));
                  _valueCtrl.text = _fmtNum(rounded);
                  widget.host.updateComponentVisual(
                    comp.copyWith(
                      value: rounded,
                      label: comp.label.endsWith(comp.type.defaultUnit)
                          ? ''
                          : comp.label,
                    ),
                    pushUndo: false,
                  );
                },
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final q in quickPresets)
                  InkWell(
                    onTap: () {
                      _valueCtrl.text = _fmtNum(q);
                      widget.host.updateComponentVisual(
                        comp.copyWith(
                          value: q,
                          label: comp.label.endsWith(comp.type.defaultUnit)
                              ? ''
                              : comp.label,
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (comp.value - q).abs() < 1e-4
                            ? const Color(0xFF0EA5E9)
                            : const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${_fmtNum(q)}${comp.type.defaultUnit}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontFamily: 'JetBrainsMono',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],

          // Frequency slider for AC source
          if (comp.type == CircuitComponentType.acSource) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  ar
                      ? 'التردد: ${comp.frequency.toStringAsFixed(1)} Hz'
                      : 'Frequency: ${comp.frequency.toStringAsFixed(1)} Hz',
                  style:
                      const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                ),
                Expanded(
                  child: Slider(
                    value: comp.frequency.clamp(1.0, 60.0),
                    min: 1.0,
                    max: 60.0,
                    activeColor: const Color(0xFF38BDF8),
                    onChanged: (f) => widget.host.updateComponentVisual(
                      comp.copyWith(
                          frequency: double.parse(f.toStringAsFixed(1))),
                      pushUndo: false,
                    ),
                  ),
                ),
              ],
            ),
          ],

          // Label + Color + Oscilloscope Probe toggle
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 115,
                height: 30,
                child: TextField(
                  controller: _labelCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 11.5),
                  decoration: InputDecoration(
                    hintText: ar ? 'تسمية مخصصة' : 'Custom label',
                    hintStyle:
                        const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    filled: true,
                    fillColor: const Color(0xFF0D141C),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF334155)),
                    ),
                  ),
                  onSubmitted: (txt) => widget.host.updateComponentVisual(
                    comp.copyWith(label: txt.trim()),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final hex in _paletteHex)
                        GestureDetector(
                          onTap: () => widget.host.updateComponentVisual(
                            comp.copyWith(colorHex: hex),
                          ),
                          child: Container(
                            margin: const EdgeInsets.only(right: 5),
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: _parseHex(hex),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: comp.colorHex == hex
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (comp.type != CircuitComponentType.ground &&
                  comp.type != CircuitComponentType.wire)
                Tooltip(
                  message: ar ? 'عرض في راسم الإشارة' : 'Probe on Oscilloscope',
                  child: InkWell(
                    onTap: () => widget.host.updateComponentVisual(
                      comp.copyWith(probed: !comp.probed),
                    ),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        color: comp.probed
                            ? const Color(0xFF0EA5E9)
                            : const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.show_chart,
                        size: 14,
                        color: comp.probed
                            ? Colors.white
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static (double, double, List<double>) _valueRangeFor(
          CircuitComponentType type) =>
      switch (type) {
        CircuitComponentType.dcSource || CircuitComponentType.acSource => (
            1.0,
            48.0,
            [5.0, 9.0, 10.0, 12.0, 24.0],
          ),
        CircuitComponentType.currentSource => (0.1, 10.0, [0.5, 1.0, 2.0, 5.0]),
        CircuitComponentType.resistor || CircuitComponentType.lamp => (
            0.5,
            500.0,
            [1.0, 2.0, 4.0, 10.0, 100.0, 220.0],
          ),
        CircuitComponentType.capacitor => (
            10.0,
            1000.0,
            [47.0, 100.0, 220.0, 500.0],
          ),
        CircuitComponentType.inductor => (
            5.0,
            500.0,
            [10.0, 50.0, 100.0, 220.0],
          ),
        CircuitComponentType.diode || CircuitComponentType.led => (
            0.3,
            3.6,
            [0.7, 1.8, 2.0, 3.2],
          ),
        _ => (0.0, 10.0, const []),
      };

  static String _fmtNum(double v) => (v - v.roundToDouble()).abs() < 1e-6
      ? '${v.round()}'
      : v.toStringAsFixed(2);

  static Color _parseHex(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    }
    return const Color(0xFF38BDF8);
  }
}

class _TelemetryBadge extends StatelessWidget {
  const _TelemetryBadge({
    required this.label,
    required this.val,
    required this.color,
  });

  final String label;
  final String val;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF0D141C),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Text(
          '$label = $val',
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            fontFamily: 'JetBrainsMono',
          ),
        ),
      );
}

class _ActionIconBtn extends StatelessWidget {
  const _ActionIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = const Color(0xFFE2E8F0),
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
        ),
      );
}
