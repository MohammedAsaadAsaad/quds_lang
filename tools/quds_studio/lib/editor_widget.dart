/// Reusable multi-language Flutter Code Editor widget backed by
/// `package:quds/editor_engine.dart`.
///
/// Adapts automatically to the active file type (`StudioEditorLanguage`):
/// - **Quds (`.quds`)**: full `QudsEditorEngine` syntax & semantic highlighting,
///   clickable breakpoint gutter, paused-line highlight, error squiggles +
///   one-click Quick Fixes, autocomplete, signature help, and smart indentation.
/// - **JSON (`.json`)**: dedicated JSON syntax highlighting, real `jsonDecode`
///   validation (`JSON01` with exact line/column), and pretty-print formatting.
/// - **QHTML / HTML (`.qhtml`, `.html`, `.svg`)**: frontmatter + template
///   (`{{ }}`, `{% %}`) + HTML tag/attribute highlighting without Quds errors.
/// - **CSS (`.css`), YAML (`.yaml`/`.yml`), `.env`, CSV (`.csv`), Plain text**:
///   dedicated lightweight tokenizers with zero false Quds diagnostics.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart' show QudsBreakpoint;

import 'editor_vscode_features.dart';
import 'ide_studios/sticky_scroll_bar.dart';
import 'studio_power_tools.dart';

export 'editor_vscode_features.dart';
export 'ide_pro_studio_tools.dart';
export 'ide_studios/ide_studios.dart';
export 'ide_visual_inspectors.dart';

/// File-type mode for [QudsSyntaxTextController] and [QudsCodeEditorView].
enum StudioEditorLanguage {
  quds,
  json,
  qhtml,
  html,
  css,
  javascript,
  yaml,
  sql,
  dart,
  env,
  markdown,
  csv,
  plain;

  /// Detects the appropriate editor language from a workspace/file path.
  static StudioEditorLanguage fromFileName(String fileName) {
    final normalized = fileName.trim().toLowerCase();
    if (normalized.isEmpty) return StudioEditorLanguage.quds;
    final slash = normalized.lastIndexOf('/');
    final base = slash >= 0 ? normalized.substring(slash + 1) : normalized;

    if (base == '.env' || base.endsWith('.env') || base.startsWith('.env.')) {
      return StudioEditorLanguage.env;
    }
    if (base.endsWith('.quds')) return StudioEditorLanguage.quds;
    if (base.endsWith('.json')) return StudioEditorLanguage.json;
    if (base.endsWith('.qhtml')) return StudioEditorLanguage.qhtml;
    if (base.endsWith('.html') ||
        base.endsWith('.htm') ||
        base.endsWith('.svg') ||
        base.endsWith('.xml')) {
      return StudioEditorLanguage.html;
    }
    if (base.endsWith('.css') || base.endsWith('.scss')) {
      return StudioEditorLanguage.css;
    }
    if (base.endsWith('.js') ||
        base.endsWith('.mjs') ||
        base.endsWith('.cjs') ||
        base.endsWith('.ts') ||
        base.endsWith('.jsx') ||
        base.endsWith('.tsx')) {
      return StudioEditorLanguage.javascript;
    }
    if (base.endsWith('.yaml') || base.endsWith('.yml')) {
      return StudioEditorLanguage.yaml;
    }
    if (base.endsWith('.sql')) return StudioEditorLanguage.sql;
    if (base.endsWith('.dart')) return StudioEditorLanguage.dart;
    if (base.endsWith('.md') || base.endsWith('.markdown')) {
      return StudioEditorLanguage.markdown;
    }
    if (base.endsWith('.csv') || base.endsWith('.tsv')) {
      return StudioEditorLanguage.csv;
    }
    return StudioEditorLanguage.plain;
  }

  /// Maps to [QudsDocumentLanguage] for shared multi-language autocomplete.
  QudsDocumentLanguage get documentLanguage => switch (this) {
        StudioEditorLanguage.quds => QudsDocumentLanguage.quds,
        StudioEditorLanguage.qhtml => QudsDocumentLanguage.qhtml,
        StudioEditorLanguage.html => QudsDocumentLanguage.html,
        StudioEditorLanguage.css => QudsDocumentLanguage.css,
        StudioEditorLanguage.javascript => QudsDocumentLanguage.javascript,
        StudioEditorLanguage.json => QudsDocumentLanguage.json,
        StudioEditorLanguage.yaml => QudsDocumentLanguage.yaml,
        StudioEditorLanguage.sql => QudsDocumentLanguage.sql,
        StudioEditorLanguage.dart => QudsDocumentLanguage.dart,
        StudioEditorLanguage.env => QudsDocumentLanguage.env,
        StudioEditorLanguage.markdown => QudsDocumentLanguage.markdown,
        StudioEditorLanguage.csv ||
        StudioEditorLanguage.plain =>
          QudsDocumentLanguage.text,
      };

  String get badgeLabel => switch (this) {
        StudioEditorLanguage.quds => 'QUDS',
        StudioEditorLanguage.json => 'JSON',
        StudioEditorLanguage.qhtml => 'QHTML',
        StudioEditorLanguage.html => 'HTML',
        StudioEditorLanguage.css => 'CSS',
        StudioEditorLanguage.javascript => 'JS/TS',
        StudioEditorLanguage.yaml => 'YAML',
        StudioEditorLanguage.sql => 'SQL',
        StudioEditorLanguage.dart => 'DART',
        StudioEditorLanguage.env => '.ENV',
        StudioEditorLanguage.markdown => 'MD',
        StudioEditorLanguage.csv => 'CSV',
        StudioEditorLanguage.plain => 'TEXT',
      };

  Color get badgeColor => switch (this) {
        StudioEditorLanguage.quds => const Color(0xFF38BDF8),
        StudioEditorLanguage.json => const Color(0xFFF59E0B),
        StudioEditorLanguage.qhtml => const Color(0xFF38BDF8),
        StudioEditorLanguage.html => const Color(0xFFF97316),
        StudioEditorLanguage.css => const Color(0xFFA855F7),
        StudioEditorLanguage.javascript => const Color(0xFFFACC15),
        StudioEditorLanguage.yaml => const Color(0xFF10B981),
        StudioEditorLanguage.sql => const Color(0xFF2DD4BF),
        StudioEditorLanguage.dart => const Color(0xFF0EA5E9),
        StudioEditorLanguage.env => const Color(0xFFEC4899),
        StudioEditorLanguage.markdown => const Color(0xFF94A3B8),
        StudioEditorLanguage.csv => const Color(0xFF14B8A6),
        StudioEditorLanguage.plain => const Color(0xFF94A3B8),
      };

  IconData get icon => switch (this) {
        StudioEditorLanguage.quds => Icons.code_rounded,
        StudioEditorLanguage.json => Icons.data_object_rounded,
        StudioEditorLanguage.qhtml => Icons.web_rounded,
        StudioEditorLanguage.html => Icons.html_rounded,
        StudioEditorLanguage.css => Icons.style_rounded,
        StudioEditorLanguage.javascript => Icons.javascript_rounded,
        StudioEditorLanguage.yaml => Icons.tune_rounded,
        StudioEditorLanguage.sql => Icons.storage_rounded,
        StudioEditorLanguage.dart => Icons.flutter_dash_rounded,
        StudioEditorLanguage.env => Icons.vpn_key_outlined,
        StudioEditorLanguage.markdown => Icons.article_outlined,
        StudioEditorLanguage.csv => Icons.table_chart_outlined,
        StudioEditorLanguage.plain => Icons.description_outlined,
      };

  String title(bool isArabic) => switch (this) {
        StudioEditorLanguage.quds =>
          isArabic ? 'محرر كود Quds' : 'Quds Code Editor',
        StudioEditorLanguage.json => isArabic ? 'محرر JSON' : 'JSON Editor',
        StudioEditorLanguage.qhtml => isArabic ? 'محرر QHTML' : 'QHTML Editor',
        StudioEditorLanguage.html => isArabic ? 'محرر HTML' : 'HTML Editor',
        StudioEditorLanguage.css => isArabic ? 'محرر CSS' : 'CSS Editor',
        StudioEditorLanguage.javascript =>
          isArabic ? 'محرر JavaScript' : 'JS/TS Editor',
        StudioEditorLanguage.yaml => isArabic ? 'محرر YAML' : 'YAML Editor',
        StudioEditorLanguage.sql => isArabic ? 'محرر SQL' : 'SQL Editor',
        StudioEditorLanguage.dart => isArabic ? 'محرر Dart' : 'Dart Editor',
        StudioEditorLanguage.env => isArabic ? 'إعدادات .ENV' : '.ENV Config',
        StudioEditorLanguage.markdown =>
          isArabic ? 'محرر Markdown' : 'Markdown Editor',
        StudioEditorLanguage.csv => isArabic ? 'بيانات CSV' : 'CSV Editor',
        StudioEditorLanguage.plain => isArabic ? 'محرر نص' : 'Text Editor',
      };

  bool get supportsBreakpoints => this == StudioEditorLanguage.quds;

  bool get supportsCommentToggle =>
      this == StudioEditorLanguage.quds ||
      this == StudioEditorLanguage.yaml ||
      this == StudioEditorLanguage.env;

  bool get supportsFormat =>
      this == StudioEditorLanguage.quds || this == StudioEditorLanguage.json;
}

/// Computes foldable block ranges for any supported [StudioEditorLanguage]:
/// - Quds & YAML: colon-indented blocks + multi-line `()`/`[]`/`{}` + triple strings + `/* */`
/// - JSON, Dart, JS, CSS, SQL: multi-line `{...}`, `[...]`, `(...)`, `/* ... */`
/// - HTML / QHTML: multi-line `<tag>...</tag>` elements, frontmatter `---`, comments
/// - Markdown: fenced code blocks (` ```...``` `) and heading sections
List<QudsFoldRange> computeGenericFoldRanges(
  String source,
  StudioEditorLanguage lang,
) {
  if (source.isEmpty) return const [];
  if (lang == StudioEditorLanguage.quds || lang == StudioEditorLanguage.yaml) {
    return QudsEditorEngine.computeFoldRangesForSource(source);
  }
  final lines = source.split('\n');
  final bestEndByStart = <int, int>{};

  void record(int startLine, int endLine) {
    if (startLine < 1 || endLine <= startLine || endLine > lines.length) return;
    final prev = bestEndByStart[startLine];
    if (prev == null || endLine > prev) {
      bestEndByStart[startLine] = endLine;
    }
  }

  if (lang == StudioEditorLanguage.markdown) {
    int? fenceStart;
    final headingStack = <({int level, int startLine})>[];
    for (var i = 0; i < lines.length; i++) {
      final lineNum = i + 1;
      final t = lines[i].trimLeft();
      if (t.startsWith('```')) {
        if (fenceStart == null) {
          fenceStart = lineNum;
        } else {
          record(fenceStart, lineNum);
          fenceStart = null;
        }
        continue;
      }
      if (fenceStart != null) continue;
      final hm = RegExp(r'^(#{1,6})\s+').firstMatch(t);
      if (hm != null) {
        final lvl = hm.group(1)!.length;
        while (headingStack.isNotEmpty && headingStack.last.level >= lvl) {
          final prev = headingStack.removeLast();
          var end = lineNum - 1;
          while (end > prev.startLine && lines[end - 1].trim().isEmpty) {
            end--;
          }
          record(prev.startLine, end);
        }
        headingStack.add((level: lvl, startLine: lineNum));
      }
    }
    while (headingStack.isNotEmpty) {
      final prev = headingStack.removeLast();
      var end = lines.length;
      while (end > prev.startLine && lines[end - 1].trim().isEmpty) {
        end--;
      }
      record(prev.startLine, end);
    }
  } else if (lang == StudioEditorLanguage.html ||
      lang == StudioEditorLanguage.qhtml) {
    const voidTags = <String>{
      'area',
      'base',
      'br',
      'col',
      'embed',
      'hr',
      'img',
      'input',
      'link',
      'meta',
      'param',
      'source',
      'track',
      'wbr',
    };
    final tagStack = <({String tag, int startLine})>[];
    final openRe = RegExp(r'<([A-Za-z][A-Za-z0-9:-]*)\b[^>]*?(/?)>');
    final closeRe = RegExp(r'</([A-Za-z][A-Za-z0-9:-]*)\s*>');
    int? fmStart;
    for (var i = 0; i < lines.length; i++) {
      final lineNum = i + 1;
      final raw = lines[i];
      if (lang == StudioEditorLanguage.qhtml && raw.trim() == '---') {
        if (fmStart == null && lineNum <= 2) {
          fmStart = lineNum;
        } else if (fmStart != null) {
          record(fmStart, lineNum);
          fmStart = null;
        }
        continue;
      }
      if (fmStart != null) continue;
      final events = <({int pos, bool isClose, String tag})>[];
      for (final m in openRe.allMatches(raw)) {
        final tag = m.group(1)!.toLowerCase();
        final selfClosing = m.group(2) == '/';
        if (!selfClosing && !voidTags.contains(tag)) {
          events.add((pos: m.start, isClose: false, tag: tag));
        }
      }
      for (final m in closeRe.allMatches(raw)) {
        events
            .add((pos: m.start, isClose: true, tag: m.group(1)!.toLowerCase()));
      }
      events.sort((a, b) => a.pos.compareTo(b.pos));
      for (final ev in events) {
        if (!ev.isClose) {
          tagStack.add((tag: ev.tag, startLine: lineNum));
        } else {
          for (var k = tagStack.length - 1; k >= 0; k--) {
            if (tagStack[k].tag == ev.tag) {
              final opened = tagStack[k];
              tagStack.removeRange(k, tagStack.length);
              record(opened.startLine, lineNum);
              break;
            }
          }
        }
      }
    }
  } else {
    // Bracket/brace/paren & block-comment folding for JSON, Dart, JS, CSS, SQL, plain
    final stack = <({int openChar, int startLine})>[];
    var inBlockComment = false;
    var blockCommentStart = 0;
    for (var i = 0; i < lines.length; i++) {
      final lineNum = i + 1;
      final raw = lines[i];
      final len = raw.length;
      int? quote;
      var escaped = false;
      var j = 0;
      while (j < len) {
        final c = raw.codeUnitAt(j);
        if (inBlockComment) {
          if (c == 0x2A && j + 1 < len && raw.codeUnitAt(j + 1) == 0x2F) {
            inBlockComment = false;
            record(blockCommentStart, lineNum);
            j += 2;
            continue;
          }
          j++;
          continue;
        }
        if (quote != null) {
          if (escaped) {
            escaped = false;
          } else if (c == 0x5C) {
            escaped = true;
          } else if (c == quote) {
            quote = null;
          }
          j++;
          continue;
        }
        if (c == 0x2F && j + 1 < len) {
          final n = raw.codeUnitAt(j + 1);
          if (n == 0x2F) break;
          if (n == 0x2A) {
            inBlockComment = true;
            blockCommentStart = lineNum;
            j += 2;
            continue;
          }
        }
        if (c == 0x22 || c == 0x27 || c == 0x60) {
          quote = c;
          escaped = false;
          j++;
          continue;
        }
        if (c == 0x7B || c == 0x5B || c == 0x28) {
          stack.add((openChar: c, startLine: lineNum));
        } else if (c == 0x7D || c == 0x5D || c == 0x29) {
          final want = c == 0x7D ? 0x7B : (c == 0x5D ? 0x5B : 0x28);
          for (var k = stack.length - 1; k >= 0; k--) {
            if (stack[k].openChar == want) {
              final opened = stack[k];
              stack.removeRange(k, stack.length);
              record(opened.startLine, lineNum);
              break;
            }
          }
        }
        j++;
      }
    }
  }

  return <QudsFoldRange>[
    for (final e in bestEndByStart.entries)
      QudsFoldRange(startLine: e.key, endLine: e.value),
  ]..sort((a, b) => a.startLine.compareTo(b.startLine));
}

/// Builds a lightweight [QudsEditorAnalysis] with real fold ranges for
/// non-Quds files (JSON, Dart, JS, CSS, HTML/QHTML, YAML, SQL, Markdown).
QudsEditorAnalysis analyzeNonQudsDocument(
  String source,
  StudioEditorLanguage lang,
) {
  if (lang == StudioEditorLanguage.json) {
    return analyzeJsonDocument(source);
  }
  return QudsEditorAnalysis(
    highlights: const [],
    diagnostics: const [],
    symbols: const [],
    foldRanges: computeGenericFoldRanges(source, lang),
    validSyntax: true,
  );
}

/// Validates a JSON document using `dart:convert` and produces an editor
/// [QudsEditorAnalysis] with exact line/column diagnostic on syntax errors
/// plus real multi-line `{...}` / `[...]` fold ranges.
QudsEditorAnalysis analyzeJsonDocument(String source) {
  final folds = computeGenericFoldRanges(source, StudioEditorLanguage.json);
  if (source.trim().isEmpty) {
    return const QudsEditorAnalysis(
      highlights: [],
      diagnostics: [],
      symbols: [],
      foldRanges: [],
      validSyntax: true,
    );
  }
  try {
    jsonDecode(source);
    return QudsEditorAnalysis(
      highlights: const [],
      diagnostics: const [],
      symbols: const [],
      foldRanges: folds,
      validSyntax: true,
    );
  } on FormatException catch (err) {
    final offset = (err.offset ?? 0).clamp(0, source.length);
    var line = 1;
    var column = 1;
    for (var i = 0; i < offset; i++) {
      if (source.codeUnitAt(i) == 0x0A) {
        line++;
        column = 1;
      } else {
        column++;
      }
    }
    final endOffset = (offset + 1).clamp(offset, source.length);
    return QudsEditorAnalysis(
      highlights: const [],
      diagnostics: [
        QudsEditorDiagnostic(
          code: 'JSON01',
          message: 'JSON syntax error: ${err.message}',
          severity: QudsDiagnosticSeverity.error,
          line: line,
          column: column,
          startOffset: offset,
          endOffset: endOffset,
        ),
      ],
      symbols: const [],
      foldRanges: folds,
      validSyntax: false,
    );
  }
}

/// Pretty-prints valid JSON with 2-space indentation, or returns `null` if
/// [source] is not valid JSON.
String? formatJsonDocument(String source) {
  if (source.trim().isEmpty) return source;
  try {
    final decoded = jsonDecode(source);
    return '${const JsonEncoder.withIndent('  ').convert(decoded)}\n';
  } on FormatException {
    return null;
  }
}

/// Custom [TextEditingController] rendering language-aware syntax spans
/// plus red wavy underlines only on genuine diagnostics for the active file.
class QudsSyntaxTextController extends TextEditingController {
  QudsSyntaxTextController({
    super.text,
    required this.engine,
    required this.palette,
    this.language = StudioEditorLanguage.quds,
  });

  final QudsEditorEngine engine;
  QudsEditorThemePalette palette;
  StudioEditorLanguage language;

  /// Lossless code-folding manager owned by the controller so collapsed blocks
  /// survive widget unmount/remount (e.g. mobile tab switches or Zen Mode).
  final QudsFoldManager foldManager = QudsFoldManager();

  /// Returns the full unfolded source document (O(1) cached while unchanged).
  String get unfoldedText => foldManager.unfoldAll(text, clearStore: false);

  List<QudsEditorDiagnostic> diagnostics = const [];
  List<(int, int)> findMatches = const [];
  int activeFindIndex = 0;
  (int, int)? matchedBrackets;
  List<(int, int)> wordOccurrences = const [];
  List<(int, int)> writeOccurrences = const [];
  List<(int, int)> multiSelections = const [];

  // Level-1 cache: syntax-highlighted + diagnostic-underlined base TextSpan.
  String? _baseCacheText;
  StudioEditorLanguage? _baseCacheLang;
  int _baseCachePaletteSig = 0;
  int _baseCacheStyleSig = 0;
  int _baseCacheDiagSig = 0;
  int _baseCacheFoldVer = -1;
  TextSpan? _baseCacheSpan;

  // Level-2 cache: final TextSpan after applying cursor/find/rainbow overlays.
  TextSpan? _overlayCacheBase;
  bool? _overlayCacheIsDark;
  int _overlayCacheSig = 0;
  TextSpan? _overlayCacheSpan;

  static int _diagnosticsHash(List<QudsEditorDiagnostic> diags) {
    if (diags.isEmpty) return 0;
    var h = diags.length * 31;
    for (final d in diags) {
      h = Object.hash(
          h, d.code, d.line, d.column, d.startOffset, d.endOffset, d.severity);
    }
    return h;
  }

  static int _rangesHash(List<(int, int)> ranges) {
    if (ranges.isEmpty) return 0;
    var h = ranges.length * 37;
    for (final r in ranges) {
      h = Object.hash(h, r.$1, r.$2);
    }
    return h;
  }

  (int, int)? _mapDiagnosticRange(
    QudsEditorDiagnostic d,
    String source,
    List<int>? lineStarts,
  ) {
    if (!foldManager.hasFolds) {
      return (d.startOffset, d.endOffset);
    }
    final dispLine = foldManager.displayLineForOriginal(source, d.line);
    if (dispLine == null || lineStarts == null) return null;
    final idx = dispLine - 1;
    if (idx < 0 || idx >= lineStarts.length) return null;
    final lineStart = lineStarts[idx];
    final lineEnd = (idx + 1 < lineStarts.length)
        ? math.max(lineStart, lineStarts[idx + 1] - 1)
        : source.length;
    final spanLen = math.max(1, d.endOffset - d.startOffset);
    final start = (lineStart + math.max(0, d.column - 1))
        .clamp(lineStart, lineEnd)
        .toInt();
    final end = (start + spanLen).clamp(start, lineEnd).toInt();
    return (start, end);
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final source = text;
    final baseStyle = (style ?? const TextStyle()).copyWith(
      fontFamily: 'JetBrainsMono',
      fontFamilyFallback: const ['Cairo', 'IBMPlexSansArabic'],
      color: Color(palette.foreground),
    );
    if (source.isEmpty) {
      return TextSpan(style: baseStyle, text: '');
    }
    try {
      return _buildTextSpanInner(
        context: context,
        source: source,
        baseStyle: baseStyle,
      );
    } catch (_) {
      return TextSpan(style: baseStyle, text: source);
    }
  }

