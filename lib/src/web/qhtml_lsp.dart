/// Pure-Dart LSP intelligence provider for hybrid `.qhtml` templates.
///
/// Provides:
/// - Live diagnostics for `.qhtml` template syntax (`---`, `{{`, `{%`, `<?quds`)
///   and embedded Quds syntax errors mapped to exact `.qhtml` coordinates
/// - Context-aware completions inside embedded Quds regions (`web.*`, `req.*`,
///   `res.*`, `echo`/`esc`/`raw`, local frontmatter variables & functions) and
///   HTML (`q-get`, `q-post`, `q-target`, `q-swap`, `q-boost`, `q-sse`, etc.)
/// - Markdown hover documentation for Quds Web APIs, local bindings, and `q-*`
///   reactivity attributes.
library;

import '../lexer.dart';
import '../parser.dart';
import 'qhtml_transpiler.dart';

/// Returns `true` when [uriOrPath] refers to a `.qhtml` template file.
bool isQhtmlFile(String uriOrPath) =>
    uriOrPath.toLowerCase().endsWith('.qhtml');

class _EmbeddedBlock {
  const _EmbeddedBlock({
    required this.kind,
    required this.startOffset,
    required this.endOffset,
    required this.startLine,
    required this.code,
  });

  final String kind; // frontmatter, phpBlock, expr, directive
  final int startOffset;
  final int endOffset;
  final int startLine; // 0-based line in original .qhtml
  final String code;
}

class _ApiDoc {
  const _ApiDoc(this.name, this.signature, this.doc, {this.insertText});
  final String name;
  final String signature;
  final String doc;
  final String? insertText;
}

const _webApiDocs = <_ApiDoc>[
  _ApiDoc('asset', 'web.asset(path: String) -> String',
      'Returns a content-hashed URL for a file in `public/` (e.g. `/css/app.css?v=...`).'),
  _ApiDoc('escape', 'web.escape(value: Object?) -> String',
      'HTML-escapes a value to prevent XSS.'),
  _ApiDoc('write', 'web.write(html: Object?)',
      'Appends raw HTML text directly to the response body.'),
  _ApiDoc('echo', 'web.echo(html: Object?)',
      'Alias for `web.write(...)`: appends raw HTML directly to the response body.'),
  _ApiDoc('writeEscaped', 'web.writeEscaped(text: Object?)',
      'Appends HTML-escaped text directly to the response body.'),
  _ApiDoc('include', 'web.include(templatePath: String, [data: Map]) -> String',
      'Renders a partial `.qhtml` template and returns its HTML.'),
  _ApiDoc('layout', 'web.layout(path: String, [data: Map])',
      'Overrides the layout template for this page (pass `"none"` to disable layouts).'),
  _ApiDoc('slot', 'web.slot() -> String',
      'Returns the rendered child page HTML inside a `_layout.qhtml` file.'),
  _ApiDoc('cacheVersion', 'web.cacheVersion() -> String',
      'Returns the active client cache version string.'),
  _ApiDoc('session', 'web.session(key: String, [default]) -> Object?',
      'Reads a value from the current HTTP session.'),
  _ApiDoc('setSession', 'web.setSession(key: String, value: Object?)',
      'Stores a value in the current HTTP session.'),
  _ApiDoc('flash', 'web.flash(key: String, [default]) -> Object?',
      'Reads and consumes a one-time flash message from the session.'),
  _ApiDoc('setFlash', 'web.setFlash(key: String, value: Object?)',
      'Sets a one-time flash message for the next request.'),
  _ApiDoc('csrfToken', 'web.csrfToken() -> String',
      'Returns the CSRF token for the active session.'),
  _ApiDoc('verifyCsrf', 'web.verifyCsrf([token: String]) -> bool',
      'Verifies a submitted CSRF token against the active session.'),
  _ApiDoc(
      'publish',
      'web.publish(channel: String, event: String, data: Object?) -> int',
      'Broadcasts a real-time event to all SSE and WebSocket subscribers on `channel`.'),
  _ApiDoc('reactivity', 'web.reactivity(enabled: bool)',
      'Enables or disables `/_quds/live.js` injection for this page.'),
  _ApiDoc('isPartial', 'web.isPartial() -> bool',
      'Returns `true` if this request came from a Quds Live partial update.'),
  _ApiDoc('partialTarget', 'web.partialTarget() -> String?',
      'Returns the `X-Quds-Target` CSS selector for a partial request.'),
  _ApiDoc('setLocal', 'web.setLocal(key: String, value: Object?)',
      'Attaches request-scoped data shared across middleware, pages, and nested layouts.'),
  _ApiDoc('local', 'web.local(key: String, [default]) -> Object?',
      'Reads request-scoped data set by middleware or parent handlers.'),
  _ApiDoc(
      'hashPassword',
      'web.hashPassword(password: String, [rounds: int]) -> String',
      'Hashes a password using salted iterated SHA-256 (`qpw\$sha256\$...`).'),
  _ApiDoc(
      'verifyPassword',
      'web.verifyPassword(password: String, hash: String) -> bool',
      'Verifies a plaintext password against a stored `web.hashPassword(...)` hash.'),
  _ApiDoc('login', 'web.login(user: Map) -> Map',
      'Signs in a user map into the active HTTP session.'),
  _ApiDoc('logout', 'web.logout()',
      'Clears the authenticated user from the active HTTP session.'),
  _ApiDoc('user', 'web.user() -> Map?',
      'Returns the currently authenticated user map, or `null`.'),
  _ApiDoc('isAuthenticated', 'web.isAuthenticated() -> bool',
      'Returns `true` if a user is logged into the active session.'),
  _ApiDoc('requireAuth', 'web.requireAuth([redirectTo: String]) -> Map',
      'Ensures the request is authenticated; redirects or aborts with 401 otherwise.'),
  _ApiDoc('requireRole', 'web.requireRole(role: String) -> Map',
      'Ensures the authenticated user has `role`; aborts with 401/403 otherwise.'),
  _ApiDoc('vizSvg', 'web.vizSvg([output, width:, height:]) -> String',
      'Renders a `quds:viz` plot or geometry scene directly to inline SVG.'),
];

