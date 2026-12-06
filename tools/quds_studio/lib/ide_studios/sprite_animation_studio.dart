/// 2D sprite sheet grid slicer, animation timeline, onion skin, and hitbox studio.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

// =============================================================================
// #6 — 2D Sprite Sheet Slicer, Animation Timeline, Onion Skin & Hitbox Studio
// =============================================================================

/// Generates clean Quds 1.2 `quds:game` sprite animation code.
String generateQudsSpriteCode({
  required String assetPath,
  required int cols,
  required int rows,
  required int fps,
  required String loopMode,
  required Rect hitbox,
}) {
  return '''use quds:game as game

heroSheet = game.spriteSheet(
  path: "$assetPath",
  columns: $cols,
  rows: $rows,
)

heroAnim = game.animation(
  sheet: heroSheet,
  fps: $fps,
  mode: "$loopMode",
  hitbox: map:
    "x": ${hitbox.left.toStringAsFixed(1)}
    "y": ${hitbox.top.toStringAsFixed(1)}
    "w": ${hitbox.width.toStringAsFixed(1)}
    "h": ${hitbox.height.toStringAsFixed(1)}
)
''';
}

/// Feature #6 — 2D Sprite Sheet Slicer & Animation Timeline Studio.
class QudsSpriteAnimationStudioWidget extends StatefulWidget {
  const QudsSpriteAnimationStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsSpriteAnimationStudioWidget> createState() =>
      _QudsSpriteAnimationStudioWidgetState();
}

