import 'package:flutter/material.dart';

import '../kernel/circuit_solver.dart';

/// Sleek step-by-step calculation card displaying live KCL, Node Voltage,
/// Ohm's Law, and Equivalent Resistance / Power derivations for ANY circuit.
class CalculationStepsWidget extends StatefulWidget {
  const CalculationStepsWidget({
    super.key,
    required this.dcResult,
    this.isArabic = true,
    this.title,
  });

  final CircuitDcResult dcResult;
  final bool isArabic;
  final String? title;

  @override
  State<CalculationStepsWidget> createState() => _CalculationStepsWidgetState();
}

class _CalculationStepsWidgetState extends State<CalculationStepsWidget> {
  int _activeStep = 0;

  @override
  Widget build(BuildContext context) {
    final steps = widget.dcResult.steps;
    final clamped = steps.isEmpty ? 0 : _activeStep.clamp(0, steps.length - 1);
    final current = steps.isEmpty ? null : steps[clamped];

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF141E28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF233242)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.functions, size: 17, color: Color(0xFF38BDF8)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.title ??
                      (widget.isArabic
                          ? 'خطوات الحساب التلقائية'
                          : 'CALCULATION STEPS'),
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              if (steps.length > 1)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: InkWell(
                          onTap: () => setState(() => _activeStep = i),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: i == clamped
                                  ? const Color(0xFF0EA5E9)
                                  : const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                color: i == clamped
                                    ? Colors.white
                                    : const Color(0xFF94A3B8),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          if (current == null) ...[
            const SizedBox(height: 10),
            Text(
              widget.isArabic
                  ? 'أضف مصدراً ومقاومات لرؤية المعادلات الفورية.'
                  : 'Add a source and components to compute live equations.',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              widget.isArabic ? current.titleAr : current.titleEn,
              style: const TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final eq in current.equations)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D141C),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color:
                                _parseHex(eq.colorHex).withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          eq.expression,
                          style: TextStyle(
                            color: _parseHex(eq.colorHex),
                            fontSize: 12.5,
                            fontFamily: 'JetBrainsMono',
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Color _parseHex(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    }
    return const Color(0xFF38BDF8);
  }
}