const _reqApiDocs = <_ApiDoc>[
  _ApiDoc('method', 'req.method() -> String',
      'HTTP method (GET, POST, PUT, DELETE, ...).'),
  _ApiDoc('path', 'req.path() -> String',
      'Request URL path (e.g. `/patients/42`).'),
  _ApiDoc('param', 'req.param(name: String, [default]) -> String?',
      'Reads a dynamic route segment parameter (e.g. `[id]`).'),
  _ApiDoc('query', 'req.query(name: String, [default]) -> String?',
      'Reads a URL query string parameter.'),
  _ApiDoc('post', 'req.post(name: String, [default]) -> Object?',
      'Reads a submitted form or JSON POST body field.'),
  _ApiDoc('input', 'req.input(name: String, [default]) -> Object?',
      'Reads an input field from JSON body, form body, query string, or route params.'),
  _ApiDoc(
      'json', 'req.json() -> Object', 'Returns the parsed JSON request body.'),
  _ApiDoc('require', 'req.require(fields: List<String>) -> Map',
      'Validates required fields or aborts with HTTP 400.'),
  _ApiDoc('header', 'req.header(name: String, [default]) -> String?',
      'Reads a request HTTP header (case-insensitive).'),
  _ApiDoc('cookie', 'req.cookie(name: String, [default]) -> String?',
      'Reads a request cookie value.'),
  _ApiDoc('env', 'req.env(key: String, [default]) -> String?',
      'Reads a configuration value from `.env` / environment.'),
  _ApiDoc('isPartial', 'req.isPartial() -> bool',
      'Returns `true` when `X-Quds-Partial: 1` or `X-Quds-Fragment: 1` is present.'),
  _ApiDoc('isFragment', 'req.isFragment() -> bool',
      'Returns `true` when the client requested a layout-free HTML fragment.'),
  _ApiDoc('partialTarget', 'req.partialTarget() -> String?',
      'Returns the `X-Quds-Target` selector header if present.'),
  _ApiDoc('set', 'req.set(key: String, value: Object?)',
      'Stores request-scoped local state for downstream middleware, page, and layouts.'),
  _ApiDoc('get', 'req.get(key: String, [default]) -> Object?',
      'Reads request-scoped local state set by middleware.'),
];

