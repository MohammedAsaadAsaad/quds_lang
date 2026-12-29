import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'arcade_levels.dart';
import 'arcade_types.dart';

/// Interactive 60 FPS Touch & Mouse Grid Level Editor SDUI Widget (`ui.gridEditor`).
///
/// Supports all 10 brick types + eraser, 7 drawing tools (Brush, Line, Rect,
/// Circle, Polygon, Flood-Fill, Entrance Carve), Mirror Symmetry, 50-step
/// Undo/Redo, Live BFS Reachability Validation, Random Procedural Generation,
/// JSON Import/Export, and 1-tap Instant Playtest!
class QudsGridEditorWidget extends StatefulWidget {
  const QudsGridEditorWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final Future<void> Function(String action, [Map<String, Object?> payload])
      onAction;

  @override
  State<QudsGridEditorWidget> createState() => _QudsGridEditorWidgetState();
}

class _QudsGridEditorWidgetState extends State<QudsGridEditorWidget> {
  int _cols = 24;
  int _rows = 24;
  late Uint8List _types;
  late Uint8List _hp;
  late Uint8List _colors;

  final List<_EditorSnapshot> _undoStack = [];
  final List<_EditorSnapshot> _redoStack = [];
  static const int _maxUndo = 50;

  // Shape preview / drag tracking
  int _dragStartC = -1;
  int _dragStartR = -1;
  int _dragCurC = -1;
  int _dragCurR = -1;
  bool _isDragging = false;
  final List<(int, int)> _polyVertices = [];

  ReachabilityReport _reachability = const ReachabilityReport(
    allReachable: true,
    totalRequired: 0,
    reachableRequired: 0,
    unreachableRequired: 0,
  );

  int _lastUndoNonce = 0;
  int _lastRedoNonce = 0;
  int _lastClearNonce = 0;
  int _lastRandomNonce = 0;
  int _lastExportNonce = 0;
  int _lastTestNonce = 0;
  int _lastImportNonce = 0;
  Size _canvasSize = const Size(360, 360);

  @override
  void initState() {
    super.initState();
    _cols = ((_asInt(widget.node['cols']) ?? 24)).clamp(10, 64);
    _rows = ((_asInt(widget.node['rows']) ?? 24)).clamp(10, 64);
    _initBlankGrid();
    final initJson = '${widget.node['initialJson'] ?? ''}'.trim();
    if (initJson.isNotEmpty) {
      _importJsonString(initJson);
    } else {
      _generateRandomGrid();
    }
    _lastUndoNonce = _asInt(widget.node['undoNonce']) ?? 0;
    _lastRedoNonce = _asInt(widget.node['redoNonce']) ?? 0;
    _lastClearNonce = _asInt(widget.node['clearNonce']) ?? 0;
    _lastRandomNonce = _asInt(widget.node['randomNonce']) ?? 0;
    _lastExportNonce = _asInt(widget.node['exportNonce']) ?? 0;
    _lastTestNonce = _asInt(widget.node['testNonce']) ?? 0;
    _lastImportNonce = _asInt(widget.node['importNonce']) ?? 0;
  }

  void _initBlankGrid() {
    final n = _cols * _rows;
    _types = Uint8List(n);
    _hp = Uint8List(n);
    _colors = Uint8List(n);
    _recomputeReachability();
  }

