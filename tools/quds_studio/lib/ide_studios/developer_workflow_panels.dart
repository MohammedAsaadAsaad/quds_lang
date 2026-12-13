/// Daily-driver developer workflow UI panels for Quds IDE:
///
/// - [QudsWorkspaceProblemsPanel]: Workspace-wide errors & warnings with
///   per-item Quick Fix, Fix All Safe Issues, and Organize Imports.
/// - [QudsQuickOpenDialog]: Instant fuzzy Quick Open (`Ctrl+P`) & Go to Symbol
///   (`Ctrl+T`) across the entire workspace.
/// - [QudsReferencesAndHierarchyPanel]: Cross-file Find All References
///   (`Shift+F12`) & Call Hierarchy (Incoming / Outgoing calls).
/// - [QudsCodeGeneratorDialog]: AST-powered `Alt+Insert` code generators
///   (Unit Test, `toString`, `copyWith`, `toJson/fromJson`).
/// - [QudsLocalHistoryPanel]: JetBrains-style Local History timeline with LCS
///   colored diff viewer and 1-click snapshot restore.
/// - [QudsDeveloperPowerStrip]: Inline CodeLens bar, Live Inline Ghost Values
///   (`⇒ 42`), and Watch Mode / Format-on-Save controls.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';

import 'local_history_service.dart';

