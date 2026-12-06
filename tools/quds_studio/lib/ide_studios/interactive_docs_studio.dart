/// Interactive Quds 1.2 documentation and live playground studio.
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

// =============================================================================
// FEATURE 6: INTERACTIVE QUDS 1.2 DOCS & LIVE PLAYGROUND
// =============================================================================

class QudsDocTopic {
  const QudsDocTopic({
    required this.id,
    required this.category,
    required this.titleAr,
    required this.titleEn,
    required this.summaryAr,
    required this.summaryEn,
    required this.code,
  });

  final String id;
  final String category;
  final String titleAr;
  final String titleEn;
  final String summaryAr;
  final String summaryEn;
  final String code;
}

const List<QudsDocTopic> qudsInteractiveDocTopics = [
  QudsDocTopic(
    id: 'bindings',
    category: 'Core 1.2',
    titleAr: 'المتغيرات والثوابت والتحويل الصريح (to / to?)',
    titleEn: 'Bindings & Explicit Conversions (to / to?)',
    summaryAr: 'التعيين بدون var ينشئ رابطاً ثابتاً، وto / to? للتحويل الآمن.',
    summaryEn:
        'Immutable bindings by default; use `var` for mutable and `to` / `to?` for conversions.',
    code: 'raw = "42"\nnum = raw to int\nprint("Parsed: {num * 2}")',
  ),
  QudsDocTopic(
    id: 'signals',
    category: 'quds:signals',
    titleAr: 'الحالة التفاعلية (quds:signals)',
    titleEn: 'Reactive State (quds:signals)',
    summaryAr: 'إشارات تفاعلية محسوبة تتحدث تلقائياً عند تغيير القيم.',
    summaryEn: 'Fine-grained reactive signals & computed values.',
    code: 'count = 5\ndoubled = count * 2\nprint("Signal value: {doubled}")',
  ),
  QudsDocTopic(
    id: 'shader',
    category: 'quds:shader',
    titleAr: 'خامات الشيدر وUV ثلاثية الأبعاد',
    titleEn: 'Procedural UV Shaders & 3D Textures',
    summaryAr: 'توليد خامات إجرائية وتغطية مجسمات .obj بإحداثيات UV.',
    summaryEn: 'Procedural shader materials mapped onto 3D .obj meshes.',
    code:
        '# UV material formula preview\nu = 0.5\nv = 0.25\nprint("UV sample ({u}, {v})")',
  ),
  QudsDocTopic(
    id: 'web',
    category: 'quds:web',
    titleAr: 'خادم قدس ويب والموجّهات (@web.get / @web.post)',
    titleEn: 'Quds Web Server & Route Decorators',
    summaryAr: 'بناء واجهات REST وواجهات QHTML بخادم مدمج سريع.',
    summaryEn: 'Declarative HTTP routes with automatic validation.',
    code:
        '# Route handler pattern\nstatus = 200\nprint("HTTP {status} OK — Quds Web")',
  ),
];

class QudsInteractiveDocsWidget extends StatefulWidget {
  const QudsInteractiveDocsWidget({
    super.key,
    required this.isDark,
    required this.isArabic,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool isDark;
  final bool isArabic;
  final void Function(String code) onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsInteractiveDocsWidget> createState() =>
      _QudsInteractiveDocsWidgetState();
}

class _QudsInteractiveDocsWidgetState extends State<QudsInteractiveDocsWidget> {
  String _query = '';
  int _selected = 0;
  String _liveOutput = '';

  Future<void> _runSnippet(String code) async {
    final s = QudsSession(policy: QudsExecutionPolicy.standard());
    final res = await s.run(code);
    if (!mounted) return;
    setState(() {
      if (res.succeeded) {
        _liveOutput = res.printedLines.isNotEmpty
            ? res.printedLines.join('\n')
            : '${res.value ?? "OK"}';
      } else {
        _liveOutput = 'ERR: ${res.error}';
      }
    });
  }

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
    final filtered = qudsInteractiveDocTopics.where((t) {
      if (q.isEmpty) return true;
      return t.titleAr.toLowerCase().contains(q) ||
          t.titleEn.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q);
    }).toList();
    final topic = filtered.isEmpty
        ? null
        : filtered[_selected.clamp(0, filtered.length - 1)];

    return Container(
      key: const Key('ide_interactive_docs_view'),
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
                const Icon(Icons.menu_book_rounded,
                    size: 16, color: Color(0xFFA78BFA)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'موسوعة قدس 1.2 التفاعلية ومختبر الأمثلة الحي'
                      : 'Interactive Quds 1.2 Docs & Live Playground',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 190,
                  height: 26,
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    style: TextStyle(fontSize: 11, color: fg),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon:
                          Icon(Icons.search_rounded, size: 14, color: muted),
                      hintText: widget.isArabic
                          ? 'ابحث في التوثيق...'
                          : 'Search docs...',
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(5)),
                    ),
                  ),
                ),
                const Spacer(),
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
                Container(
                  width: 230,
                  decoration: BoxDecoration(
                    color: panel,
                    border: Border(right: BorderSide(color: border)),
                  ),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final t = filtered[idx];
                      final active = topic?.id == t.id;
                      return InkWell(
                        onTap: () => setState(() {
                          _selected = idx;
                          _liveOutput = '';
                        }),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: active
                                ? const Color(0xFF7C3AED).withValues(alpha: 0.2)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: active
                                  ? const Color(0xFFA78BFA)
                                  : border.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.category,
                                  style: const TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 9.5,
                                      color: Color(0xFFA78BFA),
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(
                                widget.isArabic ? t.titleAr : t.titleEn,
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: fg),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (topic != null)
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          widget.isArabic ? topic.titleAr : topic.titleEn,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: fg),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.isArabic ? topic.summaryAr : topic.summaryEn,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        const SizedBox(height: 12),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: panel,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              topic.code,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12,
                                color: fg,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            FilledButton.icon(
                              key: const Key('ide_docs_run_live_btn'),
                              onPressed: () => _runSnippet(topic.code),
                              icon: const Icon(Icons.play_arrow_rounded,
                                  size: 16),
                              label: Text(
                                  widget.isArabic
                                      ? 'شغّل المثال الآن'
                                      : 'Run Example Live',
                                  style: const TextStyle(fontSize: 11.5)),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () => widget.onInsertCode(topic.code),
                              icon: const Icon(Icons.playlist_add_rounded,
                                  size: 16),
                              label: Text(
                                  widget.isArabic
                                      ? 'إدراج في المحرر'
                                      : 'Insert in Editor',
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                        if (_liveOutput.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0A241E),
                                borderRadius: BorderRadius.circular(6),
                                border:
                                    Border.all(color: const Color(0xFF10B981)),
                              ),
                              child: Text(
                                '⇒ $_liveOutput',
                                style: const TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11.5,
                                  color: Color(0xFF6EE7B7),
                                ),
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
        ],
      ),
    );
  }
}
