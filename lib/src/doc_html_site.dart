import 'dart:convert';
import 'dart:io';

import 'ast.dart';
import 'lexer.dart';
import 'parser.dart';

/// A single documented symbol extracted from a `.quds` source file.
class QudsDocSymbol {
  const QudsDocSymbol({
    required this.name,
    required this.kind,
    required this.signature,
    required this.doc,
    required this.file,
    required this.line,
  });

  final String name;
  final String kind;
  final String signature;
  final String doc;
  final String file;
  final int line;

  Map<String, Object?> toJson() => {
        'name': name,
        'kind': kind,
        'signature': signature,
        'doc': doc,
        'file': file,
        'line': line,
      };
}

/// Extracts public documented/undocumented functions, classes, and methods from [files].
List<QudsDocSymbol> extractDocSymbols(List<File> files) {
  final symbols = <QudsDocSymbol>[];
  for (final file in files) {
    final source = file.readAsStringSync();
    final tokens = const Lexer().tokenize(source, file: file.path);
    final program = Parser(tokens).parse();
    final fileName = file.uri.pathSegments.last;

    for (final stmt in program.statements) {
      if (stmt is FunctionDeclaration && !stmt.name.startsWith('_')) {
        final params = stmt.parameters
            .map(
                (p) => '${p.name}: ${p.type == '<infer>' ? 'dynamic' : p.type}')
            .join(', ');
        final ret = stmt.returnType ?? 'void';
        symbols.add(
          QudsDocSymbol(
            name: stmt.name,
            kind: 'function',
            signature: '${stmt.name}($params) -> $ret',
            doc: stmt.documentation?.trim() ?? '',
            file: fileName,
            line: stmt.span.line,
          ),
        );
      } else if (stmt is ClassDeclaration && !stmt.name.startsWith('_')) {
        symbols.add(
          QudsDocSymbol(
            name: stmt.name,
            kind: stmt.kind.isEmpty ? 'class' : stmt.kind,
            signature:
                '${stmt.kind.isEmpty ? 'class' : stmt.kind} ${stmt.name}',
            doc: stmt.documentation?.trim() ?? '',
            file: fileName,
            line: stmt.span.line,
          ),
        );
        for (final m in stmt.methods) {
          if (m.name.startsWith('_')) continue;
          final params = m.parameters
              .map((p) =>
                  '${p.name}: ${p.type == '<infer>' ? 'dynamic' : p.type}')
              .join(', ');
          final ret = m.returnType ?? 'void';
          symbols.add(
            QudsDocSymbol(
              name: '${stmt.name}.${m.name}',
              kind: 'method',
              signature: '${stmt.name}.${m.name}($params) -> $ret',
              doc: m.documentation?.trim() ?? '',
              file: fileName,
              line: m.span.line,
            ),
          );
        }
      }
    }
  }
  return symbols;
}

