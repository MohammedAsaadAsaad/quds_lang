/// Keybindings catalog, workspace layout presets, and Zen Mode studio.
library;

import 'package:flutter/material.dart';

// =============================================================================
// FEATURE 10: WORKSPACE LAYOUTS, KEYBINDINGS EDITOR & ZEN MODE
// =============================================================================

class QudsKeybindingEntry {
  const QudsKeybindingEntry(
      this.actionAr, this.actionEn, this.keys, this.group);
  final String actionAr;
  final String actionEn;
  final String keys;
  final String group;
}

const List<QudsKeybindingEntry> qudsDefaultKeybindings = [
  QudsKeybindingEntry('لوحة الأوامر الموحدة', 'Command Palette',
      'Ctrl+Shift+P / F1', 'Workbench'),
  QudsKeybindingEntry(
      'فتح ملف سريع', 'Quick Open File', 'Ctrl+P', 'Navigation'),
  QudsKeybindingEntry('الانتقال إلى سطر', 'Go to Line', 'Ctrl+G', 'Navigation'),
  QudsKeybindingEntry('معاينة التعريف والمراجع', 'Peek Definition & Refs',
      'Alt+F12', 'Intelligence'),
  QudsKeybindingEntry(
      'إعادة تسمية الرمز', 'Rename Symbol', 'F2', 'Refactoring'),
  QudsKeybindingEntry('الإجراءات السريعة واستخراج الدوال',
      'Quick Actions & Refactor', 'Ctrl+.', 'Refactoring'),
  QudsKeybindingEntry('تنظيم الاستيرادات', 'Organize Imports (use)',
      'Shift+Alt+O', 'Refactoring'),
  QudsKeybindingEntry(
      'تحديد التكرار التالي', 'Select Next Occurrence', 'Ctrl+D', 'Editing'),
  QudsKeybindingEntry(
      'تقسيم المحرر', 'Split Editor Side-by-Side', 'Ctrl+\\', 'Workbench'),
  QudsKeybindingEntry('المعاينة الحية الجانبية', 'Live Split Preview',
      'Ctrl+Shift+V', 'Preview'),
  QudsKeybindingEntry('وضع التركيز الكامل (Zen Mode)', 'Toggle Zen Mode',
      'Ctrl+Shift+Z', 'Layout'),
  QudsKeybindingEntry('إضافة / إزالة إشارة مرجعية', 'Toggle Bookmark',
      'Ctrl+Alt+K', 'Navigation'),
  QudsKeybindingEntry('التنقل للخلف / للأمام', 'Navigate Back / Forward',
      'Alt+← / Alt+→', 'Navigation'),
  QudsKeybindingEntry(
      'شاشة الإعدادات البصرية', 'Open Settings UI', 'Ctrl+,', 'Workbench'),
];

class QudsKeybindingsAndLayoutsWidget extends StatefulWidget {
  const QudsKeybindingsAndLayoutsWidget({
    super.key,
    required this.isDark,
    required this.isArabic,
    required this.onApplyLayout,
    required this.onToggleZenMode,
    required this.onClose,
  });

  final bool isDark;
  final bool isArabic;
  final void Function(String layoutId) onApplyLayout;
  final VoidCallback onToggleZenMode;
  final VoidCallback onClose;

  @override
  State<QudsKeybindingsAndLayoutsWidget> createState() =>
      _QudsKeybindingsAndLayoutsWidgetState();
}

class _QudsKeybindingsAndLayoutsWidgetState
    extends State<QudsKeybindingsAndLayoutsWidget> {
  String _query = '';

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
    final q = _query.trim().toLowerCase();
    final rows = qudsDefaultKeybindings.where((k) {
      if (q.isEmpty) return true;
      return k.actionAr.toLowerCase().contains(q) ||
          k.actionEn.toLowerCase().contains(q) ||
          k.keys.toLowerCase().contains(q);
    }).toList();

    return Container(
      key: const Key('ide_keybindings_layouts_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.keyboard_rounded,
                    size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'الاختصارات وتخطيطات العمل ووضع التركيز (Zen Mode)'
                      : 'Keybindings, Saved Layouts & Zen Mode',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const Spacer(),
                FilledButton.icon(
                  key: const Key('ide_enter_zen_btn'),
                  onPressed: widget.onToggleZenMode,
                  icon: const Icon(Icons.center_focus_strong_rounded, size: 14),
                  label: Text(
                      widget.isArabic
                          ? 'تفعيل وضع التركيز (Zen Mode)'
                          : 'Enter Zen Mode',
                      style: const TextStyle(fontSize: 11)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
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
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Text(
                  widget.isArabic
                      ? 'تخطيطات العمل الجاهزة (Workspace Layouts)'
                      : 'One-Click Workspace Layouts',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _layoutCard(
                        'standard',
                        widget.isArabic ? 'الوضع القياسي' : 'Standard VS Code',
                        Icons.code_rounded,
                        const Color(0xFF38BDF8),
                        panel,
                        border,
                        fg),
                    _layoutCard(
                        'web_api',
                        widget.isArabic ? 'وضع الويب وAPI' : 'Web & API Mode',
                        Icons.api_rounded,
                        const Color(0xFFF59E0B),
                        panel,
                        border,
                        fg),
                    _layoutCard(
                        'studio_3d',
                        widget.isArabic
                            ? 'وضع الألعاب و3D'
                            : '3D & Shader Mode',
                        Icons.view_in_ar_rounded,
                        const Color(0xFF10B981),
                        panel,
                        border,
                        fg),
                    _layoutCard(
                        'debug_focus',
                        widget.isArabic
                            ? 'وضع التصحيح والاختبار'
                            : 'Debug & Test Mode',
                        Icons.bug_report_outlined,
                        const Color(0xFFA78BFA),
                        panel,
                        border,
                        fg),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      widget.isArabic
                          ? 'اختصارات لوحة المفاتيح (${rows.length})'
                          : 'Keyboard Shortcuts (${rows.length})',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 210,
                      height: 28,
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(fontSize: 11, color: fg),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: Icon(Icons.search_rounded,
                              size: 14, color: muted),
                          hintText: widget.isArabic
                              ? 'تصفية الاختصارات...'
                              : 'Filter shortcuts...',
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 4),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(5)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final k in rows)
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: border.withValues(alpha: 0.6)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.isArabic ? k.actionAr : k.actionEn,
                            style: TextStyle(fontSize: 11.5, color: fg),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF0EA5E9).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            k.keys,
                            style: const TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF38BDF8),
                            ),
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

  Widget _layoutCard(String id, String title, IconData icon, Color color,
      Color bg, Color border, Color fg) {
    return InkWell(
      key: Key('ide_layout_preset_$id'),
      onTap: () => widget.onApplyLayout(id),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 175,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
            ),
          ],
        ),
      ),
    );
  }
}
