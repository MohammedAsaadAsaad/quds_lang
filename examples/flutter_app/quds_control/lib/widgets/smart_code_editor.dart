/// Smart Multi-Language Code Editor with live syntax highlighting,
/// real-time diagnostics, context-aware autocomplete, formatting,
/// adaptive quick-keys, and integrated Project Packages access for
/// `Quds Web Control`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/web_server.dart';

import '../theme/quds_theme.dart';
import 'web_autocomplete_engine.dart';

/// Supported file languages inside `Quds Web Control`'s smart editor.
enum WebEditorLanguage {
  quds('QUDS', Color(0xFF10B981)),
  qhtml('QHTML', Color(0xFF38BDF8)),
  html('HTML', Color(0xFFF97316)),
  css('CSS', Color(0xFF60A5FA)),
  javascript('JS/TS', Color(0xFFFACC15)),
  json('JSON', Color(0xFFA78BFA)),
  yaml('YAML', Color(0xFFC084FC)),
  sql('SQL', Color(0xFF2DD4BF)),
  dart('DART', Color(0xFF38BDF8)),
  env('ENV', Color(0xFFF59E0B)),
  markdown('MD', Color(0xFF94A3B8)),
  text('TEXT', Color(0xFF94A3B8));

  const WebEditorLanguage(this.badgeLabel, this.badgeColor);

  final String badgeLabel;
  final Color badgeColor;

  /// Detects the appropriate language mode from a relative or full file path.
  static WebEditorLanguage detectFromPath(String filePath) {
    final base = filePath.replaceAll('\\', '/').split('/').last.toLowerCase();
    if (base == '.env' || base.startsWith('.env.') || base.endsWith('.env')) {
      return WebEditorLanguage.env;
    }
    final dot = base.lastIndexOf('.');
    if (dot <= 0 || dot == base.length - 1) return WebEditorLanguage.text;
    final ext = base.substring(dot + 1);
    return switch (ext) {
      'quds' => WebEditorLanguage.quds,
      'qhtml' => WebEditorLanguage.qhtml,
      'html' || 'htm' || 'xml' || 'svg' => WebEditorLanguage.html,
      'css' || 'scss' => WebEditorLanguage.css,
      'js' ||
      'mjs' ||
      'cjs' ||
      'ts' ||
      'jsx' ||
      'tsx' =>
        WebEditorLanguage.javascript,
      'json' => WebEditorLanguage.json,
      'yaml' || 'yml' => WebEditorLanguage.yaml,
      'sql' => WebEditorLanguage.sql,
      'dart' => WebEditorLanguage.dart,
      'md' || 'markdown' => WebEditorLanguage.markdown,
      _ => WebEditorLanguage.text,
    };
  }

  bool get canFormat =>
      this == WebEditorLanguage.quds ||
      this == WebEditorLanguage.qhtml ||
      this == WebEditorLanguage.json;

  List<String> get quickKeys => switch (this) {
        WebEditorLanguage.quds => const [
            '    ',
            ':',
            '()',
            '""',
            '[]',
            '->',
            '==',
            'map:\n    ',
          ],
        WebEditorLanguage.qhtml => const [
            '{{ ',
            ' }}',
            '{% ',
            ' %}',
            '---',
            'q-get=""',
            'q-target=""',
            '<div></div>',
          ],
        WebEditorLanguage.html => const [
            '<>',
            '</>',
            'class=""',
            'id=""',
            'href=""',
            'q-get=""',
            'q-post=""',
          ],
        WebEditorLanguage.css => const [
            '{}',
            ': ;',
            'var(--)',
            'px',
            'rem',
            'flex',
            'grid',
          ],
        WebEditorLanguage.javascript => const [
            'const ',
            '() => {}',
            'await ',
            'fetch()',
            '===',
            '`\${}`',
            '[]',
            ';',
          ],
        WebEditorLanguage.json => const [
            '{}',
            '[]',
            '""',
            ': ',
            ',',
            'true',
            'false',
          ],
        WebEditorLanguage.yaml => const [
            '  ',
            ': ',
            '- ',
            '""',
            'true',
            'false',
          ],
        WebEditorLanguage.sql => const [
            'SELECT ',
            'FROM ',
            'WHERE ',
            'CREATE TABLE ',
            'INTEGER PRIMARY KEY',
            ';',
          ],
        WebEditorLanguage.dart => const [
            'final ',
            '() {}',
            '=> ',
            'async ',
            'await ',
            '<>',
            ';',
          ],
        WebEditorLanguage.env => const ['=', 'true', 'false', 'QUDS_', 'APP_'],
        WebEditorLanguage.markdown => const [
            '## ',
            '**',
            '``',
            '```',
            '- [ ] ',
            '[]()',
          ],
        _ => const ['  ', '()', '{}', '[]', '""', ':', '=', ';'],
      };
}

/// Diagnostic message surfaced by the multi-language analyzer.
class WebEditorDiagnostic {
  const WebEditorDiagnostic({
    required this.line,
    required this.column,
    required this.message,
    required this.isError,
    this.code = '',
  });

  final int line; // 1-based
  final int column; // 1-based
  final String message;
  final bool isError;
  final String code;
}

/// Context-aware autocomplete suggestion.
class WebCompletionSuggestion {
  const WebCompletionSuggestion({
    required this.label,
    required this.insertText,
    required this.detail,
    required this.kind,
    this.replaceLength,
    this.cursorOffset,
  });

