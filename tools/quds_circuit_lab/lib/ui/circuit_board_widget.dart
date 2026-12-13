import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kernel/circuit_kernel.dart';
import '../kernel/circuit_model.dart';
import '../kernel/circuit_solver.dart';

/// Editing tool active on [InteractiveCircuitBoard].
enum CircuitBoardTool {
  select,
  wire,
  place,
}

/// Interactive 60 FPS drag-and-drop electrical schematic canvas supporting:
/// - Dropping components from palette via [DragTarget<CircuitComponentType>]
/// - Tap-drag wire & component drawing with magnetic grid snapping
/// - Direct dragging of components and individual terminal endpoints
/// - Tap-to-toggle switches & tap-to-select properties
/// - Smooth pan/zoom & animated glowing electron/conventional current orbs
class InteractiveCircuitBoard extends StatefulWidget {
  const InteractiveCircuitBoard({
    super.key,
    required this.host,
    this.isArabic = true,
    this.activeTool = CircuitBoardTool.select,
    this.placeType,
    this.onToolReset,
    this.onComponentTapped,
    this.interactive = true,
    this.height,
  });

  final QudsCircuitKernelHost host;
  final bool isArabic;
  final CircuitBoardTool activeTool;
  final CircuitComponentType? placeType;
  final VoidCallback? onToolReset;
  final ValueChanged<String>? onComponentTapped;
  final bool interactive;
  final double? height;

  @override
  State<InteractiveCircuitBoard> createState() =>
      _InteractiveCircuitBoardState();
}

