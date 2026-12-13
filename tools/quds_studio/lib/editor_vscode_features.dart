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
  bool _showInlayHints = true;
  int _foldedCount = 0;
  int _multiSelectCount = 0;

  int get cursorLine => _cursorLine;
  int get cursorColumn => _cursorColumn;
  int get selectionLength => _selectionLength;
  int get totalLines => _totalLines;
  double get fontSize => _fontSize;
  bool get wordWrap => _wordWrap;
  bool get showMinimap => _showMinimap;
  bool get findOpen => _findOpen;
  bool get showInlayHints => _showInlayHints;
  int get foldedCount => _foldedCount;
  int get multiSelectCount => _multiSelectCount;

  void Function(int line, {int column})? _jumpToLine;
  void Function({bool replace})? _openFind;
  VoidCallback? _closeFind;
  VoidCallback? _toggleMinimap;
  VoidCallback? _toggleWordWrap;
  VoidCallback? _toggleInlayHints;
  VoidCallback? _zoomIn;
  VoidCallback? _zoomOut;
  VoidCallback? _resetZoom;
  void Function({bool up})? _duplicateLine;
  void Function({bool up})? _moveLine;
  VoidCallback? _deleteLine;
  VoidCallback? _selectLine;
  VoidCallback? _showHover;
  VoidCallback? _foldAll;
  VoidCallback? _unfoldAll;
  VoidCallback? _triggerQuickFix;
  VoidCallback? _selectNextOccurrence;
  String Function(String text)? _unfoldText;
  VoidCallback? _expandSelection;
  VoidCallback? _shrinkSelection;
  void Function(int line)? _scrollToTopLine;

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
    VoidCallback? toggleInlayHints,
    VoidCallback? foldAll,
    VoidCallback? unfoldAll,
    VoidCallback? triggerQuickFix,
    VoidCallback? selectNextOccurrence,
    String Function(String text)? unfoldText,
    VoidCallback? expandSelection,
    VoidCallback? shrinkSelection,
    void Function(int line)? scrollToTopLine,
  }) {
    _jumpToLine = jumpToLine;
    _openFind = openFind;
    _closeFind = closeFind;
    _toggleMinimap = toggleMinimap;
    _toggleWordWrap = toggleWordWrap;
    _toggleInlayHints = toggleInlayHints;
    _zoomIn = zoomIn;
    _zoomOut = zoomOut;
    _resetZoom = resetZoom;
    _duplicateLine = duplicateLine;
    _moveLine = moveLine;
    _deleteLine = deleteLine;
    _selectLine = selectLine;
    _showHover = showHover;
    _foldAll = foldAll;
    _unfoldAll = unfoldAll;
    _triggerQuickFix = triggerQuickFix;
    _selectNextOccurrence = selectNextOccurrence;
    _unfoldText = unfoldText;
    _expandSelection = expandSelection;
    _shrinkSelection = shrinkSelection;
    _scrollToTopLine = scrollToTopLine;
  }

  void detach() {
    _jumpToLine = null;
    _openFind = null;
    _closeFind = null;
    _toggleMinimap = null;
    _toggleWordWrap = null;
    _toggleInlayHints = null;
    _zoomIn = null;
    _zoomOut = null;
    _resetZoom = null;
    _duplicateLine = null;
    _moveLine = null;
    _deleteLine = null;
    _selectLine = null;
    _showHover = null;
    _foldAll = null;
    _unfoldAll = null;
    _triggerQuickFix = null;
    _selectNextOccurrence = null;
    _unfoldText = null;
    _expandSelection = null;
    _shrinkSelection = null;
    _scrollToTopLine = null;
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
    bool? showInlayHints,
    int? foldedCount,
    int? multiSelectCount,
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
    if (showInlayHints != null && showInlayHints != _showInlayHints) {
      _showInlayHints = showInlayHints;
      changed = true;
    }
    if (foldedCount != null && foldedCount != _foldedCount) {
      _foldedCount = foldedCount;
      changed = true;
    }
    if (multiSelectCount != null && multiSelectCount != _multiSelectCount) {
      _multiSelectCount = multiSelectCount;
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
  void toggleInlayHints() => _toggleInlayHints?.call();
  void zoomIn() => _zoomIn?.call();
  void zoomOut() => _zoomOut?.call();
  void resetZoom() => _resetZoom?.call();
  void duplicateLine({bool up = false}) => _duplicateLine?.call(up: up);
  void moveLine({bool up = false}) => _moveLine?.call(up: up);
  void deleteLine() => _deleteLine?.call();
  void selectLine() => _selectLine?.call();
  void showHoverAtCaret() => _showHover?.call();
  void foldAll() => _foldAll?.call();
  void unfoldAll() => _unfoldAll?.call();
  void triggerQuickFix() => _triggerQuickFix?.call();
  void selectNextOccurrence() => _selectNextOccurrence?.call();
  String unfoldText(String text) => _unfoldText?.call(text) ?? text;
  void expandSelection() => _expandSelection?.call();
  void shrinkSelection() => _shrinkSelection?.call();
  void scrollToTopLine(int line) => _scrollToTopLine?.call(line);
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
  final effectiveEnd =
      (e > s && e > 0 && text.codeUnitAt(e - 1) == 0x0A) ? e - 1 : e;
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
  final effectiveEnd =
      (e > s && e > 0 && text.codeUnitAt(e - 1) == 0x0A) ? e - 1 : e;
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
  final effectiveEnd =
      (e > s && e > 0 && text.codeUnitAt(e - 1) == 0x0A) ? e - 1 : e;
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
  final searchFrom =
      (e > s && e < text.length && text.codeUnitAt(e - 1) == 0x0A) ? e : e;
  final nextNl = text.indexOf('\n', searchFrom);
  final lineEnd = nextNl >= 0 ? nextNl + 1 : text.length;
  return TextSelection(baseOffset: lineStart, extentOffset: lineEnd);
}

/// Computes Rainbow Bracket Pair foreground color overrides for `()`, `[]`, `{}`
/// skipping string literals and comments.
Map<int, Color> computeRainbowBracketColors(String text,
    {required bool isDark}) {
  final palette = isDark
      ? const [Color(0xFFFFD700), Color(0xFFDA70D6), Color(0xFF179FFF)]
      : const [Color(0xFFB45309), Color(0xFF9333EA), Color(0xFF0284C7)];
  final out = <int, Color>{};
  var depth = 0;
  var inSingle = false;
  var inDouble = false;
  var inLineComment = false;

  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c == 0x0A) {
      inLineComment = false;
      inSingle = false;
      inDouble = false;
      continue;
    }
    if (inLineComment) continue;
    if (!inSingle && !inDouble) {
      if (c == 0x23 ||
          (c == 0x2F &&
              i + 1 < text.length &&
              text.codeUnitAt(i + 1) == 0x2F)) {
        inLineComment = true;
        continue;
      }
      if (c == 0x22) {
        inDouble = true;
        continue;
      }
      if (c == 0x27) {
        inSingle = true;
        continue;
      }
    } else {
      if (c == 0x5C && i + 1 < text.length) {
        i++;
        continue;
      }
      if (inDouble && c == 0x22) inDouble = false;
      if (inSingle && c == 0x27) inSingle = false;
      continue;
    }
    if (c == 0x28 || c == 0x5B || c == 0x7B) {
      out[i] = palette[depth % palette.length];
      depth++;
    } else if (c == 0x29 || c == 0x5D || c == 0x7D) {
      if (depth > 0) depth--;
      out[i] = palette[depth % palette.length];
    }
  }
  return out;
}