  final String label;
  final String insertText;
  final String detail;
  final String kind; // tag | attr | val | fn | kw | mod | key | var | snippet

  /// Exact number of UTF-16 code units before the caret to replace on apply.
  /// When null, falls back to the trailing identifier token.
  final int? replaceLength;

  /// Optional caret offset inside [insertText] after applying the completion
  /// (for example placing the cursor between `<div>` and `</div>`).
  final int? cursorOffset;

  WebCompletionSuggestion withReplaceLength(int length) =>
      WebCompletionSuggestion(
        label: label,
        insertText: insertText,
        detail: detail,
        kind: kind,
        replaceLength: length,
        cursorOffset: cursorOffset,
      );
}

/// Analyzes [source] using the appropriate compiler/validator for [language].
List<WebEditorDiagnostic> analyzeWebDocument(
  String source,
  WebEditorLanguage language, {
  String filePath = '<file>',
}) {
  switch (language) {
    case WebEditorLanguage.quds:
      try {
        final engine = QudsEditorEngine();
        final analysis = engine.analyze(source, file: filePath);
        return [
          for (final d in analysis.diagnostics)
            WebEditorDiagnostic(
              line: d.line,
              column: d.column,
              message: d.message,
              isError: d.severity == QudsDiagnosticSeverity.error,
              code: d.code,
            ),
        ];
      } catch (_) {
        return const [];
      }

    case WebEditorLanguage.qhtml:
      try {
        final raw = qhtmlDiagnostics(source, file: filePath);
        return [
          for (final d in raw)
            WebEditorDiagnostic(
              line:
                  (((d['range'] as Map?)?['start'] as Map?)?['line'] as int? ??
                          0) +
                      1,
              column: (((d['range'] as Map?)?['start'] as Map?)?['character']
                          as int? ??
                      0) +
                  1,
              message: '${d['message'] ?? 'QHTML error'}',
              isError: (d['severity'] as int? ?? 1) == 1,
              code: '${d['code'] ?? 'QHTML'}',
            ),
        ];
      } catch (_) {
        return const [];
      }

    case WebEditorLanguage.json:
      if (source.trim().isEmpty) return const [];
      try {
        jsonDecode(source);
        return const [];
      } on FormatException catch (e) {
        final offset = (e.offset ?? 0).clamp(0, source.length);
        final before = source.substring(0, offset);
        final line = '\n'.allMatches(before).length + 1;
        final col = offset - before.lastIndexOf('\n');
        return [
          WebEditorDiagnostic(
            line: line,
            column: col < 1 ? 1 : col,
            message: e.message,
            isError: true,
            code: 'JSON01',
          ),
        ];
      }

    case WebEditorLanguage.yaml:
      final out = <WebEditorDiagnostic>[];
      final lines = source.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (l.startsWith('\t')) {
          out.add(WebEditorDiagnostic(
            line: i + 1,
            column: 1,
            message: 'YAML indentation should use spaces instead of tabs',
            isError: true,
            code: 'YAML01',
          ));
        }
      }
      return out;

    case WebEditorLanguage.env:
      final out = <WebEditorDiagnostic>[];
      final seen = <String>{};
      final lines = source.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final t = lines[i].trim();
        if (t.isEmpty || t.startsWith('#')) continue;
        final eq = t.indexOf('=');
        if (eq <= 0) {
          out.add(WebEditorDiagnostic(
            line: i + 1,
            column: 1,
            message: 'Expected KEY=VALUE format',
            isError: false,
            code: 'ENV01',
          ));
          continue;
        }
        final k = t.substring(0, eq).trim();
        if (!seen.add(k)) {
          out.add(WebEditorDiagnostic(
            line: i + 1,
            column: 1,
            message: 'Duplicate key "$k"',
            isError: false,
            code: 'ENV02',
          ));
        }
      }
      return out;

    default:
      return const [];
  }
}

/// Formats [source] for supported languages (`.quds`, `.qhtml`, `.json`).
String? formatWebCode(String source, WebEditorLanguage language) {
  switch (language) {
    case WebEditorLanguage.quds:
      return QudsEditorEngine().format(source);
    case WebEditorLanguage.qhtml:
      return formatQhtml(source);
    case WebEditorLanguage.json:
      final decoded = jsonDecode(source);
      return '${const JsonEncoder.withIndent('  ').convert(decoded)}\n';
    default:
      return null;
  }
}

/// Computes context-aware autocomplete suggestions at UTF-16 [offset] across
/// all supported file formats (`.quds`, `.qhtml`, `.html`, `.css`, `.js`/`.ts`,
/// `.yaml`, `.json`, `.sql`, `.dart`, `.env`, `.md`, `.txt`).
List<WebCompletionSuggestion> computeWebCompletions(
  String source,
  int offset,
  WebEditorLanguage language, {
  String filePath = '<file>',
}) =>
    computeMultiLanguageCompletions(
      source,
      offset,
      language,
      filePath: filePath,
    );

/// Syntax-highlighting [TextEditingController] supporting 12+ file languages.
class SmartCodeTextController extends TextEditingController {
  SmartCodeTextController({
    super.text,
    required this.language,
  });

  WebEditorLanguage language;

