/// VS Code-inspired editor helpers, painters, overlays, and pure text
/// operations shared by `QudsCodeEditorView` (Quds IDE & Quds Studio).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';

/// Imperative controller & telemetry handle for [QudsCodeEditorView].
///
/// Allows host workbenches (like Quds IDE) to jump to lines, summon Find/Replace,
/// control minimap/word-wrap/zoom, run line operations, and subscribe to live
/// cursor (`Ln`, `Col`, `selected`) telemetry for the VS Code Status Bar.
class QudsCodeEditorHandle extends ChangeNotifier {
  int _cursorLine = 1;
  int _cursorColumn = 1;
  int _selectionLength = 0;
  int _totalLines = 1;
  double _fontSize = 13.0;
  bool _wordWrap = false;
  bool _showMinimap = false;
  bool _findOpen = false;

  int get cursorLine => _cursorLine;
  int get cursorColumn => _cursorColumn;
  int get selectionLength => _selectionLength;
  int get totalLines => _totalLines;
  double get fontSize => _fontSize;
  bool get wordWrap => _wordWrap;
  bool get showMinimap => _showMinimap;
  bool get findOpen => _findOpen;

  void Function(int line, {int column})? _jumpToLine;
  void Function({bool replace})? _openFind;
  VoidCallback? _closeFind;
  VoidCallback? _toggleMinimap;
  VoidCallback? _toggleWordWrap;
  VoidCallback? _zoomIn;
  VoidCallback? _zoomOut;
  VoidCallback? _resetZoom;
  void Function({bool up})? _duplicateLine;
  void Function({bool up})? _moveLine;
  VoidCallback? _deleteLine;
  VoidCallback? _selectLine;
  VoidCallback? _showHover;

  void attach({
    required void Function(int line, {int column}) jumpToLine,
    required void Function({bool replace}) openFind,
    required VoidCallback closeFind,
    required VoidCallback toggleMinimap,
    required VoidCallback toggleWordWrap,
    required VoidCallback zoomIn,
    required VoidCallback zoomOut,
    required VoidCallback resetZoom,
    required void Function({bool up}) duplicateLine,
    required void Function({bool up}) moveLine,
    required VoidCallback deleteLine,
    required VoidCallback selectLine,
    required VoidCallback showHover,
  }) {
    _jumpToLine = jumpToLine;
    _openFind = openFind;
    _closeFind = closeFind;
    _toggleMinimap = toggleMinimap;
    _toggleWordWrap = toggleWordWrap;
    _zoomIn = zoomIn;
    _zoomOut = zoomOut;
    _resetZoom = resetZoom;
    _duplicateLine = duplicateLine;
    _moveLine = moveLine;
    _deleteLine = deleteLine;
    _selectLine = selectLine;
    _showHover = showHover;
  }

  void detach() {
    _jumpToLine = null;
    _openFind = null;
    _closeFind = null;
    _toggleMinimap = null;
    _toggleWordWrap = null;
    _zoomIn = null;
    _zoomOut = null;
    _resetZoom = null;
    _duplicateLine = null;
    _moveLine = null;
    _deleteLine = null;
    _selectLine = null;
    _showHover = null;
  }

