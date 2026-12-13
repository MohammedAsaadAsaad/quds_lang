import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/editor_engine.dart';

import '../kernel/circuit_kernel.dart';

/// Custom [TextEditingController] rendering live Quds 1.2 syntax highlighting
/// powered directly by `highlightQudsSource`.
class _QudsHighlightController extends TextEditingController {
  _QudsHighlightController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final source = text;
    final baseStyle = style ??
        const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 12.5,
          height: 1.48,
          color: Color(0xFFE2E8F0),
        );
    if (source.isEmpty) return TextSpan(style: baseStyle, text: '');

    final spans = highlightQudsSource(source);
    final palette = QudsEditorThemePalette.dark();
    final children = <TextSpan>[];
    var cursor = 0;

    for (final s in spans) {
      if (s.startOffset > cursor && s.startOffset <= source.length) {
        children.add(TextSpan(
          text: source.substring(cursor, s.startOffset),
          style: baseStyle,
        ));
      }
      if (s.endOffset > s.startOffset && s.endOffset <= source.length) {
        final argb = palette.colors[s.category];
        children.add(TextSpan(
          text: source.substring(s.startOffset, s.endOffset),
          style:
              argb != null ? baseStyle.copyWith(color: Color(argb)) : baseStyle,
        ));
        cursor = s.endOffset;
      }
    }
    if (cursor < source.length) {
      children.add(TextSpan(text: source.substring(cursor), style: baseStyle));
    }
    return TextSpan(style: baseStyle, children: children);
  }
}

/// Embedded live Quds 1.2 code editor powered by `QudsEditorEngine.fromKernel`.
///
/// Features:
/// - Real-time syntax highlighting + diagnostics for `host:circuit` & `host:kernel`
/// - Context-aware autocomplete bar (`c.resistor`, `c.battery`, `c.sweep`, ...)
/// - One-tap Run (`▶`) updating the visual schematic + live console output
/// - One-tap Sync from Visual Schematic (`🔄`) + `quds_kernel.json` Schema viewer
class CircuitCodeEditorPane extends StatefulWidget {
  const CircuitCodeEditorPane({
    super.key,
    required this.host,
    required this.isArabic,
    this.onRunCompleted,
  });

  final QudsCircuitKernelHost host;
  final bool isArabic;
  final VoidCallback? onRunCompleted;

  @override
  State<CircuitCodeEditorPane> createState() => _CircuitCodeEditorPaneState();
}

class _CircuitCodeEditorPaneState extends State<CircuitCodeEditorPane> {
  late final _QudsHighlightController _ctrl;
  late final QudsEditorEngine _engine;

  QudsEditorAnalysis? _analysis;
  List<QudsCompletionItem> _completions = const [];
  bool _running = false;
  bool _dirty = false;
  String _lastHostSource = '';

  @override
  void initState() {
    super.initState();
    _engine = widget.host.createEditorEngine();
    _lastHostSource = widget.host.qudsSource;
    _ctrl = _QudsHighlightController(text: _lastHostSource);
    _ctrl.addListener(_onTextOrCursorChanged);
    widget.host.addListener(_onHostChanged);
    _reanalyze();
  }

  @override
  void dispose() {
    widget.host.removeListener(_onHostChanged);
    _ctrl.removeListener(_onTextOrCursorChanged);
    _ctrl.dispose();
    super.dispose();
  }

  void _onHostChanged() {
    if (widget.host.qudsSource != _lastHostSource) {
      _lastHostSource = widget.host.qudsSource;
      if (!_dirty || _ctrl.text != _lastHostSource) {
        _ctrl.value = TextEditingValue(
          text: _lastHostSource,
          selection: TextSelection.collapsed(offset: _lastHostSource.length),
        );
        _dirty = false;
        _reanalyze();
      }
    }
    if (mounted) setState(() {});
  }

  void _onTextOrCursorChanged() {
    final text = _ctrl.text;
    if (text != _lastHostSource) {
      _dirty = true;
    }
    _reanalyze();
    final offset = _ctrl.selection.baseOffset;
    if (offset >= 0 && offset <= text.length) {
      final before = text.substring(0, offset);
      final shouldSuggest =
          RegExp(r'(?:use\s+host:|[\w]+\.[A-Za-z0-9_]*|"(?:circuit:)?)$')
              .hasMatch(before);
      _completions = shouldSuggest
          ? _engine.completeAt(text, offset).take(8).toList()
          : const [];
    } else {
      _completions = const [];
    }
    if (mounted) setState(() {});
  }

  void _reanalyze() {
    _analysis = _engine.analyze(_ctrl.text, file: 'circuit.quds');
  }

  void _applyCompletion(QudsCompletionItem item) {
    final text = _ctrl.text;
    final offset = _ctrl.selection.baseOffset.clamp(0, text.length);
    final replaceLen = (item.replaceLength ?? 0).clamp(0, offset);
    final start = offset - replaceLen;
    final nextText =
        text.substring(0, start) + item.insertText + text.substring(offset);
    _ctrl.value = TextEditingValue(
      text: nextText,
      selection:
          TextSelection.collapsed(offset: start + item.insertText.length),
    );
  }

