/// Live Regex tester (capture groups) and Arabic/English mock data generator studio.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

// =============================================================================
// #8 — Regex Lab & Smart Arabic/English Mock Data Studio
// =============================================================================

/// Single regex match result with captured groups.
class QudsRegexMatchInfo {
  const QudsRegexMatchInfo({
    required this.start,
    required this.end,
    required this.fullMatch,
    required this.groups,
  });

  final int start;
  final int end;
  final String fullMatch;
  final List<String> groups;
}

/// Evaluation result of [evaluateQudsRegex].
class QudsRegexEvalResult {
  const QudsRegexEvalResult({
    required this.matches,
    this.error,
  });

  final List<QudsRegexMatchInfo> matches;
  final String? error;
}

/// Evaluates a Dart/Quds regular expression against [sample] cleanly.
QudsRegexEvalResult evaluateQudsRegex({
  required String pattern,
  required String sample,
  bool caseSensitive = true,
  bool multiLine = true,
  bool dotAll = false,
}) {
  if (pattern.isEmpty) {
    return const QudsRegexEvalResult(matches: []);
  }
  try {
    final re = RegExp(
      pattern,
      caseSensitive: caseSensitive,
      multiLine: multiLine,
      dotAll: dotAll,
    );
    final matches = <QudsRegexMatchInfo>[];
    for (final m in re.allMatches(sample)) {
      final groups = <String>[];
      for (var g = 1; g <= m.groupCount; g++) {
        groups.add(m.group(g) ?? '');
      }
      matches.add(QudsRegexMatchInfo(
        start: m.start,
        end: m.end,
        fullMatch: m.group(0) ?? '',
        groups: groups,
      ));
    }
    return QudsRegexEvalResult(matches: matches);
  } catch (e) {
    return QudsRegexEvalResult(matches: const [], error: e.toString());
  }
}

/// Generates realistic Arabic or English mock records in Quds 1.2 or JSON format.
String generateQudsMockData({
  required String preset, // users, invoices, products
  required int count,
  required bool asQuds,
  required bool arabic,
}) {
  final n = count.clamp(1, 20);
  final arNames = [
    'طارق المنصور',
    'سارة العلي',
    'أحمد قدس',
    'ليلى خليل',
    'كريم حسن'
  ];
  final enNames = [
    'Tariq Mansour',
    'Sara Al-Ali',
    'Ahmad Quds',
    'Layla Khalil',
    'Kareem Hasan'
  ];
  final arProducts = [
    'حاسوب قدس برو',
    'شاشة 4K احترافية',
    'لوحة مفاتيح ميكانيكية',
    'سماعة استوديو'
  ];
  final enProducts = [
    'Quds Pro Laptop',
    '4K Studio Display',
    'Mechanical Keyboard',
    'Studio Headset'
  ];

  final records = <Map<String, Object?>>[];
  for (var i = 0; i < n; i++) {
    if (preset == 'invoices') {
      records.add({
        'id': 'INV-${202600 + i + 1}',
        'customer':
            arabic ? arNames[i % arNames.length] : enNames[i % enNames.length],
        'amount': 145.0 + i * 62.5,
        'status': i.isEven ? 'paid' : 'pending',
      });
    } else if (preset == 'products') {
      records.add({
        'sku': 'QD-${100 + i}',
        'title': arabic
            ? arProducts[i % arProducts.length]
            : enProducts[i % enProducts.length],
        'price': 99 + i * 45,
        'stock': 14 + i * 7,
      });
    } else {
      records.add({
        'id': i + 1,
        'name':
            arabic ? arNames[i % arNames.length] : enNames[i % enNames.length],
        'email': 'user${i + 1}@quds.dev',
        'role': i == 0 ? 'admin' : 'developer',
      });
    }
  }

  if (!asQuds) {
    return const JsonEncoder.withIndent('  ').convert(records);
  }

  final buf = StringBuffer('mock_$preset = [\n');
  for (final rec in records) {
    buf.writeln('  map:');
    for (final e in rec.entries) {
      final v = e.value is String ? '"${e.value}"' : '${e.value}';
      buf.writeln('    "${e.key}": $v');
    }
  }
  buf.writeln(']');
  return buf.toString();
}

/// Feature #8 — Regex Lab & Smart Mock Data Studio.
class QudsRegexAndMockStudioWidget extends StatefulWidget {
  const QudsRegexAndMockStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsRegexAndMockStudioWidget> createState() =>
      _QudsRegexAndMockStudioWidgetState();
}

