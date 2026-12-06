/// Git branch manager and visual 3-way merge conflict resolver studio.
library;

import 'package:flutter/material.dart';

import '../ide_pro_studio_tools.dart';

// =============================================================================
// FEATURE 7: GIT BRANCH MANAGER & VISUAL 3-WAY CONFLICT RESOLVER
// =============================================================================

class QudsConflictHunk {
  const QudsConflictHunk({
    required this.index,
    required this.currentLabel,
    required this.incomingLabel,
    required this.currentLines,
    required this.incomingLines,
    required this.startOffset,
    required this.endOffset,
  });

  final int index;
  final String currentLabel;
  final String incomingLabel;
  final String currentLines;
  final String incomingLines;
  final int startOffset;
  final int endOffset;
}

List<QudsConflictHunk> parseMergeConflicts(String text) {
  final re = RegExp(
    r'<<<<<<<([^\n]*)\n([\s\S]*?)=======\n([\s\S]*?)>>>>>>>([^\n]*)',
    multiLine: true,
  );
  final out = <QudsConflictHunk>[];
  var idx = 0;
  for (final m in re.allMatches(text)) {
    out.add(QudsConflictHunk(
      index: idx++,
      currentLabel: (m.group(1) ?? 'HEAD').trim(),
      currentLines: (m.group(2) ?? '').trimRight(),
      incomingLines: (m.group(3) ?? '').trimRight(),
      incomingLabel: (m.group(4) ?? 'incoming').trim(),
      startOffset: m.start,
      endOffset: m.end,
    ));
  }
  return out;
}

String resolveMergeConflictHunk(
  String text,
  QudsConflictHunk hunk,
  String choice, // 'current' | 'incoming' | 'both'
) {
  final replacement = switch (choice) {
    'current' => hunk.currentLines,
    'incoming' => hunk.incomingLines,
    _ => '${hunk.currentLines}\n${hunk.incomingLines}',
  };
  return '${text.substring(0, hunk.startOffset)}$replacement${text.substring(hunk.endOffset)}';
}

class QudsGitBranchesAndConflictsWidget extends StatefulWidget {
  const QudsGitBranchesAndConflictsWidget({
    super.key,
    required this.gitStatus,
    required this.conflictFile,
    required this.conflictSource,
    required this.isDark,
    required this.isArabic,
    required this.onSwitchBranch,
    required this.onCreateBranch,
    required this.onSaveResolved,
    required this.onClose,
  });

  final QudsGitStatus gitStatus;
  final String conflictFile;
  final String conflictSource;
  final bool isDark;
  final bool isArabic;
  final void Function(String branch) onSwitchBranch;
  final void Function(String branch) onCreateBranch;
  final void Function(String resolvedText) onSaveResolved;
  final VoidCallback onClose;

  @override
  State<QudsGitBranchesAndConflictsWidget> createState() =>
      _QudsGitBranchesAndConflictsWidgetState();
}