const _resApiDocs = <_ApiDoc>[
  _ApiDoc(
      'status', 'res.status(code: int)', 'Sets the HTTP response status code.'),
  _ApiDoc('setHeader', 'res.setHeader(name: String, value: String)',
      'Sets a custom HTTP response header.'),
  _ApiDoc(
      'setCookie',
      'res.setCookie(name: String, value: String, [maxAge:, httpOnly:, sameSite:])',
      'Adds a `Set-Cookie` header to the response.'),
  _ApiDoc(
      'cache',
      'res.cache(maxAge: int, [public:, immutable:, noStore:, version:])',
      'Configures client HTTP caching (`Cache-Control` + `ETag` + `304`).'),
  _ApiDoc('etag', 'res.etag(tag: String)',
      'Sets an explicit ETag for the response.'),
  _ApiDoc('json', 'res.json(data: Object?, [status: int])',
      'Sends a JSON response.'),
  _ApiDoc('html', 'res.html(markup: String, [status: int])',
      'Sends an HTML response.'),
  _ApiDoc('render', 'res.render(templatePath: String, [data: Map])',
      'Renders a `.qhtml` template as the HTTP response.'),
  _ApiDoc('redirect', 'res.redirect(url: String, [status: int])',
      'Aborts execution and sends an HTTP redirect.'),
  _ApiDoc('abort', 'res.abort(status: int, [message: String])',
      'Aborts execution with an HTTP error status.'),
  _ApiDoc('reactivity', 'res.reactivity(enabled: bool)',
      'Overrides `/_quds/live.js` injection for this page (`false` disables reactivity).'),
  _ApiDoc(
      'sse',
      'res.sse(channel: String, [initialEvent:, initialData:, heartbeatSec:])',
      'Upgrades this route to a live Server-Sent Events (SSE) stream on `channel`.'),
  _ApiDoc('websocket', 'res.websocket(channel: String)',
      'Upgrades this route to a live WebSocket room on `channel`.'),
  _ApiDoc('writeChunk', 'res.writeChunk(html: String)',
      'Appends an explicit chunk for chunked Streaming SSR delivery.'),
  _ApiDoc('flush', 'res.flush()',
      'Marks the current response buffer as a flushed chunk for Streaming SSR.'),
];

const _topLevelBuiltins = <_ApiDoc>[
  _ApiDoc('web', 'quds:web module',
      'Quds Web helpers (`web.asset`, `web.session`, `web.publish`, `web.login`, `web.reactivity`, ...).'),
  _ApiDoc('req', 'QudsWebRequest',
      'Incoming HTTP request (`req.param`, `req.query`, `req.input`, `req.env`, `req.isPartial`, ...).'),
  _ApiDoc('res', 'QudsWebResponse',
      'HTTP response controller (`res.status`, `res.cache`, `res.redirect`, `res.reactivity`, `res.sse`, ...).'),
  _ApiDoc('echo', 'echo(html: Object?)',
      'Outputs raw HTML directly into the `.qhtml` response body (works inside `<?quds ... ?>`).'),
  _ApiDoc('echoEscaped', 'echoEscaped(text: Object?)',
      'Outputs XSS-safe HTML-escaped text into the `.qhtml` response body.'),
  _ApiDoc('raw', 'raw(html: Object?)',
      'Outputs trusted raw HTML directly into the `.qhtml` response body.'),
  _ApiDoc('esc', 'esc(value: Object?) -> String',
      'Escapes `<`, `>`, `&`, `"`, and `\'` for safe HTML interpolation.'),
];

