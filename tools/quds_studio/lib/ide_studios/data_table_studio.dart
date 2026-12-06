/// Live data grid, charting, and CSV export studio.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

// =============================================================================
// FEATURE 3: LIVE DATA & TABLE STUDIO (CSV / JSON / quds:table)
// =============================================================================

class QudsDataTableStudioWidget extends StatefulWidget {
  const QudsDataTableStudioWidget({
    super.key,
    required this.workspaceFiles,
    required this.isDark,
    required this.isArabic,
    required this.onSaveCsv,
    required this.onClose,
  });

  final Map<String, String> workspaceFiles;
  final bool isDark;
  final bool isArabic;
  final void Function(String fileName, String csvContent) onSaveCsv;
  final VoidCallback onClose;

  @override
  State<QudsDataTableStudioWidget> createState() =>
      _QudsDataTableStudioWidgetState();
}

class _QudsDataTableStudioWidgetState extends State<QudsDataTableStudioWidget> {
  final List<String> _columns = ['Region', 'Users', 'Latency_ms', 'Revenue'];
  final List<List<String>> _rows = [
    ['Jerusalem', '1420', '18', '48500'],
    ['Amman', '980', '24', '31200'],
    ['Riyadh', '2310', '21', '74900'],
    ['Cairo', '1890', '29', '52100'],
    ['Dubai', '1650', '19', '68400'],
  ];
  String _filter = '';
  int _sortCol = -1;
  bool _sortAsc = true;

  String _toCsv() {
    final buf = StringBuffer()..writeln(_columns.join(','));
    for (final r in _rows) {
      buf.writeln(r.join(','));
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF141821) : const Color(0xFFF8FAFC);
    final panel = widget.isDark ? const Color(0xFF1B2230) : Colors.white;
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF2D3748) : const Color(0xFFCBD5E1);

    final q = _filter.trim().toLowerCase();
    final filtered = _rows
        .where((r) => q.isEmpty || r.any((c) => c.toLowerCase().contains(q)))
        .toList();
    if (_sortCol >= 0 && _sortCol < _columns.length) {
      filtered.sort((a, b) {
        final an = double.tryParse(a[_sortCol]);
        final bn = double.tryParse(b[_sortCol]);
        final cmp = (an != null && bn != null)
            ? an.compareTo(bn)
            : a[_sortCol].compareTo(b[_sortCol]);
        return _sortAsc ? cmp : -cmp;
      });
    }

    final maxRev = filtered.fold<double>(
        1.0, (m, r) => math.max(m, double.tryParse(r[3]) ?? 0.0));

    return Container(
      key: const Key('ide_data_table_studio_view'),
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
                const Icon(Icons.table_chart_rounded,
                    size: 16, color: Color(0xFF10B981)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'استوديو الجداول والبيانات الحي (quds:table / CSV)'
                      : 'Live Data & Table Studio (quds:table / CSV)',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 190,
                  height: 26,
                  child: TextField(
                    onChanged: (v) => setState(() => _filter = v),
                    style: TextStyle(fontSize: 11, color: fg),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon:
                          Icon(Icons.search_rounded, size: 14, color: muted),
                      hintText: widget.isArabic
                          ? 'تصفية الصفوف...'
                          : 'Filter rows...',
                      hintStyle: TextStyle(fontSize: 10.5, color: muted),
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _rows.add(['NewCity', '500', '22', '19000']);
                  }),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(widget.isArabic ? 'إضافة صف' : 'Add Row',
                      style: const TextStyle(fontSize: 10.5)),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 26),
                      padding: const EdgeInsets.symmetric(horizontal: 8)),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  onPressed: () =>
                      widget.onSaveCsv('data/metrics.csv', _toCsv()),
                  icon: const Icon(Icons.save_alt_rounded, size: 14),
                  label: Text(widget.isArabic ? 'تصدير CSV' : 'Export CSV',
                      style: const TextStyle(fontSize: 10.5)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 26),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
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
                // Interactive Sortable Data Table
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Table(
                      border: TableBorder.all(color: border),
                      children: [
                        TableRow(
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF0EA5E9).withValues(alpha: 0.14),
                          ),
                          children: [
                            for (var c = 0; c < _columns.length; c++)
                              InkWell(
                                onTap: () => setState(() {
                                  if (_sortCol == c) {
                                    _sortAsc = !_sortAsc;
                                  } else {
                                    _sortCol = c;
                                    _sortAsc = true;
                                  }
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _columns[c],
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: fg,
                                          ),
                                        ),
                                      ),
                                      if (_sortCol == c)
                                        Icon(
                                          _sortAsc
                                              ? Icons.arrow_upward_rounded
                                              : Icons.arrow_downward_rounded,
                                          size: 13,
                                          color: const Color(0xFF38BDF8),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        for (final r in filtered)
                          TableRow(
                            children: [
                              for (final cell in r)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 7),
                                  child: Text(
                                    cell,
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11,
                                      color: fg,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                // Live Chart Summary Panel
                Container(
                  width: 245,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: panel,
                    border: Border(left: BorderSide(color: border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isArabic
                            ? 'مخطط الإيرادات الفوري'
                            : 'Instant Revenue Chart',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: fg),
                      ),
                      const SizedBox(height: 12),
                      for (final r in filtered) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(r[0],
                                  style: TextStyle(fontSize: 10.5, color: fg)),
                            ),
                            Text(r[3],
                                style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 10,
                                    color: muted)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        LinearProgressIndicator(
                          value: ((double.tryParse(r[3]) ?? 0) / maxRev)
                              .clamp(0.05, 1.0),
                          minHeight: 7,
                          color: const Color(0xFF10B981),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        const SizedBox(height: 9),
                      ],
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
}
