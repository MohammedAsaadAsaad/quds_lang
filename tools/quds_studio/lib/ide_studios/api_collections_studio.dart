/// Workspace `@web.*` route discovery and REST API collections studio.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

// =============================================================================
// FEATURE 4: API COLLECTIONS & LIVE REST / WEBSOCKET STUDIO
// =============================================================================

class QudsDiscoveredRoute {
  const QudsDiscoveredRoute({
    required this.method,
    required this.path,
    required this.filePath,
  });

  final String method;
  final String path;
  final String filePath;
}

List<QudsDiscoveredRoute> discoverQudsWebRoutes(Map<String, String> files) {
  final re =
      RegExp(r'''@web\.(get|post|put|delete|patch)\s*\(\s*["']([^"']+)["']''');
  final out = <QudsDiscoveredRoute>[];
  final keys = files.keys.toList()..sort();
  for (final fp in keys) {
    final src = files[fp] ?? '';
    for (final m in re.allMatches(src)) {
      out.add(QudsDiscoveredRoute(
        method: (m.group(1) ?? 'GET').toUpperCase(),
        path: m.group(2) ?? '/',
        filePath: fp,
      ));
    }
  }
  return out;
}

class QudsApiCollectionsWidget extends StatefulWidget {
  const QudsApiCollectionsWidget({
    super.key,
    required this.workspaceFiles,
    required this.baseUrl,
    required this.isDark,
    required this.isArabic,
    required this.onClose,
  });

  final Map<String, String> workspaceFiles;
  final String baseUrl;
  final bool isDark;
  final bool isArabic;
  final VoidCallback onClose;

  @override
  State<QudsApiCollectionsWidget> createState() =>
      _QudsApiCollectionsWidgetState();
}

class _QudsApiCollectionsWidgetState extends State<QudsApiCollectionsWidget> {
  String _method = 'POST';
  late TextEditingController _urlCtrl;
  final TextEditingController _bodyCtrl = TextEditingController(
    text: '{\n  "name": "Sara",\n  "hr": 74\n}',
  );
  String _statusLine = '';
  String _responseBody = '';
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final routes = discoverQudsWebRoutes(widget.workspaceFiles);
    final base =
        widget.baseUrl.isNotEmpty ? widget.baseUrl : 'http://127.0.0.1:8080';
    if (routes.isNotEmpty) {
      _method = routes.first.method;
      _urlCtrl = TextEditingController(text: '$base${routes.first.path}');
    } else {
      _method = 'GET';
      _urlCtrl = TextEditingController(text: '$base/health');
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _statusLine = 'Sending...';
    });
    final sw = Stopwatch()..start();
    final client = HttpClient();
    try {
      final uri = Uri.parse(_urlCtrl.text.trim());
      final req = await client.openUrl(_method, uri);
      req.headers.set('Content-Type', 'application/json');
      if (_method != 'GET' && _method != 'DELETE') {
        req.write(_bodyCtrl.text);
      }
      final resp = await req.close().timeout(const Duration(seconds: 5));
      final body = await utf8.decoder.bind(resp).join();
      sw.stop();
      if (mounted) {
        setState(() {
          _statusLine = '${resp.statusCode} • ${sw.elapsedMilliseconds}ms';
          _responseBody = body;
          _sending = false;
        });
      }
    } catch (e) {
      sw.stop();
      if (mounted) {
        setState(() {
          _statusLine = 'Offline / Local Preview (${sw.elapsedMilliseconds}ms)';
          _responseBody =
              '{\n  "note": "Start Quds Web Server to execute live request",\n  "method": "$_method",\n  "url": "${_urlCtrl.text.trim()}",\n  "detail": "$e"\n}';
          _sending = false;
        });
      }
    } finally {
      client.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final routes = discoverQudsWebRoutes(widget.workspaceFiles);
    final bg =
        widget.isDark ? const Color(0xFF141821) : const Color(0xFFF8FAFC);
    final panel = widget.isDark ? const Color(0xFF1C2331) : Colors.white;
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF2D3748) : const Color(0xFFCBD5E1);
    final base =
        widget.baseUrl.isNotEmpty ? widget.baseUrl : 'http://127.0.0.1:8080';

    return Container(
      key: const Key('ide_api_collections_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.api_rounded,
                    size: 16, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'مختبر REST وWebSocket ومجموعات API (${routes.length} مسار مكتشف)'
                      : 'API Collections & REST/WS Studio (${routes.length} routes discovered)',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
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
                // Auto-discovered @web routes sidebar
                Container(
                  width: 230,
                  decoration: BoxDecoration(
                    color: panel,
                    border: Border(right: BorderSide(color: border)),
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      Text(
                        widget.isArabic
                            ? 'مسارات @web المكتشفة تلقائياً'
                            : 'Auto-Discovered @web Routes',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: muted),
                      ),
                      const SizedBox(height: 6),
                      for (final r in routes)
                        InkWell(
                          onTap: () => setState(() {
                            _method = r.method;
                            _urlCtrl.text = '$base${r.path}';
                          }),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 5),
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: border),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: (r.method == 'POST'
                                            ? const Color(0xFFF59E0B)
                                            : const Color(0xFF10B981))
                                        .withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    r.method,
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 9.2,
                                      fontWeight: FontWeight.w900,
                                      color: r.method == 'POST'
                                          ? const Color(0xFFF59E0B)
                                          : const Color(0xFF10B981),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    r.path,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 10.5,
                                        color: fg),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // Request & Response workspace
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            children: [
                              DropdownButton<String>(
                                value: _method,
                                dropdownColor: panel,
                                items: const ['GET', 'POST', 'PUT', 'DELETE']
                                    .map((m) => DropdownMenuItem(
                                          value: m,
                                          child: Text(m,
                                              style: TextStyle(
                                                  fontFamily: 'JetBrainsMono',
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: fg)),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _method = v);
                                },
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _urlCtrl,
                                  style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11.5,
                                      color: fg),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                key: const Key('ide_api_send_btn'),
                                onPressed: _sending ? null : _send,
                                icon: const Icon(Icons.send_rounded, size: 14),
                                label: Text(widget.isArabic ? 'إرسال' : 'Send',
                                    style: const TextStyle(fontSize: 11)),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF0EA5E9),
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: TextField(
                                    controller: _bodyCtrl,
                                    maxLines: null,
                                    expands: true,
                                    textAlignVertical: TextAlignVertical.top,
                                    style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 11,
                                        color: fg),
                                    decoration: InputDecoration(
                                      labelText: 'JSON Request Body',
                                      labelStyle: TextStyle(
                                          fontSize: 10.5, color: muted),
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: panel,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _statusLine.isEmpty
                                            ? (widget.isArabic
                                                ? 'استجابة الخادم'
                                                : 'Server Response')
                                            : _statusLine,
                                        style: const TextStyle(
                                          fontFamily: 'JetBrainsMono',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF38BDF8),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Expanded(
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: SingleChildScrollView(
                                            child: Text(
                                              _responseBody.isEmpty
                                                  ? '// Click Send to test endpoint...'
                                                  : _responseBody,
                                              style: TextStyle(
                                                fontFamily: 'JetBrainsMono',
                                                fontSize: 10.5,
                                                color: fg,
                                              ),
                                            ),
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
                      ],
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