const _liveHtmlAttrs = <_ApiDoc>[
  _ApiDoc('q-get', 'q-get="/path"',
      'Quds Live: fetches `/path` via GET and swaps the target element without full page reload.',
      insertText: 'q-get="\$1"'),
  _ApiDoc('q-post', 'q-post="/path"',
      'Quds Live: submits via POST and swaps the target element without full page reload.',
      insertText: 'q-post="\$1"'),
  _ApiDoc('q-put', 'q-put="/path"', 'Quds Live: sends a PUT partial request.',
      insertText: 'q-put="\$1"'),
  _ApiDoc('q-delete', 'q-delete="/path"',
      'Quds Live: sends a DELETE partial request.',
      insertText: 'q-delete="\$1"'),
  _ApiDoc('q-target', 'q-target="#selector"',
      'Quds Live: CSS selector of the element to update (`this` by default).',
      insertText: 'q-target="#\$1"'),
  _ApiDoc('q-swap', 'q-swap="innerHTML|outerHTML|beforeend|afterbegin|none"',
      'Quds Live: controls how returned HTML replaces or appends to the target.',
      insertText: 'q-swap="innerHTML"'),
  _ApiDoc('q-fragment', 'q-fragment',
      'Quds Live: sends `X-Quds-Fragment: 1` so the server skips `_layout.qhtml` and returns only the fragment.'),
  _ApiDoc(
      'q-trigger',
      'q-trigger="click|submit|input delay:300ms|load|every 5s"',
      'Quds Live: custom trigger event or explicit polling interval.',
      insertText: 'q-trigger="\$1"'),
  _ApiDoc('q-confirm', 'q-confirm="Message"',
      'Quds Live: asks for browser confirmation before sending the partial request.',
      insertText: 'q-confirm="\$1"'),
  _ApiDoc('q-boost', 'q-boost',
      'Quds Live: enables soft SPA-like navigation on links inside this element (use `data-q-reload` to opt out).'),
  _ApiDoc('q-sse', 'q-sse="/events"',
      'Quds Live: connects to a Quds Web SSE endpoint and updates DOM live.',
      insertText: 'q-sse="\$1"'),
  _ApiDoc('q-sse-swap', 'q-sse-swap="eventName"',
      'Quds Live: SSE event name to listen for on a `q-sse` element.',
      insertText: 'q-sse-swap="\$1"'),
  _ApiDoc('data-q-reload', 'data-q-reload',
      'Quds Live: opts this link out of `q-boost` soft navigation and forces a normal browser reload.'),
];

/// Computes LSP diagnostics for a `.qhtml` template (both template tag errors
/// and embedded Quds syntax errors inside frontmatter & `<?quds ... ?>`).
List<Map<String, dynamic>> qhtmlDiagnostics(
  String source, {
  String file = '<template.qhtml>',
}) {
  final out = <Map<String, dynamic>>[];

  // 1. Validate `.qhtml` template structure via official transpiler.
  try {
    QudsQhtmlTranspiler.transpile(source, filePath: file);
  } on CompilerException catch (err) {
    final line = (err.span.line - 1).clamp(0, 1 << 20);
    final col = (err.span.column - 1).clamp(0, 1 << 20);
    final len = err.span.length > 0 ? err.span.length : 1;
    out.add({
      'range': {
        'start': {'line': line, 'character': col},
        'end': {'line': line, 'character': col + len},
      },
      'severity': 1,
      'code': err.code,
      'source': 'quds-qhtml',
      'message': err.message,
    });
    return out;
  }

  // 2. Syntax-check embedded Quds blocks (`---` frontmatter and `<?quds ... ?>`).
  for (final block in _extractEmbeddedBlocks(source)) {
    if (block.kind != 'frontmatter' && block.kind != 'phpBlock') continue;
    final prepared = _dedentWithOffset(block.code);
    if (prepared.text.trim().isEmpty) continue;
    // Normalize bare `echo "..."` inside phpBlock before syntax check.
    final checkSource = block.kind == 'phpBlock'
        ? _normalizePhpBlockForParse(prepared.text)
        : prepared.text;
    try {
      Parser(Lexer().tokenize(checkSource, file: file)).parse();
    } on CompilerException catch (err) {
      final errLine =
          block.startLine + prepared.firstNonEmptyLine + err.span.line - 1;
      final errCol = prepared.minIndent + (err.span.column - 1);
      final len = err.span.length > 0 ? err.span.length : 1;
      out.add({
        'range': {
          'start': {
            'line': errLine < 0 ? 0 : errLine,
            'character': errCol < 0 ? 0 : errCol
          },
          'end': {
            'line': errLine < 0 ? 0 : errLine,
            'character': (errCol < 0 ? 0 : errCol) + len
          },
        },
        'severity': 1,
        'code': err.code,
        'source': 'quds',
        'message': err.message,
      });
    }
  }

  return out;
}

