/// 2D tilemap and level painter studio with collision layer and flood fill.
library;

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

// =============================================================================
// #2 — 2D Tilemap & Level Painter (Collision Layer + Flood Fill + Export)
// =============================================================================

enum QudsTileKind {
  empty(0, 'فراغ', 'Empty', Color(0xFF0F172A), false),
  ground(1, 'أرضية', 'Ground', Color(0xFF10B981), true),
  brick(2, 'جدار', 'Brick', Color(0xFFD97706), true),
  water(3, 'ماء', 'Water', Color(0xFF0284C7), false),
  spike(4, 'فخ', 'Spike', Color(0xFFEF4444), true),
  coin(5, 'كنز', 'Coin', Color(0xFFFACC15), false),
  spawn(6, 'البداية', 'Spawn', Color(0xFF38BDF8), false),
  portal(7, 'البوابة', 'Portal', Color(0xFFA855F7), false);

  const QudsTileKind(
    this.code,
    this.labelAr,
    this.labelEn,
    this.color,
    this.solid,
  );

  final int code;
  final String labelAr;
  final String labelEn;
  final Color color;
  final bool solid;
}

/// Creates a rich playable 12×8 starter level grid.
List<List<QudsTileKind>> createDefaultTilemap() {
  const rows = 8;
  const cols = 12;
  final grid = List.generate(
    rows,
    (_) => List.filled(cols, QudsTileKind.empty),
  );
  // Floor
  for (var c = 0; c < cols; c++) {
    grid[7][c] = (c == 5 || c == 6) ? QudsTileKind.water : QudsTileKind.ground;
  }
  // Platforms
  for (var c = 2; c <= 4; c++) {
    grid[5][c] = QudsTileKind.brick;
  }
  for (var c = 7; c <= 10; c++) {
    grid[4][c] = QudsTileKind.brick;
  }
  // Collectibles, hazards, spawn & portal
  grid[6][1] = QudsTileKind.spawn;
  grid[4][3] = QudsTileKind.coin;
  grid[3][8] = QudsTileKind.coin;
  grid[3][9] = QudsTileKind.coin;
  grid[6][8] = QudsTileKind.spike;
  grid[3][10] = QudsTileKind.portal;
  return grid;
}

/// Flood-fills contiguous matching tiles starting at `(r, c)`.
void floodFillTilemap(
  List<List<QudsTileKind>> grid,
  int r,
  int c,
  QudsTileKind replacement,
) {
  if (grid.isEmpty ||
      r < 0 ||
      r >= grid.length ||
      c < 0 ||
      c >= grid[0].length) {
    return;
  }
  final target = grid[r][c];
  if (target == replacement) return;
  final stack = <(int, int)>[(r, c)];
  while (stack.isNotEmpty) {
    final (cr, cc) = stack.removeLast();
    if (cr < 0 || cr >= grid.length || cc < 0 || cc >= grid[0].length) continue;
    if (grid[cr][cc] != target) continue;
    grid[cr][cc] = replacement;
    stack.addAll([(cr + 1, cc), (cr - 1, cc), (cr, cc + 1), (cr, cc - 1)]);
  }
}

/// Exports the tilemap + collision mask into clean Quds 1.2 `quds:game` code.
String generateQudsTilemapCode(List<List<QudsTileKind>> grid) {
  final buf = StringBuffer()
    ..writeln('use quds:game as game')
    ..writeln('')
    ..writeln('# Level Tilemap (${grid[0].length}x${grid.length})')
    ..writeln('levelGrid = [');
  for (final row in grid) {
    buf.writeln('  [${row.map((t) => t.code).join(', ')}],');
  }
  buf
    ..writeln(']')
    ..writeln('')
    ..writeln(
        'tilemap = game.tilemap(grid: levelGrid, tileSize: 32, solidIds: [1, 2, 4])');
  return buf.toString();
}

