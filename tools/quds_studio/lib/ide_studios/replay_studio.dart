/// Deterministic `.qreplay` timeline scrubber and state diff studio.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

// =============================================================================
// FEATURE 8: DETERMINISTIC `.qreplay` REPLAY STUDIO
// =============================================================================

class QudsReplayFrame {
  const QudsReplayFrame({
    required this.step,
    required this.line,
    required this.event,
    required this.vars,
  });

  final int step;
  final int line;
  final String event;
  final Map<String, String> vars;
}

class QudsReplayStudioWidget extends StatefulWidget {
  const QudsReplayStudioWidget({
    super.key,
    required this.isDark,
    required this.isArabic,
    required this.onExportReplay,
    required this.onClose,
  });

  final bool isDark;
  final bool isArabic;
  final void Function(String jsonTrace) onExportReplay;
  final VoidCallback onClose;

  @override
  State<QudsReplayStudioWidget> createState() => _QudsReplayStudioWidgetState();
}

class _QudsReplayStudioWidgetState extends State<QudsReplayStudioWidget> {
  final List<QudsReplayFrame> _frames = const [
    QudsReplayFrame(
        step: 0,
        line: 1,
        event: 'session.start',
        vars: {'score': '0', 'hp': '100'}),
    QudsReplayFrame(
        step: 1,
        line: 4,
        event: 'tick(dt=0.016)',
        vars: {'score': '10', 'hp': '100'}),
    QudsReplayFrame(
        step: 2,
        line: 8,
        event: 'collectCoin()',
        vars: {'score': '35', 'hp': '100'}),
    QudsReplayFrame(
        step: 3,
        line: 12,
        event: 'hitObstacle()',
        vars: {'score': '35', 'hp': '85'}),
    QudsReplayFrame(
        step: 4,
        line: 15,
        event: 'checkpoint.save',
        vars: {'score': '50', 'hp': '90'}),
  ];
  int _current = 3;
  final int _compare = 1;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF141821) : const Color(0xFFF8FAFC);
    final panel = widget.isDark ? const Color(0xFF1C2331) : Colors.white;
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF2D3748) : const Color(0xFFCBD5E1);
    final cur = _frames[_current];
    final cmp = _frames[_compare];

    return Container(
      key: const Key('ide_replay_studio_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.history_toggle_off_rounded,
                    size: 16, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'استوديو إعادة التشغيل الحتمي (.qreplay Deterministic Replay)'
                      : 'Deterministic .qreplay Replay Studio',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () {
                    final jsonTrace =
                        const JsonEncoder.withIndent('  ').convert({
                      'format': 'qreplay/v2',
                      'frames': _frames
                          .map((f) => {
                                'step': f.step,
                                'line': f.line,
                                'event': f.event,
                                'vars': f.vars,
                              })
                          .toList(),
                    });
                    widget.onExportReplay(jsonTrace);
                  },
                  icon: const Icon(Icons.save_alt_rounded, size: 14),
                  label: Text(
                      widget.isArabic ? 'تصدير .qreplay' : 'Export .qreplay',
                      style: const TextStyle(fontSize: 11)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: const Color(0xFF111827),
                    minimumSize: const Size(0, 26),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close_rounded, size: 16, color: muted),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: _current > 0
                          ? () => setState(() => _current--)
                          : null,
                      icon: const Icon(Icons.skip_previous_rounded),
                    ),
                    Expanded(
                      child: Slider(
                        value: _current.toDouble(),
                        min: 0,
                        max: (_frames.length - 1).toDouble(),
                        divisions: _frames.length - 1,
                        label: 'Frame #$_current',
                        onChanged: (v) => setState(() => _current = v.round()),
                      ),
                    ),
                    IconButton(
                      onPressed: _current < _frames.length - 1
                          ? () => setState(() => _current++)
                          : null,
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                    Text(
                      'Frame ${cur.step} / ${_frames.length - 1} (${cur.event})',
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFF59E0B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _frameCard(
                        widget.isArabic
                            ? 'الحالة الحالية (Frame #${cur.step})'
                            : 'Active Snapshot (Frame #${cur.step})',
                        cur,
                        const Color(0xFF38BDF8),
                        panel,
                        border,
                        fg,
                        muted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _frameCard(
                        widget.isArabic
                            ? 'مقارنة مع (Frame #${cmp.step})'
                            : 'State Diff vs (Frame #${cmp.step})',
                        cmp,
                        const Color(0xFF10B981),
                        panel,
                        border,
                        fg,
                        muted,
                        diffAgainst: cur,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _frameCard(
    String title,
    QudsReplayFrame f,
    Color accent,
    Color bg,
    Color border,
    Color fg,
    Color muted, {
    QudsReplayFrame? diffAgainst,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w800, color: accent)),
          const SizedBox(height: 4),
          Text('L${f.line} • ${f.event}',
              style: TextStyle(
                  fontFamily: 'JetBrainsMono', fontSize: 10.5, color: muted)),
          const SizedBox(height: 8),
          for (final e in f.vars.entries) ...[
            Builder(builder: (_) {
              final changed =
                  diffAgainst != null && diffAgainst.vars[e.key] != e.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Text(e.key,
                        style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11,
                            color: muted)),
                    const Spacer(),
                    Text(
                      changed
                          ? '${e.value} → ${diffAgainst.vars[e.key]}'
                          : e.value,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: changed ? const Color(0xFFF59E0B) : fg,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