/// Computes context-aware LSP completion items for `.qhtml` at 0-based `(line, character)`.
List<Map<String, dynamic>> qhtmlCompletions(
  String source,
  int line,
  int character,
) {
  final offset = _offsetAt(source, line, character);
  final blocks = _extractEmbeddedBlocks(source);
  final active = _blockAtOffset(blocks, offset);

  final lineText = _lineText(source, line);
  final prefix = character <= lineText.length
      ? lineText.substring(0, character)
      : lineText;

  if (active != null) {
    // Member completion on `web.`, `req.`, `res.`
    final memberMatch =
        RegExp(r'\b(web|req|res)\.([A-Za-z0-9_]*)$').firstMatch(prefix);
    if (memberMatch != null) {
      final receiver = memberMatch.group(1)!;
      final filter = (memberMatch.group(2) ?? '').toLowerCase();
      final docs = switch (receiver) {
        'web' => _webApiDocs,
        'req' => _reqApiDocs,
        'res' => _resApiDocs,
        _ => const <_ApiDoc>[],
      };
      return [
        for (final d in docs)
          if (filter.isEmpty || d.name.toLowerCase().startsWith(filter))
            {
              'label': d.name,
              'kind': 2, // Method
              'detail': d.signature,
              'documentation': {'kind': 'markdown', 'value': d.doc},
            },
      ];
    }

    final wordMatch = RegExp(r'([A-Za-z_][A-Za-z0-9_]*)$').firstMatch(prefix);
    final filter = (wordMatch?.group(1) ?? '').toLowerCase();
    final items = <Map<String, dynamic>>[];
    final seen = <String>{};

    // 1. Local bindings & functions declared in frontmatter / <?quds ?>
    for (final binding in _collectLocalBindings(blocks)) {
      if (filter.isNotEmpty && !binding.name.toLowerCase().startsWith(filter)) {
        continue;
      }
      if (!seen.add(binding.name)) continue;
      items.add({
        'label': binding.name,
        'kind': binding.isFunction ? 3 : 6,
        'detail': binding.detail,
      });
    }

    // 2. Quds Web top-level builtins
    for (final d in _topLevelBuiltins) {
      if (filter.isNotEmpty && !d.name.toLowerCase().startsWith(filter)) {
        continue;
      }
      if (!seen.add(d.name)) continue;
      items.add({
        'label': d.name,
        'kind': d.name == 'web' || d.name == 'req' || d.name == 'res' ? 9 : 3,
        'detail': d.signature,
        'documentation': {'kind': 'markdown', 'value': d.doc},
      });
    }

    // 3. Quds keywords
    const keywords = [
      'if',
      'else',
      'for',
      'in',
      'while',
      'return',
      'var',
      'const',
      'use',
      'as',
      'class',
      'match',
      'true',
      'false',
      'null',
      'print',
    ];
    for (final kw in keywords) {
      if (filter.isNotEmpty && !kw.startsWith(filter)) continue;
      if (!seen.add(kw)) continue;
      items.add({'label': kw, 'kind': 14});
    }
    return items;
  }

  // Outside Quds regions (HTML): offer `q-*` reactivity attributes + `.qhtml` snippets.
  final attrFilter =
      (RegExp(r'([A-Za-z0-9_-]*)$').firstMatch(prefix)?.group(1) ?? '')
          .toLowerCase();
  final items = <Map<String, dynamic>>[];
  for (final attr in _liveHtmlAttrs) {
    if (attrFilter.isNotEmpty &&
        !attr.name.toLowerCase().startsWith(attrFilter)) {
      continue;
    }
    items.add({
      'label': attr.name,
      'kind': 10, // Property
      'detail': attr.signature,
      'documentation': {'kind': 'markdown', 'value': attr.doc},
      if (attr.insertText != null) 'insertText': attr.insertText,
      if (attr.insertText != null) 'insertTextFormat': 2,
    });
  }
  const snippets = [
    ('<?quds', 'Inline Quds block', '<?quds\n  \$0\n?>'),
    ('<?=', 'Escaped Quds expression', '<?= \$1 ?>'),
    ('{{', 'Template expression (escaped)', '{{ \$1 }}'),
    ('{% if', 'Template if block', '{% if \$1 %}\n  \$0\n{% endif %}'),
    (
      '{% for',
      'Template for loop',
      '{% for \$1 in \$2 %}\n  \$0\n{% endfor %}'
    ),
    ('{% include', 'Include partial template', '{% include "\$1" %}'),
  ];
  for (final s in snippets) {
    if (attrFilter.isEmpty || s.$1.toLowerCase().contains(attrFilter)) {
      items.add({
        'label': s.$1,
        'kind': 15, // Snippet
        'detail': s.$2,
        'insertText': s.$3,
        'insertTextFormat': 2,
      });
    }
  }
  return items;
}

