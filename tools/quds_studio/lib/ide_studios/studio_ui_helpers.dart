/// Shared UI building blocks (headers, code side panels, compact sliders, hex colors) for IDE studios.
library;

import 'package:flutter/material.dart';

String studioColorToHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

// =============================================================================
// Shared Compact Helpers
// =============================================================================

Widget studioHeaderBar({
  required IconData icon,
  required Color accent,
  required String title,
  required Color panel,
  required Color border,
  required Color text,
  required Color muted,
  required VoidCallback onClose,
  required List<Widget> actions,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: panel,
      border: Border(bottom: BorderSide(color: border)),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: text,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ...actions,
        const SizedBox(width: 4),
        IconButton(
          onPressed: onClose,
          icon: Icon(Icons.close, size: 17, color: muted),
        ),
      ],
    ),
  );
}

Widget studioCodeSidePanel({
  required String title,
  required String code,
  required Color panel,
  required Color border,
  required Color text,
  required Color codeColor,
}) {
  return Container(
    margin: const EdgeInsets.all(8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: text,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                code,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  height: 1.45,
                  color: codeColor,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget studioCompactSlider(
  BuildContext context,
  String label,
  String val,
  double cur,
  double min,
  double max,
  ValueChanged<double> onChanged,
  Color text,
  Color muted,
) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
              child: Text(label, style: TextStyle(color: text, fontSize: 11))),
          Text(val,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontFamily: 'monospace', fontSize: 10.5, color: muted)),
        ],
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 2.5,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
        ),
        child: Slider(
          value: cur.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ),
    ],
  );
}

Widget studioTagChip(String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          fontFamily: 'JetBrainsMono',
          fontFamilyFallback: const ['Cairo', 'IBMPlexSansArabic'],
        ),
      ),
    );
