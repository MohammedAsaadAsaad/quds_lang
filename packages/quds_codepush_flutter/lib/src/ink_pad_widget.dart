import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'sdui_renderer.dart';

/// General-purpose native 60-120 FPS Stylus / S-Pen & Touch Ink Drawing Canvas
/// for Quds SDUI (`ui.inkPad(...)`).
///
/// Designed for zero-lag handwriting, note-taking, diagramming, and sketching:
/// - Hardware S-Pen / Stylus pressure sensitivity (`event.pressure`)
/// - Hardware S-Pen tilt & orientation (`event.tilt`, `event.orientation`)
/// - Hardware S-Pen side-button (`kSecondaryStylusButton` / `kPrimaryStylusButton`)
///   and inverted-stylus (`PointerDeviceKind.invertedStylus`) instant stroke-erasing
/// - Live S-Pen air hover preview cursor (`onPointerHover`)
/// - True Palm Rejection (`stylusOnly: true`): ignores palm/finger ink while
///   still allowing smooth 2-finger pinch-to-zoom & pan!
/// - 9 tools: `fountain`, `pen`, `calligraphy`, `pencil`, `highlighter`,
///   `shape` (auto-snaps lines/arrows/rects/circles), `eraser_stroke`,
///   `eraser_pixel`, and `pan`
/// - 8 vector paper templates (`lined`, `grid`, `dotted`, `cornell`,
///   `todo_sheet`, `parchment`, `dark_board`, `blank`)
/// - High-resolution 2x PNG rasterization via `onExport` / `exportNonce`.
class QudsInkPadWidget extends StatefulWidget {
  const QudsInkPadWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final QudsSduiActionDispatcher onAction;

  @override
  State<QudsInkPadWidget> createState() => _QudsInkPadWidgetState();
}

class _InkPoint {
  const _InkPoint(this.x, this.y, this.p, {this.tilt = 0.0, this.orient = 0.0});

  final double x;
  final double y;
  final double p;
  final double tilt;
  final double orient;

  List<double> toCompactJson() => <double>[
        (x * 10.0).roundToDouble() / 10.0,
        (y * 10.0).roundToDouble() / 10.0,
        (p * 100.0).roundToDouble() / 100.0,
      ];
}

class _InkStroke {
  _InkStroke({
    required this.id,
    required this.tool,
    required this.color,
    required this.width,
    required this.points,
    this.shapeKind,
    this.tiltAngle = 0.72,
  });

  final String id;
  final String tool;
  final Color color;
  final double width;
  final List<_InkPoint> points;
  final String? shapeKind;
  final double tiltAngle;

  Rect get bounds {
    if (points.isEmpty) return Rect.zero;
    var minX = points.first.x;
    var maxX = points.first.x;
    var minY = points.first.y;
    var maxY = points.first.y;
    for (final pt in points) {
      if (pt.x < minX) minX = pt.x;
      if (pt.x > maxX) maxX = pt.x;
      if (pt.y < minY) minY = pt.y;
      if (pt.y > maxY) maxY = pt.y;
    }
    final pad = width * 1.5 + 8.0;
    return Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad);
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'tool': tool,
        'color': _colorToHex(color),
        'width': (width * 10.0).roundToDouble() / 10.0,
        if (shapeKind != null) 'shape': shapeKind,
        if (tool == 'calligraphy')
          'angle': (tiltAngle * 100.0).roundToDouble() / 100.0,
        'pts': <List<double>>[for (final pt in points) pt.toCompactJson()],
      };

  static _InkStroke? fromRaw(Object? raw) {
    if (raw is! Map) return null;
    final rawPts = raw['pts'];
    if (rawPts is! List || rawPts.isEmpty) return null;
    final pts = <_InkPoint>[];
    for (final rp in rawPts) {
      if (rp is List && rp.length >= 2) {
        final x = _d(rp[0]);
        final y = _d(rp[1]);
        final p = rp.length >= 3 ? _d(rp[2], 0.55) : 0.55;
        pts.add(_InkPoint(x, y, p.clamp(0.05, 1.5)));
      }
    }
    if (pts.isEmpty) return null;
    return _InkStroke(
      id: '${raw['id'] ?? 's_${pts.length}'}',
      tool: '${raw['tool'] ?? 'fountain'}',
      color: _parseColor(raw['color']) ?? const Color(0xFF111827),
      width: _d(raw['width'], 3.2).clamp(0.5, 48.0),
      points: pts,
      shapeKind: raw['shape']?.toString(),
      tiltAngle: _d(raw['angle'], 0.72),
    );
  }
}

class _QudsInkPadWidgetState extends State<QudsInkPadWidget> {
  final List<_InkStroke> _strokes = <_InkStroke>[];
  final List<List<_InkStroke>> _undoStack = <List<_InkStroke>>[];
  final List<List<_InkStroke>> _redoStack = <List<_InkStroke>>[];

  _InkStroke? _activeStroke;
  int? _activePointerId;
  bool _activePointerIsErasing = false;
  bool _stylusDetected = false;

  // Hover preview for S-Pen air hover
  Offset? _hoverCanvasPos;
  bool _hoverEraserMode = false;

  // 2-finger pan/zoom (works even with stylusOnly palm rejection!)
  final Map<int, Offset> _touchPointers = <int, Offset>{};
  double _zoom = 1.0;
  Offset _pan = Offset.zero;
  double _pinchStartZoom = 1.0;
  Offset _pinchStartPan = Offset.zero;
  Offset _pinchStartCenter = Offset.zero;
  double _pinchStartDist = 1.0;
  Offset? _singlePanLast;

