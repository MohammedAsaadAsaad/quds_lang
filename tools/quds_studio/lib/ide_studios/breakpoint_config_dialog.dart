/// Conditional Breakpoint, Hit Count, and Logpoint configuration dialog.
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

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
