/// Context-aware multi-language autocomplete engine shared across `Quds Studio`,
/// `Quds Web Control`, and `package:quds/editor_engine.dart`.
///
/// Pure Dart (zero `dart:io`, zero Flutter dependencies). Provides tailored
/// completions for Quds (`.quds`), QHTML (`.qhtml`), HTML (`.html`/`.svg`),
/// CSS/SCSS, JavaScript/TypeScript, JSON, YAML, SQL, Dart, `.env`, Markdown,
/// and Plain Text.
library;

import '../web/qhtml_lsp.dart' show qhtmlCompletions;
import 'editor_engine.dart';
import 'models.dart';

/// Supported document formats for [completeMultiLanguageDocument].
enum QudsDocumentLanguage {
  quds,
  qhtml,
  html,
  css,
  javascript,
  json,
  yaml,
  sql,
  dart,
  env,
  markdown,
  text;

  /// Infers a [QudsDocumentLanguage] from a file name or workspace path.
  static QudsDocumentLanguage fromFilePath(String path) {
    final lower = path.trim().toLowerCase();
    final base = lower.split(RegExp(r'[/\\]')).last;
    if (base == '.env' || base.startsWith('.env.') || base.endsWith('.env')) {
      return QudsDocumentLanguage.env;
    }
    final dot = base.lastIndexOf('.');
    final ext = dot >= 0 ? base.substring(dot + 1) : '';
    return switch (ext) {
      'quds' => QudsDocumentLanguage.quds,
      'qhtml' => QudsDocumentLanguage.qhtml,
      'html' || 'htm' || 'svg' || 'xml' => QudsDocumentLanguage.html,
      'css' || 'scss' => QudsDocumentLanguage.css,
      'js' ||
      'mjs' ||
      'cjs' ||
      'ts' ||
      'jsx' ||
      'tsx' =>
        QudsDocumentLanguage.javascript,
      'json' => QudsDocumentLanguage.json,
      'yaml' || 'yml' => QudsDocumentLanguage.yaml,
      'sql' => QudsDocumentLanguage.sql,
      'dart' => QudsDocumentLanguage.dart,
      'md' || 'markdown' => QudsDocumentLanguage.markdown,
      _ => QudsDocumentLanguage.text,
    };
  }
}

/// Maps short kind tags (`tag`, `attr`, `val`, `fn`, `kw`, `mod`, `key`, `var`,
/// `snippet`, or [QudsCompletionKind] enum names) to [QudsCompletionKind].
QudsCompletionKind qudsCompletionKindFromCode(String code) => switch (code) {
      'tag' => QudsCompletionKind.tag,
      'attr' || 'attribute' => QudsCompletionKind.attribute,
      'val' || 'value' => QudsCompletionKind.value,
      'fn' || 'function' => QudsCompletionKind.function,
      'method' => QudsCompletionKind.method,
      'kw' || 'keyword' => QudsCompletionKind.keyword,
      'mod' || 'module' => QudsCompletionKind.module,
      'key' || 'property' => QudsCompletionKind.property,
      'field' => QudsCompletionKind.field,
      'var' || 'variable' => QudsCompletionKind.variable,
      'classType' || 'class' => QudsCompletionKind.classType,
      'section' => QudsCompletionKind.section,
      'constant' => QudsCompletionKind.constant,
      'snippet' => QudsCompletionKind.snippet,
      _ => QudsCompletionKind.snippet,
    };

/// Returns `true` when the text immediately preceding [offset] represents an
/// active typing trigger (an identifier prefix or language-specific trigger
/// like `.`, `<`, `</`, `::`, `quds:`, `@`, `var(--`, CSS/YAML property `: `,
/// or an open HTML tag attribute position) so the autocomplete popup opens
/// ONLY when the user is actively typing with meaningful context—never on a
/// blank line or mere cursor click.
bool shouldAutoTriggerCompletion(
  String source,
  int offset,
  QudsDocumentLanguage language,
) {
  final clamped = offset.clamp(0, source.length);
  if (clamped == 0) return false;
  final prevChar = source[clamped - 1];
  if (prevChar == '\n' || prevChar == '\r') return false;

  final before = source.substring(0, clamped);
  final lineStart = before.lastIndexOf('\n') + 1;
  final currentLine = before.substring(lineStart);
  if (currentLine.trim().isEmpty) return false;

  // Never auto-pop inside a line comment
  final trimmedLeft = currentLine.trimLeft();
  if ((language == QudsDocumentLanguage.quds ||
          language == QudsDocumentLanguage.yaml ||
          language == QudsDocumentLanguage.env) &&
      trimmedLeft.startsWith('#')) {
    return false;
  }
  if ((language == QudsDocumentLanguage.javascript ||
          language == QudsDocumentLanguage.dart) &&
      trimmedLeft.startsWith('//')) {
    return false;
  }
  if (language == QudsDocumentLanguage.sql && trimmedLeft.startsWith('--')) {
    return false;
  }

  // Trailing identifier / word prefix (works across all 12 formats)
  if (RegExp(r'[A-Za-z0-9_$]$').hasMatch(currentLine)) {
    // Avoid popping on standalone numbers like `42` or `3.14`
    final m = RegExp(r'([A-Za-z0-9_$-]+)$').firstMatch(currentLine);
    final tok = m?.group(1) ?? '';
    if (RegExp(r'^\d+$').hasMatch(tok)) return false;
    return true;
  }

  // Member dot / Quds section / Quds import / decorator triggers
  if (currentLine.endsWith('.') ||
      currentLine.endsWith('::') ||
      currentLine.endsWith('@') ||
      currentLine.endsWith('quds:')) {
    return true;
  }

  // Quoted asset / import path triggers
  if (language == QudsDocumentLanguage.quds &&
      RegExp(r'(?:use\s+|import\s+|assets/|sfx\(|preset\()["\x27]?$')
          .hasMatch(currentLine)) {
    return true;
  }

  // HTML / QHTML triggers: `<`, `</`, `{{`, `{%`, or attribute space inside `<tag `
  if (language == QudsDocumentLanguage.html ||
      language == QudsDocumentLanguage.qhtml) {
    if (currentLine.endsWith('<') ||
        currentLine.endsWith('</') ||
        currentLine.endsWith('{{') ||
        currentLine.endsWith('{{ ') ||
        currentLine.endsWith('{%') ||
        currentLine.endsWith('{% ') ||
        currentLine.endsWith('-')) {
      return true;
    }
    // Attribute completion right after space inside an unclosed `<tag ... `
    final lastLt = currentLine.lastIndexOf('<');
    final lastGt = currentLine.lastIndexOf('>');
    if (lastLt >= 0 && lastLt > lastGt && currentLine.endsWith(' ')) {
      return true;
    }
  }

  // CSS property value triggers: `display: `, `var(--`, `:`
  if (language == QudsDocumentLanguage.css) {
    if (currentLine.endsWith('var(--') ||
        currentLine.endsWith('--') ||
        RegExp(r'[A-Za-z-]+\s*:\s*$').hasMatch(currentLine)) {
      return true;
    }
  }

  // YAML / JSON / ENV key-value triggers
  if (language == QudsDocumentLanguage.yaml ||
      language == QudsDocumentLanguage.json) {
    if (RegExp(r'["A-Za-z0-9_-]+\s*:\s*$').hasMatch(currentLine)) {
      return true;
    }
  }
  if (language == QudsDocumentLanguage.env &&
      RegExp(r'[A-Z0-9_]+=$').hasMatch(currentLine)) {
    return true;
  }

  return false;
}

/// Extracts the typed prefix immediately before [offset] for visual highlight
/// inside the IDE autocomplete dropdown.
String extractCompletionPrefix(String source, int offset) {
  final clamped = offset.clamp(0, source.length);
  final before = source.substring(0, clamped);
  final lineStart = before.lastIndexOf('\n') + 1;
  final currentLine = before.substring(lineStart);
  final m = RegExp(r'([</@#-]*[A-Za-z0-9_$-]+)$').firstMatch(currentLine);
  return m?.group(1) ?? '';
}

/// Computes rich, context-aware autocomplete suggestions at UTF-16 [offset]
/// for any supported document format (`.quds`, `.qhtml`, `.html`, `.css`,
/// `.js`/`.ts`, `.json`, `.yaml`, `.sql`, `.dart`, `.env`, `.md`, `.txt`).
List<QudsCompletionItem> completeMultiLanguageDocument(
  String source,
  int offset,
  QudsDocumentLanguage language, {
  String filePath = '<file>',
  QudsEditorEngine? qudsEngine,
}) {
  final raw = _computeRawCompletions(
    source,
    offset,
    language,
    filePath: filePath,
    qudsEngine: qudsEngine,
  );
  return [
    for (final s in raw)
      QudsCompletionItem(
        label: s.label,
        insertText: s.insertText,
        kind: qudsCompletionKindFromCode(s.kind),
        detail: s.detail,
        isSnippet: s.kind == 'snippet' || s.cursorOffset != null,
        replaceLength: s.replaceLength,
        cursorOffset: s.cursorOffset,
      ),
  ];
}