class _QudsRegexAndMockStudioWidgetState
    extends State<QudsRegexAndMockStudioWidget> {
  int _tab = 0; // 0 = Regex Lab, 1 = Mock Data
  late final TextEditingController _patternCtrl;
  late final TextEditingController _sampleCtrl;
  bool _caseSensitive = true;
  bool _multiLine = true;
  String _mockPreset = 'invoices';
  bool _mockAsQuds = true;
  bool _mockArabic = true;
  final int _mockCount = 4;

  @override
  void initState() {
    super.initState();
    _patternCtrl = TextEditingController(
      text: r'@web\.(get|post|put|delete)\("([^"]+)"\)',
    );
    _sampleCtrl = TextEditingController(
      text: '@web.get("/api/health")\n'
          '@web.post("/patients/create_profile")\n'
          '@web.delete("/api/sessions/42")\n',
    );
    _mockArabic = widget.arabic;
  }

  @override
  void dispose() {
    _patternCtrl.dispose();
    _sampleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final eval = evaluateQudsRegex(
      pattern: _patternCtrl.text,
      sample: _sampleCtrl.text,
      caseSensitive: _caseSensitive,
      multiLine: _multiLine,
    );
    final mockOutput = generateQudsMockData(
      preset: _mockPreset,
      count: _mockCount,
      asQuds: _mockAsQuds,
      arabic: _mockArabic,
    );

    return Material(
      key: const Key('ide_regex_mock_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.pattern_rounded,
                    size: 18, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'مختبر التعبيرات النمطية (Regex Lab) وتوليد البيانات الوهمية'
                        : 'Regex Lab & Smart Mock Data Studio',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Text(widget.arabic ? 'مختبر Regex' : 'Regex Lab',
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text(widget.arabic ? 'بيانات وهمية' : 'Mock Data',
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('ide_regex_mock_insert_btn'),
                  onPressed: () {
                    if (_tab == 0) {
                      widget.onInsertCode(
                        'pattern = r"${_patternCtrl.text}"\n',
                      );
                    } else {
                      widget.onInsertCode(mockOutput);
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD97706),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'إدراج في المحرر' : 'Insert to Editor',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? _buildRegexLab(eval, panel, border, text, muted)
                : _buildMockStudio(mockOutput, panel, border, text, muted),
          ),
        ],
      ),
    );
  }

  Widget _buildRegexLab(
    QudsRegexEvalResult eval,
    Color panel,
    Color border,
    Color text,
    Color muted,
  ) {
    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Container(
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _patternCtrl,
                        textDirection: TextDirection.ltr,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: Color(0xFFFBBF24),
                        ),
                        decoration: InputDecoration(
                          labelText: widget.arabic
                              ? 'التعبير النمطي (Pattern)'
                              : 'Regular Expression Pattern',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('i', style: TextStyle(fontSize: 11)),
                      selected: !_caseSensitive,
                      onSelected: (v) => setState(() => _caseSensitive = !v),
                    ),
                    const SizedBox(width: 4),
                    FilterChip(
                      label: const Text('m', style: TextStyle(fontSize: 11)),
                      selected: _multiLine,
                      onSelected: (v) => setState(() => _multiLine = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  widget.arabic
                      ? 'نص الاختبار والتطابقات الملوّنة (${eval.matches.length} تطابق)'
                      : 'Test String & Live Highlights (${eval.matches.length} matches)',
                  style: TextStyle(
                      color: text, fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: TextField(
                    controller: _sampleCtrl,
                    textDirection: TextDirection.ltr,
                    onChanged: (_) => setState(() {}),
                    maxLines: null,
                    expands: true,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      color: text,
                    ),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: Container(
            margin: const EdgeInsets.fromLTRB(0, 10, 10, 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.arabic
                      ? 'المجموعات الملتقطة (Capture Groups)'
                      : 'Matches & Capture Groups',
                  style: TextStyle(
                      color: text, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                if (eval.error != null)
                  Text(eval.error!,
                      style: const TextStyle(color: Color(0xFFEF4444)))
                else
                  Expanded(
                    child: ListView.builder(
                      itemCount: eval.matches.length,
                      itemBuilder: (ctx, i) {
                        final m = eval.matches[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFFF59E0B).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Match #${i + 1} [${m.start}..${m.end}]: ${m.fullMatch}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                  color: Color(0xFFFBBF24),
                                ),
                              ),
                              for (var g = 0; g < m.groups.length; g++)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    '  Group \$${g + 1}: ${m.groups[g]}',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      color: text,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMockStudio(
    String mockOutput,
    Color panel,
    Color border,
    Color text,
    Color muted,
  ) {
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: Text(widget.arabic ? 'فواتير' : 'Invoices'),
                selected: _mockPreset == 'invoices',
                onSelected: (_) => setState(() => _mockPreset = 'invoices'),
              ),
              ChoiceChip(
                label: Text(widget.arabic ? 'مستخدمون' : 'Users'),
                selected: _mockPreset == 'users',
                onSelected: (_) => setState(() => _mockPreset = 'users'),
              ),
              ChoiceChip(
                label: Text(widget.arabic ? 'منتجات' : 'Products'),
                selected: _mockPreset == 'products',
                onSelected: (_) => setState(() => _mockPreset = 'products'),
              ),
              FilterChip(
                label: Text(_mockAsQuds ? 'Quds 1.2' : 'JSON'),
                selected: _mockAsQuds,
                onSelected: (v) => setState(() => _mockAsQuds = v),
              ),
              FilterChip(
                label: Text(_mockArabic ? 'بيانات عربية' : 'English Data'),
                selected: _mockArabic,
                onSelected: (v) => setState(() => _mockArabic = v),
              ),
              Text('${widget.arabic ? 'العدد' : 'Count'}: $_mockCount',
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  mockOutput,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.45,
                    color: Color(0xFF7DD3FC),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
