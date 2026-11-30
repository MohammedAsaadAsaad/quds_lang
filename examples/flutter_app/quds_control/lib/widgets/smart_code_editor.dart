/// Smart Multi-Language Code Editor with live syntax highlighting,
/// real-time diagnostics, context-aware autocomplete, formatting,
/// adaptive quick-keys, and integrated Project Packages access for
/// `Quds Web Control`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/web_server.dart';

import '../theme/quds_theme.dart';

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
            'q-get=""',
            'q-post=""',
            'href=""',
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
  });

  final String label;
  final String insertText;
  final String detail;
  final String kind; // fn | kw | mod | attr | key | snippet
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

/// Computes context-aware autocomplete suggestions at UTF-16 [offset].
List<WebCompletionSuggestion> computeWebCompletions(
  String source,
  int offset,
  WebEditorLanguage language, {
  String filePath = '<file>',
}) {
  final clamped = offset.clamp(0, source.length);
  final before = source.substring(0, clamped);
  final lineStart = before.lastIndexOf('\n') + 1;
  final currentLine = before.substring(lineStart);
  final wordMatch = RegExp(r'([A-Za-z0-9_@:./-]*)$').firstMatch(currentLine);
  final prefix = (wordMatch?.group(1) ?? '').toLowerCase();

  List<WebCompletionSuggestion> filter(List<WebCompletionSuggestion> items) {
    if (prefix.isEmpty) return items.take(12).toList();
    final starts = <WebCompletionSuggestion>[];
    final contains = <WebCompletionSuggestion>[];
    for (final item in items) {
      final low = item.label.toLowerCase();
      if (low.startsWith(prefix)) {
        starts.add(item);
      } else if (low.contains(prefix)) {
        contains.add(item);
      }
    }
    return [...starts, ...contains].take(12).toList();
  }

  switch (language) {
    case WebEditorLanguage.quds:
      final results = <WebCompletionSuggestion>[];
      try {
        final engine = QudsEditorEngine();
        final raw = engine.completeAt(source, clamped, file: filePath);
        for (final c in raw.take(14)) {
          results.add(WebCompletionSuggestion(
            label: c.label,
            insertText: c.insertText,
            detail: c.detail ?? c.kind.name,
            kind: c.kind.name,
          ));
        }
      } catch (_) {}
      const webSnippets = <WebCompletionSuggestion>[
        WebCompletionSuggestion(
          label: 'use quds:web as web',
          insertText: 'use quds:web as web',
          detail: 'Import Quds Web SDK',
          kind: 'mod',
        ),
        WebCompletionSuggestion(
          label: 'use quds:startup as s',
          insertText: 'use quds:startup as s',
          detail: 'Import startup hook helpers',
          kind: 'mod',
        ),
        WebCompletionSuggestion(
          label: 'use framework.db as db',
          insertText: 'use framework.db as db',
          detail: 'Import framework DB module',
          kind: 'mod',
        ),
        WebCompletionSuggestion(
          label: 'onGet(req, res)',
          insertText:
              'onGet(req: Object, res: Object):\n    return map:\n        "ok": true',
          detail: 'HTTP GET handler',
          kind: 'snippet',
        ),
        WebCompletionSuggestion(
          label: 'onPost(req, res)',
          insertText:
              'onPost(req: Object, res: Object):\n    return map:\n        "ok": true',
          detail: 'HTTP POST handler',
          kind: 'snippet',
        ),
      ];
      if (results.isEmpty) return filter(webSnippets);
      final seen = {for (final r in results) r.label};
      for (final s in filter(webSnippets)) {
        if (seen.add(s.label)) results.add(s);
      }
      return results.take(12).toList();

    case WebEditorLanguage.qhtml:
      final line0 = '\n'.allMatches(before).length;
      final col0 = clamped - lineStart;
      final results = <WebCompletionSuggestion>[];
      try {
        final raw = qhtmlCompletions(source, line0, col0);
        for (final c in raw.take(12)) {
          results.add(WebCompletionSuggestion(
            label: '${c['label'] ?? ''}',
            insertText: '${c['insertText'] ?? c['label'] ?? ''}',
            detail: '${c['detail'] ?? 'qhtml'}',
            kind: 'fn',
          ));
        }
      } catch (_) {}
      const qhtmlSnippets = <WebCompletionSuggestion>[
        WebCompletionSuggestion(
          label: 'q-get',
          insertText: 'q-get="/api/"',
          detail: 'Quds Live GET partial',
          kind: 'attr',
        ),
        WebCompletionSuggestion(
          label: 'q-post',
          insertText: 'q-post="/api/"',
          detail: 'Quds Live POST partial',
          kind: 'attr',
        ),
        WebCompletionSuggestion(
          label: 'q-target',
          insertText: 'q-target="#content"',
          detail: 'Target DOM selector',
          kind: 'attr',
        ),
        WebCompletionSuggestion(
          label: 'q-swap',
          insertText: 'q-swap="innerHTML"',
          detail: 'DOM swap strategy',
          kind: 'attr',
        ),
        WebCompletionSuggestion(
          label: 'q-sse',
          insertText: 'q-sse="/events"',
          detail: 'Live SSE subscription',
          kind: 'attr',
        ),
        WebCompletionSuggestion(
          label: '{% for %}',
          insertText: '{% for item in items %}\n  {{ item }}\n{% endfor %}',
          detail: 'QHTML loop block',
          kind: 'snippet',
        ),
        WebCompletionSuggestion(
          label: '{% if %}',
          insertText: '{% if condition %}\n  \n{% endif %}',
          detail: 'QHTML conditional',
          kind: 'snippet',
        ),
        WebCompletionSuggestion(
          label: '{% include %}',
          insertText: '{% include "@framework/components/alert.qhtml" %}',
          detail: 'Include component',
          kind: 'snippet',
        ),
      ];
      if (results.isEmpty) return filter(qhtmlSnippets);
      return results;

    case WebEditorLanguage.yaml:
      final lowerFile = filePath.toLowerCase();
      if (lowerFile.endsWith('pubspec.yaml')) {
        return filter(const [
          WebCompletionSuggestion(
              label: 'dependencies:',
              insertText: 'dependencies:\n  ',
              detail: 'Pub packages',
              kind: 'key'),
          WebCompletionSuggestion(
              label: 'dev_dependencies:',
              insertText: 'dev_dependencies:\n  ',
              detail: 'Dev packages',
              kind: 'key'),
          WebCompletionSuggestion(
              label: 'sqlite3',
              insertText: 'sqlite3: "^2.4.0"',
              detail: 'SQLite3 driver',
              kind: 'mod'),
          WebCompletionSuggestion(
              label: 'crypto',
              insertText: 'crypto: "^3.0.3"',
              detail: 'SHA-256 & HMAC',
              kind: 'mod'),
          WebCompletionSuggestion(
              label: 'http',
              insertText: 'http: "^1.2.2"',
              detail: 'HTTP client',
              kind: 'mod'),
          WebCompletionSuggestion(
              label: 'postgres',
              insertText: 'postgres: "^3.4.0"',
              detail: 'PostgreSQL driver',
              kind: 'mod'),
        ]);
      }
      if (lowerFile.endsWith('framework.yaml')) {
        return filter(const [
          WebCompletionSuggestion(
              label: 'name:',
              insertText: 'name: ',
              detail: 'Framework name',
              kind: 'key'),
          WebCompletionSuggestion(
              label: 'cli:',
              insertText: 'cli: ',
              detail: 'CLI command alias',
              kind: 'key'),
          WebCompletionSuggestion(
              label: 'dependencies:',
              insertText: 'dependencies:\n  ',
              detail: 'External pub packages',
              kind: 'key'),
          WebCompletionSuggestion(
              label: 'plugins:',
              insertText: 'plugins:\n  - plugins/',
              detail: 'Dart plugins',
              kind: 'key'),
          WebCompletionSuggestion(
              label: 'native:',
              insertText: 'native:\n  ',
              detail: 'C/Rust FFI libraries',
              kind: 'key'),
          WebCompletionSuggestion(
              label: 'global_commands:',
              insertText: 'global_commands:\n  - new site',
              detail: 'Global CLI commands',
              kind: 'key'),
        ]);
      }
      return filter(const [
        WebCompletionSuggestion(
            label: 'mode:',
            insertText: 'mode: full',
            detail: 'full | api',
            kind: 'key'),
        WebCompletionSuggestion(
            label: 'host:',
            insertText: 'host: 127.0.0.1',
            detail: 'Bind address',
            kind: 'key'),
        WebCompletionSuggestion(
            label: 'port:',
            insertText: 'port: 8080',
            detail: 'Listen port',
            kind: 'key'),
        WebCompletionSuggestion(
            label: 'workers:',
            insertText: 'workers: auto',
            detail: 'Isolate workers',
            kind: 'key'),
        WebCompletionSuggestion(
            label: 'framework:',
            insertText: 'framework: ./framework',
            detail: 'Framework directory or name',
            kind: 'key'),
        WebCompletionSuggestion(
            label: 'startup:',
            insertText:
                'startup:\n  mode: once\n  script: startup.quds\n  commands:\n    - "craft migrate"',
            detail: 'First-boot startup hook',
            kind: 'snippet'),
        WebCompletionSuggestion(
            label: 'native:',
            insertText:
                'native:\n  mylib:\n    linux: native/libmylib.so\n    functions:\n      add: "int32(int32, int32)"',
            detail: 'Declarative C/Rust FFI',
            kind: 'snippet'),
        WebCompletionSuggestion(
            label: 'reactivity:',
            insertText: 'reactivity: true',
            detail: 'Quds Live partial HTML',
            kind: 'key'),
        WebCompletionSuggestion(
            label: 'security_headers:',
            insertText: 'security_headers: true',
            detail: 'Strict HTTP headers',
            kind: 'key'),
        WebCompletionSuggestion(
            label: 'rate_limit:',
            insertText: 'rate_limit: 120',
            detail: 'Requests per minute/IP',
            kind: 'key'),
      ]);

    case WebEditorLanguage.css:
      return filter(const [
        WebCompletionSuggestion(
            label: 'display: flex;',
            insertText: 'display: flex;',
            detail: 'Flexbox layout',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'display: grid;',
            insertText: 'display: grid;',
            detail: 'CSS Grid layout',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'background:',
            insertText: 'background: #0f172a;',
            detail: 'Background color',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'border-radius:',
            insertText: 'border-radius: 12px;',
            detail: 'Rounded corners',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'padding:',
            insertText: 'padding: 16px;',
            detail: 'Inner spacing',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'justify-content:',
            insertText: 'justify-content: space-between;',
            detail: 'Main axis align',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'gap:',
            insertText: 'gap: 12px;',
            detail: 'Grid/Flex gap',
            kind: 'attr'),
      ]);

    case WebEditorLanguage.sql:
      return filter(const [
        WebCompletionSuggestion(
            label: 'CREATE TABLE IF NOT EXISTS',
            insertText:
                'CREATE TABLE IF NOT EXISTS items (\n  id INTEGER PRIMARY KEY AUTOINCREMENT,\n  name TEXT NOT NULL,\n  created_at TEXT DEFAULT CURRENT_TIMESTAMP\n);',
            detail: 'SQLite table DDL',
            kind: 'snippet'),
        WebCompletionSuggestion(
            label: 'SELECT * FROM',
            insertText: 'SELECT * FROM ',
            detail: 'Query rows',
            kind: 'kw'),
        WebCompletionSuggestion(
            label: 'INSERT INTO',
            insertText: 'INSERT INTO ',
            detail: 'Insert row',
            kind: 'kw'),
        WebCompletionSuggestion(
            label: 'ORDER BY id DESC',
            insertText: 'ORDER BY id DESC',
            detail: 'Sort descending',
            kind: 'kw'),
        WebCompletionSuggestion(
            label: 'WHERE',
            insertText: 'WHERE ',
            detail: 'Filter clause',
            kind: 'kw'),
      ]);

    case WebEditorLanguage.dart:
      return filter(const [
        WebCompletionSuggestion(
            label: 'QudsWebPlugin',
            insertText:
                'class MyPlugin extends QudsWebPlugin {\n  @override\n  String get name => \'my_plugin\';\n}',
            detail: 'Quds Web Plugin class',
            kind: 'snippet'),
        WebCompletionSuggestion(
            label: 'QudsHostModule.builder',
            insertText: 'QudsHostModule.builder(\'host:my_mod\')',
            detail: 'Expose host module to Quds',
            kind: 'fn'),
        WebCompletionSuggestion(
            label: 'import quds/web_server.dart',
            insertText: "import 'package:quds/web_server.dart';",
            detail: 'Quds Web Server SDK',
            kind: 'mod'),
      ]);

    case WebEditorLanguage.html:
      return filter(const [
        WebCompletionSuggestion(
            label: '<section>',
            insertText: '<section class=""></section>',
            detail: 'Section element',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: '<form>',
            insertText: '<form method="POST" action=""></form>',
            detail: 'HTML form',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'q-get',
            insertText: 'q-get=""',
            detail: 'Quds Live GET',
            kind: 'attr'),
        WebCompletionSuggestion(
            label: 'q-target',
            insertText: 'q-target="#"',
            detail: 'Quds Live target',
            kind: 'attr'),
      ]);

    default:
      return const [];
  }
}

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
  final FocusNode _focusNode = FocusNode();

  Timer? _debounce;
  List<WebEditorDiagnostic> _diagnostics = const [];
  List<WebCompletionSuggestion> _completions = const [];
  bool _showDiagnosticsPanel = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChange);
    _codeScroll.addListener(() {
      if (_gutterScroll.hasClients) {
        _gutterScroll.jumpTo(_codeScroll.offset);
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
      _refreshIntelligence(immediate: true);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_onControllerChange);
    _codeScroll.dispose();
    _gutterScroll.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onControllerChange() {
    _refreshIntelligence();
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
      });
    }

    if (immediate) {
      run();
    } else {
      _debounce = Timer(const Duration(milliseconds: 180), run);
    }
  }

  void _applyCompletion(WebCompletionSuggestion suggestion) {
    if (widget.readOnly) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final offset =
        (sel.isValid ? sel.baseOffset : text.length).clamp(0, text.length);

    final before = text.substring(0, offset);
    final lineStart = before.lastIndexOf('\n') + 1;
    final currentLine = before.substring(lineStart);

    // Replace trailing partial identifier / prefix cleanly
    final m = RegExp(r'([A-Za-z0-9_@:./-]*)$').firstMatch(currentLine);
    final replaceStart = m != null ? (offset - m.group(1)!.length) : offset;
    final after = text.substring(offset);

    final nextText =
        '${text.substring(0, replaceStart)}${suggestion.insertText}$after';
    final nextOffset = replaceStart + suggestion.insertText.length;

    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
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

  @override
  Widget build(BuildContext context) {
    final lang = widget.controller.language;
    final text = widget.controller.text;
    final lineCount = text.isEmpty ? 1 : '\n'.allMatches(text).length + 1;
    final errCount = _diagnostics.where((d) => d.isError).length;
    final warnCount = _diagnostics.length - errCount;
    final gutterDigits = lineCount.toString().length.clamp(2, 6);
    final gutterWidth = (gutterDigits * 9.5 + 18.0).clamp(38.0, 80.0);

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

        // 3. Context-Aware Autocomplete Strip
        if (_completions.isNotEmpty && !widget.readOnly)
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
                return ActionChip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: QudsColors.surface,
                  side: BorderSide(
                    color: QudsColors.emerald.withValues(alpha: 0.35),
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
                          color: QudsColors.emerald,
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

        // 4. Main Code Area with Synchronized Dynamic Line-Number Gutter
        Expanded(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Container(
              color: const Color(0xFF05080F),
              child: Row(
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
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  '$i',
                                  style: qudsMonoStyle(
                                    size: 12.5,
                                    color: _diagnostics.any((d) => d.line == i)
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
                      width: 1, thickness: 1, color: QudsColors.divider),
                  // Editable Highlighted Text
                  Expanded(
                    child: CallbackShortcuts(
                      bindings: {
                        if (!widget.readOnly)
                          const SingleActivator(LogicalKeyboardKey.tab): () {
                            if (_completions.isNotEmpty) {
                              _applyCompletion(_completions.first);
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
                          style: qudsMonoStyle(
                            size: 13,
                            color: QudsColors.textPrimary,
                          ).copyWith(height: 1.55),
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