  static const _colKeyword = Color(0xFFC084FC);
  static const _colType = Color(0xFF38BDF8);
  static const _colFunction = Color(0xFF60A5FA);
  static const _colString = Color(0xFF34D399);
  static const _colNumber = Color(0xFFFBBF24);
  static const _colComment = Color(0xFF64748B);
  static const _colOperator = Color(0xFF94A3B8);
  static const _colTag = Color(0xFFF472B6);
  static const _colAttr = Color(0xFF2DD4BF);
  static const _colDefault = Color(0xFFE2E8F0);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? qudsMonoStyle(size: 13, color: _colDefault);
    final src = text;
    if (src.isEmpty) return TextSpan(style: base, text: '');

    try {
      if (language == WebEditorLanguage.quds) {
        return _buildQudsSpans(src, base);
      }
      return _buildRegexSpans(src, base, language);
    } catch (_) {
      return TextSpan(style: base, text: src);
    }
  }

  TextSpan _buildQudsSpans(String src, TextStyle base) {
    final spans = QudsEditorEngine().highlight(src);
    if (spans.isEmpty) return TextSpan(style: base, text: src);
    final children = <TextSpan>[];
    var cursor = 0;
    for (final s in spans) {
      final start = s.startOffset.clamp(0, src.length);
      final end = s.endOffset.clamp(start, src.length);
      if (start > cursor) {
        children.add(TextSpan(text: src.substring(cursor, start)));
      }
      if (end > start) {
        children.add(TextSpan(
          text: src.substring(start, end),
          style: TextStyle(color: _colorForQudsToken(s.category)),
        ));
      }
      cursor = end;
    }
    if (cursor < src.length) {
      children.add(TextSpan(text: src.substring(cursor)));
    }
    return TextSpan(style: base, children: children);
  }

  Color _colorForQudsToken(QudsTokenCategory cat) => switch (cat) {
        QudsTokenCategory.keyword ||
        QudsTokenCategory.controlKeyword ||
        QudsTokenCategory.declarationKeyword =>
          _colKeyword,
        QudsTokenCategory.typeName => _colType,
        QudsTokenCategory.functionName ||
        QudsTokenCategory.methodName ||
        QudsTokenCategory.builtin =>
          _colFunction,
        QudsTokenCategory.string ||
        QudsTokenCategory.interpolation =>
          _colString,
        QudsTokenCategory.number || QudsTokenCategory.duration => _colNumber,
        QudsTokenCategory.comment ||
        QudsTokenCategory.docComment =>
          _colComment,
        QudsTokenCategory.operator ||
        QudsTokenCategory.punctuation =>
          _colOperator,
        QudsTokenCategory.literalKeyword ||
        QudsTokenCategory.annotation ||
        QudsTokenCategory.sectionHeader =>
          _colTag,
        _ => _colDefault,
      };

  static final _rxQhtml = RegExp(
    r'(<!--[\s\S]*?-->)|(\{\{[\s\S]*?\}\})|(\{%[\s\S]*?%\})|(^---\s*$)|(</?[A-Za-z][A-Za-z0-9_-]*)|(\bq-[a-z-]+)|("[^"\n]*"|'
    r"'[^'\n]*')",
    multiLine: true,
  );
  static final _rxCss = RegExp(
    r'(/\*[\s\S]*?\*/)|(@[a-zA-Z-]+)|(#[0-9a-fA-F]{3,8}\b)|([a-zA-Z-]+(?=\s*:))|("[^"\n]*"|'
    r"'[^'\n]*')|(\b\d+(?:\.\d+)?(?:px|rem|em|vh|vw|%|s|ms)?\b)",
  );
  static final _rxJson = RegExp(
    r'("(?:\\.|[^"\\])*"\s*:)|("(?:\\.|[^"\\])*")|(\b(?:true|false|null)\b)|(-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b)',
  );
  static final _rxYaml = RegExp(
    r'(#[^\n]*)|(^[\s-]*[A-Za-z0-9_.-]+(?=\s*:))|("[^"\n]*"|'
    r"'[^'\n]*')|(\b(?:true|false|null|yes|no)\b)|(\b\d+(?:\.\d+)?\b)",
    multiLine: true,
  );
  static final _rxSql = RegExp(
    r'(--[^\n]*)|(\b(?:SELECT|FROM|WHERE|INSERT|INTO|VALUES|UPDATE|SET|DELETE|CREATE|TABLE|IF|NOT|EXISTS|PRIMARY|KEY|AUTOINCREMENT|INTEGER|TEXT|REAL|BLOB|ORDER|BY|ASC|DESC|LIMIT|OFFSET|JOIN|LEFT|INNER|ON|AND|OR|NULL|DEFAULT|UNIQUE|INDEX|DROP|ALTER)\b)|('
    r"'[^']*')|(\b\d+(?:\.\d+)?\b)",
    caseSensitive: false,
  );
  static final _rxJsDart = RegExp(
    r'(//[^\n]*|/\*[\s\S]*?\*/)|(\b(?:import|export|class|extends|implements|return|final|const|var|let|function|async|await|if|else|for|while|switch|case|try|catch|throw|new|override|true|false|null|void|int|double|String|bool|List|Map|Future)\b)|("[^"\n]*"|'
    r"'[^'\n]*'|`[^`]*`)|(\b\d+(?:\.\d+)?\b)",
  );
  static final _rxEnv = RegExp(
    r'(#[^\n]*)|(^[A-Za-z_][A-Za-z0-9_]*(?==))|(=[^\n]*)',
    multiLine: true,
  );

  Color _pickColor(RegExpMatch m, List<Color> groupColors) {
    for (var i = 0; i < groupColors.length; i++) {
      if (m.group(i + 1) != null) return groupColors[i];
    }
    return _colDefault;
  }

  TextSpan _buildRegexSpans(
    String src,
    TextStyle base,
    WebEditorLanguage lang,
  ) {
    final (RegExp, List<Color>)? spec = switch (lang) {
      WebEditorLanguage.qhtml || WebEditorLanguage.html => (
          _rxQhtml,
          const [
            _colComment,
            _colNumber,
            _colKeyword,
            _colTag,
            _colTag,
            _colAttr,
            _colString,
          ],
        ),
      WebEditorLanguage.css => (
          _rxCss,
          const [
            _colComment,
            _colKeyword,
            _colTag,
            _colType,
            _colString,
            _colNumber,
          ],
        ),
      WebEditorLanguage.json => (
          _rxJson,
          const [_colType, _colString, _colKeyword, _colNumber],
        ),
      WebEditorLanguage.yaml => (
          _rxYaml,
          const [_colComment, _colType, _colString, _colKeyword, _colNumber],
        ),
      WebEditorLanguage.sql => (
          _rxSql,
          const [_colComment, _colKeyword, _colString, _colNumber],
        ),
      WebEditorLanguage.javascript || WebEditorLanguage.dart => (
          _rxJsDart,
          const [_colComment, _colKeyword, _colString, _colNumber],
        ),
      WebEditorLanguage.env => (
          _rxEnv,
          const [_colComment, _colType, _colString],
        ),
      _ => null,
    };
    if (spec == null) return TextSpan(style: base, text: src);

    final children = <TextSpan>[];
    var cursor = 0;
    for (final m in spec.$1.allMatches(src)) {
      if (m.start > cursor) {
        children.add(TextSpan(text: src.substring(cursor, m.start)));
      }
      children.add(TextSpan(
        text: m.group(0),
        style: TextStyle(color: _pickColor(m, spec.$2)),
      ));
      cursor = m.end;
    }
    if (cursor < src.length) {
      children.add(TextSpan(text: src.substring(cursor)));
    }
    return TextSpan(style: base, children: children);
  }
}