  void updateState({
    int? cursorLine,
    int? cursorColumn,
    int? selectionLength,
    int? totalLines,
    double? fontSize,
    bool? wordWrap,
    bool? showMinimap,
    bool? findOpen,
  }) {
    var changed = false;
    if (cursorLine != null && cursorLine != _cursorLine) {
      _cursorLine = cursorLine;
      changed = true;
    }
    if (cursorColumn != null && cursorColumn != _cursorColumn) {
      _cursorColumn = cursorColumn;
      changed = true;
    }
    if (selectionLength != null && selectionLength != _selectionLength) {
      _selectionLength = selectionLength;
      changed = true;
    }
    if (totalLines != null && totalLines != _totalLines) {
      _totalLines = totalLines;
      changed = true;
    }
    if (fontSize != null && fontSize != _fontSize) {
      _fontSize = fontSize;
      changed = true;
    }
    if (wordWrap != null && wordWrap != _wordWrap) {
      _wordWrap = wordWrap;
      changed = true;
    }
    if (showMinimap != null && showMinimap != _showMinimap) {
      _showMinimap = showMinimap;
      changed = true;
    }
    if (findOpen != null && findOpen != _findOpen) {
      _findOpen = findOpen;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void jumpToLine(int line, {int column = 1}) =>
      _jumpToLine?.call(line, column: column);
  void openFind({bool replace = false}) => _openFind?.call(replace: replace);
  void closeFind() => _closeFind?.call();
  void toggleMinimap() => _toggleMinimap?.call();
  void toggleWordWrap() => _toggleWordWrap?.call();
  void zoomIn() => _zoomIn?.call();
  void zoomOut() => _zoomOut?.call();
  void resetZoom() => _resetZoom?.call();
  void duplicateLine({bool up = false}) => _duplicateLine?.call(up: up);
  void moveLine({bool up = false}) => _moveLine?.call(up: up);
  void deleteLine() => _deleteLine?.call();
  void selectLine() => _selectLine?.call();
  void showHoverAtCaret() => _showHover?.call();
}

/// Computes 1-based `(line, column)` for a UTF-16 [offset] in [text].
(int line, int column) computeCursorLineColumn(String text, int offset) {
  final safe = offset.clamp(0, text.length);
  var line = 1;
  var col = 1;
  for (var i = 0; i < safe; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      line++;
      col = 1;
    } else {
      col++;
    }
  }
  return (line, col);
}

/// Computes the UTF-16 offset for 1-based [line] and [column].
int offsetForLineColumn(String text, int line, {int column = 1}) {
  final targetLine = math.max(1, line);
  final targetCol = math.max(1, column);
  var curLine = 1;
  var i = 0;
  while (i < text.length && curLine < targetLine) {
    if (text.codeUnitAt(i) == 0x0A) {
      curLine++;
    }
    i++;
  }
  var col = 1;
  while (i < text.length && text.codeUnitAt(i) != 0x0A && col < targetCol) {
    i++;
    col++;
  }
  return i.clamp(0, text.length);
}

bool _isIdentChar(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F;

/// Extracts the identifier at [offset] (or `null` if caret is not on one).
String? extractIdentifierAt(String text, int offset) {
  if (text.isEmpty) return null;
  final safe = offset.clamp(0, text.length);
  var start = safe;
  var end = safe;
  if (start > 0 &&
      (start == text.length || !_isIdentChar(text.codeUnitAt(start)))) {
    if (_isIdentChar(text.codeUnitAt(start - 1))) {
      start--;
      end = start + 1;
    } else {
      return null;
    }
  } else if (start < text.length && !_isIdentChar(text.codeUnitAt(start))) {
    return null;
  }
  while (start > 0 && _isIdentChar(text.codeUnitAt(start - 1))) {
    start--;
  }
  while (end < text.length && _isIdentChar(text.codeUnitAt(end))) {
    end++;
  }
  if (end - start < 2) return null;
  final word = text.substring(start, end);
  // Skip pure numbers
  final first = word.codeUnitAt(0);
  if (first >= 0x30 && first <= 0x39) return null;
  return word;
}

/// Finds all whole-word occurrences of the identifier under [caretOffset].
/// Returns empty when fewer than 2 occurrences exist (matching VS Code).
List<(int, int)> findWordOccurrences(String text, int caretOffset) {
  final word = extractIdentifierAt(text, caretOffset);
  if (word == null) return const [];
  final out = <(int, int)>[];
  var idx = 0;
  final wLen = word.length;
  while (idx <= text.length - wLen) {
    final hit = text.indexOf(word, idx);
    if (hit < 0) break;
    final leftOk = hit == 0 || !_isIdentChar(text.codeUnitAt(hit - 1));
    final rightOk =
        hit + wLen >= text.length || !_isIdentChar(text.codeUnitAt(hit + wLen));
    if (leftOk && rightOk) {
      out.add((hit, hit + wLen));
      if (out.length > 200) break;
    }
    idx = hit + wLen;
  }
  return out.length >= 2 ? out : const [];
}

/// Finds the matching bracket pair (`()`, `[]`, `{}`) at or immediately before
/// [caretOffset]. Returns `(openIndex, closeIndex)` or `null`.
(int, int)? findMatchingBracketPair(String text, int caretOffset) {
  if (text.isEmpty) return null;
  const openToClose = {0x28: 0x29, 0x5B: 0x5D, 0x7B: 0x7D};
  const closeToOpen = {0x29: 0x28, 0x5D: 0x5B, 0x7D: 0x7B};

  final candidates = <int>[];
  if (caretOffset > 0 && caretOffset <= text.length) {
    candidates.add(caretOffset - 1);
  }
  if (caretOffset >= 0 && caretOffset < text.length) {
    candidates.add(caretOffset);
  }

  for (final pos in candidates) {
    final ch = text.codeUnitAt(pos);
    final closeTarget = openToClose[ch];
    if (closeTarget != null) {
      var depth = 0;
      for (var i = pos; i < text.length; i++) {
        final c = text.codeUnitAt(i);
        if (c == ch) {
          depth++;
        } else if (c == closeTarget) {
          depth--;
          if (depth == 0) return (pos, i);
        }
      }
    }
    final openTarget = closeToOpen[ch];
    if (openTarget != null) {
      var depth = 0;
      for (var i = pos; i >= 0; i--) {
        final c = text.codeUnitAt(i);
        if (c == ch) {
          depth++;
        } else if (c == openTarget) {
          depth--;
          if (depth == 0) return (i, pos);
        }
      }
    }
  }
  return null;
}

/// Finds all matches of [query] in [text], supporting Case-Sensitive and Regex.
List<(int, int)> findTextMatches(
  String text,
  String query, {
  bool caseSensitive = false,
  bool useRegex = false,
}) {
  if (query.isEmpty || text.isEmpty) return const [];
  final out = <(int, int)>[];
  if (useRegex) {
    try {
      final rx = RegExp(query, caseSensitive: caseSensitive, multiLine: true);
      for (final m in rx.allMatches(text)) {
        if (m.end > m.start) {
          out.add((m.start, m.end));
          if (out.length >= 2000) break;
        }
      }
    } on FormatException {
      return const [];
    }
    return out;
  }
  final haystack = caseSensitive ? text : text.toLowerCase();
  final needle = caseSensitive ? query : query.toLowerCase();
  var idx = 0;
  while (idx <= haystack.length - needle.length) {
    final hit = haystack.indexOf(needle, idx);
    if (hit < 0) break;
    out.add((hit, hit + needle.length));
    if (out.length >= 2000) break;
    idx = hit + needle.length;
  }
  return out;
}

/// VS Code `Alt+Up` / `Alt+Down`: moves the current line (or selected lines)
/// one line up or down while preserving selection relative offsets.
QudsEditResult? moveLinesOperation(
  String text,
  int selStart,
  int selEnd, {
  required bool up,
}) {
  final s = math.min(selStart, selEnd).clamp(0, text.length);
  final e = math.max(selStart, selEnd).clamp(0, text.length);
  final lines = text.split('\n');
  final (startLine1, _) = computeCursorLineColumn(text, s);
  final effectiveEnd = (e > s && e > 0 && text.codeUnitAt(e - 1) == 0x0A)
      ? e - 1
      : e;
  final (endLine1, _) = computeCursorLineColumn(text, effectiveEnd);
  final startIdx = startLine1 - 1;
  final endIdx = endLine1 - 1;

  if (up) {
    if (startIdx <= 0) return null;
    final swapLine = lines[startIdx - 1];
    final delta = -(swapLine.length + 1);
    final block = lines.sublist(startIdx, endIdx + 1);
    lines.replaceRange(startIdx - 1, endIdx + 1, [...block, swapLine]);
    final newText = lines.join('\n');
    return QudsEditResult(
      text: newText,
      selectionStart: (s + delta).clamp(0, newText.length),
      selectionEnd: (e + delta).clamp(0, newText.length),
    );
  } else {
    if (endIdx >= lines.length - 1) return null;
    final swapLine = lines[endIdx + 1];
    final delta = swapLine.length + 1;
    final block = lines.sublist(startIdx, endIdx + 1);
    lines.replaceRange(startIdx, endIdx + 2, [swapLine, ...block]);
    final newText = lines.join('\n');
    return QudsEditResult(
      text: newText,
      selectionStart: (s + delta).clamp(0, newText.length),
      selectionEnd: (e + delta).clamp(0, newText.length),
    );
  }
}

/// VS Code `Alt+Shift+Up` / `Alt+Shift+Down`: duplicates the current line or
/// selected block of lines cleanly.
QudsEditResult duplicateLinesOperation(
  String text,
  int selStart,
  int selEnd, {
  required bool up,
}) {
  final s = math.min(selStart, selEnd).clamp(0, text.length);
  final e = math.max(selStart, selEnd).clamp(0, text.length);
  final lines = text.split('\n');
  final (startLine1, _) = computeCursorLineColumn(text, s);
  final effectiveEnd = (e > s && e > 0 && text.codeUnitAt(e - 1) == 0x0A)
      ? e - 1
      : e;
  final (endLine1, _) = computeCursorLineColumn(text, effectiveEnd);
  final startIdx = startLine1 - 1;
  final endIdx = endLine1 - 1;
  final block = lines.sublist(startIdx, endIdx + 1);
  final blockStr = block.join('\n');
  lines.insertAll(endIdx + 1, block);
  final newText = lines.join('\n');
  if (up) {
    return QudsEditResult(
      text: newText,
      selectionStart: s.clamp(0, newText.length),
      selectionEnd: e.clamp(0, newText.length),
    );
  }
  final shift = blockStr.length + 1;
  return QudsEditResult(
    text: newText,
    selectionStart: (s + shift).clamp(0, newText.length),
    selectionEnd: (e + shift).clamp(0, newText.length),
  );
}

/// VS Code `Ctrl+Shift+K`: deletes the current line or all selected lines.
QudsEditResult deleteLinesOperation(String text, int selStart, int selEnd) {
  final s = math.min(selStart, selEnd).clamp(0, text.length);
  final e = math.max(selStart, selEnd).clamp(0, text.length);
  final lines = text.split('\n');
  final (startLine1, _) = computeCursorLineColumn(text, s);
  final effectiveEnd = (e > s && e > 0 && text.codeUnitAt(e - 1) == 0x0A)
      ? e - 1
      : e;
  final (endLine1, _) = computeCursorLineColumn(text, effectiveEnd);
  final startIdx = startLine1 - 1;
  final endIdx = endLine1 - 1;
  lines.removeRange(startIdx, endIdx + 1);
  if (lines.isEmpty) {
    return const QudsEditResult(text: '', selectionStart: 0);
  }
  final newText = lines.join('\n');
  final targetLine = math.min(startIdx + 1, lines.length);
  final newCaret = offsetForLineColumn(newText, targetLine, column: 1);
  return QudsEditResult(text: newText, selectionStart: newCaret);
}

/// VS Code `Ctrl+L`: selects the current line (including newline), or extends
/// to the next line if already selecting full line(s).
TextSelection selectLineOperation(String text, int selStart, int selEnd) {
  if (text.isEmpty) return const TextSelection.collapsed(offset: 0);
  final s = math.min(selStart, selEnd).clamp(0, text.length);
  final e = math.max(selStart, selEnd).clamp(0, text.length);
  final lineStart = s == 0 ? 0 : text.lastIndexOf('\n', s - 1) + 1;
  final searchFrom = (e > s && e < text.length && text.codeUnitAt(e - 1) == 0x0A)
      ? e
      : e;
  final nextNl = text.indexOf('\n', searchFrom);
  final lineEnd = nextNl >= 0 ? nextNl + 1 : text.length;
  return TextSelection(baseOffset: lineStart, extentOffset: lineEnd);
}

/// Applies background overlay highlights (find matches, bracket pairs, word
/// occurrences) cleanly on top of any language's syntax [TextSpan].
TextSpan applySpanOverlays(
  TextSpan root, {
  required List<(int, int)> findMatches,
  required int activeFindIndex,
  required (int, int)? matchedBrackets,
  required List<(int, int)> wordOccurrences,
  required bool isDark,
}) {
  if (findMatches.isEmpty &&
      matchedBrackets == null &&
      wordOccurrences.isEmpty) {
    return root;
  }

  // Collect colored highlight intervals (later entries take higher priority).
  final intervals = <(int start, int end, Color bg)>[];
  final wordBg = isDark
      ? const Color(0xFF3A4D6B).withValues(alpha: 0.45)
      : const Color(0xFFBAE6FD).withValues(alpha: 0.55);
  final bracketBg = isDark
      ? const Color(0xFF0E639C).withValues(alpha: 0.65)
      : const Color(0xFF93C5FD).withValues(alpha: 0.72);
  final matchBg = isDark
      ? const Color(0xFF9A6700).withValues(alpha: 0.55)
      : const Color(0xFFFDE68A).withValues(alpha: 0.85);
  final activeMatchBg = isDark
      ? const Color(0xFFD97706).withValues(alpha: 0.88)
      : const Color(0xFFF59E0B).withValues(alpha: 0.90);

  for (final w in wordOccurrences) {
    intervals.add((w.$1, w.$2, wordBg));
  }
  if (matchedBrackets != null) {
    intervals.add((matchedBrackets.$1, matchedBrackets.$1 + 1, bracketBg));
    intervals.add((matchedBrackets.$2, matchedBrackets.$2 + 1, bracketBg));
  }
  for (var i = 0; i < findMatches.length; i++) {
    final m = findMatches[i];
    intervals.add((m.$1, m.$2, i == activeFindIndex ? activeMatchBg : matchBg));
  }

  // Flatten root TextSpan into leaf (text, style) pairs.
  final leaves = <(String, TextStyle?)>[];
  void collect(InlineSpan span, TextStyle? inherited) {
    if (span is TextSpan) {
      final merged =
          inherited == null ? span.style : inherited.merge(span.style);
      if (span.text != null && span.text!.isNotEmpty) {
        leaves.add((span.text!, merged));
      }
      if (span.children != null) {
        for (final child in span.children!) {
          collect(child, merged);
        }
      }
    }
  }

  collect(root, root.style);

  // Split leaves only at overlay boundaries that intersect them.
  final out = <TextSpan>[];
  var cursor = 0;
  for (final (chunk, style) in leaves) {
    final chunkStart = cursor;
    final chunkEnd = cursor + chunk.length;
    cursor = chunkEnd;

    final cuts = <int>{chunkStart, chunkEnd};
    var intersects = false;
    for (final iv in intervals) {
      if (iv.$1 < chunkEnd && iv.$2 > chunkStart) {
        intersects = true;
        cuts.add(iv.$1.clamp(chunkStart, chunkEnd));
        cuts.add(iv.$2.clamp(chunkStart, chunkEnd));
      }
    }
    if (!intersects) {
      out.add(TextSpan(text: chunk, style: style));
      continue;
    }

    final sorted = cuts.toList()..sort();
    for (var k = 0; k + 1 < sorted.length; k++) {
      final segStart = sorted[k];
      final segEnd = sorted[k + 1];
      if (segEnd <= segStart) continue;
      Color? bg;
      for (final iv in intervals) {
        if (iv.$1 <= segStart && iv.$2 >= segEnd) {
          bg = iv.$3;
        }
      }
      final sub = chunk.substring(segStart - chunkStart, segEnd - chunkStart);
      out.add(TextSpan(
        text: sub,
        style: bg == null
            ? style
            : (style ?? const TextStyle()).copyWith(backgroundColor: bg),
      ));
    }
  }
  return TextSpan(style: root.style, children: out);
}

/// Paints VS Code-style Active Line highlight, Paused Line highlight, and
/// crisp vertical 2-space Indent Guides behind the code text field.
class QudsEditorGuidesPainter extends CustomPainter {
  const QudsEditorGuidesPainter({
    required this.text,
    required this.activeLine,
    required this.pausedLine,
    required this.rowHeight,
    required this.charWidth,
    required this.horizontalPadding,
    required this.activeLineColor,
    required this.pausedLineColor,
    required this.indentGuideColor,
    required this.activeIndentGuideColor,
    required this.wordWrap,
  });

  final String text;
  final int activeLine;
  final int? pausedLine;
  final double rowHeight;
  final double charWidth;
  final double horizontalPadding;
  final Color activeLineColor;
  final Color pausedLineColor;
  final Color indentGuideColor;
  final Color activeIndentGuideColor;
  final bool wordWrap;

  @override
  void paint(Canvas canvas, Size size) {
    if (wordWrap || rowHeight <= 0) return;

    // 1. Active line highlight band (full width)
    if (activeLine >= 1) {
      final y = (activeLine - 1) * rowHeight;
      if (y < size.height) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, rowHeight),
          Paint()..color = activeLineColor,
        );
      }
    }

