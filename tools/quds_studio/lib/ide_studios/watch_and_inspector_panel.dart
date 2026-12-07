/// Watch Expressions, Variable Pinning, and List/Map Data Table Inspector panel.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';

import 'studio_ui_helpers.dart';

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
                          studioTagChip('List(${inspectVal.length})',
                              const Color(0xFF34D399)),
                        if (inspectVal is Map)
                          studioTagChip('Map(${inspectVal.length})',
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
          studioTagChip(row.typeName, const Color(0xFF94A3B8)),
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
              child: studioTagChip('Inspect', const Color(0xFF34D399)),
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