  TextSpan _buildTextSpanInner({
    required BuildContext context,
    required String source,
    required TextStyle baseStyle,
  }) {
    final paletteSig = Object.hash(
      palette.background,
      palette.foreground,
      palette.colorFor(QudsTokenCategory.keyword),
      palette.colorFor(QudsTokenCategory.string),
    );
    final styleSig = Object.hash(
      baseStyle.fontSize,
      baseStyle.height,
      baseStyle.color,
      baseStyle.fontWeight,
      baseStyle.letterSpacing,
    );
    final diagSig = _diagnosticsHash(diagnostics);
    final foldVer = foldManager.version;

    TextSpan baseSpan;
    if (_baseCacheSpan != null &&
        _baseCacheText == source &&
        _baseCacheLang == language &&
        _baseCachePaletteSig == paletteSig &&
        _baseCacheStyleSig == styleSig &&
        _baseCacheDiagSig == diagSig &&
        _baseCacheFoldVer == foldVer) {
      baseSpan = _baseCacheSpan!;
    } else {
      List<int>? lineStarts;
      if (foldManager.hasFolds && diagnostics.isNotEmpty) {
        lineStarts = <int>[0];
        for (var i = 0; i < source.length; i++) {
          if (source.codeUnitAt(i) == 0x0A) lineStarts.add(i + 1);
        }
      }

      final errorRanges = <(int, int)>[];
      final warningRanges = <(int, int)>[];
      final fadedRanges = <(int, int)>[];
      for (final d in diagnostics) {
        final mapped = _mapDiagnosticRange(d, source, lineStarts);
        if (mapped == null) continue;
        if (d.severity == QudsDiagnosticSeverity.error) {
          errorRanges.add(mapped);
        } else if (d.severity == QudsDiagnosticSeverity.warning) {
          warningRanges.add(mapped);
        }
        if (d.code == 'W001' || d.code == 'W002' || d.code == 'W003') {
          fadedRanges.add(mapped);
        }
      }

      bool inError(int start, int end) =>
          errorRanges.any((r) => start < r.$2 && end > r.$1);

      baseSpan = switch (language) {
        StudioEditorLanguage.quds => _buildQudsSpans(
            source,
            baseStyle,
            inError,
            errorRanges: errorRanges,
            warningRanges: warningRanges,
            fadedRanges: fadedRanges,
            flagLexErrors: true,
          ),
        StudioEditorLanguage.json =>
          _buildJsonSpans(source, baseStyle, inError),
        StudioEditorLanguage.qhtml ||
        StudioEditorLanguage.html =>
          _buildQhtmlSpans(source, baseStyle, inError),
        StudioEditorLanguage.css => _buildCssSpans(source, baseStyle, inError),
        StudioEditorLanguage.javascript => _buildKeywordLangSpans(
            source,
            baseStyle,
            inError,
            keywords: const {
              'const',
              'let',
              'var',
              'function',
              'async',
              'await',
              'return',
              'if',
              'else',
              'for',
              'while',
              'class',
              'new',
              'import',
              'export',
              'from',
              'default',
              'try',
              'catch',
              'finally',
              'throw',
              'true',
              'false',
              'null',
              'undefined',
              'interface',
              'type',
            },
            lineComment: '//',
          ),
        StudioEditorLanguage.sql => _buildKeywordLangSpans(
            source,
            baseStyle,
            inError,
            keywords: const {
              'select',
              'from',
              'where',
              'insert',
              'into',
              'values',
              'update',
              'set',
              'delete',
              'create',
              'table',
              'alter',
              'drop',
              'index',
              'join',
              'left',
              'inner',
              'on',
              'group',
              'order',
              'by',
              'limit',
              'and',
              'or',
              'not',
              'null',
              'primary',
              'key',
              'as',
            },
            lineComment: '--',
            caseInsensitive: true,
          ),
        StudioEditorLanguage.dart => _buildKeywordLangSpans(
            source,
            baseStyle,
            inError,
            keywords: const {
              'import',
              'export',
              'library',
              'class',
              'enum',
              'mixin',
              'extends',
              'implements',
              'final',
              'const',
              'var',
              'late',
              'void',
              'async',
              'await',
              'return',
              'if',
              'else',
              'for',
              'while',
              'switch',
              'case',
              'try',
              'catch',
              'true',
              'false',
              'null',
              'override',
              'required',
            },
            lineComment: '//',
          ),
        StudioEditorLanguage.yaml =>
          _buildYamlSpans(source, baseStyle, inError),
        StudioEditorLanguage.env => _buildEnvSpans(source, baseStyle, inError),
        StudioEditorLanguage.markdown =>
          _buildMarkdownSpans(source, baseStyle, inError),
        StudioEditorLanguage.csv => _buildCsvSpans(source, baseStyle, inError),
        StudioEditorLanguage.plain => TextSpan(style: baseStyle, text: source),
      };

      _baseCacheText = source;
      _baseCacheLang = language;
      _baseCachePaletteSig = paletteSig;
      _baseCacheStyleSig = styleSig;
      _baseCacheDiagSig = diagSig;
      _baseCacheFoldVer = foldVer;
      _baseCacheSpan = baseSpan;
      _overlayCacheSpan = null;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final overlaySig = Object.hash(
      _rangesHash(findMatches),
      activeFindIndex,
      matchedBrackets,
      _rangesHash(wordOccurrences),
      _rangesHash(writeOccurrences),
      _rangesHash(multiSelections),
    );
    if (_overlayCacheSpan != null &&
        identical(_overlayCacheBase, baseSpan) &&
        _overlayCacheIsDark == isDark &&
        _overlayCacheSig == overlaySig) {
      return _overlayCacheSpan!;
    }

    final result = applySpanOverlays(
      baseSpan,
      findMatches: findMatches,
      activeFindIndex: activeFindIndex,
      matchedBrackets: matchedBrackets,
      wordOccurrences: wordOccurrences,
      writeOccurrences: writeOccurrences,
      isDark: isDark,
      multiSelections: multiSelections,
      foldBadges: QudsFoldManager.findFoldBadgeRanges(source),
      fullTextForRainbow: source,
    );
    _overlayCacheBase = baseSpan;
    _overlayCacheIsDark = isDark;
    _overlayCacheSig = overlaySig;
    _overlayCacheSpan = result;
    return result;
  }

  TextSpan _buildKeywordLangSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError, {
    required Set<String> keywords,
    required String lineComment,
    bool caseInsensitive = false,
  }) {
    final kwStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.keyword)),
      fontWeight: FontWeight.w600,
    );
    final strStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.string)),
    );
    final numStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.number)),
    );
    final commentStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.comment)),
      fontStyle: FontStyle.italic,
    );
    final commentEsc = RegExp.escape(lineComment);
    final rx = RegExp(
      '$commentEsc[^\\n]*|/\\*[\\s\\S]*?\\*/|`(?:\\\\.|[^`])*`|"(?:\\\\.|[^"\\n])*"|\'(?:\\\\.|[^\'\\n])*\'|\\b\\d+(?:\\.\\d+)?\\b|\\b[A-Za-z_\$][A-Za-z0-9_\$]*\\b',
    );
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final m in rx.allMatches(source)) {
      if (m.start > cursor) {
        spans.add(TextSpan(
          text: source.substring(cursor, m.start),
          style: _withErr(baseStyle, inError(cursor, m.start)),
        ));
      }
      final tok = m.group(0)!;
      TextStyle style = baseStyle;
      if (tok.startsWith(lineComment) || tok.startsWith('/*')) {
        style = commentStyle;
      } else if (tok.startsWith('"') ||
          tok.startsWith("'") ||
          tok.startsWith('`')) {
        style = strStyle;
      } else if (RegExp(r'^\d').hasMatch(tok)) {
        style = numStyle;
      } else {
        final key = caseInsensitive ? tok.toLowerCase() : tok;
        if (keywords.contains(key)) {
          style = kwStyle;
        }
      }
      spans.add(TextSpan(
        text: tok,
        style: _withErr(style, inError(m.start, m.end)),
      ));
      cursor = m.end;
    }
    if (cursor < source.length) {
      spans.add(TextSpan(
        text: source.substring(cursor),
        style: _withErr(baseStyle, inError(cursor, source.length)),
      ));
    }
    return TextSpan(style: baseStyle, children: spans);
  }

  TextSpan _buildMarkdownSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError,
  ) {
    final headStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.keyword)),
      fontWeight: FontWeight.w700,
    );
    final codeStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.string)),
    );
    final lines = source.split('\n');
    final spans = <InlineSpan>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      final style = trimmed.startsWith('#')
          ? headStyle
          : (trimmed.startsWith('```') ? codeStyle : baseStyle);
      spans.add(TextSpan(text: line, style: style));
      if (i + 1 < lines.length) {
        spans.add(TextSpan(text: '\n', style: baseStyle));
      }
    }
    return TextSpan(style: _withErr(baseStyle, inError(0, 0)), children: spans);
  }

  TextStyle _withErr(TextStyle style, bool hasErr) {
    if (!hasErr) return style;
    return style.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: const Color(0xFFEF4444),
      decorationStyle: TextDecorationStyle.wavy,
    );
  }

  TextSpan _buildQudsSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError, {
    List<(int, int)> errorRanges = const [],
    List<(int, int)> warningRanges = const [],
    List<(int, int)> fadedRanges = const [],
    required bool flagLexErrors,
  }) {
    final spans = engine.highlight(source);
    final hasDiagRanges = errorRanges.isNotEmpty ||
        warningRanges.isNotEmpty ||
        fadedRanges.isNotEmpty;

    // Pre-compute one TextStyle per token category instead of calling
    // baseStyle.copyWith(...) on every single token in the document.
    final catStyles = List<TextStyle>.generate(
      QudsTokenCategory.values.length,
      (idx) {
        final cat = QudsTokenCategory.values[idx];
        final tokenColor = !flagLexErrors && cat == QudsTokenCategory.error
            ? Color(palette.foreground)
            : Color(palette.colorFor(cat));
        return baseStyle.copyWith(
          color: tokenColor,
          fontWeight: cat == QudsTokenCategory.controlKeyword ||
                  cat == QudsTokenCategory.declarationKeyword ||
                  cat == QudsTokenCategory.sectionHeader
              ? FontWeight.w600
              : FontWeight.w400,
          fontStyle: cat == QudsTokenCategory.comment ||
                  cat == QudsTokenCategory.docComment
              ? FontStyle.italic
              : FontStyle.normal,
        );
      },
      growable: false,
    );

    final children = <TextSpan>[];
    StringBuffer? pendingText;
    TextStyle? pendingStyle;

    void flush() {
      if (pendingText != null && pendingText!.isNotEmpty) {
        children
            .add(TextSpan(text: pendingText.toString(), style: pendingStyle));
        pendingText = null;
        pendingStyle = null;
      }
    }

    void emit(String textPiece, TextStyle st) {
      if (textPiece.isEmpty) return;
      if (pendingText != null && identical(pendingStyle, st)) {
        pendingText!.write(textPiece);
        return;
      }
      flush();
      pendingText = StringBuffer(textPiece);
      pendingStyle = st;
    }

    var cursor = 0;

    TextStyle applyDiagStyle(
      TextStyle s, {
      required bool hasErr,
      required bool hasWarn,
      required bool isFaded,
    }) {
      var out = s;
      if (isFaded && out.color != null) {
        out = out.copyWith(color: out.color!.withValues(alpha: 0.48));
      }
      if (hasErr) {
        return _withErr(out, true);
      }
      if (hasWarn) {
        return out.copyWith(
          decoration: TextDecoration.underline,
          decorationColor: const Color(0xFFF59E0B),
          decorationStyle: TextDecorationStyle.wavy,
          decorationThickness: 1.8,
        );
      }
      return out;
    }

    for (final s in spans) {
      final start = s.startOffset.clamp(cursor, source.length);
      if (start > cursor) {
        emit(source.substring(cursor, start), baseStyle);
      }
      final end = s.endOffset.clamp(start, source.length);
      if (end > start) {
        final tokenStyle = catStyles[s.category.index];
        final lexErr = flagLexErrors && s.category == QudsTokenCategory.error;
        if (!hasDiagRanges || lexErr) {
          emit(
            source.substring(start, end),
            lexErr ? _withErr(tokenStyle, true) : tokenStyle,
          );
          cursor = end;
          continue;
        }
        List<(int, int)>? ovErr;
        for (final r in errorRanges) {
          if (start < r.$2 && end > r.$1) {
            (ovErr ??= <(int, int)>[])
                .add((r.$1.clamp(start, end), r.$2.clamp(start, end)));
          }
        }
        List<(int, int)>? ovWarn;
        for (final r in warningRanges) {
          if (start < r.$2 && end > r.$1) {
            (ovWarn ??= <(int, int)>[])
                .add((r.$1.clamp(start, end), r.$2.clamp(start, end)));
          }
        }
        List<(int, int)>? ovFade;
        for (final r in fadedRanges) {
          if (start < r.$2 && end > r.$1) {
            (ovFade ??= <(int, int)>[])
                .add((r.$1.clamp(start, end), r.$2.clamp(start, end)));
          }
        }
        if (ovErr == null && ovWarn == null && ovFade == null) {
          emit(source.substring(start, end), tokenStyle);
        } else {
          final cuts = <int>{start, end};
          if (ovErr != null) {
            for (final r in ovErr) {
              cuts.add(r.$1);
              cuts.add(r.$2);
            }
          }
          if (ovWarn != null) {
            for (final r in ovWarn) {
              cuts.add(r.$1);
              cuts.add(r.$2);
            }
          }
          if (ovFade != null) {
            for (final r in ovFade) {
              cuts.add(r.$1);
              cuts.add(r.$2);
            }
          }
          final sortedCuts = cuts.toList()..sort();
          for (var i = 0; i + 1 < sortedCuts.length; i++) {
            final segStart = sortedCuts[i];
            final segEnd = sortedCuts[i + 1];
            if (segEnd <= segStart) continue;
            final segErr = ovErr != null &&
                ovErr.any((r) => segStart < r.$2 && segEnd > r.$1);
            final segWarn = ovWarn != null &&
                ovWarn.any((r) => segStart < r.$2 && segEnd > r.$1);
            final segFade = ovFade != null &&
                ovFade.any((r) => segStart < r.$2 && segEnd > r.$1);
            emit(
              source.substring(segStart, segEnd),
              applyDiagStyle(
                tokenStyle,
                hasErr: segErr,
                hasWarn: segWarn,
                isFaded: segFade,
              ),
            );
          }
        }
        cursor = end;
      }
    }

    if (cursor < source.length) {
      emit(source.substring(cursor), baseStyle);
    }
    flush();

    return TextSpan(style: baseStyle, children: children);
  }

  TextSpan _buildJsonSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError,
  ) {
    final keyStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.property)),
      fontWeight: FontWeight.w600,
    );
    final strStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.string)),
    );
    final numStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.number)),
    );
    final kwStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.controlKeyword)),
      fontWeight: FontWeight.w600,
    );
    final punctStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.punctuation)),
    );

    final children = <TextSpan>[];
    final len = source.length;
    var i = 0;

    void push(int start, int end, TextStyle style) {
      if (end <= start) return;
      children.add(TextSpan(
        text: source.substring(start, end),
        style: _withErr(style, inError(start, end)),
      ));
    }

    while (i < len) {
      final ch = source.codeUnitAt(i);

      // Whitespace
      if (ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D) {
        final start = i;
        while (i < len) {
          final c = source.codeUnitAt(i);
          if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D) break;
          i++;
        }
        push(start, i, baseStyle);
        continue;
      }

      // JSON String (key if followed by ':')
      if (ch == 0x22) {
        final start = i;
        i++;
        while (i < len) {
          final c = source.codeUnitAt(i);
          if (c == 0x5C && i + 1 < len) {
            i += 2;
            continue;
          }
          i++;
          if (c == 0x22) break;
        }
        var look = i;
        while (look < len) {
          final c = source.codeUnitAt(look);
          if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
            look++;
          } else {
            break;
          }
        }
        final isKey = look < len && source.codeUnitAt(look) == 0x3A;
        push(start, i, isKey ? keyStyle : strStyle);
        continue;
      }

      // JSON Punctuation: { } [ ] : ,
      if (ch == 0x7B ||
          ch == 0x7D ||
          ch == 0x5B ||
          ch == 0x5D ||
          ch == 0x3A ||
          ch == 0x2C) {
        push(i, i + 1, punctStyle);
        i++;
        continue;
      }

      // JSON Number
      if (ch == 0x2D || (ch >= 0x30 && ch <= 0x39)) {
        final start = i;
        if (ch == 0x2D) i++;
        while (i < len) {
          final c = source.codeUnitAt(i);
          final isNumChar = (c >= 0x30 && c <= 0x39) ||
              c == 0x2E ||
              c == 0x65 ||
              c == 0x45 ||
              c == 0x2B ||
              c == 0x2D;
          if (!isNumChar) break;
          i++;
        }
        push(start, i, numStyle);
        continue;
      }

      // JSON Keywords: true, false, null
      if ((ch >= 0x61 && ch <= 0x7A) || (ch >= 0x41 && ch <= 0x5A)) {
        final start = i;
        while (i < len) {
          final c = source.codeUnitAt(i);
          if (!((c >= 0x61 && c <= 0x7A) ||
              (c >= 0x41 && c <= 0x5A) ||
              c == 0x5F)) {
            break;
          }
          i++;
        }
        final word = source.substring(start, i);
        final isKw = word == 'true' || word == 'false' || word == 'null';
        push(start, i, isKw ? kwStyle : baseStyle);
        continue;
      }

      // Any other character
      push(i, i + 1, baseStyle);
      i++;
    }

    return TextSpan(style: baseStyle, children: children);
  }

  TextSpan _buildQhtmlSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError,
  ) {
    final children = <TextSpan>[];
    final fenceStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.sectionHeader)),
      fontWeight: FontWeight.w700,
    );
    final tmplStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.sectionHeader)),
      fontWeight: FontWeight.w600,
    );
    final commentStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.comment)),
      fontStyle: FontStyle.italic,
    );
    final tagStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.typeName)),
      fontWeight: FontWeight.w600,
    );
    final attrStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.property)),
    );
    final strStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.string)),
    );
    final punctStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.punctuation)),
    );

    var cursor = 0;

    // Optional QHTML frontmatter block: ---\n ... \n---
    final fmMatch =
        RegExp(r'^([ \t]*---[ \t]*\r?\n)([\s\S]*?)(\r?\n[ \t]*---[ \t]*)')
            .firstMatch(source);
    if (fmMatch != null) {
      final openFence = fmMatch.group(1)!;
      final body = fmMatch.group(2)!;
      final closeFence = fmMatch.group(3)!;
      children.add(TextSpan(text: openFence, style: fenceStyle));
      if (body.isNotEmpty) {
        children.add(_buildQudsSpans(
          body,
          baseStyle,
          (_, __) => false,
          flagLexErrors: false,
        ));
      }
      children.add(TextSpan(text: closeFence, style: fenceStyle));
      cursor = fmMatch.end;
    }

    final bodyPattern = RegExp(
      r'<!--[\s\S]*?-->|\{\{[\s\S]*?\}\}|\{%[\s\S]*?%\}|</?[A-Za-z!][^>]*>',
    );

    for (final m in bodyPattern.allMatches(source, cursor)) {
      if (m.start > cursor) {
        children.add(TextSpan(
          text: source.substring(cursor, m.start),
          style: baseStyle,
        ));
      }
      final tok = m.group(0)!;
      if (tok.startsWith('<!--')) {
        children.add(TextSpan(text: tok, style: commentStyle));
      } else if (tok.startsWith('{{') || tok.startsWith('{%')) {
        children.add(TextSpan(text: tok, style: tmplStyle));
      } else {
        // Highlight HTML tag structure: `<tag attr="val">`
        _appendHtmlTagSpans(
          tok,
          children,
          baseStyle: baseStyle,
          tagStyle: tagStyle,
          attrStyle: attrStyle,
          strStyle: strStyle,
          punctStyle: punctStyle,
          tmplStyle: tmplStyle,
        );
      }
      cursor = m.end;
    }

    if (cursor < source.length) {
      children.add(TextSpan(
        text: source.substring(cursor),
        style: _withErr(baseStyle, inError(cursor, source.length)),
      ));
    }

    return TextSpan(style: baseStyle, children: children);
  }

  void _appendHtmlTagSpans(
    String tag,
    List<TextSpan> out, {
    required TextStyle baseStyle,
    required TextStyle tagStyle,
    required TextStyle attrStyle,
    required TextStyle strStyle,
    required TextStyle punctStyle,
    required TextStyle tmplStyle,
  }) {
    final len = tag.length;
    var i = 0;

    // Opening `<`, `</`, or `<!`
    if (tag.startsWith('</') || tag.startsWith('<!')) {
      out.add(TextSpan(text: tag.substring(0, 2), style: punctStyle));
      i = 2;
    } else if (tag.startsWith('<')) {
      out.add(TextSpan(text: '<', style: punctStyle));
      i = 1;
    }

    // Tag name
    final nameStart = i;
    while (i < len) {
      final c = tag.codeUnitAt(i);
      final isNameChar = (c >= 0x41 && c <= 0x5A) ||
          (c >= 0x61 && c <= 0x7A) ||
          (c >= 0x30 && c <= 0x39) ||
          c == 0x2D ||
          c == 0x5F ||
          c == 0x3A;
      if (!isNameChar) break;
      i++;
    }
    if (i > nameStart) {
      out.add(TextSpan(text: tag.substring(nameStart, i), style: tagStyle));
    }

    // Attributes & closing `>` / `/>`
    while (i < len) {
      final c = tag.codeUnitAt(i);
      if (tag.startsWith('{{', i)) {
        final close = tag.indexOf('}}', i + 2);
        final end = close >= 0 ? close + 2 : len;
        out.add(TextSpan(text: tag.substring(i, end), style: tmplStyle));
        i = end;
        continue;
      }
      if (c == 0x22 || c == 0x27) {
        final quote = c;
        final start = i;
        i++;
        while (i < len && tag.codeUnitAt(i) != quote) {
          i++;
        }
        if (i < len) i++;
        out.add(TextSpan(text: tag.substring(start, i), style: strStyle));
        continue;
      }
      if (c == 0x3D || c == 0x2F || c == 0x3E) {
        out.add(TextSpan(text: tag.substring(i, i + 1), style: punctStyle));
        i++;
        continue;
      }
      if ((c >= 0x41 && c <= 0x5A) ||
          (c >= 0x61 && c <= 0x7A) ||
          c == 0x5F ||
          c == 0x2D) {
        final start = i;
        while (i < len) {
          final cc = tag.codeUnitAt(i);
          if (!((cc >= 0x41 && cc <= 0x5A) ||
              (cc >= 0x61 && cc <= 0x7A) ||
              (cc >= 0x30 && cc <= 0x39) ||
              cc == 0x5F ||
              cc == 0x2D ||
              cc == 0x3A)) {
            break;
          }
          i++;
        }
        out.add(TextSpan(text: tag.substring(start, i), style: attrStyle));
        continue;
      }
      final start = i;
      i++;
      while (i < len &&
          (tag.codeUnitAt(i) == 0x20 ||
              tag.codeUnitAt(i) == 0x09 ||
              tag.codeUnitAt(i) == 0x0A ||
              tag.codeUnitAt(i) == 0x0D)) {
        i++;
      }
      out.add(TextSpan(text: tag.substring(start, i), style: baseStyle));
    }
  }

  TextSpan _buildCssSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError,
  ) {
    final commentStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.comment)),
      fontStyle: FontStyle.italic,
    );
    final strStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.string)),
    );
    final kwStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.controlKeyword)),
      fontWeight: FontWeight.w600,
    );
    final propStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.property)),
    );
    final selStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.typeName)),
      fontWeight: FontWeight.w600,
    );
    final numStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.number)),
    );
    final punctStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.punctuation)),
    );

    final pattern = RegExp(
      r'/\*[\s\S]*?\*/'
      r'|"(?:\\.|[^"\\])*"'
      r"|'(?:\\.|[^'\\])*'"
      r'|@[A-Za-z-]+'
      r'|#[0-9A-Fa-f]{3,8}\b'
      r'|\b-?\d+(?:\.\d+)?(?:px|rem|em|vh|vw|%|ms|s|deg|fr)?\b'
      r'|--[A-Za-z0-9_-]+'
      r'|[A-Za-z-]+(?=\s*:)'
      r'|[.#][A-Za-z_-][A-Za-z0-9_-]*'
      r'|[{}:;,()]',
    );

    final children = <TextSpan>[];
    var cursor = 0;
    for (final m in pattern.allMatches(source)) {
      if (m.start > cursor) {
        children.add(TextSpan(
          text: source.substring(cursor, m.start),
          style: baseStyle,
        ));
      }
      final tok = m.group(0)!;
      final TextStyle tokStyle;
      if (tok.startsWith('/*')) {
        tokStyle = commentStyle;
      } else if (tok.startsWith('"') || tok.startsWith("'")) {
        tokStyle = strStyle;
      } else if (tok.startsWith('@')) {
        tokStyle = kwStyle;
      } else if (tok.startsWith('#') &&
          RegExp(r'^#[0-9A-Fa-f]{3,8}$').hasMatch(tok)) {
        tokStyle = numStyle;
      } else if (tok.startsWith('.') || tok.startsWith('#')) {
        tokStyle = selStyle;
      } else if (tok.startsWith('--')) {
        tokStyle = propStyle;
      } else if (tok.length == 1 && '{}:;,()'.contains(tok)) {
        tokStyle = punctStyle;
      } else if (RegExp(r'^-?\d').hasMatch(tok)) {
        tokStyle = numStyle;
      } else {
        tokStyle = propStyle;
      }
      children.add(TextSpan(
        text: tok,
        style: _withErr(tokStyle, inError(m.start, m.end)),
      ));
      cursor = m.end;
    }

    if (cursor < source.length) {
      children.add(TextSpan(
        text: source.substring(cursor),
        style: baseStyle,
      ));
    }

    return TextSpan(style: baseStyle, children: children);
  }

  TextSpan _buildYamlSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError,
  ) {
    final commentStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.comment)),
      fontStyle: FontStyle.italic,
    );
    final keyStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.property)),
      fontWeight: FontWeight.w600,
    );
    final strStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.string)),
    );
    final numStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.number)),
    );
    final kwStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.controlKeyword)),
      fontWeight: FontWeight.w600,
    );
    final punctStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.punctuation)),
    );

    final children = <TextSpan>[];
    final lines = source.split('\n');
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('#')) {
        children.add(TextSpan(text: line, style: commentStyle));
      } else {
        final kv = RegExp(r'^(\s*-?\s*)([A-Za-z0-9_.-]+)(\s*:\s*)(.*)$')
            .firstMatch(line);
        if (kv != null) {
          if (kv.group(1)!.isNotEmpty) {
            children.add(TextSpan(text: kv.group(1), style: punctStyle));
          }
          children.add(TextSpan(text: kv.group(2), style: keyStyle));
          children.add(TextSpan(text: kv.group(3), style: punctStyle));
          final val = kv.group(4)!;
          if (val.isNotEmpty) {
            final vTrim = val.trim();
            final TextStyle vStyle;
            if (vTrim.startsWith('#')) {
              vStyle = commentStyle;
            } else if (vTrim == 'true' ||
                vTrim == 'false' ||
                vTrim == 'null' ||
                vTrim == 'yes' ||
                vTrim == 'no') {
              vStyle = kwStyle;
            } else if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(vTrim)) {
              vStyle = numStyle;
            } else {
              vStyle = strStyle;
            }
            children.add(TextSpan(text: val, style: vStyle));
          }
        } else {
          children.add(TextSpan(text: line, style: baseStyle));
        }
      }
      if (li + 1 < lines.length) {
        children.add(TextSpan(text: '\n', style: baseStyle));
      }
    }
    return TextSpan(
      style: _withErr(baseStyle, inError(0, 0)),
      children: children,
    );
  }

  TextSpan _buildEnvSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError,
  ) {
    final commentStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.comment)),
      fontStyle: FontStyle.italic,
    );
    final keyStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.property)),
      fontWeight: FontWeight.w600,
    );
    final strStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.string)),
    );
    final numStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.number)),
    );
    final kwStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.controlKeyword)),
      fontWeight: FontWeight.w600,
    );
    final punctStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.punctuation)),
    );

    final children = <TextSpan>[];
    final lines = source.split('\n');
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('#')) {
        children.add(TextSpan(text: line, style: commentStyle));
      } else {
        final eq = line.indexOf('=');
        if (eq > 0) {
          children.add(TextSpan(text: line.substring(0, eq), style: keyStyle));
          children.add(TextSpan(text: '=', style: punctStyle));
          final val = line.substring(eq + 1);
          final vTrim = val.trim();
          final TextStyle vStyle;
          if (vTrim == 'true' || vTrim == 'false') {
            vStyle = kwStyle;
          } else if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(vTrim)) {
            vStyle = numStyle;
          } else {
            vStyle = strStyle;
          }
          children.add(TextSpan(text: val, style: vStyle));
        } else {
          children.add(TextSpan(text: line, style: baseStyle));
        }
      }
      if (li + 1 < lines.length) {
        children.add(TextSpan(text: '\n', style: baseStyle));
      }
    }
    return TextSpan(
      style: _withErr(baseStyle, inError(0, 0)),
      children: children,
    );
  }

  TextSpan _buildCsvSpans(
    String source,
    TextStyle baseStyle,
    bool Function(int start, int end) inError,
  ) {
    final headerStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.property)),
      fontWeight: FontWeight.w700,
    );
    final punctStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.punctuation)),
    );
    final numStyle = baseStyle.copyWith(
      color: Color(palette.colorFor(QudsTokenCategory.number)),
    );

    final children = <TextSpan>[];
    final lines = source.split('\n');
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final cells = line.split(',');
      for (var ci = 0; ci < cells.length; ci++) {
        final cell = cells[ci];
        final isHeader = li == 0;
        final isNum =
            !isHeader && RegExp(r'^\s*-?\d+(?:\.\d+)?\s*$').hasMatch(cell);
        children.add(TextSpan(
          text: cell,
          style: isHeader ? headerStyle : (isNum ? numStyle : baseStyle),
        ));
        if (ci + 1 < cells.length) {
          children.add(TextSpan(text: ',', style: punctStyle));
        }
      }
      if (li + 1 < lines.length) {
        children.add(TextSpan(text: '\n', style: baseStyle));
      }
    }
    return TextSpan(
      style: _withErr(baseStyle, inError(0, 0)),
      children: children,
    );
  }
}

