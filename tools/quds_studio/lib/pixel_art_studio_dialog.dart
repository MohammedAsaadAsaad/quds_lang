/// Built-in 16×16 Pixel Art Mini-Editor & Image Asset Importer for Quds Studio.
///
/// Lets developers paint crisp pixel sprites (Hero, Coin, Crate, Sword, Heart,
/// etc.), generate procedural textures (`grass`, `brick`, `wood`, `stone`,
/// `metal`, `target`), or paste an image Data URI / Base64 payload and save it
/// directly into the project's `assets/` folder with a 1-tap code snippet
/// insertion (`sc.sprite(...)` or `texture: "assets/..."`).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

/// Result returned when the user saves an image/sprite into `assets/`.
class QudsPixelArtSaveResult {
  const QudsPixelArtSaveResult({
    required this.assetPath,
    required this.bytes,
    this.insertSnippet,
  });

  final String assetPath;
  final Uint8List bytes;
  final String? insertSnippet;
}

/// Opens the built-in Pixel Art Studio & Image Asset Importer modal dialog.
Future<QudsPixelArtSaveResult?> showQudsPixelArtStudioDialog({
  required BuildContext context,
  required bool isArabic,
  required bool isDark,
}) {
  return showDialog<QudsPixelArtSaveResult>(
    context: context,
    builder: (ctx) => _QudsPixelArtStudioDialog(
      isArabic: isArabic,
      isDark: isDark,
    ),
  );
}

class _QudsPixelArtStudioDialog extends StatefulWidget {
  const _QudsPixelArtStudioDialog({
    required this.isArabic,
    required this.isDark,
  });

  final bool isArabic;
  final bool isDark;

  @override
  State<_QudsPixelArtStudioDialog> createState() =>
      _QudsPixelArtStudioDialogState();
}

