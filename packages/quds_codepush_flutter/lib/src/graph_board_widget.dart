import 'dart:math' as math;

import 'package:flutter/material.dart';

typedef QudsGraphActionCallback = Future<void> Function(
  String action, [
  Map<String, Object?> payload,
]);

/// General-purpose interactive pan-and-zoom hierarchical node-graph / tree board
/// for Quds SDUI (`ui.graphBoard(...)`).
///
/// Renders collision-free hierarchical tree layouts with smooth cubic Bezier
/// connectors, glowing active lineages, subtle architect dot-grid backdrop,
/// animated camera framing, and crisp tappable Flutter cards (with full RTL
/// Arabic wrapping and per-node expand/collapse branch pills).
class QudsGraphBoardWidget extends StatefulWidget {
  const QudsGraphBoardWidget({
    super.key,
    required this.node,
    required this.onAction,
  });

  final Map<Object?, Object?> node;
  final QudsGraphActionCallback onAction;

  @override
  State<QudsGraphBoardWidget> createState() => _QudsGraphBoardWidgetState();
}

class _QudsGraphBoardWidgetState extends State<QudsGraphBoardWidget>
    with SingleTickerProviderStateMixin {
  final TransformationController _transformController =
      TransformationController();
  late final AnimationController _cameraAnim;
  Animation<Matrix4>? _matrixAnim;

  Size _viewportSize = Size.zero;
  bool _hasInitialFramed = false;
  String? _lastSelectedId;
  int _lastFocusNonce = -1;
  int _lastNodeCount = 0;

  // Cached latest layout for camera framing / toolbar actions
  _GraphLayout _layout = _GraphLayout.empty;

  @override
  void initState() {
    super.initState();
    _cameraAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    )..addListener(() {
        final anim = _matrixAnim;
        if (anim != null) {
          _transformController.value = anim.value;
        }
      });
  }

  @override
  void dispose() {
    _cameraAnim.dispose();
    _transformController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant QudsGraphBoardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selId = _asNonEmptyString(widget.node['selectedId']);
    final nonce = _asInt(widget.node['focusNonce']) ?? 0;
    final rawNodes = widget.node['nodes'] is List
        ? (widget.node['nodes'] as List).length
        : 0;

    final shouldRefocus = _hasInitialFramed &&
        (nonce != _lastFocusNonce ||
            selId != _lastSelectedId ||
            rawNodes != _lastNodeCount);
    if (shouldRefocus) {
      _lastSelectedId = selId;
      _lastFocusNonce = nonce;
      _lastNodeCount = rawNodes;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _viewportSize == Size.zero) return;
        _focusOnNode(selId, animate: true);
      });
    }
  }

  void _animateToMatrix(Matrix4 target, {bool animate = true}) {
    _cameraAnim.stop();
    if (!animate) {
      _transformController.value = target;
      return;
    }
    _matrixAnim = Matrix4Tween(
      begin: _transformController.value.clone(),
      end: target,
    ).animate(
      CurvedAnimation(parent: _cameraAnim, curve: Curves.easeOutCubic),
    );
    _cameraAnim.forward(from: 0);
  }

  void _focusOnNode(String? id, {bool animate = true}) {
    if (_viewportSize.width <= 1 || _viewportSize.height <= 1) return;
    if (_layout.placed.isEmpty) return;

    final targetNode = (id != null ? _layout.byId[id] : null) ??
        _layout.roots.firstOrNull ??
        _layout.placed.first;

    // Frame the target node plus its direct children if it has any expanded,
    // otherwise frame the target node comfortably centered.
    final children = _layout.childrenOf[targetNode.spec.id] ?? const [];
    double minX = targetNode.rect.left;
    double maxX = targetNode.rect.right;
    double minY = targetNode.rect.top;
    double maxY = targetNode.rect.bottom + 24;

    if (children.isNotEmpty) {
      for (final c in children) {
        minX = math.min(minX, c.rect.left);
        maxX = math.max(maxX, c.rect.right);
        minY = math.min(minY, c.rect.top);
        maxY = math.max(maxY, c.rect.bottom + 24);
      }
    }

    final boxW = math.max(180.0, maxX - minX + 64);
    final boxH = math.max(150.0, maxY - minY + 72);
    final fitScaleX = _viewportSize.width / boxW;
    final fitScaleY = _viewportSize.height / boxH;
    // Keep text crisp and readable — never zoom out too tiny when auto-focusing
    final scale = math.min(fitScaleX, fitScaleY).clamp(0.62, 1.02);

    final centerX = (minX + maxX) * 0.5;
    final centerY = (minY + maxY) * 0.5;
    final tx = _viewportSize.width * 0.5 - centerX * scale;
    final ty = _viewportSize.height * 0.48 - centerY * scale;

    final m = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
    _animateToMatrix(m, animate: animate);
  }

  void _fitWholeGraph({bool animate = true}) {
    if (_viewportSize.width <= 1 ||
        _viewportSize.height <= 1 ||
        _layout.placed.isEmpty) {
      return;
    }
    final b = _layout.contentBounds;
    final pad = 44.0;
    final bw = math.max(120.0, b.width + pad * 2);
    final bh = math.max(120.0, b.height + pad * 2);
    final scale = math
        .min(_viewportSize.width / bw, _viewportSize.height / bh)
        .clamp(0.28, 1.05);
    final cx = b.center.dx;
    final cy = b.center.dy;
    final tx = _viewportSize.width * 0.5 - cx * scale;
    final ty = _viewportSize.height * 0.5 - cy * scale;
    final m = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
    _animateToMatrix(m, animate: animate);
  }

  void _zoomBy(double factor) {
    if (_viewportSize.width <= 1 || _viewportSize.height <= 1) return;
    final cur = _transformController.value.clone();
    final curScale = cur.getMaxScaleOnAxis();
    final nextScale = (curScale * factor).clamp(0.28, 2.2);
    final actualFactor = nextScale / curScale;
    final cx = _viewportSize.width * 0.5;
    final cy = _viewportSize.height * 0.5;
    final delta = Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..scaleByDouble(actualFactor, actualFactor, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    _animateToMatrix(delta.multiplied(cur), animate: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rtl = widget.node['rtl'] == true ||
        Directionality.of(context) == TextDirection.rtl;
    final direction = '${widget.node['direction'] ?? 'vertical'}'.toLowerCase();
    final isHorizontal = direction == 'horizontal';

    final bgColor = _parseHexColor(widget.node['bg']) ??
        (isDark ? const Color(0xFF071A15) : const Color(0xFFF7F3EA));
    final dotColor = _parseHexColor(widget.node['dotColor']) ??
        (isDark
            ? const Color(0xFF1F4237).withValues(alpha: 0.7)
            : const Color(0xFFD5CCB8).withValues(alpha: 0.85));
    final borderColor = _parseHexColor(widget.node['borderColor']);
    final radius = (_asDouble(widget.node['radius']) ?? 0.0).clamp(0.0, 32.0);
    final explicitHeight = _asDouble(widget.node['height']);

    final nodeWidth =
        (_asDouble(widget.node['nodeWidth']) ?? 172.0).clamp(110.0, 280.0);
    final nodeHeight =
        (_asDouble(widget.node['nodeHeight']) ?? 86.0).clamp(56.0, 180.0);
    final levelGap =
        (_asDouble(widget.node['levelGap']) ?? 66.0).clamp(32.0, 160.0);
    final siblingGap =
        (_asDouble(widget.node['siblingGap']) ?? 18.0).clamp(8.0, 80.0);
    final selectedId = _asNonEmptyString(widget.node['selectedId']);
    final showControls = widget.node['showControls'] != false;
    final onNodeTap = _asNonEmptyString(widget.node['onNodeTap']);
    final onExpandTap =
        _asNonEmptyString(widget.node['onExpandTap']) ?? onNodeTap;
    final emptyText = _asNonEmptyString(widget.node['emptyText']) ??
        'لا توجد عقد لعرضها على اللوحة';

    final rawNodes = widget.node['nodes'] is List
        ? widget.node['nodes'] as List
        : const <Object?>[];
    final specs = <_GraphNodeSpec>[];
    for (final raw in rawNodes) {
      if (raw is Map) {
        final spec = _GraphNodeSpec.fromMap(raw, isDark: isDark);
        if (spec != null) specs.add(spec);
      }
    }

    _layout = _computeGraphLayout(
      specs: specs,
      nodeWidth: nodeWidth,
      nodeHeight: nodeHeight,
      levelGap: levelGap,
      siblingGap: siblingGap,
      isHorizontal: isHorizontal,
      rtl: rtl,
    );

    Widget board = LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 360.0;
        final h = explicitHeight ??
            (constraints.maxHeight.isFinite ? constraints.maxHeight : 440.0);
        final nextSize = Size(math.max(1.0, w), math.max(1.0, h));

        if (!_hasInitialFramed && _layout.placed.isNotEmpty) {
          _viewportSize = nextSize;
          _hasInitialFramed = true;
          _lastSelectedId = selectedId;
          _lastFocusNonce = _asInt(widget.node['focusNonce']) ?? 0;
          _lastNodeCount = specs.length;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _focusOnNode(selectedId, animate: false);
          });
        } else {
          _viewportSize = nextSize;
        }

        if (_layout.placed.isEmpty) {
          return Container(
            width: w,
            height: h,
            color: bgColor,
            alignment: Alignment.center,
            child: Text(
              emptyText,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13.5,
                color:
                    isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
          );
        }

        return Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius:
                radius > 0 ? BorderRadius.circular(radius) : BorderRadius.zero,
            border: borderColor != null
                ? Border.all(color: borderColor, width: 1.0)
                : null,
          ),
          clipBehavior: Clip.hardEdge,
          child: Stack(
            children: [
              // Interactive pan-and-zoom infinite board
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _transformController,
                  constrained: false,
                  minScale: 0.25,
                  maxScale: 2.2,
                  boundaryMargin: const EdgeInsets.all(600),
                  panEnabled: true,
                  scaleEnabled: true,
                  child: SizedBox(
                    width: _layout.canvasSize.width,
                    height: _layout.canvasSize.height,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 1. Subtle dot-grid backdrop + smooth cubic Bezier connectors
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _GraphBoardPainter(
                              layout: _layout,
                              dotColor: dotColor,
                              isHorizontal: isHorizontal,
                              rtl: rtl,
                              isDark: isDark,
                            ),
                          ),
                        ),
                        // 2. Crisp tappable Flutter node cards
                        for (final placed in _layout.placed)
                          Positioned(
                            left: placed.rect.left,
                            top: placed.rect.top,
                            width: placed.rect.width,
                            // Extra 16px at bottom for the docked expand/collapse pill
                            height: placed.rect.height + 16,
                            child: _GraphNodeCard(
                              spec: placed.spec,
                              cardHeight: placed.rect.height,
                              selected: selectedId == placed.spec.id,
                              rtl: rtl,
                              isDark: isDark,
                              onTap: onNodeTap == null
                                  ? null
                                  : () {
                                      final pay = <String, Object?>{
                                        ...placed.spec.payload,
                                        'id': placed.spec.id,
                                        'kind': placed.spec.kind,
                                      };
                                      widget.onAction(onNodeTap, pay);
                                    },
                              onExpandTap: onExpandTap == null
                                  ? null
                                  : () {
                                      final pay = <String, Object?>{
                                        ...placed.spec.payload,
                                        'id': placed.spec.id,
                                        'kind': placed.spec.kind,
                                        'toggleExpand': true,
                                      };
                                      widget.onAction(onExpandTap, pay);
                                    },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // 3. Subtle floating glassmorphic camera toolbar
              if (showControls)
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: _FloatingGraphToolbar(
                    isDark: isDark,
                    onZoomIn: () => _zoomBy(1.24),
                    onZoomOut: () => _zoomBy(0.80),
                    onFitAll: () => _fitWholeGraph(animate: true),
                    onCenterSelected: () =>
                        _focusOnNode(selectedId, animate: true),
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (explicitHeight != null) {
      board = SizedBox(height: explicitHeight, child: board);
    }
    return board;
  }
}

class _GraphNodeSpec {
  const _GraphNodeSpec({
    required this.id,
    required this.parentId,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.meta,
    required this.tag,
    required this.bg,
    required this.bgEnd,
    required this.borderColor,
    required this.titleColor,
    required this.subtitleColor,
    required this.badgeBg,
    required this.badgeColor,
    required this.accentColor,
    required this.edgeLabel,
    required this.edgeColor,
    required this.edgeWeight,
    required this.edgeActive,
    required this.expandable,
    required this.expanded,
    required this.childCountLabel,
    required this.kind,
    required this.payload,
  });

  final String id;
  final String? parentId;
  final String title;
  final String subtitle;
  final String badge;
  final String meta;
  final String tag;
  final Color bg;
  final Color? bgEnd;
  final Color borderColor;
  final Color titleColor;
  final Color subtitleColor;
  final Color badgeBg;
  final Color badgeColor;
  final Color accentColor;
  final String edgeLabel;
  final Color edgeColor;
  final double edgeWeight;
  final bool edgeActive;
  final bool expandable;
  final bool expanded;
  final String childCountLabel;
  final String kind;
  final Map<String, Object?> payload;

  static _GraphNodeSpec? fromMap(Map<Object?, Object?> m,
      {required bool isDark}) {
    final id = _asNonEmptyString(m['id']);
    if (id == null) return null;
    final kind = '${m['kind'] ?? 'node'}'.toLowerCase();
    final isRoot = kind == 'root';
    final isMore = kind == 'more';

    final defaultBg = isRoot
        ? const Color(0xFF0A4D3C)
        : isMore
            ? (isDark ? const Color(0xFF0E2921) : const Color(0xFFF3EFE4))
            : (isDark ? const Color(0xFF0F2620) : const Color(0xFFFFFFFF));
    final defaultBorder = isRoot
        ? const Color(0xFFD9A73E)
        : isMore
            ? const Color(0xFFC29B40)
            : (isDark ? const Color(0xFF214A3E) : const Color(0xFFE5DEC9));
    final defaultTitle = isRoot
        ? const Color(0xFFFFFFFF)
        : (isDark ? const Color(0xFFF3F6F4) : const Color(0xFF14241E));
    final defaultSub = isRoot
        ? const Color(0xFFD5EEE5)
        : (isDark ? const Color(0xFF9DBAB0) : const Color(0xFF66756F));
    final defaultAccent =
        isRoot ? const Color(0xFFF5C451) : const Color(0xFF0D6E52);

    final rawPay = m['payload'];
    final pay = <String, Object?>{};
    if (rawPay is Map) {
      for (final e in rawPay.entries) {
        pay['${e.key}'] = e.value;
      }
    }

    return _GraphNodeSpec(
      id: id,
      parentId: _asNonEmptyString(m['parentId']),
      title: '${m['title'] ?? ''}',
      subtitle: '${m['subtitle'] ?? ''}',
      badge: '${m['badge'] ?? ''}',
      meta: '${m['meta'] ?? ''}',
      tag: '${m['tag'] ?? ''}',
      bg: _parseHexColor(m['bg']) ?? defaultBg,
      bgEnd: _parseHexColor(m['bgEnd']),
      borderColor: _parseHexColor(m['borderColor']) ?? defaultBorder,
      titleColor: _parseHexColor(m['titleColor']) ?? defaultTitle,
      subtitleColor: _parseHexColor(m['subtitleColor']) ?? defaultSub,
      badgeBg: _parseHexColor(m['badgeBg']) ??
          (isRoot
              ? const Color(0xFFF5C451)
              : (isDark ? const Color(0xFF163D31) : const Color(0xFFE8F4EF))),
      badgeColor: _parseHexColor(m['badgeColor']) ??
          (isRoot
              ? const Color(0xFF062B20)
              : (isDark ? const Color(0xFF8BE2C3) : const Color(0xFF0B5C45))),
      accentColor: _parseHexColor(m['accentColor']) ?? defaultAccent,
      edgeLabel: '${m['edgeLabel'] ?? ''}',
      edgeColor: _parseHexColor(m['edgeColor']) ??
          (isDark ? const Color(0xFF3E7D6A) : const Color(0xFFB5A78A)),
      edgeWeight: (_asDouble(m['edgeWeight']) ?? 2.0).clamp(1.2, 5.0),
      edgeActive: m['edgeActive'] == true,
      expandable: m['expandable'] == true,
      expanded: m['expanded'] == true,
      childCountLabel: '${m['childCountLabel'] ?? ''}',
      kind: kind,
      payload: pay,
    );
  }
}

class _PlacedNode {
  const _PlacedNode({required this.spec, required this.rect});

  final _GraphNodeSpec spec;
  final Rect rect;
}

class _GraphEdge {
  const _GraphEdge({required this.parent, required this.child});

  final _PlacedNode parent;
  final _PlacedNode child;
}

class _GraphLayout {
  const _GraphLayout({
    required this.placed,
    required this.byId,
    required this.roots,
    required this.childrenOf,
    required this.edges,
    required this.canvasSize,
    required this.contentBounds,
  });

  static const empty = _GraphLayout(
    placed: [],
    byId: {},
    roots: [],
    childrenOf: {},
    edges: [],
    canvasSize: Size(600, 600),
    contentBounds: Rect.zero,
  );

  final List<_PlacedNode> placed;
  final Map<String, _PlacedNode> byId;
  final List<_PlacedNode> roots;
  final Map<String, List<_PlacedNode>> childrenOf;
  final List<_GraphEdge> edges;
  final Size canvasSize;
  final Rect contentBounds;
}

_GraphLayout _computeGraphLayout({
  required List<_GraphNodeSpec> specs,
  required double nodeWidth,
  required double nodeHeight,
  required double levelGap,
  required double siblingGap,
  required bool isHorizontal,
  required bool rtl,
}) {
  if (specs.isEmpty) return _GraphLayout.empty;

  final specById = <String, _GraphNodeSpec>{
    for (final s in specs) s.id: s,
  };
  final rawChildren = <String, List<_GraphNodeSpec>>{};
  final rootSpecs = <_GraphNodeSpec>[];

  for (final s in specs) {
    final pid = s.parentId;
    if (pid == null || !specById.containsKey(pid) || pid == s.id) {
      rootSpecs.add(s);
    } else {
      rawChildren.putIfAbsent(pid, () => []).add(s);
    }
  }
  if (rootSpecs.isEmpty) {
    rootSpecs.add(specs.first);
  }

  double nodeW(_GraphNodeSpec s) {
    if (s.kind == 'root') return nodeWidth + 24;
    if (s.kind == 'more') return math.max(122.0, nodeWidth * 0.72);
    return nodeWidth;
  }

  double nodeH(_GraphNodeSpec s) {
    if (s.kind == 'root') return nodeHeight + 12;
    if (s.kind == 'more') return math.max(54.0, nodeHeight * 0.68);
    return nodeHeight;
  }

  // Subtree primary breadth (horizontal span in vertical mode, vertical span in horizontal mode)
  final subtreeSpan = <String, double>{};
  final visiting = <String>{};

  double measureSpan(_GraphNodeSpec s) {
    final cached = subtreeSpan[s.id];
    if (cached != null) return cached;
    if (!visiting.add(s.id)) {
      return isHorizontal ? nodeH(s) : nodeW(s);
    }
    final own = isHorizontal ? nodeH(s) : nodeW(s);
    final kids = rawChildren[s.id] ?? const [];
    if (kids.isEmpty) {
      subtreeSpan[s.id] = own;
      return own;
    }
    double sum = 0;
    for (int i = 0; i < kids.length; i++) {
      if (i > 0) sum += siblingGap;
      sum += measureSpan(kids[i]);
    }
    final res = math.max(own, sum);
    subtreeSpan[s.id] = res;
    return res;
  }

  for (final r in rootSpecs) {
    measureSpan(r);
  }

  // Compute max depth for horizontal RTL positioning
  int maxDepth = 0;
  final depthVisited = <String>{};
  void measureDepth(_GraphNodeSpec s, int d) {
    if (!depthVisited.add(s.id)) return;
    if (d > maxDepth) maxDepth = d;
    for (final k in rawChildren[s.id] ?? const []) {
      measureDepth(k, d + 1);
    }
  }

  for (final r in rootSpecs) {
    measureDepth(r, 0);
  }

  const margin = 220.0;
  final placedList = <_PlacedNode>[];
  final placedById = <String, _PlacedNode>{};
  final placedVisited = <String>{};

  void placeVertical(_GraphNodeSpec s, double startX, double topY) {
    if (!placedVisited.add(s.id)) return;
    final span = subtreeSpan[s.id] ?? nodeW(s);
    final w = nodeW(s);
    final h = nodeH(s);
    final x = startX + (span - w) * 0.5;
    final p = _PlacedNode(spec: s, rect: Rect.fromLTWH(x, topY, w, h));
    placedList.add(p);
    placedById[s.id] = p;

    final kids = rawChildren[s.id] ?? const [];
    if (kids.isEmpty) return;

    // In Arabic RTL vertical mode, place highest-priority child (#1) on the RIGHT
    // so the eye reads right-to-left naturally!
    final orderedKids = rtl ? kids.reversed.toList() : kids;
    double kidsTotal = 0;
    for (int i = 0; i < orderedKids.length; i++) {
      if (i > 0) kidsTotal += siblingGap;
      kidsTotal += subtreeSpan[orderedKids[i].id] ?? nodeW(orderedKids[i]);
    }
    double curX = startX + (span - kidsTotal) * 0.5;
    final childTopY = topY + h + levelGap;
    for (final k in orderedKids) {
      final kSpan = subtreeSpan[k.id] ?? nodeW(k);
      placeVertical(k, curX, childTopY);
      curX += kSpan + siblingGap;
    }
  }

  void placeHorizontal(_GraphNodeSpec s, int depth, double startY) {
    if (!placedVisited.add(s.id)) return;
    final span = subtreeSpan[s.id] ?? nodeH(s);
    final w = nodeW(s);
    final h = nodeH(s);
    final colStep = nodeWidth + levelGap;
    final colIdx = rtl ? (maxDepth - depth) : depth;
    final x = margin + colIdx * colStep;
    final y = startY + (span - h) * 0.5;
    final p = _PlacedNode(spec: s, rect: Rect.fromLTWH(x, y, w, h));
    placedList.add(p);
    placedById[s.id] = p;

    final kids = rawChildren[s.id] ?? const [];
    if (kids.isEmpty) return;

    double kidsTotal = 0;
    for (int i = 0; i < kids.length; i++) {
      if (i > 0) kidsTotal += siblingGap;
      kidsTotal += subtreeSpan[kids[i].id] ?? nodeH(kids[i]);
    }
    double curY = startY + (span - kidsTotal) * 0.5;
    for (final k in kids) {
      final kSpan = subtreeSpan[k.id] ?? nodeH(k);
      placeHorizontal(k, depth + 1, curY);
      curY += kSpan + siblingGap;
    }
  }

  double cursor = margin;
  for (final r in rootSpecs) {
    final sp = subtreeSpan[r.id] ?? (isHorizontal ? nodeH(r) : nodeW(r));
    if (isHorizontal) {
      placeHorizontal(r, 0, cursor);
    } else {
      placeVertical(r, cursor, margin);
    }
    cursor += sp + siblingGap * 2;
  }

  double minX = double.infinity;
  double minY = double.infinity;
  double maxX = double.negativeInfinity;
  double maxY = double.negativeInfinity;
  for (final p in placedList) {
    minX = math.min(minX, p.rect.left);
    minY = math.min(minY, p.rect.top);
    maxX = math.max(maxX, p.rect.right);
    maxY = math.max(maxY, p.rect.bottom + 24);
  }
  final bounds = Rect.fromLTRB(minX, minY, maxX, maxY);
  final canvasW = math.max(800.0, maxX + margin);
  final canvasH = math.max(700.0, maxY + margin);

  final childrenOf = <String, List<_PlacedNode>>{};
  final edges = <_GraphEdge>[];
  for (final p in placedList) {
    final pid = p.spec.parentId;
    if (pid != null && placedById.containsKey(pid) && pid != p.spec.id) {
      final par = placedById[pid]!;
      childrenOf.putIfAbsent(pid, () => []).add(p);
      edges.add(_GraphEdge(parent: par, child: p));
    }
  }
  final placedRoots = <_PlacedNode>[
    for (final r in rootSpecs)
      if (placedById.containsKey(r.id)) placedById[r.id]!,
  ];

  return _GraphLayout(
    placed: placedList,
    byId: placedById,
    roots: placedRoots,
    childrenOf: childrenOf,
    edges: edges,
    canvasSize: Size(canvasW, canvasH),
    contentBounds: bounds,
  );
}

class _GraphBoardPainter extends CustomPainter {
  const _GraphBoardPainter({
    required this.layout,
    required this.dotColor,
    required this.isHorizontal,
    required this.rtl,
    required this.isDark,
  });

  final _GraphLayout layout;
  final Color dotColor;
  final bool isHorizontal;
  final bool rtl;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle architectural dot grid
    final dotPaint = Paint()
      ..color = dotColor
      ..isAntiAlias = true;
    const step = 24.0;
    for (double x = step; x < size.width; x += step) {
      for (double y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.15, dotPaint);
      }
    }

    // 2. Paint inactive edges first, then active golden lineage on top!
    final inactive = <_GraphEdge>[];
    final active = <_GraphEdge>[];
    for (final e in layout.edges) {
      if (e.child.spec.edgeActive) {
        active.add(e);
      } else {
        inactive.add(e);
      }
    }

    for (final e in inactive) {
      _paintEdge(canvas, e, active: false);
    }
    for (final e in active) {
      _paintEdge(canvas, e, active: true);
    }
  }

  void _paintEdge(Canvas canvas, _GraphEdge e, {required bool active}) {
    final pRect = e.parent.rect;
    final cRect = e.child.rect;
    final isMore = e.child.spec.kind == 'more';

    late final Offset p0;
    late final Offset p1;
    late final Offset p2;
    late final Offset p3;

    if (isHorizontal) {
      final startX = rtl ? pRect.left : pRect.right;
      final endX = rtl ? cRect.right : cRect.left;
      p0 = Offset(startX, pRect.center.dy);
      p3 = Offset(endX, cRect.center.dy);
      final midX = (p0.dx + p3.dx) * 0.5;
      p1 = Offset(midX, p0.dy);
      p2 = Offset(midX, p3.dy);
    } else {
      p0 = Offset(pRect.center.dx, pRect.bottom + 8);
      p3 = Offset(cRect.center.dx, cRect.top);
      final midY = (p0.dy + p3.dy) * 0.5;
      p1 = Offset(p0.dx, midY);
      p2 = Offset(p3.dx, midY);
    }

    final path = Path()
      ..moveTo(p0.dx, p0.dy)
      ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy);

    final color = e.child.spec.edgeColor;
    final width = active
        ? math.max(2.6, e.child.spec.edgeWeight)
        : (isMore ? 1.5 : e.child.spec.edgeWeight);

    if (active) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.28)
          ..strokeWidth = width * 2.8
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0)
          ..isAntiAlias = true,
      );
    }

    final strokePaint = Paint()
      ..color = isMore ? color.withValues(alpha: 0.55) : color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    if (isMore) {
      for (final metric in path.computeMetrics()) {
        double d = 0;
        while (d < metric.length) {
          final end = math.min(d + 6.0, metric.length);
          canvas.drawPath(metric.extractPath(d, end), strokePaint);
          d += 11.0;
        }
      }
    } else {
      canvas.drawPath(path, strokePaint);
    }

    // Subtle anchor port dot at child entry
    canvas.drawCircle(
      p3,
      active ? 4.2 : 3.2,
      Paint()
        ..color = isDark ? const Color(0xFF071A15) : const Color(0xFFF7F3EA)
        ..isAntiAlias = true,
    );
    canvas.drawCircle(
      p3,
      active ? 2.8 : 2.1,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );

    // Optional crisp edge label pill placed cleanly at cubic Bezier midpoint
    final lbl = e.child.spec.edgeLabel;
    if (lbl.isNotEmpty) {
      final mid = _cubicPoint(p0, p1, p2, p3, 0.54);
      final tp = TextPainter(
        text: TextSpan(
          text: lbl,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: active
                ? (isDark ? const Color(0xFF062B20) : const Color(0xFF5A3F06))
                : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF4B5B54)),
          ),
        ),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      final pw = tp.width + 10;
      final ph = tp.height + 4;
      final rr = RRect.fromRectAndRadius(
        Rect.fromCenter(center: mid, width: pw, height: ph),
        const Radius.circular(8),
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..color = active
              ? (isDark ? const Color(0xFFF5C451) : const Color(0xFFFFF4D1))
              : (isDark ? const Color(0xFF102A23) : const Color(0xFFFFFFFF))
          ..isAntiAlias = true,
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..color = active
              ? color
              : (isDark ? const Color(0xFF285547) : const Color(0xFFE2DAC8))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..isAntiAlias = true,
      );
      tp.paint(
          canvas, Offset(mid.dx - tp.width * 0.5, mid.dy - tp.height * 0.5));
    }
  }

  Offset _cubicPoint(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
    final u = 1.0 - t;
    final tt = t * t;
    final uu = u * u;
    final uuu = uu * u;
    final ttt = tt * t;
    return Offset(
      uuu * p0.dx + 3 * uu * t * p1.dx + 3 * u * tt * p2.dx + ttt * p3.dx,
      uuu * p0.dy + 3 * uu * t * p1.dy + 3 * u * tt * p2.dy + ttt * p3.dy,
    );
  }

  @override
  bool shouldRepaint(covariant _GraphBoardPainter oldDelegate) => true;
}

