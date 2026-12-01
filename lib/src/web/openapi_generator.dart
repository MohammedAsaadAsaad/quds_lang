/// Pure-Dart OpenAPI 3.1.0 specification generator and self-contained
/// interactive API explorer page (`/_quds/openapi.json` & `/_quds/docs`).
library;

import 'dart:convert';

import 'web_types.dart';

/// Metadata describing one documented HTTP endpoint for OpenAPI 3.1 export.
class QudsApiEndpointDoc {
  const QudsApiEndpointDoc({
    required this.method,
    required this.path,
    this.summary,
    this.description,
    this.tags = const [],
    this.authRequired = false,
    this.roles = const [],
    this.requestSchema,
    this.responseSchema,
  });

  final String method;
  final String path;
  final String? summary;
  final String? description;
  final List<String> tags;
  final bool authRequired;
  final List<String> roles;
  final Map<String, Object?>? requestSchema;
  final Map<String, Object?>? responseSchema;
}

/// Generates an OpenAPI 3.1.0 JSON specification and a zero-CDN interactive
/// API documentation explorer page from discovered Quds Web routes.
class QudsOpenApiGenerator {
  const QudsOpenApiGenerator._();

  static Map<String, Object?> generateSpec({
    required String title,
    String version = '1.0.0',
    String? serverUrl,
    required List<QudsApiEndpointDoc> endpoints,
  }) {
    final paths = <String, Map<String, Object?>>{};

    for (final ep in endpoints) {
      final openApiPath = _normalizeOpenApiPath(ep.path);
      final methodKey = ep.method.toLowerCase();
      final pathParams = _extractPathParams(openApiPath);

      final op = <String, Object?>{
        'summary': ep.summary ?? '${ep.method.toUpperCase()} $openApiPath',
        if (ep.description != null && ep.description!.isNotEmpty)
          'description': ep.description,
        if (ep.tags.isNotEmpty) 'tags': ep.tags,
        if (pathParams.isNotEmpty)
          'parameters': [
            for (final p in pathParams)
              {
                'name': p,
                'in': 'path',
                'required': true,
                'schema': {'type': 'string'},
              },
          ],
        if (ep.authRequired || ep.roles.isNotEmpty)
          'security': [
            {'bearerAuth': ep.roles},
          ],
        if (ep.requestSchema != null &&
            (methodKey == 'post' || methodKey == 'put' || methodKey == 'patch'))
          'requestBody': {
            'required': true,
            'content': {
              'application/json': {
                'schema': _toJsonSchema(ep.requestSchema!),
              },
            },
          },
        'responses': {
          '200': {
            'description': 'Successful response',
            if (ep.responseSchema != null)
              'content': {
                'application/json': {
                  'schema': _toJsonSchema(ep.responseSchema!),
                },
              },
          },
          if (ep.authRequired || ep.roles.isNotEmpty)
            '401': {'description': 'Unauthorized (RFC 7807 ProblemDetails)'},
          if (ep.roles.isNotEmpty)
            '403': {'description': 'Forbidden (RFC 7807 ProblemDetails)'},
          if (ep.requestSchema != null)
            '422': {
              'description': 'Validation error (RFC 7807 ProblemDetails)'
            },
        },
      };

      paths.putIfAbsent(openApiPath, () => {})[methodKey] = op;
    }

    return {
      'openapi': '3.1.0',
      'info': {
        'title': title,
        'version': version,
      },
      if (serverUrl != null && serverUrl.isNotEmpty)
        'servers': [
          {'url': serverUrl},
        ],
      'components': {
        'securitySchemes': {
          'bearerAuth': {
            'type': 'http',
            'scheme': 'bearer',
            'bearerFormat': 'JWT',
          },
        },
      },
      'paths': paths,
    };
  }