class _QudsSpriteAnimationStudioWidgetState
    extends State<QudsSpriteAnimationStudioWidget> {
  final int _cols = 4;
  final int _rows = 2;
  int _fps = 12;
  int _currentFrame = 2;
  bool _playing = false;
  bool _onionSkin = true;
  bool _showHitbox = true;
  String _loopMode = 'loop';
  Timer? _timer;

  int get _totalFrames => _cols * _rows;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _timer?.cancel();
    if (_playing) {
      _timer = Timer.periodic(
        Duration(milliseconds: (1000 / _fps).round().clamp(40, 500)),
        (_) {
          if (!mounted) return;
          setState(() {
            _currentFrame = (_currentFrame + 1) % _totalFrames;
          });
        },
      );
    }
  }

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
    const hitbox = Rect.fromLTWH(16, 12, 32, 46);
    final code = generateQudsSpriteCode(
      assetPath: 'assets/hero_run_sheet.png',
      cols: _cols,
      rows: _rows,
      fps: _fps,
      loopMode: _loopMode,
      hitbox: hitbox,
    );

    return Material(
      key: const Key('ide_sprite_studio_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.animation_rounded,
                    size: 18, color: Color(0xFFF472B6)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو الرسوم المتحركة والـ Sprite Sheet لـ quds:game'
                        : '2D Sprite Sheet Slicer & Animation Timeline Studio',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FilterChip(
                  selected: _onionSkin,
                  label: Text(widget.arabic ? 'Onion Skin' : 'Onion Skin',
                      style: const TextStyle(fontSize: 11)),
                  onSelected: (v) => setState(() => _onionSkin = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  selected: _showHitbox,
                  label: Text(widget.arabic ? 'صندوق التصادم' : 'Hitbox',
                      style: const TextStyle(fontSize: 11)),
                  onSelected: (v) => setState(() => _showHitbox = v),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('ide_sprite_insert_code_btn'),
                  onPressed: () => widget.onInsertCode(code),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEC4899),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: Text(
                    widget.arabic
                        ? 'إدراج كود quds:game'
                        : 'Insert Sprite Code',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                // Grid Slicer sheet view
                Expanded(
                  flex: 4,
                  child: Container(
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.arabic
                                    ? 'شريحة الرسوم ($_cols×$_rows = $_totalFrames إطار)'
                                    : 'Grid Slicer ($_cols×$_rows = $_totalFrames frames)',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text('$_fps FPS',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  color: Color(0xFFF472B6),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                )),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: CustomPaint(
                            painter: _SpriteSheetGridPainter(
                              cols: _cols,
                              rows: _rows,
                              selectedFrame: _currentFrame,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text('FPS:',
                                style: TextStyle(color: muted, fontSize: 11)),
                            Expanded(
                              child: Slider(
                                value: _fps.toDouble(),
                                min: 4,
                                max: 24,
                                divisions: 20,
                                onChanged: (v) =>
                                    setState(() => _fps = v.round()),
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('loop',
                                  style: TextStyle(fontSize: 10.5)),
                              selected: _loopMode == 'loop',
                              onSelected: (_) =>
                                  setState(() => _loopMode = 'loop'),
                            ),
                            const SizedBox(width: 4),
                            ChoiceChip(
                              label: const Text('pingpong',
                                  style: TextStyle(fontSize: 10.5)),
                              selected: _loopMode == 'pingpong',
                              onSelected: (_) =>
                                  setState(() => _loopMode = 'pingpong'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Live Viewport + Controls
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.arabic
                                    ? 'معاينة الحركة — F${_currentFrame + 1}'
                                    : 'Live Preview — F${_currentFrame + 1}',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() {
                                _currentFrame =
                                    (_currentFrame - 1 + _totalFrames) %
                                        _totalFrames;
                              }),
                              icon: const Icon(Icons.skip_previous, size: 17),
                            ),
                            FilledButton(
                              key: const Key('ide_sprite_play_btn'),
                              onPressed: _togglePlay,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFEC4899),
                                minimumSize: const Size(34, 30),
                                padding: EdgeInsets.zero,
                              ),
                              child: Icon(
                                _playing ? Icons.pause : Icons.play_arrow,
                                size: 17,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() {
                                _currentFrame =
                                    (_currentFrame + 1) % _totalFrames;
                              }),
                              icon: const Icon(Icons.skip_next, size: 17),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A0F18),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: CustomPaint(
                              painter: _SpriteLiveStagePainter(
                                frame: _currentFrame,
                                totalFrames: _totalFrames,
                                onionSkin: _onionSkin,
                                showHitbox: _showHitbox,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Timeline Filmstrip
                        SizedBox(
                          height: 44,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _totalFrames,
                            itemBuilder: (ctx, i) {
                              final active = i == _currentFrame;
                              return InkWell(
                                onTap: () => setState(() => _currentFrame = i),
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  width: 44,
                                  margin: const EdgeInsets.only(right: 6),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? const Color(0xFFEC4899)
                                            .withValues(alpha: 0.25)
                                        : Colors.black.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: active
                                          ? const Color(0xFFEC4899)
                                          : border,
                                      width: active ? 2 : 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'F${i + 1}',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                      color: active
                                          ? const Color(0xFFF472B6)
                                          : text,
                                    ),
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
                // Generated Quds Code Panel
                Expanded(
                  flex: 3,
                  child: Container(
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
                          widget.arabic
                              ? 'كود quds:game المولّد'
                              : 'Generated quds:game Code',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            child: SelectableText(
                              code,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11.5,
                                height: 1.45,
                                color: Color(0xFF7DD3FC),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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

void _drawHeroSprite(
  Canvas canvas,
  Offset center,
  double scale,
  int frame,
  double opacity,
) {
  final phase = (frame / 8.0) * math.pi * 2;
  final bob = math.sin(phase * 2) * 3.5 * scale;
  final legSwing = math.sin(phase) * 9.0 * scale;
  final armSwing = -math.sin(phase) * 7.0 * scale;

  final bodyPaint = Paint()
    ..color = const Color(0xFF38BDF8).withValues(alpha: opacity);
  final accentPaint = Paint()
    ..color = const Color(0xFFF472B6).withValues(alpha: opacity);
  final visorPaint = Paint()
    ..color = const Color(0xFFFEF08A).withValues(alpha: opacity);
  final limbPaint = Paint()
    ..color = const Color(0xFF94A3B8).withValues(alpha: opacity)
    ..strokeWidth = 4.2 * scale
    ..strokeCap = StrokeCap.round;

  final c = Offset(center.dx, center.dy + bob);
  // Cape
  final cape = Path()
    ..moveTo(c.dx - 7 * scale, c.dy - 6 * scale)
    ..lineTo(c.dx - (20 + math.cos(phase) * 5) * scale, c.dy + 12 * scale)
    ..lineTo(c.dx - 5 * scale, c.dy + 10 * scale)
    ..close();
  canvas.drawPath(cape, accentPaint);

  // Legs
  canvas.drawLine(Offset(c.dx - 4 * scale, c.dy + 12 * scale),
      Offset(c.dx - 4 * scale + legSwing, c.dy + 26 * scale), limbPaint);
  canvas.drawLine(Offset(c.dx + 4 * scale, c.dy + 12 * scale),
      Offset(c.dx + 4 * scale - legSwing, c.dy + 26 * scale), limbPaint);

  // Torso
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 18 * scale, height: 22 * scale),
      Radius.circular(5 * scale),
    ),
    bodyPaint,
  );
  // Head + Visor
  canvas.drawCircle(Offset(c.dx, c.dy - 18 * scale), 10 * scale, bodyPaint);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx + 4 * scale, c.dy - 19 * scale),
        width: 9 * scale,
        height: 4.5 * scale,
      ),
      Radius.circular(2 * scale),
    ),
    visorPaint,
  );
  // Arm
  canvas.drawLine(Offset(c.dx + 2 * scale, c.dy - 2 * scale),
      Offset(c.dx + 8 * scale + armSwing, c.dy + 8 * scale), limbPaint);
}

class _SpriteSheetGridPainter extends CustomPainter {
  const _SpriteSheetGridPainter({
    required this.cols,
    required this.rows,
    required this.selectedFrame,
  });

  final int cols;
  final int rows;
  final int selectedFrame;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF0A0F18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      bg,
    );
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final gridPaint = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        final rect = Rect.fromLTWH(c * cellW, r * cellH, cellW, cellH);
        if (idx == selectedFrame) {
          canvas.drawRect(
            rect,
            Paint()..color = const Color(0xFFEC4899).withValues(alpha: 0.2),
          );
        }
        _drawHeroSprite(canvas, rect.center, 0.72, idx, 1.0);
        canvas.drawRect(rect, gridPaint);
        if (idx == selectedFrame) {
          canvas.drawRect(
            rect.deflate(1),
            Paint()
              ..color = const Color(0xFFEC4899)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpriteSheetGridPainter oldDelegate) =>
      oldDelegate.selectedFrame != selectedFrame ||
      oldDelegate.cols != cols ||
      oldDelegate.rows != rows;
}

class _SpriteLiveStagePainter extends CustomPainter {
  const _SpriteLiveStagePainter({
    required this.frame,
    required this.totalFrames,
    required this.onionSkin,
    required this.showHitbox,
  });

  final int frame;
  final int totalFrames;
  final bool onionSkin;
  final bool showHitbox;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle checker background
    final gridPaint = Paint()..color = const Color(0xFF131C2B);
    const step = 18.0;
    for (var y = 0.0; y < size.height; y += step) {
      for (var x = 0.0; x < size.width; x += step) {
        if (((x ~/ step) + (y ~/ step)).isEven) {
          canvas.drawRect(Rect.fromLTWH(x, y, step, step), gridPaint);
        }
      }
    }
    final center = Offset(size.width / 2, size.height / 2 + 8);
    // Ground line
    canvas.drawLine(
      Offset(20, center.dy + 56),
      Offset(size.width - 20, center.dy + 56),
      Paint()
        ..color = const Color(0xFF334155)
        ..strokeWidth = 1.5,
    );
    if (onionSkin) {
      final prev = (frame - 1 + totalFrames) % totalFrames;
      _drawHeroSprite(canvas, center - const Offset(10, 0), 2.0, prev, 0.28);
    }
    _drawHeroSprite(canvas, center, 2.0, frame, 1.0);

    if (showHitbox) {
      final box = Rect.fromCenter(
          center: center - const Offset(0, 6), width: 62, height: 108);
      canvas.drawRect(
        box,
        Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.14),
      );
      canvas.drawRect(
        box,
        Paint()
          ..color = const Color(0xFF10B981)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpriteLiveStagePainter oldDelegate) =>
      oldDelegate.frame != frame ||
      oldDelegate.onionSkin != onionSkin ||
      oldDelegate.showHitbox != showHitbox;
}
