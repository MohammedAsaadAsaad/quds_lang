/// AST Refactoring (Extract Function/Variable, Inline Variable) and Smart Selection dialog.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';

import 'studio_ui_helpers.dart';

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
                studioTagChip(shortcut, const Color(0xFF64748B)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