/// Computes Markdown hover documentation for `.qhtml` at 0-based `(line, character)`.
Map<String, dynamic>? qhtmlHover(String source, int line, int character) {
  final lineText = _lineText(source, line);
  if (lineText.isEmpty || character > lineText.length) return null;

  // Check `q-*` / `data-q-reload` reactivity attributes in HTML.
  final attrSpan = _tokenAt(lineText, character, allowHyphen: true);
  if (attrSpan != null) {
    for (final a in _liveHtmlAttrs) {
      if (a.name == attrSpan.word) {
        return _markdownHover('```html\n${a.signature}\n```\n\n${a.doc}');
      }
    }
  }

  final offset = _offsetAt(source, line, character);
  final blocks = _extractEmbeddedBlocks(source);
  final active = _blockAtOffset(blocks, offset);
  if (active == null) return null;

  final span = _tokenAt(lineText, character, allowHyphen: false);
  if (span == null) return null;

  // Check qualified `web.foo` / `req.foo` / `res.foo`
  if (span.start >= 2 && lineText[span.start - 1] == '.') {
    final beforeDot = lineText.substring(0, span.start - 1);
    final recvMatch = RegExp(r'\b(web|req|res)$').firstMatch(beforeDot);
    if (recvMatch != null) {
      final recv = recvMatch.group(1)!;
      final docs = switch (recv) {
        'web' => _webApiDocs,
        'req' => _reqApiDocs,
        'res' => _resApiDocs,
        _ => const <_ApiDoc>[],
      };
      for (final d in docs) {
        if (d.name == span.word) {
          return _markdownHover('```quds\n${d.signature}\n```\n\n${d.doc}');
        }
      }
    }
  }

  for (final d in _topLevelBuiltins) {
    if (d.name == span.word) {
      return _markdownHover('```quds\n${d.signature}\n```\n\n${d.doc}');
    }
  }

  for (final b in _collectLocalBindings(blocks)) {
    if (b.name == span.word) {
      return _markdownHover(
          '```quds\n${b.detail}\n```\n\nDeclared in this `.qhtml` template.');
    }
  }

  return null;
}

Map<String, dynamic> _markdownHover(String markdown) => {
      'contents': {'kind': 'markdown', 'value': markdown},
    };

