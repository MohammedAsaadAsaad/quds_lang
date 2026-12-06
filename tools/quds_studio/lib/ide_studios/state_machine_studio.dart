/// Visual finite state machine builder generating exhaustive Quds 1.2 `enum` + `match` code.
library;

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

// =============================================================================
// #7 — Visual State Machine Builder -> Exhaustive Quds `enum` + `match`
// =============================================================================

class QudsFsmNode {
  const QudsFsmNode({
    required this.id,
    required this.label,
    required this.nx,
    required this.ny,
    required this.color,
    this.isInitial = false,
  });

  final String id;
  final String label;
  final double nx; // 0..1
  final double ny; // 0..1
  final Color color;
  final bool isInitial;
}

class QudsFsmEdge {
  const QudsFsmEdge({
    required this.from,
    required this.to,
    required this.event,
  });

  final String from;
  final String to;
  final String event;
}

/// Generates clean exhaustive Quds 1.2 `enum` + `match` transition function.
String generateQudsFsmMatchCode(
  String name,
  List<QudsFsmNode> nodes,
  List<QudsFsmEdge> edges,
) {
  final buf = StringBuffer()
    ..writeln('# Auto-generated Exhaustive State Machine: $name')
    ..writeln('enum ${name}State:')
    ..writeln('  ${nodes.map((n) => n.id).join(', ')}')
    ..writeln('')
    ..writeln('nextState(cur: ${name}State, event: String) -> ${name}State:')
    ..writeln('  match cur:');
  for (final n in nodes) {
    final outgoing = edges.where((e) => e.from == n.id).toList();
    if (outgoing.isEmpty) {
      buf.writeln('    ${name}State.${n.id} => ${name}State.${n.id}');
    } else {
      final first = outgoing.first;
      buf.writeln(
        '    ${name}State.${n.id} => if event == "${first.event}": ${name}State.${first.to} else: ${name}State.${n.id}',
      );
    }
  }
  return buf.toString();
}