  Future<void> _runScript() async {
    if (_running) return;
    setState(() => _running = true);
    final report = await widget.host.runQudsCode(_ctrl.text);
    _lastHostSource = widget.host.qudsSource;
    _dirty = false;
    if (mounted) {
      setState(() => _running = false);
      if (report.succeeded) {
        widget.onRunCompleted?.call();
      }
    }
  }

  void _showSchemaDialog() {
    final jsonText = widget.host.exportSchemaJson();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141E28),
        title: Text(
          widget.isArabic
              ? 'مخطط النواة (quds_kernel.json)'
              : 'Kernel Schema (quds_kernel.json)',
          style: const TextStyle(color: Colors.white, fontSize: 15),
        ),
        content: SizedBox(
          width: 520,
          height: 380,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SingleChildScrollView(
              child: SelectableText(
                jsonText,
                style: const TextStyle(
                  color: Color(0xFF93C5FD),
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11.5,
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: jsonText));
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(widget.isArabic
                      ? 'تم نسخ quds_kernel.json للحافظة'
                      : 'Copied quds_kernel.json to clipboard'),
                ),
              );
            },
            icon: const Icon(Icons.copy, size: 16),
            label: Text(widget.isArabic ? 'نسخ' : 'Copy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(widget.isArabic ? 'إغلاق' : 'Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final errors = (_analysis?.diagnostics ?? const [])
        .where((d) => d.severity == QudsDiagnosticSeverity.error)
        .toList();
    final report = widget.host.lastReport;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0E1620),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF22303E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Code editor action bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: const BoxDecoration(
              color: Color(0xFF141E28),
              borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
              border: Border(bottom: BorderSide(color: Color(0xFF22303E))),
            ),
            child: Row(
              children: [
                const Icon(Icons.code, size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    ar ? 'كود الدارة (قدس 1.2)' : 'Quds 1.2 Circuit Code',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Tooltip(
                  message: ar
                      ? 'تصدير مخطط النواة quds_kernel.json'
                      : 'View quds_kernel.json',
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.schema_outlined,
                        size: 17, color: Color(0xFF94A3B8)),
                    onPressed: _showSchemaDialog,
                  ),
                ),
                Tooltip(
                  message: ar
                      ? 'مزامنة الكود من الرسم'
                      : 'Regenerate code from board',
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.sync,
                        size: 17, color: Color(0xFF94A3B8)),
                    onPressed: () {
                      _dirty = false;
                      widget.host.syncCodeFromBoard();
                    },
                  ),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: _running ? null : _runScript,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: const Size(0, 32),
                  ),
                  icon: _running
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.play_arrow, size: 16),
                  label: Text(
                    ar ? 'تشغيل' : 'Run',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),

          // Live autocomplete suggestion strip (powered by QudsEditorEngine.fromKernel)
          if (_completions.isNotEmpty)
            Container(
              height: 36,
              color: const Color(0xFF111B26),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _completions.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final item = _completions[idx];
                  return Center(
                    child: ActionChip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFF1E293B),
                      side: const BorderSide(color: Color(0xFF38BDF8)),
                      label: Text(
                        item.label,
                        style: const TextStyle(
                          color: Color(0xFF7DD3FC),
                          fontSize: 11,
                          fontFamily: 'JetBrainsMono',
                        ),
                      ),
                      onPressed: () => _applyCompletion(item),
                    ),
                  );
                },
              ),
            ),

          // Main editable syntax-highlighted Quds code field
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _ctrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 12.5,
                  height: 1.48,
                  color: Color(0xFFE2E8F0),
                ),
                decoration: const InputDecoration(
                  contentPadding: EdgeInsets.all(12),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),

          // Live diagnostics or execution console strip
          Container(
            constraints: const BoxConstraints(maxHeight: 108),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: const BoxDecoration(
              color: Color(0xFF0A1017),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(13)),
              border: Border(top: BorderSide(color: Color(0xFF1E293B))),
            ),
            child: SingleChildScrollView(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (errors.isNotEmpty)
                      for (final e in errors.take(2))
                        Text(
                          '⚠ L${e.line}: ${e.code} ${e.message}',
                          style: const TextStyle(
                            color: Color(0xFFFB7185),
                            fontSize: 11,
                            fontFamily: 'JetBrainsMono',
                          ),
                        )
                    else if (!report.succeeded && report.error != null)
                      Text(
                        '✖ ${report.error}',
                        style: const TextStyle(
                          color: Color(0xFFFB7185),
                          fontSize: 11,
                          fontFamily: 'JetBrainsMono',
                        ),
                      )
                    else ...[
                      Text(
                        '✓ Quds Circuit Kernel (${report.elapsedMs}ms) — ${errors.isEmpty ? "0 errors" : ""}',
                        style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'JetBrainsMono',
                        ),
                      ),
                      for (final line in report.printedLines)
                        Text(
                          '› $line',
                          style: const TextStyle(
                            color: Color(0xFFCBD5E1),
                            fontSize: 11,
                            fontFamily: 'JetBrainsMono',
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