class QudsTilemapEditorWidget extends StatefulWidget {
  const QudsTilemapEditorWidget({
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
  State<QudsTilemapEditorWidget> createState() =>
      _QudsTilemapEditorWidgetState();
}

class _QudsTilemapEditorWidgetState extends State<QudsTilemapEditorWidget> {
  late List<List<QudsTileKind>> _grid;
  QudsTileKind _brush = QudsTileKind.brick;
  bool _floodMode = false;
  bool _showCollision = true;

  @override
  void initState() {
    super.initState();
    _grid = createDefaultTilemap();
  }

  void _paintCell(int r, int c) {
    setState(() {
      if (_floodMode) {
        floodFillTilemap(_grid, r, c, _brush);
      } else {
        _grid[r][c] = _brush;
      }
    });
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
    final code = generateQudsTilemapCode(_grid);

    return Material(
      key: const Key('ide_tilemap_editor_view'),
      color: bg,
      child: Column(
        children: [
          studioHeaderBar(
            icon: Icons.grid_on_rounded,
            accent: const Color(0xFF10B981),
            title: widget.arabic
                ? 'محرر الخرائط والمستويات الشبكية (2D Tilemap Painter)'
                : '2D Tilemap & Level Painter',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilterChip(
                selected: _showCollision,
                label: Text(widget.arabic ? 'طبقة التصادم' : 'Collision',
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _showCollision = v),
              ),
              const SizedBox(width: 5),
              FilterChip(
                selected: _floodMode,
                label: Text(widget.arabic ? 'أداة الملء' : 'Flood Fill',
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _floodMode = v),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_tilemap_insert_btn'),
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'تصدير المستوى .quds' : 'Export .quds',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Palette sidebar
                SizedBox(
                  width: 175,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: ListView(
                      children: [
                        Text(
                          widget.arabic ? 'لوحة العناصر' : 'Tile Palette',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        for (final tile in QudsTileKind.values)
                          InkWell(
                            onTap: () => setState(() => _brush = tile),
                            borderRadius: BorderRadius.circular(7),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: _brush == tile
                                    ? tile.color.withValues(alpha: 0.22)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: _brush == tile ? tile.color : border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: tile.color,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      widget.arabic
                                          ? tile.labelAr
                                          : tile.labelEn,
                                      style: TextStyle(
                                          color: text,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Text(
                                    '${tile.code}',
                                    style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10.5,
                                        color: muted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Interactive Grid Canvas
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        for (var r = 0; r < _grid.length; r++)
                          Expanded(
                            child: Row(
                              children: [
                                for (var c = 0; c < _grid[r].length; c++)
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () => _paintCell(r, c),
                                      child: Container(
                                        margin: const EdgeInsets.all(1.5),
                                        decoration: BoxDecoration(
                                          color:
                                              _grid[r][c] == QudsTileKind.empty
                                                  ? const Color(0xFF111827)
                                                  : _grid[r][c].color,
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          border: Border.all(
                                            color: _showCollision &&
                                                    _grid[r][c].solid
                                                ? const Color(0xFFEF4444)
                                                : const Color(0xFF1E293B),
                                            width: _showCollision &&
                                                    _grid[r][c].solid
                                                ? 1.6
                                                : 0.7,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: _tileGlyph(_grid[r][c]),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Synced Quds code
                Expanded(
                  flex: 3,
                  child: studioCodeSidePanel(
                    title: widget.arabic
                        ? 'مصفوفة المستوى المولّدة'
                        : 'Generated Level Matrix',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF6EE7B7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _tileGlyph(QudsTileKind k) {
    switch (k) {
      case QudsTileKind.coin:
        return const Icon(Icons.star_rounded, size: 14, color: Colors.black87);
      case QudsTileKind.spawn:
        return const Icon(Icons.person_pin_circle_rounded,
            size: 14, color: Colors.white);
      case QudsTileKind.portal:
        return const Icon(Icons.cyclone_rounded, size: 14, color: Colors.white);
      case QudsTileKind.spike:
        return const Icon(Icons.change_history_rounded,
            size: 14, color: Colors.white);
      default:
        return null;
    }
  }
}
