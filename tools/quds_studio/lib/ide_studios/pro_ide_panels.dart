/// Senior-level IDE UI panels & dialogs for Quds IDE v3.4:
///
/// - [QudsStickyScrollBar] (#1): Pinned class/function/loop scope header stack.
/// - [QudsBreakpointConfigDialog] (#2): Conditional Breakpoint & Logpoint editor.
/// - [QudsRefactorActionDialog] (#4 & #6): AST Extract Function/Variable,
///   Inline Variable, and Smart Selection Expand/Shrink.
/// - [QudsDiffHunkDialog] (#5): Interactive Diff Hunk viewer & Single-Hunk Revert.
/// - [QudsWorkspaceTodosPanel] (#7): Workspace-wide TODO/FIXME/BUG/HACK/NOTE tracker.
/// - [QudsSafeRenameFileDialog] (#8): Safe Rename/Move File with live `use file:` preview.
/// - [QudsInlineColorPickerDialog] (#9): Live Color Swatch & RGB/Palette Picker.
/// - [QudsWatchAndInspectorPanel] (#10): Watch Expressions, Variable Pinning, and
///   Tree/Table Data Inspector for Lists & Maps.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';

Widget _proTagChip(String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          fontFamily: 'JetBrainsMono',
          fontFamilyFallback: const ['Cairo', 'IBMPlexSansArabic'],
        ),
      ),
    );

