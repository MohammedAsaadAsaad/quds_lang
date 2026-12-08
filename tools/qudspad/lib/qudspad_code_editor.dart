/// Syntax-highlighted Quds code editor widget for QudsPad.
///
/// Uses `highlightQudsSource` from `package:quds/editor_engine.dart` with
/// synchronized line numbers, Dark/Light palettes, and `Ctrl/Cmd+Enter` run
/// shortcut.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/editor_engine.dart';

class QudsHighlightController extends TextEditingController {
  QudsHighlightController({super.text, required this.isDark});

  bool isDark;

  Color _colorFor(QudsTokenCategory category) {
    if (isDark) {
      return switch (category) {
        QudsTokenCategory.keyword ||
        QudsTokenCategory.controlKeyword ||
        QudsTokenCategory.declarationKeyword ||
        QudsTokenCategory.literalKeyword =>
          const Color(0xFFC084FC),
        QudsTokenCategory.typeName => const Color(0xFF38BDF8),
        QudsTokenCategory.string => const Color(0xFF34D399),
        QudsTokenCategory.number ||
        QudsTokenCategory.duration =>
          const Color(0xFFFBBF24),
        QudsTokenCategory.comment ||
        QudsTokenCategory.docComment =>
          const Color(0xFF64748B),
        QudsTokenCategory.functionName ||
        QudsTokenCategory.methodName ||
        QudsTokenCategory.builtin =>
          const Color(0xFF60A5FA),
        QudsTokenCategory.operator ||
        QudsTokenCategory.punctuation =>
          const Color(0xFF94A3B8),
        QudsTokenCategory.annotation => const Color(0xFFF472B6),
        QudsTokenCategory.sectionHeader => const Color(0xFF2DD4BF),
        QudsTokenCategory.interpolation => const Color(0xFFFDE047),
        QudsTokenCategory.property => const Color(0xFF93C5FD),
        QudsTokenCategory.error => const Color(0xFFF87171),
        QudsTokenCategory.variable ||
        QudsTokenCategory.parameter =>
          const Color(0xFFE2E8F0),
      };
    }
    return switch (category) {
      QudsTokenCategory.keyword ||
      QudsTokenCategory.controlKeyword ||
      QudsTokenCategory.declarationKeyword ||
      QudsTokenCategory.literalKeyword =>
        const Color(0xFF7C3AED),
      QudsTokenCategory.typeName => const Color(0xFF0284C7),
      QudsTokenCategory.string => const Color(0xFF059669),
      QudsTokenCategory.number ||
      QudsTokenCategory.duration =>
        const Color(0xFFD97706),
      QudsTokenCategory.comment ||
      QudsTokenCategory.docComment =>
        const Color(0xFF64748B),
      QudsTokenCategory.functionName ||
      QudsTokenCategory.methodName ||
      QudsTokenCategory.builtin =>
        const Color(0xFF2563EB),
      QudsTokenCategory.operator ||
      QudsTokenCategory.punctuation =>
        const Color(0xFF475569),
      QudsTokenCategory.annotation => const Color(0xFFDB2777),
      QudsTokenCategory.sectionHeader => const Color(0xFF0D9488),
      QudsTokenCategory.interpolation => const Color(0xFFB45309),
      QudsTokenCategory.property => const Color(0xFF1D4ED8),
      QudsTokenCategory.error => const Color(0xFFDC2626),
      QudsTokenCategory.variable ||
      QudsTokenCategory.parameter =>
        const Color(0xFF0F172A),
    };
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final source = text;
    if (source.isEmpty) return TextSpan(style: style, text: '');

    final spans = highlightQudsSource(source);
    if (spans.isEmpty) return TextSpan(style: style, text: source);

    final children = <TextSpan>[];
    var cursor = 0;
    for (final span in spans) {
      final start = span.startOffset.clamp(0, source.length);
      final end = span.endOffset.clamp(start, source.length);
      if (start > cursor) {
        children.add(TextSpan(text: source.substring(cursor, start)));
      }
      if (end > start) {
        final isKeyword = span.category == QudsTokenCategory.keyword ||
            span.category == QudsTokenCategory.controlKeyword ||
            span.category == QudsTokenCategory.declarationKeyword;
        final isComment = span.category == QudsTokenCategory.comment ||
            span.category == QudsTokenCategory.docComment;
        children.add(
          TextSpan(
            text: source.substring(start, end),
            style: TextStyle(
              color: _colorFor(span.category),
              fontWeight: isKeyword ? FontWeight.w600 : FontWeight.w400,
              fontStyle: isComment ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        );
      }
      if (end > cursor) cursor = end;
    }
    if (cursor < source.length) {
      children.add(TextSpan(text: source.substring(cursor)));
    }
    return TextSpan(style: style, children: children);
  }
}

/// Indentation-aware [TextInputFormatter] backed by [QudsEditorEngine].
///
/// Works identically across Android/iOS soft keyboards (IME) and desktop
/// hardware keyboards:
/// - Preserves current block indentation when pressing Enter.
/// - Auto-indents +2 spaces after lines ending in `:`.
/// - Auto-dedents after `return` / `break` / `continue` / `pass` / `throw`,
///   and exits one indent level when pressing Enter on a blank indented line.
/// - Auto-dedents continuation headers (`else:`, `elif ...:`, `catch:`,
///   `finally:`) when typing `:`.
/// - Smart-backspaces leading indentation by one indent stop.
class QudsSmartIndentFormatter extends TextInputFormatter {
  QudsSmartIndentFormatter({
    QudsEditorEngine? engine,
    this.indent = 2,
  }) : _engine = engine ?? QudsEditorEngine();

  final QudsEditorEngine _engine;
  final int indent;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final oldText = oldValue.text;
    final newText = newValue.text;
    if (oldText == newText || !newValue.selection.isCollapsed) {
      return newValue;
    }

    final cursor = newValue.selection.baseOffset;
    if (cursor < 0 || cursor > newText.length) {
      return newValue;
    }

    // 1. Detect single newline insertion (`\n` or `\r\n`) from Enter key / IME.
    if (cursor > 0 && newText[cursor - 1] == '\n') {
      final nlLen = (cursor >= 2 && newText[cursor - 2] == '\r') ? 2 : 1;
      final insertStart = cursor - nlLen;
      String? baseText;
      int? insertAt;

      if (oldValue.selection.isValid) {
        final oStart = oldValue.selection.start;
        final oEnd = oldValue.selection.end;
        final expectedLen = oldText.length - (oEnd - oStart) + nlLen;
        if (insertStart == oStart &&
            newText.length == expectedLen &&
            newText.substring(0, oStart) == oldText.substring(0, oStart) &&
            newText.substring(cursor) == oldText.substring(oEnd)) {
          baseText =
              oEnd > oStart ? oldText.replaceRange(oStart, oEnd, '') : oldText;
          insertAt = oStart;
        }
      }

      if (baseText == null &&
          newText.length == oldText.length + nlLen &&
          insertStart <= oldText.length &&
          newText.substring(0, insertStart) ==
              oldText.substring(0, insertStart) &&
          newText.substring(cursor) == oldText.substring(insertStart)) {
        baseText = oldText;
        insertAt = insertStart;
      }

      if (baseText != null && insertAt != null) {
        final result = _engine.handleNewline(
          baseText,
          insertAt,
          indent: indent,
        );
        return TextEditingValue(
          text: result.text,
          selection: TextSelection.collapsed(offset: result.selectionStart),
        );
      }
    }

    // 2. Auto-dedent `else:`, `elif ...:`, `catch:`, `finally:` on typing `:`.
    if (cursor > 0 &&
        newText.length == oldText.length + 1 &&
        newText[cursor - 1] == ':' &&
        newText.substring(0, cursor - 1) == oldText.substring(0, cursor - 1) &&
        newText.substring(cursor) == oldText.substring(cursor - 1)) {
      final result = _engine.handleTypedColon(
        newText,
        cursor,
        indent: indent,
      );
      if (result != null) {
        return TextEditingValue(
          text: result.text,
          selection: TextSelection.collapsed(offset: result.selectionStart),
        );
      }
    }

    // 3. Smart backspace when deleting a leading indentation space.
    if (oldText.length == newText.length + 1 &&
        oldValue.selection.isCollapsed &&
        oldValue.selection.baseOffset == cursor + 1 &&
        oldText[cursor] == ' ' &&
        newText.substring(0, cursor) == oldText.substring(0, cursor) &&
        newText.substring(cursor) == oldText.substring(cursor + 1)) {
      final result = _engine.handleBackspace(
        oldText,
        oldValue.selection.baseOffset,
        indent: indent,
      );
      if (result != null) {
        return TextEditingValue(
          text: result.text,
          selection: TextSelection.collapsed(offset: result.selectionStart),
        );
      }
    }

    return newValue;
  }
}

class QudsPadCodeEditor extends StatefulWidget {
  const QudsPadCodeEditor({
    super.key,
    required this.controller,
    required this.isDark,
    required this.errorLines,
    required this.onRunShortcut,
    required this.onChanged,
  });