  /// Renders a self-contained HTML interactive API Explorer page with zero
  /// external CDN dependencies, fetching [specUrl] live and allowing users to
  /// send test requests with custom headers, Bearer JWT, and JSON body.
  static String renderDocsHtml({
    required String title,
    String specUrl = '/_quds/openapi.json',
  }) {
    final safeTitle = escapeHtml(title);
    final safeSpecUrl = jsonEncode(specUrl);
    return '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$safeTitle — API Explorer</title>
<style>
  :root { --bg:#0b111c; --card:#101827; --border:#223047; --text:#f8fafc; --muted:#94a3b8; --accent:#10b981; }
  body { margin:0; font-family:system-ui,-apple-system,sans-serif; background:var(--bg); color:var(--text); }
  header { padding:18px 24px; border-bottom:1px solid var(--border); display:flex; gap:14px; align-items:center; flex-wrap:wrap; }
  h1 { margin:0; font-size:19px; }
  .badge { background:#10b98122; color:#34d399; border:1px solid #10b98155; border-radius:99px; padding:3px 10px; font-size:12px; font-weight:700; }
  main { max-width:980px; margin:20px auto; padding:0 16px 40px; }
  .authbar { background:var(--card); border:1px solid var(--border); border-radius:12px; padding:12px; margin-bottom:16px; display:flex; gap:10px; align-items:center; }
  input, textarea { background:#070b12; color:var(--text); border:1px solid var(--border); border-radius:8px; padding:8px 10px; font-family:monospace; font-size:12.5px; }
  .ep { background:var(--card); border:1px solid var(--border); border-radius:12px; margin-bottom:12px; overflow:hidden; }
  .ep-head { padding:12px 14px; display:flex; gap:10px; align-items:center; cursor:pointer; }
  .m { font-family:monospace; font-weight:700; font-size:12px; padding:3px 8px; border-radius:6px; min-width:56px; text-align:center; }
  .m-get { background:#0284c733; color:#38bdf8; }
  .m-post { background:#05966933; color:#34d399; }
  .m-put,.m-patch { background:#d9770633; color:#fbbf24; }
  .m-delete { background:#e11d4833; color:#fb7185; }
  .ep-body { padding:12px 14px; border-top:1px solid var(--border); display:none; }
  .ep.open .ep-body { display:block; }
  button { background:var(--accent); color:#04130d; border:0; border-radius:8px; padding:8px 14px; font-weight:700; cursor:pointer; }
  pre { background:#070b12; border:1px solid var(--border); border-radius:8px; padding:10px; overflow:auto; font-size:12px; }
</style>
</head>
<body>
<header>
  <h1>$safeTitle</h1>
  <span class="badge">OpenAPI 3.1</span>
  <a href=$safeSpecUrl style="color:#38bdf8;font-size:13px;margin-left:auto">openapi.json</a>
</header>
<main>
  <div class="authbar">
    <span style="font-size:13px;color:var(--muted)">Bearer JWT:</span>
    <input id="jwt" style="flex:1" placeholder="Optional JWT token for protected endpoints">
  </div>
  <div id="list">Loading OpenAPI schema...</div>
</main>
<script>
(async () => {
  const res = await fetch($safeSpecUrl);
  const spec = await res.json();
  const root = document.getElementById('list');
  root.innerHTML = '';
  const paths = spec.paths || {};
  for (const [path, ops] of Object.entries(paths)) {
    for (const [method, op] of Object.entries(ops)) {
      const card = document.createElement('div');
      card.className = 'ep';
      const head = document.createElement('div');
      head.className = 'ep-head';
      head.innerHTML = '<span class="m m-' + method + '">' + method.toUpperCase() + '</span><code>' + path + '</code><span style="color:#94a3b8;font-size:13px;margin-left:8px">' + (op.summary || '') + '</span>';
      const body = document.createElement('div');
      body.className = 'ep-body';
      const urlIn = document.createElement('input');
      urlIn.value = path;
      urlIn.style.width = '65%';
      const runBtn = document.createElement('button');
      runBtn.textContent = 'Send';
      runBtn.style.marginLeft = '8px';
      const bodyIn = document.createElement('textarea');
      bodyIn.rows = 4;
      bodyIn.style.width = '98%';
      bodyIn.style.marginTop = '8px';
      bodyIn.placeholder = '{"key": "value"}';
      const out = document.createElement('pre');
      out.textContent = 'Response will appear here.';
      runBtn.onclick = async () => {
        const headers = {};
        const jwt = document.getElementById('jwt').value.trim();
        if (jwt) headers['Authorization'] = 'Bearer ' + jwt;
        const init = { method: method.toUpperCase(), headers };
        if (['post','put','patch'].includes(method) && bodyIn.value.trim()) {
          headers['Content-Type'] = 'application/json';
          init.body = bodyIn.value;
        }
        const r = await fetch(urlIn.value, init);
        const t = await r.text();
        out.textContent = 'HTTP ' + r.status + '\\n' + t;
      };
      body.append(urlIn, runBtn);
      if (['post','put','patch'].includes(method)) body.append(bodyIn);
      body.append(out);
      head.onclick = () => card.classList.toggle('open');
      card.append(head, body);
      root.append(card);
    }
  }
})();
</script>
</body>
</html>''';
  }

  static String _normalizeOpenApiPath(String raw) {
    var p = raw.trim();
    if (!p.startsWith('/')) p = '/$p';
    // Convert `:id` or `[id]` segments to `{id}`.
    p = p.replaceAllMapped(
        RegExp(r':([A-Za-z0-9_]+)'), (m) => '{${m.group(1)}}');
    p = p.replaceAllMapped(
        RegExp(r'\[([A-Za-z0-9_]+)\]'), (m) => '{${m.group(1)}}');
    return p;
  }

  static List<String> _extractPathParams(String openApiPath) => [
        for (final m in RegExp(r'\{([A-Za-z0-9_]+)\}').allMatches(openApiPath))
          m.group(1)!,
      ];

  static Map<String, Object?> _toJsonSchema(Map<String, Object?> schema) {
    final props = <String, Object?>{};
    final required = <String>[];
    for (final e in schema.entries) {
      final raw = e.value;
      if (raw is Map) {
        final r = raw.map((k, v) => MapEntry('$k', v));
        if (r['required'] == true) required.add(e.key);
        final rawType = '${r['type'] ?? 'string'}'.toLowerCase();
        final jsonType = switch (rawType) {
          'int' || 'integer' => 'integer',
          'num' || 'number' || 'double' || 'float' => 'number',
          'bool' || 'boolean' => 'boolean',
          'list' || 'array' => 'array',
          'map' || 'object' => 'object',
          _ => 'string',
        };
        props[e.key] = {
          'type': jsonType,
          if (r['email'] == true) 'format': 'email',
          if (r['min'] != null) 'minimum': r['min'],
          if (r['max'] != null) 'maximum': r['max'],
          if (r['minLength'] != null) 'minLength': r['minLength'],
          if (r['maxLength'] != null) 'maxLength': r['maxLength'],
          if (r['oneOf'] is List) 'enum': r['oneOf'],
        };
      } else {
        props[e.key] = {'type': '$raw'};
      }
    }
    return {
      'type': 'object',
      'properties': props,
      if (required.isNotEmpty) 'required': required,
    };
  }
}