  // Sync nonces from Quds state
  int _lastExternalSyncNonce = -1;
  int _lastUndoNonce = 0;
  int _lastRedoNonce = 0;
  int _lastClearNonce = 0;
  int _lastExportNonce = 0;
  String _lastDocKey = '';
  Size _viewportSize = const Size(360, 480);
  int _strokeSeq = 0;

  @override
  void initState() {
    super.initState();
    _loadInitialStrokes(force: true);
    _lastUndoNonce = _i(widget.node['undoNonce']);
    _lastRedoNonce = _i(widget.node['redoNonce']);
    _lastClearNonce = _i(widget.node['clearNonce']);
    _lastExportNonce = _i(widget.node['exportNonce']);
  }

  @override
  void didUpdateWidget(covariant QudsInkPadWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final docKey = '${widget.node['docId'] ?? widget.node['key'] ?? ''}';
    final syncNonce = _i(widget.node['syncNonce']);
    if (docKey != _lastDocKey || syncNonce != _lastExternalSyncNonce) {
      _loadInitialStrokes(force: true);
      if (docKey != _lastDocKey) {
        _zoom = 1.0;
        _pan = Offset.zero;
        _undoStack.clear();
        _redoStack.clear();
      }
    }

    final uNonce = _i(widget.node['undoNonce']);
    if (uNonce != _lastUndoNonce) {
      _lastUndoNonce = uNonce;
      _performUndo();
    }
    final rNonce = _i(widget.node['redoNonce']);
    if (rNonce != _lastRedoNonce) {
      _lastRedoNonce = rNonce;
      _performRedo();
    }
    final cNonce = _i(widget.node['clearNonce']);
    if (cNonce != _lastClearNonce) {
      _lastClearNonce = cNonce;
      _performClear();
    }
    final eNonce = _i(widget.node['exportNonce']);
    if (eNonce != _lastExportNonce) {
      _lastExportNonce = eNonce;
      WidgetsBinding.instance.addPostFrameCallback((_) => _exportPng());
    }
  }

  void _loadInitialStrokes({bool force = false}) {
    final docKey = '${widget.node['docId'] ?? widget.node['key'] ?? ''}';
    final syncNonce = _i(widget.node['syncNonce']);
    if (!force && docKey == _lastDocKey && syncNonce == _lastExternalSyncNonce) {
      return;
    }
    _lastDocKey = docKey;
    _lastExternalSyncNonce = syncNonce;
    _strokes.clear();
    final raw = widget.node['strokes'];
    if (raw is List) {
      for (final item in raw) {
        final s = _InkStroke.fromRaw(item);
        if (s != null) _strokes.add(s);
      }
    }
    _activeStroke = null;
  }

  String get _tool => '${widget.node['tool'] ?? 'fountain'}';
  Color get _strokeColor =>
      _parseColor(widget.node['color']) ?? const Color(0xFF111827);
  double get _strokeWidth => _d(widget.node['strokeWidth'], 3.2).clamp(0.8, 36.0);
  bool get _stylusOnly => widget.node['stylusOnly'] == true;
  bool get _palmRejection => widget.node['palmRejection'] != false;
  bool get _pressureEnabled => widget.node['pressureSensitive'] != false;
  bool get _readOnly => widget.node['readOnly'] == true;
  bool get _showHud => widget.node['showControls'] != false;
  String get _paper => '${widget.node['paper'] ?? 'lined'}';
  bool get _isRtl => widget.node['rtl'] != false;

  Color get _paperBg {
    final explicit = _parseColor(widget.node['bg']);
    if (explicit != null) return explicit;
    switch (_paper) {
      case 'dark_board':
        return const Color(0xFF141B22);
      case 'parchment':
        return const Color(0xFFFAF3E3);
      case 'cornell':
        return const Color(0xFFFFFDF8);
      default:
        return const Color(0xFFFFFFFF);
    }
  }

  double get _canvasWidth =>
      _d(widget.node['canvasWidth'], 1000.0).clamp(320.0, 4000.0);
  double get _canvasHeight =>
      _d(widget.node['canvasHeight'], 1400.0).clamp(320.0, 6000.0);

  Offset _screenToCanvas(Offset local) {
    final scale = _fitScale * _zoom;
    final origin = _paperOrigin;
    return Offset(
      (local.dx - origin.dx) / scale,
      (local.dy - origin.dy) / scale,
    );
  }

  double get _fitScale {
    final w = math.max(1.0, _viewportSize.width - 12.0);
    return w / _canvasWidth;
  }

  Offset get _paperOrigin {
    final scaledW = _canvasWidth * _fitScale * _zoom;
    final dx = (_viewportSize.width - scaledW) / 2.0 + _pan.dx;
    final dy = 6.0 + _pan.dy;
    return Offset(dx, dy);
  }