    // 2. Paused debugger line highlight band
    if (pausedLine != null && pausedLine! >= 1) {
      final y = (pausedLine! - 1) * rowHeight;
      if (y < size.height) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, rowHeight),
          Paint()..color = pausedLineColor,
        );
      }
    }

    // 3. Vertical 2-space Indent Guides (exact VS Code style)
    final lines = text.split('\n');
    final guidePaint = Paint()
      ..color = indentGuideColor
      ..strokeWidth = 1.0;
    final activeGuidePaint = Paint()
      ..color = activeIndentGuideColor
      ..strokeWidth = 1.0;

    final activeIdx =
        (activeLine - 1).clamp(0, math.max(0, lines.length - 1)).toInt();
    final activeIndent =
        lines.isEmpty ? 0 : _leadingSpaces(lines[activeIdx]) ~/ 2;

    for (var i = 0; i < lines.length; i++) {
      final ln = lines[i];
      if (ln.trim().isEmpty) continue;
      final spaces = _leadingSpaces(ln);
      final levels = spaces ~/ 2;
      if (levels <= 0) continue;
      final yTop = i * rowHeight;
      final yBot = yTop + rowHeight;
      if (yTop > size.height) break;
      for (var lvl = 1; lvl <= levels; lvl++) {
        final x = horizontalPadding + (lvl - 1) * 2 * charWidth + 0.5;
        final isActiveScope =
            lvl == activeIndent && (i - activeIdx).abs() <= 14;
        canvas.drawLine(
          Offset(x, yTop),
          Offset(x, yBot),
          isActiveScope ? activeGuidePaint : guidePaint,
        );
      }
    }
  }

  static int _leadingSpaces(String line) {
    var n = 0;
    for (var i = 0; i < line.length; i++) {
      final c = line.codeUnitAt(i);
      if (c == 0x20) {
        n++;
      } else if (c == 0x09) {
        n += 2;
      } else {
        break;
      }
    }
    return n;
  }

  @override
  bool shouldRepaint(covariant QudsEditorGuidesPainter old) =>
      old.text != text ||
      old.activeLine != activeLine ||
      old.pausedLine != pausedLine ||
      old.rowHeight != rowHeight ||
      old.charWidth != charWidth ||
      old.activeLineColor != activeLineColor ||
      old.wordWrap != wordWrap;
}