class _InteractiveCircuitBoardState extends State<InteractiveCircuitBoard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  double _gridSize = 28.0;
  Offset _panOffset = const Offset(24, 24);
  bool _hasAutoCentered = false;
  String? _lastCenteredPreset;

  // Interactive gesture state
  _DragKind _dragKind = _DragKind.none;
  String? _dragCompId;
  GridPoint? _dragStartGrid;
  GridPoint? _dragCurrentGrid;
  Offset? _panStartFocal;
  Offset? _panStartOffset;
  bool _dragUndoPushed = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
    widget.host.addListener(_onHostChanged);
  }

  @override
  void didUpdateWidget(covariant InteractiveCircuitBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != widget.host) {
      oldWidget.host.removeListener(_onHostChanged);
      widget.host.addListener(_onHostChanged);
    }
    _syncAnimation();
  }

  void _onHostChanged() {
    _syncAnimation();
    if (_lastCenteredPreset != widget.host.activePresetId) {
      _hasAutoCentered = false;
      _lastCenteredPreset = widget.host.activePresetId;
    }
    if (mounted) setState(() {});
  }

  void _syncAnimation() {
    if (widget.host.simulationRunning) {
      if (!_anim.isAnimating) _anim.repeat();
    } else {
      if (_anim.isAnimating) _anim.stop();
    }
  }

  @override
  void dispose() {
    widget.host.removeListener(_onHostChanged);
    _anim.dispose();
    super.dispose();
  }

  void _autoFit(Size size) {
    if (size.width <= 40 || size.height <= 40) return;
    final comps = widget.host.document.components;
    if (comps.isEmpty) {
      _gridSize = 28.0;
      _panOffset = Offset(size.width * 0.12, size.height * 0.14);
      _hasAutoCentered = true;
      return;
    }
    var minX = comps.first.p1.x;
    var maxX = comps.first.p1.x;
    var minY = comps.first.p1.y;
    var maxY = comps.first.p1.y;
    for (final c in comps) {
      for (final p in [c.p1, c.p2]) {
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
      }
    }
    final spanX = math.max(4, maxX - minX + 3).toDouble();
    final spanY = math.max(4, maxY - minY + 3).toDouble();
    final fitGrid = math.min(size.width / spanX, size.height / spanY);
    _gridSize = fitGrid.clamp(20.0, 44.0);

    final cx = (minX + maxX) / 2.0 * _gridSize;
    final cy = (minY + maxY) / 2.0 * _gridSize;
    _panOffset = Offset(size.width / 2.0 - cx, size.height / 2.0 - cy);
    _hasAutoCentered = true;
  }

  Offset _gridToScreen(GridPoint p) =>
      Offset(p.x * _gridSize + _panOffset.dx, p.y * _gridSize + _panOffset.dy);

  GridPoint _screenToGrid(Offset local) => GridPoint(
        ((local.dx - _panOffset.dx) / _gridSize).round(),
        ((local.dy - _panOffset.dy) / _gridSize).round(),
      );

  ({String id, _HitPart part})? _hitTest(Offset local) {
    final selectedId = widget.host.selectedComponentId;
    // 1. Check endpoints of currently selected component first for easy stretching
    if (selectedId != null) {
      final sel = widget.host.document.byId(selectedId);
      if (sel != null) {
        if ((local - _gridToScreen(sel.p1)).distance <= 18) {
          return (id: sel.id, part: _HitPart.p1);
        }
        if (!sel.type.isOneTerminal &&
            (local - _gridToScreen(sel.p2)).distance <= 18) {
          return (id: sel.id, part: _HitPart.p2);
        }
      }
    }

    // 2. Hit test non-wire components first, then wires
    final comps = widget.host.document.components;
    for (final passWires in [false, true]) {
      for (var i = comps.length - 1; i >= 0; i--) {
        final c = comps[i];
        if ((c.type == CircuitComponentType.wire) != passWires) continue;
        final a = _gridToScreen(c.p1);
        final b = _gridToScreen(c.p2);
        if (c.type.isOneTerminal) {
          if ((local - a).distance <= 20) {
            return (id: c.id, part: _HitPart.body);
          }
          continue;
        }
        final dist = _distanceToSegment(local, a, b);
        if (dist <= (passWires ? 13.0 : 20.0)) {
          return (id: c.id, part: _HitPart.body);
        }
      }
    }
    return null;
  }

  void _handleTapUp(TapUpDetails details) {
    if (!widget.interactive) return;
    final local = details.localPosition;

    if (widget.activeTool == CircuitBoardTool.place &&
        widget.placeType != null) {
      final pt = _screenToGrid(local);
      final type = widget.placeType!;
      final p2 = type.isOneTerminal ? pt : GridPoint(pt.x + 3, pt.y);
      widget.host.addComponentVisual(type, pt, p2);
      widget.onToolReset?.call();
      return;
    }

    final hit = _hitTest(local);
    if (hit == null) {
      widget.host.selectComponent(null);
      return;
    }
    final comp = widget.host.document.byId(hit.id);
    if (comp != null &&
        comp.type == CircuitComponentType.switchComp &&
        widget.host.selectedComponentId == comp.id) {
      widget.host.toggleSwitchVisual(comp.id);
    } else if (comp != null && comp.type == CircuitComponentType.switchComp) {
      widget.host.selectComponent(comp.id);
      widget.host.toggleSwitchVisual(comp.id);
    } else {
      widget.host.selectComponent(hit.id);
    }
    widget.onComponentTapped?.call(hit.id);
  }

  void _handlePanStart(DragStartDetails details) {
    if (!widget.interactive) return;
    final local = details.localPosition;
    final gridPt = _screenToGrid(local);
    _dragUndoPushed = false;

    if (widget.activeTool == CircuitBoardTool.wire ||
        (widget.activeTool == CircuitBoardTool.place &&
            widget.placeType != null)) {
      _dragKind = _DragKind.drawNew;
      _dragStartGrid = gridPt;
      _dragCurrentGrid = gridPt;
      setState(() {});
      return;
    }

    final hit = _hitTest(local);
    if (hit != null) {
      widget.host.selectComponent(hit.id);
      _dragCompId = hit.id;
      _dragStartGrid = gridPt;
      _dragCurrentGrid = gridPt;
      _dragKind = switch (hit.part) {
        _HitPart.p1 => _DragKind.moveP1,
        _HitPart.p2 => _DragKind.moveP2,
        _HitPart.body => _DragKind.moveBody,
      };
      setState(() {});
      return;
    }

    _dragKind = _DragKind.panBoard;
    _panStartFocal = local;
    _panStartOffset = _panOffset;
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    if (!widget.interactive) return;
    final local = details.localPosition;
    final gridPt = _screenToGrid(local);

    switch (_dragKind) {
      case _DragKind.panBoard:
        if (_panStartFocal != null && _panStartOffset != null) {
          setState(() {
            _panOffset = _panStartOffset! + (local - _panStartFocal!);
          });
        }
      case _DragKind.drawNew:
        if (_dragCurrentGrid != gridPt) {
          setState(() => _dragCurrentGrid = gridPt);
        }
      case _DragKind.moveP1:
        if (_dragCompId != null && _dragCurrentGrid != gridPt) {
          widget.host.moveTerminalVisual(
            _dragCompId!,
            isFirstTerminal: true,
            target: gridPt,
            pushUndo: !_dragUndoPushed,
          );
          _dragUndoPushed = true;
          _dragCurrentGrid = gridPt;
        }
      case _DragKind.moveP2:
        if (_dragCompId != null && _dragCurrentGrid != gridPt) {
          widget.host.moveTerminalVisual(
            _dragCompId!,
            isFirstTerminal: false,
            target: gridPt,
            pushUndo: !_dragUndoPushed,
          );
          _dragUndoPushed = true;
          _dragCurrentGrid = gridPt;
        }
      case _DragKind.moveBody:
        if (_dragCompId != null && _dragCurrentGrid != null) {
          final dx = gridPt.x - _dragCurrentGrid!.x;
          final dy = gridPt.y - _dragCurrentGrid!.y;
          if (dx != 0 || dy != 0) {
            widget.host.moveComponentVisual(
              _dragCompId!,
              dx,
              dy,
              pushUndo: !_dragUndoPushed,
            );
            _dragUndoPushed = true;
            _dragCurrentGrid = gridPt;
          }
        }
      case _DragKind.none:
        break;
    }
  }

  void _handlePanEnd(DragEndDetails _) {
    if (_dragKind == _DragKind.drawNew &&
        _dragStartGrid != null &&
        _dragCurrentGrid != null) {
      final type = widget.activeTool == CircuitBoardTool.wire
          ? CircuitComponentType.wire
          : (widget.placeType ?? CircuitComponentType.resistor);
      final p1 = _dragStartGrid!;
      final p2 = type.isOneTerminal
          ? p1
          : (_dragCurrentGrid == p1
              ? GridPoint(p1.x + 3, p1.y)
              : _dragCurrentGrid!);
      widget.host.addComponentVisual(type, p1, p2);
      if (widget.activeTool == CircuitBoardTool.place) {
        widget.onToolReset?.call();
      }
    }
    setState(() {
      _dragKind = _DragKind.none;
      _dragCompId = null;
      _dragStartGrid = null;
      _dragCurrentGrid = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (!_hasAutoCentered) {
          _autoFit(size);
        }

        return DragTarget<CircuitComponentType>(
          onAcceptWithDetails: (details) {
            if (!widget.interactive) return;
            final box = context.findRenderObject() as RenderBox?;
            if (box == null) return;
            final local = box.globalToLocal(details.offset);
            final p1 = _screenToGrid(local);
            final type = details.data;
            final p2 = type.isOneTerminal ? p1 : GridPoint(p1.x + 3, p1.y);
            widget.host.addComponentVisual(type, p1, p2);
            widget.onToolReset?.call();
          },
          builder: (context, candidateData, rejectedData) {
            final isHoveringDrop = candidateData.isNotEmpty;
            return Container(
              decoration: BoxDecoration(
                color: const Color(0xFF101820),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isHoveringDrop
                      ? const Color(0xFF38BDF8)
                      : const Color(0xFF22303E),
                  width: isHoveringDrop ? 2.0 : 1.0,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: _handleTapUp,
                      onPanStart: _handlePanStart,
                      onPanUpdate: _handlePanUpdate,
                      onPanEnd: _handlePanEnd,
                      child: AnimatedBuilder(
                        animation: _anim,
                        builder: (context, _) => CustomPaint(
                          painter: _CircuitBoardPainter(
                            doc: widget.host.document,
                            dc: widget.host.dcResult,
                            selectedId: widget.host.selectedComponentId,
                            gridSize: _gridSize,
                            panOffset: _panOffset,
                            phase: _anim.value,
                            electronFlow: widget.host.electronFlow,
                            showCurrents: widget.host.showCurrents,
                            showVoltages: widget.host.showVoltages,
                            ghostType: _dragKind == _DragKind.drawNew
                                ? (widget.activeTool == CircuitBoardTool.wire
                                    ? CircuitComponentType.wire
                                    : widget.placeType)
                                : null,
                            ghostStart: _dragStartGrid,
                            ghostEnd: _dragCurrentGrid,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Top circuit title & subtitle header (matches reference screenshot)
                  if (widget.host.document.title.isNotEmpty)
                    Positioned(
                      top: 10,
                      left: 12,
                      right: 92,
                      child: IgnorePointer(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.host.document.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                            if (widget.host.document.subtitle.isNotEmpty)
                              Text(
                                widget.host.document.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),

                  // Bottom electron/conventional flow legend
                  Positioned(
                    bottom: 8,
                    left: 12,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xCC0F172A),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF1E293B)),
                        ),
                        child: Text(
                          widget.host.electronFlow
                              ? (widget.isArabic
                                  ? 'النقاط المضيئة = تدفق الإلكترونات (− ← +)'
                                  : 'Glowing dots = electron flow (− → +)')
                              : (widget.isArabic
                                  ? 'النقاط المضيئة = التيار الاصطلاحي (+ ← −)'
                                  : 'Glowing dots = conventional current (+ → −)'),
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Zoom / Center controls
                  if (widget.interactive)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MiniCanvasBtn(
                            icon: Icons.remove,
                            tooltip: 'Zoom Out',
                            onTap: () => setState(() {
                              _gridSize = (_gridSize - 4).clamp(16.0, 56.0);
                            }),
                          ),
                          const SizedBox(width: 4),
                          _MiniCanvasBtn(
                            icon: Icons.add,
                            tooltip: 'Zoom In',
                            onTap: () => setState(() {
                              _gridSize = (_gridSize + 4).clamp(16.0, 56.0);
                            }),
                          ),
                          const SizedBox(width: 4),
                          _MiniCanvasBtn(
                            icon: Icons.center_focus_strong,
                            tooltip:
                                widget.isArabic ? 'توسيط الدارة' : 'Fit View',
                            onTap: () => setState(() {
                              _autoFit(size);
                            }),
                          ),
                        ],
                      ),
                    ),

                  // Warning pill if short-circuit or singular matrix
                  if (widget.host.dcResult.warnings.isNotEmpty)
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xDD7F1D1D),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFEF4444)),
                        ),
                        child: Text(
                          widget.host.dcResult.warnings.first,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );

    if (widget.height != null) {
      return SizedBox(height: widget.height, child: content);
    }
    return content;
  }

  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq < 1e-6) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq)
        .clamp(0.0, 1.0);
    final proj = Offset(a.dx + t * ab.dx, a.dy + t * ab.dy);
    return (p - proj).distance;
  }
}