  void _pushUndo() {
    _undoStack.add(_EditorSnapshot(
      Uint8List.fromList(_types),
      Uint8List.fromList(_hp),
      Uint8List.fromList(_colors),
    ));
    if (_undoStack.length > _maxUndo) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_EditorSnapshot(
      Uint8List.fromList(_types),
      Uint8List.fromList(_hp),
      Uint8List.fromList(_colors),
    ));
    final prev = _undoStack.removeLast();
    _types = prev.types;
    _hp = prev.hp;
    _colors = prev.colors;
    _polyVertices.clear();
    _recomputeReachability();
    setState(() {});
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_EditorSnapshot(
      Uint8List.fromList(_types),
      Uint8List.fromList(_hp),
      Uint8List.fromList(_colors),
    ));
    final next = _redoStack.removeLast();
    _types = next.types;
    _hp = next.hp;
    _colors = next.colors;
    _polyVertices.clear();
    _recomputeReachability();
    setState(() {});
  }

  void _generateRandomGrid() {
    _pushUndo();
    final seed = DateTime.now().millisecondsSinceEpoch & 0xFFFFFF;
    final cats = ArcadeLevelGenerator.worldCategories;
    final cat = cats[seed % (cats.length - 1)];
    final lv = ArcadeLevelGenerator.generateProcedural(
      id: 0,
      name: 'Custom Arena',
      category: cat,
      cols: _cols,
      rows: _rows,
      seed: seed,
      difficulty: 4,
    );
    _types = Uint8List.fromList(lv.types);
    _hp = Uint8List.fromList(lv.hp);
    _colors = Uint8List.fromList(lv.colorIdx);
    _polyVertices.clear();
    _recomputeReachability();
    setState(() {});
  }

  void _importJsonString(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is Map) {
        _pushUndo();
        final lv = ArcadeLevelData.fromJson(map);
        _cols = lv.cols.clamp(10, 64);
        _rows = lv.rows.clamp(10, 64);
        _types = Uint8List.fromList(lv.types);
        _hp = Uint8List.fromList(lv.hp);
        _colors = Uint8List.fromList(lv.colorIdx);
        _polyVertices.clear();
        _recomputeReachability();
        setState(() {});
      }
    } catch (_) {}
  }

  ArcadeLevelData _toLevelData() {
    final name = '${widget.node['levelName'] ?? 'Custom Level'}';
    final startBalls = (_asInt(widget.node['startingBalls']) ?? 2).clamp(1, 20);
    final paddleRatio =
        ((_asDouble(widget.node['paddleWidthRatio']) ?? 0.22)).clamp(0.12, 0.42);
    return ArcadeLevelData(
      id: 0,
      name: name,
      category: 'custom',
      cols: _cols,
      rows: _rows,
      types: Uint8List.fromList(_types),
      hp: Uint8List.fromList(_hp),
      maxHp: Uint8List.fromList(_hp),
      colorIdx: Uint8List.fromList(_colors),
      startingBalls: startBalls,
      paddleWidthRatio: paddleRatio,
    );
  }

  void _recomputeReachability() {
    final lv = _toLevelData();
    _reachability =
        ArcadeLevelGenerator.validateAndRepairReachability(lv, repair: false);
  }

  @override
  void didUpdateWidget(covariant QudsGridEditorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final n = widget.node;
    final nextCols = (_asInt(n['cols']) ?? _cols).clamp(10, 64);
    final nextRows = (_asInt(n['rows']) ?? _rows).clamp(10, 64);
    if (nextCols != _cols || nextRows != _rows) {
      _cols = nextCols;
      _rows = nextRows;
      _undoStack.clear();
      _redoStack.clear();
      _initBlankGrid();
    }

    final uNonce = _asInt(n['undoNonce']) ?? 0;
    if (uNonce != _lastUndoNonce) {
      _lastUndoNonce = uNonce;
      _undo();
    }
    final rNonce = _asInt(n['redoNonce']) ?? 0;
    if (rNonce != _lastRedoNonce) {
      _lastRedoNonce = rNonce;
      _redo();
    }
    final cNonce = _asInt(n['clearNonce']) ?? 0;
    if (cNonce != _lastClearNonce) {
      _lastClearNonce = cNonce;
      _pushUndo();
      _initBlankGrid();
      setState(() {});
    }
    final rndNonce = _asInt(n['randomNonce']) ?? 0;
    if (rndNonce != _lastRandomNonce) {
      _lastRandomNonce = rndNonce;
      _generateRandomGrid();
    }
    final impNonce = _asInt(n['importNonce']) ?? 0;
    if (impNonce != _lastImportNonce) {
      _lastImportNonce = impNonce;
      final raw = '${n['importJson'] ?? ''}'.trim();
      if (raw.isNotEmpty) _importJsonString(raw);
    }
    final expNonce = _asInt(n['exportNonce']) ?? 0;
    if (expNonce != _lastExportNonce) {
      _lastExportNonce = expNonce;
      _emitLevelAction('export_json');
    }
    final tstNonce = _asInt(n['testNonce']) ?? 0;
    if (tstNonce != _lastTestNonce) {
      _lastTestNonce = tstNonce;
      _emitLevelAction('test_level');
    }
  }

  void _emitLevelAction(String kind) {
    final actionName = '${widget.node['onEvent'] ?? ''}'.trim();
    if (actionName.isEmpty) return;
    final lv = _toLevelData();
    final jsonStr = jsonEncode(lv.toJson());
    widget.onAction(actionName, {
      'event': kind,
      'json': jsonStr,
      'brickCount': lv.countAllBricks(),
      'requiredCount': _reachability.totalRequired,
      'allReachable': _reachability.allReachable,
      'unreachableCount': _reachability.unreachableRequired,
    });
  }

  int get _selectedType => (_asInt(widget.node['brickType']) ?? 1).clamp(0, 10);
  int get _selectedColor => (_asInt(widget.node['colorIdx']) ?? 4).clamp(0, 7);
  String get _tool => '${widget.node['tool'] ?? 'brush'}'.toLowerCase();
  String get _symmetry => '${widget.node['symmetry'] ?? 'none'}'.toLowerCase();

  void _paintCell(int c, int r, int type, int color) {
    void setOne(int cc, int rr) {
      if (cc < 0 || cc >= _cols || rr < 0 || rr >= _rows) return;
      final idx = rr * _cols + cc;
      _types[idx] = type;
      _hp[idx] = type == 0 ? 0 : BrickType.defaultHp(type);
      _colors[idx] = color & 7;
    }

    setOne(c, r);
    if (_symmetry == 'horizontal' || _symmetry == 'quad') {
      setOne(_cols - 1 - c, r);
    }
    if (_symmetry == 'quad') {
      setOne(c, _rows - 1 - r);
      setOne(_cols - 1 - c, _rows - 1 - r);
    }
  }

  void _drawLine(int x0, int y0, int x1, int y1, int type, int color) {
    var dx = (x1 - x0).abs();
    var dy = -(y1 - y0).abs();
    final sx = x0 < x1 ? 1 : -1;
    final sy = y0 < y1 ? 1 : -1;
    var err = dx + dy;
    var x = x0;
    var y = y0;
    while (true) {
      _paintCell(x, y, type, color);
      if (x == x1 && y == y1) break;
      final e2 = 2 * err;
      if (e2 >= dy) {
        err += dy;
        x += sx;
      }
      if (e2 <= dx) {
        err += dx;
        y += sy;
      }
    }
  }

  void _drawRect(int x0, int y0, int x1, int y1, int type, int color) {
    final l = math.min(x0, x1);
    final r = math.max(x0, x1);
    final t = math.min(y0, y1);
    final b = math.max(y0, y1);
    for (var y = t; y <= b; y++) {
      for (var x = l; x <= r; x++) {
        _paintCell(x, y, type, color);
      }
    }
  }

  void _drawCircle(int cx, int cy, int ex, int ey, int type, int color) {
    final rad = math.sqrt((ex - cx) * (ex - cx) + (ey - cy) * (ey - cy));
    final ri = rad.ceil();
    for (var y = cy - ri; y <= cy + ri; y++) {
      for (var x = cx - ri; x <= cx + ri; x++) {
        final d = math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
        if (d <= rad + 0.35) {
          _paintCell(x, y, type, color);
        }
      }
    }
  }

  void _floodFill(int startC, int startR, int targetType, int color) {
    if (startC < 0 || startC >= _cols || startR < 0 || startR >= _rows) return;
    final origType = _types[startR * _cols + startC];
    if (origType == targetType && _colors[startR * _cols + startC] == color) {
      return;
    }
    final q = Queue<(int, int)>()..add((startC, startR));
    final seen = Uint8List(_cols * _rows);
    seen[startR * _cols + startC] = 1;
    while (q.isNotEmpty) {
      final (c, r) = q.removeFirst();
      final idx = r * _cols + c;
      _types[idx] = targetType;
      _hp[idx] = targetType == 0 ? 0 : BrickType.defaultHp(targetType);
      _colors[idx] = color & 7;
      for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final nc = c + d.$1;
        final nr = r + d.$2;
        if (nc < 0 || nc >= _cols || nr < 0 || nr >= _rows) continue;
        final ni = nr * _cols + nc;
        if (seen[ni] == 1 || _types[ni] != origType) continue;
        seen[ni] = 1;
        q.add((nc, nr));
      }
    }
  }

  void _carveEntrance(int c, int r) {
    // Carves a clean 2x2 gateway opening through barriers
    for (var dy = 0; dy <= 1; dy++) {
      for (var dx = 0; dx <= 1; dx++) {
        _paintCell(c + dx, r + dy, BrickType.empty, 0);
      }
    }
  }

  (int, int)? _cellAt(Offset local) {
    final pad = 8.0;
    final availW = _canvasSize.width - pad * 2;
    final availH = _canvasSize.height - pad * 2 - 22.0;
    if (availW <= 0 || availH <= 0) return null;
    final cw = availW / _cols;
    final ch = availH / _rows;
    final c = ((local.dx - pad) / cw).floor();
    final r = ((local.dy - pad - 22.0) / ch).floor();
    if (c < 0 || c >= _cols || r < 0 || r >= _rows) return null;
    return (c, r);
  }

  void _onPointerDown(Offset pos) {
    final cell = _cellAt(pos);
    if (cell == null) return;
    final (c, r) = cell;

    if (_tool == 'fill') {
      _pushUndo();
      _floodFill(c, r, _selectedType, _selectedColor);
      _recomputeReachability();
      setState(() {});
      return;
    }
    if (_tool == 'entrance') {
      _pushUndo();
      _carveEntrance(c, r);
      _recomputeReachability();
      setState(() {});
      return;
    }
    if (_tool == 'polygon') {
      if (_polyVertices.isNotEmpty) {
        final first = _polyVertices.first;
        // Tap near first vertex closes and commits the polygon!
        if (_polyVertices.length >= 3 &&
            (first.$1 - c).abs() <= 1 &&
            (first.$2 - r).abs() <= 1) {
          _pushUndo();
          for (var i = 0; i < _polyVertices.length; i++) {
            final a = _polyVertices[i];
            final b = _polyVertices[(i + 1) % _polyVertices.length];
            _drawLine(a.$1, a.$2, b.$1, b.$2, _selectedType, _selectedColor);
          }
          _polyVertices.clear();
          _recomputeReachability();
          setState(() {});
          return;
        }
      }
      _polyVertices.add((c, r));
      if (_polyVertices.length >= 2) {
        _pushUndo();
        final a = _polyVertices[_polyVertices.length - 2];
        final b = _polyVertices.last;
        _drawLine(a.$1, a.$2, b.$1, b.$2, _selectedType, _selectedColor);
        _recomputeReachability();
      }
      setState(() {});
      return;
    }

    _pushUndo();
    _isDragging = true;
    _dragStartC = c;
    _dragStartR = r;
    _dragCurC = c;
    _dragCurR = r;
    if (_tool == 'brush' || _tool == 'eraser') {
      final t = _tool == 'eraser' ? BrickType.empty : _selectedType;
      _paintCell(c, r, t, _selectedColor);
      _recomputeReachability();
    }
    setState(() {});
  }

  void _onPointerMove(Offset pos) {
    if (!_isDragging) return;
    final cell = _cellAt(pos);
    if (cell == null) return;
    final (c, r) = cell;
    if (c == _dragCurC && r == _dragCurR) return;
    if (_tool == 'brush' || _tool == 'eraser') {
      final t = _tool == 'eraser' ? BrickType.empty : _selectedType;
      _drawLine(_dragCurC, _dragCurR, c, r, t, _selectedColor);
      _dragCurC = c;
      _dragCurR = r;
      _recomputeReachability();
    } else {
      _dragCurC = c;
      _dragCurR = r;
    }
    setState(() {});
  }

  void _onPointerUp() {
    if (!_isDragging) return;
    _isDragging = false;
    if (_tool == 'line') {
      _drawLine(_dragStartC, _dragStartR, _dragCurC, _dragCurR, _selectedType, _selectedColor);
    } else if (_tool == 'rect') {
      _drawRect(_dragStartC, _dragStartR, _dragCurC, _dragCurR, _selectedType, _selectedColor);
    } else if (_tool == 'circle') {
      _drawCircle(_dragStartC, _dragStartR, _dragCurC, _dragCurR, _selectedType, _selectedColor);
    }
    _recomputeReachability();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pal = ArcadeThemePalette.resolve('${widget.node['theme'] ?? 'dark'}');
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 360.0;
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 360.0;
        _canvasSize = Size(w, h);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _onPointerDown(e.localPosition),
          onPointerMove: (e) => _onPointerMove(e.localPosition),
          onPointerUp: (_) => _onPointerUp(),
          onPointerCancel: (_) => _onPointerUp(),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: CustomPaint(
              size: Size(w, h),
              painter: _GridEditorPainter(
                cols: _cols,
                rows: _rows,
                types: _types,
                colors: _colors,
                pal: pal,
                reachability: _reachability,
                isDragging: _isDragging,
                tool: _tool,
                startC: _dragStartC,
                startR: _dragStartR,
                curC: _dragCurC,
                curR: _dragCurR,
                polyVertices: _polyVertices,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EditorSnapshot {
  const _EditorSnapshot(this.types, this.hp, this.colors);
  final Uint8List types;
  final Uint8List hp;
  final Uint8List colors;
}

class _GridEditorPainter extends CustomPainter {
  const _GridEditorPainter({
    required this.cols,
    required this.rows,
    required this.types,
    required this.colors,
    required this.pal,
    required this.reachability,
    required this.isDragging,
    required this.tool,
    required this.startC,
    required this.startR,
    required this.curC,
    required this.curR,
    required this.polyVertices,
  });

  final int cols;
  final int rows;
  final Uint8List types;
  final Uint8List colors;
  final ArcadeThemePalette pal;
  final ReachabilityReport reachability;
  final bool isDragging;
  final String tool;
  final int startC;
  final int startR;
  final int curC;
  final int curR;
  final List<(int, int)> polyVertices;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = pal.bgTop);

    // Top status strip with BFS Reachability Validation badge!
    final statusCol = reachability.allReachable
        ? const Color(0xFF10B981)
        : const Color(0xFFF59E0B);
    final statusText = reachability.allReachable
        ? '✓ Reachable · ${reachability.totalRequired} bricks (${cols}x$rows)'
        : '⚠ ${reachability.unreachableRequired} sealed bricks · carve entrance!';
    final tp = TextPainter(
      text: TextSpan(
        text: statusText,
        style: TextStyle(
          color: statusCol,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width - 16);
    tp.paint(canvas, const Offset(10, 5));

    const pad = 8.0;
    const topOff = 22.0;
    final availW = size.width - pad * 2;
    final availH = size.height - pad * 2 - topOff;
    final cw = availW / cols;
    final ch = availH / rows;

    // Grid lines
    final gp = Paint()
      ..color = pal.gridLine
      ..strokeWidth = 0.6;
    for (var c = 0; c <= cols; c++) {
      final x = pad + c * cw;
      canvas.drawLine(Offset(x, pad + topOff), Offset(x, pad + topOff + availH), gp);
    }
    for (var r = 0; r <= rows; r++) {
      final y = pad + topOff + r * ch;
      canvas.drawLine(Offset(pad, y), Offset(pad + availW, y), gp);
    }

    // Placed bricks
    final fp = Paint()..style = PaintingStyle.fill;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        final t = types[idx];
        if (t == BrickType.empty) continue;
        fp.color = _resolveColor(t, colors[idx]);
        canvas.drawRect(
          Rect.fromLTWH(pad + c * cw + 0.6, pad + topOff + r * ch + 0.6, cw - 1.2, ch - 1.2),
          fp,
        );
      }
    }

    // Live shape preview while dragging line / rect / circle
    if (isDragging && (tool == 'line' || tool == 'rect' || tool == 'circle')) {
      final prevPaint = Paint()
        ..color = const Color(0xCC38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      final p0 = Offset(pad + (startC + 0.5) * cw, pad + topOff + (startR + 0.5) * ch);
      final p1 = Offset(pad + (curC + 0.5) * cw, pad + topOff + (curR + 0.5) * ch);
      if (tool == 'line') {
        canvas.drawLine(p0, p1, prevPaint);
      } else if (tool == 'rect') {
        canvas.drawRect(Rect.fromPoints(p0, p1), prevPaint);
      } else if (tool == 'circle') {
        canvas.drawCircle(p0, (p1 - p0).distance, prevPaint);
      }
    }

    // Polygon vertex markers
    if (polyVertices.isNotEmpty) {
      final vp = Paint()..color = const Color(0xFFFACC15);
      for (final v in polyVertices) {
        canvas.drawCircle(
          Offset(pad + (v.$1 + 0.5) * cw, pad + topOff + (v.$2 + 0.5) * ch),
          4.0,
          vp,
        );
      }
    }
  }

  Color _resolveColor(int t, int cIdx) {
    switch (t) {
      case BrickType.steel:
        return pal.steelColor;
      case BrickType.explosive:
        return pal.explosiveColor;
      case BrickType.regenerating:
        return pal.regenColor;
      case BrickType.reward:
        return pal.rewardColor;
      case BrickType.multiplier:
        return pal.multiplierColor;
      case BrickType.teleporter:
        return pal.teleporterColor;
      case BrickType.moving:
        return pal.movingColor;
      case BrickType.chain:
        return pal.chainColor;
      default:
        return pal.brickPalette[cIdx & 7];
    }
  }

  @override
  bool shouldRepaint(covariant _GridEditorPainter oldDelegate) => true;
}

int? _asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
double? _asDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