/// Interactive multi-language code editor panel with adaptive language badge,
/// clickable breakpoint gutter (for `.quds`), autocomplete bar, signature hint,
/// and diagnostics/quick-fix strip.
class QudsCodeEditorView extends StatefulWidget {
  const QudsCodeEditorView({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.palette,
    required this.analysis,
    required this.breakpoints,
    required this.pausedLine,
    required this.completions,
    required this.signatureHelp,
    required this.onToggleBreakpoint,
    required this.onApplyCompletion,
    required this.onApplyQuickFix,
    required this.onSmartEnter,
    required this.onSmartTab,
    required this.onFormat,
    required this.onToggleComment,
    required this.isArabic,
    this.onInlineValueEdited,
    this.editorHandle,
    this.vscodeStyle = false,
    this.showHeaderBar,
    this.showQuickKeys,
    this.showMinimap,
    this.onGoToDefinition,
    this.onCursorChanged,
    this.onSave,
    this.onOpenCommandPalette,
    this.onOpenQuickOpen,
    this.onOpenGoToLine,
    this.onRenameSymbol,
    this.onSplitEditor,
    this.showInlayHints,
    this.bookmarkedLines = const {},
    this.modifiedLines = const {},
    this.onToggleBookmark,
    this.onPeekDefinition,
    this.onFindReferences,
    this.showOverviewRuler = true,
    this.inlineGhostValues = const [],
    this.testStatuses = const {},
    this.coveredLines = const {},
    this.uncoveredLines = const {},
    this.inlineHeatEntries = const [],
    this.onRunSingleTest,
    this.breakpointConfigs = const {},
    this.onConfigureBreakpoint,
    this.inlineParamHints = const {},
    this.diffHunks = const [],
    this.onTapDiffHunk,
    this.onTapColorSwatch,
    this.enableStickyScroll = true,
    this.compactDiagnostics,
  });

  final QudsSyntaxTextController controller;
  final FocusNode focusNode;
  final QudsEditorThemePalette palette;
  final QudsEditorAnalysis analysis;
  final Set<int> breakpoints;
  final int? pausedLine;
  final List<QudsCompletionItem> completions;
  final QudsSignatureHelp? signatureHelp;
  final void Function(int line) onToggleBreakpoint;
  final void Function(QudsCompletionItem item) onApplyCompletion;
  final void Function(QudsQuickFix fix) onApplyQuickFix;
  final VoidCallback onSmartEnter;
  final void Function(bool outdent) onSmartTab;
  final VoidCallback onFormat;
  final VoidCallback onToggleComment;
  final bool isArabic;
  final VoidCallback? onInlineValueEdited;
  final QudsCodeEditorHandle? editorHandle;
  final bool vscodeStyle;
  final bool? showHeaderBar;
  final bool? showQuickKeys;
  final bool? showMinimap;
  final void Function(String symbol, int offset)? onGoToDefinition;
  final void Function(int line, int column, int selectionLength)?
      onCursorChanged;
  final VoidCallback? onSave;
  final VoidCallback? onOpenCommandPalette;
  final VoidCallback? onOpenQuickOpen;
  final VoidCallback? onOpenGoToLine;
  final void Function(String symbol, int offset)? onRenameSymbol;
  final VoidCallback? onSplitEditor;
  final bool? showInlayHints;
  final Set<int> bookmarkedLines;
  final Set<int> modifiedLines;
  final void Function(int line)? onToggleBookmark;
  final void Function(String symbol, int offset)? onPeekDefinition;
  final void Function(String symbol, int offset)? onFindReferences;
  final bool showOverviewRuler;
  final List<QudsInlineGhostValue> inlineGhostValues;
  final Map<int, QudsTestBlockRunResult> testStatuses;
  final Set<int> coveredLines;
  final Set<int> uncoveredLines;
  final List<QudsLineHeatEntry> inlineHeatEntries;
  final void Function(int testLine)? onRunSingleTest;
  final Map<int, QudsBreakpoint> breakpointConfigs;
  final void Function(int line)? onConfigureBreakpoint;
  final Map<int, QudsParamHint> inlineParamHints;
  final List<QudsDiffHunk> diffHunks;
  final void Function(QudsDiffHunk hunk)? onTapDiffHunk;
  final void Function(QudsColorLiteralMatch match)? onTapColorSwatch;
  final bool enableStickyScroll;
  final bool? compactDiagnostics;

  @override
  State<QudsCodeEditorView> createState() => _QudsCodeEditorViewState();
}