/// Applies background overlay highlights (find matches, bracket pairs, word
/// occurrences, Ctrl+D multi-selections) and Rainbow Bracket Pair Colorization
/// cleanly on top of any language's syntax [TextSpan].
TextSpan applySpanOverlays(
  TextSpan root, {
  required List<(int, int)> findMatches,
  required int activeFindIndex,
  required (int, int)? matchedBrackets,
  required List<(int, int)> wordOccurrences,
  required bool isDark,
  List<(int, int)> writeOccurrences = const [],
  List<(int, int)> multiSelections = const [],
  List<(int, int)> foldBadges = const [],
  String? fullTextForRainbow,
}) {
  final rainbowMap = fullTextForRainbow != null && fullTextForRainbow.isNotEmpty
      ? computeRainbowBracketColors(fullTextForRainbow, isDark: isDark)
      : const <int, Color>{};

  if (findMatches.isEmpty &&
      matchedBrackets == null &&
      wordOccurrences.isEmpty &&
      writeOccurrences.isEmpty &&
      multiSelections.isEmpty &&
      foldBadges.isEmpty &&
      rainbowMap.isEmpty) {
    return root;
  }

  // Collect colored highlight intervals with explicit priority order
  // (later entries take higher priority, matching original semantics).
  final intervals = <(int start, int end, Color? bg, Color? fg, int order)>[];
  var order = 0;
  final foldBadgeBg = isDark
      ? const Color(0xFF38BDF8).withValues(alpha: 0.16)
      : const Color(0xFF0284C7).withValues(alpha: 0.12);
  final foldBadgeFg =
      isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1);
  final readWordBg = isDark
      ? const Color(0xFF0EA5E9).withValues(alpha: 0.25)
      : const Color(0xFF38BDF8).withValues(alpha: 0.30);
  final writeWordBg = isDark
      ? const Color(0xFFF59E0B).withValues(alpha: 0.34)
      : const Color(0xFFF59E0B).withValues(alpha: 0.30);
  final bracketBg = isDark
      ? const Color(0xFF0E639C).withValues(alpha: 0.65)
      : const Color(0xFF93C5FD).withValues(alpha: 0.72);
  final multiSelBg = isDark
      ? const Color(0xFF007ACC).withValues(alpha: 0.58)
      : const Color(0xFF60A5FA).withValues(alpha: 0.45);
  final matchBg = isDark
      ? const Color(0xFF9A6700).withValues(alpha: 0.55)
      : const Color(0xFFFDE68A).withValues(alpha: 0.85);
  final activeMatchBg = isDark
      ? const Color(0xFFD97706).withValues(alpha: 0.88)
      : const Color(0xFFF59E0B).withValues(alpha: 0.90);

  for (final e in rainbowMap.entries) {
    intervals.add((e.key, e.key + 1, null, e.value, order++));
  }
  for (final fb in foldBadges) {
    if (fb.$2 > fb.$1) {
      intervals.add((fb.$1, fb.$2, foldBadgeBg, foldBadgeFg, order++));
    }
  }
  for (final w in wordOccurrences) {
    if (w.$2 > w.$1) {
      intervals.add((w.$1, w.$2, readWordBg, null, order++));
    }
  }
  for (final wr in writeOccurrences) {
    if (wr.$2 > wr.$1) {
      intervals.add((wr.$1, wr.$2, writeWordBg, null, order++));
    }
  }
  if (matchedBrackets != null) {
    intervals.add(
        (matchedBrackets.$1, matchedBrackets.$1 + 1, bracketBg, null, order++));
    intervals.add(
        (matchedBrackets.$2, matchedBrackets.$2 + 1, bracketBg, null, order++));
  }
  for (final ms in multiSelections) {
    if (ms.$2 > ms.$1) {
      intervals.add((ms.$1, ms.$2, multiSelBg, null, order++));
    }
  }
  for (var i = 0; i < findMatches.length; i++) {
    final m = findMatches[i];
    if (m.$2 > m.$1) {
      intervals.add((
        m.$1,
        m.$2,
        i == activeFindIndex ? activeMatchBg : matchBg,
        null,
        order++
      ));
    }
  }
  if (intervals.isEmpty) return root;

  // Sort once by start offset so sweeping across leaves is linear in the number
  // of leaves and active intervals rather than O(leaves * intervals).
  intervals.sort((a, b) {
    final cmp = a.$1.compareTo(b.$1);
    return cmp != 0 ? cmp : a.$5.compareTo(b.$5);
  });

  // Flatten root TextSpan into leaf (text, style) pairs without redundant
  // TextStyle.merge allocations when child styles already inherit root metrics.
  final leaves = <(String, TextStyle?)>[];
  final rootStyle = root.style;
  void collect(InlineSpan span, TextStyle? inherited) {
    if (span is TextSpan) {
      final spanStyle = span.style;
      final TextStyle? merged;
      if (spanStyle == null || identical(spanStyle, inherited)) {
        merged = inherited;
      } else if (inherited == null ||
          (identical(inherited, rootStyle) &&
              spanStyle.fontFamily == rootStyle?.fontFamily &&
              spanStyle.fontSize == rootStyle?.fontSize &&
              spanStyle.height == rootStyle?.height)) {
        merged = spanStyle;
      } else {
        merged = inherited.merge(spanStyle);
      }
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

  collect(root, rootStyle);

  bool isAsciiWhitespaceOnly(String s) {
    for (var i = 0; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D) return false;
    }
    return true;
  }

  bool canAbsorbWhitespace(TextStyle? prev, TextStyle? ws) {
    if (prev == null || ws == null) return false;
    if (prev.decoration != null && prev.decoration != TextDecoration.none) {
      return false;
    }
    if (prev.backgroundColor != null || ws.backgroundColor != null) {
      return false;
    }
    if (ws.decoration != null && ws.decoration != TextDecoration.none) {
      return false;
    }
    return prev.fontWeight == ws.fontWeight &&
        prev.fontStyle == ws.fontStyle &&
        prev.fontSize == ws.fontSize &&
        prev.height == ws.height &&
        prev.fontFamily == ws.fontFamily;
  }

  // Split leaves only at overlay boundaries that intersect them (sweep-line),
  // coalescing adjacent equal-style spans (and invisible ASCII whitespace on
  // matching-metric spans) to slash Skia/HarfBuzz shaping runs.
  final out = <TextSpan>[];
  StringBuffer? pendingText;
  TextStyle? pendingStyle;

  void flushPending() {
    if (pendingText != null && pendingText!.isNotEmpty) {
      out.add(TextSpan(text: pendingText.toString(), style: pendingStyle));
      pendingText = null;
      pendingStyle = null;
    }
  }

  void emitSpan(String piece, TextStyle? st) {
    if (piece.isEmpty) return;
    if (pendingText != null &&
        (identical(pendingStyle, st) ||
            pendingStyle == st ||
            (isAsciiWhitespaceOnly(piece) &&
                canAbsorbWhitespace(pendingStyle, st)))) {
      pendingText!.write(piece);
      return;
    }
    flushPending();
    pendingText = StringBuffer(piece);
    pendingStyle = st;
  }

  final active = <(int start, int end, Color? bg, Color? fg, int order)>[];
  var nextIv = 0;
  var cursor = 0;

  for (final (chunk, style) in leaves) {
    final chunkStart = cursor;
    final chunkEnd = cursor + chunk.length;
    cursor = chunkEnd;

    if (active.isNotEmpty) {
      active.removeWhere((iv) => iv.$2 <= chunkStart);
    }
    while (nextIv < intervals.length && intervals[nextIv].$1 < chunkEnd) {
      final iv = intervals[nextIv++];
      if (iv.$2 > chunkStart) {
        active.add(iv);
      }
    }

    if (active.isEmpty) {
      emitSpan(chunk, style);
      continue;
    }

    if (active.length > 1) {
      active.sort((a, b) => a.$5.compareTo(b.$5));
    }

    // Fast path: single interval covers the entire leaf chunk.
    if (active.length == 1 &&
        active[0].$1 <= chunkStart &&
        active[0].$2 >= chunkEnd) {
      final iv = active[0];
      emitSpan(
        chunk,
        (style ?? const TextStyle()).copyWith(
          backgroundColor: iv.$3,
          color: iv.$4 ?? style?.color,
          fontWeight: iv.$4 != null ? FontWeight.w700 : style?.fontWeight,
        ),
      );
      continue;
    }

    final cuts = <int>{chunkStart, chunkEnd};
    for (final iv in active) {
      cuts.add(iv.$1.clamp(chunkStart, chunkEnd));
      cuts.add(iv.$2.clamp(chunkStart, chunkEnd));
    }

    final sorted = cuts.toList()..sort();
    for (var k = 0; k + 1 < sorted.length; k++) {
      final segStart = sorted[k];
      final segEnd = sorted[k + 1];
      if (segEnd <= segStart) continue;
      Color? bg;
      Color? fg;
      for (final iv in active) {
        if (iv.$1 <= segStart && iv.$2 >= segEnd) {
          if (iv.$3 != null) bg = iv.$3;
          if (iv.$4 != null) fg = iv.$4;
        }
      }
      final sub = chunk.substring(segStart - chunkStart, segEnd - chunkStart);
      emitSpan(
        sub,
        (bg == null && fg == null)
            ? style
            : (style ?? const TextStyle()).copyWith(
                backgroundColor: bg,
                color: fg ?? style?.color,
                fontWeight: fg != null ? FontWeight.w700 : style?.fontWeight,
              ),
      );
    }
  }
  flushPending();
  return TextSpan(style: root.style, children: out);
}

/// Lightweight inferred-type Inlay Hint computed for `.quds` assignments.
Map<int, String> computeQudsInlayHints(String text) {
  final hints = <int, String>{};
  final lines = text.split('\n');
  final rx = RegExp(r'^\s*(?:var\s+|const\s+)?([A-Za-z_]\w*)\s*=\s*(.+)$');
  for (var i = 0; i < lines.length; i++) {
    final ln = lines[i];
    if (ln.contains('==') || ln.contains('!=') || ln.contains('->')) continue;
    final m = rx.firstMatch(ln);
    if (m == null) continue;
    final rhs = m.group(2)!.trim();
    if (rhs.isEmpty) continue;
    String? inferred;
    if (RegExp(r'^-?\d+$').hasMatch(rhs)) {
      inferred = ': int';
    } else if (RegExp(r'^-?\d+\.\d+$').hasMatch(rhs)) {
      inferred = ': double';
    } else if (rhs == 'true' || rhs == 'false') {
      inferred = ': bool';
    } else if ((rhs.startsWith('"') && rhs.endsWith('"')) ||
        (rhs.startsWith("'") && rhs.endsWith("'"))) {
      inferred = ': String';
    } else if (rhs.startsWith('[') && rhs.endsWith(']')) {
      inferred = ': List';
    } else if (rhs.startsWith('map:') || rhs.startsWith('Map<')) {
      inferred = ': Map';
    }
    if (inferred != null) {
      hints[i + 1] = inferred;
    }
  }
  return hints;
}