class _QudsPixelArtStudioDialogState extends State<_QudsPixelArtStudioDialog>
    with SingleTickerProviderStateMixin {
  static const int _gridSize = 16;
  static const List<Color> _palette = <Color>[
    Color(0xFF0F172A),
    Color(0xFFFFFFFF),
    Color(0xFFEF4444),
    Color(0xFFF97316),
    Color(0xFFFACC15),
    Color(0xFF22C55E),
    Color(0xFF10B981),
    Color(0xFF38BDF8),
    Color(0xFF2563EB),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF78350F),
    Color(0xFFD97706),
    Color(0xFFFDE68A),
    Color(0xFF64748B),
    Color(0xFF1E293B),
  ];

  late final TabController _tabs;
  late List<Color?> _pixels;
  final List<List<Color?>> _undoStack = <List<Color?>>[];
  Color _selectedColor = const Color(0xFF38BDF8);
  bool _eraser = false;
  bool _mirrorX = false;
  bool _fillMode = false;
  final TextEditingController _fileNameCtrl =
      TextEditingController(text: 'my_sprite.bmp');

  // Procedural texture tab
  String _procStyle = 'brick';
  Color _procMain = const Color(0xFFB45309);
  Color _procAccent = const Color(0xFF78350F);

  // Import Data URI / Base64 tab
  final TextEditingController _importCtrl = TextEditingController();
  String? _importError;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _pixels = List<Color?>.filled(_gridSize * _gridSize, null);
    _applyStamp('hero');
  }

  @override
  void dispose() {
    _tabs.dispose();
    _fileNameCtrl.dispose();
    _importCtrl.dispose();
    super.dispose();
  }

  void _pushUndo() {
    _undoStack.add(List<Color?>.from(_pixels));
    if (_undoStack.length > 24) _undoStack.removeAt(0);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() => _pixels = _undoStack.removeLast());
  }

  void _paintCell(int r, int c) {
    if (r < 0 || r >= _gridSize || c < 0 || c >= _gridSize) return;
    final paintColor = _eraser ? null : _selectedColor;
    if (_fillMode) {
      _pushUndo();
      final target = _pixels[r * _gridSize + c];
      if (target == paintColor) return;
      final q = <(int, int)>[(r, c)];
      final seen = <int>{r * _gridSize + c};
      setState(() {
        while (q.isNotEmpty) {
          final (cr, cc) = q.removeLast();
          _pixels[cr * _gridSize + cc] = paintColor;
          for (final (dr, dc) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
            final nr = cr + dr;
            final nc = cc + dc;
            if (nr >= 0 && nr < _gridSize && nc >= 0 && nc < _gridSize) {
              final idx = nr * _gridSize + nc;
              if (!seen.contains(idx) && _pixels[idx] == target) {
                seen.add(idx);
                q.add((nr, nc));
              }
            }
          }
        }
      });
      return;
    }

    final idx = r * _gridSize + c;
    final mIdx = r * _gridSize + (_gridSize - 1 - c);
    if (_pixels[idx] == paintColor &&
        (!_mirrorX || _pixels[mIdx] == paintColor)) {
      return;
    }
    setState(() {
      _pixels[idx] = paintColor;
      if (_mirrorX) _pixels[mIdx] = paintColor;
    });
  }

  void _applyStamp(String name) {
    _pushUndo();
    final next = List<Color?>.filled(_gridSize * _gridSize, null);
    void set(int r, int c, Color col) {
      if (r >= 0 && r < _gridSize && c >= 0 && c < _gridSize) {
        next[r * _gridSize + c] = col;
      }
    }

    switch (name) {
      case 'hero':
        const cap = Color(0xFFEF4444);
        const skin = Color(0xFFFDE68A);
        const suit = Color(0xFF2563EB);
        const boot = Color(0xFF78350F);
        const eye = Color(0xFF0F172A);
        for (var c = 5; c <= 10; c++) {
          set(1, c, cap);
          set(2, c, cap);
        }
        for (var c = 4; c <= 12; c++) {
          set(3, c, cap);
        }
        for (var r = 4; r <= 6; r++) {
          for (var c = 5; c <= 10; c++) {
            set(r, c, skin);
          }
        }
        set(5, 6, eye);
        set(5, 9, eye);
        for (var r = 7; r <= 11; r++) {
          for (var c = 4; c <= 11; c++) {
            set(r, c, (c == 4 || c == 11) ? cap : suit);
          }
        }
        set(8, 6, const Color(0xFFFACC15));
        set(8, 9, const Color(0xFFFACC15));
        for (var r = 12; r <= 14; r++) {
          for (var c = 5; c <= 7; c++) {
            set(r, c, r == 14 ? boot : suit);
          }
          for (var c = 8; c <= 10; c++) {
            set(r, c, r == 14 ? boot : suit);
          }
        }
      case 'coin':
        const gold = Color(0xFFFACC15);
        const rim = Color(0xFFD97706);
        const shine = Color(0xFFFFFFFF);
        for (var r = 2; r <= 13; r++) {
          for (var c = 3; c <= 12; c++) {
            final dx = c - 7.5;
            final dy = r - 7.5;
            final d = dx * dx + dy * dy;
            if (d <= 28) {
              set(r, c, d > 19 ? rim : gold);
            }
          }
        }
        for (var r = 5; r <= 10; r++) {
          set(r, 7, shine);
          set(r, 8, rim);
        }
      case 'heart':
        const red = Color(0xFFEF4444);
        const hi = Color(0xFFEC4899);
        const pattern = [
          '................',
          '................',
          '...###....###...',
          '..#####..#####..',
          '.##*###########.',
          '.#*############.',
          '.##############.',
          '..############..',
          '...##########...',
          '....########....',
          '.....######.....',
          '......####......',
          '.......##.......',
        ];
        for (var r = 0; r < pattern.length; r++) {
          for (var c = 0; c < pattern[r].length; c++) {
            if (pattern[r][c] == '#') set(r, c, red);
            if (pattern[r][c] == '*') set(r, c, hi);
          }
        }
      case 'star':
        const y = Color(0xFFFACC15);
        const o = Color(0xFFF97316);
        const pat = [
          '.......##.......',
          '.......##.......',
          '......####......',
          '......####......',
          '.##############.',
          '..############..',
          '...##########...',
          '....########....',
          '....########....',
          '...####..####...',
          '..###......###..',
          '..##........##..',
        ];
        for (var r = 0; r < pat.length; r++) {
          for (var c = 0; c < pat[r].length; c++) {
            if (pat[r][c] == '#') set(r + 2, c, (r + c) % 4 == 0 ? o : y);
          }
        }
      case 'sword':
        const blade = Color(0xFF38BDF8);
        const edge = Color(0xFFFFFFFF);
        const hilt = Color(0xFFFACC15);
        const grip = Color(0xFF78350F);
        for (var i = 2; i <= 10; i++) {
          set(i, 15 - i, blade);
          set(i - 1, 15 - i, edge);
          set(i, 14 - i, blade);
        }
        set(10, 4, hilt);
        set(11, 5, hilt);
        set(12, 6, hilt);
        set(12, 4, grip);
        set(13, 3, grip);
        set(14, 2, hilt);
      case 'crate':
        const wood = Color(0xFFD97706);
        const dark = Color(0xFF78350F);
        for (var r = 1; r <= 14; r++) {
          for (var c = 1; c <= 14; c++) {
            final border = r <= 2 || r >= 13 || c <= 2 || c >= 13;
            final diag = (r == c) || (r + c == 15);
            set(r, c, (border || diag) ? dark : wood);
          }
        }
    }
    setState(() {
      _pixels = next;
      _fileNameCtrl.text = '$name.bmp';
    });
  }

  /// Encodes the 16×16 pixel grid into a crisp 64×64 (4× upscaled) 24-bit BMP.
  Uint8List _encodeGridBmp() {
    const scale = 4;
    const w = _gridSize * scale;
    const h = _gridSize * scale;
    final rowStride = ((w * 3 + 3) ~/ 4) * 4;
    final pixelBytes = rowStride * h;
    final fileSize = 54 + pixelBytes;
    final out = Uint8List(fileSize);
    final bd = ByteData.view(out.buffer);
    out[0] = 0x42; // B
    out[1] = 0x4D; // M
    bd.setUint32(2, fileSize, Endian.little);
    bd.setUint32(10, 54, Endian.little);
    bd.setUint32(14, 40, Endian.little);
    bd.setInt32(18, w, Endian.little);
    bd.setInt32(22, h, Endian.little);
    bd.setUint16(26, 1, Endian.little);
    bd.setUint16(28, 24, Endian.little);
    bd.setUint32(34, pixelBytes, Endian.little);

    for (var y = 0; y < h; y++) {
      final srcRow = (_gridSize - 1) - (y ~/ scale);
      final rowOff = 54 + y * rowStride;
      for (var x = 0; x < w; x++) {
        final srcCol = x ~/ scale;
        final col =
            _pixels[srcRow * _gridSize + srcCol] ?? const Color(0xFF0F172A);
        final off = rowOff + x * 3;
        out[off] = (col.b * 255.0).round() & 0xFF;
        out[off + 1] = (col.g * 255.0).round() & 0xFF;
        out[off + 2] = (col.r * 255.0).round() & 0xFF;
      }
    }
    return out;
  }

  String _colorHex(Color c) {
    final r = (c.r * 255.0).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255.0).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255.0).round().toRadixString(16).padLeft(2, '0');
    return '#$r$g$b'.toUpperCase();
  }

  String _normalizedAssetPath(String rawName, {String fallbackExt = '.bmp'}) {
    var clean = rawName.trim().replaceAll('\\', '/');
    if (clean.isEmpty) clean = 'custom_asset$fallbackExt';
    if (!clean.contains('.')) clean = '$clean$fallbackExt';
    if (!clean.startsWith('assets/')) clean = 'assets/$clean';
    return clean;
  }

  void _finishSave({required bool insertIntoCode}) {
    Uint8List bytes;
    String path;

    if (_tabs.index == 0) {
      bytes = _encodeGridBmp();
      path = _normalizedAssetPath(_fileNameCtrl.text);
    } else if (_tabs.index == 1) {
      bytes = generateQudsProceduralTextureBmp(
        _procStyle,
        size: 64,
        color: _colorHex(_procMain),
        accent: _colorHex(_procAccent),
      );
      path = _normalizedAssetPath(
        _fileNameCtrl.text.trim().isEmpty
            ? '${_procStyle}_tex.bmp'
            : _fileNameCtrl.text,
      );
    } else {
      final raw = _importCtrl.text.trim();
      if (raw.isEmpty) {
        setState(() {
          _importError = widget.isArabic
              ? 'الرجاء لصق رابط Data URI أو Base64 لصورة PNG/JPG/BMP.'
              : 'Please paste a PNG/JPG/BMP Data URI or Base64 string.';
        });
        return;
      }
      try {
        var b64 = raw;
        var ext = '.png';
        final commaIdx = raw.indexOf(',');
        if (raw.startsWith('data:image/') && commaIdx > 0) {
          final hdr = raw.substring(5, commaIdx).toLowerCase();
          if (hdr.contains('jpeg') || hdr.contains('jpg')) {
            ext = '.jpg';
          } else if (hdr.contains('bmp')) {
            ext = '.bmp';
          }
          b64 = raw.substring(commaIdx + 1);
        }
        bytes = base64Decode(b64.replaceAll(RegExp(r'\s+'), ''));
        if (bytes.length < 16) {
          throw const FormatException('Too short');
        }
        path = _normalizedAssetPath(_fileNameCtrl.text, fallbackExt: ext);
      } catch (_) {
        setState(() {
          _importError = widget.isArabic
              ? 'صيغة Base64/Data URI غير صالحة.'
              : 'Invalid Base64 / Data URI image payload.';
        });
        return;
      }
    }

    final snippet = insertIntoCode
        ? (_tabs.index == 1
            ? 'texture: "$path"'
            : 'sc.sprite("my_sprite", [0.0, 0.0], 1.8, 1.8, image: "$path")')
        : null;

    Navigator.of(context).pop(QudsPixelArtSaveResult(
      assetPath: path,
      bytes: bytes,
      insertSnippet: snippet,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? const Color(0xFF0F172A) : Colors.white;
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final sub =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    return Dialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 670),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.brush_rounded, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isArabic
                          ? '🎨 استوديو الصور والـ Pixel Art (assets/)'
                          : '🎨 Pixel Art & Image Asset Studio (assets/)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              TabBar(
                controller: _tabs,
                isScrollable: true,
                labelStyle:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                tabs: [
                  Tab(
                      text: widget.isArabic
                          ? '🎨 رسم Pixel Art'
                          : '🎨 Pixel Art'),
                  Tab(
                      text: widget.isArabic
                          ? '🧱 مولّد خامات 3D/2D'
                          : '🧱 Textures'),
                  Tab(
                      text: widget.isArabic
                          ? '📥 استيراد صورة'
                          : '📥 Import Image'),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _buildPixelTab(fg, sub),
                    _buildProceduralTab(fg, sub),
                    _buildImportTab(fg, sub),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _fileNameCtrl,
                style: TextStyle(fontSize: 12.5, color: fg),
                decoration: InputDecoration(
                  prefixText: 'assets/',
                  labelText:
                      widget.isArabic ? 'اسم ملف الصورة' : 'Image filename',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _finishSave(insertIntoCode: false),
                    icon: const Icon(Icons.save_rounded, size: 16),
                    label: Text(
                        widget.isArabic ? 'حفظ في assets/' : 'Save to assets/'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _finishSave(insertIntoCode: true),
                    icon:
                        const Icon(Icons.add_photo_alternate_rounded, size: 16),
                    label: Text(widget.isArabic
                        ? 'حفظ وإدراج السطر في الكود'
                        : 'Save & Insert into Code'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPixelTab(Color fg, Color sub) {
    return SingleChildScrollView(
      child: Column(
        children: [
          // Quick Stamps
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (final st in const [
                ('hero', '🦸 بطل'),
                ('coin', '🪙 عملة'),
                ('heart', '❤️ قلب'),
                ('star', '⭐ نجمة'),
                ('sword', '⚔️ سيف'),
                ('crate', '📦 صندوق'),
              ])
                ActionChip(
                  label: Text(st.$2, style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _applyStamp(st.$1),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // Drawing Tools
          Wrap(
            spacing: 6,
            alignment: WrapAlignment.center,
            children: [
              ChoiceChip(
                label: Text(widget.isArabic ? '✏️ قلم' : '✏️ Pen',
                    style: const TextStyle(fontSize: 11)),
                selected: !_eraser && !_fillMode,
                onSelected: (_) => setState(() {
                  _eraser = false;
                  _fillMode = false;
                }),
              ),
              ChoiceChip(
                label: Text(widget.isArabic ? '🪣 تعبئة' : '🪣 Fill',
                    style: const TextStyle(fontSize: 11)),
                selected: _fillMode,
                onSelected: (_) => setState(() {
                  _eraser = false;
                  _fillMode = true;
                }),
              ),
              ChoiceChip(
                label: Text(widget.isArabic ? '🧽 ممحاة' : '🧽 Erase',
                    style: const TextStyle(fontSize: 11)),
                selected: _eraser,
                onSelected: (_) => setState(() {
                  _eraser = true;
                  _fillMode = false;
                }),
              ),
              FilterChip(
                label: Text(widget.isArabic ? '🪞 تماثل' : '🪞 Mirror',
                    style: const TextStyle(fontSize: 11)),
                selected: _mirrorX,
                onSelected: (v) => setState(() => _mirrorX = v),
              ),
              IconButton(
                tooltip: widget.isArabic ? 'تراجع' : 'Undo',
                onPressed: _undoStack.isNotEmpty ? _undo : null,
                icon: const Icon(Icons.undo_rounded, size: 18),
              ),
              IconButton(
                tooltip: widget.isArabic ? 'مسح الكل' : 'Clear',
                onPressed: () {
                  _pushUndo();
                  setState(() => _pixels =
                      List<Color?>.filled(_gridSize * _gridSize, null));
                },
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Interactive 16x16 Pixel Grid
          LayoutBuilder(
            builder: (ctx, box) {
              final gridPx = box.maxWidth.clamp(200.0, 256.0);
              void handleAt(Offset local) {
                final c = (local.dx / gridPx * _gridSize).floor();
                final r = (local.dy / gridPx * _gridSize).floor();
                _paintCell(r, c);
              }

              return Center(
                child: GestureDetector(
                  onPanStart: (d) {
                    _pushUndo();
                    handleAt(d.localPosition);
                  },
                  onPanUpdate: (d) => handleAt(d.localPosition),
                  onTapDown: (d) {
                    _pushUndo();
                    handleAt(d.localPosition);
                  },
                  child: Container(
                    width: gridPx,
                    height: gridPx,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B1120),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: const Color(0xFF38BDF8), width: 1.5),
                    ),
                    child: CustomPaint(
                      painter: _PixelGridPainter(
                        pixels: _pixels,
                        gridSize: _gridSize,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          // Color Swatch Palette
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final c in _palette)
                GestureDetector(
                  onTap: () => setState(() {
                    _selectedColor = c;
                    _eraser = false;
                  }),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: !_eraser && _selectedColor == c
                            ? const Color(0xFF38BDF8)
                            : Colors.white38,
                        width: !_eraser && _selectedColor == c ? 2.6 : 1.0,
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

  Widget _buildProceduralTab(Color fg, Color sub) {
    const styles = <(String, String)>[
      ('grass', '🌿 عشب'),
      ('brick', '🧱 طوب'),
      ('wood', '🪵 خشب'),
      ('crate', '📦 صندوق'),
      ('stone', '🪨 حجر'),
      ('marble', '🏛️ رخام'),
      ('metal', '⚙️ معدن'),
      ('target', '🎯 هدف'),
      ('checker', '🏁 شطرنج'),
      ('tiles', '🔲 بلاط'),
    ];
    final previewBytes = generateQudsProceduralTextureBmp(
      _procStyle,
      size: 64,
      color: _colorHex(_procMain),
      accent: _colorHex(_procAccent),
    );

    return SingleChildScrollView(
      child: Column(
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final (st, lbl) in styles)
                ChoiceChip(
                  label: Text(lbl, style: const TextStyle(fontSize: 11.5)),
                  selected: _procStyle == st,
                  onSelected: (_) => setState(() {
                    _procStyle = st;
                    _fileNameCtrl.text = '${st}_tex.bmp';
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              previewBytes,
              width: 140,
              height: 140,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.none,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.isArabic ? 'اللون الأساسي:' : 'Primary Color:',
            style: TextStyle(fontSize: 11.5, color: sub),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final c in _palette.take(10))
                GestureDetector(
                  onTap: () => setState(() => _procMain = c),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _procMain == c ? Colors.white : Colors.white24,
                        width: _procMain == c ? 2.5 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            widget.isArabic ? 'لون التفاصيل:' : 'Accent Color:',
            style: TextStyle(fontSize: 11.5, color: sub),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final c in _palette.skip(6))
                GestureDetector(
                  onTap: () => setState(() => _procAccent = c),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _procAccent == c ? Colors.white : Colors.white24,
                        width: _procAccent == c ? 2.5 : 1,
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

  Widget _buildImportTab(Color fg, Color sub) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.isArabic
                ? 'الصق رابط Data URI (مثل data:image/png;base64,...) أو بيانات Base64 لأي صورة PNG / JPG / BMP ليتم حفظها فوراً داخل مجلد assets/.'
                : 'Paste any PNG / JPG / BMP Data URI (`data:image/png;base64,...`) or raw Base64 payload to save directly into `assets/`.',
            style: TextStyle(fontSize: 12, color: sub, height: 1.4),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _importCtrl,
            maxLines: 6,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
              color: fg,
            ),
            decoration: InputDecoration(
              hintText: 'data:image/png;base64,iVBORw0KGgo...',
              border: const OutlineInputBorder(),
              errorText: _importError,
            ),
            onChanged: (_) {
              if (_importError != null) setState(() => _importError = null);
            },
          ),
        ],
      ),
    );
  }
}

class _PixelGridPainter extends CustomPainter {
  const _PixelGridPainter({
    required this.pixels,
    required this.gridSize,
  });

  final List<Color?> pixels;
  final int gridSize;

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / gridSize;
    final cellH = size.height / gridSize;
    final paint = Paint();
    final linePaint = Paint()
      ..color = const Color(0xFF334155).withValues(alpha: 0.45)
      ..strokeWidth = 0.6;

    for (var r = 0; r < gridSize; r++) {
      for (var c = 0; c < gridSize; c++) {
        final col = pixels[r * gridSize + c];
        if (col != null) {
          paint.color = col;
          canvas.drawRect(
            Rect.fromLTWH(c * cellW, r * cellH, cellW + 0.4, cellH + 0.4),
            paint,
          );
        } else if ((r + c).isEven) {
          paint.color = const Color(0xFF1E293B).withValues(alpha: 0.45);
          canvas.drawRect(
            Rect.fromLTWH(c * cellW, r * cellH, cellW, cellH),
            paint,
          );
        }
      }
    }

    for (var i = 1; i < gridSize; i++) {
      canvas.drawLine(
          Offset(i * cellW, 0), Offset(i * cellW, size.height), linePaint);
      canvas.drawLine(
          Offset(0, i * cellH), Offset(size.width, i * cellH), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PixelGridPainter oldDelegate) => true;
}
