/// Vector icon and SVG studio with 4-size multi-resolution preview.
library;

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

// =============================================================================
// #4 — Vector Icon & SVG Studio (4-Size Live Preview + `.qapp` Icon / `ui.svg`)
// =============================================================================

/// Builds a crisp self-contained SVG string for a customizable icon badge.
String buildCustomQudsSvg({
  required String shape, // shield, rocket, spark, diamond
  required String bgStartHex,
  required String bgEndHex,
  required String fgHex,
  required double cornerRadius,
  required double strokeWidth,
}) {
  final innerPath = switch (shape) {
    'rocket' =>
      '<path d="M64 24 C78 36 84 56 80 78 L64 92 L48 78 C44 56 50 36 64 24 Z" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
    'spark' =>
      '<path d="M64 22 L74 54 L106 64 L74 74 L64 106 L54 74 L22 64 L54 54 Z" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
    'diamond' =>
      '<polygon points="64,22 102,64 64,106 26,64" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
    _ =>
      '<path d="M64 22 L96 36 V64 C96 86 82 99 64 106 C46 99 32 86 32 64 V36 Z" fill="none" stroke="$fgHex" stroke-width="$strokeWidth" stroke-linejoin="round"/>',
  };
  return '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="128" height="128">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="$bgStartHex"/>
      <stop offset="100%" stop-color="$bgEndHex"/>
    </linearGradient>
  </defs>
  <rect x="4" y="4" width="120" height="120" rx="${cornerRadius.round()}" fill="url(#g)"/>
  $innerPath
</svg>''';
}

class QudsVectorSvgStudioWidget extends StatefulWidget {
  const QudsVectorSvgStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onSaveSvg,
    required this.onInsertUiSvg,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onSaveSvg;
  final ValueChanged<String> onInsertUiSvg;
  final VoidCallback onClose;

  @override
  State<QudsVectorSvgStudioWidget> createState() =>
      _QudsVectorSvgStudioWidgetState();
}

class _QudsVectorSvgStudioWidgetState extends State<QudsVectorSvgStudioWidget> {
  String _shape = 'spark';
  Color _bgStart = const Color(0xFF0EA5E9);
  Color _bgEnd = const Color(0xFF7C3AED);
  final Color _fg = const Color(0xFFFFFFFF);
  double _radius = 28;
  double _stroke = 6;
  String? _savedNote;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final svg = buildCustomQudsSvg(
      shape: _shape,
      bgStartHex: studioColorToHex(_bgStart),
      bgEndHex: studioColorToHex(_bgEnd),
      fgHex: studioColorToHex(_fg),
      cornerRadius: _radius,
      strokeWidth: _stroke,
    );

    return Material(
      key: const Key('ide_svg_studio_view'),
      color: bg,
      child: Column(
        children: [
          studioHeaderBar(
            icon: Icons.draw_rounded,
            accent: const Color(0xFF38BDF8),
            title: widget.arabic
                ? 'استوديو الأيقونات المتجهة وملفات SVG (.qapp Icon Studio)'
                : 'Vector Icon & SVG Studio',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilledButton.icon(
                key: const Key('ide_svg_save_btn'),
                onPressed: () {
                  widget.onSaveSvg(svg);
                  setState(() => _savedNote = widget.arabic
                      ? '✓ تم حفظ assets/app_icon.svg بنجاح'
                      : '✓ Saved assets/app_icon.svg');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.save_alt_rounded, size: 14),
                label: Text(widget.arabic ? 'حفظ icon.svg' : 'Save SVG',
                    style: const TextStyle(fontSize: 11.5)),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: () => widget.onInsertUiSvg(
                    'ui.svg(path: "assets/app_icon.svg", size: 64)\n'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.code_rounded, size: 14),
                label: const Text('ui.svg()', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          if (_savedNote != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(_savedNote!,
                  style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: Row(
              children: [
                // Controls
                SizedBox(
                  width: 245,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.arabic ? 'الشكل المتجه' : 'Vector Glyph',
                              style: TextStyle(
                                  color: text,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final s in [
                                ('spark', 'Spark'),
                                ('shield', 'Shield'),
                                ('rocket', 'Rocket'),
                                ('diamond', 'Diamond'),
                              ])
                                ChoiceChip(
                                  label: Text(s.$2,
                                      style: const TextStyle(fontSize: 11)),
                                  selected: _shape == s.$1,
                                  onSelected: (_) =>
                                      setState(() => _shape = s.$1),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                              widget.arabic ? 'تدرج الألوان' : 'Gradient Theme',
                              style: TextStyle(
                                  color: text,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final pair in [
                                (
                                  const Color(0xFF0EA5E9),
                                  const Color(0xFF7C3AED)
                                ),
                                (
                                  const Color(0xFF10B981),
                                  const Color(0xFF0284C7)
                                ),
                                (
                                  const Color(0xFFF59E0B),
                                  const Color(0xFFEF4444)
                                ),
                                (
                                  const Color(0xFFEC4899),
                                  const Color(0xFF6366F1)
                                ),
                              ])
                                InkWell(
                                  onTap: () => setState(() {
                                    _bgStart = pair.$1;
                                    _bgEnd = pair.$2;
                                  }),
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                          colors: [pair.$1, pair.$2]),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.white54),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          studioCompactSlider(
                            context,
                            widget.arabic ? 'انحناء الزوايا' : 'Corner Radius',
                            '${_radius.round()} px',
                            _radius,
                            4,
                            56,
                            (v) => setState(() => _radius = v),
                            text,
                            muted,
                          ),
                          studioCompactSlider(
                            context,
                            widget.arabic ? 'سماكة الخط' : 'Stroke Width',
                            '${_stroke.toStringAsFixed(1)} px',
                            _stroke,
                            2,
                            12,
                            (v) => setState(() => _stroke = v),
                            text,
                            muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // 4-size live preview stage
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          widget.arabic
                              ? 'معاينة فورية بـ 4 مقاسات (128 / 64 / 32 / 16px)'
                              : 'Multi-Size Live Preview (128 / 64 / 32 / 16px)',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 22,
                          runSpacing: 16,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final sz in [128.0, 64.0, 32.0, 16.0])
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: sz,
                                    height: sz,
                                    child: CustomPaint(
                                      painter: _VectorBadgePreviewPainter(
                                        shape: _shape,
                                        bgStart: _bgStart,
                                        bgEnd: _bgEnd,
                                        fg: _fg,
                                        radiusRatio: _radius / 128.0,
                                        strokeRatio: _stroke / 128.0,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text('${sz.round()}px',
                                      style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5,
                                          color: muted)),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Raw SVG
                Expanded(
                  flex: 4,
                  child: studioCodeSidePanel(
                    title: widget.arabic ? 'كود SVG الحي' : 'Live SVG Markup',
                    code: svg,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF7DD3FC),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VectorBadgePreviewPainter extends CustomPainter {
  const _VectorBadgePreviewPainter({
    required this.shape,
    required this.bgStart,
    required this.bgEnd,
    required this.fg,
    required this.radiusRatio,
    required this.strokeRatio,
  });

  final String shape;
  final Color bgStart;
  final Color bgEnd;
  final Color fg;
  final double radiusRatio;
  final double strokeRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.width * radiusRatio),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bgStart, bgEnd],
        ).createShader(rect),
    );
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * strokeRatio).clamp(1.2, 10.0)
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    if (shape == 'spark') {
      path
        ..moveTo(w * 0.5, h * 0.17)
        ..lineTo(w * 0.58, h * 0.42)
        ..lineTo(w * 0.83, h * 0.5)
        ..lineTo(w * 0.58, h * 0.58)
        ..lineTo(w * 0.5, h * 0.83)
        ..lineTo(w * 0.42, h * 0.58)
        ..lineTo(w * 0.17, h * 0.5)
        ..lineTo(w * 0.42, h * 0.42)
        ..close();
    } else if (shape == 'diamond') {
      path
        ..moveTo(w * 0.5, h * 0.17)
        ..lineTo(w * 0.8, h * 0.5)
        ..lineTo(w * 0.5, h * 0.83)
        ..lineTo(w * 0.2, h * 0.5)
        ..close();
    } else if (shape == 'rocket') {
      path
        ..moveTo(w * 0.5, h * 0.18)
        ..quadraticBezierTo(w * 0.68, h * 0.36, w * 0.62, h * 0.62)
        ..lineTo(w * 0.5, h * 0.74)
        ..lineTo(w * 0.38, h * 0.62)
        ..quadraticBezierTo(w * 0.32, h * 0.36, w * 0.5, h * 0.18)
        ..close();
    } else {
      path
        ..moveTo(w * 0.5, h * 0.18)
        ..lineTo(w * 0.76, h * 0.29)
        ..lineTo(w * 0.76, h * 0.52)
        ..quadraticBezierTo(w * 0.76, h * 0.75, w * 0.5, h * 0.83)
        ..quadraticBezierTo(w * 0.24, h * 0.75, w * 0.24, h * 0.52)
        ..lineTo(w * 0.24, h * 0.29)
        ..close();
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _VectorBadgePreviewPainter oldDelegate) => true;
}
