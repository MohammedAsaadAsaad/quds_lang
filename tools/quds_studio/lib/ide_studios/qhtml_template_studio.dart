/// QHTML live template editor, JSON context injector, and responsive Mobile/Tablet/Desktop preview studio.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

// =============================================================================
// #6 — QHTML Live Template & Responsive Preview Studio
// =============================================================================

/// Result of rendering a `.qhtml` template against a JSON mock context.
class QudsQhtmlRenderResult {
  const QudsQhtmlRenderResult({
    required this.renderedHtml,
    required this.title,
    required this.headings,
    required this.paragraphs,
    required this.listItems,
    required this.badges,
    required this.error,
  });

  final String renderedHtml;
  final String title;
  final List<String> headings;
  final List<String> paragraphs;
  final List<String> listItems;
  final List<String> badges;
  final String? error;
}

/// Evaluates `{{ key }}` interpolations, `{% if key %}...{% endif %}`, and
/// `{% for item in list %}...{% endfor %}` blocks in a `.qhtml` template
/// against [contextJson], returning compiled HTML + structured preview nodes.
QudsQhtmlRenderResult renderQhtmlTemplatePreview(
  String qhtmlSource,
  String contextJson,
) {
  Map<String, Object?> ctx = {};
  String? error;
  try {
    final decoded = jsonDecode(contextJson);
    if (decoded is Map<String, Object?>) {
      ctx = decoded;
    }
  } catch (e) {
    error = 'JSON Context: $e';
  }

  var out = qhtmlSource;
  // Strip optional frontmatter block `--- ... ---`
  out = out.replaceFirst(RegExp(r'^---[\s\S]*?---\s*'), '');

  // Handle {% for x in list %}...{% endfor %}
  out = out.replaceAllMapped(
    RegExp(r'\{%\s*for\s+(\w+)\s+in\s+(\w+)\s*%\}([\s\S]*?)\{%\s*endfor\s*%\}'),
    (m) {
      final itemVar = m.group(1)!;
      final listKey = m.group(2)!;
      final body = m.group(3)!;
      final listVal = ctx[listKey];
      if (listVal is! List) return '';
      final sb = StringBuffer();
      for (final elem in listVal) {
        var chunk = body;
        if (elem is Map) {
          for (final kv in elem.entries) {
            chunk = chunk.replaceAll(
              RegExp('\\{\\{\\s*$itemVar\\.${kv.key}\\s*\\}\\}'),
              '${kv.value}',
            );
          }
        }
        chunk = chunk.replaceAll(
          RegExp('\\{\\{\\s*$itemVar\\s*\\}\\}'),
          '$elem',
        );
        sb.write(chunk);
      }
      return sb.toString();
    },
  );

  // Handle {% if flag %}...{% endif %}
  out = out.replaceAllMapped(
    RegExp(r'\{%\s*if\s+(\w+)\s*%\}([\s\S]*?)\{%\s*endif\s*%\}'),
    (m) {
      final key = m.group(1)!;
      final val = ctx[key];
      final truthy = val == true ||
          (val is String && val.isNotEmpty) ||
          (val is num && val != 0);
      return truthy ? m.group(2)! : '';
    },
  );

  // Interpolate {{ key }}
  out = out.replaceAllMapped(
    RegExp(r'\{\{\s*([A-Za-z0-9_.]+)\s*\}\}'),
    (m) {
      final key = m.group(1)!;
      final val = ctx[key];
      return val == null ? m.group(0)! : '$val';
    },
  );

  String stripTags(String raw) => raw
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  final titleMatch =
      RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false)
          .firstMatch(out);
  final headings =
      RegExp(r'<h[1-3][^>]*>([\s\S]*?)</h[1-3]>', caseSensitive: false)
          .allMatches(out)
          .map((m) => stripTags(m.group(1)!))
          .where((s) => s.isNotEmpty)
          .toList();
  final paragraphs = RegExp(r'<p[^>]*>([\s\S]*?)</p>', caseSensitive: false)
      .allMatches(out)
      .map((m) => stripTags(m.group(1)!))
      .where((s) => s.isNotEmpty)
      .toList();
  final listItems = RegExp(r'<li[^>]*>([\s\S]*?)</li>', caseSensitive: false)
      .allMatches(out)
      .map((m) => stripTags(m.group(1)!))
      .where((s) => s.isNotEmpty)
      .toList();
  final badges = RegExp(
          r'<(span|button)[^>]*class="[^"]*(badge|pill|btn)[^"]*"[^>]*>([\s\S]*?)</\1>',
          caseSensitive: false)
      .allMatches(out)
      .map((m) => stripTags(m.group(3)!))
      .where((s) => s.isNotEmpty)
      .toList();

  return QudsQhtmlRenderResult(
    renderedHtml: out.trim(),
    title: titleMatch != null
        ? stripTags(titleMatch.group(1)!)
        : (headings.isNotEmpty ? headings.first : 'Quds Web QHTML'),
    headings: headings,
    paragraphs: paragraphs,
    listItems: listItems,
    badges: badges,
    error: error,
  );
}