class _RawSuggestion {
  const _RawSuggestion({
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
  final String kind;
  final int? replaceLength;
  final int? cursorOffset;

  _RawSuggestion withReplaceLength(int length) => _RawSuggestion(
        label: label,
        insertText: insertText,
        detail: detail,
        kind: kind,
        replaceLength: length,
        cursorOffset: cursorOffset,
      );
}

List<_RawSuggestion> _computeRawCompletions(
  String source,
  int offset,
  QudsDocumentLanguage language, {
  String filePath = '<file>',
  QudsEditorEngine? qudsEngine,
}) {
  final clamped = offset.clamp(0, source.length);
  final before = source.substring(0, clamped);
  final lineStart = before.lastIndexOf('\n') + 1;
  final currentLine = before.substring(lineStart);

  switch (language) {
    case QudsDocumentLanguage.quds:
      return _completeQuds(source, clamped, currentLine, filePath,
          qudsEngine: qudsEngine);
    case QudsDocumentLanguage.qhtml:
      return _completeMarkup(
        source,
        clamped,
        before,
        currentLine,
        isQhtml: true,
        filePath: filePath,
      );
    case QudsDocumentLanguage.html:
      return _completeMarkup(
        source,
        clamped,
        before,
        currentLine,
        isQhtml: false,
        filePath: filePath,
      );
    case QudsDocumentLanguage.javascript:
      return _completeJavaScript(
          source, clamped, before, currentLine, filePath);
    case QudsDocumentLanguage.css:
      return _completeCss(source, clamped, before, currentLine);
    case QudsDocumentLanguage.yaml:
      return _completeYaml(source, clamped, before, currentLine, filePath);
    case QudsDocumentLanguage.json:
      return _completeJson(source, clamped, before, currentLine, filePath);
    case QudsDocumentLanguage.sql:
      return _completeSql(source, clamped, before, currentLine);
    case QudsDocumentLanguage.dart:
      return _completeDart(source, clamped, before, currentLine);
    case QudsDocumentLanguage.env:
      return _completeEnv(currentLine);
    case QudsDocumentLanguage.markdown:
      return _completeMarkdown(currentLine);
    case QudsDocumentLanguage.text:
      return _completePlainText(source, currentLine);
  }
}

// ---------------------------------------------------------------------------
// Shared Filtering & Helpers
// ---------------------------------------------------------------------------

List<_RawSuggestion> _rankAndFilter(
  Iterable<_RawSuggestion> items,
  String prefix, {
  int limit = 16,
  int? replaceLength,
}) {
  final lowPrefix = prefix.toLowerCase();
  final exact = <_RawSuggestion>[];
  final starts = <_RawSuggestion>[];
  final contains = <_RawSuggestion>[];
  final seen = <String>{};

  for (final raw in items) {
    if (!seen.add(raw.label)) continue;
    final item = replaceLength != null && raw.replaceLength == null
        ? raw.withReplaceLength(replaceLength)
        : raw;
    if (lowPrefix.isEmpty) {
      starts.add(item);
      continue;
    }
    final lowLabel = item.label.toLowerCase();
    final lowStripped = lowLabel.replaceFirst(RegExp(r'^[<@:#./-]+'), '');
    if (lowLabel == lowPrefix || lowStripped == lowPrefix) {
      exact.add(item);
    } else if (lowLabel.startsWith(lowPrefix) ||
        lowStripped.startsWith(lowPrefix)) {
      starts.add(item);
    } else if (lowLabel.contains(lowPrefix) ||
        item.detail.toLowerCase().contains(lowPrefix)) {
      contains.add(item);
    }
  }
  return [...exact, ...starts, ...contains].take(limit).toList();
}

String _trailingIdent(String line, {String pattern = r'([A-Za-z0-9_$-]*)$'}) {
  return RegExp(pattern).firstMatch(line)?.group(1) ?? '';
}

// ---------------------------------------------------------------------------
// 1. Quds (.quds)
// ---------------------------------------------------------------------------

List<_RawSuggestion> _completeQuds(
  String source,
  int offset,
  String currentLine,
  String filePath, {
  QudsEditorEngine? qudsEngine,
}) {
  final prefix = _trailingIdent(currentLine, pattern: r'([A-Za-z0-9_@:./-]*)$');
  final results = <_RawSuggestion>[];
  try {
    final engine = qudsEngine ?? QudsEditorEngine();
    final raw = engine.completeAt(source, offset, file: filePath);
    for (final c in raw.take(16)) {
      results.add(_RawSuggestion(
        label: c.label,
        insertText: c.insertText,
        detail: c.detail ?? c.kind.name,
        kind: c.kind.name,
        replaceLength: c.replaceLength,
        cursorOffset: c.cursorOffset,
      ));
    }
  } catch (_) {}

  const webSnippets = <_RawSuggestion>[
    _RawSuggestion(
      label: 'use quds:web as web',
      insertText: 'use quds:web as web',
      detail: 'Import Quds Web SDK',
      kind: 'mod',
    ),
    _RawSuggestion(
      label: 'use quds:startup as s',
      insertText: 'use quds:startup as s',
      detail: 'Import startup hook helpers',
      kind: 'mod',
    ),
    _RawSuggestion(
      label: 'use framework.db as db',
      insertText: 'use framework.db as db',
      detail: 'Import framework DB module',
      kind: 'mod',
    ),
    _RawSuggestion(
      label: 'onGet(req, res)',
      insertText:
          'onGet(req: Object, res: Object):\n    return map:\n        "ok": true',
      detail: 'HTTP GET handler',
      kind: 'snippet',
    ),
    _RawSuggestion(
      label: 'onPost(req, res)',
      insertText:
          'onPost(req: Object, res: Object):\n    return map:\n        "ok": true',
      detail: 'HTTP POST handler',
      kind: 'snippet',
    ),
  ];

  if (results.isEmpty) {
    return _rankAndFilter(webSnippets, prefix, replaceLength: prefix.length);
  }
  final seen = {for (final r in results) r.label};
  for (final s
      in _rankAndFilter(webSnippets, prefix, replaceLength: prefix.length)) {
    if (seen.add(s.label)) results.add(s);
  }
  return results.take(14).toList();
}

// ---------------------------------------------------------------------------
// 2. HTML (.html / .htm / .svg / .xml) & QHTML (.qhtml)
// ---------------------------------------------------------------------------

const _voidHtmlTags = <String>{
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

class _HtmlTagSpec {
  const _HtmlTagSpec(
    this.tag,
    this.detail, {
    this.snippet,
    this.cursorDelta,
  });

  final String tag;
  final String detail;
  final String? snippet;
  final int? cursorDelta;

  _RawSuggestion toSuggestion({required int replaceLength}) {
    if (snippet != null) {
      return _RawSuggestion(
        label: '<$tag>',
        insertText: snippet!,
        detail: detail,
        kind: 'tag',
        replaceLength: replaceLength,
        cursorOffset: cursorDelta,
      );
    }
    if (_voidHtmlTags.contains(tag)) {
      final text = '<$tag />';
      return _RawSuggestion(
        label: '<$tag>',
        insertText: text,
        detail: detail,
        kind: 'tag',
        replaceLength: replaceLength,
        cursorOffset: tag.length + 2,
      );
    }
    final open = '<$tag>';
    final text = '$open</$tag>';
    return _RawSuggestion(
      label: '<$tag>',
      insertText: text,
      detail: detail,
      kind: 'tag',
      replaceLength: replaceLength,
      cursorOffset: open.length,
    );
  }
}

const _html5TagSpecs = <_HtmlTagSpec>[
  // Document & Head
  _HtmlTagSpec('html', 'HTML root element',
      snippet: '<html lang="ar" dir="rtl">\n  \n</html>', cursorDelta: 29),
  _HtmlTagSpec('head', 'Document metadata container'),
  _HtmlTagSpec('meta', 'Metadata tag',
      snippet: '<meta name="" content="" />', cursorDelta: 12),
  _HtmlTagSpec('title', 'Document title'),
  _HtmlTagSpec('link', 'External stylesheet / icon link',
      snippet: '<link rel="stylesheet" href="" />', cursorDelta: 29),
  _HtmlTagSpec('style', 'Embedded CSS block',
      snippet: '<style>\n  \n</style>', cursorDelta: 10),
  _HtmlTagSpec('script', 'Embedded or external JS script',
      snippet: '<script>\n  \n</script>', cursorDelta: 11),
  _HtmlTagSpec('body', 'Document body'),
  // Structural & Semantic
  _HtmlTagSpec('div', 'Generic block container'),
  _HtmlTagSpec('span', 'Generic inline container'),
  _HtmlTagSpec('header', 'Page or section header'),
  _HtmlTagSpec('nav', 'Navigation links block'),
  _HtmlTagSpec('main', 'Main document content'),
  _HtmlTagSpec('section', 'Thematic content section'),
  _HtmlTagSpec('article', 'Self-contained article'),
  _HtmlTagSpec('aside', 'Sidebar or complementary content'),
  _HtmlTagSpec('footer', 'Page or section footer'),
  // Typography
  _HtmlTagSpec('h1', 'Heading level 1'),
  _HtmlTagSpec('h2', 'Heading level 2'),
  _HtmlTagSpec('h3', 'Heading level 3'),
  _HtmlTagSpec('h4', 'Heading level 4'),
  _HtmlTagSpec('h5', 'Heading level 5'),
  _HtmlTagSpec('h6', 'Heading level 6'),
  _HtmlTagSpec('p', 'Paragraph'),
  _HtmlTagSpec('a', 'Hyperlink anchor',
      snippet: '<a href=""></a>', cursorDelta: 9),
  _HtmlTagSpec('strong', 'Strong emphasis (bold)'),
  _HtmlTagSpec('em', 'Emphasis (italic)'),
  _HtmlTagSpec('small', 'Smaller side-comment text'),
  _HtmlTagSpec('code', 'Inline code fragment'),
  _HtmlTagSpec('pre', 'Preformatted text block'),
  _HtmlTagSpec('blockquote', 'Block quotation'),
  _HtmlTagSpec('br', 'Line break', snippet: '<br />', cursorDelta: 6),
  _HtmlTagSpec('hr', 'Thematic divider', snippet: '<hr />', cursorDelta: 6),
  // Lists
  _HtmlTagSpec('ul', 'Unordered bulleted list'),
  _HtmlTagSpec('ol', 'Ordered numbered list'),
  _HtmlTagSpec('li', 'List item'),
  // Forms & Interactive
  _HtmlTagSpec('form', 'HTML form',
      snippet: '<form method="POST" action="">\n  \n</form>', cursorDelta: 28),
  _HtmlTagSpec('input', 'Form input control',
      snippet: '<input type="text" name="" placeholder="" />', cursorDelta: 25),
  _HtmlTagSpec('button', 'Clickable button',
      snippet: '<button type="button"></button>', cursorDelta: 22),
  _HtmlTagSpec('label', 'Form field label',
      snippet: '<label for=""></label>', cursorDelta: 12),
  _HtmlTagSpec('textarea', 'Multi-line text input',
      snippet: '<textarea name="" rows="4"></textarea>', cursorDelta: 16),
  _HtmlTagSpec('select', 'Dropdown select menu',
      snippet: '<select name="">\n  <option value=""></option>\n</select>',
      cursorDelta: 14),
  _HtmlTagSpec('option', 'Dropdown option',
      snippet: '<option value=""></option>', cursorDelta: 15),
  _HtmlTagSpec('fieldset', 'Group of form controls'),
  _HtmlTagSpec('legend', 'Fieldset caption'),
  _HtmlTagSpec('details', 'Disclosure widget'),
  _HtmlTagSpec('summary', 'Disclosure heading'),
  _HtmlTagSpec('dialog', 'Modal / dialog element'),
  // Tables
  _HtmlTagSpec('table', 'Data table'),
  _HtmlTagSpec('thead', 'Table header group'),
  _HtmlTagSpec('tbody', 'Table body group'),
  _HtmlTagSpec('tfoot', 'Table footer group'),
  _HtmlTagSpec('tr', 'Table row'),
  _HtmlTagSpec('th', 'Table header cell'),
  _HtmlTagSpec('td', 'Table data cell'),
  // Media & Graphics
  _HtmlTagSpec('img', 'Image element',
      snippet: '<img src="" alt="" loading="lazy" />', cursorDelta: 10),
  _HtmlTagSpec('figure', 'Self-contained media figure'),
  _HtmlTagSpec('figcaption', 'Caption for figure'),
  _HtmlTagSpec('picture', 'Responsive image container'),
  _HtmlTagSpec('video', 'Video player',
      snippet: '<video src="" controls></video>', cursorDelta: 12),
  _HtmlTagSpec('audio', 'Audio player',
      snippet: '<audio src="" controls></audio>', cursorDelta: 12),
  _HtmlTagSpec('source', 'Media source',
      snippet: '<source src="" type="" />', cursorDelta: 13),
  _HtmlTagSpec('iframe', 'Inline frame',
      snippet: '<iframe src="" title=""></iframe>', cursorDelta: 13),
  _HtmlTagSpec('canvas', '2D/WebGL drawing canvas',
      snippet: '<canvas id="" width="400" height="300"></canvas>',
      cursorDelta: 12),
  _HtmlTagSpec('svg', 'Inline SVG graphic',
      snippet: '<svg viewBox="0 0 24 24" width="24" height="24"></svg>',
      cursorDelta: 48),
  _HtmlTagSpec('template', 'Reusable HTML template fragment'),
];

const _tagSpecificAttrs = <String, List<(String, String, String)>>{
  'a': [
    ('href', 'href=""', 'Link destination URL'),
    ('target', 'target="_blank"', 'Browsing context target'),
    ('rel', 'rel="noopener noreferrer"', 'Link relationship'),
    ('download', 'download=""', 'Prompt file download'),
  ],
  'input': [
    ('type', 'type="text"', 'Input type (text, email, password...)'),
    ('name', 'name=""', 'Form field name'),
    ('value', 'value=""', 'Default or current value'),
    ('placeholder', 'placeholder=""', 'Hint placeholder text'),
    ('required', 'required', 'Field is required'),
    ('disabled', 'disabled', 'Disable input control'),
    ('readonly', 'readonly', 'Read-only input'),
    ('autocomplete', 'autocomplete="off"', 'Autofill hint'),
    ('min', 'min=""', 'Minimum value'),
    ('max', 'max=""', 'Maximum value'),
    ('step', 'step=""', 'Numeric step increment'),
    ('pattern', 'pattern=""', 'Regex validation pattern'),
    ('accept', 'accept="image/*"', 'Accepted file MIME types'),
    ('checked', 'checked', 'Checked state (checkbox/radio)'),
  ],
  'form': [
    ('action', 'action=""', 'Form submission URL'),
    ('method', 'method="POST"', 'HTTP method (GET / POST)'),
    ('enctype', 'enctype="multipart/form-data"', 'Form encoding type'),
    ('novalidate', 'novalidate', 'Skip browser validation'),
    ('autocomplete', 'autocomplete="on"', 'Form autofill behavior'),
  ],
  'button': [
    ('type', 'type="button"', 'button | submit | reset'),
    ('disabled', 'disabled', 'Disable button'),
    ('name', 'name=""', 'Submitted button name'),
    ('value', 'value=""', 'Submitted button value'),
  ],
  'img': [
    ('src', 'src=""', 'Image URL'),
    ('alt', 'alt=""', 'Accessible alternative text'),
    ('width', 'width=""', 'Intrinsic width'),
    ('height', 'height=""', 'Intrinsic height'),
    ('loading', 'loading="lazy"', 'lazy | eager'),
    ('srcset', 'srcset=""', 'Responsive image sources'),
  ],
  'script': [
    ('src', 'src=""', 'External JS file URL'),
    ('type', 'type="module"', 'Script MIME / module type'),
    ('defer', 'defer', 'Execute after HTML parse'),
    ('async', 'async', 'Load asynchronously'),
  ],
  'link': [
    ('rel', 'rel="stylesheet"', 'Resource relationship'),
    ('href', 'href=""', 'Linked resource URL'),
    ('type', 'type="text/css"', 'MIME type'),
    ('media', 'media=""', 'Media query condition'),
  ],
  'meta': [
    ('charset', 'charset="UTF-8"', 'Character encoding'),
    ('name', 'name="viewport"', 'Metadata key name'),
    ('content', 'content=""', 'Metadata value'),
    ('property', 'property="og:title"', 'OpenGraph property'),
  ],
  'textarea': [
    ('name', 'name=""', 'Form field name'),
    ('rows', 'rows="4"', 'Visible text rows'),
    ('cols', 'cols="40"', 'Visible column width'),
    ('placeholder', 'placeholder=""', 'Hint placeholder'),
    ('required', 'required', 'Required field'),
  ],
  'select': [
    ('name', 'name=""', 'Form field name'),
    ('multiple', 'multiple', 'Allow multiple selections'),
    ('required', 'required', 'Required field'),
  ],
  'label': [
    ('for', 'for=""', 'Target input element id'),
  ],
  'iframe': [
    ('src', 'src=""', 'Embedded document URL'),
    ('title', 'title=""', 'Accessible iframe title'),
    ('sandbox', 'sandbox=""', 'Iframe security restrictions'),
    ('loading', 'loading="lazy"', 'Deferred loading'),
  ],
};

const _globalHtmlAttrs = <(String, String, String)>[
  ('class', 'class=""', 'CSS class list'),
  ('id', 'id=""', 'Unique element ID'),
  ('style', 'style=""', 'Inline CSS styles'),
  ('dir', 'dir="rtl"', 'Text direction (rtl / ltr / auto)'),
  ('lang', 'lang="ar"', 'Element language code'),
  ('title', 'title=""', 'Tooltip advisory text'),
  ('hidden', 'hidden', 'Hide element from rendering'),
  ('tabindex', 'tabindex="0"', 'Keyboard focus order'),
  ('role', 'role=""', 'ARIA accessibility role'),
  ('aria-label', 'aria-label=""', 'Accessible label'),
  ('data-', 'data-=""', 'Custom data attribute'),
  ('onclick', 'onclick=""', 'Click event handler'),
  ('oninput', 'oninput=""', 'Input event handler'),
  ('onchange', 'onchange=""', 'Change event handler'),
  ('onsubmit', 'onsubmit=""', 'Form submit handler'),
  // Quds Live reactivity attributes
  ('q-get', 'q-get="/api/"', 'Quds Live GET partial'),
  ('q-post', 'q-post="/api/"', 'Quds Live POST partial'),
  ('q-put', 'q-put="/api/"', 'Quds Live PUT partial'),
  ('q-delete', 'q-delete="/api/"', 'Quds Live DELETE partial'),
  ('q-target', 'q-target="#content"', 'Quds Live target DOM selector'),
  ('q-swap', 'q-swap="innerHTML"', 'DOM swap strategy'),
  ('q-trigger', 'q-trigger="click"', 'Event trigger expression'),
  ('q-sse', 'q-sse="/events"', 'Live SSE stream endpoint'),
  ('q-confirm', 'q-confirm="Are you sure?"', 'Confirmation dialog message'),
];

const _attrValueOptions = <String, List<String>>{
  'type': [
    'text',
    'email',
    'password',
    'number',
    'tel',
    'url',
    'search',
    'date',
    'time',
    'checkbox',
    'radio',
    'file',
    'hidden',
    'submit',
    'button',
    'reset',
    'module',
    'text/javascript',
    'text/css',
  ],
  'method': ['POST', 'GET', 'DIALOG'],
  'target': ['_blank', '_self', '_parent', '_top'],
  'rel': [
    'stylesheet',
    'noopener noreferrer',
    'icon',
    'preconnect',
    'preload',
    'canonical',
  ],
  'dir': ['rtl', 'ltr', 'auto'],
  'loading': ['lazy', 'eager'],
  'autocomplete': ['on', 'off', 'name', 'email', 'username', 'new-password'],
  'enctype': [
    'multipart/form-data',
    'application/x-www-form-urlencoded',
    'text/plain',
  ],
  'q-swap': [
    'innerHTML',
    'outerHTML',
    'beforeend',
    'afterbegin',
    'afterend',
    'beforebegin',
    'none',
  ],
  'q-trigger': ['click', 'submit', 'change', 'input delay:300ms', 'load'],
};

bool _isInsideEmbeddedBlock(String before, String tagName) {
  final openRe = RegExp('<$tagName\\b[^>]*>', caseSensitive: false);
  final closeRe = RegExp('</$tagName\\s*>', caseSensitive: false);
  final opens = openRe.allMatches(before).toList();
  if (opens.isEmpty) return false;
  final lastOpenEnd = opens.last.end;
  final closes = closeRe.allMatches(before).toList();
  if (closes.isEmpty) return true;
  return closes.last.end < lastOpenEnd;
}

bool _isInsideQhtmlCodeBlock(String before) {
  // Check frontmatter --- ... ---
  final trimmedStart = before.trimLeft();
  if (trimmedStart.startsWith('---')) {
    final fmMatches =
        RegExp(r'^---[ \t]*$', multiLine: true).allMatches(before).toList();
    if (fmMatches.length == 1) return true;
  }
  // Check <?quds ... ?>
  final lastPhpOpen = before.lastIndexOf('<?quds');
  final lastPhpClose = before.lastIndexOf('?>');
  if (lastPhpOpen != -1 && lastPhpClose < lastPhpOpen) return true;
  // Check {{ ... }}
  final lastMustacheOpen = before.lastIndexOf('{{');
  final lastMustacheClose = before.lastIndexOf('}}');
  if (lastMustacheOpen != -1 && lastMustacheClose < lastMustacheOpen) {
    return true;
  }
  return false;
}

String? _findInnermostUnclosedTag(String before) {
  final tagRe = RegExp(r'<(/?)([A-Za-z][A-Za-z0-9-]*)([^>]*)>');
  final stack = <String>[];
  for (final m in tagRe.allMatches(before)) {
    final isClose = m.group(1) == '/';
    final name = m.group(2)!.toLowerCase();
    final rest = m.group(3) ?? '';
    final selfClosing = rest.trimRight().endsWith('/');
    if (isClose) {
      for (var i = stack.length - 1; i >= 0; i--) {
        if (stack[i] == name) {
          stack.removeRange(i, stack.length);
          break;
        }
      }
    } else if (!selfClosing && !_voidHtmlTags.contains(name)) {
      stack.add(name);
    }
  }
  return stack.isEmpty ? null : stack.last;
}

List<_RawSuggestion> _completeMarkup(
  String source,
  int offset,
  String before,
  String currentLine, {
  required bool isQhtml,
  required String filePath,
}) {
  // 1. Embedded <script> block -> delegate directly to JavaScript/DOM engine!
  if (_isInsideEmbeddedBlock(before, 'script')) {
    return _completeJavaScript(source, offset, before, currentLine, filePath);
  }
  // 2. Embedded <style> block -> delegate directly to CSS engine!
  if (_isInsideEmbeddedBlock(before, 'style')) {
    return _completeCss(source, offset, before, currentLine);
  }
  // 3. QHTML frontmatter / <?quds ... ?> / {{ ... }} -> Quds + QHTML engine!
  if (isQhtml && _isInsideQhtmlCodeBlock(before)) {
    final line0 = '\n'.allMatches(before).length;
    final col0 = offset - (before.lastIndexOf('\n') + 1);
    final results = <_RawSuggestion>[];
    try {
      final raw = qhtmlCompletions(source, line0, col0);
      for (final c in raw.take(12)) {
        results.add(_RawSuggestion(
          label: '${c['label'] ?? ''}',
          insertText: '${c['insertText'] ?? c['label'] ?? ''}',
          detail: '${c['detail'] ?? 'qhtml'}',
          kind: 'fn',
        ));
      }
    } catch (_) {}
    if (results.isNotEmpty) return results;
    return _completeQuds(source, offset, currentLine, filePath);
  }

  // 4. Closing tag context: `</` or `</di`
  final closeMatch = RegExp(r'</([A-Za-z0-9-]*)$').firstMatch(before);
  if (closeMatch != null) {
    final prefix = closeMatch.group(1) ?? '';
    final replaceLen = closeMatch.group(0)!.length;
    final unclosed = _findInnermostUnclosedTag(
      before.substring(0, closeMatch.start),
    );
    final items = <_RawSuggestion>[];
    if (unclosed != null) {
      items.add(_RawSuggestion(
        label: '</$unclosed>',
        insertText: '</$unclosed>',
        detail: 'Close <$unclosed>',
        kind: 'tag',
        replaceLength: replaceLen,
      ));
    }
    for (final spec in _html5TagSpecs) {
      if (!_voidHtmlTags.contains(spec.tag) && spec.tag != unclosed) {
        items.add(_RawSuggestion(
          label: '</${spec.tag}>',
          insertText: '</${spec.tag}>',
          detail: 'Close <${spec.tag}>',
          kind: 'tag',
          replaceLength: replaceLen,
        ));
      }
    }
    return _rankAndFilter(items, prefix, replaceLength: replaceLen);
  }

  // 5. Inspect if cursor is inside an open `<tag ...` (before closing `>`).
  final lastLt = before.lastIndexOf('<');
  final lastGt = before.lastIndexOf('>');
  if (lastLt > lastGt) {
    final insideTag = before.substring(lastLt);
    // 5a. Typing tag name directly right after `<`: e.g., `<`, `<d`, `<sec`
    final tagNameOnly = RegExp(r'^<([A-Za-z0-9-]*)$').firstMatch(insideTag);
    if (tagNameOnly != null) {
      final prefix = tagNameOnly.group(1) ?? '';
      final replaceLen = insideTag.length;
      final items = <_RawSuggestion>[
        for (final spec in _html5TagSpecs)
          spec.toSuggestion(replaceLength: replaceLen),
        if (isQhtml)
          _RawSuggestion(
            label: '<?quds ?>',
            insertText: '<?quds\n  \n?>',
            detail: 'Embedded Quds block',
            kind: 'snippet',
            replaceLength: replaceLen,
            cursorOffset: 9,
          ),
      ];
      return _rankAndFilter(items, prefix, replaceLength: replaceLen);
    }

    // 5b. Inside attribute value quotes: e.g., `<input type="te`
    final attrValMatch =
        RegExp(r'([A-Za-z0-9_-]+)\s*=\s*"([^"]*)$').firstMatch(insideTag);
    if (attrValMatch != null) {
      final attrName = attrValMatch.group(1)!.toLowerCase();
      final valPrefix = attrValMatch.group(2) ?? '';
      final options = _attrValueOptions[attrName];
      if (options != null) {
        final items = [
          for (final opt in options)
            _RawSuggestion(
              label: opt,
              insertText: opt,
              detail: '$attrName value',
              kind: 'val',
              replaceLength: valPrefix.length,
            ),
        ];
        return _rankAndFilter(items, valPrefix,
            replaceLength: valPrefix.length);
      }
    }

    // 5c. Inside opening tag attribute position: e.g., `<a hr` or `<button q-`
    final openTagMatch =
        RegExp(r'^<([A-Za-z][A-Za-z0-9-]*)\s+').firstMatch(insideTag);
    if (openTagMatch != null) {
      final tagName = openTagMatch.group(1)!.toLowerCase();
      final attrPrefix =
          _trailingIdent(insideTag, pattern: r'([A-Za-z0-9_-]*)$');
      final specific = _tagSpecificAttrs[tagName] ?? const [];
      final items = <_RawSuggestion>[];
      for (final (name, insert, detail) in [...specific, ..._globalHtmlAttrs]) {
        final quoteIdx = insert.indexOf('""');
        items.add(_RawSuggestion(
          label: name,
          insertText: insert,
          detail: detail,
          kind: 'attr',
          replaceLength: attrPrefix.length,
          cursorOffset: quoteIdx != -1 ? quoteIdx + 1 : insert.length,
        ));
      }
      return _rankAndFilter(items, attrPrefix,
          replaceLength: attrPrefix.length);
    }
  }

  // 6. General HTML / QHTML document body context
  final prefix = _trailingIdent(currentLine, pattern: r'([!A-Za-z0-9_{%-]*)$');
  final items = <_RawSuggestion>[
    if (!isQhtml)
      _RawSuggestion(
        label: '!html5',
        insertText:
            '<!DOCTYPE html>\n<html lang="ar" dir="rtl">\n<head>\n  <meta charset="UTF-8" />\n  <meta name="viewport" content="width=device-width, initial-scale=1.0" />\n  <title>Document</title>\n</head>\n<body>\n  \n</body>\n</html>',
        detail: 'HTML5 document boilerplate',
        kind: 'snippet',
        replaceLength: prefix.length,
        cursorOffset: 194,
      ),
    if (isQhtml) ...[
      _RawSuggestion(
        label: '{{ expr }}',
        insertText: '{{  }}',
        detail: 'QHTML expression output',
        kind: 'snippet',
        replaceLength: prefix.length,
        cursorOffset: 3,
      ),
      _RawSuggestion(
        label: '{% for %}',
        insertText: '{% for item in items %}\n  {{ item }}\n{% endfor %}',
        detail: 'QHTML loop block',
        kind: 'snippet',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: '{% if %}',
        insertText: '{% if condition %}\n  \n{% endif %}',
        detail: 'QHTML conditional block',
        kind: 'snippet',
        replaceLength: prefix.length,
        cursorOffset: 21,
      ),
      _RawSuggestion(
        label: '{% include %}',
        insertText: '{% include "@framework/components/alert.qhtml" %}',
        detail: 'Include reusable QHTML component',
        kind: 'snippet',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: '<?quds ?>',
        insertText: '<?quds\n  \n?>',
        detail: 'Inline Quds server script',
        kind: 'snippet',
        replaceLength: prefix.length,
        cursorOffset: 9,
      ),
    ],
    for (final spec in _html5TagSpecs)
      spec.toSuggestion(replaceLength: prefix.length),
  ];

  // Merge native qhtmlCompletions when cursor is inside QHTML directives/tags.
  if (isQhtml) {
    try {
      final line0 = '\n'.allMatches(before).length;
      final col0 = offset - (before.lastIndexOf('\n') + 1);
      final raw = qhtmlCompletions(source, line0, col0);
      for (final c in raw.take(8)) {
        final label = '${c['label'] ?? ''}';
        if (label.isNotEmpty) {
          items.insert(
            0,
            _RawSuggestion(
              label: label,
              insertText: '${c['insertText'] ?? label}',
              detail: '${c['detail'] ?? 'qhtml'}',
              kind: 'fn',
              replaceLength: prefix.length,
            ),
          );
        }
      }
    } catch (_) {}
  }

  return _rankAndFilter(items, prefix, replaceLength: prefix.length);
}

// ---------------------------------------------------------------------------
// 3. JavaScript & TypeScript (.js / .mjs / .cjs / .ts / .jsx / .tsx)
// ---------------------------------------------------------------------------

const _jsReceiverMembers = <String, List<(String, String, String, int?)>>{
  'document': [
    ('querySelector', "querySelector('')", 'First matching DOM element', 15),
    (
      'querySelectorAll',
      "querySelectorAll('')",
      'All matching DOM elements',
      18
    ),
    ('getElementById', "getElementById('')", 'Element by ID', 16),
    ('createElement', "createElement('')", 'Create new DOM element', 15),
    (
      'addEventListener',
      "addEventListener('DOMContentLoaded', () => {\n  \n})",
      'Listen to document event',
      47
    ),
    ('body', 'body', 'Document <body> element', null),
    ('head', 'head', 'Document <head> element', null),
    ('title', 'title', 'Document title string', null),
    ('cookie', 'cookie', 'Document cookies string', null),
    ('activeElement', 'activeElement', 'Currently focused element', null),
  ],
  'window': [
    ('fetch', "fetch('/api/')", 'Perform HTTP request', 12),
    ('location', 'location', 'Current URL Location object', null),
    ('localStorage', 'localStorage', 'Persistent browser storage', null),
    ('sessionStorage', 'sessionStorage', 'Session browser storage', null),
    ('setTimeout', 'setTimeout(() => {\n  \n}, 1000)', 'Delayed callback', 21),
    ('setInterval', 'setInterval(() => {\n  \n}, 1000)', 'Repeating timer', 22),
    (
      'addEventListener',
      "addEventListener('resize', () => {\n  \n})",
      'Window event listener',
      37
    ),
    (
      'requestAnimationFrame',
      'requestAnimationFrame(() => {\n  \n})',
      'Next animation frame',
      32
    ),
    ('history', 'history', 'Browser session history', null),
    ('navigator', 'navigator', 'Browser & device APIs', null),
  ],
  'console': [
    ('log', 'log()', 'Print debug log', 4),
    ('error', 'error()', 'Print error log', 6),
    ('warn', 'warn()', 'Print warning log', 5),
    ('info', 'info()', 'Print info log', 5),
    ('table', 'table()', 'Print tabular data', 6),
    ('time', "time('')", 'Start performance timer', 6),
    ('timeEnd', "timeEnd('')", 'End performance timer', 9),
    ('clear', 'clear()', 'Clear console output', null),
  ],
  'JSON': [
    ('parse', 'parse()', 'Parse JSON string into object', 6),
    ('stringify', 'stringify(, null, 2)', 'Serialize value to JSON', 10),
  ],
  'Object': [
    ('keys', 'keys()', 'Own enumerable property keys', 5),
    ('values', 'values()', 'Own enumerable property values', 7),
    ('entries', 'entries()', 'Array of [key, value] pairs', 8),
    ('assign', 'assign({}, )', 'Copy properties to target', 11),
    ('fromEntries', 'fromEntries()', 'Build object from entries', 12),
    ('freeze', 'freeze()', 'Make object immutable', 7),
    ('hasOwn', "hasOwn(, '')", 'Safe own-property check', 7),
  ],
  'Array': [
    ('isArray', 'isArray()', 'Check if value is Array', 8),
    ('from', 'from()', 'Create array from iterable', 5),
    ('of', 'of()', 'Create array from arguments', 3),
  ],
  'Math': [
    ('floor', 'floor()', 'Round down to integer', 6),
    ('ceil', 'ceil()', 'Round up to integer', 5),
    ('round', 'round()', 'Round to nearest integer', 6),
    ('max', 'max()', 'Maximum of numbers', 4),
    ('min', 'min()', 'Minimum of numbers', 4),
    ('random', 'random()', 'Random float in [0, 1)', null),
    ('abs', 'abs()', 'Absolute value', 4),
    ('pow', 'pow(, )', 'Power base^exp', 4),
    ('sqrt', 'sqrt()', 'Square root', 5),
    ('PI', 'PI', 'Ratio of circumference to diameter', null),
  ],
  'Promise': [
    ('all', 'all([])', 'Wait for all promises', 5),
    ('allSettled', 'allSettled([])', 'Wait for all settled results', 12),
    ('race', 'race([])', 'First settled promise', 6),
    ('resolve', 'resolve()', 'Resolved promise', 8),
    ('reject', 'reject()', 'Rejected promise', 7),
  ],
  'localStorage': [
    ('getItem', "getItem('')", 'Read stored value by key', 9),
    ('setItem', "setItem('', '')", 'Store key/value string', 9),
    ('removeItem', "removeItem('')", 'Delete stored key', 12),
    ('clear', 'clear()', 'Clear all stored keys', null),
  ],
  'sessionStorage': [
    ('getItem', "getItem('')", 'Read session value', 9),
    ('setItem', "setItem('', '')", 'Store session key/value', 9),
    ('removeItem', "removeItem('')", 'Delete session key', 12),
    ('clear', 'clear()', 'Clear session storage', null),
  ],
  'Date': [
    ('now', 'now()', 'Current epoch ms', null),
    ('parse', "parse('')", 'Parse ISO date string', 7),
  ],
};

const _jsGenericMembers = <(String, String, String, int?)>[
  ('map', 'map((item) => )', 'Transform array elements', 14),
  ('filter', 'filter((item) => )', 'Filter array elements', 17),
  ('forEach', 'forEach((item) => {\n  \n})', 'Iterate array elements', 22),
  ('find', 'find((item) => )', 'Find first matching item', 15),
  ('some', 'some((item) => )', 'True if any item matches', 15),
  ('every', 'every((item) => )', 'True if all items match', 16),
  (
    'reduce',
    'reduce((acc, item) => acc, 0)',
    'Reduce array to single value',
    25
  ),
  ('includes', 'includes()', 'Contains element/substring', 9),
  ('push', 'push()', 'Append to array', 5),
  ('slice', 'slice(0, )', 'Shallow subarray/substring', 9),
  ('join', "join(', ')", 'Join array items into string', 9),
  ('sort', 'sort((a, b) => a - b)', 'Sort array in-place', null),
  ('length', 'length', 'Array or String length', null),
  ('trim', 'trim()', 'Strip leading/trailing spaces', null),
  ('split', "split('')", 'Split string by separator', 7),
  ('replace', "replace('', '')", 'Replace text/regex match', 9),
  ('startsWith', "startsWith('')", 'Check string prefix', 12),
  ('endsWith', "endsWith('')", 'Check string suffix', 10),
  ('toLowerCase', 'toLowerCase()', 'Convert to lowercase', null),
  ('toUpperCase', 'toUpperCase()', 'Convert to uppercase', null),
  ('then', 'then((res) => )', 'Promise resolution handler', 14),
  (
    'catch',
    'catch((err) => console.error(err))',
    'Promise rejection handler',
    null
  ),
  ('finally', 'finally(() => {})', 'Promise finalizer', 15),
  ('json', 'json()', 'Parse Fetch Response as JSON', null),
  ('text', 'text()', 'Read Fetch Response as text', null),
  (
    'addEventListener',
    "addEventListener('click', (e) => {\n  \n})",
    'Attach DOM event listener',
    37
  ),
  ('classList', 'classList', 'DOM element CSS class list', null),
  ('innerHTML', 'innerHTML', 'HTML content of element', null),
  ('textContent', 'textContent', 'Plain text content of element', null),
  ('value', 'value', 'Input element value', null),
  ('setAttribute', "setAttribute('', '')", 'Set HTML attribute', 14),
  ('getAttribute', "getAttribute('')", 'Read HTML attribute', 14),
  ('closest', "closest('')", 'Nearest matching ancestor', 9),
  ('remove', 'remove()', 'Remove element from DOM', null),
  ('appendChild', 'appendChild()', 'Append child DOM node', 12),
];

List<String> _extractJsLocalSymbols(String source) {
  final out = <String>{};
  for (final m in RegExp(
    r'\b(?:const|let|var|function|class|interface|type)\s+([A-Za-z_$][A-Za-z0-9_$]*)',
  ).allMatches(source)) {
    out.add(m.group(1)!);
  }
  return out.toList();
}

List<_RawSuggestion> _completeJavaScript(
  String source,
  int offset,
  String before,
  String currentLine,
  String filePath,
) {
  final isTs = filePath.toLowerCase().endsWith('.ts') ||
      filePath.toLowerCase().endsWith('.tsx');

  // 1. Dot-member access: `document.qu` or `items.ma`
  final dotMatch = RegExp(r'([A-Za-z_$][A-Za-z0-9_$]*)\.([A-Za-z0-9_$]*)$')
      .firstMatch(currentLine);
  if (dotMatch != null) {
    final receiver = dotMatch.group(1)!;
    final memberPrefix = dotMatch.group(2) ?? '';
    final specific = _jsReceiverMembers[receiver];
    final sourceList = specific ?? _jsGenericMembers;
    final items = [
      for (final (label, insert, detail, cur) in sourceList)
        _RawSuggestion(
          label: label,
          insertText: insert,
          detail: specific != null ? '$receiver.$label — $detail' : detail,
          kind: insert.contains('(') ? 'fn' : 'attr',
          replaceLength: memberPrefix.length,
          cursorOffset: cur,
        ),
    ];
    return _rankAndFilter(items, memberPrefix,
        replaceLength: memberPrefix.length);
  }

  // 2. General JS/TS keywords, DOM globals, snippets & local identifiers
  final prefix = _trailingIdent(currentLine);
  final items = <_RawSuggestion>[
    _RawSuggestion(
      label: 'const',
      insertText: 'const  = ',
      detail: 'Block-scoped constant',
      kind: 'kw',
      replaceLength: prefix.length,
      cursorOffset: 6,
    ),
    _RawSuggestion(
      label: 'let',
      insertText: 'let  = ',
      detail: 'Mutable block variable',
      kind: 'kw',
      replaceLength: prefix.length,
      cursorOffset: 4,
    ),
    _RawSuggestion(
      label: 'function',
      insertText: 'function name() {\n  \n}',
      detail: 'Function declaration',
      kind: 'snippet',
      replaceLength: prefix.length,
      cursorOffset: 9,
    ),
    _RawSuggestion(
      label: 'async function',
      insertText: 'async function name() {\n  \n}',
      detail: 'Async function declaration',
      kind: 'snippet',
      replaceLength: prefix.length,
      cursorOffset: 15,
    ),
    _RawSuggestion(
      label: 'fetch (async JSON)',
      insertText:
          "const res = await fetch('/api/');\nconst data = await res.json();",
      detail: 'Fetch & parse JSON response',
      kind: 'snippet',
      replaceLength: prefix.length,
      cursorOffset: 30,
    ),
    _RawSuggestion(
      label: 'addEventListener',
      insertText:
          "document.addEventListener('DOMContentLoaded', () => {\n  \n});",
      detail: 'Run code when DOM is ready',
      kind: 'snippet',
      replaceLength: prefix.length,
      cursorOffset: 56,
    ),
    _RawSuggestion(
      label: 'try / catch',
      insertText: 'try {\n  \n} catch (err) {\n  console.error(err);\n}',
      detail: 'Exception handling block',
      kind: 'snippet',
      replaceLength: prefix.length,
      cursorOffset: 8,
    ),
    _RawSuggestion(
      label: 'if',
      insertText: 'if () {\n  \n}',
      detail: 'Conditional branch',
      kind: 'kw',
      replaceLength: prefix.length,
      cursorOffset: 4,
    ),
    _RawSuggestion(
      label: 'for...of',
      insertText: 'for (const item of items) {\n  \n}',
      detail: 'Iterate over collection',
      kind: 'snippet',
      replaceLength: prefix.length,
      cursorOffset: 30,
    ),
    _RawSuggestion(
      label: 'return',
      insertText: 'return ',
      detail: 'Return from function',
      kind: 'kw',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'await',
      insertText: 'await ',
      detail: 'Await Promise resolution',
      kind: 'kw',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'import',
      insertText: "import {  } from '';",
      detail: 'ES module import',
      kind: 'mod',
      replaceLength: prefix.length,
      cursorOffset: 9,
    ),
    _RawSuggestion(
      label: 'export',
      insertText: 'export ',
      detail: 'Export module symbol',
      kind: 'mod',
      replaceLength: prefix.length,
    ),
    if (isTs) ...[
      _RawSuggestion(
        label: 'interface',
        insertText: 'interface Name {\n  \n}',
        detail: 'TypeScript interface',
        kind: 'kw',
        replaceLength: prefix.length,
        cursorOffset: 10,
      ),
      _RawSuggestion(
        label: 'type',
        insertText: 'type Name = ',
        detail: 'TypeScript type alias',
        kind: 'kw',
        replaceLength: prefix.length,
        cursorOffset: 5,
      ),
    ],
    // Browser / JS globals
    for (final (g, desc) in const [
      ('document', 'DOM Document global'),
      ('window', 'Browser Window global'),
      ('console', 'Console logger API'),
      ('fetch', 'Fetch HTTP API'),
      ('JSON', 'JSON parse / stringify'),
      ('localStorage', 'Browser persistent storage'),
      ('sessionStorage', 'Browser session storage'),
      ('Promise', 'Async Promise constructor'),
      ('Math', 'Math utilities'),
      ('Object', 'Object static helpers'),
      ('Array', 'Array static helpers'),
      ('EventSource', 'Server-Sent Events client'),
      ('WebSocket', 'WebSocket client'),
      ('URLSearchParams', 'URL query string helper'),
      ('FormData', 'Multipart form data builder'),
      ('setTimeout', 'Schedule delayed callback'),
      ('setInterval', 'Schedule repeating timer'),
    ])
      _RawSuggestion(
        label: g,
        insertText: g,
        detail: desc,
        kind: 'mod',
        replaceLength: prefix.length,
      ),
    // Local file identifiers
    for (final sym in _extractJsLocalSymbols(source))
      if (sym != prefix)
        _RawSuggestion(
          label: sym,
          insertText: sym,
          detail: 'Local symbol',
          kind: 'var',
          replaceLength: prefix.length,
        ),
  ];

  return _rankAndFilter(items, prefix, replaceLength: prefix.length);
}

// ---------------------------------------------------------------------------
// 4. CSS & SCSS (.css / .scss)
// ---------------------------------------------------------------------------

const _cssPropertyValues = <String, List<String>>{
  'display': [
    'flex',
    'grid',
    'inline-flex',
    'block',
    'inline-block',
    'inline',
    'none',
    'contents',
  ],
  'position': ['relative', 'absolute', 'fixed', 'sticky', 'static'],
  'justify-content': [
    'space-between',
    'center',
    'flex-start',
    'flex-end',
    'space-around',
    'space-evenly',
  ],
  'align-items': ['center', 'stretch', 'flex-start', 'flex-end', 'baseline'],
  'flex-direction': ['column', 'row', 'column-reverse', 'row-reverse'],
  'flex-wrap': ['wrap', 'nowrap', 'wrap-reverse'],
  'overflow': ['hidden', 'auto', 'scroll', 'visible', 'clip'],
  'overflow-x': ['hidden', 'auto', 'scroll', 'visible'],
  'overflow-y': ['hidden', 'auto', 'scroll', 'visible'],
  'text-align': ['start', 'end', 'center', 'right', 'left', 'justify'],
  'cursor': ['pointer', 'default', 'not-allowed', 'grab', 'text', 'move'],
  'font-weight': ['400', '500', '600', '700', '800', 'bold', 'normal'],
  'box-sizing': ['border-box', 'content-box'],
  'direction': ['rtl', 'ltr'],
  'object-fit': ['cover', 'contain', 'fill', 'scale-down', 'none'],
  'pointer-events': ['none', 'auto'],
  'user-select': ['none', 'text', 'all', 'auto'],
  'visibility': ['visible', 'hidden', 'collapse'],
  'white-space': ['nowrap', 'pre', 'pre-wrap', 'normal'],
};

const _cssProperties = <(String, String, String, int?)>[
  ('display', 'display: flex;', 'Layout display mode', null),
  ('flex-direction', 'flex-direction: column;', 'Flex axis direction', null),
  (
    'justify-content',
    'justify-content: space-between;',
    'Main-axis alignment',
    null
  ),
  ('align-items', 'align-items: center;', 'Cross-axis alignment', null),
  ('flex-wrap', 'flex-wrap: wrap;', 'Flex line wrapping', null),
  ('gap', 'gap: 12px;', 'Grid / Flex spacing', 5),
  (
    'grid-template-columns',
    'grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));',
    'Responsive CSS Grid columns',
    null
  ),
  ('position', 'position: relative;', 'Positioning scheme', null),
  ('inset', 'inset: 0;', 'Top/right/bottom/left shorthand', 7),
  ('top', 'top: 0;', 'Top offset', 5),
  ('right', 'right: 0;', 'Right offset', 7),
  ('bottom', 'bottom: 0;', 'Bottom offset', 8),
  ('left', 'left: 0;', 'Left offset', 6),
  ('z-index', 'z-index: 10;', 'Stacking order', 9),
  ('width', 'width: 100%;', 'Element width', 7),
  ('max-width', 'max-width: 1200px;', 'Maximum width', 11),
  ('min-height', 'min-height: 100vh;', 'Minimum height', 12),
  ('height', 'height: auto;', 'Element height', 8),
  ('margin', 'margin: 0 auto;', 'Outer margin', 8),
  ('padding', 'padding: 16px;', 'Inner padding', 9),
  ('background', 'background: #0f172a;', 'Background shorthand', 12),
  ('background-color', 'background-color: ;', 'Background fill color', 18),
  ('color', 'color: #f8fafc;', 'Foreground text color', 7),
  (
    'border',
    'border: 1px solid rgba(255,255,255,0.12);',
    'Border shorthand',
    null
  ),
  ('border-radius', 'border-radius: 12px;', 'Corner radius', 15),
  (
    'box-shadow',
    'box-shadow: 0 10px 30px rgba(0, 0, 0, 0.25);',
    'Drop shadow',
    null
  ),
  (
    'font-family',
    "font-family: 'IBM Plex Sans Arabic', sans-serif;",
    'Font stack',
    null
  ),
  ('font-size', 'font-size: 1rem;', 'Font size', 11),
  ('font-weight', 'font-weight: 600;', 'Font weight', 13),
  ('line-height', 'line-height: 1.6;', 'Line spacing', 13),
  ('text-align', 'text-align: center;', 'Text alignment', null),
  ('text-decoration', 'text-decoration: none;', 'Underline/decoration', null),
  ('opacity', 'opacity: 0.9;', 'Element opacity', 9),
  ('overflow', 'overflow: hidden;', 'Overflow clipping/scroll', null),
  ('cursor', 'cursor: pointer;', 'Mouse cursor style', null),
  ('transition', 'transition: all 0.2s ease;', 'Smooth state transition', null),
  ('transform', 'transform: translateY(-2px);', '2D/3D transform', null),
  (
    'backdrop-filter',
    'backdrop-filter: blur(12px);',
    'Glassmorphism blur',
    null
  ),
  ('box-sizing', 'box-sizing: border-box;', 'Box model sizing', null),
  ('aspect-ratio', 'aspect-ratio: 16 / 9;', 'Aspect ratio lock', null),
  ('object-fit', 'object-fit: cover;', 'Replaced media fit', null),
  ('direction', 'direction: rtl;', 'RTL/LTR text direction', null),
];

bool _isInsideCssBlock(String before) {
  var depth = 0;
  for (var i = 0; i < before.length; i++) {
    final c = before[i];
    if (c == '{') {
      depth++;
    } else if (c == '}' && depth > 0) {
      depth--;
    }
  }
  return depth > 0;
}

List<String> _extractCssVars(String source) {
  final out = <String>{};
  for (final m in RegExp(r'(--[A-Za-z0-9_-]+)\s*:').allMatches(source)) {
    out.add(m.group(1)!);
  }
  return out.toList();
}

List<_RawSuggestion> _completeCss(
  String source,
  int offset,
  String before,
  String currentLine,
) {
  final insideBlock = _isInsideCssBlock(before);
  if (insideBlock) {
    // Property value context: `display: fl` or `color: var`
    final propValMatch =
        RegExp(r'([A-Za-z-]+)\s*:\s*([^;]*)$').firstMatch(currentLine);
    if (propValMatch != null) {
      final prop = propValMatch.group(1)!.toLowerCase();
      final valRaw = propValMatch.group(2)!;
      final valPrefix =
          _trailingIdent(valRaw, pattern: r'([A-Za-z0-9_#()-]*)$');
      final cssVars = _extractCssVars(source);
      final items = <_RawSuggestion>[
        for (final v in _cssPropertyValues[prop] ?? const <String>[])
          _RawSuggestion(
            label: v,
            insertText: v,
            detail: '$prop value',
            kind: 'val',
            replaceLength: valPrefix.length,
          ),
        for (final cssVar in cssVars)
          _RawSuggestion(
            label: 'var($cssVar)',
            insertText: 'var($cssVar)',
            detail: 'CSS custom property',
            kind: 'var',
            replaceLength: valPrefix.length,
          ),
        if (prop.contains('color') || prop == 'background') ...[
          _RawSuggestion(
            label: 'transparent',
            insertText: 'transparent',
            detail: 'Transparent color',
            kind: 'val',
            replaceLength: valPrefix.length,
          ),
          _RawSuggestion(
            label: 'linear-gradient()',
            insertText: 'linear-gradient(135deg, #10b981, #0ea5e9)',
            detail: 'CSS linear gradient',
            kind: 'fn',
            replaceLength: valPrefix.length,
          ),
        ],
      ];
      return _rankAndFilter(items, valPrefix, replaceLength: valPrefix.length);
    }

    // Property name context inside `{ ... }`
    final prefix = _trailingIdent(currentLine, pattern: r'([A-Za-z-]*)$');
    final items = [
      for (final (name, insert, detail, cur) in _cssProperties)
        _RawSuggestion(
          label: name,
          insertText: insert,
          detail: detail,
          kind: 'attr',
          replaceLength: prefix.length,
          cursorOffset: cur,
        ),
    ];
    return _rankAndFilter(items, prefix, replaceLength: prefix.length);
  }

  // Selector / top-level at-rule context
  final prefix = _trailingIdent(currentLine, pattern: r'([@:.A-Za-z0-9_-]*)$');
  final items = <_RawSuggestion>[
    _RawSuggestion(
      label: '@media (max-width: 768px)',
      insertText: '@media (max-width: 768px) {\n  \n}',
      detail: 'Responsive mobile breakpoint',
      kind: 'snippet',
      replaceLength: prefix.length,
      cursorOffset: 30,
    ),
    _RawSuggestion(
      label: '@keyframes',
      insertText:
          '@keyframes fadeIn {\n  from { opacity: 0; }\n  to { opacity: 1; }\n}',
      detail: 'CSS animation keyframes',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: ':root',
      insertText: ':root {\n  --primary: #10b981;\n  --bg: #0f172a;\n}',
      detail: 'Root CSS variables scope',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    for (final (pseudo, desc) in const [
      (':hover', 'Pointer hover state'),
      (':focus-visible', 'Keyboard focus ring'),
      (':active', 'Pressed active state'),
      (':disabled', 'Disabled form control'),
      (':first-child', 'First child selector'),
      (':last-child', 'Last child selector'),
      ('::before', 'Before pseudo-element'),
      ('::after', 'After pseudo-element'),
    ])
      _RawSuggestion(
        label: pseudo,
        insertText: '$pseudo {\n  \n}',
        detail: desc,
        kind: 'attr',
        replaceLength: prefix.length,
        cursorOffset: pseudo.length + 5,
      ),
  ];
  return _rankAndFilter(items, prefix, replaceLength: prefix.length);
}

// ---------------------------------------------------------------------------
// 5. SQL (.sql)
// ---------------------------------------------------------------------------

List<String> _extractSqlTables(String source) {
  final out = <String>{};
  for (final m in RegExp(
    r'\b(?:CREATE\s+TABLE(?:\s+IF\s+NOT\s+EXISTS)?|FROM|JOIN|INTO|UPDATE)\s+[`"\[]?([A-Za-z_][A-Za-z0-9_]*)[`"\]]?',
    caseSensitive: false,
  ).allMatches(source)) {
    final t = m.group(1)!;
    if (t.toUpperCase() != 'SELECT') out.add(t);
  }
  return out.toList();
}

List<_RawSuggestion> _completeSql(
  String source,
  int offset,
  String before,
  String currentLine,
) {
  final prefix = _trailingIdent(currentLine, pattern: r'([A-Za-z0-9_]*)$');
  final tables = _extractSqlTables(source);

  // Table name context right after FROM / JOIN / INTO / UPDATE
  if (RegExp(r'\b(?:FROM|JOIN|INTO|UPDATE)\s+[A-Za-z0-9_]*$',
          caseSensitive: false)
      .hasMatch(currentLine)) {
    final items = [
      for (final t in tables)
        _RawSuggestion(
          label: t,
          insertText: t,
          detail: 'Table in this SQL file',
          kind: 'var',
          replaceLength: prefix.length,
        ),
    ];
    if (items.isNotEmpty) {
      return _rankAndFilter(items, prefix, replaceLength: prefix.length);
    }
  }

  // Column DDL context inside CREATE TABLE (...)
  final openParen = before.lastIndexOf('(');
  final closeParen = before.lastIndexOf(')');
  final insideCreateTable = openParen > closeParen &&
      RegExp(r'CREATE\s+TABLE', caseSensitive: false)
          .hasMatch(before.substring(0, openParen));

  final items = <_RawSuggestion>[
    if (insideCreateTable) ...[
      _RawSuggestion(
        label: 'INTEGER PRIMARY KEY AUTOINCREMENT',
        insertText: 'INTEGER PRIMARY KEY AUTOINCREMENT',
        detail: 'Auto-incrementing PK column',
        kind: 'kw',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'TEXT NOT NULL',
        insertText: 'TEXT NOT NULL',
        detail: 'Non-null text column',
        kind: 'kw',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'DEFAULT CURRENT_TIMESTAMP',
        insertText: 'DEFAULT CURRENT_TIMESTAMP',
        detail: 'Auto timestamp default',
        kind: 'kw',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'REFERENCES ... ON DELETE CASCADE',
        insertText: 'REFERENCES table_name(id) ON DELETE CASCADE',
        detail: 'Foreign key constraint',
        kind: 'snippet',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'UNIQUE',
        insertText: 'UNIQUE',
        detail: 'Unique constraint',
        kind: 'kw',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'REAL',
        insertText: 'REAL',
        detail: 'Floating-point column type',
        kind: 'kw',
        replaceLength: prefix.length,
      ),
    ],
    _RawSuggestion(
      label: 'CREATE TABLE IF NOT EXISTS',
      insertText:
          'CREATE TABLE IF NOT EXISTS items (\n  id INTEGER PRIMARY KEY AUTOINCREMENT,\n  name TEXT NOT NULL,\n  created_at TEXT DEFAULT CURRENT_TIMESTAMP\n);',
      detail: 'SQLite table DDL',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'SELECT * FROM',
      insertText: 'SELECT * FROM ',
      detail: 'Query rows',
      kind: 'kw',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'INSERT INTO',
      insertText: 'INSERT INTO table_name (col1, col2) VALUES (?, ?);',
      detail: 'Insert row',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'UPDATE ... SET',
      insertText: 'UPDATE table_name SET col = ? WHERE id = ?;',
      detail: 'Update existing rows',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'DELETE FROM',
      insertText: 'DELETE FROM table_name WHERE id = ?;',
      detail: 'Delete matching rows',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'CREATE INDEX IF NOT EXISTS',
      insertText: 'CREATE INDEX IF NOT EXISTS idx_name ON table_name(col);',
      detail: 'Create B-Tree index',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    _RawSuggestion(
      label: 'ALTER TABLE ... ADD COLUMN',
      insertText: 'ALTER TABLE table_name ADD COLUMN col TEXT;',
      detail: 'Add column migration',
      kind: 'snippet',
      replaceLength: prefix.length,
    ),
    for (final kw in const [
      'WHERE ',
      'LEFT JOIN ',
      'INNER JOIN ',
      'GROUP BY ',
      'HAVING ',
      'ORDER BY id DESC',
      'LIMIT 20',
      'COUNT(*)',
      'PRAGMA foreign_keys = ON;',
    ])
      _RawSuggestion(
        label: kw.trim(),
        insertText: kw,
        detail: 'SQL clause',
        kind: 'kw',
        replaceLength: prefix.length,
      ),
    for (final t in tables)
      _RawSuggestion(
        label: t,
        insertText: t,
        detail: 'Detected table',
        kind: 'var',
        replaceLength: prefix.length,
      ),
  ];

  return _rankAndFilter(items, prefix, replaceLength: prefix.length);
}

// ---------------------------------------------------------------------------
// 6. YAML (.yaml / .yml)
// ---------------------------------------------------------------------------

String? _currentYamlParentKey(String before) {
  final lines = before.split('\n');
  if (lines.isEmpty) return null;
  final current = lines.last;
  final curIndent = current.length - current.trimLeft().length;
  if (curIndent == 0) return null;
  for (var i = lines.length - 2; i >= 0; i--) {
    final l = lines[i];
    if (l.trim().isEmpty || l.trimLeft().startsWith('#')) continue;
    final indent = l.length - l.trimLeft().length;
    if (indent < curIndent) {
      final m = RegExp(r'^([A-Za-z0-9_-]+)\s*:').firstMatch(l.trimLeft());
      return m?.group(1)?.toLowerCase();
    }
  }
  return null;
}

List<_RawSuggestion> _completeYaml(
  String source,
  int offset,
  String before,
  String currentLine,
  String filePath,
) {
  final prefix = _trailingIdent(currentLine, pattern: r'([A-Za-z0-9_-]*)$');
  final lowerFile = filePath.toLowerCase();
  final parent = _currentYamlParentKey(before);

  // Value context after `key: `
  final kvMatch = RegExp(r'^\s*([A-Za-z0-9_-]+)\s*:\s*([A-Za-z0-9_.-]*)$')
      .firstMatch(currentLine);
  if (kvMatch != null) {
    final key = kvMatch.group(1)!.toLowerCase();
    final valPrefix = kvMatch.group(2) ?? '';
    final values = switch (key) {
      'mode' when parent == 'startup' => const ['once', 'every_boot', 'manual'],
      'mode' => const ['full', 'api'],
      'workers' => const ['auto', '2', '4', '8'],
      'reactivity' ||
      'security_headers' ||
      'gzip' ||
      'fail_fast' ||
      'trust_proxy' =>
        const ['true', 'false'],
      _ => const <String>[],
    };
    if (values.isNotEmpty) {
      return _rankAndFilter(
        [
          for (final v in values)
            _RawSuggestion(
              label: v,
              insertText: v,
              detail: '$key value',
              kind: 'val',
              replaceLength: valPrefix.length,
            ),
        ],
        valPrefix,
        replaceLength: valPrefix.length,
      );
    }
  }

  // Nested `startup:` subkeys in `quds_web.yaml`
  if (parent == 'startup') {
    return _rankAndFilter(
      const [
        _RawSuggestion(
            label: 'mode:',
            insertText: 'mode: once',
            detail: 'once | every_boot | manual',
            kind: 'key'),
        _RawSuggestion(
            label: 'script:',
            insertText: 'script: startup.quds',
            detail: 'Startup Quds script path',
            kind: 'key'),
        _RawSuggestion(
            label: 'commands:',
            insertText: 'commands:\n    - "craft migrate"',
            detail: 'Whitelisted startup commands',
            kind: 'key'),
        _RawSuggestion(
            label: 'fail_fast:',
            insertText: 'fail_fast: true',
            detail: 'Abort boot on startup error',
            kind: 'key'),
        _RawSuggestion(
            label: 'timeout_sec:',
            insertText: 'timeout_sec: 60',
            detail: 'Max startup execution seconds',
            kind: 'key'),
      ],
      prefix,
      replaceLength: prefix.length,
    );
  }

  if (lowerFile.endsWith('pubspec.yaml')) {
    return _rankAndFilter(
      const [
        _RawSuggestion(
            label: 'dependencies:',
            insertText: 'dependencies:\n  ',
            detail: 'Runtime pub.dev packages',
            kind: 'key'),
        _RawSuggestion(
            label: 'dev_dependencies:',
            insertText: 'dev_dependencies:\n  ',
            detail: 'Development packages',
            kind: 'key'),
        _RawSuggestion(
            label: 'environment:',
            insertText: "environment:\n  sdk: '>=3.3.0 <4.0.0'",
            detail: 'Dart SDK constraint',
            kind: 'key'),
        _RawSuggestion(
            label: 'sqlite3',
            insertText: 'sqlite3: "^2.4.0"',
            detail: 'SQLite3 native driver',
            kind: 'mod'),
        _RawSuggestion(
            label: 'crypto',
            insertText: 'crypto: "^3.0.3"',
            detail: 'SHA-256 & HMAC hashing',
            kind: 'mod'),
        _RawSuggestion(
            label: 'http',
            insertText: 'http: "^1.2.2"',
            detail: 'HTTP client library',
            kind: 'mod'),
        _RawSuggestion(
            label: 'postgres',
            insertText: 'postgres: "^3.4.0"',
            detail: 'PostgreSQL driver',
            kind: 'mod'),
        _RawSuggestion(
            label: 'yaml',
            insertText: 'yaml: "^3.1.2"',
            detail: 'YAML parser',
            kind: 'mod'),
      ],
      prefix,
      replaceLength: prefix.length,
    );
  }

  if (lowerFile.endsWith('framework.yaml')) {
    return _rankAndFilter(
      const [
        _RawSuggestion(
            label: 'name:',
            insertText: 'name: ',
            detail: 'Framework package name',
            kind: 'key'),
        _RawSuggestion(
            label: 'version:',
            insertText: 'version: 0.1.0',
            detail: 'Framework semver',
            kind: 'key'),
        _RawSuggestion(
            label: 'cli:',
            insertText: 'cli: ',
            detail: 'CLI command alias',
            kind: 'key'),
        _RawSuggestion(
            label: 'dependencies:',
            insertText: 'dependencies:\n  ',
            detail: 'External pub packages',
            kind: 'key'),
        _RawSuggestion(
            label: 'plugins:',
            insertText: 'plugins:\n  - plugins/',
            detail: 'Dart plugins folder',
            kind: 'key'),
        _RawSuggestion(
            label: 'native:',
            insertText: 'native:\n  ',
            detail: 'C/Rust FFI libraries',
            kind: 'key'),
        _RawSuggestion(
            label: 'global_commands:',
            insertText: 'global_commands:\n  - new site',
            detail: 'Global CLI commands',
            kind: 'key'),
      ],
      prefix,
      replaceLength: prefix.length,
    );
  }

  return _rankAndFilter(
    const [
      _RawSuggestion(
          label: 'mode:',
          insertText: 'mode: full',
          detail: 'full | api',
          kind: 'key'),
      _RawSuggestion(
          label: 'host:',
          insertText: 'host: 127.0.0.1',
          detail: 'Bind address',
          kind: 'key'),
      _RawSuggestion(
          label: 'port:',
          insertText: 'port: 8080',
          detail: 'Listen port',
          kind: 'key'),
      _RawSuggestion(
          label: 'workers:',
          insertText: 'workers: auto',
          detail: 'Isolate workers',
          kind: 'key'),
      _RawSuggestion(
          label: 'framework:',
          insertText: 'framework: ./framework',
          detail: 'Framework directory or name',
          kind: 'key'),
      _RawSuggestion(
          label: 'startup:',
          insertText:
              'startup:\n  mode: once\n  script: startup.quds\n  commands:\n    - "craft migrate"',
          detail: 'First-boot startup hook',
          kind: 'snippet'),
      _RawSuggestion(
          label: 'native:',
          insertText:
              'native:\n  mylib:\n    linux: native/libmylib.so\n    functions:\n      add: "int32(int32, int32)"',
          detail: 'Declarative C/Rust FFI',
          kind: 'snippet'),
      _RawSuggestion(
          label: 'reactivity:',
          insertText: 'reactivity: true',
          detail: 'Quds Live partial HTML',
          kind: 'key'),
      _RawSuggestion(
          label: 'security_headers:',
          insertText: 'security_headers: true',
          detail: 'Strict HTTP headers',
          kind: 'key'),
      _RawSuggestion(
          label: 'rate_limit:',
          insertText: 'rate_limit: 120',
          detail: 'Requests per minute/IP',
          kind: 'key'),
    ],
    prefix,
    replaceLength: prefix.length,
  );
}

// ---------------------------------------------------------------------------
// 7. JSON (.json)
// ---------------------------------------------------------------------------

List<_RawSuggestion> _completeJson(
  String source,
  int offset,
  String before,
  String currentLine,
  String filePath,
) {
  final prefix = _trailingIdent(currentLine, pattern: r'("?[A-Za-z0-9_-]*)$');
  final isValuePos = RegExp(r':\s*("?[A-Za-z0-9_-]*)$').hasMatch(currentLine);

  if (isValuePos) {
    return _rankAndFilter(
      [
        _RawSuggestion(
            label: 'true',
            insertText: 'true',
            detail: 'JSON boolean true',
            kind: 'val',
            replaceLength: prefix.length),
        _RawSuggestion(
            label: 'false',
            insertText: 'false',
            detail: 'JSON boolean false',
            kind: 'val',
            replaceLength: prefix.length),
        _RawSuggestion(
            label: 'null',
            insertText: 'null',
            detail: 'JSON null',
            kind: 'val',
            replaceLength: prefix.length),
        _RawSuggestion(
            label: '""',
            insertText: '""',
            detail: 'JSON string',
            kind: 'val',
            replaceLength: prefix.length,
            cursorOffset: 1),
        _RawSuggestion(
            label: '{}',
            insertText: '{\n  \n}',
            detail: 'JSON object',
            kind: 'snippet',
            replaceLength: prefix.length,
            cursorOffset: 4),
        _RawSuggestion(
            label: '[]',
            insertText: '[\n  \n]',
            detail: 'JSON array',
            kind: 'snippet',
            replaceLength: prefix.length,
            cursorOffset: 4),
      ],
      prefix.replaceAll('"', ''),
      replaceLength: prefix.length,
    );
  }

  final lower = filePath.toLowerCase();
  final keys = lower.endsWith('package.json')
      ? const [
          ('name', '"name": ""', 'Package name', 9),
          ('version', '"version": "1.0.0"', 'Semver version', null),
          ('scripts', '"scripts": {\n  "dev": ""\n}', 'NPM scripts', null),
          ('dependencies', '"dependencies": {\n  \n}', 'Runtime deps', 20),
          ('devDependencies', '"devDependencies": {\n  \n}', 'Dev deps', 23),
          ('type', '"type": "module"', 'ESM module type', null),
        ]
      : const [
          ('name', '"name": ""', 'Name field', 9),
          ('version', '"version": "1.0.0"', 'Version field', null),
          ('enabled', '"enabled": true', 'Boolean toggle', null),
          ('host', '"host": "127.0.0.1"', 'Host address', null),
          ('port', '"port": 8080', 'Network port', null),
          ('items', '"items": []', 'Array field', 10),
        ];

  return _rankAndFilter(
    [
      for (final (k, ins, desc, cur) in keys)
        _RawSuggestion(
          label: '"$k"',
          insertText: ins,
          detail: desc,
          kind: 'key',
          replaceLength: prefix.length,
          cursorOffset: cur,
        ),
    ],
    prefix.replaceAll('"', ''),
    replaceLength: prefix.length,
  );
}

// ---------------------------------------------------------------------------
// 8. Dart (.dart)
// ---------------------------------------------------------------------------

List<_RawSuggestion> _completeDart(
  String source,
  int offset,
  String before,
  String currentLine,
) {
  final prefix = _trailingIdent(currentLine, pattern: r'([@A-Za-z0-9_]*)$');

  // Import URI context
  if (RegExp(r"""import\s+['"][^'"]*$""").hasMatch(currentLine)) {
    final uriPrefix =
        _trailingIdent(currentLine, pattern: r'([A-Za-z0-9_:./-]*)$');
    return _rankAndFilter(
      const [
        _RawSuggestion(
            label: 'package:quds/web_server.dart',
            insertText: 'package:quds/web_server.dart',
            detail: 'Quds Web Server SDK',
            kind: 'mod'),
        _RawSuggestion(
            label: 'package:quds/quds.dart',
            insertText: 'package:quds/quds.dart',
            detail: 'Quds Compiler & Runtime',
            kind: 'mod'),
        _RawSuggestion(
            label: 'dart:io',
            insertText: 'dart:io',
            detail: 'Files, HTTP, Processes',
            kind: 'mod'),
        _RawSuggestion(
            label: 'dart:convert',
            insertText: 'dart:convert',
            detail: 'JSON & UTF-8 codecs',
            kind: 'mod'),
        _RawSuggestion(
            label: 'dart:async',
            insertText: 'dart:async',
            detail: 'Future, Stream, Timer',
            kind: 'mod'),
        _RawSuggestion(
            label: 'dart:ffi',
            insertText: 'dart:ffi',
            detail: 'Native C/Rust FFI',
            kind: 'mod'),
      ],
      uriPrefix,
      replaceLength: uriPrefix.length,
    );
  }

  final localSyms = <String>{};
  for (final m in RegExp(
    r'\b(?:class|enum|mixin|typedef|final|var|const)\s+(?:[A-Za-z0-9_<>,? ]+\s+)?([A-Za-z_][A-Za-z0-9_]*)',
  ).allMatches(source)) {
    localSyms.add(m.group(1)!);
  }

  return _rankAndFilter(
    [
      _RawSuggestion(
        label: 'QudsWebPlugin',
        insertText:
            "class MyPlugin extends QudsWebPlugin {\n  @override\n  String get name => 'my_plugin';\n}",
        detail: 'Quds Web Plugin class',
        kind: 'snippet',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'QudsHostModule.builder',
        insertText: "QudsHostModule.builder('host:my_mod')",
        detail: 'Expose host module to Quds',
        kind: 'fn',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'import quds/web_server.dart',
        insertText: "import 'package:quds/web_server.dart';",
        detail: 'Quds Web Server SDK',
        kind: 'mod',
        replaceLength: prefix.length,
      ),
      _RawSuggestion(
        label: 'Future<void> async',
        insertText: 'Future<void> run() async {\n  \n}',
        detail: 'Async Dart function',
        kind: 'snippet',
        replaceLength: prefix.length,
        cursorOffset: 29,
      ),
      _RawSuggestion(
        label: 'class',
        insertText: 'class Name {\n  \n}',
        detail: 'Dart class declaration',
        kind: 'kw',
        replaceLength: prefix.length,
        cursorOffset: 6,
      ),
      for (final kw in const [
        'final ',
        'const ',
        'late ',
        'required ',
        'return ',
        'await ',
        '@override',
        'Map<String, Object?>',
        'List<String>',
      ])
        _RawSuggestion(
          label: kw.trim(),
          insertText: kw,
          detail: 'Dart keyword/type',
          kind: 'kw',
          replaceLength: prefix.length,
        ),
      for (final sym in localSyms)
        if (sym != prefix)
          _RawSuggestion(
            label: sym,
            insertText: sym,
            detail: 'Local symbol',
            kind: 'var',
            replaceLength: prefix.length,
          ),
    ],
    prefix,
    replaceLength: prefix.length,
  );
}

// ---------------------------------------------------------------------------
// 9. ENV (.env)
// ---------------------------------------------------------------------------

List<_RawSuggestion> _completeEnv(String currentLine) {
  final eqIdx = currentLine.indexOf('=');
  if (eqIdx != -1) {
    final key = currentLine.substring(0, eqIdx).trim().toUpperCase();
    final valPrefix = currentLine.substring(eqIdx + 1).trimLeft();
    final vals = switch (key) {
      'QUDS_WORKERS' => const ['auto', '2', '4', '8'],
      'QUDS_GZIP' ||
      'QUDS_SECURITY_HEADERS' ||
      'QUDS_TRUST_PROXY' ||
      'APP_DEBUG' =>
        const ['true', 'false'],
      'APP_ENV' => const ['production', 'staging', 'development'],
      'QUDS_LOG_LEVEL' => const ['info', 'debug', 'warn', 'error'],
      'QUDS_HOST' => const ['127.0.0.1', '0.0.0.0'],
      _ => const <String>[],
    };
    return _rankAndFilter(
      [
        for (final v in vals)
          _RawSuggestion(
            label: v,
            insertText: v,
            detail: '$key value',
            kind: 'val',
            replaceLength: valPrefix.length,
          ),
      ],
      valPrefix,
      replaceLength: valPrefix.length,
    );
  }

  final prefix = _trailingIdent(currentLine, pattern: r'([A-Za-z0-9_]*)$');
  const envKeys = <(String, String, String)>[
    ('QUDS_HOST', 'QUDS_HOST=127.0.0.1', 'Server bind host'),
    ('QUDS_PORT', 'QUDS_PORT=8080', 'HTTP listen port'),
    ('QUDS_WORKERS', 'QUDS_WORKERS=auto', 'Multi-core worker isolates'),
    ('QUDS_MAX_MEMORY_MB', 'QUDS_MAX_MEMORY_MB=512', 'Memory RSS budget (MB)'),
    (
      'QUDS_MAX_CONCURRENT_REQUESTS',
      'QUDS_MAX_CONCURRENT_REQUESTS=512',
      'Max in-flight requests'
    ),
    ('QUDS_RATE_LIMIT', 'QUDS_RATE_LIMIT=300', 'Requests per minute/IP'),
    ('QUDS_MAX_BODY_MB', 'QUDS_MAX_BODY_MB=20', 'Max upload body (MB)'),
    ('QUDS_GZIP', 'QUDS_GZIP=true', 'Enable GZIP compression'),
    ('QUDS_SECURITY_HEADERS', 'QUDS_SECURITY_HEADERS=true', 'Strict headers'),
    ('QUDS_TRUST_PROXY', 'QUDS_TRUST_PROXY=true', 'Trust reverse proxy'),
    ('QUDS_LOG_LEVEL', 'QUDS_LOG_LEVEL=info', 'Logging verbosity'),
    ('APP_ENV', 'APP_ENV=production', 'Runtime environment'),
    ('APP_URL', 'APP_URL=https://example.com', 'Public application URL'),
    ('APP_DEBUG', 'APP_DEBUG=false', 'Debug error traces'),
    ('DATABASE_URL', 'DATABASE_URL=sqlite://data/app.db', 'Database DSN'),
    ('JWT_SECRET', 'JWT_SECRET=', 'Token signing secret'),
  ];
  return _rankAndFilter(
    [
      for (final (k, ins, desc) in envKeys)
        _RawSuggestion(
          label: k,
          insertText: ins,
          detail: desc,
          kind: 'key',
          replaceLength: prefix.length,
        ),
    ],
    prefix,
    replaceLength: prefix.length,
  );
}

// ---------------------------------------------------------------------------
// 10. Markdown (.md)
// ---------------------------------------------------------------------------

List<_RawSuggestion> _completeMarkdown(String currentLine) {
  final prefix =
      _trailingIdent(currentLine, pattern: r'([#`>\[!A-Za-z0-9_-]*)$');
  return _rankAndFilter(
    [
      _RawSuggestion(
          label: '# Heading 1',
          insertText: '# ',
          detail: 'Top-level heading',
          kind: 'snippet',
          replaceLength: prefix.length),
      _RawSuggestion(
          label: '## Heading 2',
          insertText: '## ',
          detail: 'Section heading',
          kind: 'snippet',
          replaceLength: prefix.length),
      _RawSuggestion(
          label: '```quds',
          insertText: '```quds\n\n```',
          detail: 'Quds fenced code block',
          kind: 'snippet',
          replaceLength: prefix.length,
          cursorOffset: 8),
      _RawSuggestion(
          label: '```html',
          insertText: '```html\n\n```',
          detail: 'HTML fenced code block',
          kind: 'snippet',
          replaceLength: prefix.length,
          cursorOffset: 8),
      _RawSuggestion(
          label: '```js',
          insertText: '```js\n\n```',
          detail: 'JavaScript fenced code block',
          kind: 'snippet',
          replaceLength: prefix.length,
          cursorOffset: 6),
      _RawSuggestion(
          label: '[link](url)',
          insertText: '[text](https://)',
          detail: 'Markdown hyperlink',
          kind: 'snippet',
          replaceLength: prefix.length,
          cursorOffset: 1),
      _RawSuggestion(
          label: '| Table |',
          insertText:
              '| Column A | Column B |\n| --- | --- |\n| Value 1 | Value 2 |',
          detail: 'Markdown table',
          kind: 'snippet',
          replaceLength: prefix.length),
      _RawSuggestion(
          label: '- [ ] Task',
          insertText: '- [ ] ',
          detail: 'Checklist task item',
          kind: 'snippet',
          replaceLength: prefix.length),
      _RawSuggestion(
          label: '> [!NOTE]',
          insertText: '> [!NOTE]\n> ',
          detail: 'GitHub callout alert',
          kind: 'snippet',
          replaceLength: prefix.length),
    ],
    prefix,
    replaceLength: prefix.length,
  );
}

// ---------------------------------------------------------------------------
// 11. Plain Text (.txt) — Local Word Completion
// ---------------------------------------------------------------------------

List<_RawSuggestion> _completePlainText(
  String source,
  String currentLine,
) {
  final prefix = _trailingIdent(currentLine, pattern: r'([A-Za-z0-9_-]{2,})$');
  if (prefix.isEmpty) return const [];
  final words = <String>{};
  for (final m in RegExp(r'[A-Za-z][A-Za-z0-9_-]{2,}').allMatches(source)) {
    final w = m.group(0)!;
    if (w != prefix) words.add(w);
  }
  return _rankAndFilter(
    [
      for (final w in words)
        _RawSuggestion(
          label: w,
          insertText: w,
          detail: 'Word in file',
          kind: 'var',
          replaceLength: prefix.length,
        ),
    ],
    prefix,
    replaceLength: prefix.length,
  );
}
