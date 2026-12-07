/// Safe Rename / Move File dialog with live cross-file `use file:` import rewrite preview.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';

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
