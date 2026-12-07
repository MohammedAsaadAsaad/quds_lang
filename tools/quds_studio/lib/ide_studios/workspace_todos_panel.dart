/// Workspace-wide TODO / FIXME / BUG / HACK / NOTE tracker panel.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';

import 'studio_ui_helpers.dart';

class QudsWorkspaceTodosPanel extends StatefulWidget {
  const QudsWorkspaceTodosPanel({
    super.key,
    required this.todos,
    required this.isArabic,
    required this.onJumpTo,
  });

  final List<QudsWorkspaceTodoEntry> todos;
  final bool isArabic;
  final void Function(String file, int line, int column) onJumpTo;

  @override
  State<QudsWorkspaceTodosPanel> createState() =>
      _QudsWorkspaceTodosPanelState();
}

class _QudsWorkspaceTodosPanelState extends State<QudsWorkspaceTodosPanel> {
  String _selectedTag = 'ALL';

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  Color _tagColor(String tag) => switch (tag) {
        'BUG' => const Color(0xFFEF4444),
        'FIXME' => const Color(0xFFF97316),
        'HACK' => const Color(0xFFEAB308),
        'TODO' => const Color(0xFF38BDF8),
        _ => const Color(0xFF34D399),
      };

  @override
  Widget build(BuildContext context) {
    final visible = _selectedTag == 'ALL'
        ? widget.todos
        : widget.todos.where((t) => t.tag == _selectedTag).toList();

    return Container(
      color: const Color(0xFF0C121E),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF131B2B),
              border: Border(bottom: BorderSide(color: Color(0xFF223047))),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.checklist_rounded,
                    size: 15, color: Color(0xFF38BDF8)),
                Text(
                  _t('مهام الكود (TODO / FIXME)', 'Workspace TODO Tracker'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                for (final tag in const [
                  'ALL',
                  'BUG',
                  'FIXME',
                  'TODO',
                  'HACK',
                  'NOTE'
                ])
                  InkWell(
                    key: Key('todo_filter_$tag'),
                    onTap: () => setState(() => _selectedTag = tag),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7.5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: _selectedTag == tag
                            ? (tag == 'ALL'
                                    ? const Color(0xFF38BDF8)
                                    : _tagColor(tag))
                                .withValues(alpha: 0.22)
                            : const Color(0xFF0E1523),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _selectedTag == tag
                              ? (tag == 'ALL'
                                  ? const Color(0xFF38BDF8)
                                  : _tagColor(tag))
                              : const Color(0xFF283548),
                        ),
                      ),
                      child: Text(
                        tag == 'ALL' ? _t('الكل', 'ALL') : tag,
                        style: TextStyle(
                          color: _selectedTag == tag
                              ? (tag == 'ALL'
                                  ? const Color(0xFF38BDF8)
                                  : _tagColor(tag))
                              : const Color(0xFF94A3B8),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'JetBrainsMono',
                          fontFamilyFallback: const ['Cairo'],
                        ),
                      ),
                    ),
                  ),
                studioTagChip('${visible.length}/${widget.todos.length}',
                    const Color(0xFF94A3B8)),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      _t('لا توجد تعليقات TODO أو FIXME في المشروع.',
                          'No TODO / FIXME items found across workspace.'),
                      style: const TextStyle(
                          color: Color(0xFF64748B), fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: visible.length,
                    itemBuilder: (ctx, i) {
                      final item = visible[i];
                      final c = _tagColor(item.tag);
                      return InkWell(
                        key: Key('todo_row_${item.file}_${item.line}'),
                        onTap: () =>
                            widget.onJumpTo(item.file, item.line, item.column),
                        borderRadius: BorderRadius.circular(7),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF121928),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(color: const Color(0xFF1F2B40)),
                          ),
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Row(
                              children: [
                                studioTagChip(item.tag, c),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item.text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xFFE2E8F0),
                                      fontSize: 12,
                                      fontFamily: 'JetBrainsMono',
                                      fontFamilyFallback: ['Cairo'],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${item.file}:${item.line}',
                                  style: const TextStyle(
                                    color: Color(0xFF38BDF8),
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
