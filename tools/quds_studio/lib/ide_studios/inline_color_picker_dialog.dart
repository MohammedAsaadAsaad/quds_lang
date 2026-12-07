/// Inline Color Swatch & live RGB/palette picker dialog.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';

import 'studio_ui_helpers.dart';

class QudsInlineColorPickerDialog extends StatefulWidget {
  const QudsInlineColorPickerDialog({
    super.key,
    required this.colorMatch,
    required this.isArabic,
    required this.onApplyColor,
  });

  final QudsColorLiteralMatch colorMatch;
  final bool isArabic;
  final ValueChanged<String> onApplyColor;

  @override
  State<QudsInlineColorPickerDialog> createState() =>
      _QudsInlineColorPickerDialogState();
}

class _QudsInlineColorPickerDialogState
    extends State<QudsInlineColorPickerDialog> {
  static const _swatches = <int>[
    0xFF38BDF8,
    0xFF2563EB,
    0xFF6366F1,
    0xFFA855F7,
    0xFFEC4899,
    0xFFEF4444,
    0xFFF97316,
    0xFFF59E0B,
    0xFFEAB308,
    0xFF22C55E,
    0xFF10B981,
    0xFF14B8A6,
    0xFF06B6D4,
    0xFFFFFFFF,
    0xFFCBD5E1,
    0xFF64748B,
    0xFF1E293B,
    0xFF0F172A,
  ];

  late int _a;
  late int _r;
  late int _g;
  late int _b;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _setFromArgb(widget.colorMatch.argb);
  }

  void _setFromArgb(int argb) {
    _a = (argb >> 24) & 0xFF;
    _r = (argb >> 16) & 0xFF;
    _g = (argb >> 8) & 0xFF;
    _b = argb & 0xFF;
  }

  int get _currentArgb => (_a << 24) | (_r << 16) | (_g << 8) | _b;

  @override
  Widget build(BuildContext context) {
    final formatted =
        formatColorLiteral(_currentArgb, widget.colorMatch.format);
    final previewColor = Color(_currentArgb);

    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: SizedBox(
        width: 420,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: previewColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white54),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _t('منتقي الألوان المباشر — L${widget.colorMatch.line}',
                          'Inline Color Picker — L${widget.colorMatch.line}'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  studioTagChip(formatted, const Color(0xFF38BDF8)),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _swatches.length; i++)
                    GestureDetector(
                      key: Key('color_swatch_$i'),
                      onTap: () => setState(() => _setFromArgb(_swatches[i])),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(_swatches[i]),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: _currentArgb == _swatches[i]
                                ? Colors.white
                                : const Color(0xFF334155),
                            width: _currentArgb == _swatches[i] ? 2.2 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _channelSlider('R', _r, const Color(0xFFEF4444),
                  (v) => setState(() => _r = v)),
              _channelSlider('G', _g, const Color(0xFF10B981),
                  (v) => setState(() => _g = v)),
              _channelSlider('B', _b, const Color(0xFF38BDF8),
                  (v) => setState(() => _b = v)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(_t('إلغاء', 'Cancel')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('btn_apply_picked_color'),
                    onPressed: () {
                      widget.onApplyColor(formatted);
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.palette_rounded, size: 15),
                    label: Text(_t('تحديث الكود', 'Update Code')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _channelSlider(
    String label,
    int value,
    Color activeColor,
    ValueChanged<int> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 18,
          child: Text(
            label,
            style: TextStyle(
              color: activeColor,
              fontFamily: 'JetBrainsMono',
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              activeTrackColor: activeColor,
              thumbColor: activeColor,
            ),
            child: Slider(
              min: 0,
              max: 255,
              value: value.toDouble(),
              onChanged: (d) => onChanged(d.round()),
            ),
          ),
        ),
        SizedBox(
          width: 30,
          child: Text(
            '$value',
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }
}
