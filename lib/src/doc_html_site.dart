import 'dart:convert';
import 'dart:io';

import 'ast.dart';
import 'interpreter/policy.dart';
import 'interpreter/session.dart';
import 'lexer.dart';
import 'parser.dart';

/// Default hosted QudsPad URL used by `quds doc` "Run in QudsPad" buttons.
const String defaultQudsPadBaseUrl =
    'https://mohammedasaadasaad.github.io/quds_lang/';

/// Encodes a Quds snippet into a clickable QudsPad `#code=<base64url>` link.
String qudsPadUrlForSnippet(
  String code, {
  String baseUrl = defaultQudsPadBaseUrl,
}) {
  final encoded = base64Url.encode(utf8.encode(code)).replaceAll('=', '');
  final cleanBase = baseUrl.split('#').first;
  return '$cleanBase#code=$encoded';
}

/// A runnable ` ```quds ` code example extracted from a `///` doc comment.
class QudsDocExample {
  const QudsDocExample({
    required this.symbolName,
    required this.code,
    required this.file,
    required this.line,
    required this.sourceFilePath,
  });

  final String symbolName;
  final String code;
  final String file;
  final int line;
  final String sourceFilePath;

  String get qudsPadUrl => qudsPadUrlForSnippet(code);

  Map<String, Object?> toJson() => {
        'symbol': symbolName,
        'code': code,
        'qudsPadUrl': qudsPadUrl,
      };
}

/// Result of executing one documentation example under `quds test --doc`.
class QudsDocTestOutcome {
  const QudsDocTestOutcome({
    required this.example,
    required this.passed,
    required this.elapsedMs,
    this.error,
  });

  final QudsDocExample example;
  final bool passed;
  final int elapsedMs;
  final String? error;
}

/// Summary of running documentation tests across one or more `.quds` files.
class QudsDocTestReport {
  const QudsDocTestReport(this.outcomes);

  final List<QudsDocTestOutcome> outcomes;

  int get total => outcomes.length;
  int get passed => outcomes.where((o) => o.passed).length;
  int get failed => outcomes.where((o) => !o.passed).length;
  bool get allPassed => failed == 0;
}

/// A single documented symbol extracted from a `.quds` source file.
class QudsDocSymbol {
  const QudsDocSymbol({
    required this.name,
    required this.kind,
    required this.signature,
    required this.doc,
    required this.file,
    required this.line,
    this.examples = const [],
  });

  final String name;
  final String kind;
  final String signature;
  final String doc;
  final String file;
  final int line;
  final List<QudsDocExample> examples;

  Map<String, Object?> toJson() => {
        'name': name,
        'kind': kind,
        'signature': signature,
        'doc': doc,
        'file': file,
        'line': line,
        'examples': examples.map((e) => e.toJson()).toList(),
      };
}

List<QudsDocExample> _extractFencedQudsExamples({
  required String doc,
  required String symbolName,
  required String fileName,
  required String sourceFilePath,
  required int line,
}) {
  if (doc.isEmpty) return const [];
  final matches =
      RegExp(r'```quds[^\n]*\n([\s\S]*?)```', multiLine: true).allMatches(doc);
  final out = <QudsDocExample>[];
  for (final m in matches) {
    final snippet = (m.group(1) ?? '').trim();
    if (snippet.isEmpty) continue;
    out.add(QudsDocExample(
      symbolName: symbolName,
      code: snippet,
      file: fileName,
      line: line,
      sourceFilePath: sourceFilePath,
    ));
  }
  return out;
}

/// Extracts all runnable ` ```quds ` doc examples from [files].
List<QudsDocExample> extractDocExamples(List<File> files) {
  final symbols = extractDocSymbols(files);
  return [
    for (final s in symbols) ...s.examples,
  ];
}