class QudsStateMachineStudioWidget extends StatefulWidget {
  const QudsStateMachineStudioWidget({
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
  State<QudsStateMachineStudioWidget> createState() =>
      _QudsStateMachineStudioWidgetState();
}

class _QudsStateMachineStudioWidgetState
    extends State<QudsStateMachineStudioWidget> {
  String _preset = 'player';
  String _activeState = 'idle';

  List<QudsFsmNode> get _nodes => _preset == 'player'
      ? const [
          QudsFsmNode(
              id: 'idle',
              label: 'Idle',
              nx: 0.2,
              ny: 0.32,
              color: Color(0xFF38BDF8),
              isInitial: true),
          QudsFsmNode(
              id: 'run',
              label: 'Run',
              nx: 0.55,
              ny: 0.22,
              color: Color(0xFF34D399)),
          QudsFsmNode(
              id: 'jump',
              label: 'Jump',
              nx: 0.82,
              ny: 0.55,
              color: Color(0xFFF59E0B)),
          QudsFsmNode(
              id: 'attack',
              label: 'Attack',
              nx: 0.35,
              ny: 0.74,
              color: Color(0xFFF472B6)),
        ]
      : const [
          QudsFsmNode(
              id: 'pending',
              label: 'Pending',
              nx: 0.18,
              ny: 0.5,
              color: Color(0xFFF59E0B),
              isInitial: true),
          QudsFsmNode(
              id: 'paid',
              label: 'Paid',
              nx: 0.45,
              ny: 0.3,
              color: Color(0xFF38BDF8)),
          QudsFsmNode(
              id: 'shipped',
              label: 'Shipped',
              nx: 0.72,
              ny: 0.5,
              color: Color(0xFFA855F7)),
          QudsFsmNode(
              id: 'delivered',
              label: 'Delivered',
              nx: 0.86,
              ny: 0.75,
              color: Color(0xFF10B981)),
        ];

  List<QudsFsmEdge> get _edges => _preset == 'player'
      ? const [
          QudsFsmEdge(from: 'idle', to: 'run', event: 'move'),
          QudsFsmEdge(from: 'run', to: 'jump', event: 'jump'),
          QudsFsmEdge(from: 'jump', to: 'idle', event: 'land'),
          QudsFsmEdge(from: 'idle', to: 'attack', event: 'strike'),
          QudsFsmEdge(from: 'attack', to: 'idle', event: 'done'),
        ]
      : const [
          QudsFsmEdge(from: 'pending', to: 'paid', event: 'pay'),
          QudsFsmEdge(from: 'paid', to: 'shipped', event: 'dispatch'),
          QudsFsmEdge(from: 'shipped', to: 'delivered', event: 'confirm'),
        ];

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
    final name = _preset == 'player' ? 'Player' : 'Order';
    final code = generateQudsFsmMatchCode(name, _nodes, _edges);

    return Material(
      key: const Key('ide_fsm_studio_view'),
      color: bg,
      child: Column(
        children: [
          studioHeaderBar(
            icon: Icons.account_tree_rounded,
            accent: const Color(0xFFF472B6),
            title: widget.arabic
                ? 'معماري آلة الحالات ومخطط التدفق (Visual State Machine)'
                : 'Visual State Machine & Flowchart Builder',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              ChoiceChip(
                label: Text(widget.arabic ? 'حالات اللاعب' : 'Player FSM',
                    style: const TextStyle(fontSize: 11)),
                selected: _preset == 'player',
                onSelected: (_) => setState(() {
                  _preset = 'player';
                  _activeState = 'idle';
                }),
              ),
              const SizedBox(width: 5),
              ChoiceChip(
                label: Text(widget.arabic ? 'دورة الطلب' : 'Order FSM',
                    style: const TextStyle(fontSize: 11)),
                selected: _preset == 'order',
                onSelected: (_) => setState(() {
                  _preset = 'order';
                  _activeState = 'pending';
                }),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_fsm_insert_btn'),
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFEC4899),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'توليد enum + match' : 'Insert Quds FSM',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Interactive Graph Viewport
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: CustomPaint(
                            painter: _FsmGraphPainter(
                              nodes: _nodes,
                              edges: _edges,
                              activeId: _activeState,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: border)),
                          ),
                          child: Row(
                            children: [
                              Text(
                                widget.arabic
                                    ? 'محاكاة الانتقال:'
                                    : 'Simulate State:',
                                style: TextStyle(color: muted, fontSize: 11.5),
                              ),
                              const SizedBox(width: 8),
                              for (final n in _nodes)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(n.label,
                                        style: const TextStyle(fontSize: 11)),
                                    selected: _activeState == n.id,
                                    onSelected: (_) =>
                                        setState(() => _activeState = n.id),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Generated enum + match
                Expanded(
                  flex: 4,
                  child: studioCodeSidePanel(
                    title: widget.arabic
                        ? 'كود Quds 1.2 (enum + match)'
                        : 'Generated Quds 1.2 FSM Code',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFFF9A8D4),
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

class _FsmGraphPainter extends CustomPainter {
  const _FsmGraphPainter({
    required this.nodes,
    required this.edges,
    required this.activeId,
  });

  final List<QudsFsmNode> nodes;
  final List<QudsFsmEdge> edges;
  final String activeId;

  @override
  void paint(Canvas canvas, Size size) {
    final map = {for (final n in nodes) n.id: n};
    // Edges
    for (final e in edges) {
      final a = map[e.from];
      final b = map[e.to];
      if (a == null || b == null) continue;
      final p1 = Offset(a.nx * size.width, a.ny * size.height);
      final p2 = Offset(b.nx * size.width, b.ny * size.height);
      final active = a.id == activeId;
      final paint = Paint()
        ..color = active ? const Color(0xFFF472B6) : const Color(0xFF475569)
        ..strokeWidth = active ? 2.4 : 1.5;
      canvas.drawLine(p1, p2, paint);
      final mid = (p1 + p2) / 2;
      final tp = TextPainter(
        text: TextSpan(
          text: e.event,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            color: active ? const Color(0xFFF9A8D4) : const Color(0xFF94A3B8),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: mid, width: tp.width + 10, height: tp.height + 4),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFF0F172A),
      );
      tp.paint(canvas, mid - Offset(tp.width / 2, tp.height / 2));
    }

    // Nodes
    for (final n in nodes) {
      final c = Offset(n.nx * size.width, n.ny * size.height);
      final isSel = n.id == activeId;
      final rect = Rect.fromCenter(center: c, width: 104, height: 42);
      if (isSel) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.inflate(5), const Radius.circular(14)),
          Paint()..color = n.color.withValues(alpha: 0.24),
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        Paint()..color = const Color(0xFF161D2A),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        Paint()
          ..color = n.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSel ? 2.6 : 1.5,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: n.isInitial ? '● ${n.label}' : n.label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w800,
            fontSize: 12,
            color: isSel ? Colors.white : n.color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _FsmGraphPainter oldDelegate) => true;
}