enum _DragKind { none, panBoard, drawNew, moveBody, moveP1, moveP2 }

enum _HitPart { body, p1, p2 }

class _MiniCanvasBtn extends StatelessWidget {
  const _MiniCanvasBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: const Color(0xCC1E293B),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Icon(icon, size: 15, color: const Color(0xFFE2E8F0)),
          ),
        ),
      );
}

class _CircuitBoardPainter extends CustomPainter {
  const _CircuitBoardPainter({
    required this.doc,
    required this.dc,
    required this.selectedId,
    required this.gridSize,
    required this.panOffset,
    required this.phase,
    required this.electronFlow,
    required this.showCurrents,
    required this.showVoltages,
    this.ghostType,
    this.ghostStart,
    this.ghostEnd,
  });

  final CircuitDocument doc;
  final CircuitDcResult dc;
  final String? selectedId;
  final double gridSize;
  final Offset panOffset;
  final double phase;
  final bool electronFlow;
  final bool showCurrents;
  final bool showVoltages;
  final CircuitComponentType? ghostType;
  final GridPoint? ghostStart;
  final GridPoint? ghostEnd;

  Offset _pt(GridPoint g) =>
      Offset(g.x * gridSize + panOffset.dx, g.y * gridSize + panOffset.dy);

  @override
  void paint(Canvas canvas, Size size) {
    _drawGrid(canvas, size);

    // 1. Draw wires first so symbols sit cleanly on top
    for (final c in doc.components) {
      if (c.type == CircuitComponentType.wire) {
        _drawComponent(canvas, c);
      }
    }
    // 2. Draw all other electrical components
    for (final c in doc.components) {
      if (c.type != CircuitComponentType.wire) {
        _drawComponent(canvas, c);
      }
    }

    // 3. Draw schematic junction dots & named node labels
    _drawJunctionsAndNodeLabels(canvas);

    // 4. Draw ghost preview when dragging a new component or wire
    if (ghostType != null && ghostStart != null && ghostEnd != null) {
      final a = _pt(ghostStart!);
      final b = _pt(ghostEnd!);
      final paint = Paint()
        ..color = const Color(0xAA38BDF8)
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke;
      canvas.drawLine(a, b, paint);
      canvas.drawCircle(a, 5, Paint()..color = const Color(0xFF38BDF8));
      canvas.drawCircle(b, 5, Paint()..color = const Color(0xFF38BDF8));
    }
  }