/// Generates a searchable HTML documentation site (`index.html` + `search_index.json`)
/// in [outputDir] from [qudsFiles].
Directory generateSearchableDocSite(
  List<File> qudsFiles,
  Directory outputDir, {
  String title = 'Quds API Documentation',
}) {
  outputDir.createSync(recursive: true);
  final symbols = extractDocSymbols(qudsFiles);
  final indexJson = const JsonEncoder.withIndent('  ')
      .convert(symbols.map((s) => s.toJson()).toList());

  File('${outputDir.path}${Platform.pathSeparator}search_index.json')
      .writeAsStringSync(indexJson);

  final safeTitle = _escHtml(title);
  final embeddedJson = jsonEncode(symbols.map((s) => s.toJson()).toList())
      .replaceAll('</', '<\\/');

  final html = '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>$safeTitle</title>
  <style>
    :root { --bg: #0b1120; --card: #111827; --border: #1f2937; --fg: #e5e7eb; --muted: #94a3b8; --accent: #38bdf8; }
    body.light { --bg: #f8fafc; --card: #ffffff; --border: #e2e8f0; --fg: #0f172a; --muted: #475569; --accent: #0284c7; }
    body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: var(--bg); color: var(--fg); }
    header { position: sticky; top: 0; background: var(--card); border-bottom: 1px solid var(--border); padding: 14px 24px; display: flex; gap: 16px; align-items: center; }
    header h1 { margin: 0; font-size: 18px; color: var(--accent); }
    #q { flex: 1; max-width: 480px; padding: 8px 12px; border-radius: 8px; border: 1px solid var(--border); background: var(--bg); color: var(--fg); font-size: 14px; }
    button { padding: 8px 12px; border-radius: 8px; border: 1px solid var(--border); background: var(--bg); color: var(--fg); cursor: pointer; }
    main { max-width: 960px; margin: 24px auto; padding: 0 20px; display: grid; gap: 12px; }
    .card { background: var(--card); border: 1px solid var(--border); border-radius: 10px; padding: 14px 18px; }
    .meta { display: flex; justify-content: space-between; font-size: 12px; color: var(--muted); margin-bottom: 6px; }
    .badge { color: var(--accent); font-weight: 600; text-transform: uppercase; letter-spacing: .04em; }
    pre { margin: 0 0 8px; font-family: ui-monospace, Menlo, monospace; font-size: 13px; white-space: pre-wrap; }
    p { margin: 0; font-size: 14px; color: var(--muted); }
  </style>
</head>
<body>
  <header>
    <h1>$safeTitle</h1>
    <input id="q" type="search" placeholder="Search functions, classes, methods..." autofocus />
    <span id="count" style="font-size:12px;color:var(--muted)"></span>
    <button id="theme" type="button">Theme</button>
  </header>
  <main id="list"></main>
  <script>
    const SYMBOLS = $embeddedJson;
    const list = document.getElementById('list');
    const q = document.getElementById('q');
    const count = document.getElementById('count');
    document.getElementById('theme').onclick = () => document.body.classList.toggle('light');
    function esc(s) { return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;'); }
    function render(term) {
      const t = term.trim().toLowerCase();
      const filtered = t ? SYMBOLS.filter(s =>
        s.name.toLowerCase().includes(t) ||
        s.signature.toLowerCase().includes(t) ||
        s.doc.toLowerCase().includes(t) ||
        s.file.toLowerCase().includes(t)
      ) : SYMBOLS;
      count.textContent = filtered.length + ' / ' + SYMBOLS.length + ' symbols';
      list.innerHTML = filtered.map(s =>
        '<article class="card">' +
          '<div class="meta"><span class="badge">' + esc(s.kind) + '</span><span>' + esc(s.file) + ':' + s.line + '</span></div>' +
          '<pre>' + esc(s.signature) + '</pre>' +
          (s.doc ? '<p>' + esc(s.doc) + '</p>' : '') +
        '</article>'
      ).join('') || '<p>No matching symbols.</p>';
    }
    q.addEventListener('input', () => render(q.value));
    render('');
  </script>
</body>
</html>
''';

  File('${outputDir.path}${Platform.pathSeparator}index.html')
      .writeAsStringSync(html);
  return outputDir;
}

/// Serves a generated documentation site over HTTP on [host]:[port].
Future<HttpServer> serveDocSite(
  Directory siteDir, {
  int port = 8088,
  String host = '127.0.0.1',
}) async {
  final server = await HttpServer.bind(host, port);
  server.listen((req) async {
    var relPath = req.uri.path;
    if (relPath == '/' || relPath.isEmpty) relPath = '/index.html';
    if (relPath.contains('..')) {
      req.response
        ..statusCode = HttpStatus.forbidden
        ..write('Forbidden');
      await req.response.close();
      return;
    }
    final file = File('${siteDir.path}$relPath');
    if (!file.existsSync()) {
      req.response
        ..statusCode = HttpStatus.notFound
        ..write('Not found');
      await req.response.close();
      return;
    }
    if (relPath.endsWith('.html')) {
      req.response.headers.contentType = ContentType.html;
    } else if (relPath.endsWith('.json')) {
      req.response.headers.contentType = ContentType.json;
    } else if (relPath.endsWith('.css')) {
      req.response.headers.contentType =
          ContentType('text', 'css', charset: 'utf-8');
    } else if (relPath.endsWith('.js')) {
      req.response.headers.contentType =
          ContentType('application', 'javascript', charset: 'utf-8');
    }
    req.response.write(file.readAsStringSync());
    await req.response.close();
  });
  return server;
}

String _escHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
