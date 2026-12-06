/// Realtime WebSocket and event stream testing lab for `quds:web` and `quds:streams`.
library;

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

// =============================================================================
// #5 — Realtime WebSocket & Event Stream Lab (`quds:web` / `quds:streams`)
// =============================================================================

class QudsWsEventFrame {
  const QudsWsEventFrame({
    required this.dir, // in, out, sys
    required this.time,
    required this.payload,
    required this.latencyMs,
  });

  final String dir;
  final String time;
  final String payload;
  final int latencyMs;
}

/// Generates clean Quds 1.2 `quds:streams` realtime WebSocket client code.
String generateQudsWsStreamCode(String url, String channel) {
  return '''use quds:streams as streams

# Realtime WebSocket Subscription
ws = streams.websocket("$url", channel: "$channel")

for msg in ws.messages():
  print("WS Event:", msg)
''';
}

class QudsWebSocketLabStudioWidget extends StatefulWidget {
  const QudsWebSocketLabStudioWidget({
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
  State<QudsWebSocketLabStudioWidget> createState() =>
      _QudsWebSocketLabStudioWidgetState();
}

class _QudsWebSocketLabStudioWidgetState
    extends State<QudsWebSocketLabStudioWidget> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _msgCtrl;
  bool _connected = true;
  int _latencyMs = 11;
  final List<QudsWsEventFrame> _frames = [
    const QudsWsEventFrame(
      dir: 'sys',
      time: '10:42:01',
      payload:
          '{"event":"connected","hub":"quds_realtime_hub","protocol":"ws-v2"}',
      latencyMs: 9,
    ),
    const QudsWsEventFrame(
      dir: 'in',
      time: '10:42:02',
      payload:
          '{"channel":"orders","type":"order.created","id":"ORD-8821","total":240.5}',
      latencyMs: 11,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: 'ws://localhost:8080/ws/realtime');
    _msgCtrl = TextEditingController(
      text: '{"channel":"orders","action":"ping","client":"quds_ide_v3.1"}',
    );
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || !_connected) return;
    setState(() {
      _latencyMs = 8 + (_frames.length * 3) % 14;
      _frames.insert(
        0,
        QudsWsEventFrame(
          dir: 'out',
          time: '10:42:0${(_frames.length + 2) % 10}',
          payload: text,
          latencyMs: 0,
        ),
      );
      _frames.insert(
        0,
        QudsWsEventFrame(
          dir: 'in',
          time: '10:42:0${(_frames.length + 2) % 10}',
          payload: '{"ack":true,"echo":$text,"latencyMs":$_latencyMs}',
          latencyMs: _latencyMs,
        ),
      );
    });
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
    final code = generateQudsWsStreamCode(_urlCtrl.text, 'orders');

    return Material(
      key: const Key('ide_ws_lab_view'),
      color: bg,
      child: Column(
        children: [
          studioHeaderBar(
            icon: Icons.sensors_rounded,
            accent: const Color(0xFF22D3EE),
            title: widget.arabic
                ? 'مختبر الـ WebSocket والبث اللحظي (Realtime Hub & Streams)'
                : 'Realtime WebSocket & Event Stream Lab',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (_connected
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444))
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _connected ? 'ONLINE • ${_latencyMs}ms' : 'DISCONNECTED',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: _connected
                        ? const Color(0xFF34D399)
                        : const Color(0xFFF87171),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: () => widget.onInsertCode(code),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0891B2),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: Text(
                  widget.arabic ? 'إدراج كود البث' : 'Insert Stream',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          Expanded(
            child: Row(
              children: [
                // Connection + Stream Log
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _urlCtrl,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    color: Color(0xFF22D3EE)),
                                decoration: const InputDecoration(
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () =>
                                  setState(() => _connected = !_connected),
                              style: FilledButton.styleFrom(
                                backgroundColor: _connected
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF10B981),
                              ),
                              child: Text(
                                _connected
                                    ? (widget.arabic ? 'قطع' : 'Disconnect')
                                    : (widget.arabic ? 'اتصال' : 'Connect'),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _msgCtrl,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    color: text),
                                decoration: InputDecoration(
                                  labelText: widget.arabic
                                      ? 'رسالة JSON للإرسال'
                                      : 'JSON Frame Payload',
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              key: const Key('ide_ws_send_btn'),
                              onPressed: _sendMessage,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                              ),
                              icon: const Icon(Icons.send_rounded, size: 14),
                              label: Text(widget.arabic ? 'إرسال' : 'Send',
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: ListView.builder(
                            itemCount: _frames.length,
                            itemBuilder: (ctx, i) {
                              final f = _frames[i];
                              final c = f.dir == 'in'
                                  ? const Color(0xFF34D399)
                                  : f.dir == 'out'
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFFFBBF24);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: c.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: c.withValues(alpha: 0.35)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: c,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        f.dir.toUpperCase(),
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.black,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        f.payload,
                                        textDirection: TextDirection.ltr,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          color: text,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (f.latencyMs > 0)
                                      Text(
                                        '${f.latencyMs}ms',
                                        style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10,
                                            color: c),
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
                // Synced code
                Expanded(
                  flex: 3,
                  child: studioCodeSidePanel(
                    title: widget.arabic
                        ? 'كود quds:streams المولّد'
                        : 'Generated quds:streams Code',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF67E8F9),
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