  final QudsHighlightController controller;
  final bool isDark;
  final Set<int> errorLines;
  final VoidCallback onRunShortcut;
  final ValueChanged<String> onChanged;

  @override
  State<QudsPadCodeEditor> createState() => _QudsPadCodeEditorState();
}

class _QudsPadCodeEditorState extends State<QudsPadCodeEditor> {
  final ScrollController _editorScroll = ScrollController();
  final ScrollController _gutterScroll = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final QudsEditorEngine _engine = QudsEditorEngine();
  late final QudsSmartIndentFormatter _indentFormatter =
      QudsSmartIndentFormatter(engine: _engine);

  @override
  void initState() {
    super.initState();
    _editorScroll.addListener(_syncGutter);
  }

  void _syncGutter() {
    if (_gutterScroll.hasClients &&
        _gutterScroll.offset != _editorScroll.offset) {
      _gutterScroll.jumpTo(
        _editorScroll.offset.clamp(0.0, _gutterScroll.position.maxScrollExtent),
      );
    }
  }

  @override
  void dispose() {
    _editorScroll.removeListener(_syncGutter);
    _editorScroll.dispose();
    _gutterScroll.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _applyTab({required bool outdent}) {
    final sel = widget.controller.selection;
    if (!sel.isValid) return;
    final res = _engine.handleTab(
      widget.controller.text,
      sel.start,
      sel.end,
      outdent: outdent,
    );
    widget.controller.value = TextEditingValue(
      text: res.text,
      selection: TextSelection(
        baseOffset: res.selectionStart,
        extentOffset: res.selectionEnd,
      ),
    );
    widget.onChanged(res.text);
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0B1220) : const Color(0xFFFFFFFF);
    final gutterBg =
        widget.isDark ? const Color(0xFF0E1729) : const Color(0xFFF8FAFC);
    final borderColor =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final lineNumColor =
        widget.isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    final lineCount = '\n'.allMatches(widget.controller.text).length + 1;
    const fontSize = 13.5;
    const lineHeight = 1.55;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Focus(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            final isMetaOrCtrl = HardwareKeyboard.instance.isControlPressed ||
                HardwareKeyboard.instance.isMetaPressed;
            if (isMetaOrCtrl && event.logicalKey == LogicalKeyboardKey.enter) {
              widget.onRunShortcut();
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.tab) {
              _applyTab(outdent: HardwareKeyboard.instance.isShiftPressed);
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: Container(
          color: bg,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 48,
                decoration: BoxDecoration(
                  color: gutterBg,
                  border: Border(right: BorderSide(color: borderColor)),
                ),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(scrollbars: false),
                  child: SingleChildScrollView(
                    controller: _gutterScroll,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var ln = 1; ln <= lineCount; ln++)
                          Container(
                            height: fontSize * lineHeight,
                            padding: const EdgeInsets.only(right: 10),
                            alignment: Alignment.centerRight,
                            decoration: widget.errorLines.contains(ln)
                                ? BoxDecoration(
                                    color: const Color(0xFFEF4444)
                                        .withValues(alpha: 0.16),
                                  )
                                : null,
                            child: Text(
                              '$ln',
                              style: TextStyle(
                                fontFamily: 'JetBrains Mono',
                                fontSize: 12,
                                height: lineHeight,
                                color: widget.errorLines.contains(ln)
                                    ? const Color(0xFFF87171)
                                    : lineNumColor,
                                fontWeight: widget.errorLines.contains(ln)
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    var maxCols = 40;
                    for (final ln in widget.controller.text.split('\n')) {
                      if (ln.length > maxCols) maxCols = ln.length;
                    }
                    final contentWidth = (maxCols * 8.6 + 64)
                        .clamp(constraints.maxWidth, 2400.0);
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: contentWidth,
                        height: constraints.maxHeight,
                        child: TextField(
                          key: const Key('qudspad_code_field'),
                          controller: widget.controller,
                          focusNode: _focusNode,
                          scrollController: _editorScroll,
                          inputFormatters: [_indentFormatter],
                          maxLines: null,
                          expands: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: TextInputType.multiline,
                          cursorColor: const Color(0xFF10B981),
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: fontSize,
                            height: lineHeight,
                            color: widget.isDark
                                ? const Color(0xFFE2E8F0)
                                : const Color(0xFF0F172A),
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                          ),
                          onChanged: widget.onChanged,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