List<_EmbeddedBlock> _extractEmbeddedBlocks(String rawSource) {
  final source = rawSource.replaceAll('\r\n', '\n');
  final blocks = <_EmbeddedBlock>[];
  var pos = 0;

  // 1. Optional top frontmatter `---` ... `---`
  final trimmedStart = source.trimLeft();
  if (trimmedStart.startsWith('---\n') || trimmedStart == '---') {
    final startIdx = source.indexOf('---');
    final closeIdx = source.indexOf('\n---', startIdx + 3);
    if (closeIdx >= 0) {
      final codeStart = startIdx + 3;
      final code = source.substring(codeStart, closeIdx);
      blocks.add(_EmbeddedBlock(
        kind: 'frontmatter',
        startOffset: codeStart,
        endOffset: closeIdx,
        startLine: _lineOfOffset(source, codeStart),
        code: code,
      ));
      pos = closeIdx + 4;
    }
  }

  // 2. Body embedded regions: `<?quds ... ?>`, `<?= ... ?>`, `<?!= ... ?>`,
  //    `{{{ ... }}}`, `{{ ... }}`, `{% ... %}`
  while (pos < source.length) {
    if (source.startsWith('<?!=', pos)) {
      final end = source.indexOf('?>', pos + 4);
      if (end < 0) break;
      blocks.add(_EmbeddedBlock(
        kind: 'expr',
        startOffset: pos + 4,
        endOffset: end,
        startLine: _lineOfOffset(source, pos + 4),
        code: source.substring(pos + 4, end),
      ));
      pos = end + 2;
      continue;
    }
    if (source.startsWith('<?=', pos)) {
      final end = source.indexOf('?>', pos + 3);
      if (end < 0) break;
      blocks.add(_EmbeddedBlock(
        kind: 'expr',
        startOffset: pos + 3,
        endOffset: end,
        startLine: _lineOfOffset(source, pos + 3),
        code: source.substring(pos + 3, end),
      ));
      pos = end + 2;
      continue;
    }
    if (source.startsWith('<?quds', pos) &&
        (pos + 6 >= source.length ||
            RegExp(r'[\s?]').hasMatch(source[pos + 6]))) {
      final end = source.indexOf('?>', pos + 6);
      if (end < 0) break;
      blocks.add(_EmbeddedBlock(
        kind: 'phpBlock',
        startOffset: pos + 6,
        endOffset: end,
        startLine: _lineOfOffset(source, pos + 6),
        code: source.substring(pos + 6, end),
      ));
      pos = end + 2;
      continue;
    }
    if (source.startsWith('{{{', pos)) {
      final end = source.indexOf('}}}', pos + 3);
      if (end < 0) break;
      blocks.add(_EmbeddedBlock(
        kind: 'expr',
        startOffset: pos + 3,
        endOffset: end,
        startLine: _lineOfOffset(source, pos + 3),
        code: source.substring(pos + 3, end),
      ));
      pos = end + 3;
      continue;
    }
    if (source.startsWith('{{', pos)) {
      final end = source.indexOf('}}', pos + 2);
      if (end < 0) break;
      blocks.add(_EmbeddedBlock(
        kind: 'expr',
        startOffset: pos + 2,
        endOffset: end,
        startLine: _lineOfOffset(source, pos + 2),
        code: source.substring(pos + 2, end),
      ));
      pos = end + 2;
      continue;
    }
    if (source.startsWith('{%', pos)) {
      final end = source.indexOf('%}', pos + 2);
      if (end < 0) break;
      blocks.add(_EmbeddedBlock(
        kind: 'directive',
        startOffset: pos + 2,
        endOffset: end,
        startLine: _lineOfOffset(source, pos + 2),
        code: source.substring(pos + 2, end),
      ));
      pos = end + 2;
      continue;
    }
    pos++;
  }

  return blocks;
}

_EmbeddedBlock? _blockAtOffset(List<_EmbeddedBlock> blocks, int offset) {
  for (final b in blocks) {
    if (offset >= b.startOffset && offset <= b.endOffset) return b;
  }
  return null;
}