Widget _badgeChip(String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

/// Workspace-wide Problems panel with per-diagnostic Quick Fix, Fix All Safe,
/// and Organize Imports actions.
class QudsWorkspaceProblemsPanel extends StatelessWidget {
  const QudsWorkspaceProblemsPanel({
    super.key,
    required this.report,
    required this.isArabic,
    required this.onJumpTo,
    required this.onApplyQuickFix,
    required this.onFixAllInFile,
    required this.onOrganizeImports,
    this.activeFile,
  });

  final QudsWorkspaceProblemReport report;
  final bool isArabic;
  final void Function(String file, int line, int column) onJumpTo;
  final void Function(String file, QudsQuickFix fix) onApplyQuickFix;
  final void Function(String file) onFixAllInFile;
  final void Function(String file) onOrganizeImports;
  final String? activeFile;

  String _t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0E131D),
      child: Column(
        children: [
          // Header strip (responsive for both desktop and narrow mobile widths)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF141B29),
              border: Border(bottom: BorderSide(color: Color(0xFF243047))),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.bug_report_rounded,
                        size: 16, color: Color(0xFF38BDF8)),
                    Text(
                      _t('مشاكل المشروع الكامل', 'Workspace Problems'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    _badgeChip(
                      '${report.totalErrors} ${_t('خطأ', 'err')}',
                      report.totalErrors > 0
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF34D399),
                    ),
                    _badgeChip(
                      '${report.totalWarnings} ${_t('تحذير', 'warn')}',
                      report.totalWarnings > 0
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF64748B),
                    ),
                  ],
                ),
                if (activeFile != null)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        key: const Key('btn_organize_imports'),
                        onPressed: () => onOrganizeImports(activeFile!),
                        icon: const Icon(Icons.sort_rounded, size: 14),
                        label: Text(
                          _t('تنظيم الاستيرادات', 'Organize Imports'),
                          style: const TextStyle(fontSize: 11),
                        ),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: const Color(0xFF1E293B),
                          foregroundColor: const Color(0xFF38BDF8),
                        ),
                      ),
                      FilledButton.icon(
                        key: const Key('btn_fix_all_safe'),
                        onPressed: () => onFixAllInFile(activeFile!),
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 14),
                        label: Text(
                          _t('إصلاح الكل', 'Fix All Safe'),
                          style: const TextStyle(fontSize: 11),
                        ),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(
            child: report.files.isEmpty
                ? Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.verified_rounded,
                            color: Color(0xFF34D399), size: 18),
                        const SizedBox(width: 8),
                        Text(
                          _t('المشروع نظيف بالكامل — 0 أخطاء و 0 تحذيرات!',
                              'Workspace clean — 0 errors, 0 warnings!'),
                          style: const TextStyle(
                            color: Color(0xFF34D399),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(10),
                    itemCount: report.files.length,
                    itemBuilder: (context, idx) {
                      final f = report.files[idx];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF121926),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF22304A)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 7),
                              decoration: const BoxDecoration(
                                color: Color(0xFF182234),
                                borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(9)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.description_outlined,
                                      size: 14, color: Color(0xFF93C5FD)),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      f.file,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                        color: Color(0xFFE2E8F0),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        fontFamily: 'JetBrainsMono',
                                      ),
                                    ),
                                  ),
                                  if (f.errorCount > 0)
                                    _badgeChip('${f.errorCount} E',
                                        const Color(0xFFEF4444)),
                                  if (f.warningCount > 0) ...[
                                    const SizedBox(width: 4),
                                    _badgeChip('${f.warningCount} W',
                                        const Color(0xFFF59E0B)),
                                  ],
                                ],
                              ),
                            ),
                            for (var j = 0; j < f.diagnostics.length; j++)
                              _buildDiagRow(f.file, f.diagnostics[j], j),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiagRow(String file, QudsEditorDiagnostic d, int index) {
    final isErr = d.severity == QudsDiagnosticSeverity.error;
    final col = isErr ? const Color(0xFFF87171) : const Color(0xFFFBBF24);
    return InkWell(
      onTap: () => onJumpTo(file, d.line, d.column),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFF1E293B))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                isErr ? Icons.error_rounded : Icons.warning_amber_rounded,
                size: 15,
                color: col,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'L${d.line}:${d.column} [${d.code}] ${d.message}',
                          style: TextStyle(
                            color: col,
                            fontSize: 11.5,
                            fontFamily: 'JetBrainsMono',
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (d.help != null && d.help!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              d.help!,
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (d.quickFixes.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        key: Key('ws_prob_fix_${file}_$index'),
                        onPressed: () =>
                            onApplyQuickFix(file, d.quickFixes.first),
                        icon: const Icon(Icons.bolt_rounded, size: 13),
                        label: Text(
                          d.quickFixes.first.title,
                          style: const TextStyle(fontSize: 10.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: const Color(0xFF38BDF8),
                          side: const BorderSide(color: Color(0x5538BDF8)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Instant Quick Open (`Ctrl+P`) and Go to Workspace Symbol (`Ctrl+T`) overlay.
class QudsQuickOpenDialog extends StatefulWidget {
  const QudsQuickOpenDialog({
    super.key,
    required this.workspace,
    required this.isArabic,
    required this.onSelectFile,
    required this.onSelectSymbol,
    this.initialSymbolsTab = false,
  });

  final QudsWorkspace workspace;
  final bool isArabic;
  final ValueChanged<String> onSelectFile;
  final ValueChanged<QudsSymbolLocation> onSelectSymbol;
  final bool initialSymbolsTab;

  @override
  State<QudsQuickOpenDialog> createState() => _QudsQuickOpenDialogState();
}

class _QudsQuickOpenDialogState extends State<QudsQuickOpenDialog> {
  late bool _symbolsMode = widget.initialSymbolsTab;
  final TextEditingController _queryCtrl = TextEditingController();

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _queryCtrl.text;
    final files = _symbolsMode
        ? const <String>[]
        : quickOpenWorkspaceFiles(widget.workspace, query);
    final symbols = _symbolsMode
        ? searchWorkspaceSymbols(widget.workspace, query)
        : const <QudsSymbolLocation>[];

    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: SizedBox(
        width: 580,
        height: 420,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              decoration: const BoxDecoration(
                color: Color(0xFF162033),
                borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ChoiceChip(
                                key: const Key('quick_open_tab_files'),
                                selected: !_symbolsMode,
                                label: Text(
                                    _t('ملفات (Ctrl+P)', 'Files (Ctrl+P)')),
                                onSelected: (_) =>
                                    setState(() => _symbolsMode = false),
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                key: const Key('quick_open_tab_symbols'),
                                selected: _symbolsMode,
                                label: Text(_t(
                                    'رموز ودوال (Ctrl+T)', 'Symbols (Ctrl+T)')),
                                onSelected: (_) =>
                                    setState(() => _symbolsMode = true),
                              ),
                            ],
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
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('quick_open_search_field'),
                    controller: _queryCtrl,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'JetBrainsMono',
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(
                        _symbolsMode ? Icons.tag_rounded : Icons.search_rounded,
                        color: const Color(0xFF38BDF8),
                        size: 18,
                      ),
                      hintText: _symbolsMode
                          ? _t('ابحث عن دالة أو صنف أو اختبار...',
                              'Jump to function, class, method, or test...')
                          : _t('اكتب اسم الملف للفتح السريع...',
                              'Type a file path to quick-open...'),
                      hintStyle: const TextStyle(color: Color(0xFF64748B)),
                      filled: true,
                      fillColor: const Color(0xFF0B1120),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF283548)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _symbolsMode
                  ? ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: symbols.length,
                      itemBuilder: (ctx, i) {
                        final s = symbols[i];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            s.kind == 'function' || s.kind == 'method'
                                ? Icons.functions_rounded
                                : s.kind == 'test'
                                    ? Icons.science_rounded
                                    : Icons.category_rounded,
                            size: 17,
                            color: s.kind == 'test'
                                ? const Color(0xFF34D399)
                                : const Color(0xFF38BDF8),
                          ),
                          title: Text(
                            s.name,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: Colors.white,
                              fontFamily: 'JetBrainsMono',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            '${s.file}:${s.line}  ·  ${s.preview}',
                            textDirection: TextDirection.ltr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Color(0xFF94A3B8), fontSize: 11),
                          ),
                          trailing: _badgeChip(s.kind, const Color(0xFF818CF8)),
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onSelectSymbol(s);
                          },
                        );
                      },
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: files.length,
                      itemBuilder: (ctx, i) {
                        final path = files[i];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.insert_drive_file_outlined,
                              size: 17, color: Color(0xFF38BDF8)),
                          title: Text(
                            path,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: Colors.white,
                              fontFamily: 'JetBrainsMono',
                              fontSize: 12.5,
                            ),
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onSelectFile(path);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cross-file Find All References & Call Hierarchy panel (`Shift+F12`).
class QudsReferencesAndHierarchyPanel extends StatefulWidget {
  const QudsReferencesAndHierarchyPanel({
    super.key,
    required this.symbolName,
    required this.references,
    required this.hierarchy,
    required this.isArabic,
    required this.onJumpTo,
  });

  final String symbolName;
  final List<QudsSymbolLocation> references;
  final QudsCallHierarchy hierarchy;
  final bool isArabic;
  final void Function(String file, int line, int column) onJumpTo;

  @override
  State<QudsReferencesAndHierarchyPanel> createState() =>
      _QudsReferencesAndHierarchyPanelState();
}

class _QudsReferencesAndHierarchyPanelState
    extends State<QudsReferencesAndHierarchyPanel> {
  int _tab = 0; // 0: References, 1: Incoming Calls, 2: Outgoing Calls

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0E131D),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF141B29),
              border: Border(bottom: BorderSide(color: Color(0xFF243047))),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.account_tree_rounded,
                        size: 16, color: Color(0xFFA78BFA)),
                    const SizedBox(width: 8),
                    Text(
                      '${_t('الاستخدامات وشجرة الاستدعاء:', 'References & Call Hierarchy:')} ${widget.symbolName}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _tabPill(
                        0,
                        '${_t('المراجع', 'Refs')} (${widget.references.length})',
                        const Color(0xFF38BDF8)),
                    const SizedBox(width: 6),
                    _tabPill(
                        1,
                        '${_t('المستدعون', 'Incoming')} (${widget.hierarchy.incomingCalls.length})',
                        const Color(0xFF34D399)),
                    const SizedBox(width: 6),
                    _tabPill(
                        2,
                        '${_t('تستدعي', 'Outgoing')} (${widget.hierarchy.outgoingCalls.length})',
                        const Color(0xFFF59E0B)),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? ListView.builder(
                    padding: const EdgeInsets.all(10),
                    itemCount: widget.references.length,
                    itemBuilder: (ctx, i) {
                      final r = widget.references[i];
                      return _locTile(
                        icon: Icons.my_location_rounded,
                        color: const Color(0xFF38BDF8),
                        title: '${r.file}:${r.line}:${r.column}',
                        subtitle: r.preview,
                        onTap: () => widget.onJumpTo(r.file, r.line, r.column),
                      );
                    },
                  )
                : _tab == 1
                    ? ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: widget.hierarchy.incomingCalls.length,
                        itemBuilder: (ctx, i) {
                          final c = widget.hierarchy.incomingCalls[i];
                          return _locTile(
                            icon: Icons.call_received_rounded,
                            color: const Color(0xFF34D399),
                            title: '${c.callerOrCallee}  (${c.file}:${c.line})',
                            subtitle: c.preview,
                            onTap: () =>
                                widget.onJumpTo(c.file, c.line, c.column),
                          );
                        },
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: widget.hierarchy.outgoingCalls.length,
                        itemBuilder: (ctx, i) {
                          final c = widget.hierarchy.outgoingCalls[i];
                          return _locTile(
                            icon: Icons.call_made_rounded,
                            color: const Color(0xFFF59E0B),
                            title:
                                '→ ${c.callerOrCallee}  (${c.file}:${c.line})',
                            subtitle: c.preview,
                            onTap: () =>
                                widget.onJumpTo(c.file, c.line, c.column),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _tabPill(int idx, String label, Color accent) {
    final active = _tab == idx;
    return InkWell(
      onTap: () => setState(() => _tab = idx),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color:
              active ? accent.withValues(alpha: 0.22) : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? accent : const Color(0xFF334155),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? accent : const Color(0xFF94A3B8),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _locTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF131B2A),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF22304A)),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Inserts a generated class method snippet inside the matching `class <name>:`
/// body with proper 2-space indentation. Falls back to appending if the class
/// header cannot be located.
String insertGeneratedQudsSnippet(
  String source,
  String snippet, {
  String? targetClassName,
}) {
  final cleanSnippet = snippet.trimRight();
  if (targetClassName == null || targetClassName.isEmpty) {
    return source.endsWith('\n')
        ? '$source\n$cleanSnippet\n'
        : '$source\n\n$cleanSnippet\n';
  }
  final lines = source.split('\n');
  final classHeader =
      RegExp('^class\\s+${RegExp.escape(targetClassName)}\\b.*:\\s*\$');
  var startIdx = -1;
  for (var i = 0; i < lines.length; i++) {
    if (classHeader.hasMatch(lines[i].trimRight())) {
      startIdx = i;
      break;
    }
  }
  if (startIdx < 0) {
    return source.endsWith('\n')
        ? '$source\n$cleanSnippet\n'
        : '$source\n\n$cleanSnippet\n';
  }
  var insertAt = startIdx + 1;
  while (insertAt < lines.length) {
    final line = lines[insertAt];
    if (line.trim().isEmpty) {
      // Peek ahead to see if another indented member follows.
      var nextNonEmpty = insertAt + 1;
      while (
          nextNonEmpty < lines.length && lines[nextNonEmpty].trim().isEmpty) {
        nextNonEmpty++;
      }
      if (nextNonEmpty < lines.length &&
          (lines[nextNonEmpty].startsWith('  ') ||
              lines[nextNonEmpty].startsWith('\t'))) {
        insertAt = nextNonEmpty;
        continue;
      }
      break;
    }
    if (line.startsWith('  ') || line.startsWith('\t')) {
      insertAt++;
      continue;
    }
    break;
  }
  final indented = cleanSnippet
      .split('\n')
      .map((l) => l.trim().isEmpty ? '' : (l.startsWith('  ') ? l : '  $l'))
      .toList();
  lines.insertAll(insertAt, indented);
  return lines.join('\n');
}

/// Context-aware AST Code Generator modal (`Alt+Insert`).
class QudsCodeGeneratorDialog extends StatefulWidget {
  const QudsCodeGeneratorDialog({
    super.key,
    required this.source,
    required this.isArabic,
    required this.onInsertSnippet,
    this.onReplaceSource,
  });

  final String source;
  final bool isArabic;
  final ValueChanged<String> onInsertSnippet;
  final ValueChanged<String>? onReplaceSource;

  @override
  State<QudsCodeGeneratorDialog> createState() =>
      _QudsCodeGeneratorDialogState();
}

class _QudsCodeGeneratorDialogState extends State<QudsCodeGeneratorDialog> {
  late final List<
          ({String title, String category, String code, String? className})>
      _options = _buildOptions();
  int _selected = 0;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  List<({String title, String category, String code, String? className})>
      _buildOptions() {
    final out =
        <({String title, String category, String code, String? className})>[];
    final engine = QudsEditorEngine();
    final symbols = engine.analyze(widget.source).symbols;
    for (final s in symbols) {
      if (s.kind == 'function') {
        final testCode = generateUnitTestForFunction(widget.source, s.name);
        if (testCode != null) {
          out.add((
            title: _t('توليد اختبار وحدة لـ ${s.name}()',
                'Generate Unit Test for ${s.name}()'),
            category: 'test',
            code: testCode,
            className: null,
          ));
        }
      } else if (s.kind == 'class') {
        for (final kind in const ['toString', 'copyWith', 'json']) {
          final snippet = generateClassBoilerplate(
            widget.source,
            s.name,
            kind: kind,
          );
          if (snippet != null) {
            out.add((
              title: _t('توليد $kind لصنف ${s.name}',
                  'Generate $kind() for class ${s.name}'),
              category: 'class',
              code: snippet,
              className: s.name,
            ));
          }
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final current = _options.isEmpty
        ? null
        : _options[_selected.clamp(0, _options.length - 1)];
    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: SizedBox(
        width: 720,
        height: 440,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF162033),
                borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded,
                      color: Color(0xFF38BDF8), size: 18),
                  const SizedBox(width: 8),
                  Text(
                    _t('مولّدات الكود السياقية (Alt+Insert)',
                        'Smart Code Generators (Alt+Insert)'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _options.isEmpty
                  ? Center(
                      child: Text(
                        _t('عرّف دالة أو صنفاً في الملف لتوليد اختبارات و boilerplate تلقائياً.',
                            'Declare a function or class to generate tests and boilerplate.'),
                        style: const TextStyle(color: Color(0xFF94A3B8)),
                      ),
                    )
                  : Row(
                      children: [
                        SizedBox(
                          width: 280,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(8),
                            itemCount: _options.length,
                            itemBuilder: (ctx, i) {
                              final item = _options[i];
                              final sel = i == _selected;
                              return ListTile(
                                dense: true,
                                selected: sel,
                                selectedTileColor: const Color(0xFF1E293B),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8)),
                                leading: Icon(
                                  item.category == 'test'
                                      ? Icons.science_rounded
                                      : Icons.code_rounded,
                                  size: 16,
                                  color: item.category == 'test'
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFF38BDF8),
                                ),
                                title: Text(
                                  item.title,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12),
                                ),
                                onTap: () => setState(() => _selected = i),
                              );
                            },
                          ),
                        ),
                        const VerticalDivider(
                            width: 1, color: Color(0xFF243047)),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  _t('معاينة الكود المولّد',
                                      'Generated Code Preview'),
                                  style: const TextStyle(
                                    color: Color(0xFF94A3B8),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0A0F1A),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                            color: const Color(0xFF243047)),
                                      ),
                                      child: SingleChildScrollView(
                                        child: SelectableText(
                                          current!.code,
                                          textDirection: TextDirection.ltr,
                                          style: const TextStyle(
                                            color: Color(0xFFE2E8F0),
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: 12,
                                            height: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton.icon(
                                    key: const Key('btn_codegen_insert'),
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      if (widget.onReplaceSource != null) {
                                        final updated =
                                            insertGeneratedQudsSnippet(
                                          widget.source,
                                          current.code,
                                          targetClassName: current.className,
                                        );
                                        widget.onReplaceSource!(updated);
                                      } else {
                                        widget.onInsertSnippet(current.code);
                                      }
                                    },
                                    icon:
                                        const Icon(Icons.add_rounded, size: 16),
                                    label: Text(_t('إدراج في المحرر',
                                        'Insert into Editor')),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// JetBrains-style Local History & Time-Travel Diff viewer panel.
class QudsLocalHistoryPanel extends StatefulWidget {
  const QudsLocalHistoryPanel({
    super.key,
    required this.filePath,
    required this.currentContent,
    required this.snapshots,
    required this.isArabic,
    required this.onRestoreSnapshot,
  });

  final String filePath;
  final String currentContent;
  final List<QudsHistorySnapshot> snapshots;
  final bool isArabic;
  final ValueChanged<QudsHistorySnapshot> onRestoreSnapshot;

  @override
  State<QudsLocalHistoryPanel> createState() => _QudsLocalHistoryPanelState();
}

class _QudsLocalHistoryPanelState extends State<QudsLocalHistoryPanel> {
  late int _selected = widget.snapshots.length > 1 ? 1 : 0;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  String _fmtTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';

  @override
  void didUpdateWidget(covariant QudsLocalHistoryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.snapshots.length != oldWidget.snapshots.length &&
        widget.snapshots.length > 1 &&
        _selected == 0) {
      _selected = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.snapshots.isEmpty
        ? null
        : widget.snapshots[_selected.clamp(0, widget.snapshots.length - 1)];
    final fullDiff = snap == null
        ? const <QudsHistoryDiffLine>[]
        : QudsLocalHistoryStore.computeDiff(
            snap.content, widget.currentContent);
    // Prioritize hunks around changed lines so colored + / - diffs are
    // immediately visible without scrolling through unchanged headers.
    final changedIndices = <int>[];
    for (var i = 0; i < fullDiff.length; i++) {
      if (fullDiff[i].kind != QudsDiffLineKind.unchanged) {
        changedIndices.add(i);
      }
    }
    final List<QudsHistoryDiffLine> diff;
    if (changedIndices.isEmpty) {
      diff = fullDiff;
    } else {
      final keep = <int>{};
      for (final idx in changedIndices) {
        for (var k = idx - 2; k <= idx + 2; k++) {
          if (k >= 0 && k < fullDiff.length) keep.add(k);
        }
      }
      final sorted = keep.toList()..sort();
      diff = [for (final k in sorted) fullDiff[k]];
    }

    return Container(
      color: const Color(0xFF0E131D),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF141B29),
              border: Border(bottom: BorderSide(color: Color(0xFF243047))),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.history_rounded,
                        size: 16, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    Text(
                      '${_t('السجل المحلي', 'Local History')} · ${widget.filePath}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _badgeChip(
                      '${widget.snapshots.length} ${_t('لقطة', 'snapshots')}',
                      const Color(0xFF818CF8),
                    ),
                  ],
                ),
                if (snap != null)
                  FilledButton.icon(
                    key: const Key('btn_restore_history_snapshot'),
                    onPressed: () => widget.onRestoreSnapshot(snap),
                    icon: const Icon(Icons.restore_rounded, size: 15),
                    label: Text(
                      _t('استعادة هذه النسخة', 'Restore Snapshot'),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFF0EA5E9),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: snap == null
                ? Center(
                    child: Text(
                      _t('لا توجد لقطات محفوظة بعد لهذا الملف.',
                          'No local history snapshots recorded yet.'),
                      style: const TextStyle(color: Color(0xFF94A3B8)),
                    ),
                  )
                : Row(
                    children: [
                      SizedBox(
                        width: 240,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: widget.snapshots.length,
                          itemBuilder: (ctx, i) {
                            final item = widget.snapshots[i];
                            final sel = i == _selected;
                            return InkWell(
                              onTap: () => setState(() => _selected = i),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 5),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: sel
                                      ? const Color(0xFF1D2C44)
                                      : const Color(0xFF121926),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: sel
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF22304A),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.label,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          _fmtTime(item.timestamp),
                                          style: const TextStyle(
                                            color: Color(0xFF94A3B8),
                                            fontSize: 10,
                                            fontFamily: 'JetBrainsMono',
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${item.lineCount} ${_t('سطر', 'lines')}',
                                      style: const TextStyle(
                                        color: Color(0xFF64748B),
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const VerticalDivider(width: 1, color: Color(0xFF243047)),
                      Expanded(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(8),
                            itemCount: diff.length,
                            itemBuilder: (ctx, i) {
                              final line = diff[i];
                              final bg = switch (line.kind) {
                                QudsDiffLineKind.added =>
                                  const Color(0x2810B981),
                                QudsDiffLineKind.removed =>
                                  const Color(0x28EF4444),
                                QudsDiffLineKind.unchanged =>
                                  Colors.transparent,
                              };
                              final prefix = switch (line.kind) {
                                QudsDiffLineKind.added => '+',
                                QudsDiffLineKind.removed => '-',
                                QudsDiffLineKind.unchanged => ' ',
                              };
                              final fg = switch (line.kind) {
                                QudsDiffLineKind.added =>
                                  const Color(0xFF34D399),
                                QudsDiffLineKind.removed =>
                                  const Color(0xFFF87171),
                                QudsDiffLineKind.unchanged =>
                                  const Color(0xFFCBD5E1),
                              };
                              return Container(
                                color: bg,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                child: Text(
                                  '$prefix ${line.text}',
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    color: fg,
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11.5,
                                  ),
                                ),
                              );
                            },
                          ),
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

/// Minimal single-row bar above the code editor:
/// - Quiet inline CodeLens chips (`L3 Product 1 refs`, `L15 main ▶ Run`)
/// - ONE compact Quick Settings & Tools button (`btn_editor_quick_settings`)
///   housing Watch Mode (in-editor live ghost values), Format/Organize on Save,
///   Quick Open, Code Generators, Local History, and editor actions.
class QudsDeveloperPowerStrip extends StatelessWidget {
  const QudsDeveloperPowerStrip({
    super.key,
    required this.codeLenses,
    required this.ghostValues,
    required this.watchModeEnabled,
    required this.formatOnSave,
    required this.organizeOnSave,
    required this.isArabic,
    required this.onToggleWatchMode,
    required this.onToggleFormatOnSave,
    required this.onToggleOrganizeOnSave,
    required this.onRunLens,
    required this.onInspectRefs,
    required this.onOpenQuickOpen,
    required this.onOpenCodeGen,
    required this.onOpenHistory,
    this.onFind,
    this.onFormat,
    this.onHover,
    this.onPeek,
    this.onBookmark,
    this.onToggleZen,
    this.isDebugging = false,
    this.coveragePercent,
    this.testPassedCount = 0,
    this.testFailedCount = 0,
    this.heatTotalMicros,
    this.heatOverlayActive = false,
    this.onRunTestsAndCoverage,
    this.onTogglePerformanceHeat,
    this.onOpenRefactor,
    this.onOpenSafeRename,
    this.onConfigureBreakpointAtLine,
  });

  final List<QudsCodeLens> codeLenses;
  final List<QudsInlineGhostValue> ghostValues;
  final bool watchModeEnabled;
  final bool formatOnSave;
  final bool organizeOnSave;
  final bool isArabic;
  final VoidCallback onToggleWatchMode;
  final VoidCallback onToggleFormatOnSave;
  final VoidCallback onToggleOrganizeOnSave;
  final ValueChanged<QudsCodeLens> onRunLens;
  final ValueChanged<String> onInspectRefs;
  final VoidCallback onOpenQuickOpen;
  final VoidCallback onOpenCodeGen;
  final VoidCallback onOpenHistory;
  final VoidCallback? onFind;
  final VoidCallback? onFormat;
  final VoidCallback? onHover;
  final VoidCallback? onPeek;
  final VoidCallback? onBookmark;
  final VoidCallback? onToggleZen;
  final bool isDebugging;
  final double? coveragePercent;
  final int testPassedCount;
  final int testFailedCount;
  final int? heatTotalMicros;
  final bool heatOverlayActive;
  final VoidCallback? onRunTestsAndCoverage;
  final VoidCallback? onTogglePerformanceHeat;
  final VoidCallback? onOpenRefactor;
  final VoidCallback? onOpenSafeRename;
  final VoidCallback? onConfigureBreakpointAtLine;

  String _t(String ar, String en) => isArabic ? ar : en;

  String _formatHeatTotal(int micros) {
    if (micros >= 1000) {
      return '${(micros / 1000.0).toStringAsFixed(1)}ms';
    }
    return '$microsµs';
  }

  @override
  Widget build(BuildContext context) {
    final covPct = coveragePercent;
    final covColor = covPct == null
        ? const Color(0xFF34D399)
        : (testFailedCount > 0 || covPct < 50.0
            ? const Color(0xFFF87171)
            : (covPct < 80.0
                ? const Color(0xFFFBBF24)
                : const Color(0xFF34D399)));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: isDebugging ? const Color(0xFF261409) : const Color(0xFF101827),
        border: Border(
          bottom: BorderSide(
            color:
                isDebugging ? const Color(0xFF9A3412) : const Color(0xFF1E293B),
          ),
        ),
      ),
      child: Row(
        children: [
          // Quiet CodeLens strip + active Coverage/Heat/Live status pills
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (codeLenses.isNotEmpty) ...[
                      for (final lens in codeLenses.take(6))
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF151E30),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: const Color(0xFF23304A)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'L${lens.line} ${lens.symbolName}',
                                style: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (lens.canRun) ...[
                                const SizedBox(width: 5),
                                InkWell(
                                  onTap: () => onRunLens(lens),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.play_arrow_rounded,
                                          size: 12, color: Color(0xFF34D399)),
                                      SizedBox(width: 1),
                                      Text(
                                        'Run',
                                        style: TextStyle(
                                          color: Color(0xFF34D399),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (lens.kind != 'test') ...[
                                const SizedBox(width: 5),
                                InkWell(
                                  onTap: () => onInspectRefs(lens.symbolName),
                                  child: Text(
                                    '${lens.referenceCount} refs',
                                    style: const TextStyle(
                                      color: Color(0xFF38BDF8),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                    if (covPct != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          key: const Key('pill_coverage_status'),
                          onTap: onRunTestsAndCoverage,
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6.5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: covColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                  color: covColor.withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_outlined,
                                    size: 11, color: covColor),
                                const SizedBox(width: 3),
                                Text(
                                  'Cov ${covPct.round()}% · $testPassedCount✓${testFailedCount > 0 ? ' $testFailedCount✗' : ''}',
                                  style: TextStyle(
                                    color: covColor,
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (heatOverlayActive && heatTotalMicros != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          key: const Key('pill_heat_status'),
                          onTap: onTogglePerformanceHeat,
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6.5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0x28F97316),
                              borderRadius: BorderRadius.circular(5),
                              border:
                                  Border.all(color: const Color(0x88F97316)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.local_fire_department_rounded,
                                    size: 11.5, color: Color(0xFFFB923C)),
                                const SizedBox(width: 3),
                                Text(
                                  'Heat ${_formatHeatTotal(heatTotalMicros!)}',
                                  style: const TextStyle(
                                    color: Color(0xFFFDBA74),
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (watchModeEnabled && ghostValues.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0x1810B981),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: const Color(0x4010B981)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.bolt_rounded,
                                size: 11, color: Color(0xFF34D399)),
                            const SizedBox(width: 3),
                            Text(
                              'Live (${ghostValues.length})',
                              style: const TextStyle(
                                color: Color(0xFF6EE7B7),
                                fontFamily: 'JetBrainsMono',
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Single Quick Settings & Tools button replacing all cluttered buttons
          PopupMenuButton<String>(
            key: const Key('btn_editor_quick_settings'),
            tooltip: _t('إعدادات وأدوات المحرر السريعة',
                'Quick Editor Settings & Tools'),
            color: const Color(0xFF141C2B),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: Color(0xFF283548)),
            ),
            onSelected: (value) {
              switch (value) {
                case 'watch':
                  onToggleWatchMode();
                case 'format_save':
                  onToggleFormatOnSave();
                case 'organize_save':
                  onToggleOrganizeOnSave();
                case 'tests_coverage':
                  onRunTestsAndCoverage?.call();
                case 'profile_heat':
                  onTogglePerformanceHeat?.call();
                case 'refactor':
                  onOpenRefactor?.call();
                case 'safe_rename':
                  onOpenSafeRename?.call();
                case 'bp_config':
                  onConfigureBreakpointAtLine?.call();
                case 'quick_open':
                  onOpenQuickOpen();
                case 'codegen':
                  onOpenCodeGen();
                case 'history':
                  onOpenHistory();
                case 'find':
                  onFind?.call();
                case 'format':
                  onFormat?.call();
                case 'hover':
                  onHover?.call();
                case 'peek':
                  onPeek?.call();
                case 'bookmark':
                  onBookmark?.call();
                case 'zen':
                  onToggleZen?.call();
              }
            },
            itemBuilder: (ctx) => [
              _toggleMenuItem(
                key: const Key('btn_watch_mode_toggle'),
                value: 'watch',
                icon: Icons.visibility_rounded,
                label: _t('مراقبة حيّة (القيم داخل المحرر)',
                    'Watch Mode (Inline Values)'),
                active: watchModeEnabled,
                color: const Color(0xFF34D399),
              ),
              _toggleMenuItem(
                key: const Key('btn_format_on_save_toggle'),
                value: 'format_save',
                icon: Icons.auto_fix_normal_rounded,
                label: _t('تنسيق تلقائي عند الحفظ', 'Format on Save'),
                active: formatOnSave,
                color: const Color(0xFF38BDF8),
              ),
              _toggleMenuItem(
                key: const Key('btn_organize_on_save_toggle'),
                value: 'organize_save',
                icon: Icons.sort_rounded,
                label: _t('تنظيم الاستيرادات عند الحفظ', 'Organize on Save'),
                active: organizeOnSave,
                color: const Color(0xFFA78BFA),
              ),
              if (onTogglePerformanceHeat != null)
                _toggleMenuItem(
                  key: const Key('btn_profile_heat'),
                  value: 'profile_heat',
                  icon: Icons.local_fire_department_rounded,
                  label: _t('خريطة حرارة الأداء (Profile File)',
                      'Performance Heat Overlay'),
                  active: heatOverlayActive,
                  color: const Color(0xFFF97316),
                ),
              const PopupMenuDivider(height: 8),
              if (onRunTestsAndCoverage != null)
                _actionMenuItem(
                  key: const Key('btn_run_tests_coverage'),
                  value: 'tests_coverage',
                  icon: Icons.science_rounded,
                  label:
                      _t('تشغيل الاختبارات والتغطية', 'Run Tests & Coverage'),
                  shortcut: 'Cov',
                ),
              if (onOpenRefactor != null)
                _actionMenuItem(
                  key: const Key('btn_open_refactor'),
                  value: 'refactor',
                  icon: Icons.auto_fix_high_rounded,
                  label: _t('إعادة الهيكلة الذكية (AST Refactor)',
                      'AST Refactor & Smart Select'),
                  shortcut: 'Ctrl+Alt+M',
                ),
              if (onOpenSafeRename != null)
                _actionMenuItem(
                  key: const Key('btn_open_safe_rename'),
                  value: 'safe_rename',
                  icon: Icons.drive_file_move_rounded,
                  label: _t(
                      'نقل/إعادة تسمية الملف بأمان', 'Safe Rename / Move File'),
                  shortcut: 'Move',
                ),
              if (onConfigureBreakpointAtLine != null)
                _actionMenuItem(
                  key: const Key('btn_configure_bp_at_line'),
                  value: 'bp_config',
                  icon: Icons.diamond_outlined,
                  label: _t('نقطة توقف شرطية / Logpoint',
                      'Conditional Breakpoint / Logpoint'),
                  shortcut: 'BP',
                ),
              _actionMenuItem(
                key: const Key('btn_power_quick_open'),
                value: 'quick_open',
                icon: Icons.search_rounded,
                label: _t('فتح سريع للملفات والرموز', 'Quick Open & Symbols'),
                shortcut: 'Ctrl+P',
              ),
              _actionMenuItem(
                key: const Key('btn_power_codegen'),
                value: 'codegen',
                icon: Icons.auto_awesome_rounded,
                label: _t('مولّدات الكود السياقية', 'Code Generators'),
                shortcut: 'Alt+Ins',
              ),
              _actionMenuItem(
                key: const Key('btn_power_history'),
                value: 'history',
                icon: Icons.history_rounded,
                label: _t('السجل المحلي والفروقات', 'Local History & Diff'),
                shortcut: 'Ctrl+Alt+H',
              ),
              if (onFind != null ||
                  onFormat != null ||
                  onPeek != null ||
                  onBookmark != null ||
                  onToggleZen != null) ...[
                const PopupMenuDivider(height: 8),
                if (onFind != null)
                  _actionMenuItem(
                    key: const Key('ide_ed_find_btn'),
                    value: 'find',
                    icon: Icons.find_in_page_outlined,
                    label: _t('بحث واستبدال في الملف', 'Find & Replace'),
                    shortcut: 'Ctrl+F',
                  ),
                if (onFormat != null)
                  _actionMenuItem(
                    key: const Key('ide_ed_format_btn'),
                    value: 'format',
                    icon: Icons.auto_fix_high_rounded,
                    label: _t('تنسيق المستند', 'Format Document'),
                    shortcut: 'Shift+Alt+F',
                  ),
                if (onPeek != null)
                  _actionMenuItem(
                    key: const Key('ide_ed_peek_btn'),
                    value: 'peek',
                    icon: Icons.saved_search_rounded,
                    label: _t('معاينة التعريف', 'Peek Definition'),
                    shortcut: 'Alt+F12',
                  ),
                if (onHover != null)
                  _actionMenuItem(
                    key: const Key('ide_ed_hover_btn'),
                    value: 'hover',
                    icon: Icons.info_outline_rounded,
                    label: _t('توثيق الرمز عند المؤشر', 'Show Hover Docs'),
                    shortcut: 'Ctrl+K',
                  ),
                if (onBookmark != null)
                  _actionMenuItem(
                    key: const Key('ide_ed_bookmark_btn'),
                    value: 'bookmark',
                    icon: Icons.bookmark_add_outlined,
                    label: _t('إشارة مرجعية للسطر', 'Toggle Bookmark'),
                    shortcut: 'Ctrl+Alt+K',
                  ),
                if (onToggleZen != null)
                  _actionMenuItem(
                    key: const Key('ide_ed_zen_btn'),
                    value: 'zen',
                    icon: Icons.center_focus_strong_rounded,
                    label: _t('وضع التركيز (Zen Mode)', 'Toggle Zen Mode'),
                    shortcut: 'Ctrl+Alt+Z',
                  ),
              ],
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: (watchModeEnabled || heatOverlayActive)
                    ? const Color(0xFF132A24)
                    : const Color(0xFF172133),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: heatOverlayActive
                      ? const Color(0x88F97316)
                      : (watchModeEnabled
                          ? const Color(0x6634D399)
                          : const Color(0xFF283752)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 13,
                    color: heatOverlayActive
                        ? const Color(0xFFFB923C)
                        : (watchModeEnabled
                            ? const Color(0xFF34D399)
                            : const Color(0xFF94A3B8)),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _t('إعدادات سريعة', 'Quick Settings'),
                    style: TextStyle(
                      color: heatOverlayActive
                          ? const Color(0xFFFDBA74)
                          : (watchModeEnabled
                              ? const Color(0xFF6EE7B7)
                              : const Color(0xFFCBD5E1)),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (watchModeEnabled || heatOverlayActive) ...[
                    const SizedBox(width: 4),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: heatOverlayActive
                            ? const Color(0xFFF97316)
                            : const Color(0xFF34D399),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  const SizedBox(width: 2),
                  const Icon(Icons.keyboard_arrow_down_rounded,
                      size: 13, color: Color(0xFF94A3B8)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _toggleMenuItem({
    required Key key,
    required String value,
    required IconData icon,
    required String label,
    required bool active,
    required Color color,
  }) {
    return PopupMenuItem<String>(
      key: key,
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 15, color: active ? color : const Color(0xFF64748B)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 12),
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            active ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 15,
            color: active ? color : const Color(0xFF475569),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _actionMenuItem({
    required Key key,
    required String value,
    required IconData icon,
    required String label,
    required String shortcut,
  }) {
    return PopupMenuItem<String>(
      key: key,
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 15, color: const Color(0xFF38BDF8)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 12),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            shortcut,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontFamily: 'JetBrainsMono',
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive OUTPUT / Stack Trace terminal panel with live search,
/// quick filter chips (`All` / `Errors` / `File Links`), copy/clear controls,
/// and clickable `file.quds:line[:col]` hyperlinks that jump straight into
/// the editor at the target line & column.
class QudsInteractiveOutputPanel extends StatefulWidget {
  const QudsInteractiveOutputPanel({
    super.key,
    required this.lines,
    required this.knownFiles,
    required this.isArabic,
    required this.onJumpToFileLine,
    required this.onClear,
    this.accentColor = const Color(0xFF38BDF8),
  });

  final List<String> lines;
  final Iterable<String> knownFiles;
  final bool isArabic;
  final void Function(String file, int line, int column) onJumpToFileLine;
  final VoidCallback onClear;
  final Color accentColor;

  @override
  State<QudsInteractiveOutputPanel> createState() =>
      _QudsInteractiveOutputPanelState();
}

enum _OutputFilterMode { all, errors, links }

class _QudsInteractiveOutputPanelState
    extends State<QudsInteractiveOutputPanel> {
  final TextEditingController _searchCtrl = TextEditingController();
  _OutputFilterMode _filterMode = _OutputFilterMode.all;
  bool _copiedFlash = false;

  String _t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isErrorLine(String line) {
    final low = line.toLowerCase();
    return low.contains('error') ||
        low.contains('exception') ||
        low.contains('fail') ||
        line.contains('✗') ||
        line.contains('❌') ||
        line.contains('خطأ');
  }

  bool _isWarningLine(String line) {
    final low = line.toLowerCase();
    return low.contains('warn') || line.contains('⚠') || line.contains('تحذير');
  }

  bool _isSuccessLine(String line) {
    final low = line.toLowerCase();
    return low.contains('passed') ||
        low.contains('ok') ||
        line.contains('✓') ||
        line.contains('✅');
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final known = widget.knownFiles.toList(growable: false);
    final entries = <(int, String, List<QudsTerminalLinkMatch>)>[];
    for (var i = 0; i < widget.lines.length; i++) {
      final line = widget.lines[i];
      final links = extractTerminalFileLinks(line, knownFiles: known);
      if (_filterMode == _OutputFilterMode.errors && !_isErrorLine(line)) {
        continue;
      }
      if (_filterMode == _OutputFilterMode.links && links.isEmpty) {
        continue;
      }
      if (q.isNotEmpty && !line.toLowerCase().contains(q)) {
        continue;
      }
      entries.add((i, line, links));
    }

    return Container(
      color: const Color(0xFF0C121E),
      child: Column(
        children: [
          // Compact search & filter toolbar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: const BoxDecoration(
              color: Color(0xFF131B2B),
              border: Border(bottom: BorderSide(color: Color(0xFF223047))),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 210,
                  height: 26,
                  child: TextField(
                    key: const Key('output_search_input'),
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11.5,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      prefixIcon: const Icon(Icons.search_rounded,
                          size: 14, color: Color(0xFF64748B)),
                      prefixIconConstraints:
                          const BoxConstraints(minWidth: 26, minHeight: 24),
                      suffixIcon: q.isNotEmpty
                          ? InkWell(
                              onTap: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                              child: const Icon(Icons.close_rounded,
                                  size: 13, color: Color(0xFF94A3B8)),
                            )
                          : null,
                      suffixIconConstraints:
                          const BoxConstraints(minWidth: 24, minHeight: 24),
                      hintText: _t('تصفية المخرجات والروابط...',
                          'Filter output & stack traces...'),
                      hintStyle: const TextStyle(
                          color: Color(0xFF64748B), fontSize: 11),
                      filled: true,
                      fillColor: const Color(0xFF0B1120),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(color: Color(0xFF283548)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(color: Color(0xFF283548)),
                      ),
                    ),
                  ),
                ),
                _filterChip(
                  key: const Key('output_filter_all'),
                  label: _t('الكل', 'All'),
                  selected: _filterMode == _OutputFilterMode.all,
                  color: widget.accentColor,
                  onTap: () =>
                      setState(() => _filterMode = _OutputFilterMode.all),
                ),
                _filterChip(
                  key: const Key('output_filter_errors'),
                  label: _t('أخطاء', 'Errors'),
                  selected: _filterMode == _OutputFilterMode.errors,
                  color: const Color(0xFFF87171),
                  onTap: () =>
                      setState(() => _filterMode = _OutputFilterMode.errors),
                ),
                _filterChip(
                  key: const Key('output_filter_links'),
                  label: _t('روابط ملفات', 'File Links'),
                  selected: _filterMode == _OutputFilterMode.links,
                  color: const Color(0xFF38BDF8),
                  onTap: () =>
                      setState(() => _filterMode = _OutputFilterMode.links),
                ),
                _badgeChip(
                  '${entries.length}/${widget.lines.length}',
                  const Color(0xFF94A3B8),
                ),
                Tooltip(
                  message: _t('نسخ المخرجات', 'Copy Output'),
                  child: InkWell(
                    key: const Key('output_copy_btn'),
                    onTap: () {
                      final joined = entries.map((e) => e.$2).join('\n');
                      Clipboard.setData(ClipboardData(text: joined));
                      setState(() => _copiedFlash = true);
                      Future<void>.delayed(const Duration(milliseconds: 900),
                          () {
                        if (mounted) setState(() => _copiedFlash = false);
                      });
                    },
                    borderRadius: BorderRadius.circular(5),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        _copiedFlash ? Icons.check_rounded : Icons.copy_rounded,
                        size: 14,
                        color: _copiedFlash
                            ? const Color(0xFF34D399)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: _t('مسح المخرجات', 'Clear Output'),
                  child: InkWell(
                    key: const Key('output_clear_btn'),
                    onTap: widget.onClear,
                    borderRadius: BorderRadius.circular(5),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 14.5,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Scrollable output lines with clickable file:line links
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      widget.lines.isEmpty
                          ? _t('اضغط تشغيل لعرض المخرجات وروابط الأخطاء.',
                              'Run project or tests to see output & clickable links.')
                          : _t('لا توجد أسطر مطابقة للتصفية الحالية.',
                              'No output lines match the current filter.'),
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                      ),
                    ),
                  )
                : Directionality(
                    textDirection: TextDirection.ltr,
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      itemCount: entries.length,
                      itemBuilder: (context, idx) {
                        final (origIdx, line, links) = entries[idx];
                        final baseColor = _isErrorLine(line)
                            ? const Color(0xFFFCA5A5)
                            : _isWarningLine(line)
                                ? const Color(0xFFFDE68A)
                                : _isSuccessLine(line)
                                    ? const Color(0xFF6EE7B7)
                                    : const Color(0xFFCBD5E1);
                        final baseStyle = TextStyle(
                          color: baseColor,
                          fontFamily: 'JetBrainsMono',
                          fontFamilyFallback: const [
                            'Cairo',
                            'IBMPlexSansArabic',
                          ],
                          fontSize: 11.5,
                          height: 1.5,
                        );
                        if (links.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 1.5),
                            child: Text(
                              line,
                              style: baseStyle,
                            ),
                          );
                        }
                        final spans = <InlineSpan>[];
                        var cursor = 0;
                        for (var li = 0; li < links.length; li++) {
                          final link = links[li];
                          if (link.start > cursor) {
                            spans.add(TextSpan(
                              text: line.substring(cursor, link.start),
                              style: baseStyle,
                            ));
                          }
                          spans.add(
                            WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  key: Key(
                                      'terminal_link_${link.file}_${link.line}_$origIdx'),
                                  onTap: () => widget.onJumpToFileLine(
                                    link.file,
                                    link.line,
                                    link.column,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 3, vertical: 0.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0x1E38BDF8),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text(
                                      link.rawText,
                                      style: baseStyle.copyWith(
                                        color: const Color(0xFF38BDF8),
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.underline,
                                        decorationColor:
                                            const Color(0xFF38BDF8),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                          cursor = link.end;
                        }
                        if (cursor < line.length) {
                          spans.add(TextSpan(
                            text: line.substring(cursor),
                            style: baseStyle,
                          ));
                        }
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1.5),
                          child: Text.rich(
                            TextSpan(children: spans),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required Key key,
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color:
              selected ? color.withValues(alpha: 0.2) : const Color(0xFF0E1523),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : const Color(0xFF283548),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? color : const Color(0xFF94A3B8),
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