  void _pushUndoSnapshot() {
    _undoStack.add(List<_InkStroke>.from(_strokes));
    if (_undoStack.length > 40) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _notifyChange() {
    final action = widget.node['onChange'] as String?;
    if (action == null || action.isEmpty) return;
    final base = widget.node['payload'] is Map
        ? <String, Object?>{
            for (final e in (widget.node['payload'] as Map).entries)
              '${e.key}': e.value,
          }
        : <String, Object?>{};
    widget.onAction(action, <String, Object?>{
      ...base,
      'docId': _lastDocKey,
      'strokes': <Map<String, Object?>>[for (final s in _strokes) s.toJson()],
      'strokeCount': _strokes.length,
      'canUndo': _undoStack.isNotEmpty,
      'canRedo': _redoStack.isNotEmpty,
      'stylusDetected': _stylusDetected,
    });
  }

  void _performUndo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _redoStack.add(List<_InkStroke>.from(_strokes));
      _strokes
        ..clear()
        ..addAll(_undoStack.removeLast());
    });
    _notifyChange();
  }

  void _performRedo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _undoStack.add(List<_InkStroke>.from(_strokes));
      _strokes
        ..clear()
        ..addAll(_redoStack.removeLast());
    });
    _notifyChange();
  }

  void _performClear() {
    if (_strokes.isEmpty) return;
    setState(() {
      _pushUndoSnapshot();
      _strokes.clear();
    });
    _notifyChange();
  }

  void _resetView() {
    setState(() {
      _zoom = 1.0;
      _pan = Offset.zero;
    });
  }

  void _zoomBy(double factor) {
    setState(() {
      _zoom = (_zoom * factor).clamp(0.55, 4.0);
    });
  }

  bool _isStylus(PointerEvent e) =>
      e.kind == PointerDeviceKind.stylus ||
      e.kind == PointerDeviceKind.invertedStylus;

  bool _isStylusButtonErase(PointerEvent e) {
    if (e.kind == PointerDeviceKind.invertedStylus) return true;
    if (e.kind == PointerDeviceKind.stylus) {
      return (e.buttons & kSecondaryStylusButton) != 0 ||
          (e.buttons & kPrimaryStylusButton) != 0;
    }
    return false;
  }

  double _extractPressure(PointerEvent e) {
    if (!_pressureEnabled) return 0.65;
    if (_isStylus(e)) {
      final minP = e.pressureMin;
      final maxP = e.pressureMax;
      if (maxP > minP && e.pressure > 0) {
        final norm = ((e.pressure - minP) / (maxP - minP)).clamp(0.0, 1.0);
        // Natural ink pressure curve: gentle start, expressive firm press
        return (0.18 + math.pow(norm, 0.82) * 1.15).clamp(0.18, 1.35);
      }
      return 0.65;
    }
    // Velocity-simulated pressure for touch/mouse so finger writing feels organic too
    final spd = e.delta.distance;
    return (0.95 - (spd * 0.022)).clamp(0.42, 0.98);
  }

  void _eraseStrokesNear(Offset pt, double radius) {
    var removedAny = false;
    final r2 = radius * radius;
    for (var i = _strokes.length - 1; i >= 0; i--) {
      final s = _strokes[i];
      if (!s.bounds.inflate(radius).contains(pt)) continue;
      var hit = false;
      for (final sp in s.points) {
        final dx = sp.x - pt.dx;
        final dy = sp.y - pt.dy;
        if (dx * dx + dy * dy <= r2) {
          hit = true;
          break;
        }
      }
      if (!hit && s.points.length >= 2) {
        for (var j = 0; j < s.points.length - 1; j++) {
          final a = Offset(s.points[j].x, s.points[j].y);
          final b = Offset(s.points[j + 1].x, s.points[j + 1].y);
          if (_distToSegmentSq(pt, a, b) <= r2) {
            hit = true;
            break;
          }
        }
      }
      if (hit) {
        if (!removedAny) {
          _pushUndoSnapshot();
          removedAny = true;
        }
        _strokes.removeAt(i);
      }
    }
    if (removedAny) {
      setState(() {});
    }
  }

  void _onPointerDown(PointerDownEvent e) {
    final isSty = _isStylus(e);
    if (isSty && !_stylusDetected) {
      setState(() => _stylusDetected = true);
    }

    // Track finger touch pointers for 2-finger pinch-zoom & pan (always active!)
    if (!isSty && e.kind == PointerDeviceKind.touch) {
      _touchPointers[e.pointer] = e.localPosition;
      if (_touchPointers.length >= 2) {
        // Cancel any accidental single-finger stroke when 2nd finger lands!
        if (_activePointerId != null && _touchPointers.containsKey(_activePointerId)) {
          _activeStroke = null;
          _activePointerId = null;
        }
        final pts = _touchPointers.values.toList();
        _pinchStartCenter = (pts[0] + pts[1]) / 2.0;
        _pinchStartDist = math.max(12.0, (pts[0] - pts[1]).distance);
        _pinchStartZoom = _zoom;
        _pinchStartPan = _pan;
        setState(() {});
        return;
      }
    }

    if (_readOnly || _tool == 'pan') {
      _singlePanLast = e.localPosition;
      _activePointerId = e.pointer;
      return;
    }

    // True S-Pen Palm Rejection: when stylusOnly is enabled (or stylus already active),
    // ignore hand/palm/finger touches for inking!
    if (!isSty && e.kind == PointerDeviceKind.touch) {
      if (_stylusOnly) return;
      // Heuristic palm rejection: large contact area (> 38px major radius) is a resting palm!
      if (_palmRejection && e.radiusMajor > 36.0) return;
    }

    // If stylus lands while a finger was drawing, stylus wins immediately!
    if (_activePointerId != null && !isSty) return;

    final cPos = _screenToCanvas(e.localPosition);
    final buttonErase = _isStylusButtonErase(e);
    final effectiveTool = buttonErase ? 'eraser_stroke' : _tool;

    _activePointerId = e.pointer;
    _hoverCanvasPos = null;

    if (effectiveTool == 'eraser_stroke') {
      _activePointerIsErasing = true;
      _eraseStrokesNear(cPos, math.max(14.0, _strokeWidth * 2.4));
      return;
    }

    _activePointerIsErasing = false;
    final p = _extractPressure(e);
    final strokeColor = effectiveTool == 'eraser_pixel' ? _paperBg : _strokeColor;
    final strokeW = effectiveTool == 'highlighter'
        ? math.max(14.0, _strokeWidth * 3.4)
        : effectiveTool == 'eraser_pixel'
            ? math.max(12.0, _strokeWidth * 2.8)
            : _strokeWidth;
    final angle = isSty && e.tilt > 0.05 ? e.orientation : 0.74;

    setState(() {
      _activeStroke = _InkStroke(
        id: 'st_${DateTime.now().microsecondsSinceEpoch}_${++_strokeSeq}',
        tool: effectiveTool,
        color: strokeColor,
        width: strokeW,
        tiltAngle: angle,
        points: <_InkPoint>[
          _InkPoint(cPos.dx, cPos.dy, p, tilt: e.tilt, orient: e.orientation),
        ],
      );
    });
  }

  void _onPointerMove(PointerMoveEvent e) {
    final isSty = _isStylus(e);
    if (!isSty && e.kind == PointerDeviceKind.touch) {
      if (_touchPointers.containsKey(e.pointer)) {
        _touchPointers[e.pointer] = e.localPosition;
      }
      if (_touchPointers.length >= 2) {
        final pts = _touchPointers.values.toList();
        final center = (pts[0] + pts[1]) / 2.0;
        final dist = math.max(12.0, (pts[0] - pts[1]).distance);
        final scaleRatio = dist / _pinchStartDist;
        final nextZoom = (_pinchStartZoom * scaleRatio).clamp(0.55, 4.0);
        setState(() {
          _zoom = nextZoom;
          _pan = _pinchStartPan + (center - _pinchStartCenter);
        });
        return;
      }
    }

    if (e.pointer != _activePointerId) return;

    if (_readOnly || _tool == 'pan') {
      if (_singlePanLast != null) {
        final delta = e.localPosition - _singlePanLast!;
        _singlePanLast = e.localPosition;
        setState(() {
          _pan = _pan + delta;
        });
      }
      return;
    }

    final cPos = _screenToCanvas(e.localPosition);
    if (_activePointerIsErasing) {
      _eraseStrokesNear(cPos, math.max(14.0, _strokeWidth * 2.4));
      return;
    }

    final cur = _activeStroke;
    if (cur == null) return;
    final last = cur.points.last;
    final dx = cPos.dx - last.x;
    final dy = cPos.dy - last.y;
    // Sub-pixel jitter filter for crisp smooth handwriting
    if (dx * dx + dy * dy < 1.2) return;

    final rawP = _extractPressure(e);
    // Low-pass filter pressure so lines never wobble harshly
    final smoothP = last.p * 0.45 + rawP * 0.55;
    setState(() {
      cur.points.add(
        _InkPoint(cPos.dx, cPos.dy, smoothP, tilt: e.tilt, orient: e.orientation),
      );
    });
  }

  void _onPointerUpOrCancel(PointerEvent e) {
    _touchPointers.remove(e.pointer);
    if (e.pointer != _activePointerId) return;
    _activePointerId = null;
    _singlePanLast = null;

    if (_activePointerIsErasing) {
      _activePointerIsErasing = false;
      _notifyChange();
      return;
    }

    final cur = _activeStroke;
    if (cur == null) return;

    final finalized = _finalizeStroke(cur);
    setState(() {
      _pushUndoSnapshot();
      _strokes.add(finalized);
      _activeStroke = null;
    });
    _notifyChange();
  }

  void _onPointerHover(PointerHoverEvent e) {
    if (e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.invertedStylus) {
      if (!_stylusDetected) _stylusDetected = true;
      setState(() {
        _hoverCanvasPos = _screenToCanvas(e.localPosition);
        _hoverEraserMode = _isStylusButtonErase(e) ||
            _tool == 'eraser_stroke' ||
            _tool == 'eraser_pixel';
      });
    }
  }

  _InkStroke _finalizeStroke(_InkStroke s) {
    if (s.tool == 'shape' && s.points.length >= 4) {
      final snapped = _recognizeAndSnapShape(s);
      if (snapped != null) return snapped;
    }
    // Light thinning for compact JSON while preserving calligraphic fidelity
    final thinned = _thinPoints(s.points, s.tool == 'calligraphy' ? 1.0 : 1.45);
    return _InkStroke(
      id: s.id,
      tool: s.tool,
      color: s.color,
      width: s.width,
      points: thinned,
      shapeKind: s.shapeKind,
      tiltAngle: s.tiltAngle,
    );
  }

  /// Smart Geometric Shape Recognition: snaps freehand lines, rectangles,
  /// circles/ellipses, and triangles into crisp vector shapes!
  _InkStroke? _recognizeAndSnapShape(_InkStroke s) {
    final pts = s.points;
    final first = pts.first;
    final last = pts.last;
    var minX = first.x;
    var maxX = first.x;
    var minY = first.y;
    var maxY = first.y;
    var pathLen = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final p = pts[i];
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
      if (i > 0) {
        pathLen +=
            math.sqrt(math.pow(p.x - pts[i - 1].x, 2) + math.pow(p.y - pts[i - 1].y, 2));
      }
    }
    final bw = maxX - minX;
    final bh = maxY - minY;
    final diag = math.sqrt(bw * bw + bh * bh);
    if (diag < 18.0 || pathLen < 18.0) return null;

    final startEndDist =
        math.sqrt(math.pow(last.x - first.x, 2) + math.pow(last.y - first.y, 2));

    // 1. Straight line (path length very close to start->end distance)
    if (startEndDist > 20.0 && pathLen / startEndDist < 1.18) {
      return _InkStroke(
        id: s.id,
        tool: 'shape',
        shapeKind: 'line',
        color: s.color,
        width: s.width,
        points: <_InkPoint>[
          _InkPoint(first.x, first.y, 0.8),
          _InkPoint(last.x, last.y, 0.8),
        ],
      );
    }

    // 2. Closed shape: circle/ellipse vs rectangle
    if (startEndDist < diag * 0.42 && bw > 18.0 && bh > 18.0) {
      final cx = (minX + maxX) / 2.0;
      final cy = (minY + maxY) / 2.0;
      final rx = bw / 2.0;
      final ry = bh / 2.0;

      // Measure ellipse fit error vs bounding-box perimeter fit error
      var ellipseErr = 0.0;
      var rectErr = 0.0;
      for (final p in pts) {
        final nx = (p.x - cx) / math.max(1.0, rx);
        final ny = (p.y - cy) / math.max(1.0, ry);
        final radial = math.sqrt(nx * nx + ny * ny);
        ellipseErr += (radial - 1.0).abs();

        final dEdge = math.min(
          math.min((p.x - minX).abs(), (maxX - p.x).abs()) / math.max(1.0, rx),
          math.min((p.y - minY).abs(), (maxY - p.y).abs()) / math.max(1.0, ry),
        );
        rectErr += dEdge;
      }
      ellipseErr /= pts.length;
      rectErr /= pts.length;

      if (ellipseErr < rectErr * 1.12 && ellipseErr < 0.28) {
        // Generate smooth 36-point ellipse/circle
        final isCircle = (rx - ry).abs() / math.max(rx, ry) < 0.22;
        final crx = isCircle ? (rx + ry) / 2.0 : rx;
        final cry = isCircle ? (rx + ry) / 2.0 : ry;
        final outPts = <_InkPoint>[];
        const segs = 36;
        for (var i = 0; i <= segs; i++) {
          final a = (i / segs) * math.pi * 2.0;
          outPts.add(_InkPoint(cx + math.cos(a) * crx, cy + math.sin(a) * cry, 0.8));
        }
        return _InkStroke(
          id: s.id,
          tool: 'shape',
          shapeKind: 'ellipse',
          color: s.color,
          width: s.width,
          points: outPts,
        );
      } else {
        // Crisp rectangle
        return _InkStroke(
          id: s.id,
          tool: 'shape',
          shapeKind: 'rect',
          color: s.color,
          width: s.width,
          points: <_InkPoint>[
            _InkPoint(minX, minY, 0.8),
            _InkPoint(maxX, minY, 0.8),
            _InkPoint(maxX, maxY, 0.8),
            _InkPoint(minX, maxY, 0.8),
            _InkPoint(minX, minY, 0.8),
          ],
        );
      }
    }

    return null;
  }

  List<_InkPoint> _thinPoints(List<_InkPoint> pts, double minDist) {
    if (pts.length <= 3) return List<_InkPoint>.from(pts);
    final out = <_InkPoint>[pts.first];
    final minSq = minDist * minDist;
    for (var i = 1; i < pts.length - 1; i++) {
      final prev = out.last;
      final cur = pts[i];
      final dx = cur.x - prev.x;
      final dy = cur.y - prev.y;
      if (dx * dx + dy * dy >= minSq) {
        out.add(cur);
      }
    }
    out.add(pts.last);
    return out;
  }

  /// Renders the full paper + all ink strokes at crisp resolution to PNG bytes
  /// and dispatches `onExport` with `pngBase64`.
  Future<void> _exportPng() async {
    final action = widget.node['onExport'] as String?;
    if (action == null || action.isEmpty) return;
    try {
      const targetW = 1080;
      final ratio = _canvasHeight / _canvasWidth;
      final targetH = (targetW * ratio).round().clamp(640, 2200);
      final rec = ui.PictureRecorder();
      final canvas = Canvas(
        rec,
        Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
      );
      final sx = targetW / _canvasWidth;
      final sy = targetH / _canvasHeight;
      canvas.scale(sx, sy);

      final painter = _QudsInkPainter(
        strokes: _strokes,
        activeStroke: null,
        canvasWidth: _canvasWidth,
        canvasHeight: _canvasHeight,
        paper: _paper,
        paperBg: _paperBg,
        isRtl: _isRtl,
        hoverPos: null,
        hoverRadius: 0,
        hoverColor: _strokeColor,
        hoverEraser: false,
      );
      painter.paintDocument(canvas);

      final pic = rec.endRecording();
      final img = await pic.toImage(targetW, targetH);
      final bd = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      pic.dispose();
      if (bd == null) return;
      final bytes = Uint8List.view(bd.buffer);
      final b64 = base64Encode(bytes);
      await widget.onAction(action, <String, Object?>{
        'docId': _lastDocKey,
        'pngBase64': b64,
        'width': targetW,
        'height': targetH,
        'strokeCount': _strokes.length,
      });
    } catch (_) {
      // Best-effort export
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawH = widget.node['height'];
    final double? height = (rawH == 'fill' || (rawH is num && rawH <= 0))
        ? null
        : _d(rawH, 420.0).clamp(180.0, 1200.0);
    final radius = _d(widget.node['radius'], 16.0).clamp(0.0, 32.0);
    final borderColor = _parseColor(widget.node['borderColor']) ??
        (_paper == 'dark_board'
            ? const Color(0xFF2D3947)
            : const Color(0xFFD5DCE6));
    final darkSurface = _paper == 'dark_board';

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: darkSurface ? const Color(0xFF0B1016) : const Color(0xFFE7ECF2),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          _viewportSize = Size(
            math.max(1.0, constraints.maxWidth),
            math.max(1.0, constraints.maxHeight),
          );
          final scale = _fitScale * _zoom;
          final origin = _paperOrigin;

          return Stack(
            children: [
              Positioned.fill(
                child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: <Type, GestureRecognizerFactory>{
                    _InkEagerArenaRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                            _InkEagerArenaRecognizer>(
                      () => _InkEagerArenaRecognizer(
                        shouldClaim: (e) {
                          if (_isStylus(e)) return true;
                          if (!_stylusOnly) return true;
                          return _touchPointers.isNotEmpty;
                        },
                      ),
                      (_InkEagerArenaRecognizer inst) {
                        inst.shouldClaim = (e) {
                          if (_isStylus(e)) return true;
                          if (!_stylusOnly) return true;
                          return _touchPointers.isNotEmpty;
                        };
                      },
                    ),
                  },
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _onPointerDown,
                    onPointerMove: _onPointerMove,
                    onPointerUp: _onPointerUpOrCancel,
                    onPointerCancel: _onPointerUpOrCancel,
                    onPointerHover: _onPointerHover,
                    onPointerSignal: (event) {
                      if (event is PointerScrollEvent) {
                        _zoomBy(event.scrollDelta.dy > 0 ? 0.90 : 1.11);
                      }
                    },
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: _viewportSize,
                        painter: _QudsInkViewportPainter(
                          scale: scale,
                          origin: origin,
                          docPainter: _QudsInkPainter(
                            strokes: _strokes,
                            activeStroke: _activeStroke,
                            canvasWidth: _canvasWidth,
                            canvasHeight: _canvasHeight,
                            paper: _paper,
                            paperBg: _paperBg,
                            isRtl: _isRtl,
                            hoverPos: _hoverCanvasPos,
                            hoverRadius: math.max(5.0, _strokeWidth * 1.4),
                            hoverColor: _strokeColor,
                            hoverEraser: _hoverEraserMode,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_showHud)
                Positioned(
                  bottom: 8,
                  left: 8,
                  right: 8,
                  child: IgnorePointer(
                    ignoring: false,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Left mini status pill (S-Pen / Palm rejection / Zoom)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: (darkSurface
                                    ? const Color(0xFF1F2937)
                                    : const Color(0xFF111827))
                                .withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _stylusOnly
                                    ? Icons.draw_rounded
                                    : Icons.touch_app_rounded,
                                size: 13,
                                color: _stylusDetected || _stylusOnly
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFFE5E7EB),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _stylusOnly
                                    ? 'S-Pen فقط · ${(_zoom * 100).round()}%'
                                    : '${_stylusDetected ? 'S-Pen' : 'رسم'} · ${(_zoom * 100).round()}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Right quick canvas action pills (Undo / Redo / Zoom Reset)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (darkSurface
                                    ? const Color(0xFF1F2937)
                                    : const Color(0xFF111827))
                                .withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _HudIconBtn(
                                icon: Icons.undo_rounded,
                                enabled: _undoStack.isNotEmpty,
                                onTap: _performUndo,
                              ),
                              _HudIconBtn(
                                icon: Icons.redo_rounded,
                                enabled: _redoStack.isNotEmpty,
                                onTap: _performRedo,
                              ),
                              _HudIconBtn(
                                icon: Icons.zoom_in_rounded,
                                enabled: _zoom < 3.9,
                                onTap: () => _zoomBy(1.25),
                              ),
                              _HudIconBtn(
                                icon: Icons.zoom_out_rounded,
                                enabled: _zoom > 0.6,
                                onTap: () => _zoomBy(0.80),
                              ),
                              if ((_zoom - 1.0).abs() > 0.04 ||
                                  _pan.distance > 4.0)
                                _HudIconBtn(
                                  icon: Icons.center_focus_strong_rounded,
                                  enabled: true,
                                  onTap: _resetView,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _HudIconBtn extends StatelessWidget {
  const _HudIconBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Icon(
          icon,
          size: 16,
          color: enabled ? Colors.white : Colors.white.withValues(alpha: 0.32),
        ),
      ),
    );
  }
}

class _QudsInkViewportPainter extends CustomPainter {
  _QudsInkViewportPainter({
    required this.scale,
    required this.origin,
    required this.docPainter,
  });

  final double scale;
  final Offset origin;
  final _QudsInkPainter docPainter;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale, scale);

    // Subtle paper drop shadow
    final sheetRect =
        Rect.fromLTWH(0, 0, docPainter.canvasWidth, docPainter.canvasHeight);
    canvas.drawRRect(
      RRect.fromRectAndRadius(sheetRect.shift(const Offset(0, 4)), const Radius.circular(12)),
      Paint()
        ..color = const Color(0x22000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.clipRRect(RRect.fromRectAndRadius(sheetRect, const Radius.circular(10)));
    docPainter.paintDocument(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _QudsInkViewportPainter oldDelegate) => true;
}

class _QudsInkPainter {
  const _QudsInkPainter({
    required this.strokes,
    required this.activeStroke,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.paper,
    required this.paperBg,
    required this.isRtl,
    required this.hoverPos,
    required this.hoverRadius,
    required this.hoverColor,
    required this.hoverEraser,
  });

  final List<_InkStroke> strokes;
  final _InkStroke? activeStroke;
  final double canvasWidth;
  final double canvasHeight;
  final String paper;
  final Color paperBg;
  final bool isRtl;
  final Offset? hoverPos;
  final double hoverRadius;
  final Color hoverColor;
  final bool hoverEraser;

  void paintDocument(Canvas canvas) {
    final rect = Rect.fromLTWH(0, 0, canvasWidth, canvasHeight);
    canvas.drawRect(rect, Paint()..color = paperBg);

    _paintPaperTemplate(canvas);

    // Layer 1: Highlighters beneath ink so text & lines stay crisp on top!
    for (final s in strokes) {
      if (s.tool == 'highlighter') _paintStroke(canvas, s);
    }
    if (activeStroke != null && activeStroke!.tool == 'highlighter') {
      _paintStroke(canvas, activeStroke!);
    }

    // Layer 2: All regular ink, calligraphy, pencil, shapes, and pixel eraser
    for (final s in strokes) {
      if (s.tool != 'highlighter') _paintStroke(canvas, s);
    }
    if (activeStroke != null && activeStroke!.tool != 'highlighter') {
      _paintStroke(canvas, activeStroke!);
    }

    // Layer 3: S-Pen live hover cursor ring
    if (hoverPos != null) {
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = hoverEraser
            ? const Color(0xFFEF4444)
            : hoverColor.withValues(alpha: 0.72);
      canvas.drawCircle(hoverPos!, hoverRadius, ringPaint);
      canvas.drawCircle(
        hoverPos!,
        2.0,
        Paint()..color = hoverEraser ? const Color(0xFFEF4444) : hoverColor,
      );
    }
  }

  void _paintPaperTemplate(Canvas canvas) {
    final isDark = paper == 'dark_board';
    final lineCol = isDark
        ? const Color(0xFF283544)
        : paper == 'parchment'
            ? const Color(0xFFE5D4B3)
            : const Color(0xFFDDE5F0);
    final marginCol =
        isDark ? const Color(0xFF3E4F63) : const Color(0xFFF3B4B4);

    if (paper == 'blank') return;

    if (paper == 'lined' || paper == 'parchment') {
      final p = Paint()
        ..color = lineCol
        ..strokeWidth = 1.1;
      for (var y = 72.0; y < canvasHeight; y += 44.0) {
        canvas.drawLine(Offset(0, y), Offset(canvasWidth, y), p);
      }
      final mx = isRtl ? canvasWidth - 88.0 : 88.0;
      canvas.drawLine(
        Offset(mx, 0),
        Offset(mx, canvasHeight),
        Paint()
          ..color = marginCol.withValues(alpha: 0.72)
          ..strokeWidth = 1.4,
      );
      return;
    }

    if (paper == 'grid') {
      final minor = Paint()
        ..color = lineCol.withValues(alpha: 0.72)
        ..strokeWidth = 0.9;
      final major = Paint()
        ..color = lineCol
        ..strokeWidth = 1.45;
      var i = 0;
      for (var x = 0.0; x <= canvasWidth; x += 36.0) {
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, canvasHeight),
          i % 5 == 0 ? major : minor,
        );
        i++;
      }
      i = 0;
      for (var y = 0.0; y <= canvasHeight; y += 36.0) {
        canvas.drawLine(
          Offset(0, y),
          Offset(canvasWidth, y),
          i % 5 == 0 ? major : minor,
        );
        i++;
      }
      return;
    }

    if (paper == 'dotted' || paper == 'dark_board') {
      final dp = Paint()
        ..color = isDark
            ? const Color(0xFF3A4D61)
            : const Color(0xFFBCC8D8);
      for (var y = 36.0; y < canvasHeight; y += 36.0) {
        for (var x = 36.0; x < canvasWidth; x += 36.0) {
          canvas.drawCircle(Offset(x, y), 1.65, dp);
        }
      }
      return;
    }

    if (paper == 'cornell') {
      final lp = Paint()
        ..color = lineCol
        ..strokeWidth = 1.05;
      final divP = Paint()
        ..color = const Color(0xFF0F766E).withValues(alpha: 0.35)
        ..strokeWidth = 2.0;
      const headerY = 128.0;
      final summaryY = canvasHeight - 230.0;
      final cueX = isRtl ? canvasWidth - 260.0 : 260.0;
      // Header & summary dividers
      canvas.drawLine(Offset(0, headerY), Offset(canvasWidth, headerY), divP);
      canvas.drawLine(Offset(0, summaryY), Offset(canvasWidth, summaryY), divP);
      canvas.drawLine(Offset(cueX, headerY), Offset(cueX, summaryY), divP);
      for (var y = headerY + 42.0; y < summaryY; y += 42.0) {
        canvas.drawLine(Offset(0, y), Offset(canvasWidth, y), lp);
      }
      for (var y = summaryY + 42.0; y < canvasHeight - 16.0; y += 42.0) {
        canvas.drawLine(Offset(0, y), Offset(canvasWidth, y), lp);
      }
      return;
    }

    if (paper == 'todo_sheet') {
      final lp = Paint()
        ..color = lineCol
        ..strokeWidth = 1.1;
      final boxP = Paint()
        ..color = const Color(0xFF0F766E).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      final bx = isRtl ? canvasWidth - 68.0 : 42.0;
      for (var y = 84.0; y < canvasHeight - 24.0; y += 56.0) {
        canvas.drawLine(Offset(28, y), Offset(canvasWidth - 28, y), lp);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, y - 34.0, 24.0, 24.0),
            const Radius.circular(6),
          ),
          boxP,
        );
      }
    }
  }

  void _paintStroke(Canvas canvas, _InkStroke s) {
    final pts = s.points;
    if (pts.isEmpty) return;

    if (s.tool == 'highlighter') {
      final p = Paint()
        ..color = s.color.withValues(alpha: 0.34)
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.square
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      _drawSmoothPolyline(canvas, pts, p);
      return;
    }

    if (s.tool == 'shape' || s.tool == 'eraser_pixel') {
      final p = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.shapeKind == 'line' || s.shapeKind == 'rect') {
        final path = Path()..moveTo(pts.first.x, pts.first.y);
        for (var i = 1; i < pts.length; i++) {
          path.lineTo(pts[i].x, pts[i].y);
        }
        canvas.drawPath(path, p);
      } else {
        _drawSmoothPolyline(canvas, pts, p);
      }
      return;
    }

    if (pts.length == 1) {
      final r = (s.width * pts.first.p * 0.55).clamp(0.6, 36.0);
      canvas.drawCircle(
        Offset(pts.first.x, pts.first.y),
        r,
        Paint()..color = s.tool == 'pencil' ? s.color.withValues(alpha: 0.72) : s.color,
      );
      return;
    }

    // Arabic Calligraphy (Qalam) angled chisel ribbon!
    if (s.tool == 'calligraphy') {
      final nibAngle = s.tiltAngle;
      final cosA = math.cos(nibAngle);
      final sinA = math.sin(nibAngle);
      final fillPaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final ha = (s.width * (0.65 + a.p * 0.75)) * 0.55;
        final hb = (s.width * (0.65 + b.p * 0.75)) * 0.55;
        final poly = Path()
          ..moveTo(a.x - cosA * ha, a.y - sinA * ha)
          ..lineTo(a.x + cosA * ha, a.y + sinA * ha)
          ..lineTo(b.x + cosA * hb, b.y + sinA * hb)
          ..lineTo(b.x - cosA * hb, b.y - sinA * hb)
          ..close();
        canvas.drawPath(poly, fillPaint);
      }
      return;
    }

    // Pencil: soft layered graphite grain responding to pressure!
    if (s.tool == 'pencil') {
      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final pMid = ((a.p + b.p) * 0.5).clamp(0.15, 1.35);
        final alpha = (0.28 + pMid * 0.44).clamp(0.22, 0.86);
        final w = (s.width * (0.55 + pMid * 0.65)).clamp(0.7, 26.0);
        canvas.drawLine(
          Offset(a.x, a.y),
          Offset(b.x, b.y),
          Paint()
            ..color = s.color.withValues(alpha: alpha)
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..style = PaintingStyle.stroke,
        );
      }
      return;
    }

    // Fountain Pen & Fineliner: variable pressure-sensitive tapered quadratic Bezier ink!
    final basePaint = Paint()
      ..color = s.color
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final isFountain = s.tool == 'fountain';
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final avgP = (p0.p + p1.p) * 0.5;
      final factor = isFountain ? (0.30 + avgP * 0.98) : (0.72 + avgP * 0.36);
      basePaint.strokeWidth = (s.width * factor).clamp(0.6, 40.0);

      if (i == 0) {
        final mid = Offset((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5);
        canvas.drawLine(Offset(p0.x, p0.y), mid, basePaint);
      } else {
        final prev = pts[i - 1];
        final startMid = Offset((prev.x + p0.x) * 0.5, (prev.y + p0.y) * 0.5);
        final endMid = Offset((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5);
        final seg = Path()
          ..moveTo(startMid.dx, startMid.dy)
          ..quadraticBezierTo(p0.x, p0.y, endMid.dx, endMid.dy);
        canvas.drawPath(seg, basePaint);
      }
    }
    // Tail cap to final point
    final last = pts.last;
    final prev = pts[pts.length - 2];
    basePaint.strokeWidth = (s.width * (isFountain ? (0.30 + last.p * 0.98) : 0.85)).clamp(0.6, 40.0);
    canvas.drawLine(
      Offset((prev.x + last.x) * 0.5, (prev.y + last.y) * 0.5),
      Offset(last.x, last.y),
      basePaint,
    );
  }

  void _drawSmoothPolyline(Canvas canvas, List<_InkPoint> pts, Paint paint) {
    if (pts.length == 1) {
      canvas.drawCircle(
        Offset(pts.first.x, pts.first.y),
        paint.strokeWidth * 0.5,
        Paint()..color = paint.color,
      );
      return;
    }
    final path = Path()..moveTo(pts.first.x, pts.first.y);
    for (var i = 1; i < pts.length - 1; i++) {
      final midX = (pts[i].x + pts[i + 1].x) * 0.5;
      final midY = (pts[i].y + pts[i + 1].y) * 0.5;
      path.quadraticBezierTo(pts[i].x, pts[i].y, midX, midY);
    }
    path.lineTo(pts.last.x, pts.last.y);
    canvas.drawPath(path, paint);
  }
}