List<({String name, String detail, bool isFunction})> _collectLocalBindings(
  List<_EmbeddedBlock> blocks,
) {
  final out = <({String name, String detail, bool isFunction})>[];
  final seen = <String>{};
  final assignRe = RegExp(
      r'^\s*(?:var\s+|const\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]+)?=\s*(.+)$');
  final fnRe = RegExp(
      r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)\s*(?:->\s*([^:]+))?:');
  final aliasRe = RegExp(r'^\s*use\s+\S+\s+as\s+([A-Za-z_][A-Za-z0-9_]*)');
  for (final b in blocks) {
    if (b.kind != 'frontmatter' && b.kind != 'phpBlock') continue;
    for (final line in b.code.split('\n')) {
      final a = aliasRe.firstMatch(line);
      if (a != null && seen.add(a.group(1)!)) {
        out.add((name: a.group(1)!, detail: line.trim(), isFunction: false));
        continue;
      }
      final f = fnRe.firstMatch(line);
      if (f != null && seen.add(f.group(1)!)) {
        out.add((name: f.group(1)!, detail: line.trim(), isFunction: true));
        continue;
      }
      final v = assignRe.firstMatch(line);
      if (v != null && seen.add(v.group(1)!)) {
        out.add((name: v.group(1)!, detail: line.trim(), isFunction: false));
      }
    }
  }
  return out;
}

({String text, int minIndent, int firstNonEmptyLine}) _dedentWithOffset(
  String raw,
) {
  final lines = raw.replaceAll('\r\n', '\n').split('\n');
  var first = 0;
  while (first < lines.length && lines[first].trim().isEmpty) {
    first++;
  }
  var last = lines.length - 1;
  while (last >= first && lines[last].trim().isEmpty) {
    last--;
  }
  if (first > last) return (text: '', minIndent: 0, firstNonEmptyLine: 0);
  final slice = lines.sublist(first, last + 1);
  var minLead = 1 << 30;
  for (final l in slice) {
    if (l.trim().isEmpty) continue;
    final lead = l.length - l.trimLeft().length;
    if (lead < minLead) minLead = lead;
  }
  if (minLead == 1 << 30) minLead = 0;
  final dedented = [
    for (final l in slice)
      if (l.trim().isEmpty)
        ''
      else if (l.length >= minLead)
        l.substring(minLead)
      else
        l.trimLeft(),
  ].join('\n');
  return (text: dedented, minIndent: minLead, firstNonEmptyLine: first);
}

String _normalizePhpBlockForParse(String source) {
  return source.split('\n').map((line) {
    final leadLen = line.length - line.trimLeft().length;
    final lead = line.substring(0, leadLen);
    final trimmed = line.substring(leadLen);
    if (trimmed.startsWith('echo ') &&
        trimmed.length > 5 &&
        !trimmed.substring(5).trimLeft().startsWith('=')) {
      return '${lead}echo(${trimmed.substring(5).trim()})';
    }
    return line;
  }).join('\n');
}

int _lineOfOffset(String source, int offset) {
  var line = 0;
  final end = offset.clamp(0, source.length);
  for (var i = 0; i < end; i++) {
    if (source.codeUnitAt(i) == 10) line++;
  }
  return line;
}

int _offsetAt(String rawSource, int line, int character) {
  final source = rawSource.replaceAll('\r\n', '\n');
  var curLine = 0;
  var i = 0;
  while (i < source.length && curLine < line) {
    if (source.codeUnitAt(i) == 10) curLine++;
    i++;
  }
  var lineEnd = source.indexOf('\n', i);
  if (lineEnd < 0) lineEnd = source.length;
  return (i + character).clamp(i, lineEnd);
}

String _lineText(String rawSource, int line) {
  final lines = rawSource.replaceAll('\r\n', '\n').split('\n');
  if (line < 0 || line >= lines.length) return '';
  return lines[line];
}

({String word, int start, int end})? _tokenAt(
  String line,
  int character, {
  required bool allowHyphen,
}) {
  bool isWord(int code) {
    final isAlpha = (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
    final isDigit = code >= 48 && code <= 57;
    return isAlpha || isDigit || code == 95 || (allowHyphen && code == 45);
  }

  if (line.isEmpty) return null;
  var idx = character.clamp(0, line.length - 1);
  if (!isWord(line.codeUnitAt(idx))) {
    if (idx > 0 && isWord(line.codeUnitAt(idx - 1))) {
      idx--;
    } else {
      return null;
    }
  }
  var start = idx;
  while (start > 0 && isWord(line.codeUnitAt(start - 1))) {
    start--;
  }
  var end = idx + 1;
  while (end < line.length && isWord(line.codeUnitAt(end))) {
    end++;
  }
  return (word: line.substring(start, end), start: start, end: end);
}