// ─────────────────────────────────────────────────────────────────────────────
// #1 Sticky Scroll Header Bar
// ─────────────────────────────────────────────────────────────────────────────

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
          border: Border(bottom: BorderSide(color: border, width: 1.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.08),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < scopes.length; i++)
              InkWell(
                key: Key('sticky_scope_line_${scopes[i].line}'),
                onTap: () => onJumpToLine(scopes[i].line),
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    12.0 + (scopes[i].depth.clamp(0, 4) * 14.0),
                    2.5,
                    12,
                    2.5,
                  ),
                  decoration: BoxDecoration(
                    border: i + 1 < scopes.length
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
                          '${scopes[i].line}',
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
                        _kindIcon(scopes[i].kind),
                        size: 13,
                        color: _kindColor(scopes[i].kind),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          scopes[i].headerText,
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

// ─────────────────────────────────────────────────────────────────────────────
// #2 Conditional Breakpoint & Logpoint Config Dialog
// ─────────────────────────────────────────────────────────────────────────────

class QudsBreakpointConfigDialog extends StatefulWidget {
  const QudsBreakpointConfigDialog({
    super.key,
    required this.file,
    required this.line,
    required this.isArabic,
    this.initial,
    required this.onSave,
    required this.onRemove,
  });

  final String file;
  final int line;
  final bool isArabic;
  final QudsBreakpoint? initial;
  final ValueChanged<QudsBreakpoint> onSave;
  final VoidCallback onRemove;

  @override
  State<QudsBreakpointConfigDialog> createState() =>
      _QudsBreakpointConfigDialogState();
}

class _QudsBreakpointConfigDialogState
    extends State<QudsBreakpointConfigDialog> {
  late String _mode; // 'condition' | 'logpoint' | 'hit'
  late final TextEditingController _condCtrl;
  late final TextEditingController _logCtrl;
  late final TextEditingController _hitCtrl;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _mode = (init?.logMessage != null && init!.logMessage!.isNotEmpty)
        ? 'logpoint'
        : (init?.hitCount != null ? 'hit' : 'condition');
    _condCtrl = TextEditingController(text: init?.condition ?? '');
    _logCtrl = TextEditingController(text: init?.logMessage ?? '');
    _hitCtrl = TextEditingController(
      text: init?.hitCount != null ? '${init!.hitCount}' : '',
    );
  }

  @override
  void dispose() {
    _condCtrl.dispose();
    _logCtrl.dispose();
    _hitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: SizedBox(
        width: 470,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    _mode == 'logpoint'
                        ? Icons.diamond_rounded
                        : Icons.radio_button_checked_rounded,
                    size: 18,
                    color: _mode == 'logpoint'
                        ? const Color(0xFFF97316)
                        : const Color(0xFFEF4444),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _t(
                        'إعداد نقطة التوقف — ${widget.file}:${widget.line}',
                        'Breakpoint Config — ${widget.file}:${widget.line}',
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    key: const Key('bp_mode_condition'),
                    selected: _mode == 'condition',
                    label: Text(_t('شرط التوقف (Condition)', 'Condition')),
                    onSelected: (_) => setState(() => _mode = 'condition'),
                  ),
                  ChoiceChip(
                    key: const Key('bp_mode_logpoint'),
                    selected: _mode == 'logpoint',
                    label: Text(_t('نقطة طباعة (Logpoint)', 'Logpoint')),
                    onSelected: (_) => setState(() => _mode = 'logpoint'),
                  ),
                  ChoiceChip(
                    key: const Key('bp_mode_hit'),
                    selected: _mode == 'hit',
                    label: Text(_t('عدد التكرار (Hit Count)', 'Hit Count')),
                    onSelected: (_) => setState(() => _mode = 'hit'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_mode == 'condition')
                TextField(
                  key: const Key('bp_condition_field'),
                  controller: _condCtrl,
                  autofocus: true,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'JetBrainsMono',
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    labelText:
                        _t('تعبير شرطي بلغة Quds', 'Quds Boolean Condition'),
                    hintText: 'i == 4 or total > 100',
                    hintStyle: const TextStyle(color: Color(0xFF64748B)),
                    filled: true,
                    fillColor: const Color(0xFF0B1120),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                )
              else if (_mode == 'logpoint')
                TextField(
                  key: const Key('bp_logpoint_field'),
                  controller: _logCtrl,
                  autofocus: true,
                  style: const TextStyle(
                    color: Color(0xFFFDBA74),
                    fontFamily: 'JetBrainsMono',
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    labelText: _t(
                      'رسالة الطباعة بدون إيقاف التنفيذ (استخدم {var})',
                      'Non-stopping Logpoint message (use {var})',
                    ),
                    hintText: 'order={id}, total={total}',
                    hintStyle: const TextStyle(color: Color(0xFF64748B)),
                    filled: true,
                    fillColor: const Color(0xFF0B1120),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                )
              else
                TextField(
                  key: const Key('bp_hitcount_field'),
                  controller: _hitCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'JetBrainsMono',
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    labelText: _t(
                        'أوقف التنفيذ عند الوصول للعدد N', 'Pause on Nth hit'),
                    hintText: '10',
                    hintStyle: const TextStyle(color: Color(0xFF64748B)),
                    filled: true,
                    fillColor: const Color(0xFF0B1120),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    key: const Key('bp_config_remove_btn'),
                    onPressed: () {
                      widget.onRemove();
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      _t('حذف النقطة', 'Remove'),
                      style: const TextStyle(color: Color(0xFFF87171)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('bp_config_save_btn'),
                    onPressed: () {
                      final cond = _mode == 'condition' &&
                              _condCtrl.text.trim().isNotEmpty
                          ? _condCtrl.text.trim()
                          : null;
                      final log =
                          _mode == 'logpoint' && _logCtrl.text.trim().isNotEmpty
                              ? _logCtrl.text.trim()
                              : null;
                      final hit = _mode == 'hit'
                          ? int.tryParse(_hitCtrl.text.trim())
                          : null;
                      widget.onSave(QudsBreakpoint(
                        file: widget.file,
                        line: widget.line,
                        condition: cond,
                        logMessage: log,
                        hitCount: hit,
                      ));
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: Text(_t('حفظ نقطة التوقف', 'Save Breakpoint')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// #4 & #6 AST Refactoring + Smart Selection Dialog
// ─────────────────────────────────────────────────────────────────────────────

class QudsRefactorActionDialog extends StatefulWidget {
  const QudsRefactorActionDialog({
    super.key,
    required this.source,
    required this.selectionStart,
    required this.selectionEnd,
    required this.isArabic,
    required this.onApplyRefactor,
    required this.onExpandSelection,
    required this.onShrinkSelection,
  });

  final String source;
  final int selectionStart;
  final int selectionEnd;
  final bool isArabic;
  final ValueChanged<QudsRefactorResult> onApplyRefactor;
  final VoidCallback onExpandSelection;
  final VoidCallback onShrinkSelection;

  @override
  State<QudsRefactorActionDialog> createState() =>
      _QudsRefactorActionDialogState();
}

class _QudsRefactorActionDialogState extends State<QudsRefactorActionDialog> {
  final TextEditingController _nameCtrl =
      TextEditingController(text: 'extractedHelper');

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _nameCtrl.text.trim().isEmpty
        ? 'extractedHelper'
        : _nameCtrl.text.trim();
    final hasSelection = widget.selectionEnd > widget.selectionStart;
    final extVar = hasSelection
        ? extractVariableRefactoring(
            widget.source,
            widget.selectionStart,
            widget.selectionEnd,
            varName: name,
          )
        : null;
    final extFn = hasSelection
        ? extractFunctionRefactoring(
            widget.source,
            widget.selectionStart,
            widget.selectionEnd,
            fnName: name,
          )
        : null;
    final inlineVar =
        inlineVariableRefactoring(widget.source, widget.selectionStart);

    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: SizedBox(
        width: 520,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_fix_high_rounded,
                      size: 18, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _t('إعادة الهيكلة الذكية (AST Refactoring)',
                          'AST Refactoring & Smart Selection'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('refactor_symbol_name_input'),
                controller: _nameCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'JetBrainsMono',
                  fontSize: 12.5,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: _t('اسم الدالة أو المتغير الجديد',
                      'Extracted Function / Variable Name'),
                  filled: true,
                  fillColor: const Color(0xFF0B1120),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _refactorTile(
                key: const Key('refactor_extract_fn_btn'),
                icon: Icons.functions_rounded,
                color: const Color(0xFF38BDF8),
                title:
                    _t('استخراج دالة (Extract Function)', 'Extract Function'),
                subtitle: extFn != null
                    ? extFn.summary
                    : _t('حدّد سطراً أو أكثر لاستخراجه كدالة مستقلة',
                        'Select one or more statements to extract'),
                shortcut: 'Ctrl+Alt+M',
                onTap: extFn == null
                    ? null
                    : () {
                        widget.onApplyRefactor(extFn);
                        Navigator.of(context).pop();
                      },
              ),
              _refactorTile(
                key: const Key('refactor_extract_var_btn'),
                icon: Icons.data_object_rounded,
                color: const Color(0xFF34D399),
                title:
                    _t('استخراج متغير (Extract Variable)', 'Extract Variable'),
                subtitle: extVar != null
                    ? extVar.summary
                    : _t('حدّد تعبيراً داخل سطر لاستخراجه كمتغير محلي',
                        'Select an expression within a line'),
                shortcut: 'Ctrl+Alt+V',
                onTap: extVar == null
                    ? null
                    : () {
                        widget.onApplyRefactor(extVar);
                        Navigator.of(context).pop();
                      },
              ),
              _refactorTile(
                key: const Key('refactor_inline_var_btn'),
                icon: Icons.compress_rounded,
                color: const Color(0xFFF59E0B),
                title: _t('دمج متغير (Inline Variable)', 'Inline Variable'),
                subtitle: inlineVar != null
                    ? inlineVar.summary
                    : _t('ضع المؤشر على سطر تعريف متغير لدمجه في استخداماته',
                        'Place caret on a variable declaration line'),
                shortcut: 'Ctrl+Alt+N',
                onTap: inlineVar == null
                    ? null
                    : () {
                        widget.onApplyRefactor(inlineVar);
                        Navigator.of(context).pop();
                      },
              ),
              const Divider(color: Color(0xFF1E293B), height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('refactor_expand_sel_btn'),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onExpandSelection();
                      },
                      icon: const Icon(Icons.unfold_more_rounded, size: 16),
                      label: Text(_t('توسيع التحديد (Shift+Alt+Right)',
                          'Expand AST (Shift+Alt+Right)')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('refactor_shrink_sel_btn'),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onShrinkSelection();
                      },
                      icon: const Icon(Icons.unfold_less_rounded, size: 16),
                      label: Text(_t('تقليص التحديد (Shift+Alt+Left)',
                          'Shrink AST (Shift+Alt+Left)')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _refactorTile({
    required Key key,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String shortcut,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: enabled ? const Color(0xFF151F32) : const Color(0xFF0E1421),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: enabled
                    ? color.withValues(alpha: 0.4)
                    : const Color(0xFF1E293B),
              ),
            ),
            child: Row(
              children: [
                Icon(icon,
                    size: 18, color: enabled ? color : const Color(0xFF475569)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color:
                              enabled ? Colors.white : const Color(0xFF64748B),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        subtitle,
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
                _proTagChip(shortcut, const Color(0xFF64748B)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// #5 Interactive Diff Hunk Viewer & Single-Hunk Revert Dialog
// ─────────────────────────────────────────────────────────────────────────────

class QudsDiffHunkDialog extends StatelessWidget {
  const QudsDiffHunkDialog({
    super.key,
    required this.file,
    required this.hunk,
    required this.isArabic,
    required this.onRevertHunk,
  });

  final String file;
  final QudsDiffHunk hunk;
  final bool isArabic;
  final VoidCallback onRevertHunk;

  String _t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final kindColor = switch (hunk.kind) {
      QudsDiffHunkKind.added => const Color(0xFF10B981),
      QudsDiffHunkKind.modified => const Color(0xFF38BDF8),
      QudsDiffHunkKind.deleted => const Color(0xFFEF4444),
    };
    final kindLabel = switch (hunk.kind) {
      QudsDiffHunkKind.added => _t('إضافة', 'Added'),
      QudsDiffHunkKind.modified => _t('تعديل', 'Modified'),
      QudsDiffHunkKind.deleted => _t('حذف', 'Deleted'),
    };

    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: kindColor.withValues(alpha: 0.55)),
      ),
      child: SizedBox(
        width: 540,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF162033),
                borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
              ),
              child: Row(
                children: [
                  Icon(Icons.difference_rounded, size: 17, color: kindColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$file · L${hunk.startLine}–L${hunk.endLine}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'JetBrainsMono',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _proTagChip(kindLabel, kindColor),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('btn_revert_single_hunk'),
                    onPressed: () {
                      onRevertHunk();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.undo_rounded, size: 14),
                    label: Text(
                      _t('تراجع عن هذه الفقرة', 'Revert Hunk'),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final oldLine in hunk.oldLines)
                        Container(
                          color: const Color(0x28EF4444),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          child: Text(
                            '- $oldLine',
                            style: const TextStyle(
                              color: Color(0xFFFCA5A5),
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      for (final newLine in hunk.newLines)
                        Container(
                          color: const Color(0x2810B981),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          child: Text(
                            '+ $newLine',
                            style: const TextStyle(
                              color: Color(0xFF6EE7B7),
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// #7 Workspace TODO / FIXME / BUG / HACK / NOTE Tracker Panel
// ─────────────────────────────────────────────────────────────────────────────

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
                _proTagChip('${visible.length}/${widget.todos.length}',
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
                                _proTagChip(item.tag, c),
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

// ─────────────────────────────────────────────────────────────────────────────
// #8 Safe Rename / Move File Dialog with Cross-File Import Rewrite Preview
// ─────────────────────────────────────────────────────────────────────────────

class QudsSafeRenameFileDialog extends StatefulWidget {
  const QudsSafeRenameFileDialog({
    super.key,
    required this.workspace,
    required this.oldPath,
    required this.isArabic,
    required this.onApplyPlan,
  });

  final QudsWorkspace workspace;
  final String oldPath;
  final bool isArabic;
  final ValueChanged<QudsSafeRenamePlan> onApplyPlan;

  @override
  State<QudsSafeRenameFileDialog> createState() =>
      _QudsSafeRenameFileDialogState();
}

class _QudsSafeRenameFileDialogState extends State<QudsSafeRenameFileDialog> {
  late final TextEditingController _pathCtrl;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _pathCtrl = TextEditingController(text: widget.oldPath);
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nextPath = _pathCtrl.text.trim();
    final canRename = nextPath.isNotEmpty &&
        nextPath != widget.oldPath &&
        !widget.workspace.files.containsKey(nextPath);
    final plan = canRename
        ? planSafeRenameFile(widget.workspace, widget.oldPath, nextPath)
        : null;

    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: SizedBox(
        width: 540,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.drive_file_move_rounded,
                      size: 18, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _t('نقل وإعادة تسمية آمنة مع تحديث الاستيرادات',
                          'Safe Rename / Move File (Auto-Update Imports)'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  key: const Key('safe_rename_path_field'),
                  controller: _pathCtrl,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'JetBrainsMono',
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    labelText: _t('المسار الجديد للملف', 'New Workspace Path'),
                    prefixIcon: const Icon(Icons.description_outlined,
                        size: 16, color: Color(0xFF38BDF8)),
                    filled: true,
                    fillColor: const Color(0xFF0B1120),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (plan != null) ...[
                Row(
                  children: [
                    Text(
                      _t(
                        'الاستيرادات التي ستُحدَّث تلقائياً (${plan.updates.length}):',
                        'Imports to update automatically (${plan.updates.length}):',
                      ),
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (plan.updates.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E1523),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _t('لا توجد استيرادات خارجية تتأثر بهذا النقل.',
                          'No cross-file imports affected.'),
                      style: const TextStyle(
                          color: Color(0xFF64748B), fontSize: 11.5),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 170),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: plan.updates.length,
                        itemBuilder: (_, i) {
                          final u = plan.updates[i];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 5),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF151F32),
                              borderRadius: BorderRadius.circular(7),
                              border:
                                  Border.all(color: const Color(0xFF23324D)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${u.file}:${u.line}',
                                  style: const TextStyle(
                                    color: Color(0xFF93C5FD),
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${u.oldImportUri}  ->  ${u.newImportUri}',
                                  style: const TextStyle(
                                    color: Color(0xFF6EE7B7),
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(_t('إلغاء', 'Cancel')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('btn_apply_safe_rename'),
                    onPressed: plan == null
                        ? null
                        : () {
                            widget.onApplyPlan(plan);
                            Navigator.of(context).pop();
                          },
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: Text(_t(
                        'نقل وتحديث الاستيرادات', 'Rename & Update Imports')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// #9 Inline Color Picker Dialog
// ─────────────────────────────────────────────────────────────────────────────

class QudsInlineColorPickerDialog extends StatefulWidget {
  const QudsInlineColorPickerDialog({
    super.key,
    required this.colorMatch,
    required this.isArabic,
    required this.onApplyColor,
  });

  final QudsColorLiteralMatch colorMatch;
  final bool isArabic;
  final ValueChanged<String> onApplyColor;

  @override
  State<QudsInlineColorPickerDialog> createState() =>
      _QudsInlineColorPickerDialogState();
}

class _QudsInlineColorPickerDialogState
    extends State<QudsInlineColorPickerDialog> {
  static const _swatches = <int>[
    0xFF38BDF8,
    0xFF2563EB,
    0xFF6366F1,
    0xFFA855F7,
    0xFFEC4899,
    0xFFEF4444,
    0xFFF97316,
    0xFFF59E0B,
    0xFFEAB308,
    0xFF22C55E,
    0xFF10B981,
    0xFF14B8A6,
    0xFF06B6D4,
    0xFFFFFFFF,
    0xFFCBD5E1,
    0xFF64748B,
    0xFF1E293B,
    0xFF0F172A,
  ];

  late int _a;
  late int _r;
  late int _g;
  late int _b;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _setFromArgb(widget.colorMatch.argb);
  }

  void _setFromArgb(int argb) {
    _a = (argb >> 24) & 0xFF;
    _r = (argb >> 16) & 0xFF;
    _g = (argb >> 8) & 0xFF;
    _b = argb & 0xFF;
  }

  int get _currentArgb => (_a << 24) | (_r << 16) | (_g << 8) | _b;

  @override
  Widget build(BuildContext context) {
    final formatted =
        formatColorLiteral(_currentArgb, widget.colorMatch.format);
    final previewColor = Color(_currentArgb);

    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: SizedBox(
        width: 420,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: previewColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white54),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _t('منتقي الألوان المباشر — L${widget.colorMatch.line}',
                          'Inline Color Picker — L${widget.colorMatch.line}'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  _proTagChip(formatted, const Color(0xFF38BDF8)),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _swatches.length; i++)
                    GestureDetector(
                      key: Key('color_swatch_$i'),
                      onTap: () => setState(() => _setFromArgb(_swatches[i])),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(_swatches[i]),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: _currentArgb == _swatches[i]
                                ? Colors.white
                                : const Color(0xFF334155),
                            width: _currentArgb == _swatches[i] ? 2.2 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _channelSlider('R', _r, const Color(0xFFEF4444),
                  (v) => setState(() => _r = v)),
              _channelSlider('G', _g, const Color(0xFF10B981),
                  (v) => setState(() => _g = v)),
              _channelSlider('B', _b, const Color(0xFF38BDF8),
                  (v) => setState(() => _b = v)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(_t('إلغاء', 'Cancel')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('btn_apply_picked_color'),
                    onPressed: () {
                      widget.onApplyColor(formatted);
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.palette_rounded, size: 15),
                    label: Text(_t('تحديث الكود', 'Update Code')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _channelSlider(
    String label,
    int value,
    Color activeColor,
    ValueChanged<int> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 18,
          child: Text(
            label,
            style: TextStyle(
              color: activeColor,
              fontFamily: 'JetBrainsMono',
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              activeTrackColor: activeColor,
              thumbColor: activeColor,
            ),
            child: Slider(
              min: 0,
              max: 255,
              value: value.toDouble(),
              onChanged: (d) => onChanged(d.round()),
            ),
          ),
        ),
        SizedBox(
          width: 30,
          child: Text(
            '$value',
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// #10 Watch Expressions + Variable Pinning + Data/Table Inspector Panel
// ─────────────────────────────────────────────────────────────────────────────

class QudsWatchAndInspectorPanel extends StatefulWidget {
  const QudsWatchAndInspectorPanel({
    super.key,
    required this.watchRows,
    required this.scopeVariables,
    required this.pinnedVariables,
    required this.isArabic,
    required this.onAddWatch,
    required this.onRemoveWatch,
    required this.onTogglePin,
    this.onRefreshScope,
  });

  final List<QudsWatchEvalRow> watchRows;
  final Map<String, Object?> scopeVariables;
  final Set<String> pinnedVariables;
  final bool isArabic;
  final ValueChanged<String> onAddWatch;
  final ValueChanged<String> onRemoveWatch;
  final ValueChanged<String> onTogglePin;
  final VoidCallback? onRefreshScope;

  @override
  State<QudsWatchAndInspectorPanel> createState() =>
      _QudsWatchAndInspectorPanelState();
}

class _QudsWatchAndInspectorPanelState
    extends State<QudsWatchAndInspectorPanel> {
  final TextEditingController _exprCtrl = TextEditingController();
  String? _inspectedTitle;
  Object? _inspectedValue;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _exprCtrl.dispose();
    super.dispose();
  }

  void _submitWatch() {
    final expr = _exprCtrl.text.trim();
    if (expr.isEmpty) return;
    widget.onAddWatch(expr);
    _exprCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    // Auto-select first inspectable List/Map if none picked yet
    var inspectTitle = _inspectedTitle;
    var inspectVal = _inspectedValue;
    if (inspectVal == null) {
      for (final e in widget.scopeVariables.entries) {
        if (e.value is List || e.value is Map) {
          inspectTitle = e.key;
          inspectVal = e.value;
          break;
        }
      }
    }

    final sortedScopeKeys = widget.scopeVariables.keys.toList()
      ..sort((a, b) {
        final pa = widget.pinnedVariables.contains(a) ? 0 : 1;
        final pb = widget.pinnedVariables.contains(b) ? 0 : 1;
        if (pa != pb) return pa.compareTo(pb);
        return a.compareTo(b);
      });

    return Container(
      color: const Color(0xFF0C121E),
      child: Row(
        children: [
          // Left: Watch Expressions + Pinned Scope Variables
          Expanded(
            flex: 6,
            child: Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: const BoxDecoration(
                    color: Color(0xFF131B2B),
                    border:
                        Border(bottom: BorderSide(color: Color(0xFF223047))),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.visibility_rounded,
                          size: 14, color: Color(0xFFF97316)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SizedBox(
                          height: 26,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: TextField(
                              key: const Key('watch_expr_input'),
                              controller: _exprCtrl,
                              onSubmitted: (_) => _submitWatch(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11.5,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                hintText: _t(
                                  'أضف تعبير مراقبة مثل: items.length أو total * 2',
                                  'Add watch expr (e.g. items.length, total * 2)...',
                                ),
                                hintStyle: const TextStyle(
                                    color: Color(0xFF64748B), fontSize: 11),
                                filled: true,
                                fillColor: const Color(0xFF0B1120),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  borderSide: const BorderSide(
                                      color: Color(0xFF283548)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        key: const Key('btn_add_watch_expr'),
                        onPressed: _submitWatch,
                        icon: const Icon(Icons.add_rounded, size: 14),
                        label: Text(
                          _t('مراقبة', 'Watch'),
                          style: const TextStyle(fontSize: 11),
                        ),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: const Color(0xFFEA580C),
                        ),
                      ),
                      if (widget.onRefreshScope != null) ...[
                        const SizedBox(width: 5),
                        OutlinedButton.icon(
                          key: const Key('btn_refresh_watch_scope'),
                          onPressed: widget.onRefreshScope,
                          icon: const Icon(Icons.play_arrow_rounded, size: 14),
                          label: Text(
                            _t('تحديث النطاق', 'Eval Scope'),
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: const Color(0xFF34D399),
                            side: const BorderSide(color: Color(0x5534D399)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: ListView(
                      padding: const EdgeInsets.all(8),
                      children: [
                        if (widget.watchRows.isNotEmpty) ...[
                          Text(
                            'WATCH EXPRESSIONS (${widget.watchRows.length})',
                            style: const TextStyle(
                              color: Color(0xFFFB923C),
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (var i = 0; i < widget.watchRows.length; i++)
                            _buildWatchRow(widget.watchRows[i], i),
                          const SizedBox(height: 8),
                        ],
                        Text(
                          'LIVE SCOPE & PINNED (${sortedScopeKeys.length})',
                          style: const TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final k in sortedScopeKeys)
                          _buildScopeRow(k, widget.scopeVariables[k]),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Right: Data / Table Inspector for Lists & Maps
          Container(width: 1, color: const Color(0xFF223047)),
          Expanded(
            flex: 5,
            child: Container(
              key: const Key('data_inspector_pane'),
              color: const Color(0xFF0A101B),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: const BoxDecoration(
                      color: Color(0xFF131B2B),
                      border:
                          Border(bottom: BorderSide(color: Color(0xFF223047))),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.table_chart_rounded,
                            size: 14, color: Color(0xFF34D399)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            inspectTitle == null
                                ? _t('فاحص البيانات (List / Map)',
                                    'Data Inspector (List / Map)')
                                : 'Inspector: $inspectTitle',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'JetBrainsMono',
                              fontFamilyFallback: ['Cairo'],
                            ),
                          ),
                        ),
                        if (inspectVal is List)
                          _proTagChip('List(${inspectVal.length})',
                              const Color(0xFF34D399)),
                        if (inspectVal is Map)
                          _proTagChip('Map(${inspectVal.length})',
                              const Color(0xFFA78BFA)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: inspectVal == null
                        ? Center(
                            child: Text(
                              _t('اضغط "فحص" بجانب أي List أو Map لعرضها كجدول.',
                                  'Click Inspect on any List or Map variable.'),
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 11.5,
                              ),
                            ),
                          )
                        : Directionality(
                            textDirection: TextDirection.ltr,
                            child: _buildInspectorTable(inspectVal),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchRow(QudsWatchEvalRow row, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF141D2E),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: row.ok ? const Color(0x44FB923C) : const Color(0x55EF4444),
        ),
      ),
      child: Row(
        children: [
          Text(
            row.expression,
            style: const TextStyle(
              color: Color(0xFFFDBA74),
              fontFamily: 'JetBrainsMono',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Text(
            '  =  ',
            style: TextStyle(
                color: Color(0xFF64748B),
                fontFamily: 'JetBrainsMono',
                fontSize: 11),
          ),
          Expanded(
            child: Text(
              row.ok ? row.formattedValue : (row.error ?? 'error'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color:
                    row.ok ? const Color(0xFF6EE7B7) : const Color(0xFFFCA5A5),
                fontFamily: 'JetBrainsMono',
                fontSize: 11.5,
              ),
            ),
          ),
          _proTagChip(row.typeName, const Color(0xFF94A3B8)),
          if (row.isInspectable) ...[
            const SizedBox(width: 5),
            InkWell(
              key: Key('btn_inspect_watch_$index'),
              onTap: () => setState(() {
                _inspectedTitle = row.expression;
                _inspectedValue = row.value;
              }),
              child: const Icon(Icons.table_rows_rounded,
                  size: 14, color: Color(0xFF34D399)),
            ),
          ],
          const SizedBox(width: 5),
          InkWell(
            onTap: () => widget.onRemoveWatch(row.expression),
            child: const Icon(Icons.close_rounded,
                size: 13.5, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeRow(String name, Object? val) {
    final pinned = widget.pinnedVariables.contains(name);
    final inspectable = val is List || val is Map;
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
      decoration: BoxDecoration(
        color: pinned ? const Color(0xFF17253B) : const Color(0xFF111827),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: pinned ? const Color(0x6638BDF8) : const Color(0xFF1E293B),
        ),
      ),
      child: Row(
        children: [
          InkWell(
            key: Key('btn_pin_var_$name'),
            onTap: () => widget.onTogglePin(name),
            child: Icon(
              pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              size: 13,
              color: pinned ? const Color(0xFF38BDF8) : const Color(0xFF475569),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            name,
            style: const TextStyle(
              color: Color(0xFF93C5FD),
              fontFamily: 'JetBrainsMono',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Text(
            ': ',
            style: TextStyle(color: Color(0xFF64748B)),
          ),
          Expanded(
            child: Text(
              '$val',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFE2E8F0),
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
              ),
            ),
          ),
          if (inspectable)
            InkWell(
              key: Key('btn_inspect_var_$name'),
              onTap: () => setState(() {
                _inspectedTitle = name;
                _inspectedValue = val;
              }),
              child: _proTagChip('Inspect', const Color(0xFF34D399)),
            ),
        ],
      ),
    );
  }

  Widget _buildInspectorTable(Object value) {
    final rows = <(String, String, String)>[];
    if (value is List) {
      for (var i = 0; i < value.length; i++) {
        final item = value[i];
        rows.add(('[$i]', item.runtimeType.toString(), '$item'));
      }
    } else if (value is Map) {
      for (final e in value.entries) {
        rows.add(('${e.key}', e.value.runtimeType.toString(), '${e.value}'));
      }
    }
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: rows.length,
      itemBuilder: (_, i) {
        final (k, ty, v) = rows[i];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
          decoration: BoxDecoration(
            color: i.isEven ? const Color(0xFF101828) : const Color(0xFF0D1422),
            border: const Border(
              bottom: BorderSide(color: Color(0xFF1E293B), width: 0.7),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 82,
                child: Text(
                  k,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  v,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF6EE7B7),
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                ty,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontFamily: 'JetBrainsMono',
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