/// Paints VS Code-style Active Line highlight, Paused Line highlight, crisp
/// vertical 2-space Indent Guides, and optional subtle trailing Inlay Hints.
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
    this.preSplitLines,
    this.lineTops,
    this.lineHeights,
    this.scrollController,
    this.viewportHeight,
    this.inlayHints = const {},
    this.inlayHintColor = const Color(0xFF6B7280),
    this.inlayHintBgColor = const Color(0x1F94A3B8),
    this.inlineGhostValues = const {},
    this.inlineGhostColor = const Color(0xA894A3B8),
    this.inlineFailureMessages = const {},
    this.inlineHeatEntries = const {},
    this.inlineParamHints = const {},
    this.lineMeasureStyle,
    this.lineWidthCache,
  }) : super(repaint: scrollController);

  final String text;
  final List<String>? preSplitLines;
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
  final List<double>? lineTops;
  final List<double>? lineHeights;
  final ScrollController? scrollController;
  final double? viewportHeight;
  final Map<int, String> inlayHints;
  final Color inlayHintColor;
  final Color inlayHintBgColor;
  final Map<int, String> inlineGhostValues;
  final Color inlineGhostColor;
  final Map<int, String> inlineFailureMessages;
  final Map<int, QudsLineHeatEntry> inlineHeatEntries;
  final Map<int, QudsParamHint> inlineParamHints;
  final TextStyle? lineMeasureStyle;
  final Map<String, double>? lineWidthCache;

  static bool _isPureAscii(String s) {
    for (var i = 0; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c < 0x20 || c > 0x7E) return false;
    }
    return true;
  }

  double _topOf(int zeroBasedLine) {
    final tops = lineTops;
    if (tops != null && zeroBasedLine >= 0 && zeroBasedLine < tops.length) {
      return tops[zeroBasedLine];
    }
    return zeroBasedLine * rowHeight;
  }

  double _heightOf(int zeroBasedLine) {
    final heights = lineHeights;
    if (heights != null &&
        zeroBasedLine >= 0 &&
        zeroBasedLine < heights.length) {
      return heights[zeroBasedLine];
    }
    return rowHeight;
  }

  int _firstRowAtOrAfter(double y, int lineCount) {
    if (lineCount <= 0 || y <= 0) return 0;
    final tops = lineTops;
    if (tops == null || tops.length < lineCount || !wordWrap) {
      return (y / rowHeight).floor().clamp(0, lineCount - 1);
    }
    var lo = 0;
    var hi = lineCount - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (tops[mid] + _heightOf(mid) < y) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (rowHeight <= 0) return;

    // 1. Active line highlight band (full width, spans all wrapped visual rows)
    if (activeLine >= 1) {
      final idx = activeLine - 1;
      final y = _topOf(idx);
      final h = _heightOf(idx);
      if (y < size.height) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, h),
          Paint()..color = activeLineColor,
        );
      }
    }

    // 2. Paused debugger line highlight band
    if (pausedLine != null && pausedLine! >= 1) {
      final idx = pausedLine! - 1;
      final y = _topOf(idx);
      final h = _heightOf(idx);
      if (y < size.height) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, h),
          Paint()..color = pausedLineColor,
        );
      }
    }

    // 3. Vertical 2-space Indent Guides + trailing Inlay Hints + Ghost Values + Failures + Heat
    final lines = preSplitLines ?? text.split('\n');
    if (lines.isEmpty) return;

    final guidePaint = Paint()
      ..color = indentGuideColor
      ..strokeWidth = 1.0;
    final activeGuidePaint = Paint()
      ..color = activeIndentGuideColor
      ..strokeWidth = 1.0;

    double visTop = 0.0;
    double visBottom = size.height;
    final sc = scrollController;
    double? effectiveVh;
    if (sc != null && sc.hasClients && sc.position.hasViewportDimension) {
      effectiveVh = sc.position.viewportDimension;
    } else {
      effectiveVh = viewportHeight;
    }
    if (sc != null &&
        effectiveVh != null &&
        effectiveVh > 0 &&
        effectiveVh.isFinite) {
      final scrollY = sc.hasClients ? sc.offset : 0.0;
      visTop = math.max(0.0, scrollY - rowHeight * 4);
      visBottom = math.min(size.height, scrollY + effectiveVh + rowHeight * 4);
    } else {
      final clip = canvas.getLocalClipBounds();
      if (clip.isFinite && clip.height > 0 && clip.height < size.height) {
        visTop = clip.top - rowHeight * 2;
        visBottom = clip.bottom + rowHeight * 2;
      }
    }

    final activeIdx =
        (activeLine - 1).clamp(0, math.max(0, lines.length - 1)).toInt();
    final activeIndent = _leadingSpaces(lines[activeIdx]) ~/ 2;

    final inlayBgPaint = Paint()..color = inlayHintBgColor;
    final paramBgPaint = Paint()..color = const Color(0x226366F1);
    final failPillPaint = Paint()..color = const Color(0x3CEF4444);
    final hotWashPaint = Paint()..color = const Color(0x18EF4444);
    final failWashPaint = Paint()..color = const Color(0x1CEF4444);

    final startRow = _firstRowAtOrAfter(visTop, lines.length);

    for (var i = startRow; i < lines.length; i++) {
      final yTop = _topOf(i);
      if (yTop > visBottom) break;
      final rowH = _heightOf(i);
      final yBot = yTop + rowH;
      if (yBot < visTop) continue;
      final ln = lines[i];

      if (ln.trim().isNotEmpty) {
        final spaces = _leadingSpaces(ln);
        final levels = spaces ~/ 2;
        for (var lvl = 1; lvl <= levels; lvl++) {
          final x = horizontalPadding + (lvl - 1) * 2 * charWidth + 0.5;
          if (x >= size.width - 4) break;
          final isActiveScope =
              lvl == activeIndent && (i - activeIdx).abs() <= 14;
          canvas.drawLine(
            Offset(x, yTop),
            Offset(x, yBot),
            isActiveScope ? activeGuidePaint : guidePaint,
          );
        }

        if (wordWrap) continue;

        final lineNum = i + 1;
        final hint = inlayHints[lineNum];
        final paramHint = inlineParamHints[lineNum];
        final ghost = inlineGhostValues[lineNum];
        final failure = inlineFailureMessages[lineNum];
        final heat = inlineHeatEntries[lineNum];

        // Subtle crimson row wash on hot bottleneck lines (heatLevel == 2)
        if (heat != null && heat.heatLevel == 2) {
          canvas.drawRect(
            Rect.fromLTWH(0, yTop, size.width, rowH),
            hotWashPaint,
          );
        } else if (failure != null && failure.isNotEmpty) {
          canvas.drawRect(
            Rect.fromLTWH(0, yTop, size.width, rowH),
            failWashPaint,
          );
        }

        if (hint != null ||
            paramHint != null ||
            (ghost != null && ghost.isNotEmpty) ||
            (failure != null && failure.isNotEmpty) ||
            heat != null) {
          double linePixelWidth;
          if (lineMeasureStyle != null && !_isPureAscii(ln)) {
            final cache = lineWidthCache;
            final cachedW = cache?[ln];
            if (cachedW != null) {
              linePixelWidth = cachedW;
            } else {
              final ltp = TextPainter(
                text: TextSpan(text: ln, style: lineMeasureStyle),
                textDirection: TextDirection.ltr,
                maxLines: 1,
              )..layout();
              linePixelWidth = ltp.width;
              ltp.dispose();
              if (cache != null) {
                if (cache.length >= 512) cache.clear();
                cache[ln] = linePixelWidth;
              }
            }
          } else {
            linePixelWidth = ln.length * charWidth;
          }
          var trailingX = horizontalPadding + linePixelWidth + 14.0;

          // Subtle VS Code trailing Inlay Hint pill
          if (hint != null && trailingX + 48 < size.width) {
            final tp = TextPainter(
              text: TextSpan(
                text: hint,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: math.max(9.5, rowHeight * 0.46),
                  color: inlayHintColor,
                ),
              ),
              textDirection: TextDirection.ltr,
              maxLines: 1,
            )..layout();
            final pillRect = RRect.fromRectAndRadius(
              Rect.fromLTWH(
                trailingX - 4,
                yTop + (rowHeight - tp.height) * 0.5 - 1,
                tp.width + 8,
                tp.height + 2,
              ),
              const Radius.circular(3.5),
            );
            canvas.drawRRect(pillRect, inlayBgPaint);
            tp.paint(
              canvas,
              Offset(trailingX, yTop + (rowHeight - tp.height) * 0.5),
            );
            trailingX += tp.width + 14.0;
            tp.dispose();
          }

          // Feature #3: AST Inline Parameter Name Hints pill (`(x: 10, y: 20, ...)`)
          if (paramHint != null && trailingX + 54 < size.width) {
            final availW = size.width - trailingX - 12.0;
            final ptp = TextPainter(
              text: TextSpan(
                text: '(${paramHint.formattedSummary})',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: math.max(9.4, rowHeight * 0.45),
                  color: const Color(0xFFB4C6FC),
                ),
              ),
              textDirection: TextDirection.ltr,
              maxLines: 1,
              ellipsis: '…',
            )..layout(maxWidth: availW);
            final pRect = RRect.fromRectAndRadius(
              Rect.fromLTWH(
                trailingX - 4,
                yTop + (rowHeight - ptp.height) * 0.5 - 1,
                ptp.width + 8,
                ptp.height + 2,
              ),
              const Radius.circular(3.5),
            );
            canvas.drawRRect(pRect, paramBgPaint);
            ptp.paint(
              canvas,
              Offset(trailingX, yTop + (rowHeight - ptp.height) * 0.5),
            );
            trailingX += ptp.width + 14.0;
            ptp.dispose();
          }

          // Feature #5: Inline Test Failure Diff Pill (`✗ Expected ..., got ...`)
          if (failure != null && failure.isNotEmpty) {
            final failX = trailingX + 4.0;
            final availW = size.width - failX - 10.0;
            if (availW > 48.0) {
              final ftp = TextPainter(
                text: TextSpan(
                  text: '✗ $failure',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: math.max(9.8, rowHeight * 0.48),
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFFCA5A5),
                  ),
                ),
                textDirection: TextDirection.ltr,
                maxLines: 1,
                ellipsis: '…',
              )..layout(maxWidth: availW - 10.0);
              final pill = RRect.fromRectAndRadius(
                Rect.fromLTWH(
                  failX - 5,
                  yTop + (rowHeight - ftp.height) * 0.5 - 1.5,
                  ftp.width + 10,
                  ftp.height + 3,
                ),
                const Radius.circular(4.0),
              );
              canvas.drawRRect(pill, failPillPaint);
              ftp.paint(
                canvas,
                Offset(failX, yTop + (rowHeight - ftp.height) * 0.5),
              );
              trailingX = failX + ftp.width + 14.0;
              ftp.dispose();
            }
          }

          // Feature #10: In-Editor Performance Heat Pill (`1.4ms · 120x`)
          if (heat != null) {
            final heatX = trailingX + 4.0;
            final availW = size.width - heatX - 10.0;
            if (availW > 44.0) {
              final (bgCol, fgCol, prefix) = switch (heat.heatLevel) {
                2 => (
                    const Color(0x3CEF4444),
                    const Color(0xFFFCA5A5),
                    'HOT ',
                  ),
                1 => (
                    const Color(0x30F59E0B),
                    const Color(0xFFFDE68A),
                    '',
                  ),
                _ => (
                    const Color(0x2238BDF8),
                    const Color(0xFF7DD3FC),
                    '',
                  ),
              };
              final htp = TextPainter(
                text: TextSpan(
                  text: '$prefix${heat.formattedLabel}',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: math.max(9.5, rowHeight * 0.46),
                    fontWeight:
                        heat.heatLevel == 2 ? FontWeight.w700 : FontWeight.w500,
                    color: fgCol,
                  ),
                ),
                textDirection: TextDirection.ltr,
                maxLines: 1,
                ellipsis: '…',
              )..layout(maxWidth: availW - 10.0);
              final pill = RRect.fromRectAndRadius(
                Rect.fromLTWH(
                  heatX - 5,
                  yTop + (rowHeight - htp.height) * 0.5 - 1.5,
                  htp.width + 10,
                  htp.height + 3,
                ),
                const Radius.circular(4.0),
              );
              canvas.drawRRect(pill, Paint()..color = bgCol);
              htp.paint(
                canvas,
                Offset(heatX, yTop + (rowHeight - htp.height) * 0.5),
              );
              trailingX = heatX + htp.width + 14.0;
              htp.dispose();
            }
          }

          // Live Inline Ghost Value right next to the variable line in a soft faded font
          if (ghost != null && ghost.isNotEmpty) {
            final ghostX = trailingX + 4.0;
            final availW = size.width - ghostX - 10.0;
            if (availW > 36.0) {
              final gtp = TextPainter(
                text: TextSpan(
                  text: '⇒ $ghost',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: math.max(10.0, rowHeight * 0.50),
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w400,
                    color: inlineGhostColor,
                  ),
                ),
                textDirection: TextDirection.ltr,
                maxLines: 1,
                ellipsis: '…',
              )..layout(maxWidth: availW);
              gtp.paint(
                canvas,
                Offset(ghostX, yTop + (rowHeight - gtp.height) * 0.5),
              );
              gtp.dispose();
            }
          }
        }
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

  static bool _ghostMapsEqual(Map<int, String> a, Map<int, String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  static bool _doubleListsEqual(List<double>? a, List<double>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 0.05) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(covariant QudsEditorGuidesPainter old) =>
      old.text != text ||
      old.activeLine != activeLine ||
      old.pausedLine != pausedLine ||
      old.rowHeight != rowHeight ||
      old.charWidth != charWidth ||
      old.activeLineColor != activeLineColor ||
      old.wordWrap != wordWrap ||
      (scrollController == null && old.viewportHeight != viewportHeight) ||
      old.scrollController != scrollController ||
      (wordWrap && !_doubleListsEqual(old.lineTops, lineTops)) ||
      (wordWrap && !_doubleListsEqual(old.lineHeights, lineHeights)) ||
      old.inlayHints.length != inlayHints.length ||
      !_ghostMapsEqual(old.inlineGhostValues, inlineGhostValues) ||
      !_ghostMapsEqual(old.inlineFailureMessages, inlineFailureMessages) ||
      old.inlineHeatEntries.length != inlineHeatEntries.length ||
      old.inlineParamHints.length != inlineParamHints.length;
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
                final scrollOffset =
                    scrollController.hasClients ? scrollController.offset : 0.0;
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
    final step = math.max(1.0, math.min(2.6, (size.height - 8.0) / totalLines));
    final strokeH = math.max(1.2, step * 0.65);

    // Viewport slider highlight
    final totalDocHeight = totalLines * rowHeight;
    if (totalDocHeight > 0) {
      final miniTotal = totalLines * step;
      final vpTop = (scrollOffset / totalDocHeight) * miniTotal;
      final vpH = math.max(
        18.0,
        math.min(size.height,
            math.min(miniTotal, (viewportHeight / totalDocHeight) * miniTotal)),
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
              color:
                  active ? accent.withValues(alpha: 0.28) : Colors.transparent,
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
                          color:
                              findController.text.isNotEmpty && matchCount == 0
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
                            tooltip:
                                isArabic ? 'مطابقة حالة الأحرف' : 'Match Case',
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
                        color:
                            matchCount == 0 ? const Color(0xFFF44747) : muted,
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
                          color:
                              const Color(0xFF007ACC).withValues(alpha: 0.5)),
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

/// Cached line-mapping snapshot for [QudsFoldManager] keyed by `(displayText, version)`.
class QudsFoldLayoutSnapshot {
  const QudsFoldLayoutSnapshot({
    required this.lines,
    required this.origLineNumbers,
    required this.hiddenCounts,
    required this.isFoldedHeader,
    required this.totalOriginalLines,
    required this.origToDisplay,
  });

  final List<String> lines;
  final List<int> origLineNumbers;
  final List<int> hiddenCounts;
  final List<bool> isFoldedHeader;
  final int totalOriginalLines;
  final Map<int, int> origToDisplay;
}

/// Lossless interactive Code Folding manager for indentation/block languages.
///
/// Collapses lines `startLine+1..endLine` directly onto the header line with an
/// inline badge (`  # ▸ ... (N lines) [fold:ID]`) so zero extra phantom lines
/// are occupied, preserves real unfolded source line numbers via
/// [computeOriginalLineNumbers], and guarantees 100% lossless restoration via
/// [unfoldAtLine] or [unfoldAll] before saving, analyzing, or running.
class QudsFoldManager {
  final Map<String, String> _hiddenBlocks = {};
  int _nextId = 1;
  int _version = 0;

  String? _cachedText;
  int _cachedVersion = -1;
  QudsFoldLayoutSnapshot? _cachedSnapshot;

  String? _cachedUnfoldInput;
  int _cachedUnfoldVersion = -1;
  String? _cachedUnfoldResult;

  int get foldedCount => _hiddenBlocks.length;
  bool get hasFolds => _hiddenBlocks.isNotEmpty;
  int get version => _version;

  void _invalidateCache() {
    _version++;
    _cachedText = null;
    _cachedVersion = -1;
    _cachedSnapshot = null;
    _cachedUnfoldInput = null;
    _cachedUnfoldVersion = -1;
    _cachedUnfoldResult = null;
  }

  /// Returns a cached [QudsFoldLayoutSnapshot] for [displayText], avoiding
  /// repeated `split('\n')` and regex passes across gutter and mapping lookups.
  QudsFoldLayoutSnapshot snapshotFor(String displayText) {
    if (_cachedSnapshot != null &&
        _cachedVersion == _version &&
        _cachedText == displayText) {
      return _cachedSnapshot!;
    }
    final lines = displayText.split('\n');
    final n = lines.length;
    if (_hiddenBlocks.isEmpty) {
      final origNums = List<int>.generate(n, (i) => i + 1, growable: false);
      final zeros = List<int>.filled(n, 0, growable: false);
      final falses = List<bool>.filled(n, false, growable: false);
      final snap = QudsFoldLayoutSnapshot(
        lines: lines,
        origLineNumbers: origNums,
        hiddenCounts: zeros,
        isFoldedHeader: falses,
        totalOriginalLines: math.max(1, n),
        origToDisplay: const {},
      );
      _cachedText = displayText;
      _cachedVersion = _version;
      _cachedSnapshot = snap;
      return snap;
    }
    final origNums = List<int>.filled(n, 1, growable: false);
    final hiddenCounts = List<int>.filled(n, 0, growable: false);
    final foldedHeaders = List<bool>.filled(n, false, growable: false);
    final origToDisp = <int, int>{};
    var curOrig = 1;
    for (var i = 0; i < n; i++) {
      final ln = lines[i];
      origNums[i] = curOrig;
      origToDisp[curOrig] = i + 1;
      final hidden = _hiddenLinesAfterDisplayRow(ln);
      hiddenCounts[i] = hidden;
      foldedHeaders[i] = inlineMarkerIdOf(ln) != null ||
          (i + 1 < n && isFoldMarkerLine(lines[i + 1]));
      curOrig += 1 + hidden;
    }
    final snap = QudsFoldLayoutSnapshot(
      lines: lines,
      origLineNumbers: origNums,
      hiddenCounts: hiddenCounts,
      isFoldedHeader: foldedHeaders,
      totalOriginalLines: math.max(1, curOrig - 1),
      origToDisplay: origToDisp,
    );
    _cachedText = displayText;
    _cachedVersion = _version;
    _cachedSnapshot = snap;
    return snap;
  }

  /// Inline marker appended to the end of a folded header line.
  static final RegExp inlineSuffixRegex =
      RegExp(r'  #\s*▸\s*\.\.\.\s*\(\d+\s+lines?\)\s*\[fold:(\d+)\]$');

  /// Legacy standalone fold marker line (kept for backward compatibility).
  static final RegExp markerRegex =
      RegExp(r'^\s*#\s*▸\s*\.\.\.\s*\(\d+\s+lines?\)\s*\[fold:(\d+)\]\s*$');

  /// Matches the visible inline fold pill portion for syntax styling.
  static final RegExp badgeHighlightRegex =
      RegExp(r'#\s*▸\s*\.\.\.\s*\(\d+\s+lines?\)\s*\[fold:\d+\]');

  bool isFoldMarkerLine(String line) =>
      line.contains('[fold:') && markerRegex.hasMatch(line);

  String? inlineMarkerIdOf(String line) => line.contains('[fold:')
      ? inlineSuffixRegex.firstMatch(line)?.group(1)
      : null;

  String? markerIdOf(String line) {
    if (!line.contains('[fold:')) return null;
    return inlineSuffixRegex.firstMatch(line)?.group(1) ??
        markerRegex.firstMatch(line)?.group(1);
  }

  void clear() {
    if (_hiddenBlocks.isEmpty) return;
    _hiddenBlocks.clear();
    _invalidateCache();
  }

  /// Removes stored fold entries that are no longer referenced anywhere in
  /// [displayText] (for example, if the user deleted a folded line or switched
  /// text content directly).
  void pruneUnused(String displayText) {
    if (_hiddenBlocks.isEmpty) return;
    final beforeLen = _hiddenBlocks.length;
    final reachable = <String>{};
    void collectFrom(String text) {
      if (!text.contains('[fold:')) return;
      for (final ln in text.split('\n')) {
        final id = markerIdOf(ln);
        if (id != null && _hiddenBlocks.containsKey(id) && reachable.add(id)) {
          collectFrom(_hiddenBlocks[id]!);
        }
      }
    }

    collectFrom(displayText);
    _hiddenBlocks.removeWhere((k, _) => !reachable.contains(k));
    if (_hiddenBlocks.length != beforeLen) {
      _invalidateCache();
    }
  }

  /// Returns character offsets `(start, end)` of all visible fold badges in
  /// [text] for syntax highlighting.
  static List<(int, int)> findFoldBadgeRanges(String text) {
    if (!text.contains('[fold:')) return const [];
    return [
      for (final m in badgeHighlightRegex.allMatches(text)) (m.start, m.end),
    ];
  }

  int _hiddenOriginalLineCount(String id, Set<String> visited) {
    final block = _hiddenBlocks[id];
    if (block == null || !visited.add(id)) return 0;
    final count = _countOriginalLinesInBlock(block, visited);
    visited.remove(id);
    return count;
  }

  int _countOriginalLinesInBlock(String block, Set<String> visited) {
    final lines = block.split('\n');
    var total = 0;
    for (final ln in lines) {
      if (isFoldMarkerLine(ln)) {
        final id = markerRegex.firstMatch(ln)?.group(1);
        if (id != null) {
          total += _hiddenOriginalLineCount(id, visited);
        }
        continue;
      }
      total += 1;
      final inlineId = inlineMarkerIdOf(ln);
      if (inlineId != null) {
        total += _hiddenOriginalLineCount(inlineId, visited);
      }
    }
    return total;
  }

  int _hiddenLinesAfterDisplayRow(String line) {
    if (!line.contains('[fold:')) return 0;
    final inlineId = inlineMarkerIdOf(line);
    if (inlineId != null && _hiddenBlocks.containsKey(inlineId)) {
      return _hiddenOriginalLineCount(inlineId, <String>{});
    }
    if (markerRegex.hasMatch(line)) {
      final legacyId = markerRegex.firstMatch(line)?.group(1);
      if (legacyId != null && _hiddenBlocks.containsKey(legacyId)) {
        return math.max(0, _hiddenOriginalLineCount(legacyId, <String>{}) - 1);
      }
    }
    return 0;
  }

  /// Number of original source lines collapsed under 1-based [displayLine].
  int hiddenLineCountAtDisplayLine(String displayText, int displayLine) {
    if (_hiddenBlocks.isEmpty) return 0;
    final snap = snapshotFor(displayText);
    if (displayLine < 1 || displayLine > snap.hiddenCounts.length) return 0;
    return snap.hiddenCounts[displayLine - 1];
  }

  /// Computes the 1-based original (unfolded) source line number for every
  /// visible row in [displayText].
  List<int> computeOriginalLineNumbers(String displayText) =>
      snapshotFor(displayText).origLineNumbers;

  /// True total number of lines in the unfolded source document.
  int totalOriginalLines(String displayText) =>
      snapshotFor(displayText).totalOriginalLines;

  /// Maps a 1-based visible display line to its 1-based original source line.
  int originalLineForDisplay(String displayText, int displayLine) {
    final nums = snapshotFor(displayText).origLineNumbers;
    if (nums.isEmpty) return 1;
    final idx = (displayLine - 1).clamp(0, nums.length - 1);
    return nums[idx];
  }

  /// Maps a 1-based original source line to its 1-based visible display line,
  /// or returns `null` if [origLine] is currently hidden inside a folded block.
  int? displayLineForOriginal(String displayText, int origLine) {
    final snap = snapshotFor(displayText);
    if (_hiddenBlocks.isEmpty) {
      return (origLine >= 1 && origLine <= snap.lines.length) ? origLine : null;
    }
    return snap.origToDisplay[origLine];
  }

  /// If [origLine] is currently hidden inside a folded block, returns the
  /// 1-based display line of that enclosing folded header; otherwise `null`.
  int? findEnclosingFoldDisplayLine(String displayText, int origLine) {
    if (_hiddenBlocks.isEmpty) return null;
    final snap = snapshotFor(displayText);
    for (var i = 0; i < snap.origLineNumbers.length; i++) {
      final curOrig = snap.origLineNumbers[i];
      final hidden = snap.hiddenCounts[i];
      if (hidden > 0 && origLine > curOrig && origLine <= curOrig + hidden) {
        return i + 1;
      }
      if (curOrig > origLine) break;
    }
    return null;
  }

  /// Translates an unfolded 1-based `[origStart..origEnd]` block range into
  /// current 1-based display line indices `(dispStart, dispEnd)`, or `null` if
  /// the header is hidden or the range cannot be folded.
  (int startDisplay, int endDisplay)? displayRangeForOriginal(
    String displayText,
    int origStart,
    int origEnd,
  ) {
    if (origStart < 1 || origEnd <= origStart) return null;
    final snap = snapshotFor(displayText);
    if (_hiddenBlocks.isEmpty) {
      if (origEnd > snap.lines.length) return null;
      return (origStart, origEnd);
    }
    int? dispStart;
    int? dispEnd;
    for (var i = 0; i < snap.origLineNumbers.length; i++) {
      final rowStart = snap.origLineNumbers[i];
      if (rowStart == origStart) {
        dispStart = i + 1;
      }
      if (dispStart != null && rowStart <= origEnd) {
        dispEnd = i + 1;
      }
      if (rowStart > origEnd) break;
    }
    if (dispStart == null || dispEnd == null || dispEnd <= dispStart) {
      return null;
    }
    return (dispStart, dispEnd);
  }

  /// Folds display lines `startLine+1..endLine` (1-based inclusive) directly
  /// into an inline badge on `startLine`, removing all collapsed body lines so
  /// zero extra lines remain occupied.
  String? foldRange(String text, int startLine, int endLine) {
    final lines = text.split('\n');
    if (startLine < 1 || endLine <= startLine || endLine > lines.length) {
      return null;
    }
    // Don't double-fold a header that is already folded
    if (inlineMarkerIdOf(lines[startLine - 1]) != null) {
      return null;
    }
    if (startLine < lines.length && isFoldMarkerLine(lines[startLine])) {
      return null;
    }
    final hidden = lines.sublist(startLine, endLine);
    if (hidden.isEmpty) return null;
    final id = '${_nextId++}';
    final hiddenJoined = hidden.join('\n');
    _hiddenBlocks[id] = hiddenJoined;
    final origHiddenCount =
        _countOriginalLinesInBlock(hiddenJoined, <String>{});
    final lineWord = origHiddenCount == 1 ? 'line' : 'lines';
    lines[startLine - 1] =
        '${lines[startLine - 1]}  # ▸ ... ($origHiddenCount $lineWord) [fold:$id]';
    lines.removeRange(startLine, endLine);
    _invalidateCache();
    return lines.join('\n');
  }

  /// Unfolds the fold marker on 1-based display [line] (inline header marker
  /// or legacy standalone marker on [line] / `line + 1`).
  String? unfoldAtLine(String text, int line) {
    final lines = text.split('\n');
    if (line >= 1 && line <= lines.length) {
      final inlineId = inlineMarkerIdOf(lines[line - 1]);
      if (inlineId != null && _hiddenBlocks.containsKey(inlineId)) {
        final original = _hiddenBlocks.remove(inlineId)!;
        lines[line - 1] = lines[line - 1].replaceFirst(inlineSuffixRegex, '');
        lines.insertAll(line, original.split('\n'));
        _invalidateCache();
        return lines.join('\n');
      }
    }
    for (final candidate in [line, line + 1]) {
      if (candidate >= 1 && candidate <= lines.length) {
        final id = markerRegex.firstMatch(lines[candidate - 1])?.group(1);
        if (id != null && _hiddenBlocks.containsKey(id)) {
          final original = _hiddenBlocks.remove(id)!;
          lines.replaceRange(candidate - 1, candidate, original.split('\n'));
          _invalidateCache();
          return lines.join('\n');
        }
      }
    }
    return null;
  }

  /// Restores ALL folded blocks losslessly (even deeply nested folds).
  String unfoldAll(String text, {bool clearStore = false}) {
    if (_hiddenBlocks.isEmpty) return text;
    if (!clearStore &&
        _cachedUnfoldResult != null &&
        _cachedUnfoldVersion == _version &&
        _cachedUnfoldInput == text) {
      return _cachedUnfoldResult!;
    }
    var lines = text.split('\n');
    var guard = 0;
    while (guard < 64) {
      guard++;
      var expandedAny = false;
      final nextLines = <String>[];
      for (var i = 0; i < lines.length; i++) {
        final ln = lines[i];
        if (!ln.contains('[fold:')) {
          nextLines.add(ln);
          continue;
        }
        final inlineId = inlineMarkerIdOf(ln);
        if (inlineId != null && _hiddenBlocks.containsKey(inlineId)) {
          final raw = clearStore
              ? _hiddenBlocks.remove(inlineId)!
              : _hiddenBlocks[inlineId]!;
          nextLines.add(ln.replaceFirst(inlineSuffixRegex, ''));
          nextLines.addAll(raw.split('\n'));
          expandedAny = true;
          continue;
        }
        final legacyId =
            isFoldMarkerLine(ln) ? markerRegex.firstMatch(ln)?.group(1) : null;
        if (legacyId != null && _hiddenBlocks.containsKey(legacyId)) {
          final raw = clearStore
              ? _hiddenBlocks.remove(legacyId)!
              : _hiddenBlocks[legacyId]!;
          nextLines.addAll(raw.split('\n'));
          expandedAny = true;
          continue;
        }
        nextLines.add(ln);
      }
      lines = nextLines;
      if (!expandedAny) break;
    }
    final result = lines.join('\n');
    if (clearStore) {
      _hiddenBlocks.clear();
      _invalidateCache();
    } else {
      _cachedUnfoldInput = text;
      _cachedUnfoldVersion = _version;
      _cachedUnfoldResult = result;
    }
    return result;
  }

  /// If [offset] lies inside an active inline fold badge
  /// (`  # ▸ ... (N lines) [fold:ID]`), returns its 1-based display line,
  /// suffix start offset (where the real header code ends), suffix end offset,
  /// and fold ID. Otherwise returns `null`.
  ({int line, int suffixStart, int suffixEnd, String id})?
      findFoldBadgeAtOffset(String text, int offset,
          {bool includeBoundary = false}) {
    if (_hiddenBlocks.isEmpty || !text.contains('[fold:')) return null;
    final safe = offset.clamp(0, text.length);
    final lineStart = safe == 0 ? 0 : text.lastIndexOf('\n', safe - 1) + 1;
    final nextNl = text.indexOf('\n', lineStart);
    final lineEnd = nextNl >= 0 ? nextNl : text.length;
    final lineText = text.substring(lineStart, lineEnd);
    if (!lineText.contains('[fold:')) return null;
    final m = inlineSuffixRegex.firstMatch(lineText);
    if (m == null) return null;
    final id = m.group(1);
    if (id == null || !_hiddenBlocks.containsKey(id)) return null;
    final suffixStart = lineStart + m.start;
    final suffixEnd = lineStart + m.end;
    final hit = includeBoundary
        ? (safe >= suffixStart && safe <= suffixEnd)
        : (safe > suffixStart && safe <= suffixEnd);
    if (!hit) return null;
    var dispLine = 1;
    for (var i = 0; i < lineStart; i++) {
      if (text.codeUnitAt(i) == 0x0A) dispLine++;
    }
    return (
      line: dispLine,
      suffixStart: suffixStart,
      suffixEnd: suffixEnd,
      id: id,
    );
  }

  /// Checks whether 1-based display [line] is currently a folded header.
  bool isHeaderFolded(String text, int line) {
    final snap = snapshotFor(text);
    if (line >= 1 && line <= snap.isFoldedHeader.length) {
      return snap.isFoldedHeader[line - 1];
    }
    return false;
  }
}

/// Floating VS Code `Ctrl+D` Multi-Occurrence Batch Edit bar.
class QudsMultiOccurrenceBar extends StatelessWidget {
  const QudsMultiOccurrenceBar({
    super.key,
    required this.word,
    required this.selectedCount,
    required this.totalCount,
    required this.editController,
    required this.isDark,
    required this.isArabic,
    required this.onAddNext,
    required this.onApplyAll,
    required this.onClose,
  });

  final String word;
  final int selectedCount;
  final int totalCount;
  final TextEditingController editController;
  final bool isDark;
  final bool isArabic;
  final VoidCallback onAddNext;
  final VoidCallback onApplyAll;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF252526) : const Color(0xFFF3F3F3);
    final inputBg = isDark ? const Color(0xFF3C3C3C) : const Color(0xFFFFFFFF);
    final border = const Color(0xFF007ACC);
    final fg = isDark ? const Color(0xFFCCCCCC) : const Color(0xFF0F172A);
    return TextFieldTapRegion(
      child: Material(
        color: Colors.transparent,
        child: Container(
          key: const Key('editor_multi_occurrence_bar'),
          width: 370,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.select_all_rounded,
                  size: 15, color: Color(0xFF38BDF8)),
              const SizedBox(width: 6),
              Text(
                '$selectedCount/$totalCount',
                key: const Key('editor_multi_count'),
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF454545)
                          : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: TextField(
                    key: const Key('editor_multi_edit_input'),
                    controller: editController,
                    onSubmitted: (_) => onApplyAll(),
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11.8,
                      color: fg,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 5),
                      hintText: isArabic
                          ? 'تعديل كل النسخ المحددة...'
                          : 'Edit selected occurrences...',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message:
                    isArabic ? 'تحديد التالي (Ctrl+D)' : 'Add Next (Ctrl+D)',
                child: InkWell(
                  key: const Key('editor_multi_next_btn'),
                  onTap: onAddNext,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                      color: border.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      '+D',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                key: const Key('editor_multi_apply_btn'),
                onTap: onApplyAll,
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    isArabic ? 'تطبيق' : 'Apply',
                    style: const TextStyle(
                      fontSize: 10.8,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              InkWell(
                key: const Key('editor_multi_close_btn'),
                onTap: onClose,
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close_rounded,
                      size: 14, color: Color(0xFF8C8C8C)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating VS Code Lightbulb (`Ctrl+.`) Quick Fix & Code Actions menu.
class QudsQuickActionsMenu extends StatelessWidget {
  const QudsQuickActionsMenu({
    super.key,
    required this.quickFixes,
    required this.isDark,
    required this.isArabic,
    required this.onApplyQuickFix,
    required this.onRenameSymbol,
    required this.onFormat,
    required this.onToggleComment,
    required this.onClose,
    this.onExtractFunction,
    this.onExtractVariable,
    this.onOrganizeImports,
  });

  final List<QudsQuickFix> quickFixes;
  final bool isDark;
  final bool isArabic;
  final void Function(QudsQuickFix fix) onApplyQuickFix;
  final VoidCallback? onRenameSymbol;
  final VoidCallback onFormat;
  final VoidCallback onToggleComment;
  final VoidCallback onClose;
  final VoidCallback? onExtractFunction;
  final VoidCallback? onExtractVariable;
  final VoidCallback? onOrganizeImports;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF252526) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF454545) : const Color(0xFFCBD5E1);
    final fg = isDark ? const Color(0xFFCCCCCC) : const Color(0xFF0F172A);

    Widget row({
      required Key key,
      required IconData icon,
      required Color color,
      required String title,
      String shortcut = '',
      required VoidCallback onTap,
    }) {
      return InkWell(
        key: key,
        onTap: () {
          onClose();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 11.8, color: fg),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (shortcut.isNotEmpty)
                Text(
                  shortcut,
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    color: Color(0xFF8C8C8C),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return TextFieldTapRegion(
      child: Material(
        color: Colors.transparent,
        child: Container(
          key: const Key('editor_quick_actions_menu'),
          width: 280,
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
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                color: const Color(0xFF007ACC).withValues(alpha: 0.16),
                child: Row(
                  children: [
                    const Icon(Icons.lightbulb_outline_rounded,
                        size: 14, color: Color(0xFFFACC15)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isArabic
                            ? 'إجراءات سريعة (Ctrl+.)'
                            : 'Quick Actions (Ctrl+.)',
                        style: TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onClose,
                      child: const Icon(Icons.close_rounded,
                          size: 14, color: Color(0xFF8C8C8C)),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < quickFixes.length; i++)
                row(
                  key: Key('quick_action_fix_$i'),
                  icon: Icons.bolt_rounded,
                  color: const Color(0xFFFACC15),
                  title: quickFixes[i].title,
                  onTap: () => onApplyQuickFix(quickFixes[i]),
                ),
              if (onRenameSymbol != null)
                row(
                  key: const Key('quick_action_rename'),
                  icon: Icons.drive_file_rename_outline_rounded,
                  color: const Color(0xFF38BDF8),
                  title: isArabic ? 'إعادة تسمية الرمز' : 'Rename Symbol',
                  shortcut: 'F2',
                  onTap: onRenameSymbol!,
                ),
              if (onExtractFunction != null)
                row(
                  key: const Key('quick_action_extract_fn'),
                  icon: Icons.functions_rounded,
                  color: const Color(0xFFA78BFA),
                  title: isArabic
                      ? 'استخراج دالة (Extract Function)'
                      : 'Extract Function',
                  onTap: onExtractFunction!,
                ),
              if (onExtractVariable != null)
                row(
                  key: const Key('quick_action_extract_var'),
                  icon: Icons.data_object_rounded,
                  color: const Color(0xFF38BDF8),
                  title: isArabic
                      ? 'استخراج متغير (Extract Variable)'
                      : 'Extract Variable',
                  onTap: onExtractVariable!,
                ),
              if (onOrganizeImports != null)
                row(
                  key: const Key('quick_action_organize_imports'),
                  icon: Icons.sort_by_alpha_rounded,
                  color: const Color(0xFF34D399),
                  title: isArabic
                      ? 'تنظيم وترتيب الاستيرادات (use)'
                      : 'Organize Imports (use)',
                  shortcut: 'Shift+Alt+O',
                  onTap: onOrganizeImports!,
                ),
              row(
                key: const Key('quick_action_format'),
                icon: Icons.auto_fix_high_rounded,
                color: const Color(0xFF4EC9B0),
                title: isArabic ? 'تنسيق المستند' : 'Format Document',
                shortcut: 'Shift+Alt+F',
                onTap: onFormat,
              ),
              row(
                key: const Key('quick_action_comment'),
                icon: Icons.comment_outlined,
                color: const Color(0xFF94A3B8),
                title: isArabic ? 'تعليق / إلغاء تعليق' : 'Toggle Comment',
                shortcut: 'Ctrl+/',
                onTap: onToggleComment,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line in a unified / side-by-side Git diff view (`+`, `-`, or ` `).
class QudsDiffLine {
  const QudsDiffLine({
    required this.kind,
    required this.text,
    this.oldLine,
    this.newLine,
  });

  /// `'context'`, `'added'`, or `'removed'`.
  final String kind;
  final String text;
  final int? oldLine;
  final int? newLine;
}

/// Computes a clean LCS-based line diff between [original] and [modified]
/// for the IDE Source Control Diff Viewer.
List<QudsDiffLine> computeLineDiff(String original, String modified) {
  final a = original.isEmpty ? const <String>[] : original.split('\n');
  final b = modified.isEmpty ? const <String>[] : modified.split('\n');
  final n = a.length;
  final m = b.length;

  // Guard huge files with fast linear fallback
  if (n * m > 250000) {
    final out = <QudsDiffLine>[];
    final maxLen = math.max(n, m);
    for (var i = 0; i < maxLen; i++) {
      if (i < n && i < m && a[i] == b[i]) {
        out.add(QudsDiffLine(
            kind: 'context', text: a[i], oldLine: i + 1, newLine: i + 1));
      } else {
        if (i < n) {
          out.add(QudsDiffLine(kind: 'removed', text: a[i], oldLine: i + 1));
        }
        if (i < m) {
          out.add(QudsDiffLine(kind: 'added', text: b[i], newLine: i + 1));
        }
      }
    }
    return out;
  }

  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = a[i] == b[j]
          ? dp[i + 1][j + 1] + 1
          : math.max(dp[i + 1][j], dp[i][j + 1]);
    }
  }

  final out = <QudsDiffLine>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      out.add(QudsDiffLine(
          kind: 'context', text: a[i], oldLine: i + 1, newLine: j + 1));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      out.add(QudsDiffLine(kind: 'removed', text: a[i], oldLine: i + 1));
      i++;
    } else {
      out.add(QudsDiffLine(kind: 'added', text: b[j], newLine: j + 1));
      j++;
    }
  }
  while (i < n) {
    out.add(QudsDiffLine(kind: 'removed', text: a[i], oldLine: i + 1));
    i++;
  }
  while (j < m) {
    out.add(QudsDiffLine(kind: 'added', text: b[j], newLine: j + 1));
    j++;
  }
  return out;
}

/// Counts matches of [needle] in [source] with optional [caseSensitive] and
/// [wholeWord] boundaries.
int qudsCountTextMatches(
  String source,
  String needle, {
  bool caseSensitive = true,
  bool wholeWord = false,
}) {
  if (needle.isEmpty) return 0;
  final esc = RegExp.escape(needle);
  final pat =
      RegExp(wholeWord ? '\\b$esc\\b' : esc, caseSensitive: caseSensitive);
  return pat.allMatches(source).length;
}

/// Replaces all matches of [needle] in [source] with [replacement].
String qudsReplaceTextMatches(
  String source,
  String needle,
  String replacement, {
  bool caseSensitive = true,
  bool wholeWord = false,
}) {
  if (needle.isEmpty) return source;
  final esc = RegExp.escape(needle);
  final pat =
      RegExp(wholeWord ? '\\b$esc\\b' : esc, caseSensitive: caseSensitive);
  return source.replaceAll(pat, replacement);
}

// =============================================================================
// v2.7 PRO FEATURES: OVERVIEW RULER, PEEK DEFINITION & REFERENCES, TODO SCANNER,
// AND ENHANCED SIGNATURE HELP BAR
// =============================================================================

/// VS Code Overview Ruler: thin vertical diagnostic/marker strip along the
/// scrollbar showing errors, warnings, bookmarks, find hits, and modified lines.
class QudsOverviewRuler extends StatelessWidget {
  const QudsOverviewRuler({
    super.key,
    required this.totalLines,
    required this.activeLine,
    required this.errorLines,
    required this.warningLines,
    required this.findMatchLines,
    required this.bookmarkLines,
    required this.modifiedLines,
    required this.isDark,
    required this.onJumpToLine,
  });

  final int totalLines;
  final int activeLine;
  final Set<int> errorLines;
  final Set<int> warningLines;
  final Set<int> findMatchLines;
  final Set<int> bookmarkLines;
  final Set<int> modifiedLines;
  final bool isDark;
  final void Function(int line) onJumpToLine;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = math.max(1.0, constraints.maxHeight);
        final lines = math.max(1, totalLines);
        return GestureDetector(
          key: const Key('editor_overview_ruler'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            final frac = (details.localPosition.dy / h).clamp(0.0, 1.0);
            final targetLine = (frac * lines).round().clamp(1, lines);
            onJumpToLine(targetLine);
          },
          child: Container(
            width: 11,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF3F3F3),
              border: Border(
                left: BorderSide(
                  color: isDark
                      ? const Color(0xFF333333)
                      : const Color(0xFFD4D4D4),
                ),
              ),
            ),
            child: CustomPaint(
              painter: _OverviewRulerPainter(
                totalLines: lines,
                activeLine: activeLine,
                errorLines: errorLines,
                warningLines: warningLines,
                findMatchLines: findMatchLines,
                bookmarkLines: bookmarkLines,
                modifiedLines: modifiedLines,
                isDark: isDark,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OverviewRulerPainter extends CustomPainter {
  _OverviewRulerPainter({
    required this.totalLines,
    required this.activeLine,
    required this.errorLines,
    required this.warningLines,
    required this.findMatchLines,
    required this.bookmarkLines,
    required this.modifiedLines,
    required this.isDark,
  });

  final int totalLines;
  final int activeLine;
  final Set<int> errorLines;
  final Set<int> warningLines;
  final Set<int> findMatchLines;
  final Set<int> bookmarkLines;
  final Set<int> modifiedLines;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    double yFor(int line) {
      if (totalLines <= 1) return 6.0;
      return ((line - 1) / (totalLines - 1)).clamp(0.0, 1.0) *
              (size.height - 6.0) +
          2.0;
    }

    void drawTicks(Set<int> lines, Color color, double left, double width,
        {double height = 2.6}) {
      if (lines.isEmpty) return;
      final paint = Paint()..color = color;
      for (final l in lines) {
        final y = yFor(l);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, y, width, height),
            const Radius.circular(1),
          ),
          paint,
        );
      }
    }

    drawTicks(modifiedLines, const Color(0xFF22C55E), 0.5, 2.5, height: 3.0);
    drawTicks(bookmarkLines, const Color(0xFF38BDF8), 1.5, 4.0, height: 3.2);
    drawTicks(findMatchLines, const Color(0xFF60A5FA), 2.5, 5.5, height: 2.4);
    drawTicks(warningLines, const Color(0xFFF59E0B), 4.0, 6.0, height: 2.8);
    drawTicks(errorLines, const Color(0xFFEF4444), 4.0, 6.5, height: 3.2);

    // Active caret line indicator
    final caretY = yFor(activeLine);
    canvas.drawRect(
      Rect.fromLTWH(0, caretY, size.width, 1.8),
      Paint()
        ..color = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A),
    );
  }

  @override
  bool shouldRepaint(covariant _OverviewRulerPainter oldDelegate) {
    return oldDelegate.totalLines != totalLines ||
        oldDelegate.activeLine != activeLine ||
        oldDelegate.errorLines != errorLines ||
        oldDelegate.warningLines != warningLines ||
        oldDelegate.findMatchLines != findMatchLines ||
        oldDelegate.bookmarkLines != bookmarkLines ||
        oldDelegate.modifiedLines != modifiedLines ||
        oldDelegate.isDark != isDark;
  }
}

/// A symbol reference or definition match discovered across workspace files.
class QudsReferenceHit {
  const QudsReferenceHit({
    required this.filePath,
    required this.line,
    required this.column,
    required this.lineText,
    required this.isDefinition,
  });

  final String filePath;
  final int line;
  final int column;
  final String lineText;
  final bool isDefinition;
}

/// Scans all [files] in a workspace for exact identifier occurrences of [symbol]
/// and marks definitions (`class Foo:`, `foo(...):`, `var foo =`, etc.) first.
List<QudsReferenceHit> findWorkspaceReferences(
  Map<String, String> files,
  String symbol,
) {
  final sym = symbol.trim();
  if (sym.isEmpty) return const [];
  final esc = RegExp.escape(sym);
  final wordRe = RegExp('\\b$esc\\b');
  final defRe = RegExp(
    '^\\s*(?:class|enum|struct|interface|extension|fn|def|var|const)?\\s*$esc\\s*(?:\\(|:|->|=)',
  );
  final defs = <QudsReferenceHit>[];
  final refs = <QudsReferenceHit>[];
  final sortedPaths = files.keys.toList()..sort();
  for (final fp in sortedPaths) {
    if (fp.endsWith('/.keep')) continue;
    final src = files[fp] ?? '';
    final lines = src.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final lineStr = lines[i];
      final m = wordRe.firstMatch(lineStr);
      if (m == null) continue;
      final isDef =
          defRe.hasMatch(lineStr) && !lineStr.trimLeft().startsWith('#');
      final hit = QudsReferenceHit(
        filePath: fp,
        line: i + 1,
        column: m.start + 1,
        lineText: lineStr.trim(),
        isDefinition: isDef,
      );
      if (isDef) {
        defs.add(hit);
      } else {
        refs.add(hit);
      }
      if (defs.length + refs.length >= 200) break;
    }
  }
  return [...defs, ...refs];
}

/// VS Code inline Peek Definition & Find All References panel (`Alt+F12` / `Shift+F12`).
class QudsPeekDefinitionPanel extends StatefulWidget {
  const QudsPeekDefinitionPanel({
    super.key,
    required this.symbol,
    required this.hits,
    required this.files,
    required this.isDark,
    required this.isArabic,
    required this.onJumpToHit,
    required this.onClose,
  });

  final String symbol;
  final List<QudsReferenceHit> hits;
  final Map<String, String> files;
  final bool isDark;
  final bool isArabic;
  final void Function(QudsReferenceHit hit) onJumpToHit;
  final VoidCallback onClose;

  @override
  State<QudsPeekDefinitionPanel> createState() =>
      _QudsPeekDefinitionPanelState();
}

class _QudsPeekDefinitionPanelState extends State<QudsPeekDefinitionPanel> {
  int _selectedIdx = 0;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF1B2432) : const Color(0xFFF8FAFC);
    final headerBg =
        widget.isDark ? const Color(0xFF0E3A5D) : const Color(0xFFDBEAFE);
    final border =
        widget.isDark ? const Color(0xFF0284C7) : const Color(0xFF3B82F6);
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final safeIdx =
        widget.hits.isEmpty ? 0 : _selectedIdx.clamp(0, widget.hits.length - 1);
    final selected = widget.hits.isEmpty ? null : widget.hits[safeIdx];

    List<String> previewLines = const [];
    int startLine = 1;
    if (selected != null) {
      final allLines = (widget.files[selected.filePath] ?? '').split('\n');
      startLine = math.max(1, selected.line - 3);
      final endLine = math.min(allLines.length, selected.line + 7);
      previewLines = allLines.sublist(startLine - 1, endLine);
    }

    return Container(
      key: const Key('ide_peek_definition_panel'),
      height: 215,
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          top: BorderSide(color: border, width: 2),
          bottom: BorderSide(color: border, width: 2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            color: headerBg,
            child: Row(
              children: [
                Icon(Icons.saved_search_rounded, size: 15, color: border),
                const SizedBox(width: 6),
                Text(
                  widget.isArabic
                      ? 'معاينة التعريف والمراجع: ${widget.symbol}'
                      : 'Peek Definition & References: ${widget.symbol}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: border.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    widget.isArabic
                        ? '${widget.hits.length} مرجع'
                        : '${widget.hits.length} refs',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
                const Spacer(),
                if (selected != null)
                  TextButton.icon(
                    onPressed: () => widget.onJumpToHit(selected),
                    icon: const Icon(Icons.open_in_new_rounded, size: 13),
                    label: Text(
                      widget.isArabic ? 'فتح الملف' : 'Open File',
                      style: const TextStyle(fontSize: 10.5),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: fg,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 24),
                    ),
                  ),
                IconButton(
                  key: const Key('ide_peek_close_btn'),
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close_rounded, size: 15, color: fg),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                  tooltip: widget.isArabic ? 'إغلاق (Esc)' : 'Close (Esc)',
                ),
              ],
            ),
          ),
          // Body: Code snippet + References list
          Expanded(
            child: widget.hits.isEmpty
                ? Center(
                    child: Text(
                      widget.isArabic
                          ? 'لم يتم العثور على مراجع للرمز "${widget.symbol}".'
                          : 'No references found for "${widget.symbol}".',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  )
                : Row(
                    children: [
                      // Code snippet viewer (LTR)
                      Expanded(
                        flex: 3,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Container(
                            color: widget.isDark
                                ? const Color(0xFF141B26)
                                : Colors.white,
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 6),
                              itemCount: previewLines.length,
                              itemBuilder: (context, idx) {
                                final ln = startLine + idx;
                                final isTarget =
                                    selected != null && ln == selected.line;
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1.5),
                                  color: isTarget
                                      ? border.withValues(alpha: 0.22)
                                      : Colors.transparent,
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 34,
                                        child: Text(
                                          '$ln',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: 11,
                                            color: isTarget ? border : muted,
                                            fontWeight: isTarget
                                                ? FontWeight.w800
                                                : FontWeight.normal,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          previewLines[idx],
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: 11.5,
                                            color: fg,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      Container(width: 1, color: border.withValues(alpha: 0.4)),
                      // References list
                      Expanded(
                        flex: 2,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: widget.hits.length,
                          itemBuilder: (context, i) {
                            final h = widget.hits[i];
                            final active = i == safeIdx;
                            return InkWell(
                              onTap: () => setState(() => _selectedIdx = i),
                              onDoubleTap: () => widget.onJumpToHit(h),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                color: active
                                    ? border.withValues(alpha: 0.22)
                                    : Colors.transparent,
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: h.isDefinition
                                            ? const Color(0xFF10B981)
                                                .withValues(alpha: 0.22)
                                            : border.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        h.isDefinition ? 'DEF' : 'REF',
                                        style: TextStyle(
                                          fontFamily: 'JetBrainsMono',
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          color: h.isDefinition
                                              ? const Color(0xFF10B981)
                                              : border,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${h.filePath}:${h.line}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: fg,
                                            ),
                                          ),
                                          Text(
                                            h.lineText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 9.8,
                                              color: muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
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

/// Discovered `TODO`, `FIXME`, `HACK`, or `NOTE` annotation in a workspace.
class QudsTodoItem {
  const QudsTodoItem({
    required this.filePath,
    required this.line,
    required this.tag,
    required this.message,
  });

  final String filePath;
  final int line;
  final String tag;
  final String message;
}

/// Scans all [files] in the workspace for `TODO`, `FIXME`, `HACK`, and `NOTE`
/// comments.
List<QudsTodoItem> scanWorkspaceTodos(Map<String, String> files) {
  final re = RegExp(
    r'(?:#|//)\s*(TODO|FIXME|HACK|NOTE)\b[:\s-]*(.*)$',
    caseSensitive: false,
  );
  final out = <QudsTodoItem>[];
  final keys = files.keys.toList()..sort();
  for (final fp in keys) {
    if (fp.endsWith('/.keep') ||
        fp.startsWith('packages/') ||
        fp.contains('/packages/')) {
      continue;
    }
    final lines = (files[fp] ?? '').split('\n');
    for (var i = 0; i < lines.length; i++) {
      final m = re.firstMatch(lines[i]);
      if (m != null) {
        final tag = (m.group(1) ?? 'TODO').toUpperCase();
        final msg = (m.group(2) ?? '').trim();
        out.add(QudsTodoItem(
          filePath: fp,
          line: i + 1,
          tag: tag,
          message: msg.isEmpty ? lines[i].trim() : msg,
        ));
      }
    }
  }
  return out;
}

/// Enhanced VS Code Signature Help bar highlighting the active parameter in
/// cyan bold alongside optional documentation.
class QudsRichSignatureBar extends StatelessWidget {
  const QudsRichSignatureBar({
    super.key,
    required this.signatureHelp,
    required this.palette,
  });

  final QudsSignatureHelp signatureHelp;
  final QudsEditorThemePalette palette;

  @override
  Widget build(BuildContext context) {
    final label = signatureHelp.label;
    final activeIdx = signatureHelp.activeParameter;
    final fnColor = Color(palette.colorFor(QudsTokenCategory.functionName));
    final fgColor = Color(palette.foreground);
    final mutedColor = Color(palette.gutterForeground);
    const activeParamColor = Color(0xFF38BDF8);

    final spans = <TextSpan>[];
    final openIdx = label.indexOf('(');
    final closeIdx = label.lastIndexOf(')');
    if (openIdx >= 0 && closeIdx > openIdx) {
      spans.add(TextSpan(
        text: label.substring(0, openIdx + 1),
        style: TextStyle(color: fnColor, fontWeight: FontWeight.w700),
      ));
      final paramStr = label.substring(openIdx + 1, closeIdx);
      final parts = paramStr.isEmpty ? <String>[] : paramStr.split(',');
      for (var i = 0; i < parts.length; i++) {
        if (i > 0) {
          spans.add(TextSpan(text: ',', style: TextStyle(color: mutedColor)));
        }
        final isActive = i == activeIdx;
        spans.add(TextSpan(
          text: parts[i],
          style: TextStyle(
            color: isActive ? activeParamColor : fgColor,
            fontWeight: isActive ? FontWeight.w900 : FontWeight.normal,
            decoration:
                isActive ? TextDecoration.underline : TextDecoration.none,
            decorationColor: activeParamColor,
          ),
        ));
      }
      spans.add(TextSpan(
        text: label.substring(closeIdx),
        style: TextStyle(color: fnColor),
      ));
    } else {
      spans.add(TextSpan(text: label, style: TextStyle(color: fnColor)));
    }

    return Container(
      key: const Key('editor_rich_signature_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Color(palette.activeLineBackground),
        border: Border(
          bottom: BorderSide(color: mutedColor.withValues(alpha: 0.25)),
        ),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            Icon(Icons.functions_rounded, size: 14, color: activeParamColor),
            const SizedBox(width: 7),
            Expanded(
              child: RichText(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontFamilyFallback: ['Cairo', 'IBMPlexSansArabic'],
                    fontSize: 11.5,
                  ),
                  children: spans,
                ),
              ),
            ),
            if (signatureHelp.documentation != null &&
                signatureHelp.documentation!.trim().isNotEmpty) ...[
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  signatureHelp.documentation!.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: mutedColor),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// v2.8 FEATURE 5: SMART REFACTORING ENGINE
// (Extract Function, Extract Variable, Organize Imports)
// =============================================================================

/// Extracts the selected expression/block `[selStart, selEnd)` into a clean
/// top-level Quds 1.2 helper function named [fnName] and replaces the selection
/// with a call `$fnName()`.
String qudsExtractFunction(
  String source,
  int selStart,
  int selEnd, {
  String fnName = 'extractedHelper',
}) {
  final s = selStart.clamp(0, source.length);
  final e = selEnd.clamp(s, source.length);
  if (e <= s) return source;
  final selected = source.substring(s, e);
  final trimmed = selected.trim();
  if (trimmed.isEmpty) return source;

  // Detect leading indentation of the line containing selStart
  final lineStart = source.lastIndexOf('\n', math.max(0, s - 1)) + 1;
  final prefixOnLine = source.substring(lineStart, s);
  final indentMatch = RegExp(r'^(\s*)').firstMatch(prefixOnLine);
  final baseIndent = indentMatch?.group(1) ?? '';

  // Normalize extracted block lines to 2-space body indent
  final rawLines = trimmed.split('\n');
  final isSingleExpr = rawLines.length == 1 && !trimmed.contains('=');
  final bodyBuf = StringBuffer();
  if (isSingleExpr) {
    bodyBuf.writeln('  return $trimmed');
  } else {
    for (final l in rawLines) {
      final stripped = l.startsWith(baseIndent)
          ? l.substring(baseIndent.length)
          : l.trimLeft();
      bodyBuf.writeln('  $stripped');
    }
  }

  final replaced = '${source.substring(0, s)}$fnName()${source.substring(e)}';
  return '${replaced.trimRight()}\n\n$fnName():\n${bodyBuf.toString().trimRight()}\n';
}

/// Extracts the selected expression `[selStart, selEnd)` into a local binding
/// `$varName = <expr>` right above the current line.
String qudsExtractVariable(
  String source,
  int selStart,
  int selEnd, {
  String varName = 'extractedValue',
}) {
  final s = selStart.clamp(0, source.length);
  final e = selEnd.clamp(s, source.length);
  if (e <= s) return source;
  final expr = source.substring(s, e).trim();
  if (expr.isEmpty || expr.contains('\n')) return source;

  final lineStart = source.lastIndexOf('\n', math.max(0, s - 1)) + 1;
  final linePrefix = source.substring(lineStart, s);
  final indent = RegExp(r'^(\s*)').firstMatch(linePrefix)?.group(1) ?? '';
  final beforeLine = source.substring(0, lineStart);
  final afterLineStart =
      '${source.substring(lineStart, s)}$varName${source.substring(e)}';
  return '$beforeLine$indent$varName = $expr\n$afterLineStart';
}

/// Deduplicates and sorts top-of-file Quds `use` imports into 3 clean groups:
/// 1) `use quds:*` SDK imports,
/// 2) `use package:*` Pub/Dart imports,
/// 3) local `use` imports.
String qudsOrganizeImports(String source) {
  final lines = source.split('\n');
  final headerComments = <String>[];
  final qudsUses = <String>{};
  final pkgUses = <String>{};
  final localUses = <String>{};
  final rest = <String>[];

  var seenNonHeader = false;
  for (final l in lines) {
    final t = l.trim();
    if (!seenNonHeader && (t.isEmpty || t.startsWith('#'))) {
      headerComments.add(l);
      continue;
    }
    if (t.startsWith('use ')) {
      seenNonHeader = true;
      if (t.startsWith('use quds:')) {
        qudsUses.add(t);
      } else if (t.startsWith('use package:') || t.startsWith('use dart:')) {
        pkgUses.add(t);
      } else {
        localUses.add(t);
      }
    } else {
      seenNonHeader = true;
      rest.add(l);
    }
  }

  if (qudsUses.isEmpty && pkgUses.isEmpty && localUses.isEmpty) {
    return source;
  }

  final out = <String>[];
  while (headerComments.isNotEmpty && headerComments.last.trim().isEmpty) {
    headerComments.removeLast();
  }
  out.addAll(headerComments);
  final sortedQuds = qudsUses.toList()..sort();
  final sortedPkg = pkgUses.toList()..sort();
  final sortedLocal = localUses.toList()..sort();
  if (sortedQuds.isNotEmpty) out.addAll(sortedQuds);
  if (sortedPkg.isNotEmpty) out.addAll(sortedPkg);
  if (sortedLocal.isNotEmpty) out.addAll(sortedLocal);

  while (rest.isNotEmpty && rest.first.trim().isEmpty) {
    rest.removeAt(0);
  }
  if (rest.isNotEmpty) {
    out.add('');
    out.addAll(rest);
  }
  return out.join('\n');
}