const _defaultQhtmlTemplate = '''<section class="hero">
  <span class="badge">{{ badge }}</span>
  <h1>{{ title }}</h1>
  <p>{{ subtitle }}</p>
  {% if isLive %}
  <button class="btn">Live Server Online — {{ version }}</button>
  {% endif %}
</section>
<ul class="features">
  {% for item in items %}
  <li>{{ item.name }} — {{ item.status }}</li>
  {% endfor %}
</ul>''';

const _defaultQhtmlContext = '''{
  "appName": "بوابة قدس ويب v3.0",
  "badge": "Quds Web 1.2",
  "title": "بوابة قدس الطبية السريعة",
  "subtitle": "قالب QHTML تفاعلي مع حقن بيانات فوري ومعاينة متجاوبة لجميع الشاشات.",
  "isLive": true,
  "version": "v3.0.0",
  "items": [
    {"name": "عيادة القلب والشرايين", "status": "متاح الآن"},
    {"name": "مختبر التحاليل الذكي", "status": "نتائج فورية"},
    {"name": "حجز المواعيد الإلكتروني", "status": "24/7"}
  ]
}''';

/// Feature #6 — QHTML Live Template & Responsive Preview Studio.
class QudsQhtmlStudioWidget extends StatefulWidget {
  const QudsQhtmlStudioWidget({
    super.key,
    required this.projectFiles,
    required this.arabic,
    required this.isDark,
    required this.onSaveHtml,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final bool arabic;
  final bool isDark;
  final void Function(String fileName, String content) onSaveHtml;
  final VoidCallback onClose;

  @override
  State<QudsQhtmlStudioWidget> createState() => _QudsQhtmlStudioWidgetState();
}

class _QudsQhtmlStudioWidgetState extends State<QudsQhtmlStudioWidget> {
  late final TextEditingController _templateCtrl;
  late final TextEditingController _contextCtrl;
  String _viewport = 'desktop'; // mobile, tablet, desktop
  bool _showCompiledHtml = false;
  String? _savedBanner;

  @override
  void initState() {
    super.initState();
    String initialTpl = _defaultQhtmlTemplate;
    for (final entry in widget.projectFiles.entries) {
      final path = entry.key;
      final src = entry.value;
      if (path.endsWith('.qhtml') &&
          !path.contains('_layout') &&
          src.contains('{{') &&
          (src.contains('<h1') || src.contains('<li'))) {
        initialTpl = src;
        break;
      }
    }
    _templateCtrl = TextEditingController(text: initialTpl);
    _contextCtrl = TextEditingController(text: _defaultQhtmlContext);
  }

  @override
  void dispose() {
    _templateCtrl.dispose();
    _contextCtrl.dispose();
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

    final rendered =
        renderQhtmlTemplatePreview(_templateCtrl.text, _contextCtrl.text);

    return Material(
      key: const Key('ide_qhtml_studio_view'),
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
                const Icon(Icons.web_rounded,
                    size: 18, color: Color(0xFF34D399)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو قوالب الويب QHTML المتجاوب وحقن البيانات'
                        : 'QHTML Live Template & Responsive Preview Studio',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SegmentedButton<String>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: [
                    ButtonSegment(
                      value: 'mobile',
                      icon: const Icon(Icons.smartphone_rounded, size: 14),
                      label: Text(widget.arabic ? 'هاتف' : 'Mobile',
                          style: const TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: 'tablet',
                      icon: const Icon(Icons.tablet_mac_rounded, size: 14),
                      label: Text(widget.arabic ? 'تابلت' : 'Tablet',
                          style: const TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: 'desktop',
                      icon: const Icon(Icons.desktop_windows_rounded, size: 14),
                      label: Text(widget.arabic ? 'ديسكتوب' : 'Desktop',
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                  selected: {_viewport},
                  onSelectionChanged: (s) =>
                      setState(() => _viewport = s.first),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('ide_qhtml_toggle_html_btn'),
                  selected: _showCompiledHtml,
                  label: const Text('HTML', style: TextStyle(fontSize: 11)),
                  onSelected: (v) => setState(() => _showCompiledHtml = v),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  key: const Key('ide_qhtml_export_btn'),
                  onPressed: () {
                    widget.onSaveHtml('preview.html', rendered.renderedHtml);
                    setState(() => _savedBanner = widget.arabic
                        ? '✓ تم تصدير preview.html بنجاح'
                        : '✓ Exported preview.html');
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.save_alt_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'تصدير HTML' : 'Export HTML',
                    style: const TextStyle(fontSize: 11.5),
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
          if (_savedBanner != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(
                _savedBanner!,
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: Row(
              children: [
                // Left: QHTML Template + Mock JSON Context
                Expanded(
                  flex: 4,
                  child: Column(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(8, 8, 4, 4),
                          padding: const EdgeInsets.all(10),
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
                                    ? 'قالب QHTML ({{ expr }} و {% for %})'
                                    : 'QHTML Template Source',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: TextField(
                                  controller: _templateCtrl,
                                  textDirection: TextDirection.ltr,
                                  onChanged: (_) => setState(() {}),
                                  maxLines: null,
                                  expands: true,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    color: Color(0xFF7DD3FC),
                                  ),
                                  decoration: const InputDecoration(
                                    border: OutlineInputBorder(),
                                    isDense: true,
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
                          margin: const EdgeInsets.fromLTRB(8, 4, 4, 8),
                          padding: const EdgeInsets.all(10),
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
                                    ? 'بيانات السياق التجريبية (Mock Context JSON)'
                                    : 'Mock Context Data (JSON)',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: TextField(
                                  controller: _contextCtrl,
                                  textDirection: TextDirection.ltr,
                                  onChanged: (_) => setState(() {}),
                                  maxLines: null,
                                  expands: true,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: Color(0xFFFDE68A),
                                  ),
                                  decoration: const InputDecoration(
                                    border: OutlineInputBorder(),
                                    isDense: true,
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
                // Right: Live Responsive Device Frame OR Compiled HTML
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(4, 8, 8, 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B111C),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: _showCompiledHtml
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.arabic
                                    ? 'كود HTML الناتج بعد التجميع (Transpiled HTML)'
                                    : 'Transpiled HTML Output',
                                style: const TextStyle(
                                    color: Color(0xFF34D399),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: SingleChildScrollView(
                                  child: SelectableText(
                                    rendered.renderedHtml,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      height: 1.5,
                                      color: Color(0xFFE2E8F0),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Center(
                            child: Container(
                              width: _viewport == 'mobile'
                                  ? 310
                                  : _viewport == 'tablet'
                                      ? 460
                                      : double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFF111827),
                                borderRadius: BorderRadius.circular(
                                    _viewport == 'mobile' ? 24 : 12),
                                border: Border.all(
                                  color: const Color(0xFF38BDF8)
                                      .withValues(alpha: 0.45),
                                  width: _viewport == 'mobile' ? 3 : 1.5,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Browser / Device bar
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E293B),
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(
                                            _viewport == 'mobile' ? 21 : 10),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.lock_rounded,
                                            size: 12, color: Color(0xFF34D399)),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            'http://localhost:8080/preview • ${_viewport.toUpperCase()}',
                                            textDirection: TextDirection.ltr,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 10.5,
                                              color: Color(0xFF94A3B8),
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (rendered.badges.isNotEmpty)
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 6,
                                              children: [
                                                for (final b in rendered.badges)
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 10,
                                                        vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                              0xFF38BDF8)
                                                          .withValues(
                                                              alpha: 0.16),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              999),
                                                      border: Border.all(
                                                          color: const Color(
                                                              0xFF38BDF8)),
                                                    ),
                                                    child: Text(
                                                      b,
                                                      style: const TextStyle(
                                                        color:
                                                            Color(0xFF7DD3FC),
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          const SizedBox(height: 10),
                                          for (final h in rendered.headings)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 6),
                                              child: Text(
                                                h,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 20,
                                                ),
                                              ),
                                            ),
                                          for (final p in rendered.paragraphs)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 12),
                                              child: Text(
                                                p,
                                                style: const TextStyle(
                                                  color: Color(0xFF94A3B8),
                                                  fontSize: 13,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ),
                                          for (final item in rendered.listItems)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                  bottom: 8),
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF1E293B),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                    color: const Color(
                                                        0xFF334155)),
                                              ),
                                              child: Row(
                                                children: [
                                                  const Icon(
                                                    Icons.check_circle_rounded,
                                                    size: 15,
                                                    color: Color(0xFF34D399),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      item,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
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