/// Executes all ` ```quds ` doc-comment examples extracted from [files] inside
/// [QudsSession] along with their defining file's declarations.
Future<QudsDocTestReport> runQudsDocTests(List<File> files) async {
  final examples = extractDocExamples(files);
  final fileSources = <String, String>{};
  final outcomes = <QudsDocTestOutcome>[];

  for (final ex in examples) {
    final hostSource = fileSources.putIfAbsent(
      ex.sourceFilePath,
      () => File(ex.sourceFilePath).existsSync()
          ? File(ex.sourceFilePath).readAsStringSync()
          : '',
    );
    final sw = Stopwatch()..start();
    final session = QudsSession(policy: QudsExecutionPolicy.scientific());
    try {
      final combined =
          hostSource.isEmpty ? ex.code : '$hostSource\n\n${ex.code}\n';
      final res = await session.run(combined, file: ex.sourceFilePath);
      sw.stop();
      outcomes.add(QudsDocTestOutcome(
        example: ex,
        passed: res.succeeded,
        elapsedMs: sw.elapsedMilliseconds,
        error: res.succeeded ? null : '${res.error}',
      ));
    } catch (e) {
      sw.stop();
      outcomes.add(QudsDocTestOutcome(
        example: ex,
        passed: false,
        elapsedMs: sw.elapsedMilliseconds,
        error: '$e',
      ));
    } finally {
      await session.dispose();
    }
  }
  return QudsDocTestReport(outcomes);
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
        final doc = stmt.documentation?.trim() ?? '';
        symbols.add(
          QudsDocSymbol(
            name: stmt.name,
            kind: 'function',
            signature: '${stmt.name}($params) -> $ret',
            doc: doc,
            file: fileName,
            line: stmt.span.line,
            examples: _extractFencedQudsExamples(
              doc: doc,
              symbolName: stmt.name,
              fileName: fileName,
              sourceFilePath: file.path,
              line: stmt.span.line,
            ),
          ),
        );
      } else if (stmt is ClassDeclaration && !stmt.name.startsWith('_')) {
        final doc = stmt.documentation?.trim() ?? '';
        symbols.add(
          QudsDocSymbol(
            name: stmt.name,
            kind: stmt.kind.isEmpty ? 'class' : stmt.kind,
            signature:
                '${stmt.kind.isEmpty ? 'class' : stmt.kind} ${stmt.name}',
            doc: doc,
            file: fileName,
            line: stmt.span.line,
            examples: _extractFencedQudsExamples(
              doc: doc,
              symbolName: stmt.name,
              fileName: fileName,
              sourceFilePath: file.path,
              line: stmt.span.line,
            ),
          ),
        );
        for (final m in stmt.methods) {
          if (m.name.startsWith('_')) continue;
          final params = m.parameters
              .map((p) =>
                  '${p.name}: ${p.type == '<infer>' ? 'dynamic' : p.type}')
              .join(', ');
          final ret = m.returnType ?? 'void';
          final mDoc = m.documentation?.trim() ?? '';
          symbols.add(
            QudsDocSymbol(
              name: '${stmt.name}.${m.name}',
              kind: 'method',
              signature: '${stmt.name}.${m.name}($params) -> $ret',
              doc: mDoc,
              file: fileName,
              line: m.span.line,
              examples: _extractFencedQudsExamples(
                doc: mDoc,
                symbolName: '${stmt.name}.${m.name}',
                fileName: fileName,
                sourceFilePath: file.path,
                line: m.span.line,
              ),
            ),
          );
        }
      }
    }
  }
  return symbols;
}

/// Generates a searchable HTML documentation site (`index.html` + `search_index.json`)
/// in [outputDir] from [qudsFiles], including clickable `▶ Run in QudsPad`
/// links on every ` ```quds ` doc example.
Directory generateSearchableDocSite(
  List<File> qudsFiles,
  Directory outputDir, {
  String title = 'Quds API Documentation',
  String qudsPadBaseUrl = defaultQudsPadBaseUrl,
}) {
  outputDir.createSync(recursive: true);
  final symbols = extractDocSymbols(qudsFiles);
  final indexJson = const JsonEncoder.withIndent('  ')
      .convert(symbols.map((s) => s.toJson()).toList());

  File('${outputDir.path}${Platform.pathSeparator}search_index.json')
      .writeAsStringSync(indexJson);

  final safeTitle = _escHtml(title);
  final embeddedJson = jsonEncode(symbols.map((s) {
    final map = s.toJson();
    map['examples'] = s.examples
        .map((e) => {
              'symbol': e.symbolName,
              'code': e.code,
              'qudsPadUrl':
                  qudsPadUrlForSnippet(e.code, baseUrl: qudsPadBaseUrl),
            })
        .toList();
    return map;
  }).toList())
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
    p { margin: 0 0 8px; font-size: 14px; color: var(--muted); }
    .example { margin-top: 10px; background: var(--bg); border: 1px solid var(--border); border-radius: 8px; padding: 10px 12px; }
    .example-bar { display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px; font-size: 11px; color: var(--muted); }
    .run-btn { display: inline-block; padding: 4px 10px; border-radius: 6px; background: #16a34a; color: #fff; text-decoration: none; font-weight: 600; font-size: 12px; }
    .run-btn:hover { background: #15803d; }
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
    function esc(s) { return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;'); }
    function renderExamples(examples) {
      if (!examples || !examples.length) return '';
      return examples.map(ex =>
        '<div class="example">' +
          '<div class="example-bar"><span>Quds Example</span>' +
            '<a class="run-btn" href="' + esc(ex.qudsPadUrl) + '" target="_blank" rel="noopener">▶ Run in QudsPad</a>' +
          '</div>' +
          '<pre>' + esc(ex.code) + '</pre>' +
        '</div>'
      ).join('');
    }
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
          renderExamples(s.examples) +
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