  void _drawGrid(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0xFF192430)
      ..strokeWidth = 0.8;
    final startX = panOffset.dx % gridSize;
    final startY = panOffset.dy % gridSize;
    for (double x = startX; x < size.width; x += gridSize) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = startY; y < size.height; y += gridSize) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
  }

  void _drawComponent(Canvas canvas, CircuitComponent c) {
    final a = _pt(c.p1);
    final b = _pt(c.p2);
    final sol = dc.branch(c.id);
    final current = sol?.current ?? 0.0;
    final absI = current.abs();
    final isSelected = c.id == selectedId;
    final baseColor = _parseHex(c.colorHex);

    if (c.type == CircuitComponentType.ground) {
      _drawGround(canvas, a, isSelected);
      return;
    }

    final diff = b - a;
    final len = diff.distance;
    if (len < 1.0) return;
    final angle = math.atan2(diff.dy, diff.dx);

    // Selection glow halo
    if (isSelected) {
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = const Color(0x3838BDF8)
          ..strokeWidth = 18
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.save();
    canvas.translate(a.dx, a.dy);
    canvas.rotate(angle);

    final leadPaint = Paint()
      ..color = isSelected ? const Color(0xFF38BDF8) : const Color(0xFFCBD5E1)
      ..strokeWidth = c.type == CircuitComponentType.wire ? 2.4 : 2.1
      ..strokeCap = StrokeCap.round;

    switch (c.type) {
      case CircuitComponentType.wire:
        canvas.drawLine(Offset.zero, Offset(len, 0), leadPaint);

      case CircuitComponentType.resistor:
        _drawResistor(canvas, len, baseColor, leadPaint, absI);

      case CircuitComponentType.dcSource:
        _drawBattery(canvas, len, baseColor, leadPaint);

      case CircuitComponentType.acSource:
        _drawAcSource(canvas, len, baseColor, leadPaint);

      case CircuitComponentType.currentSource:
        _drawCurrentSource(canvas, len, baseColor, leadPaint);

      case CircuitComponentType.capacitor:
        _drawCapacitor(canvas, len, baseColor, leadPaint);

      case CircuitComponentType.inductor:
        _drawInductor(canvas, len, baseColor, leadPaint);

      case CircuitComponentType.diode:
        _drawDiode(canvas, len, baseColor, leadPaint, sol?.conducting ?? false,
            isLed: false, absI: absI);

      case CircuitComponentType.led:
        _drawDiode(canvas, len, baseColor, leadPaint, sol?.conducting ?? false,
            isLed: true, absI: absI);

      case CircuitComponentType.switchComp:
        _drawSwitch(canvas, len, baseColor, leadPaint, c.closed);

      case CircuitComponentType.lamp:
        _drawLamp(canvas, len, baseColor, leadPaint, sol?.power.abs() ?? 0.0);

      case CircuitComponentType.ground:
        break;
    }

    canvas.restore();

    // Animated glowing current orbs along active branch (matches screenshots!)
    if (absI > 1e-4) {
      _drawCurrentOrbs(canvas, a, b, current, baseColor,
          isWire: c.type == CircuitComponentType.wire);
    }

    // Component value label & floating current pill
    _drawComponentAnnotations(canvas, c, a, b, current, baseColor);

    // Draggable terminal handles when selected
    if (isSelected) {
      for (final p in [a, b]) {
        canvas.drawCircle(p, 7.5, Paint()..color = const Color(0xFF0EA5E9));
        canvas.drawCircle(p, 3.5, Paint()..color = Colors.white);
      }
    }
  }

  void _drawResistor(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
    double absI,
  ) {
    final zigLen = math.min(len * 0.56, 56.0);
    final start = (len - zigLen) / 2;
    final end = start + zigLen;

    canvas.drawLine(Offset.zero, Offset(start, 0), leadPaint);
    canvas.drawLine(Offset(end, 0), Offset(len, 0), leadPaint);

    final path = Path()..moveTo(start, 0);
    const peaks = 6;
    final step = zigLen / (peaks * 2);
    const amp = 8.5;
    for (var i = 0; i < peaks; i++) {
      final xMid = start + (2 * i + 0.5) * step;
      final xNext = start + (2 * i + 1.5) * step;
      path.lineTo(xMid, -amp);
      path.lineTo(xNext, amp);
    }
    path.lineTo(end, 0);

    if (absI > 0.05) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawBattery(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
  ) {
    final mid = len / 2;
    const gap = 16.0;
    canvas.drawLine(Offset.zero, Offset(mid - gap / 2, 0), leadPaint);
    canvas.drawLine(Offset(mid + gap / 2, 0), Offset(len, 0), leadPaint);

    // Long `+` plate near p1 (left), short thick `-` plate near p2 (right)
    final posPaint = Paint()
      ..color = color
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    final negPaint = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
        Offset(mid - gap / 2, -16), Offset(mid - gap / 2, 16), posPaint);
    canvas.drawLine(
        Offset(mid - gap / 6, -8), Offset(mid - gap / 6, 8), negPaint);
    canvas.drawLine(
        Offset(mid + gap / 6, -16), Offset(mid + gap / 6, 16), posPaint);
    canvas.drawLine(
        Offset(mid + gap / 2, -8), Offset(mid + gap / 2, 8), negPaint);

    // Tiny `+` and `−` symbols
    _paintText(canvas, '+', Offset(mid - gap / 2 - 12, -16),
        color: color, size: 12, bold: true);
    _paintText(canvas, '−', Offset(mid + gap / 2 + 6, -16),
        color: const Color(0xFF94A3B8), size: 12, bold: true);
  }

  void _drawAcSource(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
  ) {
    final mid = len / 2;
    const r = 17.0;
    canvas.drawLine(Offset.zero, Offset(mid - r, 0), leadPaint);
    canvas.drawLine(Offset(mid + r, 0), Offset(len, 0), leadPaint);
    canvas.drawCircle(
      Offset(mid, 0),
      r,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawCircle(
      Offset(mid, 0),
      r,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3,
    );
    final wave = Path();
    for (var i = 0; i <= 20; i++) {
      final t = i / 20.0;
      final x = mid - 10 + t * 20;
      final y = math.sin(t * 2 * math.pi + phase * 2 * math.pi) * 6.0;
      if (i == 0) {
        wave.moveTo(x, y);
      } else {
        wave.lineTo(x, y);
      }
    }
    canvas.drawPath(
      wave,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  void _drawCurrentSource(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
  ) {
    final mid = len / 2;
    const r = 16.0;
    canvas.drawLine(Offset.zero, Offset(mid - r, 0), leadPaint);
    canvas.drawLine(Offset(mid + r, 0), Offset(len, 0), leadPaint);
    canvas.drawCircle(
        Offset(mid, 0), r, Paint()..color = const Color(0xFF0F172A));
    canvas.drawCircle(
      Offset(mid, 0),
      r,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    final arrow = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(mid - 8, 0), Offset(mid + 8, 0), arrow);
    canvas.drawLine(Offset(mid + 3, -5), Offset(mid + 8, 0), arrow);
    canvas.drawLine(Offset(mid + 3, 5), Offset(mid + 8, 0), arrow);
  }

  void _drawCapacitor(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
  ) {
    final mid = len / 2;
    const gap = 8.0;
    canvas.drawLine(Offset.zero, Offset(mid - gap / 2, 0), leadPaint);
    canvas.drawLine(Offset(mid + gap / 2, 0), Offset(len, 0), leadPaint);
    final plate = Paint()
      ..color = color
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
        Offset(mid - gap / 2, -14), Offset(mid - gap / 2, 14), plate);
    canvas.drawLine(
        Offset(mid + gap / 2, -14), Offset(mid + gap / 2, 14), plate);
  }

  void _drawInductor(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
  ) {
    final coilLen = math.min(len * 0.56, 52.0);
    final start = (len - coilLen) / 2;
    final end = start + coilLen;
    canvas.drawLine(Offset.zero, Offset(start, 0), leadPaint);
    canvas.drawLine(Offset(end, 0), Offset(len, 0), leadPaint);

    const loops = 4;
    final r = coilLen / (loops * 2);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    for (var i = 0; i < loops; i++) {
      final cx = start + r + i * 2 * r;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, 0), radius: r),
        math.pi,
        math.pi,
        false,
        p,
      );
    }
  }

  void _drawDiode(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
    bool conducting, {
    required bool isLed,
    required double absI,
  }) {
    final mid = len / 2;
    const half = 10.0;
    canvas.drawLine(Offset.zero, Offset(mid - half, 0), leadPaint);
    canvas.drawLine(Offset(mid + half, 0), Offset(len, 0), leadPaint);

    if (isLed && conducting && absI > 0.002) {
      final glowFactor = (absI * 25.0).clamp(0.25, 1.0);
      canvas.drawCircle(
        Offset(mid, 0),
        14 + glowFactor * 14,
        Paint()
          ..color = color.withValues(alpha: 0.35 * glowFactor)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }

    final tri = Path()
      ..moveTo(mid - half, -10)
      ..lineTo(mid - half, 10)
      ..lineTo(mid + half, 0)
      ..close();

    canvas.drawPath(
      tri,
      Paint()
        ..color = conducting
            ? color.withValues(alpha: 0.85)
            : color.withValues(alpha: 0.25),
    );
    canvas.drawPath(
      tri,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawLine(
      Offset(mid + half, -11),
      Offset(mid + half, 11),
      Paint()
        ..color = color
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );

    if (isLed) {
      final ray = Paint()
        ..color = conducting ? color : const Color(0xFF64748B)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(mid - 2, -13), Offset(mid + 5, -21), ray);
      canvas.drawLine(Offset(mid + 5, -12), Offset(mid + 12, -20), ray);
    }
  }

  void _drawSwitch(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
    bool closed,
  ) {
    final mid = len / 2;
    const half = 15.0;
    canvas.drawLine(Offset.zero, Offset(mid - half, 0), leadPaint);
    canvas.drawLine(Offset(mid + half, 0), Offset(len, 0), leadPaint);

    final bladeEnd =
        closed ? Offset(mid + half, 0) : Offset(mid + half - 2, -14);
    canvas.drawLine(
      Offset(mid - half, 0),
      bladeEnd,
      Paint()
        ..color = closed ? const Color(0xFF4ADE80) : color
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(mid - half, 0), 3.6, Paint()..color = color);
    canvas.drawCircle(Offset(mid + half, 0), 3.6, Paint()..color = color);
  }

  void _drawLamp(
    Canvas canvas,
    double len,
    Color color,
    Paint leadPaint,
    double watts,
  ) {
    final mid = len / 2;
    const r = 15.0;
    canvas.drawLine(Offset.zero, Offset(mid - r, 0), leadPaint);
    canvas.drawLine(Offset(mid + r, 0), Offset(len, 0), leadPaint);

    if (watts > 0.05) {
      final glow = (watts / 6.0).clamp(0.25, 1.0);
      canvas.drawCircle(
        Offset(mid, 0),
        14 + glow * 16,
        Paint()
          ..color = color.withValues(alpha: 0.45 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }

    canvas.drawCircle(
      Offset(mid, 0),
      r,
      Paint()..color = const Color(0xFF1E293B),
    );
    canvas.drawCircle(
      Offset(mid, 0),
      r,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    final xPaint = Paint()
      ..color = color
      ..strokeWidth = 1.9;
    canvas.drawLine(Offset(mid - 8, -8), Offset(mid + 8, 8), xPaint);
    canvas.drawLine(Offset(mid - 8, 8), Offset(mid + 8, -8), xPaint);
  }

  void _drawGround(Canvas canvas, Offset p, bool isSelected) {
    final paint = Paint()
      ..color = isSelected ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p, Offset(p.dx, p.dy + 12), paint);
    canvas.drawLine(
        Offset(p.dx - 12, p.dy + 12), Offset(p.dx + 12, p.dy + 12), paint);
    canvas.drawLine(
        Offset(p.dx - 8, p.dy + 17), Offset(p.dx + 8, p.dy + 17), paint);
    canvas.drawLine(
        Offset(p.dx - 4, p.dy + 22), Offset(p.dx + 4, p.dy + 22), paint);
  }

  void _drawCurrentOrbs(
    Canvas canvas,
    Offset a,
    Offset b,
    double convCurrent,
    Color baseColor, {
    required bool isWire,
  }) {
    final len = (b - a).distance;
    if (len < 12) return;
    final absI = convCurrent.abs();
    // Electron flow is opposite to conventional current (`p1 -> p2` if convCurrent < 0)
    final forward = electronFlow ? (convCurrent < 0) : (convCurrent > 0);
    final speed = (0.6 + math.log(1.0 + absI * 3.0) * 0.85).clamp(0.4, 3.2);
    final count = math.max(1, (len / 72).round()).clamp(1, 5);
    final dotColor = isWire ? const Color(0xFF2DD4BF) : baseColor;

    for (var i = 0; i < count; i++) {
      var frac = (i / count + phase * speed) % 1.0;
      if (!forward) frac = 1.0 - frac;
      final pos = Offset.lerp(a, b, frac)!;

      // Soft neon glow halo (matches the exact look in the user's screenshots!)
      canvas.drawCircle(
        pos,
        8.0,
        Paint()
          ..color = dotColor.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(pos, 4.0, Paint()..color = dotColor);
      canvas.drawCircle(pos, 1.8, Paint()..color = Colors.white);
    }
  }

  void _drawComponentAnnotations(
    Canvas canvas,
    CircuitComponent c,
    Offset a,
    Offset b,
    double convCurrent,
    Color baseColor,
  ) {
    final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final diff = b - a;
    final len = diff.distance;
    if (len < 8) return;
    // Normal vector perpendicular to branch
    var nx = -diff.dy / len;
    var ny = diff.dx / len;
    if (ny > 0.2) {
      nx = -nx;
      ny = -ny;
    }

    // Component value text below/beside symbol
    if (c.type != CircuitComponentType.wire) {
      final valLabel = c.label.isNotEmpty ? c.label : c.formattedValue;
      final valPos = Offset(mid.dx - nx * 22, mid.dy - ny * 22);
      _paintCenteredText(canvas, valLabel, valPos,
          color: baseColor, size: 11.5, bold: true);
    }

    // Floating current pill above branch (`2.6A`, `4.4A ->`, etc.)
    if (showCurrents && convCurrent.abs() > 1e-3) {
      // Only show current pill on non-wire components OR long top supply wires
      final showOnWire = c.type == CircuitComponentType.wire && len >= 90;
      if (c.type != CircuitComponentType.wire || showOnWire) {
        final forward = electronFlow ? (convCurrent < 0) : (convCurrent > 0);
        final dirVec = forward ? (b - a) : (a - b);
        final arrow = _directionArrow(dirVec);
        final iStr = _fmtAmp(convCurrent.abs());
        final pillText = '$iStr $arrow';
        final pillPos = Offset(mid.dx + nx * 24, mid.dy + ny * 24);
        _paintPill(
          canvas,
          pillText,
          pillPos,
          borderColor: c.type == CircuitComponentType.wire
              ? const Color(0xFF2DD4BF)
              : baseColor,
          textColor: c.type == CircuitComponentType.wire
              ? const Color(0xFF5EEAD4)
              : baseColor,
        );
      }
    }
  }

  void _drawJunctionsAndNodeLabels(Canvas canvas) {
    final counts = <GridPoint, int>{};
    for (final c in doc.components) {
      counts[c.p1] = (counts[c.p1] ?? 0) + 1;
      if (!c.type.isOneTerminal) {
        counts[c.p2] = (counts[c.p2] ?? 0) + 1;
      }
    }

    // White junction circles where >= 2 terminals meet
    for (final e in counts.entries) {
      final pos = _pt(e.key);
      if (e.value >= 2) {
        canvas.drawCircle(
          pos,
          e.value >= 3 ? 4.8 : 3.2,
          Paint()..color = Colors.white,
        );
      }
    }

    // Named node tags (`L`, `R`, `Top`) + optional live voltage (`5.2V`)
    for (final entry in doc.namedNodes.entries) {
      final name = entry.key;
      if (name.startsWith('Bat') || name.startsWith('BotR')) continue;
      final pos = _pt(entry.value);
      final v = dc.pointVoltages[entry.value];
      final vTag = (showVoltages && v != null) ? ' ${_fmtVolt(v)}' : '';
      _paintText(
        canvas,
        '$name$vTag',
        Offset(pos.dx + 7, pos.dy - 17),
        color: const Color(0xFFE2E8F0),
        size: 10.5,
        bold: true,
      );
    }
  }

  void _paintPill(
    Canvas canvas,
    String text,
    Offset center, {
    required Color borderColor,
    required Color textColor,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: textColor,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          fontFamily: 'JetBrainsMono',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: tp.width + 12,
        height: tp.height + 6,
      ),
      const Radius.circular(6),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xE60B1219));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = borderColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );
  }

  void _paintCenteredText(
    Canvas canvas,
    String text,
    Offset center, {
    required Color color,
    double size = 11,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFamily: 'JetBrainsMono',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset topLeft, {
    required Color color,
    double size = 11,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFamily: 'JetBrainsMono',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, topLeft);
  }

  static String _directionArrow(Offset v) {
    final angle = math.atan2(v.dy, v.dx);
    final deg = (angle * 180 / math.pi + 360) % 360;
    if (deg < 22.5 || deg >= 337.5) return '→';
    if (deg < 67.5) return '↘';
    if (deg < 112.5) return '↓';
    if (deg < 157.5) return '↙';
    if (deg < 202.5) return '←';
    if (deg < 247.5) return '↖';
    if (deg < 292.5) return '↑';
    return '↗';
  }

  static String _fmtAmp(double v) {
    if (v < 0.01) return '${(v * 1000).toStringAsFixed(1)}mA';
    if ((v - v.roundToDouble()).abs() < 0.01) return '${v.round()}A';
    return '${v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}A';
  }

  static String _fmtVolt(double v) {
    if (v.abs() < 0.005) return '0V';
    return '${v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}V';
  }

  static Color _parseHex(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    }
    return const Color(0xFF38BDF8);
  }

  @override
  bool shouldRepaint(covariant _CircuitBoardPainter oldDelegate) => true;
}