class _GraphNodeCard extends StatelessWidget {
  const _GraphNodeCard({
    required this.spec,
    required this.cardHeight,
    required this.selected,
    required this.rtl,
    required this.isDark,
    required this.onTap,
    required this.onExpandTap,
  });

  final _GraphNodeSpec spec;
  final double cardHeight;
  final bool selected;
  final bool rtl;
  final bool isDark;
  final VoidCallback? onTap;
  final VoidCallback? onExpandTap;

  @override
  Widget build(BuildContext context) {
    final isRoot = spec.kind == 'root';
    final isMore = spec.kind == 'more';

    final effectiveBorder =
        selected ? const Color(0xFFD4A024) : spec.borderColor;
    final borderW = selected ? 2.0 : (isRoot ? 1.5 : 1.0);

    final shadows = <BoxShadow>[
      if (selected || isRoot)
        BoxShadow(
          color: (isRoot ? const Color(0xFF0A4D3C) : const Color(0xFFD4A024))
              .withValues(alpha: isDark ? 0.34 : 0.20),
          blurRadius: 16,
          offset: const Offset(0, 6),
        )
      else
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
    ];

    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: cardHeight,
            child: Container(
              decoration: BoxDecoration(
                color: spec.bgEnd == null ? spec.bg : null,
                gradient: spec.bgEnd != null
                    ? LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [spec.bg, spec.bgEnd!],
                      )
                    : null,
                borderRadius: BorderRadius.circular(isRoot ? 18 : 14),
                border: Border.all(color: effectiveBorder, width: borderW),
                boxShadow: shadows,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(isRoot ? 18 : 14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(isRoot ? 18 : 14),
                  onTap: onTap,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      10,
                      isMore ? 6 : 8,
                      10,
                      spec.expandable ? 12 : 8,
                    ),
                    child: isMore
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  spec.title,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: spec.accentColor,
                                  ),
                                ),
                                if (spec.subtitle.isNotEmpty)
                                  Text(
                                    spec.subtitle,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10,
                                      color: spec.subtitleColor,
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      spec.title,
                                      maxLines: 2,
                                      softWrap: true,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: isRoot ? 13.5 : 12.0,
                                        height: 1.25,
                                        fontWeight: FontWeight.w700,
                                        color: spec.titleColor,
                                      ),
                                    ),
                                  ),
                                  if (spec.badge.isNotEmpty) ...[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: spec.badgeBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        spec.badge,
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: spec.badgeColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (spec.subtitle.isNotEmpty ||
                                  spec.tag.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    if (spec.subtitle.isNotEmpty)
                                      Expanded(
                                        child: Text(
                                          spec.subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 9.8,
                                            color: spec.subtitleColor,
                                          ),
                                        ),
                                      ),
                                    if (spec.tag.isNotEmpty) ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFD4A024)
                                              .withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          spec.tag,
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 8.8,
                                            fontWeight: FontWeight.w700,
                                            color: isDark
                                                ? const Color(0xFFF5C451)
                                                : const Color(0xFF9A6F0C),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
          // Docked interactive expand/collapse branch connector pill
          if (spec.expandable)
            Positioned(
              left: 0,
              right: 0,
              top: cardHeight - 10,
              child: Center(
                child: Material(
                  color: spec.expanded
                      ? (isRoot
                          ? const Color(0xFFF5C451)
                          : const Color(0xFF0D6E52))
                      : (isDark
                          ? const Color(0xFF153A2F)
                          : const Color(0xFFFFFFFF)),
                  elevation: 2,
                  shadowColor: Colors.black.withValues(alpha: 0.18),
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: spec.expanded
                          ? Colors.transparent
                          : spec.accentColor.withValues(alpha: 0.7),
                      width: 1.1,
                    ),
                  ),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: onExpandTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 1.5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            spec.expanded
                                ? Icons.remove_rounded
                                : Icons.add_rounded,
                            size: 13,
                            color: spec.expanded
                                ? (isRoot
                                    ? const Color(0xFF062B20)
                                    : Colors.white)
                                : spec.accentColor,
                          ),
                          if (!spec.expanded &&
                              spec.childCountLabel.isNotEmpty) ...[
                            const SizedBox(width: 2),
                            Text(
                              spec.childCountLabel,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: spec.accentColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FloatingGraphToolbar extends StatelessWidget {
  const _FloatingGraphToolbar({
    required this.isDark,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFitAll,
    required this.onCenterSelected,
  });

  final bool isDark;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onFitAll;
  final VoidCallback onCenterSelected;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xE60F2620) : const Color(0xF0FFFFFF);
    final border = isDark ? const Color(0xFF234D41) : const Color(0xFFE2DAC8);
    final iconColor =
        isDark ? const Color(0xFFE2EFEA) : const Color(0xFF1D3B32);

    Widget btn(IconData icon, String tip, VoidCallback onTap) {
      return Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 17, color: iconColor),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.add_rounded, 'تكبير', onZoomIn),
          btn(Icons.remove_rounded, 'تصغير', onZoomOut),
          btn(Icons.fit_screen_rounded, 'عرض كامل الشجرة', onFitAll),
          btn(Icons.center_focus_strong_rounded, 'توسيط المحدد',
              onCenterSelected),
        ],
      ),
    );
  }
}

String? _asNonEmptyString(Object? v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

double? _asDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int? _asInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

Color? _parseHexColor(Object? raw) {
  if (raw == null) return null;
  var s = '$raw'.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 6) s = 'FF$s';
  if (s.length != 8) return null;
  final v = int.tryParse(s, radix: 16);
  return v == null ? null : Color(v);
}