/// Interactive right-side VS Code Minimap widget.
class QudsEditorMinimap extends StatelessWidget {
  const QudsEditorMinimap({
    super.key,
    required this.text,
    required this.palette,
    required this.activeLine,
    required this.breakpoints,
    required this.errorLines,
    required this.warningLines,
    required this.findMatchLines,
    required this.scrollController,
    required this.rowHeight,
    required this.viewportHeight,
  });

  final String text;
  final QudsEditorThemePalette palette;
  final int activeLine;
  final Set<int> breakpoints;
  final Set<int> errorLines;
  final Set<int> warningLines;
  final Set<int> findMatchLines;
  final ScrollController scrollController;
  final double rowHeight;
  final double viewportHeight;

  void _scrubToY(double localY, double minimapHeight, int lineCount) {
    if (!scrollController.hasClients || minimapHeight <= 0) return;
    final maxScroll = scrollController.position.maxScrollExtent;
    if (maxScroll <= 0) return;
    final totalMiniHeight = math.min(minimapHeight, lineCount * 2.6 + 8.0);
    final ratio = (localY / math.max(1.0, totalMiniHeight)).clamp(0.0, 1.0);
    scrollController.jumpTo(ratio * maxScroll);
  }

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.hasBoundedHeight && constraints.maxHeight > 0
            ? constraints.maxHeight
            : math.max(0.0, viewportHeight);
        if (h < 12) return const SizedBox(width: 74);
        return GestureDetector(
          key: const Key('editor_minimap'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _scrubToY(d.localPosition.dy, h, lines.length),
          onVerticalDragUpdate: (d) =>
              _scrubToY(d.localPosition.dy, h, lines.length),
          child: Container(
            width: 74,
            height: h,
            decoration: BoxDecoration(
              color: Color(palette.gutterBackground),
              border: Border(
                left: BorderSide(
                  color: Color(palette.gutterForeground).withValues(alpha: 0.2),
                ),
              ),
            ),
            child: AnimatedBuilder(
              animation: scrollController,
              builder: (context, _) {
                final scrollOffset = scrollController.hasClients
                    ? scrollController.offset
                    : 0.0;
                return CustomPaint(
                  size: Size(74, h),
                  painter: _MinimapPainter(
                    lines: lines,
                    palette: palette,
                    activeLine: activeLine,
                    breakpoints: breakpoints,
                    errorLines: errorLines,
                    warningLines: warningLines,
                    findMatchLines: findMatchLines,
                    scrollOffset: scrollOffset,
                    rowHeight: rowHeight,
                    viewportHeight: h,
                    isDark: isDark,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _MinimapPainter extends CustomPainter {
  const _MinimapPainter({
    required this.lines,
    required this.palette,
    required this.activeLine,
    required this.breakpoints,
    required this.errorLines,
    required this.warningLines,
    required this.findMatchLines,
    required this.scrollOffset,
    required this.rowHeight,
    required this.viewportHeight,
    required this.isDark,
  });

  final List<String> lines;
  final QudsEditorThemePalette palette;
  final int activeLine;
  final Set<int> breakpoints;
  final Set<int> errorLines;
  final Set<int> warningLines;
  final Set<int> findMatchLines;
  final double scrollOffset;
  final double rowHeight;
  final double viewportHeight;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height < 12 || size.width < 12) return;
    final totalLines = math.max(1, lines.length);
    final step =
        math.max(1.0, math.min(2.6, (size.height - 8.0) / totalLines));
    final strokeH = math.max(1.2, step * 0.65);

    // Viewport slider highlight
    final totalDocHeight = totalLines * rowHeight;
    if (totalDocHeight > 0) {
      final miniTotal = totalLines * step;
      final vpTop = (scrollOffset / totalDocHeight) * miniTotal;
      final vpH = math.max(
        18.0,
        math.min(
            size.height, math.min(miniTotal, (viewportHeight / totalDocHeight) * miniTotal)),
      );
      final maxTop = math.max(0.0, size.height - vpH);
      canvas.drawRect(
        Rect.fromLTWH(0, vpTop.clamp(0.0, maxTop), size.width, vpH),
        Paint()
          ..color = (isDark ? Colors.white : Colors.black)
              .withValues(alpha: isDark ? 0.08 : 0.06),
      );
    }

    final kwColor = Color(palette.colorFor(QudsTokenCategory.keyword))
        .withValues(alpha: 0.72);
    final commentColor = Color(palette.colorFor(QudsTokenCategory.comment))
        .withValues(alpha: 0.52);
    final fgColor = Color(palette.foreground).withValues(alpha: 0.42);
    final strColor = Color(palette.colorFor(QudsTokenCategory.string))
        .withValues(alpha: 0.62);

    for (var i = 0; i < lines.length; i++) {
      final lineNo = i + 1;
      final y = 4.0 + i * step;
      if (y > size.height - 2) break;

      if (lineNo == activeLine) {
        canvas.drawRect(
          Rect.fromLTWH(0, y - 0.5, size.width, math.max(2.2, step)),
          Paint()
            ..color = Color(palette.colorFor(QudsTokenCategory.keyword))
                .withValues(alpha: 0.22),
        );
      }

      final raw = lines[i];
      final trimmed = raw.trimLeft();
      if (trimmed.isNotEmpty) {
        final indent = raw.length - trimmed.length;
        final x = (6.0 + indent * 0.7).clamp(6.0, size.width - 14.0);
        final w = (trimmed.length * 0.68).clamp(3.0, size.width - x - 8.0);
        final Color col;
        if (trimmed.startsWith('#') || trimmed.startsWith('//')) {
          col = commentColor;
        } else if (trimmed.startsWith('class ') ||
            trimmed.startsWith('use ') ||
            trimmed.startsWith('if ') ||
            trimmed.startsWith('for ') ||
            trimmed.startsWith('return') ||
            trimmed.endsWith(':')) {
          col = kwColor;
        } else if (trimmed.contains('"')) {
          col = strColor;
        } else {
          col = fgColor;
        }
        canvas.drawRect(
          Rect.fromLTWH(x, y, w, strokeH),
          Paint()..color = col,
        );
      }

      // Overview ruler ticks on the right edge (errors, warnings, matches, breakpoints)
      if (errorLines.contains(lineNo)) {
        canvas.drawRect(
          Rect.fromLTWH(size.width - 5, y, 4, math.max(2.5, step)),
          Paint()..color = const Color(0xFFEF4444),
        );
      } else if (warningLines.contains(lineNo)) {
        canvas.drawRect(
          Rect.fromLTWH(size.width - 5, y, 4, math.max(2.0, step)),
          Paint()..color = const Color(0xFFF59E0B),
        );
      }
      if (findMatchLines.contains(lineNo)) {
        canvas.drawRect(
          Rect.fromLTWH(size.width - 10, y, 4, math.max(2.2, step)),
          Paint()..color = const Color(0xFFEAB308),
        );
      }
      if (breakpoints.contains(lineNo)) {
        canvas.drawCircle(
          Offset(3, y + strokeH * 0.5),
          2.0,
          Paint()..color = Color(palette.breakpointColor),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter old) => true;
}

/// VS Code-style floating Find & Replace widget anchored top-right in the editor.
class QudsEditorFindBar extends StatelessWidget {
  const QudsEditorFindBar({
    super.key,
    required this.findController,
    required this.replaceController,
    required this.findFocusNode,
    required this.showReplace,
    required this.caseSensitive,
    required this.useRegex,
    required this.matchCount,
    required this.activeMatchIndex,
    required this.isDark,
    required this.isArabic,
    required this.onToggleReplace,
    required this.onToggleCase,
    required this.onToggleRegex,
    required this.onNext,
    required this.onPrev,
    required this.onReplaceOne,
    required this.onReplaceAll,
    required this.onClose,
  });

  final TextEditingController findController;
  final TextEditingController replaceController;
  final FocusNode findFocusNode;
  final bool showReplace;
  final bool caseSensitive;
  final bool useRegex;
  final int matchCount;
  final int activeMatchIndex;
  final bool isDark;
  final bool isArabic;
  final VoidCallback onToggleReplace;
  final VoidCallback onToggleCase;
  final VoidCallback onToggleRegex;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final VoidCallback onReplaceOne;
  final VoidCallback onReplaceAll;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF252526) : const Color(0xFFF3F3F3);
    final inputBg = isDark ? const Color(0xFF3C3C3C) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF454545) : const Color(0xFFCBD5E1);
    final fg = isDark ? const Color(0xFFCCCCCC) : const Color(0xFF1E293B);
    final muted = isDark ? const Color(0xFF8C8C8C) : const Color(0xFF64748B);
    final accent = const Color(0xFF007ACC);

    final statusText = findController.text.isEmpty
        ? ''
        : (matchCount == 0
            ? (isArabic ? 'لا نتائج' : 'No results')
            : '${activeMatchIndex + 1} / $matchCount');

    Widget toggleBtn({
      required Key key,
      required String label,
      required bool active,
      required VoidCallback onTap,
      required String tooltip,
    }) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: active ? accent.withValues(alpha: 0.28) : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: active ? accent : Colors.transparent,
                width: 1,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: active ? (isDark ? Colors.white : accent) : muted,
              ),
            ),
          ),
        ),
      );
    }

    return TextFieldTapRegion(
      child: Material(
        color: Colors.transparent,
        child: Container(
          key: const Key('editor_find_bar'),
          width: 356,
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  InkWell(
                    key: const Key('editor_find_toggle_replace'),
                    onTap: onToggleReplace,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        showReplace
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_right_rounded,
                        size: 16,
                        color: fg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: inputBg,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: findController.text.isNotEmpty &&
                                  matchCount == 0
                              ? const Color(0xFFF44747)
                              : border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('editor_find_input'),
                              controller: findController,
                              focusNode: findFocusNode,
                              onSubmitted: (_) => onNext(),
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12,
                                color: fg,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                hintText: isArabic ? 'بحث...' : 'Find',
                                hintStyle:
                                    TextStyle(fontSize: 11.5, color: muted),
                              ),
                            ),
                          ),
                          toggleBtn(
                            key: const Key('editor_find_case_btn'),
                            label: 'Aa',
                            active: caseSensitive,
                            onTap: onToggleCase,
                            tooltip: isArabic
                                ? 'مطابقة حالة الأحرف'
                                : 'Match Case',
                          ),
                          const SizedBox(width: 2),
                          toggleBtn(
                            key: const Key('editor_find_regex_btn'),
                            label: '.*',
                            active: useRegex,
                            onTap: onToggleRegex,
                            tooltip: isArabic
                                ? 'تعبير نمطي (Regex)'
                                : 'Use Regular Expression',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (statusText.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      key: const Key('editor_find_count'),
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10.5,
                        color: matchCount == 0
                            ? const Color(0xFFF44747)
                            : muted,
                      ),
                    ),
                  ],
                  const SizedBox(width: 2),
                  IconButton(
                    key: const Key('editor_find_prev_btn'),
                    onPressed: matchCount > 0 ? onPrev : null,
                    icon: Icon(Icons.arrow_upward_rounded, size: 15, color: fg),
                    tooltip: isArabic ? 'السابق' : 'Previous Match',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 24, minHeight: 24),
                    padding: EdgeInsets.zero,
                  ),
                  IconButton(
                    key: const Key('editor_find_next_btn'),
                    onPressed: matchCount > 0 ? onNext : null,
                    icon:
                        Icon(Icons.arrow_downward_rounded, size: 15, color: fg),
                    tooltip: isArabic ? 'التالي' : 'Next Match',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 24, minHeight: 24),
                    padding: EdgeInsets.zero,
                  ),
                  IconButton(
                    key: const Key('editor_find_close_btn'),
                    onPressed: onClose,
                    icon: Icon(Icons.close_rounded, size: 15, color: muted),
                    tooltip: 'Esc',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 24, minHeight: 24),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
              if (showReplace) ...[
                const SizedBox(height: 5),
                Row(
                  children: [
                    const SizedBox(width: 26),
                    Expanded(
                      child: Container(
                        height: 28,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: inputBg,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: border),
                        ),
                        child: TextField(
                          key: const Key('editor_replace_input'),
                          controller: replaceController,
                          onSubmitted: (_) => onReplaceOne(),
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 12,
                            color: fg,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 6),
                            hintText: isArabic ? 'استبدال بـ...' : 'Replace',
                            hintStyle: TextStyle(fontSize: 11.5, color: muted),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Tooltip(
                      message: isArabic ? 'استبدال' : 'Replace',
                      child: InkWell(
                        key: const Key('editor_replace_one_btn'),
                        onTap: matchCount > 0 ? onReplaceOne : null,
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: inputBg,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: border),
                          ),
                          child: Icon(Icons.find_replace_rounded,
                              size: 14, color: fg),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Tooltip(
                      message: isArabic ? 'استبدال الكل' : 'Replace All',
                      child: InkWell(
                        key: const Key('editor_replace_all_btn'),
                        onTap: matchCount > 0 ? onReplaceAll : null,
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: accent),
                          ),
                          child: Text(
                            isArabic ? 'الكل' : 'All',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// VS Code-style floating Hover Documentation / Peek Card (`Ctrl+K`).
class QudsEditorHoverCard extends StatelessWidget {
  const QudsEditorHoverCard({
    super.key,
    required this.info,
    required this.isDark,
    required this.isArabic,
    required this.onClose,
    this.onGoToDefinition,
  });

  final QudsHoverInfo info;
  final bool isDark;
  final bool isArabic;
  final VoidCallback onClose;
  final VoidCallback? onGoToDefinition;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF252526) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF454545) : const Color(0xFFCBD5E1);
    final fg = isDark ? const Color(0xFFD4D4D4) : const Color(0xFF0F172A);
    final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B);
    return TextFieldTapRegion(
      child: Material(
        color: Colors.transparent,
        child: Container(
          key: const Key('editor_hover_card'),
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.14),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 14, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      info.signature ?? info.title,
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF4FC1FF),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  InkWell(
                    onTap: onClose,
                    child: Icon(Icons.close_rounded, size: 14, color: muted),
                  ),
                ],
              ),
              if (info.documentation.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  info.documentation.trim(),
                  style: TextStyle(fontSize: 11.5, color: fg, height: 1.4),
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (onGoToDefinition != null) ...[
                const SizedBox(height: 8),
                InkWell(
                  key: const Key('editor_hover_goto_def_btn'),
                  onTap: () {
                    onClose();
                    onGoToDefinition!();
                  },
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF007ACC).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: const Color(0xFF007ACC).withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      isArabic
                          ? 'الانتقال للتعريف (F12)'
                          : 'Go to Definition (F12)',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