/// Reusable Smart Multi-Language Code Editor Widget for both Remote & Local files.
class QudsWebSmartEditor extends StatefulWidget {
  const QudsWebSmartEditor({
    super.key,
    required this.controller,
    required this.filePath,
    required this.isArabic,
    this.readOnly = false,
    this.onChanged,
    this.onOpenPackages,
    this.statusTrail = '',
    this.isDirty = false,
  });

  final SmartCodeTextController controller;
  final String filePath;
  final bool isArabic;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onOpenPackages;
  final String statusTrail;
  final bool isDirty;

  @override
  State<QudsWebSmartEditor> createState() => _QudsWebSmartEditorState();
}

class _QudsWebSmartEditorState extends State<QudsWebSmartEditor> {
  final ScrollController _codeScroll = ScrollController();
  final ScrollController _gutterScroll = ScrollController();
  final ScrollController _popupScrollController = ScrollController();
  late final FocusNode _focusNode =
      FocusNode(onKeyEvent: _handleEditorKeyEvent);

  Timer? _debounce;
  List<WebEditorDiagnostic> _diagnostics = const [];
  List<WebCompletionSuggestion> _completions = const [];
  bool _showDiagnosticsPanel = false;
  int _selectedCompletionIndex = 0;
  bool _popupTriggered = false;
  bool _suppressNextTextChange = false;
  bool _isDesktopLayout = false;
  String _lastText = '';
  int _lastCursorOffset = -1;

  static const double _popupItemHeight = 28.0;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  QudsDocumentLanguage _docLang(WebEditorLanguage lang) => switch (lang) {
        WebEditorLanguage.quds => QudsDocumentLanguage.quds,
        WebEditorLanguage.qhtml => QudsDocumentLanguage.qhtml,
        WebEditorLanguage.html => QudsDocumentLanguage.html,
        WebEditorLanguage.css => QudsDocumentLanguage.css,
        WebEditorLanguage.javascript => QudsDocumentLanguage.javascript,
        WebEditorLanguage.json => QudsDocumentLanguage.json,
        WebEditorLanguage.yaml => QudsDocumentLanguage.yaml,
        WebEditorLanguage.sql => QudsDocumentLanguage.sql,
        WebEditorLanguage.dart => QudsDocumentLanguage.dart,
        WebEditorLanguage.env => QudsDocumentLanguage.env,
        WebEditorLanguage.markdown => QudsDocumentLanguage.markdown,
        WebEditorLanguage.text => QudsDocumentLanguage.text,
      };

  bool get _hasMeaningfulCompletions {
    if (_completions.isEmpty) return false;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset =
        (sel.isValid ? sel.baseOffset : text.length).clamp(0, text.length);
    final prefix = extractCompletionPrefix(text, offset);
    if (_completions.length == 1 &&
        prefix.isNotEmpty &&
        _completions.first.insertText == prefix &&
        _completions.first.cursorOffset == null) {
      return false;
    }
    return true;
  }

  bool get _isDesktopPopupVisible =>
      _isDesktopLayout &&
      !widget.readOnly &&
      _popupTriggered &&
      _hasMeaningfulCompletions &&
      _focusNode.hasFocus;