class _QudsCodeEditorViewState extends State<QudsCodeEditorView>
    with WidgetsBindingObserver {
  bool _wordWrap = false;
  late bool _showMinimap;
  late bool _showInlayHints;
  double _fontSize = 13.0;
  int _activeLine = 1;
  int _activeOrigLine = 1;
  int _activeColumn = 1;
  int _selectionLength = 0;
  double _lastRowHeight = 21.06;
  List<double> _lastLineTops = const [];
  List<double> _lastLineHeights = const [];

  // Interactive Lossless Code Folding (owned by controller so folds survive
  // mobile tab switches, Zen Mode, and widget remounts).
  QudsFoldManager get _foldManager => widget.controller.foldManager;

  // VS Code Ctrl+. Lightbulb Quick Actions menu
  bool _quickActionsOpen = false;

  // Live docked Diagnostics & Quick Fix panel (compact/mobile mode)
  bool _diagnosticsPanelOpen = false;
  String? _selectedDiagnosticKey;

  // VS Code Ctrl+D Multi-Occurrence Batch Edit
  String _multiWord = '';
  List<(int, int)> _multiAllOccurrences = const [];
  int _multiSelectedCount = 0;
  final TextEditingController _multiEditCtrl = TextEditingController();

  // VS Code Find & Replace state
  bool _findOpen = false;
  bool _showReplace = false;
  bool _caseSensitive = false;
  bool _useRegex = false;
  final TextEditingController _findCtrl = TextEditingController();
  final TextEditingController _replaceCtrl = TextEditingController();
  final FocusNode _findFocusNode = FocusNode();
  List<(int, int)> _findMatches = const [];
  int _activeFindIndex = 0;

  // VS Code Hover Info state
  QudsHoverInfo? _hoverInfo;

  final ScrollController _hScrollController = ScrollController();
  final ScrollController _vScrollController = ScrollController();
  final ScrollController _popupScrollController = ScrollController();
  int _selectedCompletionIndex = 0;
  bool _popupTriggered = false;
  bool _suppressNextTextChange = false;
  bool _isApplyingInternalEdit = false;
  bool _isDesktopLayout = false;
  String _lastText = '';
  int _lastCursorOffset = -1;
  FocusOnKeyEventCallback? _chainedOnKeyEvent;

  // Performance caches to keep mobile scroll/tap/edit frame times near 0ms.
  double? _cachedCharWidth;
  double _cachedCharWidthFontSize = -1;
  TextScaler? _cachedCharWidthScaler;
  final Map<String, double> _guidesLineWidthCache = <String, double>{};
  String? _cachedInlayText;
  Map<int, String> _cachedInlayHints = const {};
  String? _cachedColorText;
  StudioEditorLanguage? _cachedColorLang;
  Map<int, QudsColorLiteralMatch> _cachedColorByLine = const {};
  String? _cachedStickyText;
  List<QudsStickyScope> _cachedStickyScopes = const [];
  String? _cachedFoldText;
  StudioEditorLanguage? _cachedFoldLang;
  List<QudsFoldRange> _cachedFoldRanges = const [];
  bool _scrollRebuildScheduled = false;
  String? _cachedMetricsText;
  bool? _cachedMetricsWrap;
  int _cachedMetricsMaxWKey = -1;
  double _cachedMetricsFontSize = -1;
  TextScaler? _cachedMetricsScaler;
  int _cachedMetricsFoldVer = -1;
  ({
    List<double> tops,
    List<double> heights,
    double totalHeight
  })? _cachedMetrics;
  String? _cachedCanvasText;
  double _cachedCanvasFontSize = -1;
  TextScaler? _cachedCanvasScaler;
  double _cachedCanvasMaxLineWidth = 0.0;
  String? _lastSyncWordText;
  String? _lastSyncWordIdent;
  StudioEditorLanguage? _lastSyncWordLang;

  static const double _popupItemHeight = 28.0;

  static double _safeScrollOffset(ScrollController sc) {
    if (!sc.hasClients || sc.positions.length != 1) return 0.0;
    final pos = sc.position;
    if (!pos.hasPixels) return 0.0;
    final off = pos.pixels;
    return off.isFinite ? off : 0.0;
  }

  List<QudsFoldRange> _getLiveFoldRanges(
    String unfoldedText,
    StudioEditorLanguage lang,
  ) {
    if (_cachedFoldText == unfoldedText && _cachedFoldLang == lang) {
      return _cachedFoldRanges;
    }
    _cachedFoldText = unfoldedText;
    _cachedFoldLang = lang;
    _cachedFoldRanges = computeGenericFoldRanges(unfoldedText, lang);
    return _cachedFoldRanges;
  }

  bool get _hasMeaningfulCompletions {
    if (widget.completions.isEmpty) return false;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset =
        (sel.isValid ? sel.baseOffset : text.length).clamp(0, text.length);
    final prefix = extractCompletionPrefix(text, offset);
    if (widget.completions.length == 1 &&
        prefix.isNotEmpty &&
        widget.completions.first.insertText == prefix &&
        widget.completions.first.cursorOffset == null) {
      return false;
    }
    return true;
  }

  bool get _isDesktopPopupVisible =>
      _isDesktopLayout &&
      _popupTriggered &&
      _hasMeaningfulCompletions &&
      widget.focusNode.hasFocus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _showMinimap = widget.showMinimap ?? widget.vscodeStyle;
    _showInlayHints = widget.showInlayHints ?? widget.vscodeStyle;
    _lastText = widget.controller.text;
    _lastCursorOffset = widget.controller.selection.baseOffset;
    widget.controller.addListener(_onControllerChanged);
    _findCtrl.addListener(_recomputeFindMatches);
    _attachFocusNode(widget.focusNode);
    _attachHandle(widget.editorHandle);
    _hScrollController.addListener(_onScrollChanged);
    _vScrollController.addListener(_onScrollChanged);
    _syncCursorAndHighlights(notifyHandle: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _publishHandleState();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      final hadTransientUi =
          _popupTriggered || _hoverInfo != null || _quickActionsOpen;
      _popupTriggered = false;
      _hoverInfo = null;
      _quickActionsOpen = false;
      // On mobile, cleanly detach editor focus & hide soft IME before Android
      // tears down the surface so resuming the app never fights stale
      // InputConnection / keyboard re-attachment mid-surface-recreation.
      if (!_isDesktopLayout && widget.focusNode.hasFocus) {
        widget.focusNode.unfocus();
        SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      }
      if (hadTransientUi && mounted) {
        setState(() {});
      }
    }
  }

  @override
  void didUpdateWidget(covariant QudsCodeEditorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _lastText = widget.controller.text;
      _lastCursorOffset = widget.controller.selection.baseOffset;
      _popupTriggered = false;
      _suppressNextTextChange = false;
      _isApplyingInternalEdit = false;
      _selectedCompletionIndex = 0;
      _hoverInfo = null;
      _quickActionsOpen = false;
      _diagnosticsPanelOpen = false;
      _selectedDiagnosticKey = null;
      _clearMultiSelectionState(notify: false);
      _syncCursorAndHighlights(notifyHandle: true, forcePublishHandle: true);
      if (_findOpen) {
        _recomputeFindMatches();
      }
    }
    if (oldWidget.focusNode != widget.focusNode) {
      _detachFocusNode(oldWidget.focusNode);
      _attachFocusNode(widget.focusNode);
    }
    if (oldWidget.editorHandle != widget.editorHandle) {
      oldWidget.editorHandle?.detach();
      _attachHandle(widget.editorHandle);
    }
    if (oldWidget.showMinimap != widget.showMinimap &&
        widget.showMinimap != null) {
      _showMinimap = widget.showMinimap!;
    }
    if (oldWidget.completions != widget.completions) {
      final len = math.min(widget.completions.length, 10);
      if (len == 0 || _selectedCompletionIndex >= len) {
        _selectedCompletionIndex = 0;
      }
    }
  }

  final List<TextSelection> _smartSelectionStack = [];

  void _attachHandle(QudsCodeEditorHandle? handle) {
    handle?.attach(
      jumpToLine: (line, {int column = 1}) => _jumpToLine(line, column: column),
      openFind: _openFind,
      closeFind: _closeFind,
      toggleMinimap: _toggleMinimap,
      toggleWordWrap: _toggleWordWrap,
      toggleInlayHints: _toggleInlayHints,
      zoomIn: _zoomIn,
      zoomOut: _zoomOut,
      resetZoom: _resetZoom,
      duplicateLine: _duplicateLine,
      moveLine: _moveLine,
      deleteLine: _deleteLine,
      selectLine: _selectLine,
      showHover: _showHoverAtCaret,
      foldAll: _foldAll,
      unfoldAll: _unfoldAll,
      triggerQuickFix: _toggleQuickActions,
      selectNextOccurrence: _selectNextOccurrence,
      unfoldText: (t) => _foldManager.unfoldAll(t, clearStore: false),
      expandSelection: _expandSmartSelection,
      shrinkSelection: _shrinkSmartSelection,
      scrollToTopLine: _scrollToTopLine,
    );
  }

  void _expandSmartSelection() {
    final text = widget.controller.text;
    if (text.isEmpty) return;
    final sel = widget.controller.selection;
    final curStart = (sel.isValid ? sel.start : 0).clamp(0, text.length);
    final curEnd = (sel.isValid ? sel.end : 0).clamp(0, text.length);
    final anchor = curStart;
    final chain = computeSmartSelectionChain(text, anchor);
    for (final range in chain) {
      final strictlyLarger = range.start <= curStart &&
          range.end >= curEnd &&
          (range.end - range.start) > (curEnd - curStart);
      if (strictlyLarger) {
        _smartSelectionStack.add(sel);
        widget.controller.selection = TextSelection(
          baseOffset: range.start,
          extentOffset: range.end,
        );
        _syncCursorAndHighlights(notifyHandle: true);
        if (mounted) setState(() {});
        return;
      }
    }
  }

  void _shrinkSmartSelection() {
    if (_smartSelectionStack.isEmpty) return;
    final prev = _smartSelectionStack.removeLast();
    final len = widget.controller.text.length;
    widget.controller.selection = TextSelection(
      baseOffset: prev.baseOffset.clamp(0, len),
      extentOffset: prev.extentOffset.clamp(0, len),
    );
    _syncCursorAndHighlights(notifyHandle: true);
    if (mounted) setState(() {});
  }

  double _lineTopForDisplayLine(int displayLine) {
    final idx = displayLine - 1;
    if (idx >= 0 && idx < _lastLineTops.length) {
      return _lastLineTops[idx];
    }
    return math.max(0.0, idx * _lastRowHeight);
  }

  void _scrollToTopLine(int origLine) {
    if (!_vScrollController.hasClients) return;
    final text = widget.controller.text;
    final dispLine = _foldManager.displayLineForOriginal(text, origLine) ??
        _foldManager.findEnclosingFoldDisplayLine(text, origLine) ??
        origLine;
    final target = math.max(0.0, _lineTopForDisplayLine(dispLine));
    final clamped =
        target.clamp(0.0, _vScrollController.position.maxScrollExtent);
    _vScrollController.jumpTo(clamped);
    if (mounted) setState(() {});
  }

  void _publishHandleState() {
    final text = widget.controller.text;
    final totalLines = _foldManager.totalOriginalLines(text);
    final origLine = _foldManager.originalLineForDisplay(text, _activeLine);
    _activeOrigLine = origLine;
    widget.editorHandle?.updateState(
      cursorLine: origLine,
      cursorColumn: _activeColumn,
      selectionLength: _selectionLength,
      totalLines: totalLines,
      fontSize: _fontSize,
      wordWrap: _wordWrap,
      showMinimap: _showMinimap,
      findOpen: _findOpen,
      showInlayHints: _showInlayHints,
      foldedCount: _foldManager.foldedCount,
      multiSelectCount: _multiSelectedCount,
    );
    widget.onCursorChanged?.call(origLine, _activeColumn, _selectionLength);
  }

  void _toggleInlayHints() {
    setState(() => _showInlayHints = !_showInlayHints);
    _publishHandleState();
  }

  void _toggleFoldAtLine(int displayLine) {
    final text = widget.controller.text;
    // Unfold if this display line is currently folded
    final unfolded = _foldManager.unfoldAtLine(text, displayLine);
    if (unfolded != null) {
      _applyEditResult(
        QudsEditResult(
          text: unfolded,
          selectionStart: offsetForLineColumn(unfolded, displayLine),
        ),
        isFoldOperation: true,
      );
      return;
    }
    // Otherwise resolve original source line and fold its matching live range
    final origLine = _foldManager.originalLineForDisplay(text, displayLine);
    final liveRanges = _getLiveFoldRanges(
      widget.controller.unfoldedText,
      widget.controller.language,
    );
    final candidates =
        liveRanges.isNotEmpty ? liveRanges : widget.analysis.foldRanges;
    for (final fr in candidates) {
      if (fr.startLine == origLine && fr.endLine > fr.startLine) {
        final dispRange = _foldManager.displayRangeForOriginal(
          text,
          fr.startLine,
          fr.endLine,
        );
        if (dispRange == null) return;
        final folded = _foldManager.foldRange(text, dispRange.$1, dispRange.$2);
        if (folded != null) {
          _applyEditResult(
            QudsEditResult(
              text: folded,
              selectionStart: offsetForLineColumn(folded, dispRange.$1),
            ),
            isFoldOperation: true,
          );
        }
        return;
      }
    }
  }

  void _foldAll() {
    var text = widget.controller.text;
    final liveRanges = _getLiveFoldRanges(
      widget.controller.unfoldedText,
      widget.controller.language,
    );
    final all = liveRanges.isNotEmpty ? liveRanges : widget.analysis.foldRanges;
    // Fold top-level (outermost) ranges from bottom to top so inner blocks stay clean.
    final outermost = <QudsFoldRange>[
      for (final fr in all)
        if (!all.any((other) =>
            other != fr &&
            other.startLine < fr.startLine &&
            other.endLine >= fr.endLine))
          fr,
    ]..sort((a, b) => b.startLine.compareTo(a.startLine));
    var changed = false;
    for (final fr in outermost) {
      final dispRange =
          _foldManager.displayRangeForOriginal(text, fr.startLine, fr.endLine);
      if (dispRange == null) continue;
      final folded = _foldManager.foldRange(text, dispRange.$1, dispRange.$2);
      if (folded != null) {
        text = folded;
        changed = true;
      }
    }
    if (changed) {
      _applyEditResult(
        QudsEditResult(text: text, selectionStart: 0),
        isFoldOperation: true,
      );
    }
  }

  void _unfoldAll() {
    if (!_foldManager.hasFolds) return;
    final unfolded =
        _foldManager.unfoldAll(widget.controller.text, clearStore: true);
    _applyEditResult(
      QudsEditResult(text: unfolded, selectionStart: 0),
      isFoldOperation: true,
    );
  }

  void _clearMultiSelectionState({bool notify = true}) {
    _multiWord = '';
    _multiAllOccurrences = const [];
    _multiSelectedCount = 0;
    widget.controller.multiSelections = const [];
    if (notify) _publishHandleState();
  }

  void _selectNextOccurrence() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);

    if (_multiSelectedCount > 0 && _multiAllOccurrences.isNotEmpty) {
      final nextCount =
          (_multiSelectedCount + 1).clamp(1, _multiAllOccurrences.length);
      final chosen = _multiAllOccurrences.take(nextCount).toList();
      widget.controller.multiSelections = chosen;
      setState(() => _multiSelectedCount = nextCount);
      _publishHandleState();
      return;
    }

    String? target;
    if (sel.isValid && !sel.isCollapsed) {
      final raw = text.substring(
        sel.start.clamp(0, text.length),
        sel.end.clamp(0, text.length),
      );
      if (raw.isNotEmpty && !raw.contains('\n')) target = raw;
    }
    target ??= extractIdentifierAt(text, offset);
    if (target == null || target.isEmpty) return;

    final matches = findTextMatches(text, target, caseSensitive: true);
    if (matches.isEmpty) return;
    final startIdx =
        matches.indexWhere((m) => m.$1 <= offset && offset <= m.$2);
    final ordered = <(int, int)>[];
    if (startIdx >= 0) {
      ordered.addAll(matches.sublist(startIdx));
      ordered.addAll(matches.sublist(0, startIdx));
    } else {
      ordered.addAll(matches);
    }
    final initialCount = math.min(2, ordered.length);
    final chosen = ordered.take(initialCount).toList();
    _multiWord = target;
    _multiAllOccurrences = ordered;
    _multiEditCtrl.text = target;
    widget.controller.multiSelections = chosen;
    setState(() {
      _multiSelectedCount = initialCount;
      _quickActionsOpen = false;
      _hoverInfo = null;
    });
    _publishHandleState();
  }

  /// VS Code `Ctrl+Shift+L`: selects every occurrence of the current word or
  /// selection in the active editor for simultaneous multi-edit.
  void _selectAllOccurrences() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);

    String? target;
    if (sel.isValid && !sel.isCollapsed) {
      final raw = text.substring(
        sel.start.clamp(0, text.length),
        sel.end.clamp(0, text.length),
      );
      if (raw.isNotEmpty && !raw.contains('\n')) target = raw;
    }
    target ??= extractIdentifierAt(text, offset);
    if (target == null || target.isEmpty) return;

    final matches = findTextMatches(text, target, caseSensitive: true);
    if (matches.isEmpty) return;
    _multiWord = target;
    _multiAllOccurrences = matches;
    _multiEditCtrl.text = target;
    widget.controller.multiSelections = matches;
    setState(() {
      _multiSelectedCount = matches.length;
      _quickActionsOpen = false;
      _hoverInfo = null;
    });
    _publishHandleState();
  }

  void _applyMultiOccurrenceEdit() {
    if (_multiSelectedCount <= 0 || _multiAllOccurrences.isEmpty) return;
    final repl = _multiEditCtrl.text;
    final chosen = _multiAllOccurrences.take(_multiSelectedCount).toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    final text = widget.controller.text;
    final buf = StringBuffer();
    var cursor = 0;
    for (final (s, e) in chosen) {
      if (s < cursor || e > text.length) continue;
      buf.write(text.substring(cursor, s));
      buf.write(repl);
      cursor = e;
    }
    buf.write(text.substring(cursor));
    final updated = buf.toString();
    _clearMultiSelectionState(notify: false);
    _applyEditResult(QudsEditResult(
      text: updated,
      selectionStart: (chosen.first.$1 + repl.length).clamp(0, updated.length),
    ));
    _publishHandleState();
  }

  void _toggleQuickActions() {
    setState(() {
      _quickActionsOpen = !_quickActionsOpen;
      if (_quickActionsOpen) {
        _hoverInfo = null;
      }
    });
  }

  void _triggerRenameSymbol() {
    if (widget.onRenameSymbol == null) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
    final ident = extractIdentifierAt(text, offset);
    if (ident != null) {
      widget.onRenameSymbol!(ident, offset);
    }
  }

  static const _syncReservedWords = <String>{
    'if',
    'else',
    'for',
    'in',
    'while',
    'return',
    'class',
    'var',
    'const',
    'shadow',
    'use',
    'as',
    'true',
    'false',
    'null',
    'and',
    'or',
    'not',
    'is',
    'to',
    'try',
    'catch',
    'finally',
    'match',
    'when',
    'break',
    'continue',
    'fn',
    'test',
    'async',
    'await',
  };

  bool _syncCursorAndHighlights({
    bool notifyHandle = true,
    bool skipReadWriteScan = false,
    bool forcePublishHandle = false,
  }) {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.extentOffset : 0).clamp(0, text.length);
    final (line, col) = computeCursorLineColumn(text, offset);
    final selLen = sel.isValid ? (sel.end - sel.start).abs() : 0;
    final brackets = findMatchingBracketPair(text, offset);

    final prevBrackets = widget.controller.matchedBrackets;
    final lang = widget.controller.language;
    final identAtCaret =
        skipReadWriteScan ? null : extractIdentifierAt(text, offset);
    var highlightsChanged = prevBrackets != brackets;

    if (skipReadWriteScan) {
      if (widget.controller.wordOccurrences.isNotEmpty ||
          widget.controller.writeOccurrences.isNotEmpty) {
        widget.controller.wordOccurrences = const [];
        widget.controller.writeOccurrences = const [];
        highlightsChanged = true;
      }
      _lastSyncWordText = text;
      _lastSyncWordIdent = null;
      _lastSyncWordLang = lang;
    } else if (text != _lastSyncWordText ||
        identAtCaret != _lastSyncWordIdent ||
        lang != _lastSyncWordLang) {
      _lastSyncWordText = text;
      _lastSyncWordIdent = identAtCaret;
      _lastSyncWordLang = lang;
      if (identAtCaret == null ||
          (lang == StudioEditorLanguage.quds &&
              _syncReservedWords.contains(identAtCaret))) {
        if (widget.controller.wordOccurrences.isNotEmpty ||
            widget.controller.writeOccurrences.isNotEmpty) {
          widget.controller.wordOccurrences = const [];
          widget.controller.writeOccurrences = const [];
          highlightsChanged = true;
        }
      } else if (lang == StudioEditorLanguage.quds && _isDesktopLayout) {
        final rw = computeReadWriteOccurrences(text, offset);
        final reads = <(int, int)>[];
        final writes = <(int, int)>[];
        for (final occ in rw) {
          if (occ.isWrite) {
            writes.add((occ.start, occ.end));
          } else {
            reads.add((occ.start, occ.end));
          }
        }
        widget.controller.wordOccurrences = reads;
        widget.controller.writeOccurrences = writes;
        highlightsChanged = true;
      } else {
        widget.controller.wordOccurrences = findWordOccurrences(text, offset);
        widget.controller.writeOccurrences = const [];
        highlightsChanged = true;
      }
    }

    widget.controller.matchedBrackets = brackets;

    final origLine = _foldManager.originalLineForDisplay(text, line);
    final lineChanged = line != _activeLine || origLine != _activeOrigLine;
    final changed =
        lineChanged || col != _activeColumn || selLen != _selectionLength;
    _activeLine = line;
    _activeOrigLine = origLine;
    _activeColumn = col;
    _selectionLength = selLen;
    if (notifyHandle && (changed || forcePublishHandle)) {
      _publishHandleState();
    }
    return lineChanged || highlightsChanged;
  }

  void _jumpToLine(int origLine, {int column = 1, bool requestFocus = true}) {
    var text = widget.controller.text;
    if (_foldManager.hasFolds) {
      var changed = false;
      var guard = 0;
      while (guard < 32) {
        guard++;
        final enclosing =
            _foldManager.findEnclosingFoldDisplayLine(text, origLine);
        if (enclosing == null) break;
        final expanded = _foldManager.unfoldAtLine(text, enclosing);
        if (expanded == null) break;
        text = expanded;
        changed = true;
      }
      if (changed) {
        _suppressNextTextChange = true;
        widget.controller.value = TextEditingValue(
          text: text,
          selection: const TextSelection.collapsed(offset: 0),
        );
        _lastText = text;
        _suppressNextTextChange = false;
      }
    }
    final dispLine =
        _foldManager.displayLineForOriginal(text, origLine) ?? origLine;
    final off = offsetForLineColumn(text, dispLine, column: column);
    widget.controller.selection = TextSelection.collapsed(offset: off);
    if (requestFocus) {
      widget.focusNode.requestFocus();
    } else if (!_isDesktopLayout && widget.focusNode.hasFocus) {
      widget.focusNode.unfocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    }
    if (_vScrollController.hasClients) {
      final viewport = _vScrollController.position.viewportDimension;
      final lineTop = 10.0 + _lineTopForDisplayLine(dispLine);
      final target = math.max(0.0, lineTop - viewport * 0.36);
      final clamped =
          target.clamp(0.0, _vScrollController.position.maxScrollExtent);
      _vScrollController.animateTo(
        clamped,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
    _syncCursorAndHighlights(notifyHandle: true);
    if (mounted) setState(() {});
  }

  void _openFind({bool replace = false}) {
    final sel = widget.controller.selection;
    final text = widget.controller.text;
    if (sel.isValid && !sel.isCollapsed) {
      final selected = text.substring(
        sel.start.clamp(0, text.length),
        sel.end.clamp(0, text.length),
      );
      if (selected.isNotEmpty && !selected.contains('\n')) {
        _findCtrl.text = selected;
        _findCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: selected.length,
        );
      }
    }
    setState(() {
      _findOpen = true;
      _showReplace = replace || _showReplace;
      _hoverInfo = null;
    });
    _recomputeFindMatches();
    _publishHandleState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _findFocusNode.requestFocus();
    });
  }

  void _closeFind() {
    if (!_findOpen) return;
    widget.controller.findMatches = const [];
    widget.controller.activeFindIndex = 0;
    setState(() {
      _findOpen = false;
      _findMatches = const [];
      _activeFindIndex = 0;
    });
    _publishHandleState();
    widget.focusNode.requestFocus();
  }

  void _recomputeFindMatches() {
    if (!_findOpen) return;
    final matches = findTextMatches(
      widget.controller.text,
      _findCtrl.text,
      caseSensitive: _caseSensitive,
      useRegex: _useRegex,
    );
    var nextIdx = _activeFindIndex;
    if (matches.isEmpty) {
      nextIdx = 0;
    } else if (nextIdx >= matches.length) {
      nextIdx = 0;
    }
    widget.controller.findMatches = matches;
    widget.controller.activeFindIndex = nextIdx;
    if (mounted) {
      setState(() {
        _findMatches = matches;
        _activeFindIndex = nextIdx;
      });
    }
  }

  void _navigateFindMatch(int delta) {
    if (_findMatches.isEmpty) return;
    final next =
        (_activeFindIndex + delta + _findMatches.length) % _findMatches.length;
    final (start, end) = _findMatches[next];
    widget.controller.activeFindIndex = next;
    widget.controller.selection =
        TextSelection(baseOffset: start, extentOffset: end);
    final (line, _) = computeCursorLineColumn(widget.controller.text, start);
    if (_vScrollController.hasClients) {
      final viewport = _vScrollController.position.viewportDimension;
      final target =
          math.max(0.0, _lineTopForDisplayLine(line) - viewport * 0.35);
      _vScrollController.animateTo(
        target.clamp(0.0, _vScrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
      );
    }
    setState(() => _activeFindIndex = next);
  }

  void _replaceOneMatch() {
    if (_findMatches.isEmpty) return;
    final idx = _activeFindIndex.clamp(0, _findMatches.length - 1);
    final (start, end) = _findMatches[idx];
    final text = widget.controller.text;
    if (start < 0 || end > text.length || start > end) return;
    final repl = _replaceCtrl.text;
    final updated = text.replaceRange(start, end, repl);
    widget.controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + repl.length),
    );
    _recomputeFindMatches();
  }

  void _replaceAllMatches() {
    if (_findMatches.isEmpty) return;
    final text = widget.controller.text;
    final repl = _replaceCtrl.text;
    final buf = StringBuffer();
    var cursor = 0;
    for (final (s, e) in _findMatches) {
      if (s < cursor || e > text.length) continue;
      buf.write(text.substring(cursor, s));
      buf.write(repl);
      cursor = e;
    }
    buf.write(text.substring(cursor));
    final updated = buf.toString();
    widget.controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: math.min(
            widget.controller.selection.baseOffset.clamp(0, updated.length),
            updated.length),
      ),
    );
    _recomputeFindMatches();
  }

  void _toggleMinimap() {
    setState(() => _showMinimap = !_showMinimap);
    _publishHandleState();
  }

  void _zoomIn() {
    setState(() => _fontSize = (_fontSize + 1.0).clamp(10.0, 24.0));
    _publishHandleState();
  }

  void _zoomOut() {
    setState(() => _fontSize = (_fontSize - 1.0).clamp(10.0, 24.0));
    _publishHandleState();
  }

  void _resetZoom() {
    setState(() => _fontSize = 13.0);
    _publishHandleState();
  }

  void _applyEditResult(QudsEditResult res, {bool isFoldOperation = false}) {
    _isApplyingInternalEdit = true;
    _suppressNextTextChange = true;
    try {
      widget.controller.value = TextEditingValue(
        text: res.text,
        selection: TextSelection(
          baseOffset: res.selectionStart.clamp(0, res.text.length),
          extentOffset: res.selectionEnd.clamp(0, res.text.length),
        ),
      );
    } finally {
      _lastText = res.text;
      _lastCursorOffset = res.selectionEnd.clamp(0, res.text.length);
      _suppressNextTextChange = false;
      _isApplyingInternalEdit = false;
    }
    _hoverInfo = null;
    if (_popupTriggered) {
      _popupTriggered = false;
      _selectedCompletionIndex = 0;
    }
    if (_findOpen) {
      _recomputeFindMatches();
    }
    _syncCursorAndHighlights(
      notifyHandle: true,
      skipReadWriteScan: isFoldOperation,
      forcePublishHandle: isFoldOperation,
    );
    if (mounted) setState(() {});
  }

  void _moveLine({bool up = false}) {
    final sel = widget.controller.selection;
    if (!sel.isValid) return;
    final res = moveLinesOperation(
      widget.controller.text,
      sel.start,
      sel.end,
      up: up,
    );
    if (res != null) _applyEditResult(res);
  }

  void _duplicateLine({bool up = false}) {
    final sel = widget.controller.selection;
    if (!sel.isValid) return;
    final res = duplicateLinesOperation(
      widget.controller.text,
      sel.start,
      sel.end,
      up: up,
    );
    _applyEditResult(res);
  }

  void _deleteLine() {
    final sel = widget.controller.selection;
    if (!sel.isValid) return;
    final res = deleteLinesOperation(
      widget.controller.text,
      sel.start,
      sel.end,
    );
    _applyEditResult(res);
  }

  void _selectLine() {
    final sel = widget.controller.selection;
    if (!sel.isValid) return;
    widget.controller.selection = selectLineOperation(
      widget.controller.text,
      sel.start,
      sel.end,
    );
    _syncCursorAndHighlights(notifyHandle: true);
    if (mounted) setState(() {});
  }

  /// VS Code `Ctrl+Enter`: inserts an indented blank line below the current
  /// line without splitting the current line.
  void _insertLineBelow() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final pos =
        (sel.isValid ? sel.baseOffset : text.length).clamp(0, text.length);
    final lineStart = pos == 0 ? 0 : text.lastIndexOf('\n', pos - 1) + 1;
    final nextNl = text.indexOf('\n', pos);
    final lineEnd = nextNl >= 0 ? nextNl : text.length;
    final curLine = text.substring(lineStart, lineEnd);
    final indent = RegExp(r'^[ \t]*').stringMatch(curLine) ?? '';
    final extra = curLine.trimRight().endsWith(':') ? '  ' : '';
    final insertion = '\n$indent$extra';
    final updated =
        '${text.substring(0, lineEnd)}$insertion${text.substring(lineEnd)}';
    _applyEditResult(QudsEditResult(
      text: updated,
      selectionStart: lineEnd + insertion.length,
    ));
  }

  /// VS Code `Ctrl+Shift+Enter`: inserts an indented blank line above the
  /// current line.
  void _insertLineAbove() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final pos = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
    final lineStart = pos == 0 ? 0 : text.lastIndexOf('\n', pos - 1) + 1;
    final nextNl = text.indexOf('\n', pos);
    final lineEnd = nextNl >= 0 ? nextNl : text.length;
    final curLine = text.substring(lineStart, lineEnd);
    final indent = RegExp(r'^[ \t]*').stringMatch(curLine) ?? '';
    final insertion = '$indent\n';
    final updated =
        '${text.substring(0, lineStart)}$insertion${text.substring(lineStart)}';
    _applyEditResult(QudsEditResult(
      text: updated,
      selectionStart: lineStart + indent.length,
    ));
  }

  /// VS Code `Ctrl+Shift+[`: folds the innermost foldable block containing the
  /// active line.
  void _foldAtCaret() {
    final text = widget.controller.text;
    final activeOrig = _foldManager.originalLineForDisplay(text, _activeLine);
    final liveRanges = _getLiveFoldRanges(
      widget.controller.unfoldedText,
      widget.controller.language,
    );
    final candidates =
        liveRanges.isNotEmpty ? liveRanges : widget.analysis.foldRanges;
    QudsFoldRange? best;
    for (final r in candidates) {
      if (r.startLine <= activeOrig &&
          activeOrig <= r.endLine &&
          r.endLine > r.startLine) {
        final dispRange =
            _foldManager.displayRangeForOriginal(text, r.startLine, r.endLine);
        if (dispRange == null) continue;
        if (_foldManager.isHeaderFolded(text, dispRange.$1)) continue;
        if (best == null || r.startLine >= best.startLine) {
          best = r;
        }
      }
    }
    if (best == null) return;
    final dispRange = _foldManager.displayRangeForOriginal(
        text, best.startLine, best.endLine);
    if (dispRange == null) return;
    final folded = _foldManager.foldRange(text, dispRange.$1, dispRange.$2);
    if (folded != null) {
      _applyEditResult(
        QudsEditResult(
          text: folded,
          selectionStart: offsetForLineColumn(folded, dispRange.$1),
        ),
        isFoldOperation: true,
      );
    }
  }

  /// VS Code `Ctrl+Shift+]`: unfolds the folded block at the active line.
  void _unfoldAtCaret() {
    final text = widget.controller.text;
    final unfolded = _foldManager.unfoldAtLine(text, _activeLine);
    if (unfolded != null) {
      _applyEditResult(
        QudsEditResult(
          text: unfolded,
          selectionStart: offsetForLineColumn(unfolded, _activeLine),
        ),
        isFoldOperation: true,
      );
    }
  }

  bool _copyCurrentLineIfNoSelection() {
    final sel = widget.controller.selection;
    if (!sel.isValid || !sel.isCollapsed) return false;
    final text = widget.controller.text;
    if (text.isEmpty) return true;
    final pos = sel.baseOffset.clamp(0, text.length);
    final lineStart = pos == 0 ? 0 : text.lastIndexOf('\n', pos - 1) + 1;
    final nextNl = text.indexOf('\n', pos);
    final copied = nextNl >= 0
        ? text.substring(lineStart, nextNl + 1)
        : '${text.substring(lineStart)}\n';
    Clipboard.setData(ClipboardData(text: copied));
    return true;
  }

  void _showHoverAtCaret() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
    final info = widget.controller.engine.hoverAt(text, offset);
    if (mounted) {
      setState(() => _hoverInfo = info);
    }
  }

  void _triggerGoToDefinition() {
    if (widget.onGoToDefinition == null) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
    final ident = extractIdentifierAt(text, offset);
    if (ident != null) {
      widget.onGoToDefinition!(ident, offset);
    }
  }

  void _triggerPeekDefinition() {
    if (widget.onPeekDefinition == null) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
    final ident = extractIdentifierAt(text, offset);
    if (ident != null) {
      widget.onPeekDefinition!(ident, offset);
    }
  }

  void _triggerFindReferences() {
    if (widget.onFindReferences == null) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
    final ident = extractIdentifierAt(text, offset);
    if (ident != null) {
      widget.onFindReferences!(ident, offset);
    }
  }

  void _attachFocusNode(FocusNode node) {
    node.addListener(_onFocusChanged);
    _chainedOnKeyEvent = node.onKeyEvent;
    node.onKeyEvent = _handleEditorKeyEvent;
  }

  void _detachFocusNode(FocusNode node) {
    node.removeListener(_onFocusChanged);
    if (node.onKeyEvent == _handleEditorKeyEvent) {
      node.onKeyEvent = _chainedOnKeyEvent;
    }
    _chainedOnKeyEvent = null;
  }

  void _onFocusChanged() {
    final wasPopup = _popupTriggered;
    if (!widget.focusNode.hasFocus) {
      _popupTriggered = false;
    }
    if ((_isDesktopLayout || wasPopup != _popupTriggered) && mounted) {
      setState(() {});
    }
  }

  void _onScrollChanged() {
    // Only rebuild the full editor on scroll when a floating cursor-anchored
    // popup is actually visible. Sticky Scroll, Minimap, and Lightbulb track
    // `_vScrollController` directly via lightweight `AnimatedBuilder`s so
    // scrolling causes zero full-editor rebuilds.
    if (!mounted ||
        !(_isDesktopPopupVisible || _hoverInfo != null || _quickActionsOpen)) {
      return;
    }
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (!_scrollRebuildScheduled) {
        _scrollRebuildScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollRebuildScheduled = false;
          if (mounted) setState(() {});
        });
      }
      return;
    }
    setState(() {});
  }

  void _onControllerChanged() {
    if (_isApplyingInternalEdit) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset = sel.baseOffset;
    if (text != _lastText && _foldManager.hasFolds) {
      _foldManager.pruneUnused(text);
    }
    // Tapping directly inside an inline `# ▸ ... (N lines) [fold:ID]` pill
    // cleanly unfolds that block instead of placing the caret inside the badge.
    if (text == _lastText &&
        offset != _lastCursorOffset &&
        sel.isValid &&
        sel.isCollapsed &&
        _foldManager.hasFolds) {
      final hit = _foldManager.findFoldBadgeAtOffset(text, offset);
      if (hit != null) {
        final expanded = _foldManager.unfoldAtLine(text, hit.line);
        if (expanded != null) {
          _applyEditResult(
            QudsEditResult(
              text: expanded,
              selectionStart: hit.suffixStart.clamp(0, expanded.length),
            ),
            isFoldOperation: true,
          );
          return;
        }
      }
    }
    final visualChanged = _syncCursorAndHighlights(notifyHandle: true);
    if (text != _lastText) {
      _lastText = text;
      _lastCursorOffset = offset;
      _hoverInfo = null;
      if (_findOpen) {
        _recomputeFindMatches();
      }
      if (_suppressNextTextChange) {
        _suppressNextTextChange = false;
        if (_popupTriggered && mounted) {
          setState(() {
            _popupTriggered = false;
            _selectedCompletionIndex = 0;
          });
        }
        return;
      }
      final shouldShow = shouldAutoTriggerCompletion(
        text,
        offset,
        widget.controller.language.documentLanguage,
      );
      if (mounted) {
        setState(() {
          _popupTriggered = shouldShow;
          _selectedCompletionIndex = 0;
        });
      }
    } else if (offset != _lastCursorOffset) {
      _lastCursorOffset = offset;
      // Moving the cursor without typing only rebuilds if an active popup/hover
      // needs dismissal or active line / bracket / occurrence highlights changed.
      final needsRebuild =
          visualChanged || _popupTriggered || _hoverInfo != null;
      if (needsRebuild && mounted) {
        setState(() {
          if (_popupTriggered) {
            _popupTriggered = false;
            _selectedCompletionIndex = 0;
          }
          _hoverInfo = null;
        });
      }
    }
  }

  void _acceptCompletion(QudsCompletionItem item) {
    _suppressNextTextChange = true;
    setState(() {
      _popupTriggered = false;
      _selectedCompletionIndex = 0;
    });
    widget.onApplyCompletion(item);
    // Sync snapshot in case onApplyCompletion left text unchanged (e.g. exact match)
    _lastText = widget.controller.text;
    _lastCursorOffset = widget.controller.selection.baseOffset;
    _suppressNextTextChange = false;
    _syncCursorAndHighlights(notifyHandle: true);
  }

  void _scrollSelectedIntoView(int index) {
    if (!_popupScrollController.hasClients) return;
    final itemTop = index * _popupItemHeight;
    final itemBottom = itemTop + _popupItemHeight;
    final cur = _popupScrollController.offset;
    final viewport = _popupScrollController.position.viewportDimension;
    if (itemTop < cur) {
      _popupScrollController.jumpTo(itemTop);
    } else if (itemBottom > cur + viewport) {
      _popupScrollController.jumpTo(itemBottom - viewport);
    }
  }

  bool _cutCurrentLineIfNoSelection() {
    final sel = widget.controller.selection;
    if (!sel.isValid || !sel.isCollapsed) return false;
    final text = widget.controller.text;
    if (text.isEmpty) return true;
    final pos = sel.baseOffset.clamp(0, text.length);
    final lineStart = pos == 0 ? 0 : text.lastIndexOf('\n', pos - 1) + 1;
    final nextNl = text.indexOf('\n', pos);

    final String copied;
    final String newText;
    final int newCaret;
    if (nextNl >= 0) {
      copied = text.substring(lineStart, nextNl + 1);
      newText = text.replaceRange(lineStart, nextNl + 1, '');
      newCaret = lineStart.clamp(0, newText.length);
    } else {
      copied = '${text.substring(lineStart)}\n';
      if (lineStart > 0) {
        newText = text.replaceRange(lineStart - 1, text.length, '');
        final prevLineStart =
            newText.isEmpty ? 0 : newText.lastIndexOf('\n') + 1;
        newCaret = prevLineStart.clamp(0, newText.length);
      } else {
        newText = '';
        newCaret = 0;
      }
    }

    Clipboard.setData(ClipboardData(text: copied));
    _suppressNextTextChange = true;
    if (_popupTriggered && mounted) {
      setState(() {
        _popupTriggered = false;
        _selectedCompletionIndex = 0;
      });
    }
    widget.controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCaret),
    );
    _lastText = newText;
    _lastCursorOffset = newCaret;
    _suppressNextTextChange = false;
    return true;
  }

  KeyEventResult _handleEditorKeyEvent(FocusNode node, KeyEvent event) {
    final hw = HardwareKeyboard.instance;
    final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;

    if (event is KeyDownEvent) {
      // VS Code Ctrl+S / Cmd+S: Save
      if (event.logicalKey == LogicalKeyboardKey.keyS &&
          ctrlOrMeta &&
          !hw.isAltPressed &&
          widget.onSave != null) {
        widget.onSave!();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+Shift+P / F1: Command Palette
      if (((event.logicalKey == LogicalKeyboardKey.keyP &&
                  ctrlOrMeta &&
                  hw.isShiftPressed) ||
              event.logicalKey == LogicalKeyboardKey.f1) &&
          widget.onOpenCommandPalette != null) {
        widget.onOpenCommandPalette!();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+P: Quick Open File
      if (event.logicalKey == LogicalKeyboardKey.keyP &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed &&
          widget.onOpenQuickOpen != null) {
        widget.onOpenQuickOpen!();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+G: Go to Line
      if (event.logicalKey == LogicalKeyboardKey.keyG &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed &&
          widget.onOpenGoToLine != null) {
        widget.onOpenGoToLine!();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+F: Find
      if (event.logicalKey == LogicalKeyboardKey.keyF &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed) {
        _openFind(replace: false);
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+H: Find & Replace
      if (event.logicalKey == LogicalKeyboardKey.keyH &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed) {
        _openFind(replace: true);
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+Shift+K: Delete Line
      if (event.logicalKey == LogicalKeyboardKey.keyK &&
          ctrlOrMeta &&
          hw.isShiftPressed &&
          !hw.isAltPressed) {
        _deleteLine();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+K: Show Hover Documentation at Caret
      if (event.logicalKey == LogicalKeyboardKey.keyK &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed) {
        _showHoverAtCaret();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+Shift+L: Select All Occurrences of current word/selection
      if (event.logicalKey == LogicalKeyboardKey.keyL &&
          ctrlOrMeta &&
          hw.isShiftPressed &&
          !hw.isAltPressed) {
        _selectAllOccurrences();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+L: Select Current Line
      if (event.logicalKey == LogicalKeyboardKey.keyL &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed) {
        _selectLine();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+Shift+Enter / Ctrl+Enter: Insert Line Above / Below
      if ((event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
          ctrlOrMeta &&
          !hw.isAltPressed) {
        if (hw.isShiftPressed) {
          _insertLineAbove();
        } else {
          _insertLineBelow();
        }
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+Shift+[ / Ctrl+Shift+]: Fold / Unfold Block at Caret
      if (event.logicalKey == LogicalKeyboardKey.bracketLeft &&
          ctrlOrMeta &&
          hw.isShiftPressed &&
          !hw.isAltPressed) {
        _foldAtCaret();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.bracketRight &&
          ctrlOrMeta &&
          hw.isShiftPressed &&
          !hw.isAltPressed) {
        _unfoldAtCaret();
        return KeyEventResult.handled;
      }

      // VS Code F12: Go to Definition
      if (event.logicalKey == LogicalKeyboardKey.f12 &&
          !ctrlOrMeta &&
          !hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.onGoToDefinition != null) {
        _triggerGoToDefinition();
        return KeyEventResult.handled;
      }

      // VS Code Alt+F12: Peek Definition
      if (event.logicalKey == LogicalKeyboardKey.f12 &&
          !ctrlOrMeta &&
          hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.onPeekDefinition != null) {
        _triggerPeekDefinition();
        return KeyEventResult.handled;
      }

      // VS Code Shift+F12: Find All References
      if (event.logicalKey == LogicalKeyboardKey.f12 &&
          !ctrlOrMeta &&
          !hw.isAltPressed &&
          hw.isShiftPressed &&
          widget.onFindReferences != null) {
        _triggerFindReferences();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+Alt+K: Toggle Bookmark on current line
      if (event.logicalKey == LogicalKeyboardKey.keyK &&
          ctrlOrMeta &&
          hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.onToggleBookmark != null) {
        widget.onToggleBookmark!(_activeLine);
        return KeyEventResult.handled;
      }

      // VS Code F2: Rename Symbol across workspace
      if (event.logicalKey == LogicalKeyboardKey.f2 &&
          !ctrlOrMeta &&
          !hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.onRenameSymbol != null) {
        _triggerRenameSymbol();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+D: Select Next Occurrence (multi-edit)
      if (event.logicalKey == LogicalKeyboardKey.keyD &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed) {
        _selectNextOccurrence();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+.: Quick Fix / Lightbulb Code Actions
      if (event.logicalKey == LogicalKeyboardKey.period &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed) {
        _toggleQuickActions();
        return KeyEventResult.handled;
      }

      // VS Code Ctrl+\: Split Editor side-by-side
      if (event.logicalKey == LogicalKeyboardKey.backslash &&
          ctrlOrMeta &&
          !hw.isShiftPressed &&
          !hw.isAltPressed &&
          widget.onSplitEditor != null) {
        widget.onSplitEditor!();
        return KeyEventResult.handled;
      }

      // VS Code Alt+Shift+Up / Alt+Shift+Down: Duplicate Line Up / Down
      if (hw.isAltPressed &&
          hw.isShiftPressed &&
          !ctrlOrMeta &&
          (event.logicalKey == LogicalKeyboardKey.arrowUp ||
              event.logicalKey == LogicalKeyboardKey.arrowDown)) {
        _duplicateLine(up: event.logicalKey == LogicalKeyboardKey.arrowUp);
        return KeyEventResult.handled;
      }

      // VS Code Alt+Up / Alt+Down: Move Line Up / Down
      if (hw.isAltPressed &&
          !hw.isShiftPressed &&
          !ctrlOrMeta &&
          (event.logicalKey == LogicalKeyboardKey.arrowUp ||
              event.logicalKey == LogicalKeyboardKey.arrowDown)) {
        _moveLine(up: event.logicalKey == LogicalKeyboardKey.arrowUp);
        return KeyEventResult.handled;
      }

      // VS Code Zoom In / Out / Reset (Ctrl+= / Ctrl+- / Ctrl+0)
      if (ctrlOrMeta && !hw.isAltPressed) {
        if (event.logicalKey == LogicalKeyboardKey.equal ||
            event.logicalKey == LogicalKeyboardKey.add ||
            event.logicalKey == LogicalKeyboardKey.numpadAdd) {
          _zoomIn();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.minus ||
            event.logicalKey == LogicalKeyboardKey.numpadSubtract) {
          _zoomOut();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.digit0 ||
            event.logicalKey == LogicalKeyboardKey.numpad0) {
          _resetZoom();
          return KeyEventResult.handled;
        }
      }

      // Smart Copy (Ctrl+C / Cmd+C): copy full line when no text is selected
      if (event.logicalKey == LogicalKeyboardKey.keyC &&
          ctrlOrMeta &&
          !hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.controller.selection.isValid &&
          widget.controller.selection.isCollapsed) {
        if (_copyCurrentLineIfNoSelection()) {
          return KeyEventResult.handled;
        }
      }

      // Smart Cut (Ctrl+X / Cmd+X): cut full line when no text is selected;
      // when text is selected, fall through to standard selection cut.
      if (event.logicalKey == LogicalKeyboardKey.keyX &&
          ctrlOrMeta &&
          !hw.isAltPressed &&
          !hw.isShiftPressed &&
          widget.controller.selection.isValid &&
          widget.controller.selection.isCollapsed) {
        if (_cutCurrentLineIfNoSelection()) {
          return KeyEventResult.handled;
        }
      }

      // Esc dismisses Quick Actions -> Multi-Select -> Hover Card -> Find Bar -> Completion Popup
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        if (_quickActionsOpen) {
          setState(() => _quickActionsOpen = false);
          return KeyEventResult.handled;
        }
        if (_multiSelectedCount > 0) {
          setState(() => _clearMultiSelectionState(notify: true));
          return KeyEventResult.handled;
        }
        if (_hoverInfo != null) {
          setState(() => _hoverInfo = null);
          return KeyEventResult.handled;
        }
        if (_findOpen) {
          _closeFind();
          return KeyEventResult.handled;
        }
      }
    }

    // Manual summon via Ctrl+Space on desktop
    if (_isDesktopLayout &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.space &&
        hw.isControlPressed &&
        widget.completions.isNotEmpty) {
      setState(() {
        _popupTriggered = true;
        _selectedCompletionIndex = 0;
      });
      return KeyEventResult.handled;
    }

    if (_isDesktopPopupVisible) {
      final visibleCount = math.min(widget.completions.length, 10);
      if (visibleCount > 0) {
        final isDownOrRepeat = event is KeyDownEvent || event is KeyRepeatEvent;
        if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
            isDownOrRepeat) {
          final next = (_selectedCompletionIndex + 1) % visibleCount;
          setState(() => _selectedCompletionIndex = next);
          _scrollSelectedIntoView(next);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp && isDownOrRepeat) {
          final next =
              (_selectedCompletionIndex - 1 + visibleCount) % visibleCount;
          setState(() => _selectedCompletionIndex = next);
          _scrollSelectedIntoView(next);
          return KeyEventResult.handled;
        }
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.tab ||
                event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
          final idx = _selectedCompletionIndex.clamp(0, visibleCount - 1);
          _acceptCompletion(widget.completions[idx]);
          return KeyEventResult.handled;
        }
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          setState(() => _popupTriggered = false);
          return KeyEventResult.handled;
        }
      }
    }
    return _chainedOnKeyEvent?.call(node, event) ?? KeyEventResult.ignored;
  }

  void _toggleWordWrap() {
    setState(() => _wordWrap = !_wordWrap);
    _publishHandleState();
  }

  static int _weightedLineLen(String line) {
    var score = 0;
    for (var i = 0; i < line.length; i++) {
      final c = line.codeUnitAt(i);
      score += c > 0x7E ? 2 : 1;
    }
    return score;
  }

  double _measureCanvasWidth(
    String text,
    List<String> sourceLines,
    TextStyle style,
    double minWidth,
    TextScaler textScaler,
  ) {
    final double maxLineWidth;
    if (_cachedCanvasText == text &&
        _cachedCanvasFontSize == _fontSize &&
        _cachedCanvasScaler == textScaler) {
      maxLineWidth = _cachedCanvasMaxLineWidth;
    } else {
      // Pick up to the 3 longest weighted lines so we allocate at most 3
      // TextPainters instead of N (one per line across the whole document).
      final topLines = <(int score, String line)>[];
      for (final line in sourceLines) {
        if (line.isEmpty) continue;
        final score = _weightedLineLen(line);
        if (topLines.length < 3) {
          topLines.add((score, line));
          topLines.sort((a, b) => b.$1.compareTo(a.$1));
        } else if (score > topLines.last.$1) {
          topLines[2] = (score, line);
          topLines.sort((a, b) => b.$1.compareTo(a.$1));
        }
      }
      var measured = 0.0;
      if (topLines.isNotEmpty) {
        final measureStyle = style.copyWith(fontWeight: FontWeight.w600);
        for (final (_, line) in topLines) {
          final painter = TextPainter(
            text: TextSpan(text: line, style: measureStyle),
            textDirection: TextDirection.ltr,
            textScaler: textScaler,
            maxLines: 1,
          )..layout();
          if (painter.width > measured) {
            measured = painter.width;
          }
          painter.dispose();
        }
      }
      _cachedCanvasText = text;
      _cachedCanvasFontSize = _fontSize;
      _cachedCanvasScaler = textScaler;
      _cachedCanvasMaxLineWidth = measured;
      maxLineWidth = measured;
    }
    final hasInlineOverlays = widget.inlineGhostValues.isNotEmpty ||
        widget.inlineHeatEntries.isNotEmpty ||
        widget.inlineParamHints.isNotEmpty ||
        widget.testStatuses.values.any((r) => !r.passed);
    final extraTail = hasInlineOverlays ? 300.0 : 96.0;
    return math.max(minWidth, maxLineWidth + extraTail);
  }

  (IconData, Color) _completionKindStyle(QudsCompletionKind kind) =>
      switch (kind) {
        QudsCompletionKind.keyword => (
            Icons.key_rounded,
            const Color(0xFFC084FC),
          ),
        QudsCompletionKind.function => (
            Icons.functions_rounded,
            const Color(0xFF38BDF8),
          ),
        QudsCompletionKind.method => (
            Icons.bolt_rounded,
            const Color(0xFF38BDF8),
          ),
        QudsCompletionKind.variable => (
            Icons.data_object_rounded,
            const Color(0xFFFBBF24),
          ),
        QudsCompletionKind.field => (
            Icons.tune_rounded,
            const Color(0xFF2DD4BF),
          ),
        QudsCompletionKind.property => (
            Icons.tune_rounded,
            const Color(0xFF2DD4BF),
          ),
        QudsCompletionKind.classType => (
            Icons.category_rounded,
            const Color(0xFFF472B6),
          ),
        QudsCompletionKind.module => (
            Icons.inventory_2_outlined,
            const Color(0xFF10B981),
          ),
        QudsCompletionKind.section => (
            Icons.tag_rounded,
            const Color(0xFFFB923C),
          ),
        QudsCompletionKind.snippet => (
            Icons.auto_awesome_rounded,
            const Color(0xFF60A5FA),
          ),
        QudsCompletionKind.constant => (
            Icons.lock_outline_rounded,
            const Color(0xFFA78BFA),
          ),
        QudsCompletionKind.tag => (
            Icons.code_rounded,
            const Color(0xFFF472B6),
          ),
        QudsCompletionKind.attribute => (
            Icons.alternate_email_rounded,
            const Color(0xFF2DD4BF),
          ),
        QudsCompletionKind.value => (
            Icons.palette_outlined,
            const Color(0xFFFBBF24),
          ),
      };

  TextSpan _buildMatchedLabelSpan({
    required String label,
    required String prefix,
    required TextStyle baseStyle,
    required Color matchColor,
  }) {
    if (prefix.isEmpty) {
      return TextSpan(text: label, style: baseStyle);
    }
    final idx = label.toLowerCase().indexOf(prefix.toLowerCase());
    if (idx < 0) {
      return TextSpan(text: label, style: baseStyle);
    }
    final end = (idx + prefix.length).clamp(idx, label.length);
    return TextSpan(
      style: baseStyle,
      children: [
        if (idx > 0) TextSpan(text: label.substring(0, idx)),
        TextSpan(
          text: label.substring(idx, end),
          style: baseStyle.copyWith(
            color: matchColor,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (end < label.length) TextSpan(text: label.substring(end)),
      ],
    );
  }

  Widget _miniKeycap(String text, bool isDark, Color mutedColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF162033) : const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(3.5),
        border: Border.all(
          color: mutedColor.withValues(alpha: 0.24),
          width: 0.7,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: mutedColor,
          height: 1.15,
        ),
      ),
    );
  }

  static Map<int, String> _buildVerifiedGhostLineMap(
    String text,
    List<QudsInlineGhostValue> values,
  ) {
    final lines = text.split('\n');
    final out = <int, String>{};
    for (final gv in values) {
      if (gv.line < 1 || gv.line > lines.length) continue;
      final trimmed = lines[gv.line - 1].trimLeft();
      if (trimmed.isEmpty) continue;
      final lbl = gv.label.trim();
      if (lbl.isEmpty) continue;
      if (lbl == 'print') {
        if (!trimmed.startsWith('print(')) continue;
      } else {
        final pat = RegExp(
          '^(?:var\\s+|const\\s+|shadow\\s+)?${RegExp.escape(lbl)}\\b',
        );
        if (!pat.hasMatch(trimmed)) continue;
      }
      out[gv.line] = gv.formattedValue;
    }
    return out;
  }

  Offset _computeCaretOffset({
    required BuildContext context,
    required String text,
    required int offset,
    required TextStyle style,
    required StrutStyle strutStyle,
    required double maxTextWidth,
    required TextScaler textScaler,
  }) {
    final safeOffset = offset.clamp(0, text.length);
    final span = text.isEmpty
        ? TextSpan(text: ' ', style: style)
        : widget.controller.buildTextSpan(
            context: context,
            style: style,
            withComposing: false,
          );
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      strutStyle: strutStyle,
      textWidthBasis: TextWidthBasis.parent,
      locale: Localizations.maybeLocaleOf(context),
    )..layout(
        minWidth: _wordWrap ? math.max(1.0, maxTextWidth) : 0.0,
        maxWidth: _wordWrap ? math.max(1.0, maxTextWidth) : double.infinity,
      );
    final caret = painter.getOffsetForCaret(
      TextPosition(offset: safeOffset),
      Rect.zero,
    );
    painter.dispose();
    return caret;
  }

  Widget _buildDesktopCompletionPopup({
    required BoxConstraints constraints,
    required double gutterWidth,
    required double rowHeight,
    required double wrapMaxWidth,
    required TextStyle effectiveCodeStyle,
    required StrutStyle codeStrut,
    required TextScaler textScaler,
    required QudsEditorThemePalette palette,
  }) {
    final visible = widget.completions.take(10).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset =
        (sel.isValid ? sel.baseOffset : text.length).clamp(0, text.length);
    final typedPrefix = extractCompletionPrefix(text, offset);
    final caret = _computeCaretOffset(
      context: context,
      text: text,
      offset: offset,
      style: effectiveCodeStyle,
      strutStyle: codeStrut,
      maxTextWidth: wrapMaxWidth,
      textScaler: textScaler,
    );
    final scrollX = (!_wordWrap && _hScrollController.hasClients)
        ? _hScrollController.offset
        : 0.0;
    final scrollY =
        _vScrollController.hasClients ? _vScrollController.offset : 0.0;

    final caretX = gutterWidth + 10 + caret.dx - scrollX;
    final caretY = 10 + caret.dy - scrollY;

    final popupWidth =
        math.min(340.0, math.max(240.0, constraints.maxWidth - 20));
    const footerHeight = 24.0;
    final listHeight = math.min(visible.length, 7) * _popupItemHeight;
    final popupHeight = listHeight + footerHeight + 10;

    final minLeft = gutterWidth + 6.0;
    final maxLeft = math.max(minLeft, constraints.maxWidth - popupWidth - 10.0);
    final left = caretX.clamp(minLeft, maxLeft);

    final belowTop = caretY + rowHeight + 3.0;
    final fitsBelow = belowTop + popupHeight <= constraints.maxHeight - 8.0;
    final rawTop = fitsBelow ? belowTop : (caretY - popupHeight - 3.0);
    final maxTop = math.max(6.0, constraints.maxHeight - popupHeight - 6.0);
    final top = rawTop.clamp(6.0, maxTop);

    final selectedIdx = _selectedCompletionIndex.clamp(0, visible.length - 1);
    final surfaceBg =
        isDark ? const Color(0xFF0B1220) : const Color(0xFFFFFFFF);
    final footerBg = isDark ? const Color(0xFF080D18) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? const Color(0xFF24344D) : const Color(0xFFCBD5E1);
    final mutedColor =
        isDark ? const Color(0xFF7C8EA8) : const Color(0xFF64748B);
    final matchColor =
        isDark ? const Color(0xFF38BDF8) : const Color(0xFF2563EB);
    final activeBg = isDark
        ? const Color(0xFF1E3A5F).withValues(alpha: 0.72)
        : const Color(0xFFDBEAFE);

    return Positioned(
      left: left,
      top: top,
      width: popupWidth,
      child: TextFieldTapRegion(
        child: Container(
          key: const Key('desktop_completion_popup'),
          decoration: BoxDecoration(
            color: surfaceBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.16),
                blurRadius: 20,
                spreadRadius: -2,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: listHeight + 8),
                  child: ListView.builder(
                    controller: _popupScrollController,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    shrinkWrap: true,
                    itemCount: visible.length,
                    itemExtent: _popupItemHeight,
                    itemBuilder: (_, index) {
                      final item = visible[index];
                      final isSelected = index == selectedIdx;
                      final (kindIcon, kindColor) =
                          _completionKindStyle(item.kind);
                      final detail =
                          (item.detail ?? item.documentation ?? '').trim();
                      final labelStyle = TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontFamilyFallback: const [
                          'Cairo',
                          'IBMPlexSansArabic'
                        ],
                        fontSize: 12,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected
                            ? (isDark ? Colors.white : const Color(0xFF0F172A))
                            : Color(palette.foreground),
                      );
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: (_) {
                          if (_selectedCompletionIndex != index) {
                            setState(() => _selectedCompletionIndex = index);
                          }
                        },
                        child: InkWell(
                          key: Key('completion_${item.label}'),
                          canRequestFocus: false,
                          borderRadius: BorderRadius.circular(5),
                          onTap: () => _acceptCompletion(item),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSelected ? activeBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            padding: const EdgeInsets.only(right: 8),
                            child: Row(
                              children: [
                                // Subtle active left accent bar
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 90),
                                  width: 2.5,
                                  height: isSelected ? 16 : 0,
                                  margin:
                                      const EdgeInsets.only(left: 2, right: 6),
                                  decoration: BoxDecoration(
                                    color: matchColor,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                // Compact 18x18 IDE kind glyph
                                Container(
                                  width: 18,
                                  height: 18,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: kindColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(4.5),
                                    border: Border.all(
                                      color: kindColor.withValues(alpha: 0.28),
                                      width: 0.7,
                                    ),
                                  ),
                                  child: Icon(
                                    kindIcon,
                                    size: 11,
                                    color: kindColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Label with bold highlighted matched prefix
                                Expanded(
                                  child: RichText(
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    text: _buildMatchedLabelSpan(
                                      label: item.label,
                                      prefix: typedPrefix,
                                      baseStyle: labelStyle,
                                      matchColor: matchColor,
                                    ),
                                  ),
                                ),
                                if (detail.isNotEmpty) ...[
                                  const SizedBox(width: 10),
                                  ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 128),
                                    child: Text(
                                      detail,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: isSelected
                                            ? mutedColor.withValues(alpha: 0.95)
                                            : mutedColor.withValues(
                                                alpha: 0.78),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Container(
                  height: footerHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: footerBg,
                    border: Border(
                      top: BorderSide(color: borderColor, width: 0.8),
                    ),
                  ),
                  child: Row(
                    children: [
                      _miniKeycap('↑↓', isDark, mutedColor),
                      const SizedBox(width: 4),
                      _miniKeycap('Tab', isDark, mutedColor),
                      const SizedBox(width: 3),
                      _miniKeycap('↵', isDark, mutedColor),
                      const SizedBox(width: 4),
                      _miniKeycap('Esc', isDark, mutedColor),
                      const Spacer(),
                      Text(
                        '${selectedIdx + 1} / ${visible.length}',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 9.5,
                          color: mutedColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    widget.editorHandle?.detach();
    _detachFocusNode(widget.focusNode);
    _findCtrl.removeListener(_recomputeFindMatches);
    _findCtrl.dispose();
    _replaceCtrl.dispose();
    _multiEditCtrl.dispose();
    _findFocusNode.dispose();
    _hScrollController.removeListener(_onScrollChanged);
    _vScrollController.removeListener(_onScrollChanged);
    _hScrollController.dispose();
    _vScrollController.dispose();
    _popupScrollController.dispose();
    super.dispose();
  }

  double _measureCharWidth(TextStyle style, TextScaler textScaler) {
    if (_cachedCharWidth != null &&
        _cachedCharWidthFontSize == _fontSize &&
        _cachedCharWidthScaler == textScaler) {
      return _cachedCharWidth!;
    }
    _guidesLineWidthCache.clear();
    final tp = TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final w = tp.width > 0 ? tp.width : 7.8;
    tp.dispose();
    _cachedCharWidth = w;
    _cachedCharWidthFontSize = _fontSize;
    _cachedCharWidthScaler = textScaler;
    return w;
  }

  Map<int, String> _getInlayHints(String text) {
    if (_cachedInlayText == text) return _cachedInlayHints;
    _cachedInlayText = text;
    _cachedInlayHints = computeQudsInlayHints(text);
    return _cachedInlayHints;
  }

  Map<int, QudsColorLiteralMatch> _getColorByLine(
    String text,
    StudioEditorLanguage lang,
  ) {
    if (_cachedColorText == text && _cachedColorLang == lang) {
      return _cachedColorByLine;
    }
    final map = <int, QudsColorLiteralMatch>{};
    for (final cm in extractColorLiterals(text)) {
      map.putIfAbsent(cm.line, () => cm);
    }
    _cachedColorText = text;
    _cachedColorLang = lang;
    _cachedColorByLine = map;
    return map;
  }

  List<QudsStickyScope> _getStickyScopeCandidates(String text) {
    if (_cachedStickyText == text) return _cachedStickyScopes;
    _cachedStickyText = text;
    _cachedStickyScopes = extractStickyScrollScopes(text);
    return _cachedStickyScopes;
  }

  ({List<double> tops, List<double> heights, double totalHeight})
      _computeDisplayLineMetrics({
    required BuildContext context,
    required String text,
    required List<String> sourceLines,
    required TextStyle effectiveCodeStyle,
    required StrutStyle strutStyle,
    required TextScaler textScaler,
    required double rowHeight,
    required double charWidth,
    required bool wordWrap,
    required double wrapMaxWidth,
  }) {
    final maxWKey = (wrapMaxWidth * 2).round();
    final foldVer = _foldManager.version;
    if (_cachedMetrics != null &&
        _cachedMetrics!.tops.length == sourceLines.length &&
        _cachedMetricsText == text &&
        _cachedMetricsWrap == wordWrap &&
        _cachedMetricsMaxWKey == maxWKey &&
        _cachedMetricsFontSize == _fontSize &&
        _cachedMetricsScaler == textScaler &&
        _cachedMetricsFoldVer == foldVer) {
      return _cachedMetrics!;
    }

    final count = sourceLines.length;
    if (!wordWrap || count == 0) {
      final tops =
          List<double>.generate(count, (i) => i * rowHeight, growable: false);
      final heights = List<double>.filled(count, rowHeight, growable: false);
      final res =
          (tops: tops, heights: heights, totalHeight: count * rowHeight);
      _cachedMetricsText = text;
      _cachedMetricsWrap = wordWrap;
      _cachedMetricsMaxWKey = maxWKey;
      _cachedMetricsFontSize = _fontSize;
      _cachedMetricsScaler = textScaler;
      _cachedMetricsFoldVer = foldVer;
      _cachedMetrics = res;
      return res;
    }

    final lineStarts = List<int>.filled(count, 0);
    var pos = 0;
    for (var i = 0; i < count; i++) {
      lineStarts[i] = pos;
      pos += sourceLines[i].length + 1;
    }

    final span = text.isEmpty
        ? TextSpan(text: ' ', style: effectiveCodeStyle)
        : widget.controller.buildTextSpan(
            context: context,
            style: effectiveCodeStyle,
            withComposing: false,
          );
    final tp = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      strutStyle: strutStyle,
      textWidthBasis: TextWidthBasis.parent,
      locale: Localizations.maybeLocaleOf(context),
    )..layout(minWidth: wrapMaxWidth, maxWidth: wrapMaxWidth);

    final totalHeight = math.max(rowHeight, tp.height);
    final tops = List<double>.filled(count, 0.0);
    for (var i = 0; i < count; i++) {
      final rawY = tp
          .getOffsetForCaret(
            TextPosition(offset: lineStarts[i].clamp(0, text.length)),
            Rect.zero,
          )
          .dy;
      tops[i] = i == 0 ? rawY : math.max(tops[i - 1] + rowHeight * 0.5, rawY);
    }
    tp.dispose();

    final heights = List<double>.filled(count, rowHeight);
    for (var i = 0; i < count; i++) {
      final nextTop = (i + 1 < count) ? tops[i + 1] : totalHeight;
      final h = nextTop - tops[i];
      heights[i] = math.max(rowHeight, h);
    }
    final res = (tops: tops, heights: heights, totalHeight: totalHeight);
    _cachedMetricsText = text;
    _cachedMetricsWrap = wordWrap;
    _cachedMetricsMaxWKey = maxWKey;
    _cachedMetricsFontSize = _fontSize;
    _cachedMetricsScaler = textScaler;
    _cachedMetricsFoldVer = foldVer;
    _cachedMetrics = res;
    return res;
  }

  Map<int, T> _remapOrigLineMapToDisplay<T>(
    String text,
    Map<int, T> origMap,
  ) {
    if (origMap.isEmpty || !_foldManager.hasFolds) return origMap;
    final out = <int, T>{};
    for (final e in origMap.entries) {
      final disp = _foldManager.displayLineForOriginal(text, e.key);
      if (disp != null) {
        out[disp] = e.value;
      }
    }
    return out;
  }

  Set<int> _remapOrigLineSetToDisplay(String text, Set<int> origSet) {
    if (origSet.isEmpty || !_foldManager.hasFolds) return origSet;
    final out = <int>{};
    for (final ln in origSet) {
      final disp = _foldManager.displayLineForOriginal(text, ln) ??
          _foldManager.findEnclosingFoldDisplayLine(text, ln);
      if (disp != null) out.add(disp);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final analysis = widget.analysis;
    final isArabic = widget.isArabic;
    final lang = widget.controller.language;
    final text = widget.controller.text;
    final foldSnap = _foldManager.snapshotFor(text);
    final sourceLines = foldSnap.lines;
    final lineCount = sourceLines.length;
    final origLineNumbers = foldSnap.origLineNumbers;
    final trueTotalLines = foldSnap.totalOriginalLines;
    final activeOrigLine = origLineNumbers[
        (_activeLine - 1).clamp(0, math.max(0, origLineNumbers.length - 1))];
    final bg = Color(palette.background);
    final gutterBg = Color(palette.gutterBackground);
    final gutterFg = Color(palette.gutterForeground);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    _isDesktopLayout = isDesktop;
    final fontSize = _fontSize;
    const lineHeight = 1.62;
    final textScaler = MediaQuery.textScalerOf(context);
    final rowHeight = textScaler.scale(fontSize) * lineHeight;
    _lastRowHeight = rowHeight;
    final showHeader = widget.showHeaderBar ?? !widget.vscodeStyle;
    final showQuickKeysBar =
        widget.showQuickKeys ?? (!widget.vscodeStyle || !isDesktop);
    final showMinimapNow = isDesktop && _showMinimap;
    final useCompactDiagnostics = widget.compactDiagnostics ?? !isDesktop;

    final errorLines = <int>{};
    final warningLines = <int>{};
    for (final d in analysis.diagnostics) {
      if (d.severity == QudsDiagnosticSeverity.error) {
        errorLines.add(d.line);
      } else {
        warningLines.add(d.line);
      }
    }
    final unfoldedSource = _foldManager.hasFolds
        ? _foldManager.unfoldAll(text, clearStore: false)
        : text;
    final liveFoldRanges = _getLiveFoldRanges(unfoldedSource, lang);
    final foldStartLines = <int>{
      for (final f in liveFoldRanges) f.startLine,
      for (final f in analysis.foldRanges) f.startLine,
    };
    final findMatchDisplayLines = <int>{
      for (final m in _findMatches) computeCursorLineColumn(text, m.$1).$1,
    };
    final findMatchOrigLines = <int>{
      for (final dl in findMatchDisplayLines)
        origLineNumbers[(dl - 1).clamp(0, origLineNumbers.length - 1)],
    };

    final hasCoverageOverlay =
        widget.coveredLines.isNotEmpty || widget.uncoveredLines.isNotEmpty;
    final diffHunkByLine = <int, QudsDiffHunk>{};
    for (final h in widget.diffHunks) {
      for (var ln = h.startLine; ln <= h.endLine; ln++) {
        diffHunkByLine.putIfAbsent(ln, () => h);
      }
    }
    final hasDiffOverlay = diffHunkByLine.isNotEmpty;
    final colorByLine = (widget.onTapColorSwatch != null &&
            (lang == StudioEditorLanguage.quds ||
                lang == StudioEditorLanguage.css ||
                lang == StudioEditorLanguage.qhtml ||
                lang == StudioEditorLanguage.html ||
                lang == StudioEditorLanguage.json))
        ? _getColorByLine(text, lang)
        : const <int, QudsColorLiteralMatch>{};
    final hasColorOverlay = colorByLine.isNotEmpty;
    // Extract Sticky Scroll scopes from the cached unfolded source so folding
    // or unfolding causes ZERO re-parsing AND Sticky Scroll always displays
    // accurate original source line numbers.
    final unfoldedForSticky = _foldManager.hasFolds
        ? _foldManager.unfoldAll(text, clearStore: false)
        : text;
    final allStickyScopes = (widget.enableStickyScroll &&
            lang == StudioEditorLanguage.quds &&
            !_wordWrap)
        ? _getStickyScopeCandidates(unfoldedForSticky)
        : const <QudsStickyScope>[];
    final inlineFailureMap = <int, String>{
      for (final r in widget.testStatuses.values)
        if (!r.passed && r.failureLine != null && r.failureMessage != null)
          r.failureLine!: r.failureMessage!,
    };
    final inlineHeatMap = <int, QudsLineHeatEntry>{
      for (final h in widget.inlineHeatEntries) h.line: h,
    };

    final pausedDisplayLine = widget.pausedLine != null
        ? _foldManager.displayLineForOriginal(text, widget.pausedLine!)
        : null;
    final verifiedGhostDisplayMap = (lang == StudioEditorLanguage.quds &&
            !_wordWrap &&
            widget.inlineGhostValues.isNotEmpty)
        ? _buildVerifiedGhostLineMap(
            text,
            [
              for (final gv in widget.inlineGhostValues)
                if (_foldManager.displayLineForOriginal(text, gv.line) != null)
                  QudsInlineGhostValue(
                    line: _foldManager.displayLineForOriginal(text, gv.line)!,
                    label: gv.label,
                    formattedValue: gv.formattedValue,
                  ),
            ],
          )
        : const <int, String>{};
    final displayFailureMap = (lang == StudioEditorLanguage.quds && !_wordWrap)
        ? _remapOrigLineMapToDisplay(text, inlineFailureMap)
        : const <int, String>{};
    final displayHeatMap = (lang == StudioEditorLanguage.quds && !_wordWrap)
        ? _remapOrigLineMapToDisplay(text, inlineHeatMap)
        : const <int, QudsLineHeatEntry>{};
    final displayParamHints =
        (_showInlayHints && lang == StudioEditorLanguage.quds && !_wordWrap)
            ? _remapOrigLineMapToDisplay(text, widget.inlineParamHints)
            : const <int, QudsParamHint>{};

    final foldColWidth = isDesktop ? 16.0 : 22.0;
    final gutterWidth = (lang.supportsBreakpoints ? 48.0 : 32.0) +
        (foldColWidth - 13.0) +
        (hasColorOverlay ? 14.0 : 0.0) +
        ((hasCoverageOverlay || hasDiffOverlay) ? 5.0 : 0.0) +
        math.max(2, trueTotalLines.toString().length) * (fontSize * 0.65);
    final codeStyle = TextStyle(
      fontFamily: 'JetBrainsMono',
      fontFamilyFallback: const ['Cairo', 'IBMPlexSansArabic'],
      fontSize: fontSize,
      height: lineHeight,
      color: Color(palette.foreground),
    );
    final codeStrut = StrutStyle(
      fontFamily: 'JetBrainsMono',
      fontFamilyFallback: const ['Cairo', 'IBMPlexSansArabic'],
      fontSize: fontSize,
      height: lineHeight,
      forceStrutHeight: true,
    );
    final baseInputStyle = theme.useMaterial3
        ? (theme.textTheme.bodyLarge ?? const TextStyle())
        : (theme.textTheme.titleMedium ?? const TextStyle());
    final effectiveCodeStyle = baseInputStyle.merge(codeStyle);
    final charWidth = _measureCharWidth(effectiveCodeStyle, textScaler);
    final cachedInlays =
        (_showInlayHints && lang == StudioEditorLanguage.quds && !_wordWrap)
            ? _getInlayHints(text)
            : const <int, String>{};

    Widget buildEditorField(
      List<double> lineTops,
      List<double> lineHeights,
      double viewportHeight,
    ) {
      return Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: QudsEditorGuidesPainter(
                  text: text,
                  preSplitLines: sourceLines,
                  activeLine: _activeLine,
                  pausedLine: pausedDisplayLine,
                  rowHeight: rowHeight,
                  charWidth: charWidth,
                  horizontalPadding: 10.0,
                  activeLineColor: Color(palette.activeLineBackground)
                      .withValues(alpha: isDark ? 0.68 : 0.78),
                  pausedLineColor: Color(palette.pausedLineBackground),
                  indentGuideColor:
                      gutterFg.withValues(alpha: isDark ? 0.22 : 0.28),
                  activeIndentGuideColor:
                      Color(palette.colorFor(QudsTokenCategory.keyword))
                          .withValues(alpha: 0.48),
                  wordWrap: _wordWrap,
                  lineTops: lineTops,
                  lineHeights: lineHeights,
                  scrollController: _vScrollController,
                  viewportHeight: viewportHeight,
                  inlayHints: cachedInlays,
                  inlayHintColor: isDark
                      ? const Color(0xFF9CA3AF)
                      : const Color(0xFF64748B),
                  inlayHintBgColor: isDark
                      ? const Color(0x229CA3AF)
                      : const Color(0x1864748B),
                  inlineGhostValues: verifiedGhostDisplayMap,
                  inlineGhostColor: isDark
                      ? const Color(0x9E6EE7B7)
                      : const Color(0x9E047857),
                  inlineFailureMessages: displayFailureMap,
                  inlineHeatEntries: displayHeatMap,
                  inlineParamHints: displayParamHints,
                  lineMeasureStyle: effectiveCodeStyle,
                  lineWidthCache: _guidesLineWidthCache,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.tab): () =>
                    widget.onSmartTab(false),
                const SingleActivator(LogicalKeyboardKey.tab, shift: true):
                    () => widget.onSmartTab(true),
                const SingleActivator(LogicalKeyboardKey.bracketRight,
                    control: true): () => widget.onSmartTab(false),
                const SingleActivator(LogicalKeyboardKey.bracketRight,
                    meta: true): () => widget.onSmartTab(false),
                const SingleActivator(LogicalKeyboardKey.bracketLeft,
                    control: true): () => widget.onSmartTab(true),
                const SingleActivator(LogicalKeyboardKey.bracketLeft,
                    meta: true): () => widget.onSmartTab(true),
                const SingleActivator(LogicalKeyboardKey.arrowRight,
                    shift: true, alt: true): _expandSmartSelection,
                const SingleActivator(LogicalKeyboardKey.arrowLeft,
                    shift: true, alt: true): _shrinkSmartSelection,
                if (lang.supportsCommentToggle) ...{
                  const SingleActivator(LogicalKeyboardKey.slash,
                      control: true): widget.onToggleComment,
                  const SingleActivator(LogicalKeyboardKey.slash, meta: true):
                      widget.onToggleComment,
                },
                if (lang.supportsFormat)
                  const SingleActivator(LogicalKeyboardKey.keyF,
                      shift: true, alt: true): widget.onFormat,
                const SingleActivator(LogicalKeyboardKey.keyZ, alt: true):
                    _toggleWordWrap,
              },
              child: TextField(
                key: const Key('quds_code_textfield'),
                controller: widget.controller,
                focusNode: widget.focusNode,
                maxLines: null,
                scrollPhysics: const NeverScrollableScrollPhysics(),
                scrollPadding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                cursorColor: const Color(0xFFAEAFAD),
                cursorWidth: 2.0,
                inputFormatters: lang == StudioEditorLanguage.quds
                    ? [
                        QudsSmartEditFormatter(
                          widget.controller.engine,
                          foldManager: _foldManager,
                        ),
                      ]
                    : const [],
                style: codeStyle,
                strutStyle: codeStrut,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final minimapW = showMinimapNow ? 74.0 : 0.0;
    final rulerW = widget.showOverviewRuler ? 11.0 : 0.0;
    final fallbackViewportHeight = MediaQuery.sizeOf(context).height;
    final activeRowIdx =
        (_activeLine - 1).clamp(0, math.max(0, lineCount - 1)).toInt();
    final activeTop = (_wordWrap && activeRowIdx < _lastLineTops.length)
        ? _lastLineTops[activeRowIdx]
        : activeRowIdx * rowHeight;
    final activeRowH = (_wordWrap && activeRowIdx < _lastLineHeights.length)
        ? _lastLineHeights[activeRowIdx]
        : rowHeight;

    return Container(
      decoration: widget.vscodeStyle
          ? BoxDecoration(color: bg)
          : BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Color(palette.gutterForeground).withValues(alpha: 0.25),
              ),
            ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Compact adaptive editor action bar (shown in Studio or when showHeaderBar is true)
          if (showHeader)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: gutterBg,
                border: Border(
                  bottom: BorderSide(
                    color: gutterFg.withValues(alpha: 0.2),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(lang.icon, size: 16, color: lang.badgeColor),
                  if (MediaQuery.sizeOf(context).width >= 480) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        lang.title(isArabic),
                        style: TextStyle(
                          color: Color(palette.foreground),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  _StatusPill(
                    key: const Key('editor_language_badge'),
                    color: lang.badgeColor,
                    label: lang.badgeLabel,
                  ),
                  const SizedBox(width: 5),
                  if (analysis.hasErrors)
                    _StatusPill(
                      color: const Color(0xFFEF4444),
                      label: isArabic
                          ? '${analysis.diagnostics.length} خطأ'
                          : '${analysis.diagnostics.length} error(s)',
                    )
                  else
                    _StatusPill(
                      color: const Color(0xFF10B981),
                      label: isArabic ? 'سليم' : 'Valid',
                    ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Tooltip(
                              message: isArabic
                                  ? 'بحث واستبدال (Ctrl+F / Ctrl+H)'
                                  : 'Find & Replace (Ctrl+F / Ctrl+H)',
                              child: IconButton(
                                key: const Key('btn_open_find'),
                                onPressed: () => _openFind(replace: false),
                                icon: Icon(
                                  Icons.search_rounded,
                                  size: 16,
                                  color: _findOpen ? lang.badgeColor : gutterFg,
                                ),
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                    minWidth: 30, minHeight: 30),
                                padding: const EdgeInsets.all(4),
                              ),
                            ),
                            if (isDesktop)
                              Tooltip(
                                message: isArabic
                                    ? 'إظهار/إخفاء خريطة الكود (Minimap)'
                                    : 'Toggle Minimap',
                                child: IconButton(
                                  key: const Key('btn_toggle_minimap'),
                                  onPressed: _toggleMinimap,
                                  icon: Icon(
                                    Icons.map_outlined,
                                    size: 16,
                                    color: _showMinimap
                                        ? lang.badgeColor
                                        : gutterFg,
                                  ),
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                      minWidth: 30, minHeight: 30),
                                  padding: const EdgeInsets.all(4),
                                ),
                              ),
                            Tooltip(
                              message: isArabic
                                  ? (_wordWrap
                                      ? 'التفاف الأسطر مفعّل — اضغط للتمرير الأفقي (Alt+Z)'
                                      : 'تمرير أفقي مفعّل — اضغط لتفعيل التفاف الأسطر (Alt+Z)')
                                  : (_wordWrap
                                      ? 'Word Wrap ON — switch to Horizontal Scroll (Alt+Z)'
                                      : 'Horizontal Scroll ON — toggle Word Wrap (Alt+Z)'),
                              child: IconButton(
                                key: const Key('btn_toggle_wrap'),
                                onPressed: _toggleWordWrap,
                                icon: Icon(
                                  Icons.wrap_text_rounded,
                                  size: 16,
                                  color: _wordWrap ? lang.badgeColor : gutterFg,
                                ),
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  backgroundColor: _wordWrap
                                      ? lang.badgeColor.withValues(alpha: 0.16)
                                      : null,
                                ),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                    minWidth: 30, minHeight: 30),
                                padding: const EdgeInsets.all(4),
                              ),
                            ),
                            if (lang.supportsCommentToggle)
                              Tooltip(
                                message: isArabic
                                    ? 'تعليق/إلغاء تعليق السطر'
                                    : 'Toggle Comment',
                                child: IconButton(
                                  key: const Key('btn_toggle_comment'),
                                  onPressed: widget.onToggleComment,
                                  icon: Icon(Icons.comment_outlined,
                                      size: 16, color: gutterFg),
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                      minWidth: 30, minHeight: 30),
                                  padding: const EdgeInsets.all(4),
                                ),
                              ),
                            if (lang.supportsFormat)
                              Tooltip(
                                message: lang == StudioEditorLanguage.json
                                    ? (isArabic ? 'تنسيق JSON' : 'Format JSON')
                                    : (isArabic
                                        ? 'تنسيق الكود (quds format)'
                                        : 'Format Code'),
                                child: TextButton.icon(
                                  key: const Key('btn_format_code'),
                                  onPressed: widget.onFormat,
                                  icon: const Icon(Icons.auto_fix_high_rounded,
                                      size: 15),
                                  label: Text(
                                    isArabic ? 'تنسيق' : 'Format',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  style: TextButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Signature help bar when typing inside a Quds call (with active param highlight)
          if (lang == StudioEditorLanguage.quds && widget.signatureHelp != null)
            QudsRichSignatureBar(
              signatureHelp: widget.signatureHelp!,
              palette: palette,
            ),

          // Main LTR Code Canvas + Line Number / Diagnostic Gutter + Optional Minimap + Floating Overlays
          Expanded(
            child: RepaintBoundary(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Stack(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _vScrollController,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            // Placing LayoutBuilder inside the vertical SingleChildScrollView
                            // means its constraints are always (w=exactWidth, h=0..Infinity),
                            // so Android soft-keyboard height animations NEVER trigger
                            // widget rebuilds of TextField, gutter, or painters!
                            child: LayoutBuilder(
                              builder: (context, scrollConstraints) {
                                final editorAreaWidth = math.max(
                                  40.0,
                                  scrollConstraints.maxWidth - gutterWidth,
                                );
                                // TextField has Padding(horizontal: 10) -> 20.0; RenderEditable
                                // reserves _caretMargin = cursorWidth (2.0) + _kCaretGap (1.0) = 3.0.
                                final wrapTextMaxWidth =
                                    math.max(1.0, editorAreaWidth - 20.0 - 3.0);
                                final metrics = _computeDisplayLineMetrics(
                                  context: context,
                                  text: text,
                                  sourceLines: sourceLines,
                                  effectiveCodeStyle: effectiveCodeStyle,
                                  strutStyle: codeStrut,
                                  textScaler: textScaler,
                                  rowHeight: rowHeight,
                                  charWidth: charWidth,
                                  wordWrap: _wordWrap,
                                  wrapMaxWidth: wrapTextMaxWidth,
                                );
                                _lastLineTops = metrics.tops;
                                _lastLineHeights = metrics.heights;
                                final editorField = buildEditorField(
                                  metrics.tops,
                                  metrics.heights,
                                  fallbackViewportHeight,
                                );
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Line numbers, diagnostic indicator & clickable breakpoint gutter
                                    _QudsVirtualizedGutter(
                                      lineCount: lineCount,
                                      lineTops: metrics.tops,
                                      lineHeights: metrics.heights,
                                      totalHeight: metrics.totalHeight,
                                      viewportHeight: fallbackViewportHeight,
                                      scrollController: _vScrollController,
                                      width: gutterWidth,
                                      color: gutterBg,
                                      padding: const EdgeInsets.only(
                                          right: 6, left: 4),
                                      rowBuilder: (rowIdx) {
                                        final displayLine = rowIdx + 1;
                                        final origLine =
                                            origLineNumbers[rowIdx];
                                        final rowH = metrics.heights[rowIdx];
                                        final hiddenUnder =
                                            foldSnap.hiddenCounts[rowIdx];
                                        final hasRowError =
                                            errorLines.contains(origLine) ||
                                                (hiddenUnder > 0 &&
                                                    errorLines.any((e) =>
                                                        e > origLine &&
                                                        e <=
                                                            origLine +
                                                                hiddenUnder));
                                        final hasRowWarning = !hasRowError &&
                                            (warningLines.contains(origLine) ||
                                                (hiddenUnder > 0 &&
                                                    warningLines.any((w) =>
                                                        w > origLine &&
                                                        w <=
                                                            origLine +
                                                                hiddenUnder)));
                                        return GestureDetector(
                                          key: Key('gutter_line_$origLine'),
                                          behavior: HitTestBehavior.opaque,
                                          onTap: lang.supportsBreakpoints
                                              ? () => widget
                                                  .onToggleBreakpoint(origLine)
                                              : null,
                                          onSecondaryTap: lang
                                                      .supportsBreakpoints &&
                                                  widget.onConfigureBreakpoint !=
                                                      null
                                              ? () =>
                                                  widget.onConfigureBreakpoint!(
                                                      origLine)
                                              : null,
                                          onLongPress: lang
                                                      .supportsBreakpoints &&
                                                  widget.onConfigureBreakpoint !=
                                                      null
                                              ? () =>
                                                  widget.onConfigureBreakpoint!(
                                                      origLine)
                                              : null,
                                          child: Container(
                                            height: rowH,
                                            alignment: Alignment.topRight,
                                            decoration: BoxDecoration(
                                              color: lang.supportsBreakpoints &&
                                                      widget.pausedLine ==
                                                          origLine
                                                  ? Color(palette
                                                      .pausedLineBackground)
                                                  : (displayLine == _activeLine
                                                      ? Color(palette
                                                              .activeLineBackground)
                                                          .withValues(
                                                              alpha: 0.5)
                                                      : null),
                                              border: hasRowError
                                                  ? const Border(
                                                      left: BorderSide(
                                                        color:
                                                            Color(0xFFEF4444),
                                                        width: 2.5,
                                                      ),
                                                    )
                                                  : hasRowWarning
                                                      ? const Border(
                                                          left: BorderSide(
                                                            color: Color(
                                                                0xFFF59E0B),
                                                            width: 2.5,
                                                          ),
                                                        )
                                                      : null,
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisAlignment:
                                                  MainAxisAlignment.end,
                                              children: [
                                                if (lang.supportsBreakpoints)
                                                  SizedBox(
                                                    width: 15,
                                                    height: rowHeight,
                                                    child: Center(
                                                      child: (() {
                                                        final testStatus =
                                                            widget.testStatuses[
                                                                origLine];
                                                        final rawLine =
                                                            sourceLines[rowIdx];
                                                        final isTestDecl = testStatus !=
                                                                null ||
                                                            (widget.onRunSingleTest !=
                                                                    null &&
                                                                rawLine
                                                                    .trimLeft()
                                                                    .startsWith(
                                                                        'test '));
                                                        if (isTestDecl &&
                                                            widget.onRunSingleTest !=
                                                                null) {
                                                          final icon = testStatus ==
                                                                  null
                                                              ? Icons
                                                                  .play_circle_outline_rounded
                                                              : (testStatus
                                                                      .passed
                                                                  ? Icons
                                                                      .check_circle_rounded
                                                                  : Icons
                                                                      .cancel_rounded);
                                                          final color = testStatus ==
                                                                  null
                                                              ? const Color(
                                                                  0xFF34D399)
                                                              : (testStatus
                                                                      .passed
                                                                  ? const Color(
                                                                      0xFF10B981)
                                                                  : const Color(
                                                                      0xFFEF4444));
                                                          final tip = testStatus ==
                                                                  null
                                                              ? (isArabic
                                                                  ? 'تشغيل هذا الاختبار'
                                                                  : 'Run this test')
                                                              : (testStatus
                                                                      .passed
                                                                  ? (isArabic
                                                                      ? 'نجح (${testStatus.durationMs}ms) — اضغط لإعادة التشغيل'
                                                                      : 'Passed (${testStatus.durationMs}ms) — click to re-run')
                                                                  : (isArabic
                                                                      ? 'فشل: ${testStatus.failureMessage ?? ''} — اضغط لإعادة التشغيل'
                                                                      : 'Failed: ${testStatus.failureMessage ?? ''} — click to re-run'));
                                                          return GestureDetector(
                                                            key: Key(
                                                                'gutter_test_btn_$origLine'),
                                                            behavior:
                                                                HitTestBehavior
                                                                    .opaque,
                                                            onTap: () => widget
                                                                    .onRunSingleTest!(
                                                                origLine),
                                                            child: Tooltip(
                                                              message: tip,
                                                              child: Icon(
                                                                icon,
                                                                size: 13.5,
                                                                color: color,
                                                              ),
                                                            ),
                                                          );
                                                        }
                                                        final bpCfg = widget
                                                                .breakpointConfigs[
                                                            origLine];
                                                        if (bpCfg != null ||
                                                            widget.breakpoints
                                                                .contains(
                                                                    origLine)) {
                                                          final isLogpoint =
                                                              bpCfg?.logMessage !=
                                                                      null &&
                                                                  bpCfg!
                                                                      .logMessage!
                                                                      .isNotEmpty;
                                                          final isConditional = (bpCfg
                                                                          ?.condition !=
                                                                      null &&
                                                                  bpCfg!
                                                                      .condition!
                                                                      .isNotEmpty) ||
                                                              bpCfg?.hitCount !=
                                                                  null;
                                                          if (isLogpoint) {
                                                            return Tooltip(
                                                              message:
                                                                  'Logpoint: ${bpCfg.logMessage}',
                                                              child: Icon(
                                                                Icons
                                                                    .diamond_rounded,
                                                                key: Key(
                                                                    'bp_log_$origLine'),
                                                                size: 11.5,
                                                                color: const Color(
                                                                    0xFFF97316),
                                                              ),
                                                            );
                                                          }
                                                          if (isConditional) {
                                                            return Tooltip(
                                                              message: bpCfg
                                                                          ?.condition !=
                                                                      null
                                                                  ? 'Condition: ${bpCfg!.condition}'
                                                                  : 'Hit >= ${bpCfg?.hitCount}',
                                                              child: Container(
                                                                key: Key(
                                                                    'bp_cond_$origLine'),
                                                                width: 11.5,
                                                                height: 11.5,
                                                                alignment:
                                                                    Alignment
                                                                        .center,
                                                                decoration:
                                                                    const BoxDecoration(
                                                                  color: Color(
                                                                      0xFFEF4444),
                                                                  shape: BoxShape
                                                                      .circle,
                                                                ),
                                                                child:
                                                                    const Text(
                                                                  '?',
                                                                  style:
                                                                      TextStyle(
                                                                    color: Colors
                                                                        .white,
                                                                    fontSize: 8,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w900,
                                                                    height: 1.0,
                                                                  ),
                                                                ),
                                                              ),
                                                            );
                                                          }
                                                          return Container(
                                                            key: Key(
                                                                'bp_dot_$origLine'),
                                                            width: 8.5,
                                                            height: 8.5,
                                                            decoration:
                                                                BoxDecoration(
                                                              color: Color(palette
                                                                  .breakpointColor),
                                                              shape: BoxShape
                                                                  .circle,
                                                            ),
                                                          );
                                                        }
                                                        if (widget.pausedLine ==
                                                            origLine) {
                                                          return const Icon(
                                                            Icons
                                                                .play_arrow_rounded,
                                                            size: 13,
                                                            color: Color(
                                                                0xFFF59E0B),
                                                          );
                                                        }
                                                        if (widget
                                                            .bookmarkedLines
                                                            .contains(
                                                                origLine)) {
                                                          return const Icon(
                                                            Icons
                                                                .bookmark_rounded,
                                                            size: 11.5,
                                                            color: Color(
                                                                0xFF38BDF8),
                                                          );
                                                        }
                                                        return null;
                                                      })(),
                                                    ),
                                                  ),
                                                if (hasColorOverlay)
                                                  SizedBox(
                                                    width: 14,
                                                    height: rowHeight,
                                                    child: Center(
                                                      child: (() {
                                                        final cm = colorByLine[
                                                            displayLine];
                                                        if (cm == null) {
                                                          return null;
                                                        }
                                                        final swatchBox =
                                                            Container(
                                                          width: 10.5,
                                                          height: 10.5,
                                                          decoration:
                                                              BoxDecoration(
                                                            color:
                                                                Color(cm.argb),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        2.5),
                                                            border: Border.all(
                                                                color: Colors
                                                                    .white70,
                                                                width: 0.9),
                                                          ),
                                                        );
                                                        return GestureDetector(
                                                          key: Key(
                                                              'gutter_color_swatch_$origLine'),
                                                          behavior:
                                                              HitTestBehavior
                                                                  .opaque,
                                                          onTap: () => widget
                                                              .onTapColorSwatch
                                                              ?.call(cm),
                                                          child: isDesktop
                                                              ? Tooltip(
                                                                  message: isArabic
                                                                      ? 'تعديل اللون ${cm.rawText}'
                                                                      : 'Pick color ${cm.rawText}',
                                                                  child:
                                                                      swatchBox,
                                                                )
                                                              : swatchBox,
                                                        );
                                                      })(),
                                                    ),
                                                  ),
                                                Expanded(
                                                  child: SizedBox(
                                                    height: rowHeight,
                                                    child: Align(
                                                      alignment:
                                                          Alignment.centerRight,
                                                      child: Text(
                                                        '$origLine',
                                                        maxLines: 1,
                                                        softWrap: false,
                                                        overflow: TextOverflow
                                                            .visible,
                                                        textAlign:
                                                            TextAlign.right,
                                                        style: TextStyle(
                                                          fontFamily:
                                                              'JetBrainsMono',
                                                          fontFamilyFallback: const [
                                                            'IBMPlexSansArabic'
                                                          ],
                                                          fontSize: math.max(
                                                              10.0,
                                                              fontSize - 1.5),
                                                          fontWeight:
                                                              displayLine ==
                                                                      _activeLine
                                                                  ? FontWeight
                                                                      .w700
                                                                  : FontWeight
                                                                      .w400,
                                                          color: lang.supportsBreakpoints &&
                                                                  widget.pausedLine ==
                                                                      origLine
                                                              ? const Color(
                                                                  0xFFF59E0B)
                                                              : (displayLine ==
                                                                      _activeLine
                                                                  ? Color(palette
                                                                      .foreground)
                                                                  : gutterFg),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                SizedBox(
                                                  width: foldColWidth,
                                                  height: rowHeight,
                                                  child: (() {
                                                    final isFoldedHeader =
                                                        foldSnap.isFoldedHeader[
                                                            rowIdx];
                                                    final canFold =
                                                        foldStartLines
                                                            .contains(origLine);
                                                    if (!isFoldedHeader &&
                                                        !canFold) {
                                                      return const SizedBox
                                                          .shrink();
                                                    }
                                                    final chevron = Center(
                                                      child: Icon(
                                                        isFoldedHeader
                                                            ? Icons
                                                                .keyboard_arrow_right_rounded
                                                            : Icons
                                                                .keyboard_arrow_down_rounded,
                                                        size: isDesktop
                                                            ? 13.0
                                                            : 15.5,
                                                        color: isFoldedHeader
                                                            ? const Color(
                                                                0xFF38BDF8)
                                                            : gutterFg
                                                                .withValues(
                                                                    alpha:
                                                                        0.72),
                                                      ),
                                                    );
                                                    return GestureDetector(
                                                      key: Key(
                                                          'fold_toggle_$origLine'),
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onTap: () =>
                                                          _toggleFoldAtLine(
                                                              displayLine),
                                                      child: isDesktop
                                                          ? Tooltip(
                                                              message: isFoldedHeader
                                                                  ? (isArabic
                                                                      ? 'توسيع الكتلة'
                                                                      : 'Unfold Block')
                                                                  : (isArabic
                                                                      ? 'طي الكتلة'
                                                                      : 'Fold Block'),
                                                              child: chevron,
                                                            )
                                                          : chevron,
                                                    );
                                                  })(),
                                                ),
                                                if (hasCoverageOverlay)
                                                  Container(
                                                    key: widget.coveredLines
                                                            .contains(origLine)
                                                        ? Key(
                                                            'gutter_cov_hit_$origLine')
                                                        : (widget.uncoveredLines
                                                                .contains(
                                                                    origLine)
                                                            ? Key(
                                                                'gutter_cov_miss_$origLine')
                                                            : null),
                                                    width: 3.5,
                                                    height:
                                                        math.max(2.0, rowH - 2),
                                                    margin:
                                                        const EdgeInsets.only(
                                                            left: 1.5, top: 1),
                                                    decoration: BoxDecoration(
                                                      color: widget.coveredLines
                                                              .contains(
                                                                  origLine)
                                                          ? const Color(
                                                              0xFF10B981)
                                                          : (widget
                                                                  .uncoveredLines
                                                                  .contains(
                                                                      origLine)
                                                              ? const Color(
                                                                  0xD9EF4444)
                                                              : Colors
                                                                  .transparent),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              1.5),
                                                    ),
                                                  )
                                                else if (hasDiffOverlay)
                                                  (() {
                                                    final dh = diffHunkByLine[
                                                        origLine];
                                                    if (dh == null) {
                                                      return const SizedBox(
                                                          width: 5);
                                                    }
                                                    final dc =
                                                        switch (dh.kind) {
                                                      QudsDiffHunkKind.added =>
                                                        const Color(0xFF10B981),
                                                      QudsDiffHunkKind
                                                            .modified =>
                                                        const Color(0xFF38BDF8),
                                                      QudsDiffHunkKind
                                                            .deleted =>
                                                        const Color(0xFFEF4444),
                                                    };
                                                    final diffBar = Container(
                                                      width: 3.5,
                                                      height: math.max(
                                                          2.0, rowH - 2),
                                                      margin:
                                                          const EdgeInsets.only(
                                                              left: 1.5,
                                                              top: 1),
                                                      decoration: BoxDecoration(
                                                        color: dc,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(1.5),
                                                      ),
                                                    );
                                                    return GestureDetector(
                                                      key: Key(
                                                          'gutter_diff_hunk_$origLine'),
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onTap: () => widget
                                                          .onTapDiffHunk
                                                          ?.call(dh),
                                                      child: isDesktop
                                                          ? Tooltip(
                                                              message: isArabic
                                                                  ? 'عرض فرق التعديل أو التراجع عن الفقرة'
                                                                  : 'Inspect Diff Hunk / Revert',
                                                              child: diffBar,
                                                            )
                                                          : diffBar,
                                                    );
                                                  })(),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),

                                    // Syntax-highlighted editable text surface
                                    Expanded(
                                      child: _wordWrap
                                          ? editorField
                                          : SingleChildScrollView(
                                              key: const Key(
                                                  'studio_editor_hscroll'),
                                              controller: _hScrollController,
                                              scrollDirection: Axis.horizontal,
                                              child: SizedBox(
                                                width: _measureCanvasWidth(
                                                  text,
                                                  sourceLines,
                                                  effectiveCodeStyle,
                                                  editorAreaWidth,
                                                  textScaler,
                                                ),
                                                child: editorField,
                                              ),
                                            ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                        if (showMinimapNow)
                          LayoutBuilder(
                            builder: (context, minimapBox) => QudsEditorMinimap(
                              text: text,
                              palette: palette,
                              activeLine: _activeLine,
                              breakpoints: _remapOrigLineSetToDisplay(
                                  text, widget.breakpoints),
                              errorLines:
                                  _remapOrigLineSetToDisplay(text, errorLines),
                              warningLines: _remapOrigLineSetToDisplay(
                                  text, warningLines),
                              findMatchLines: findMatchDisplayLines,
                              scrollController: _vScrollController,
                              rowHeight: rowHeight,
                              viewportHeight: minimapBox.maxHeight,
                            ),
                          ),
                        if (widget.showOverviewRuler)
                          QudsOverviewRuler(
                            totalLines: trueTotalLines,
                            activeLine: activeOrigLine,
                            errorLines: errorLines,
                            warningLines: warningLines,
                            findMatchLines: findMatchOrigLines,
                            bookmarkLines: widget.bookmarkedLines,
                            modifiedLines: widget.modifiedLines,
                            isDark: isDark,
                            onJumpToLine: (targetLine) =>
                                _jumpToLine(targetLine),
                          ),
                      ],
                    ),

                    // Feature #1: Sticky Scroll overlay pinned inside Stack so
                    // appearing/disappearing NEVER alters scroll viewport height
                    // (eliminates scroll oscillation loops) and updates via
                    // AnimatedBuilder with zero full-editor rebuilds.
                    // On compact mobile viewports (e.g. while keyboard is up),
                    // auto-hide Sticky Scroll so it never swallows visible code.
                    if (allStickyScopes.isNotEmpty)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: minimapW + rulerW,
                        child: QudsKeyboardVisibilityBuilder(
                          builder: (context, keyboardOpen) {
                            if (!isDesktop && keyboardOpen) {
                              return const SizedBox.shrink();
                            }
                            return AnimatedBuilder(
                              animation: _vScrollController,
                              builder: (context, _) {
                                if (origLineNumbers.isEmpty ||
                                    lineCount <= 0 ||
                                    rowHeight <= 0) {
                                  return const SizedBox.shrink();
                                }
                                if (!isDesktop &&
                                    _vScrollController.hasClients &&
                                    _vScrollController.positions.length == 1 &&
                                    _vScrollController
                                        .position.hasViewportDimension &&
                                    _vScrollController
                                            .position.viewportDimension <
                                        150.0) {
                                  return const SizedBox.shrink();
                                }
                                final scrollY =
                                    _safeScrollOffset(_vScrollController);
                                final topDispLine =
                                    ((scrollY / rowHeight).floor() + 1)
                                        .clamp(1, lineCount);
                                final topOrigLine = origLineNumbers[
                                    (topDispLine - 1).clamp(
                                        0,
                                        math.max(
                                            0, origLineNumbers.length - 1))];
                                final visibleScopes = filterStickyScrollScopes(
                                  allStickyScopes,
                                  topOrigLine,
                                );
                                if (visibleScopes.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                return QudsStickyScrollBar(
                                  scopes: visibleScopes,
                                  isDark: isDark,
                                  onJumpToLine: (ln) => _jumpToLine(ln),
                                );
                              },
                            );
                          },
                        ),
                      ),

                    // Floating VS Code Lightbulb (Ctrl+.) button aligned to active line
                    // Tracks scroll via AnimatedBuilder with zero editor rebuilds.
                    if (widget.vscodeStyle && lang == StudioEditorLanguage.quds)
                      (() {
                        final hasDiagOrFix = analysis.diagnostics
                                .any((d) => d.quickFixes.isNotEmpty) ||
                            errorLines.contains(activeOrigLine) ||
                            warningLines.contains(activeOrigLine);
                        return Positioned(
                          left: gutterWidth + 2,
                          top: 0,
                          bottom: 0,
                          width: 18,
                          child: AnimatedBuilder(
                            animation: _vScrollController,
                            builder: (context, child) {
                              final scrollY =
                                  _safeScrollOffset(_vScrollController);
                              final vpH = (_vScrollController.hasClients &&
                                      _vScrollController.positions.length ==
                                          1 &&
                                      _vScrollController
                                          .position.hasViewportDimension)
                                  ? _vScrollController
                                      .position.viewportDimension
                                  : fallbackViewportHeight;
                              final bulbTop = 10.0 + activeTop - scrollY;
                              if (bulbTop < 0 || bulbTop > vpH - 24) {
                                return const SizedBox.shrink();
                              }
                              return Stack(
                                children: [
                                  Positioned(
                                    left: 0,
                                    top: bulbTop + (rowHeight - 18) * 0.5,
                                    child: child!,
                                  ),
                                ],
                              );
                            },
                            child: Tooltip(
                              message: isArabic
                                  ? 'إجراءات سريعة (Ctrl+.)'
                                  : 'Quick Actions (Ctrl+.)',
                              child: InkWell(
                                key: const Key('editor_lightbulb_btn'),
                                onTap: _toggleQuickActions,
                                borderRadius: BorderRadius.circular(4),
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: hasDiagOrFix
                                        ? const Color(0xFFFACC15)
                                            .withValues(alpha: 0.18)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Icon(
                                    Icons.lightbulb_outline_rounded,
                                    size: 13.5,
                                    color: hasDiagOrFix
                                        ? const Color(0xFFFACC15)
                                        : gutterFg.withValues(alpha: 0.45),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      })(),

                    // Floating VS Code Quick Actions Menu (Ctrl+.)
                    if (_quickActionsOpen)
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder: (context, canvasConstraints) => Stack(
                            children: [
                              Positioned(
                                left: (gutterWidth + 22)
                                    .clamp(
                                      12.0,
                                      math.max(12.0,
                                          canvasConstraints.maxWidth - 296),
                                    )
                                    .toDouble(),
                                top: (() {
                                  final scrollY =
                                      _safeScrollOffset(_vScrollController);
                                  final raw =
                                      10.0 + activeTop + activeRowH - scrollY;
                                  return raw
                                      .clamp(
                                        8.0,
                                        math.max(8.0,
                                            canvasConstraints.maxHeight - 190),
                                      )
                                      .toDouble();
                                })(),
                                child: QudsQuickActionsMenu(
                                  quickFixes: [
                                    for (final d in analysis.diagnostics)
                                      if (d.line == activeOrigLine)
                                        ...d.quickFixes,
                                    for (final d in analysis.diagnostics)
                                      if (d.line != activeOrigLine)
                                        ...d.quickFixes,
                                  ],
                                  isDark: isDark,
                                  isArabic: isArabic,
                                  onApplyQuickFix: widget.onApplyQuickFix,
                                  onRenameSymbol: widget.onRenameSymbol != null
                                      ? _triggerRenameSymbol
                                      : null,
                                  onExtractFunction: () {
                                    final sel = widget.controller.selection;
                                    if (sel.isValid && !sel.isCollapsed) {
                                      if (_foldManager.hasFolds) _unfoldAll();
                                      final curText = widget.controller.text;
                                      final curSel =
                                          widget.controller.selection;
                                      if (!curSel.isValid ||
                                          curSel.isCollapsed) {
                                        return;
                                      }
                                      final next = qudsExtractFunction(
                                        curText,
                                        curSel.start.clamp(0, curText.length),
                                        curSel.end.clamp(0, curText.length),
                                      );
                                      widget.controller.value =
                                          TextEditingValue(
                                        text: next,
                                        selection: TextSelection.collapsed(
                                            offset: curSel.start
                                                .clamp(0, next.length)),
                                      );
                                    }
                                  },
                                  onExtractVariable: () {
                                    final sel = widget.controller.selection;
                                    if (sel.isValid && !sel.isCollapsed) {
                                      if (_foldManager.hasFolds) _unfoldAll();
                                      final curText = widget.controller.text;
                                      final curSel =
                                          widget.controller.selection;
                                      if (!curSel.isValid ||
                                          curSel.isCollapsed) {
                                        return;
                                      }
                                      final next = qudsExtractVariable(
                                        curText,
                                        curSel.start.clamp(0, curText.length),
                                        curSel.end.clamp(0, curText.length),
                                      );
                                      widget.controller.value =
                                          TextEditingValue(
                                        text: next,
                                        selection: TextSelection.collapsed(
                                            offset: curSel.start
                                                .clamp(0, next.length)),
                                      );
                                    }
                                  },
                                  onOrganizeImports: () {
                                    if (_foldManager.hasFolds) _unfoldAll();
                                    final next = qudsOrganizeImports(
                                        widget.controller.text);
                                    widget.controller.value = TextEditingValue(
                                      text: next,
                                      selection: TextSelection.collapsed(
                                          offset: 0.clamp(0, next.length)),
                                    );
                                  },
                                  onFormat: widget.onFormat,
                                  onToggleComment: widget.onToggleComment,
                                  onClose: () =>
                                      setState(() => _quickActionsOpen = false),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Floating VS Code Ctrl+D Multi-Occurrence Batch Edit bar
                    if (_multiSelectedCount > 0)
                      Positioned(
                        top: _findOpen ? (_showReplace ? 84 : 50) : 8,
                        right: showMinimapNow ? 84 : 12,
                        child: QudsMultiOccurrenceBar(
                          word: _multiWord,
                          selectedCount: _multiSelectedCount,
                          totalCount: _multiAllOccurrences.length,
                          editController: _multiEditCtrl,
                          isDark: isDark,
                          isArabic: isArabic,
                          onAddNext: _selectNextOccurrence,
                          onApplyAll: _applyMultiOccurrenceEdit,
                          onClose: () => setState(
                              () => _clearMultiSelectionState(notify: true)),
                        ),
                      ),

                    // Floating VS Code Find & Replace Bar (top-right)
                    if (_findOpen)
                      Positioned(
                        top: 8,
                        right: showMinimapNow ? 84 : 12,
                        child: QudsEditorFindBar(
                          findController: _findCtrl,
                          replaceController: _replaceCtrl,
                          findFocusNode: _findFocusNode,
                          showReplace: _showReplace,
                          caseSensitive: _caseSensitive,
                          useRegex: _useRegex,
                          matchCount: _findMatches.length,
                          activeMatchIndex: _activeFindIndex,
                          isDark: isDark,
                          isArabic: isArabic,
                          onToggleReplace: () =>
                              setState(() => _showReplace = !_showReplace),
                          onToggleCase: () {
                            setState(() => _caseSensitive = !_caseSensitive);
                            _recomputeFindMatches();
                          },
                          onToggleRegex: () {
                            setState(() => _useRegex = !_useRegex);
                            _recomputeFindMatches();
                          },
                          onNext: () => _navigateFindMatch(1),
                          onPrev: () => _navigateFindMatch(-1),
                          onReplaceOne: _replaceOneMatch,
                          onReplaceAll: _replaceAllMatches,
                          onClose: _closeFind,
                        ),
                      ),

                    // Floating VS Code Hover Documentation Card (Ctrl+K)
                    if (_hoverInfo != null)
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder: (context, canvasConstraints) => Stack(
                            children: [
                              Positioned(
                                left: (gutterWidth + 16).clamp(
                                    12.0,
                                    math.max(12.0,
                                        canvasConstraints.maxWidth - 390)),
                                top: 12,
                                child: QudsEditorHoverCard(
                                  info: _hoverInfo!,
                                  isDark: isDark,
                                  isArabic: isArabic,
                                  onClose: () =>
                                      setState(() => _hoverInfo = null),
                                  onGoToDefinition:
                                      widget.onGoToDefinition != null
                                          ? _triggerGoToDefinition
                                          : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Floating Desktop IntelliSense Autocomplete Popup
                    if (_isDesktopPopupVisible)
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder: (context, canvasConstraints) {
                            final popupEditorAreaWidth = math.max(
                              40.0,
                              canvasConstraints.maxWidth -
                                  minimapW -
                                  rulerW -
                                  gutterWidth,
                            );
                            final popupWrapMaxWidth = math.max(
                              1.0,
                              popupEditorAreaWidth - 20.0 - 3.0,
                            );
                            return Stack(
                              children: [
                                _buildDesktopCompletionPopup(
                                  constraints: canvasConstraints,
                                  gutterWidth: gutterWidth,
                                  rowHeight: rowHeight,
                                  wrapMaxWidth: popupWrapMaxWidth,
                                  effectiveCodeStyle: effectiveCodeStyle,
                                  codeStrut: codeStrut,
                                  textScaler: textScaler,
                                  palette: palette,
                                ),
                              ],
                            );
                          },
                        ),
                      ),

                    // Compact floating Diagnostics Notification Badge fallback
                    // when quick-keys bar is hidden.
                    if (useCompactDiagnostics &&
                        !showQuickKeysBar &&
                        analysis.diagnostics.isNotEmpty)
                      Positioned(
                        right: minimapW + rulerW + 10,
                        bottom: 10,
                        child: _buildDiagnosticsBadgeButton(
                          analysis: analysis,
                          palette: palette,
                          isDark: isDark,
                          isArabic: isArabic,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Live docked Diagnostics & Quick Fix panel (compact/mobile mode):
          // sits directly below the Expanded code canvas so tapping any diagnostic
          // scrolls the target line visibly ABOVE this panel, and tapping Quick Fix
          // keeps the panel open while refreshing diagnostics live without any
          // modal route / Android IME focus deadlock.
          if (useCompactDiagnostics && _diagnosticsPanelOpen)
            _buildDiagnosticsDrawerPanel(
              analysis: analysis,
              palette: palette,
              isDark: isDark,
              isArabic: isArabic,
            ),

          // Inline Live Value Scrubber / Color Swatch Bar (when cursor rests on a number or #hex color)
          // Hidden on mobile while the soft keyboard is open so typing digits never jumps editor height.
          QudsKeyboardVisibilityBuilder(
            builder: (context, keyboardOpen) {
              if (!isDesktop && keyboardOpen) {
                return const SizedBox.shrink();
              }
              return ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.controller,
                builder: (context, val, _) {
                  final sel = val.selection;
                  if (!sel.isValid || sel.baseOffset < 0) {
                    return const SizedBox.shrink();
                  }
                  final tok =
                      QudsInlineToken.detectAt(val.text, sel.baseOffset);
                  if (tok == null) return const SizedBox.shrink();
                  return QudsInlineValueBar(
                    token: tok,
                    isDark: Theme.of(context).brightness == Brightness.dark,
                    isArabic: isArabic,
                    onReplaceLiteral: (start, end, replacement) {
                      final curText = widget.controller.text;
                      if (start < 0 || end > curText.length || start > end) {
                        return;
                      }
                      final updated =
                          curText.replaceRange(start, end, replacement);
                      widget.controller.value = TextEditingValue(
                        text: updated,
                        selection: TextSelection.collapsed(
                          offset: start + replacement.length,
                        ),
                      );
                      widget.onInlineValueEdited?.call();
                    },
                  );
                },
              );
            },
          ),

          // Adaptive Quick-Keys & Indent Bar (shown on mobile phones or Studio mode),
          // with compact Diagnostics & Quick Fix Notification Badge pinned on the end
          // so it takes ZERO extra vertical space.
          if (showQuickKeysBar)
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: gutterBg,
                border: Border(
                  top: BorderSide(color: gutterFg.withValues(alpha: 0.2)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: _buildQuickKeys(lang, palette, isArabic),
                      ),
                    ),
                  ),
                  if (useCompactDiagnostics &&
                      analysis.diagnostics.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    _buildDiagnosticsBadgeButton(
                      analysis: analysis,
                      palette: palette,
                      isDark: isDark,
                      isArabic: isArabic,
                    ),
                  ],
                ],
              ),
            ),

          // Context-aware Autocomplete suggestion strip (Mobile compact chips; Desktop uses cursor-anchored dropdown above)
          if (!isDesktop && widget.completions.isNotEmpty)
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: gutterBg,
                border: Border(
                  top: BorderSide(color: gutterFg.withValues(alpha: 0.2)),
                ),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.completions.length.clamp(0, 10),
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final item = widget.completions[index];
                    return ActionChip(
                      key: Key('completion_${item.label}'),
                      label: Text(
                        item.label,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontFamilyFallback: const [
                            'Cairo',
                            'IBMPlexSansArabic'
                          ],
                          fontSize: 11.5,
                          color: Color(palette.foreground),
                        ),
                      ),
                      tooltip: item.detail ?? item.documentation ?? item.label,
                      backgroundColor: Color(palette.activeLineBackground),
                      side: BorderSide(
                        color: gutterFg.withValues(alpha: 0.25),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => widget.onApplyCompletion(item),
                    );
                  },
                ),
              ),
            ),

          // Live Diagnostics + One-Click Quick Fix strip (Desktop / expanded mode;
          // mobile uses the compact Notification Badge button above to save height)
          if (!useCompactDiagnostics && analysis.diagnostics.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                border: const Border(
                  top: BorderSide(color: Color(0x55EF4444)),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 16, color: Color(0xFFEF4444)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'L${analysis.diagnostics.first.line}: '
                      '${analysis.diagnostics.first.code} — '
                      '${QudsEditorEngine.explainDiagnostic(analysis.diagnostics.first, isArabic: isArabic)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(palette.foreground),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (analysis.diagnostics.first.quickFixes.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      key: const Key('btn_quick_fix'),
                      onPressed: () => widget.onApplyQuickFix(
                        analysis.diagnostics.first.quickFixes.first,
                      ),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                      ),
                      child: Text(
                        isArabic ? '⚡ إصلاح سريع' : '⚡ Quick Fix',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDiagnosticsBadgeButton({
    required QudsEditorAnalysis analysis,
    required QudsEditorThemePalette palette,
    required bool isDark,
    required bool isArabic,
  }) {
    final diags = analysis.diagnostics;
    final errCount =
        diags.where((d) => d.severity == QudsDiagnosticSeverity.error).length;
    final hasErrors = errCount > 0;
    final hasQuickFix = diags.any((d) => d.quickFixes.isNotEmpty);
    final accent =
        hasErrors ? const Color(0xFFEF4444) : const Color(0xFFF59E0B);
    final fg = hasErrors
        ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C))
        : (isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309));

    return Tooltip(
      message: isArabic
          ? 'التشخيصات والإصلاح السريع (${diags.length})'
          : 'Diagnostics & Quick Fixes (${diags.length})',
      child: Material(
        color: accent.withValues(
          alpha: _diagnosticsPanelOpen
              ? (isDark ? 0.34 : 0.24)
              : (isDark ? 0.22 : 0.16),
        ),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: const Key('btn_diagnostics_badge'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => _toggleDiagnosticsPanel(analysis),
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: accent.withValues(
                  alpha: _diagnosticsPanelOpen ? 0.92 : 0.55,
                ),
                width: _diagnosticsPanelOpen ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hasErrors
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_outlined,
                  size: 14.5,
                  color: accent,
                ),
                const SizedBox(width: 4),
                Text(
                  '${diags.length}',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                    height: 1.0,
                  ),
                ),
                if (hasQuickFix) ...[
                  const SizedBox(width: 2.5),
                  const Icon(
                    Icons.bolt_rounded,
                    size: 13.5,
                    color: Color(0xFF34D399),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _diagnosticKey(QudsEditorDiagnostic d) =>
      '${d.line}:${d.column}:${d.code}:${d.startOffset}';

  void _toggleDiagnosticsPanel(QudsEditorAnalysis analysis) {
    if (!mounted) return;
    final opening = !_diagnosticsPanelOpen;
    if (opening && !_isDesktopLayout && widget.focusNode.hasFocus) {
      widget.focusNode.unfocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    }
    setState(() {
      _diagnosticsPanelOpen = opening;
      if (opening && analysis.diagnostics.isNotEmpty) {
        _selectedDiagnosticKey = _diagnosticKey(analysis.diagnostics.first);
      } else if (!opening) {
        _selectedDiagnosticKey = null;
      }
    });
    if (opening && analysis.diagnostics.isNotEmpty) {
      final first = analysis.diagnostics.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _diagnosticsPanelOpen) {
          _jumpToLine(first.line, column: first.column, requestFocus: false);
        }
      });
    }
  }

  Widget _buildDiagnosticsDrawerPanel({
    required QudsEditorAnalysis analysis,
    required QudsEditorThemePalette palette,
    required bool isDark,
    required bool isArabic,
  }) {
    final diags = analysis.diagnostics;
    final errCount =
        diags.where((d) => d.severity == QudsDiagnosticSeverity.error).length;
    final warnCount = diags.length - errCount;
    final panelBg = isDark ? const Color(0xFF101724) : const Color(0xFFFFFFFF);
    final cardBg = isDark ? const Color(0xFF172033) : const Color(0xFFF8FAFC);
    final selectedCardBg =
        isDark ? const Color(0xFF1E2B44) : const Color(0xFFEFF6FF);
    final borderCol =
        isDark ? const Color(0xFF283548) : const Color(0xFFE2E8F0);
    final fg = Color(palette.foreground);
    final muted = Color(palette.gutterForeground);
    final firstFixableIdx = diags.indexWhere((d) => d.quickFixes.isNotEmpty);
    final screenH = MediaQuery.sizeOf(context).height;
    final normalMaxH = math.min(244.0, math.max(148.0, screenH * 0.30));

    return QudsKeyboardVisibilityBuilder(
      builder: (context, keyboardOpen) {
        final maxH = (!_isDesktopLayout && keyboardOpen) ? 116.0 : normalMaxH;
        return Directionality(
          textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Container(
            key: const Key('diagnostics_quick_fix_sheet'),
            constraints: BoxConstraints(maxHeight: maxH),
            decoration: BoxDecoration(
              color: panelBg,
              border: Border(top: BorderSide(color: borderCol, width: 1.2)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  child: Row(
                    children: [
                      Icon(
                        diags.isEmpty
                            ? Icons.check_circle_rounded
                            : (errCount > 0
                                ? Icons.error_outline_rounded
                                : Icons.warning_amber_rounded),
                        size: 16.5,
                        color: diags.isEmpty
                            ? const Color(0xFF10B981)
                            : (errCount > 0
                                ? const Color(0xFFEF4444)
                                : const Color(0xFFF59E0B)),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          isArabic
                              ? 'التشخيصات والإصلاح السريع'
                              : 'Diagnostics & Quick Fixes',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (errCount > 0) ...[
                        _StatusPill(
                          color: const Color(0xFFEF4444),
                          label: '$errCount ${isArabic ? 'خطأ' : 'err'}',
                        ),
                        const SizedBox(width: 5),
                      ],
                      if (warnCount > 0) ...[
                        _StatusPill(
                          color: const Color(0xFFF59E0B),
                          label: '$warnCount ${isArabic ? 'تحذير' : 'warn'}',
                        ),
                        const SizedBox(width: 5),
                      ],
                      if (diags.isEmpty) ...[
                        _StatusPill(
                          color: const Color(0xFF10B981),
                          label: isArabic ? 'سليم ✓' : 'Clean ✓',
                        ),
                        const SizedBox(width: 5),
                      ],
                      IconButton(
                        key: const Key('btn_close_diagnostics_panel'),
                        onPressed: () => setState(() {
                          _diagnosticsPanelOpen = false;
                          _selectedDiagnosticKey = null;
                        }),
                        icon: Icon(Icons.close_rounded, size: 17, color: muted),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints:
                            const BoxConstraints(minWidth: 26, minHeight: 26),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: borderCol),
                if (diags.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.verified_rounded,
                          size: 18,
                          color: Color(0xFF10B981),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isArabic
                                ? 'تم إصلاح جميع الملاحظات — الكود سليم تماماً'
                                : 'All issues resolved — code is clean',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFF6EE7B7)
                                  : const Color(0xFF047857),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      itemCount: diags.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 7),
                      itemBuilder: (ctx, idx) {
                        final d = diags[idx];
                        final dKey = _diagnosticKey(d);
                        final isSelected = _selectedDiagnosticKey == dKey;
                        final isErr =
                            d.severity == QudsDiagnosticSeverity.error;
                        final col = isErr
                            ? const Color(0xFFEF4444)
                            : const Color(0xFFF59E0B);
                        final explanation = QudsEditorEngine.explainDiagnostic(
                          d,
                          isArabic: isArabic,
                        );
                        final fixAccent = isDark
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFF047857);
                        return Material(
                          color: isSelected ? selectedCardBg : cardBg,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            key: Key('diag_item_$idx'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setState(() {
                                _selectedDiagnosticKey = dKey;
                              });
                              _jumpToLine(
                                d.line,
                                column: d.column,
                                requestFocus: false,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSelected
                                      ? col.withValues(alpha: 0.85)
                                      : col.withValues(alpha: 0.30),
                                  width: isSelected ? 1.4 : 1.0,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        isErr
                                            ? Icons.error_rounded
                                            : Icons.warning_amber_rounded,
                                        size: 14.5,
                                        color: col,
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: col.withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          'L${d.line} · ${d.code}',
                                          textDirection: TextDirection.ltr,
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: 10.6,
                                            fontWeight: FontWeight.w800,
                                            color: col,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      Icon(
                                        Icons.north_rounded,
                                        size: 12,
                                        color: isSelected ? col : muted,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        isArabic
                                            ? 'عرض في الكود'
                                            : 'Scroll above',
                                        style: TextStyle(
                                          fontSize: 10.2,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: isSelected ? col : muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    explanation,
                                    style: TextStyle(
                                      fontSize: 11.6,
                                      color: fg,
                                      height: 1.34,
                                    ),
                                  ),
                                  if (d.quickFixes.isNotEmpty) ...[
                                    const SizedBox(height: 7),
                                    Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: OutlinedButton.icon(
                                        key: idx == firstFixableIdx
                                            ? const Key('btn_quick_fix')
                                            : Key('btn_quick_fix_$idx'),
                                        onPressed: () {
                                          final fix = d.quickFixes.first;
                                          final fixLine = d.line;
                                          final fixCol = d.column;
                                          widget.onApplyQuickFix(fix);
                                          WidgetsBinding.instance
                                              .addPostFrameCallback((_) {
                                            if (mounted) {
                                              _jumpToLine(
                                                fixLine,
                                                column: fixCol,
                                                requestFocus: false,
                                              );
                                            }
                                          });
                                        },
                                        icon: Icon(
                                          Icons.bolt_rounded,
                                          size: 14.5,
                                          color: fixAccent,
                                        ),
                                        label: Text(
                                          isArabic ? 'إصلاح سريع' : 'Quick Fix',
                                          style: TextStyle(
                                            fontSize: 11.2,
                                            fontWeight: FontWeight.w800,
                                            color: fixAccent,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFF10B981)
                                                  .withValues(
                                            alpha: isDark ? 0.20 : 0.12,
                                          ),
                                          side: BorderSide(
                                            color: const Color(0xFF10B981)
                                                .withValues(alpha: 0.55),
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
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
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildQuickKeys(
    StudioEditorLanguage lang,
    QudsEditorThemePalette palette,
    bool isArabic,
  ) {
    final base = <Widget>[
      _StudioQuickKey(
        key: const Key('studio_btn_indent'),
        label: '⇥ Tab',
        tooltip:
            isArabic ? 'مسافة بادئة (Tab / Ctrl+])' : 'Indent (Tab / Ctrl+])',
        highlighted: true,
        palette: palette,
        onPressed: () => widget.onSmartTab(false),
      ),
      const SizedBox(width: 6),
      _StudioQuickKey(
        key: const Key('studio_btn_outdent'),
        label: '⇤',
        tooltip: isArabic
            ? 'تقليص المسافة (Shift+Tab / Ctrl+[)'
            : 'Outdent (Shift+Tab / Ctrl+[)',
        highlighted: true,
        palette: palette,
        onPressed: () => widget.onSmartTab(true),
      ),
    ];

    void addKey(String label, String token,
        {int cursorBack = 0, String? tooltip, VoidCallback? onPressed}) {
      base.add(const SizedBox(width: 6));
      base.add(_StudioQuickKey(
        label: label,
        tooltip: tooltip,
        palette: palette,
        onPressed:
            onPressed ?? () => _insertToken(token, cursorBack: cursorBack),
      ));
    }

    switch (lang) {
      case StudioEditorLanguage.json:
        addKey('{}', '{}', cursorBack: 1);
        addKey('[]', '[]', cursorBack: 1);
        addKey('""', '""', cursorBack: 1);
        addKey(':', ': ');
        addKey(',', ',');
        addKey('true', 'true');
        addKey('false', 'false');
        addKey('null', 'null');
      case StudioEditorLanguage.qhtml:
        addKey('<>', '<>', cursorBack: 1);
        addKey('{{}}', '{{  }}', cursorBack: 3);
        addKey('{%%}', '{%  %}', cursorBack: 3);
        addKey('""', '""', cursorBack: 1);
        addKey('=', '=');
        addKey('/', '/');
        addKey('---', '---\n');
      case StudioEditorLanguage.html:
        addKey('<>', '<>', cursorBack: 1);
        addKey('</>', '</>', cursorBack: 1);
        addKey('class=""', 'class=""', cursorBack: 1);
        addKey('id=""', 'id=""', cursorBack: 1);
        addKey('href=""', 'href=""', cursorBack: 1);
        addKey('q-get=""', 'q-get=""', cursorBack: 1);
      case StudioEditorLanguage.css:
        addKey('{}', '{}', cursorBack: 1);
        addKey(':', ': ');
        addKey(';', ';');
        addKey('()', '()', cursorBack: 1);
        addKey('""', '""', cursorBack: 1);
        addKey('#', '#');
        addKey('.', '.');
        addKey('px', 'px');
      case StudioEditorLanguage.javascript:
        addKey('const ', 'const ');
        addKey('() => {}', '() => {}', cursorBack: 1);
        addKey('await ', 'await ');
        addKey('()', '()', cursorBack: 1);
        addKey('{}', '{}', cursorBack: 1);
        addKey('[]', '[]', cursorBack: 1);
        addKey('===', ' === ');
      case StudioEditorLanguage.sql:
        addKey('SELECT ', 'SELECT ');
        addKey('FROM ', 'FROM ');
        addKey('WHERE ', 'WHERE ');
        addKey('()', '()', cursorBack: 1);
        addKey(';', ';');
      case StudioEditorLanguage.dart:
        addKey('final ', 'final ');
        addKey('const ', 'const ');
        addKey('=>', ' => ');
        addKey('()', '()', cursorBack: 1);
        addKey('{}', '{}', cursorBack: 1);
        addKey(';', ';');
      case StudioEditorLanguage.yaml:
      case StudioEditorLanguage.env:
        addKey(':', ': ');
        addKey('=', '=');
        addKey('""', '""', cursorBack: 1);
        addKey('[]', '[]', cursorBack: 1);
        addKey(
          '#',
          '#',
          tooltip: isArabic
              ? 'تعليق/إلغاء تعليق (Ctrl+/)'
              : 'Toggle Comment (Ctrl+/)',
          onPressed: widget.onToggleComment,
        );
      case StudioEditorLanguage.markdown:
        addKey('# ', '# ');
        addKey('## ', '## ');
        addKey('**', '****', cursorBack: 2);
        addKey('`', '``', cursorBack: 1);
        addKey('[]()', '[]()', cursorBack: 3);
      case StudioEditorLanguage.csv:
      case StudioEditorLanguage.plain:
        addKey(',', ',');
        addKey('""', '""', cursorBack: 1);
        addKey(':', ':');
      case StudioEditorLanguage.quds:
        addKey(':', ':');
        addKey('()', '()', cursorBack: 1);
        addKey('[]', '[]', cursorBack: 1);
        addKey('{}', '{}', cursorBack: 1);
        addKey('""', '""', cursorBack: 1);
        addKey('=', ' = ');
        addKey('->', ' -> ');
        addKey(
          '#',
          '#',
          tooltip: isArabic
              ? 'تعليق/إلغاء تعليق (Ctrl+/)'
              : 'Toggle Comment (Ctrl+/)',
          onPressed: widget.onToggleComment,
        );
    }
    return base;
  }

  void _insertToken(String token, {int cursorBack = 0}) {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(start, text.length) : start;
    var updated = text.replaceRange(start, end, token);
    var nextOffset = start + token.length - cursorBack;
    if (token == ':' &&
        widget.controller.language == StudioEditorLanguage.quds) {
      final dedented =
          widget.controller.engine.handleTypedColon(updated, nextOffset);
      if (dedented != null) {
        updated = dedented.text;
        nextOffset = dedented.selectionStart;
      }
    }
    widget.controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
  }
}

/// Smart IME & hardware-keyboard formatter for Quds: auto-indents after `:`,
/// preserves block indent, exits blank indented lines, auto-dedents `else:` /
/// `catch:` / `finally:`, snaps Backspace on leading spaces, and auto-closes
/// brackets & quotes (`()`, `[]`, `{}`, `""`, `''`) in VS Code style.
class QudsSmartEditFormatter extends TextInputFormatter {
  QudsSmartEditFormatter(this.engine, {this.foldManager});

  final QudsEditorEngine engine;
  final QudsFoldManager? foldManager;

  static const _openPairs = <String, String>{
    '(': ')',
    '[': ']',
    '{': '}',
    '"': '"',
    "'": "'",
  };

  static const _closingChars = <String>{')', ']', '}', '"', "'"};

  static bool _shouldAutoCloseBefore(String suffix) {
    if (suffix.isEmpty) return true;
    final next = suffix.codeUnitAt(0);
    return next == 0x20 ||
        next == 0x09 ||
        next == 0x0A ||
        next == 0x0D ||
        next == 0x29 || // )
        next == 0x5D || // ]
        next == 0x7D || // }
        next == 0x2C || // ,
        next == 0x3A || // :
        next == 0x3B; // ;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var oldText = oldValue.text;
    var newText = newValue.text;
    var oldSel = oldValue.selection;
    var newSel = newValue.selection;
    if (!oldSel.isValid || !newSel.isValid) return newValue;

    var start = oldSel.start.clamp(0, oldText.length);
    var end = oldSel.end.clamp(start, oldText.length);

    // Protect collapsed blocks from accidental data loss: if an edit touches or
    // overlaps an inline `# ▸ ... (N lines) [fold:ID]` badge (without deleting
    // the entire header line), auto-unfold that block first and remap the edit.
    final fm = foldManager;
    if (fm != null && fm.hasFolds && oldText != newText) {
      final badge =
          fm.findFoldBadgeAtOffset(oldText, end, includeBoundary: true) ??
              fm.findFoldBadgeAtOffset(oldText, start, includeBoundary: true);
      if (badge != null) {
        final lineStart = badge.suffixStart == 0
            ? 0
            : oldText.lastIndexOf('\n', badge.suffixStart - 1) + 1;
        final deletingWholeHeader =
            start <= lineStart && end >= badge.suffixEnd;
        final editingBeforeBadge = end <= badge.suffixStart &&
            !(start == badge.suffixStart &&
                end == badge.suffixStart &&
                newText.length > oldText.length &&
                newText.startsWith('${oldText.substring(0, start)}\n'));
        if (!deletingWholeHeader && !editingBeforeBadge) {
          final expanded = fm.unfoldAtLine(oldText, badge.line);
          if (expanded != null) {
            final safeStart = start.clamp(0, badge.suffixStart);
            final safeEnd = end.clamp(safeStart, badge.suffixStart);
            final oldPrefix = oldText.substring(0, start);
            final oldSuffix = oldText.substring(end);
            // Compute inserted segment if this was a pure replacement/insertion.
            var inserted = '';
            if (newText.startsWith(oldPrefix) &&
                newText.endsWith(oldSuffix) &&
                newText.length >= oldPrefix.length + oldSuffix.length) {
              inserted = newText.substring(
                oldPrefix.length,
                newText.length - oldSuffix.length,
              );
            } else if (start == end && newText.length < oldText.length) {
              // Backspace inside/at end of badge: simply unfold cleanly at header end!
              return TextEditingValue(
                text: expanded,
                selection: TextSelection.collapsed(offset: badge.suffixStart),
              );
            }
            if (inserted == '\n' || inserted == '\r\n') {
              final res = engine.handleNewline(expanded, safeStart);
              return TextEditingValue(
                text: res.text,
                selection: TextSelection.collapsed(offset: res.selectionStart),
              );
            }
            final merged = expanded.replaceRange(safeStart, safeEnd, inserted);
            return TextEditingValue(
              text: merged,
              selection: TextSelection.collapsed(
                offset: (safeStart + inserted.length).clamp(0, merged.length),
              ),
            );
          }
        }
      }
    }

    // Do not rewrite text while Android/iOS soft-keyboard IME is actively
    // composing a word (e.g. Samsung Keyboard / Gboard Arabic & English
    // predictive underline); mutating text mid-composition causes endless
    // InputConnection restart loops on Android.
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }

    final prefix = oldText.substring(0, start);
    final suffix = oldText.substring(end);

    if (newSel.isCollapsed &&
        (newText == '$prefix\n$suffix' || newText == '$prefix\r\n$suffix')) {
      final base = '$prefix$suffix';
      final res = engine.handleNewline(base, start);
      return TextEditingValue(
        text: res.text,
        selection: TextSelection.collapsed(offset: res.selectionStart),
      );
    }

    // Backspace: snap leading indent spaces OR delete empty auto-closed pair `()` / `""`
    if (oldSel.isCollapsed &&
        newSel.isCollapsed &&
        newText.length == oldText.length - 1 &&
        newSel.baseOffset == start - 1 &&
        start > 0) {
      final deleted = oldText[start - 1];
      if (deleted == ' ') {
        final res = engine.handleBackspace(oldText, start);
        if (res != null) {
          return TextEditingValue(
            text: res.text,
            selection: TextSelection.collapsed(offset: res.selectionStart),
          );
        }
      } else {
        final expectedClose = _openPairs[deleted];
        if (expectedClose != null &&
            start < oldText.length &&
            oldText[start] == expectedClose) {
          final updated =
              '${oldText.substring(0, start - 1)}${oldText.substring(start + 1)}';
          return TextEditingValue(
            text: updated,
            selection: TextSelection.collapsed(offset: start - 1),
          );
        }
      }
    }

    if (oldSel.isCollapsed &&
        newSel.isCollapsed &&
        newText == '$prefix:$suffix') {
      final res = engine.handleTypedColon(newText, start + 1);
      if (res != null) {
        return TextEditingValue(
          text: res.text,
          selection: TextSelection.collapsed(offset: res.selectionStart),
        );
      }
    }

    // VS Code single-char Auto-Closing Pairs & Closing-Char Overtype
    if (oldSel.isCollapsed &&
        newSel.isCollapsed &&
        newText.length == oldText.length + 1 &&
        newSel.baseOffset == start + 1 &&
        newText.startsWith(prefix) &&
        newText.endsWith(suffix)) {
      final typed = newText[start];
      // Overtype existing closing bracket/quote
      if (_closingChars.contains(typed) &&
          suffix.isNotEmpty &&
          suffix[0] == typed) {
        return TextEditingValue(
          text: oldText,
          selection: TextSelection.collapsed(offset: start + 1),
        );
      }
      // Auto-insert matching closing bracket/quote
      final closer = _openPairs[typed];
      if (closer != null && _shouldAutoCloseBefore(suffix)) {
        // Avoid auto-closing quote right after an identifier char (e.g. contractions)
        final prevIsWord = (typed == '"' || typed == "'") &&
            prefix.isNotEmpty &&
            RegExp(r'[A-Za-z0-9_]').hasMatch(prefix[prefix.length - 1]);
        if (!prevIsWord) {
          final updated = '$prefix$typed$closer$suffix';
          return TextEditingValue(
            text: updated,
            selection: TextSelection.collapsed(offset: start + 1),
          );
        }
      }
    }

    return newValue;
  }
}

class _StudioQuickKey extends StatelessWidget {
  const _StudioQuickKey({
    super.key,
    required this.label,
    required this.palette,
    required this.onPressed,
    this.tooltip,
    this.highlighted = false,
  });

  final String label;
  final QudsEditorThemePalette palette;
  final VoidCallback onPressed;
  final String? tooltip;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final bg = highlighted
        ? const Color(0xFF2563EB)
        : Color(palette.activeLineBackground);
    final fg = highlighted ? Colors.white : Color(palette.foreground);
    final btn = Material(
      color: bg,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: highlighted
                  ? const Color(0xFF60A5FA)
                  : Color(palette.gutterForeground).withValues(alpha: 0.3),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontFamilyFallback: const ['Cairo', 'IBMPlexSansArabic'],
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({super.key, required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Windowed line-number/breakpoint/fold gutter that keeps the widget tree O(viewport)
/// on large files (>80 lines) without altering total scroll height or dropping keys
/// for visible rows.
class _QudsVirtualizedGutter extends StatefulWidget {
  const _QudsVirtualizedGutter({
    required this.lineCount,
    required this.lineTops,
    required this.lineHeights,
    required this.totalHeight,
    required this.viewportHeight,
    required this.scrollController,
    required this.width,
    required this.color,
    required this.padding,
    required this.rowBuilder,
  });

  final int lineCount;
  final List<double> lineTops;
  final List<double> lineHeights;
  final double totalHeight;
  final double viewportHeight;
  final ScrollController scrollController;
  final double width;
  final Color color;
  final EdgeInsets padding;
  final Widget Function(int rowIdx) rowBuilder;

  @override
  State<_QudsVirtualizedGutter> createState() => _QudsVirtualizedGutterState();
}

class _QudsVirtualizedGutterState extends State<_QudsVirtualizedGutter> {
  static const int _virtualizeThreshold = 35;
  static const int _overscanRows = 12;
  static const int _recomputeMargin = 4;

  int _windowStart = 0;
  int _windowEnd = 0;
  bool _scrollRebuildPending = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
    _recomputeWindow(force: true);
  }

  @override
  void didUpdateWidget(covariant _QudsVirtualizedGutter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScroll);
      widget.scrollController.addListener(_onScroll);
    }
    _recomputeWindow(force: true);
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  (int first, int last) _visibleBounds() {
    final count = widget.lineCount;
    final tops = widget.lineTops;
    final heights = widget.lineHeights;
    if (count <= 0 || tops.length < count || heights.length < count) {
      return (0, -1);
    }
    final sc = widget.scrollController;
    final hasSinglePos = sc.hasClients && sc.positions.length == 1;
    final rawScrollY =
        (hasSinglePos && sc.position.hasPixels && sc.position.pixels.isFinite)
            ? sc.position.pixels
            : 0.0;
    final liveVp = (hasSinglePos && sc.position.hasViewportDimension)
        ? math.max(sc.position.viewportDimension, widget.viewportHeight)
        : widget.viewportHeight;
    final vh = (liveVp.isFinite && liveVp > 0) ? liveVp : 900.0;
    // Clamp scrollY to the current content height so collapsing a block at the
    // bottom of the document never leaves the virtualized gutter window stuck
    // past the new bottom before the viewport clamps pixels.
    final maxReachY = math.max(0.0, widget.totalHeight - vh);
    final scrollY = rawScrollY.clamp(0.0, maxReachY).toDouble();
    final topY = math.max(0.0, scrollY - 10.0);
    final botY = scrollY + vh + 10.0;

    // Binary search first row whose bottom >= topY
    var lo = 0;
    var hi = count - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      final rowBottom = tops[mid] + heights[mid];
      if (rowBottom < topY) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final visFirst = lo;

    // Binary search last row whose top <= botY
    lo = visFirst;
    hi = count - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (tops[mid] <= botY) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    final visLast = lo;
    return (visFirst, visLast);
  }

  bool _recomputeWindow({required bool force}) {
    final count = widget.lineCount;
    if (count <= _virtualizeThreshold) {
      final nextEnd = count - 1;
      final changed = _windowStart != 0 || _windowEnd != nextEnd;
      _windowStart = 0;
      _windowEnd = nextEnd;
      return changed;
    }
    final (visFirst, visLast) = _visibleBounds();
    if (visLast < visFirst) return false;
    if (!force) {
      final needTop =
          visFirst < _windowStart + _recomputeMargin && _windowStart > 0;
      final needBot =
          visLast > _windowEnd - _recomputeMargin && _windowEnd < count - 1;
      if (!needTop && !needBot) return false;
    }
    final nextStart = math.max(0, visFirst - _overscanRows);
    final nextEnd = math.min(count - 1, visLast + _overscanRows);
    if (nextStart == _windowStart && nextEnd == _windowEnd) return false;
    _windowStart = nextStart;
    _windowEnd = nextEnd;
    return true;
  }

  void _onScroll() {
    if (!mounted || widget.lineCount <= _virtualizeThreshold) return;
    if (!_recomputeWindow(force: false)) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (!_scrollRebuildPending) {
        _scrollRebuildPending = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollRebuildPending = false;
          if (mounted) setState(() {});
        });
      }
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.lineCount;
    if (count <= 0 ||
        widget.lineTops.length < count ||
        widget.lineHeights.length < count) {
      return Container(
        width: widget.width,
        color: widget.color,
        padding: widget.padding,
      );
    }

    if (count <= _virtualizeThreshold) {
      return TextFieldTapRegion(
        child: Container(
          width: widget.width,
          color: widget.color,
          padding: widget.padding,
          child: Column(
            children: [
              for (var rowIdx = 0; rowIdx < count; rowIdx++)
                widget.rowBuilder(rowIdx),
            ],
          ),
        ),
      );
    }

    final start = _windowStart.clamp(0, count - 1);
    final end = _windowEnd.clamp(start, count - 1);
    final topSpacer = math.max(0.0, widget.lineTops[start]);
    final renderedBottom = widget.lineTops[end] + widget.lineHeights[end];
    final bottomSpacer = math.max(0.0, widget.totalHeight - renderedBottom);

    return TextFieldTapRegion(
      child: Container(
        width: widget.width,
        color: widget.color,
        padding: widget.padding,
        child: Column(
          children: [
            if (topSpacer > 0.0) SizedBox(height: topSpacer),
            for (var rowIdx = start; rowIdx <= end; rowIdx++)
              widget.rowBuilder(rowIdx),
            if (bottomSpacer > 0.0) SizedBox(height: bottomSpacer),
          ],
        ),
      ),
    );
  }
}

/// Rebuilds ONLY its leaf child when the soft keyboard crosses [threshold]
/// logical pixels, reading [FlutterView.viewInsets] directly via
/// [WidgetsBindingObserver.didChangeMetrics] so it works accurately inside a
/// [Scaffold] (which strips `MediaQuery.viewInsets` from its body) and causes
/// ZERO rebuilds during intermediate keyboard animation frames.
class QudsKeyboardVisibilityBuilder extends StatefulWidget {
  const QudsKeyboardVisibilityBuilder({
    super.key,
    required this.builder,
    this.threshold = 100.0,
  });

  final Widget Function(BuildContext context, bool keyboardOpen) builder;
  final double threshold;

  @override
  State<QudsKeyboardVisibilityBuilder> createState() =>
      _QudsKeyboardVisibilityBuilderState();
}

class _QudsKeyboardVisibilityBuilderState
    extends State<QudsKeyboardVisibilityBuilder> with WidgetsBindingObserver {
  bool _keyboardOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keyboardOpen = _computeOpen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _computeOpen() {
    final view = View.maybeOf(context);
    if (view == null) return false;
    final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 1.0;
    return (view.viewInsets.bottom / dpr) > widget.threshold;
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final next = _computeOpen();
    if (next == _keyboardOpen) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final latest = _computeOpen();
          if (latest != _keyboardOpen) {
            setState(() => _keyboardOpen = latest);
          }
        }
      });
      return;
    }
    setState(() => _keyboardOpen = next);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _keyboardOpen);
}