class _QudsGitBranchesAndConflictsWidgetState
    extends State<QudsGitBranchesAndConflictsWidget> {
  late String _workingText;
  final TextEditingController _newBranchCtrl = TextEditingController();

  static const _demoConflict = '''use quds:web as web

<<<<<<< HEAD (main)
port = 8080
workers = 4
=======
port = 9090
workers = 8
>>>>>>> feature/high-throughput
''';

  @override
  void initState() {
    super.initState();
    _workingText = parseMergeConflicts(widget.conflictSource).isNotEmpty
        ? widget.conflictSource
        : _demoConflict;
  }

  @override
  void dispose() {
    _newBranchCtrl.dispose();
    super.dispose();
  }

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
    final hunks = parseMergeConflicts(_workingText);
    final branches = widget.gitStatus.branches.isNotEmpty
        ? widget.gitStatus.branches
        : const ['main', 'feature/quds-ui', 'release/v2.8'];

    return Container(
      key: const Key('ide_git_conflict_resolver_view'),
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
                const Icon(Icons.merge_type_rounded,
                    size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'إدارة فروع Git وحل التعارضات الثلاثي (${hunks.length} تعارض)'
                      : 'Git Branches & 3-Way Conflict Resolver (${hunks.length} conflicts)',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () => widget.onSaveResolved(_workingText),
                  icon: const Icon(Icons.check_rounded, size: 14),
                  label: Text(widget.isArabic ? 'حفظ الحل' : 'Save Resolved',
                      style: const TextStyle(fontSize: 11)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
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
          Expanded(
            child: Row(
              children: [
                // Branches panel
                Container(
                  width: 225,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: panel,
                    border: Border(right: BorderSide(color: border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        widget.isArabic ? 'فروع المستودع' : 'Git Branches',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: muted),
                      ),
                      const SizedBox(height: 6),
                      for (final br in branches)
                        InkWell(
                          onTap: () => widget.onSwitchBranch(br),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: br == widget.gitStatus.branch ||
                                      (widget.gitStatus.branch.isEmpty &&
                                          br == 'main')
                                  ? const Color(0xFF0EA5E9)
                                      .withValues(alpha: 0.18)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.call_split_rounded,
                                    size: 13, color: Color(0xFF38BDF8)),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(br,
                                      style: TextStyle(
                                          fontFamily: 'JetBrainsMono',
                                          fontSize: 11,
                                          color: fg)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _newBranchCtrl,
                        style: TextStyle(fontSize: 11, color: fg),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: widget.isArabic
                              ? 'اسم فرع جديد...'
                              : 'New branch name...',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: () {
                          final n = _newBranchCtrl.text.trim();
                          if (n.isNotEmpty) {
                            widget.onCreateBranch(n);
                            _newBranchCtrl.clear();
                          }
                        },
                        icon: const Icon(Icons.add_rounded, size: 14),
                        label: Text(
                            widget.isArabic ? 'إنشاء فرع' : 'Create Branch',
                            style: const TextStyle(fontSize: 10.5)),
                      ),
                    ],
                  ),
                ),
                // Conflict Resolver Canvas
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      if (hunks.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A241E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF10B981)),
                          ),
                          child: Text(
                            widget.isArabic
                                ? '✓ تم حل جميع التعارضات بنجاح!'
                                : '✓ All merge conflicts resolved cleanly!',
                            style: const TextStyle(
                                color: Color(0xFF6EE7B7),
                                fontWeight: FontWeight.w800),
                          ),
                        )
                      else
                        for (final h in hunks)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: panel,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  color: Colors.black.withValues(alpha: 0.25),
                                  child: Wrap(
                                    spacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Conflict #${h.index + 1}',
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: fg),
                                      ),
                                      _resolveChip(
                                        'Accept Current (${h.currentLabel})',
                                        const Color(0xFF10B981),
                                        () => setState(() {
                                          _workingText =
                                              resolveMergeConflictHunk(
                                                  _workingText, h, 'current');
                                        }),
                                      ),
                                      _resolveChip(
                                        'Accept Incoming (${h.incomingLabel})',
                                        const Color(0xFF38BDF8),
                                        () => setState(() {
                                          _workingText =
                                              resolveMergeConflictHunk(
                                                  _workingText, h, 'incoming');
                                        }),
                                      ),
                                      _resolveChip(
                                        'Accept Both',
                                        const Color(0xFFA78BFA),
                                        () => setState(() {
                                          _workingText =
                                              resolveMergeConflictHunk(
                                                  _workingText, h, 'both');
                                        }),
                                      ),
                                    ],
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        color: const Color(0xFF10B981)
                                            .withValues(alpha: 0.1),
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            h.currentLines,
                                            style: TextStyle(
                                                fontFamily: 'JetBrainsMono',
                                                fontSize: 11.5,
                                                color: fg),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Container(width: 1, color: border),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        color: const Color(0xFF38BDF8)
                                            .withValues(alpha: 0.1),
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            h.incomingLines,
                                            style: TextStyle(
                                                fontFamily: 'JetBrainsMono',
                                                fontSize: 11.5,
                                                color: fg),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resolveChip(String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Text(
          label,
          style: TextStyle(
              fontSize: 10, fontWeight: FontWeight.w800, color: color),
        ),
      ),
    );
  }
}