  @override
  void initState() {
    super.initState();
    _lastText = widget.controller.text;
    _lastCursorOffset = widget.controller.selection.baseOffset;
    widget.controller.addListener(_onControllerChange);
    _focusNode.addListener(_onFocusChange);
    _codeScroll.addListener(() {
      if (_gutterScroll.hasClients) {
        _gutterScroll.jumpTo(_codeScroll.offset);
      }
      if (_isDesktopPopupVisible && mounted) {
        setState(() {});
      }
    });
    _refreshIntelligence(immediate: true);
  }

  @override
  void didUpdateWidget(covariant QudsWebSmartEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChange);
      widget.controller.addListener(_onControllerChange);
      _lastText = widget.controller.text;
      _lastCursorOffset = widget.controller.selection.baseOffset;
      _popupTriggered = false;
      _suppressNextTextChange = false;
      _selectedCompletionIndex = 0;
      _refreshIntelligence(immediate: true);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_onControllerChange);
    _focusNode.removeListener(_onFocusChange);
    _codeScroll.dispose();
    _gutterScroll.dispose();
    _popupScrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _popupTriggered = false;
    }
    if (!mounted) return;
    setState(() {});
  }

  void _onControllerChange() {
    final text = widget.controller.text;
    final offset = widget.controller.selection.baseOffset;
    if (text != _lastText) {
      _lastText = text;
      _lastCursorOffset = offset;
      if (_suppressNextTextChange) {
        _suppressNextTextChange = false;
        _popupTriggered = false;
        _selectedCompletionIndex = 0;
        _refreshIntelligence();
        return;
      }
      final shouldShow = shouldAutoTriggerCompletion(
        text,
        offset,
        _docLang(widget.controller.language),
      );
      _popupTriggered = shouldShow;
      _selectedCompletionIndex = 0;
      _refreshIntelligence(immediate: shouldShow);
      return;
    }
    if (offset != _lastCursorOffset) {
      _lastCursorOffset = offset;
      if (_popupTriggered && mounted) {
        setState(() {
          _popupTriggered = false;
          _selectedCompletionIndex = 0;
        });
      }
      _refreshIntelligence();
    }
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
    if (widget.readOnly) return false;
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
    widget.onChanged?.call(newText);
    return true;
  }

  KeyEventResult _handleEditorKeyEvent(FocusNode node, KeyEvent event) {
    final hw = HardwareKeyboard.instance;

    // Smart Cut (Ctrl+X / Cmd+X): cut full line when no text is selected;
    // when text is selected, fall through to standard selection cut.
    if (!widget.readOnly &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyX &&
        (hw.isControlPressed || hw.isMetaPressed) &&
        !hw.isAltPressed &&
        !hw.isShiftPressed &&
        widget.controller.selection.isValid &&
        widget.controller.selection.isCollapsed) {
      if (_cutCurrentLineIfNoSelection()) {
        return KeyEventResult.handled;
      }
    }

    // Manual summon via Ctrl+Space on desktop
    if (_isDesktopLayout &&
        !widget.readOnly &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.space &&
        hw.isControlPressed) {
      _refreshIntelligence(immediate: true);
      if (_completions.isNotEmpty) {
        setState(() {
          _popupTriggered = true;
          _selectedCompletionIndex = 0;
        });
      }
      return KeyEventResult.handled;
    }

    if (!_isDesktopPopupVisible) return KeyEventResult.ignored;
    final visibleCount = math.min(_completions.length, 10);
    if (visibleCount == 0) return KeyEventResult.ignored;

    final isDownOrRepeat = event is KeyDownEvent || event is KeyRepeatEvent;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown && isDownOrRepeat) {
      final next = (_selectedCompletionIndex + 1) % visibleCount;
      setState(() => _selectedCompletionIndex = next);
      _scrollSelectedIntoView(next);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp && isDownOrRepeat) {
      final next = (_selectedCompletionIndex - 1 + visibleCount) % visibleCount;
      setState(() => _selectedCompletionIndex = next);
      _scrollSelectedIntoView(next);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.tab ||
            event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      final idx = _selectedCompletionIndex.clamp(0, visibleCount - 1);
      _applyCompletion(_completions[idx]);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _popupTriggered = false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _refreshIntelligence({bool immediate = false}) {
    _debounce?.cancel();
    void run() {
      if (!mounted) return;
      final text = widget.controller.text;
      final sel = widget.controller.selection;
      final offset = sel.isValid ? sel.baseOffset : text.length;
      final diags = analyzeWebDocument(
        text,
        widget.controller.language,
        filePath: widget.filePath,
      );
      final comps = widget.readOnly
          ? const <WebCompletionSuggestion>[]
          : computeWebCompletions(
              text,
              offset,
              widget.controller.language,
              filePath: widget.filePath,
            );
      setState(() {
        _diagnostics = diags;
        _completions = comps;
        if (_selectedCompletionIndex >= comps.length) {
          _selectedCompletionIndex = 0;
        }
      });
    }

    if (immediate) {
      run();
    } else {
      _debounce = Timer(const Duration(milliseconds: 140), run);
    }
  }

  void _applyCompletion(WebCompletionSuggestion suggestion) {
    if (widget.readOnly) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset =
        (sel.isValid ? sel.baseOffset : text.length).clamp(0, text.length);

    final int replaceStart;
    if (suggestion.replaceLength != null) {
      replaceStart = (offset - suggestion.replaceLength!).clamp(0, offset);
    } else {
      final before = text.substring(0, offset);
      final lineStart = before.lastIndexOf('\n') + 1;
      final currentLine = before.substring(lineStart);
      final m = RegExp(r'([A-Za-z0-9_$-]*)$').firstMatch(currentLine);
      replaceStart = m != null ? (offset - m.group(1)!.length) : offset;
    }
    final after = text.substring(offset);

    final nextText =
        '${text.substring(0, replaceStart)}${suggestion.insertText}$after';
    final delta = (suggestion.cursorOffset ?? suggestion.insertText.length)
        .clamp(0, suggestion.insertText.length);
    final nextOffset = replaceStart + delta;

    _suppressNextTextChange = true;
    setState(() {
      _popupTriggered = false;
      _selectedCompletionIndex = 0;
    });
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    _lastText = nextText;
    _lastCursorOffset = nextOffset;
    _suppressNextTextChange = false;
    widget.onChanged?.call(nextText);
    _focusNode.requestFocus();
  }

  void _insertQuickKey(String token) {
    if (widget.readOnly) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final start = (sel.isValid ? sel.start : text.length).clamp(0, text.length);
    final end = (sel.isValid ? sel.end : text.length).clamp(start, text.length);
    final nextText = '${text.substring(0, start)}$token${text.substring(end)}';
    final cursorDelta = (token == '()' ||
            token == '{}' ||
            token == '[]' ||
            token == '""' ||
            token == '<>')
        ? 1
        : token.length;
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + cursorDelta),
    );
    widget.onChanged?.call(nextText);
    _focusNode.requestFocus();
  }

  void _formatDocument() {
    if (widget.readOnly) return;
    try {
      final formatted = formatWebCode(
        widget.controller.text,
        widget.controller.language,
      );
      if (formatted != null && formatted != widget.controller.text) {
        widget.controller.text = formatted;
        widget.onChanged?.call(formatted);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF047857),
            content: Text(t('تم تنسيق الكود بنجاح', 'Code formatted')),
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFBE123C),
          content: Text('${t('تعذر التنسيق', 'Format failed')}: $e'),
        ),
      );
    }
  }

  void _jumpToLine(int targetLine) {
    final lines = widget.controller.text.split('\n');
    final idx = (targetLine - 1).clamp(0, lines.isEmpty ? 0 : lines.length - 1);
    var offset = 0;
    for (var i = 0; i < idx; i++) {
      offset += lines[i].length + 1;
    }
    widget.controller.selection = TextSelection.collapsed(offset: offset);
    _focusNode.requestFocus();
  }

  (IconData, Color) _completionKindStyle(String kind) => switch (kind) {
        'tag' => (Icons.code_rounded, const Color(0xFFF472B6)),
        'attr' => (Icons.alternate_email_rounded, const Color(0xFF2DD4BF)),
        'fn' => (Icons.functions_rounded, const Color(0xFF38BDF8)),
        'mod' => (Icons.inventory_2_outlined, const Color(0xFF10B981)),
        'val' => (Icons.palette_outlined, const Color(0xFFFBBF24)),
        'var' => (Icons.data_object_rounded, const Color(0xFFFBBF24)),
        'kw' => (Icons.key_rounded, const Color(0xFFC084FC)),
        'key' => (Icons.tune_rounded, const Color(0xFF2DD4BF)),
        'classType' => (Icons.category_rounded, const Color(0xFFF472B6)),
        'section' => (Icons.tag_rounded, const Color(0xFFFB923C)),
        _ => (Icons.auto_awesome_rounded, const Color(0xFF60A5FA)),
      };

  Color _completionKindColor(String kind) => _completionKindStyle(kind).$2;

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

  Widget _miniKeycap(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFF162033),
        borderRadius: BorderRadius.circular(3.5),
        border: Border.all(
          color: QudsColors.textMuted.withValues(alpha: 0.25),
          width: 0.7,
        ),
      ),
      child: Text(
        text,
        style: qudsMonoStyle(
          size: 9,
          color: QudsColors.textMuted,
          weight: FontWeight.w600,
        ).copyWith(height: 1.15),
      ),
    );
  }

  Offset _computeCaretPosition({
    required String text,
    required int offset,
    required TextStyle style,
    required double maxTextWidth,
    required TextScaler textScaler,
  }) {
    final safeOffset = offset.clamp(0, text.length);
    final painter = TextPainter(
      text: TextSpan(text: text.isEmpty ? ' ' : text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: math.max(40.0, maxTextWidth));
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
    required TextStyle codeStyle,
    required TextScaler textScaler,
  }) {
    final visible = _completions.take(10).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset =
        (sel.isValid ? sel.baseOffset : text.length).clamp(0, text.length);
    final typedPrefix = extractCompletionPrefix(text, offset);
    final availTextWidth = constraints.maxWidth - gutterWidth - 1 - 24;
    final caret = _computeCaretPosition(
      text: text,
      offset: offset,
      style: codeStyle,
      maxTextWidth: availTextWidth,
      textScaler: textScaler,
    );
    final lineHeightPx = textScaler.scale(codeStyle.fontSize ?? 13.0) *
        (codeStyle.height ?? 1.55);
    final scrollY = _codeScroll.hasClients ? _codeScroll.offset : 0.0;

    final caretX = gutterWidth + 1 + 12 + caret.dx;
    final caretY = 14 + caret.dy - scrollY;

    final popupWidth =
        math.min(340.0, math.max(240.0, constraints.maxWidth - 20));
    const footerHeight = 24.0;
    final listHeight = math.min(visible.length, 7) * _popupItemHeight;
    final popupHeight = listHeight + footerHeight + 10;

    final minLeft = gutterWidth + 6.0;
    final maxLeft = math.max(minLeft, constraints.maxWidth - popupWidth - 10.0);
    final left = caretX.clamp(minLeft, maxLeft);

    final belowTop = caretY + lineHeightPx + 3.0;
    final fitsBelow = belowTop + popupHeight <= constraints.maxHeight - 8.0;
    final rawTop = fitsBelow ? belowTop : (caretY - popupHeight - 3.0);
    final maxTop = math.max(6.0, constraints.maxHeight - popupHeight - 6.0);
    final top = rawTop.clamp(6.0, maxTop);

    final selectedIdx = _selectedCompletionIndex.clamp(0, visible.length - 1);
    const borderColor = Color(0xFF24344D);
    final activeBg = const Color(0xFF1E3A5F).withValues(alpha: 0.72);

    return Positioned(
      left: left,
      top: top,
      width: popupWidth,
      child: TextFieldTapRegion(
        child: Container(
          key: const Key('desktop_completion_popup'),
          decoration: BoxDecoration(
            color: const Color(0xFF0B1220),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 20,
                spreadRadius: -2,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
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
                    itemBuilder: (_, i) {
                      final c = visible[i];
                      final isSelected = i == selectedIdx;
                      final (kindIcon, kindColor) =
                          _completionKindStyle(c.kind);
                      final labelStyle = qudsMonoStyle(
                        size: 12,
                        color:
                            isSelected ? Colors.white : QudsColors.textPrimary,
                        weight: isSelected ? FontWeight.w600 : FontWeight.w400,
                      );
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: (_) {
                          if (_selectedCompletionIndex != i) {
                            setState(() => _selectedCompletionIndex = i);
                          }
                        },
                        child: InkWell(
                          key: Key('desktop_completion_${c.label}'),
                          canRequestFocus: false,
                          borderRadius: BorderRadius.circular(5),
                          onTap: () => _applyCompletion(c),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSelected ? activeBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            padding: const EdgeInsets.only(right: 8),
                            child: Row(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 90),
                                  width: 2.5,
                                  height: isSelected ? 16 : 0,
                                  margin:
                                      const EdgeInsets.only(left: 2, right: 6),
                                  decoration: BoxDecoration(
                                    color: QudsColors.sky,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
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
                                Expanded(
                                  child: RichText(
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    text: _buildMatchedLabelSpan(
                                      label: c.label,
                                      prefix: typedPrefix,
                                      baseStyle: labelStyle,
                                      matchColor: QudsColors.sky,
                                    ),
                                  ),
                                ),
                                if (c.detail.trim().isNotEmpty) ...[
                                  const SizedBox(width: 10),
                                  ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 128),
                                    child: Text(
                                      c.detail,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: isSelected
                                            ? QudsColors.textSecondary
                                            : QudsColors.textMuted,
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
                  decoration: const BoxDecoration(
                    color: Color(0xFF080D18),
                    border: Border(
                      top: BorderSide(color: borderColor, width: 0.8),
                    ),
                  ),
                  child: Row(
                    children: [
                      _miniKeycap('↑↓'),
                      const SizedBox(width: 4),
                      _miniKeycap('Tab'),
                      const SizedBox(width: 3),
                      _miniKeycap('↵'),
                      const SizedBox(width: 4),
                      _miniKeycap('Esc'),
                      const Spacer(),
                      Text(
                        '${selectedIdx + 1} / ${visible.length}',
                        style: qudsMonoStyle(
                          size: 9.5,
                          color: QudsColors.textMuted,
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
  Widget build(BuildContext context) {
    final lang = widget.controller.language;
    final text = widget.controller.text;
    final lineCount = text.isEmpty ? 1 : '\n'.allMatches(text).length + 1;
    final errCount = _diagnostics.where((d) => d.isError).length;
    final warnCount = _diagnostics.length - errCount;
    final gutterDigits = lineCount.toString().length.clamp(2, 6);
    final gutterWidth = (gutterDigits * 9.5 + 18.0).clamp(38.0, 80.0);
    final isDesktop = MediaQuery.of(context).size.width >= 700;
    _isDesktopLayout = isDesktop;
    final textScaler = MediaQuery.textScalerOf(context);
    final codeStyle = qudsMonoStyle(
      size: 13,
      color: QudsColors.textPrimary,
    ).copyWith(height: 1.55);

    return Column(
      children: [
        // 1. Smart Status & Action Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          color: QudsColors.chrome,
          child: Row(
            children: [
              // Language Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: lang.badgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: lang.badgeColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  lang.badgeLabel,
                  style: qudsMonoStyle(
                    size: 10.5,
                    color: lang.badgeColor,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Diagnostics Pill
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _diagnostics.isEmpty
                    ? null
                    : () => setState(
                          () => _showDiagnosticsPanel = !_showDiagnosticsPanel,
                        ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (errCount > 0
                            ? QudsColors.coral
                            : warnCount > 0
                                ? QudsColors.amber
                                : QudsColors.emerald)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        errCount > 0
                            ? Icons.error_outline_rounded
                            : warnCount > 0
                                ? Icons.warning_amber_rounded
                                : Icons.check_circle_outline_rounded,
                        size: 13,
                        color: errCount > 0
                            ? QudsColors.coral
                            : warnCount > 0
                                ? QudsColors.amber
                                : QudsColors.emerald,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        errCount > 0
                            ? '$errCount ${t('خطأ', 'err')}'
                            : warnCount > 0
                                ? '$warnCount ${t('تنبيه', 'warn')}'
                                : t('سليم', 'OK'),
                        style: qudsMonoStyle(
                          size: 10.5,
                          color: errCount > 0
                              ? QudsColors.coral
                              : warnCount > 0
                                  ? QudsColors.amber
                                  : QudsColors.emerald,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (widget.isDirty)
                QudsStatusPill(
                  label: t('معدّل', 'MODIFIED'),
                  color: QudsColors.amber,
                ),
              const Spacer(),
              if (lang.canFormat && !widget.readOnly)
                IconButton(
                  tooltip: t('تنسيق الكود', 'Format Code'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.auto_fix_high_rounded,
                      size: 18, color: QudsColors.sky),
                  onPressed: _formatDocument,
                ),
              if (widget.onOpenPackages != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: QudsColors.emerald,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: widget.onOpenPackages,
                  icon: const Icon(Icons.inventory_2_outlined, size: 15),
                  label: Text(
                    t('الحزم', 'Packages'),
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              if (widget.statusTrail.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  widget.statusTrail,
                  textDirection: TextDirection.ltr,
                  style: qudsMonoStyle(size: 10.5, color: QudsColors.textMuted),
                ),
              ],
            ],
          ),
        ),

        // 2. Expandable Diagnostics Drawer
        if (_showDiagnosticsPanel && _diagnostics.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxHeight: 130),
            color: const Color(0xFF140D12),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _diagnostics.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: QudsColors.divider),
              itemBuilder: (_, i) {
                final d = _diagnostics[i];
                return InkWell(
                  onTap: () => _jumpToLine(d.line),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Row(
                      children: [
                        Icon(
                          d.isError
                              ? Icons.error_rounded
                              : Icons.warning_rounded,
                          size: 14,
                          color:
                              d.isError ? QudsColors.coral : QudsColors.amber,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'L${d.line}:${d.column}',
                          textDirection: TextDirection.ltr,
                          style: qudsMonoStyle(
                              size: 11, color: QudsColors.textSecondary),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            d.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

        // 3. Context-Aware Autocomplete Strip (Mobile compact chips; Desktop uses cursor-anchored dropdown below)
        if (!isDesktop && _completions.isNotEmpty && !widget.readOnly)
          Container(
            height: 38,
            color: const Color(0xFF0A111D),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _completions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final c = _completions[i];
                final chipColor = _completionKindColor(c.kind);
                return ActionChip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: QudsColors.surface,
                  side: BorderSide(
                    color: chipColor.withValues(alpha: 0.38),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c.label,
                        textDirection: TextDirection.ltr,
                        style: qudsMonoStyle(
                          size: 11.5,
                          color: chipColor,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        c.detail,
                        style: const TextStyle(
                            fontSize: 10, color: QudsColors.textMuted),
                      ),
                    ],
                  ),
                  onPressed: () => _applyCompletion(c),
                );
              },
            ),
          ),

        // 4. Main Code Area with Synchronized Dynamic Line-Number Gutter & Desktop Floating Autocomplete
        Expanded(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Container(
                  color: const Color(0xFF05080F),
                  child: Stack(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Gutter
                          Container(
                            width: gutterWidth,
                            color: const Color(0xFF080D18),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: IgnorePointer(
                              child: SingleChildScrollView(
                                controller: _gutterScroll,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    for (var i = 1; i <= lineCount; i++)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: Text(
                                          '$i',
                                          style: qudsMonoStyle(
                                            size: 12.5,
                                            color: _diagnostics
                                                    .any((d) => d.line == i)
                                                ? QudsColors.coral
                                                : QudsColors.textMuted,
                                          ).copyWith(height: 1.55),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const VerticalDivider(
                              width: 1,
                              thickness: 1,
                              color: QudsColors.divider),
                          // Editable Highlighted Text
                          Expanded(
                            child: CallbackShortcuts(
                              bindings: {
                                if (!widget.readOnly)
                                  const SingleActivator(LogicalKeyboardKey.tab):
                                      () {
                                    if (_isDesktopPopupVisible) {
                                      final idx = _selectedCompletionIndex
                                          .clamp(0, _completions.length - 1);
                                      _applyCompletion(_completions[idx]);
                                    } else {
                                      _insertQuickKey('    ');
                                    }
                                  },
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 14),
                                child: TextField(
                                  controller: widget.controller,
                                  focusNode: _focusNode,
                                  scrollController: _codeScroll,
                                  readOnly: widget.readOnly,
                                  maxLines: null,
                                  expands: true,
                                  keyboardType: TextInputType.multiline,
                                  style: codeStyle,
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                  onChanged: widget.onChanged,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_isDesktopPopupVisible)
                        _buildDesktopCompletionPopup(
                          constraints: constraints,
                          gutterWidth: gutterWidth,
                          codeStyle: codeStyle,
                          textScaler: textScaler,
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),

        // 5. Adaptive Language Quick-Keys Toolbar
        if (!widget.readOnly)
          Container(
            height: 40,
            color: QudsColors.chrome,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: lang.quickKeys.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final k = lang.quickKeys[i];
                final display = k == '    ' ? 'TAB' : k.replaceAll('\n', '↵');
                return OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    side: const BorderSide(color: QudsColors.border),
                  ),
                  onPressed: () => _insertQuickKey(k),
                  child: Text(
                    display,
                    textDirection: TextDirection.ltr,
                    style: qudsMonoStyle(
                      size: 11.5,
                      color: QudsColors.textPrimary,
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
