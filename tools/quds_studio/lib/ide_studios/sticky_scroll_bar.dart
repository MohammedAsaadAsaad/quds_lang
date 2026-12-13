/// Sticky Scroll header bar widget for the Quds code editor.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';

class QudsStickyScrollBar extends StatelessWidget {
  const QudsStickyScrollBar({
    super.key,
    required this.scopes,
    required this.isDark,
    required this.onJumpToLine,
  });

  final List<QudsStickyScope> scopes;
  final bool isDark;
  final ValueChanged<int> onJumpToLine;

  Color _kindColor(String kind) => switch (kind) {
        'class' => const Color(0xFFF59E0B),
        'function' || 'method' => const Color(0xFF38BDF8),
        'test' => const Color(0xFF10B981),
        _ => const Color(0xFFC084FC),
      };

  IconData _kindIcon(String kind) => switch (kind) {
        'class' => Icons.data_object_rounded,
        'function' || 'method' => Icons.functions_rounded,
        'test' => Icons.science_rounded,
        'for' || 'while' => Icons.loop_rounded,
        _ => Icons.account_tree_rounded,
      };

  @override
  Widget build(BuildContext context) {
    if (scopes.isEmpty) return const SizedBox.shrink();
    final uniqueScopes = <QudsStickyScope>[];
    final seenLines = <int>{};
    for (final s in scopes) {
      if (seenLines.add(s.line)) {
        uniqueScopes.add(s);
      }
    }
    if (uniqueScopes.isEmpty) return const SizedBox.shrink();
    final bg = isDark ? const Color(0xFF161D2B) : const Color(0xFFF1F5F9);
    final border = isDark ? const Color(0xFF28354D) : const Color(0xFFCBD5E1);
    final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted = isDark ? const Color(0xFF64748B) : const Color(0xFF64748B);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        key: const Key('editor_sticky_scroll_bar'),
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            bottom: BorderSide(color: border, width: 1.2),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < uniqueScopes.length; i++)
              InkWell(
                key: Key('sticky_scope_line_${uniqueScopes[i].line}'),
                onTap: () => onJumpToLine(uniqueScopes[i].line),
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    12.0 + (uniqueScopes[i].depth.clamp(0, 4) * 14.0),
                    2.5,
                    12,
                    2.5,
                  ),
                  decoration: BoxDecoration(
                    border: i + 1 < uniqueScopes.length
                        ? Border(
                            bottom: BorderSide(
                              color: border.withValues(alpha: 0.45),
                              width: 0.6,
                            ),
                          )
                        : null,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${uniqueScopes[i].line}',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: muted,
                            fontFamily: 'JetBrainsMono',
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        _kindIcon(uniqueScopes[i].kind),
                        size: 13,
                        color: _kindColor(uniqueScopes[i].kind),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          uniqueScopes[i].headerText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fg,
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