double _distToSegmentSq(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
  if (lenSq < 1e-6) return (p - a).distanceSquared;
  final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq)
      .clamp(0.0, 1.0);
  final proj = Offset(a.dx + t * ab.dx, a.dy + t * ab.dy);
  return (p - proj).distanceSquared;
}

double _d(Object? v, [double fallback = 0.0]) {
  if (v is num) return v.toDouble();
  return double.tryParse('$v') ?? fallback;
}

int _i(Object? v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  return int.tryParse('$v') ?? fallback;
}

Color? _parseColor(Object? raw) {
  if (raw is! String) return null;
  var s = raw.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 6) s = 'FF$s';
  if (s.length != 8) return null;
  final val = int.tryParse(s, radix: 16);
  return val == null ? null : Color(val);
}

String _colorToHex(Color c) {
  final a = (c.a * 255).round().clamp(0, 255);
  final r = (c.r * 255).round().clamp(0, 255);
  final g = (c.g * 255).round().clamp(0, 255);
  final b = (c.b * 255).round().clamp(0, 255);
  if (a == 255) {
    return '#${r.toRadixString(16).padLeft(2, '0')}${g.toRadixString(16).padLeft(2, '0')}${b.toRadixString(16).padLeft(2, '0')}'.toUpperCase();
  }
  return '#${a.toRadixString(16).padLeft(2, '0')}${r.toRadixString(16).padLeft(2, '0')}${g.toRadixString(16).padLeft(2, '0')}${b.toRadixString(16).padLeft(2, '0')}'.toUpperCase();
}

/// Immediately claims the Flutter gesture arena for active drawing/S-Pen
/// pointers so any ancestor [Scrollable] (e.g. `SingleChildScrollView`) cannot
/// steal vertical/horizontal drags while the user is writing or sketching.
class _InkEagerArenaRecognizer extends OneSequenceGestureRecognizer {
  _InkEagerArenaRecognizer({required this.shouldClaim});

  bool Function(PointerDownEvent event) shouldClaim;

  @override
  String get debugDescription => 'quds_ink_eager_arena';

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (!shouldClaim(event)) return;
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}
}
