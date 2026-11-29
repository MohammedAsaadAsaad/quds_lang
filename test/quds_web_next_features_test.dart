import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:quds/web_server.dart';
import 'package:test/test.dart';

void main() {
  group('1. Opt-out Client Reactivity (default ON, easily disabled)', () {
    test(
        'injects /_quds/live.js by default, serves it with ETag/304, and respects opt-outs',
        () async {
      final fs = MemoryWebFileSource({
        'app/_layout.qhtml':
            '<!DOCTYPE html><html><body><main>{% slot %}</main></body></html>',
        'app/index.qhtml': '<h1>Home</h1>',
        'app/static_only.qhtml': '''
---
res.reactivity(false)
---
<h1>Pure SSR Page</h1>
''',
      });

      final engine = QudsWebEngine(files: fs);
      expect(engine.config.reactivity, isTrue);

      // Default page gets /_quds/live.js injected automatically.
      final home =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/'));
      expect(home.statusCode, 200);
      expect(home.bodyText, contains('<script defer src="/_quds/live.js?v='));

      // Per-page opt-out via res.reactivity(false) disables injection completely.
      final pureSsr = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/static_only'));
      expect(pureSsr.statusCode, 200);
      expect(pureSsr.bodyText, contains('Pure SSR Page'));
      expect(pureSsr.bodyText, isNot(contains('/_quds/live.js')));

      // Fragment request (X-Quds-Fragment: 1) skips _layout.qhtml and live.js.
      final frag = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/',
        headers: const {'X-Quds-Fragment': '1', 'X-Quds-Target': '#box'},
      ));
      expect(frag.statusCode, 200);
      expect(frag.bodyText.trim(), '<h1>Home</h1>');
      expect(frag.bodyText, isNot(contains('<main>')));
      expect(frag.bodyText, isNot(contains('/_quds/live.js')));

      // Serving /_quds/live.js works with ETag + 304 Not Modified.
      final jsRes = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/_quds/live.js'));
      expect(jsRes.statusCode, 200);
      expect(jsRes.contentType, contains('javascript'));
      expect(jsRes.bodyText, contains('QudsLive'));
      expect(jsRes.etag, isNotNull);

      final js304 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/_quds/live.js',
        headers: {'If-None-Match': jsRes.etag!},
      ));
      expect(js304.statusCode, 304);

      // Site-wide opt-out via quds_web.yaml (`reactivity: false`)
      final fsDisabled = MemoryWebFileSource({
        'quds_web.yaml': 'reactivity: false\n',
        'app/index.qhtml': '<html><body><h1>No JS</h1></body></html>',
      });
      final engineOff = QudsWebEngine(files: fsDisabled);
      expect(engineOff.config.reactivity, isFalse);
      final offRes =
          await engineOff.handle(QudsWebRequest(method: 'GET', path: '/'));
      expect(offRes.statusCode, 200);
      expect(offRes.bodyText, isNot(contains('/_quds/live.js')));

      // Site-wide opt-out via .env (`QUDS_REACTIVITY=false`)
      final fsEnvOff = MemoryWebFileSource({
        '.env': 'QUDS_REACTIVITY=false\n',
        'app/index.qhtml': '<html><body><h1>Env Off</h1></body></html>',
      });
      final engineEnvOff = QudsWebEngine(files: fsEnvOff);
      expect(engineEnvOff.config.reactivity, isFalse);
      final envOffRes =
          await engineEnvOff.handle(QudsWebRequest(method: 'GET', path: '/'));
      expect(envOffRes.bodyText, isNot(contains('/_quds/live.js')));
    });
  });

  group('2. Nested Layouts, Folder Middleware & Built-in Auth', () {
    test(
        'runs root -> leaf _middleware.quds, shares req.locals, wraps nested _layout.qhtml, and enforces auth/roles',
        () async {
      final fs = MemoryWebFileSource({
        'app/_middleware.quds': '''
use quds:web as web

onRequest(req: Object, res: Object):
    req.set("trace", "root")
    res.setHeader("x-mw-root", "1")
''',
        'app/_layout.qhtml': '''
---
trace = req.get("trace", "")
---
<div id="root-layout" data-trace="{{ trace }}">{% slot %}</div>
''',
        'app/admin/_middleware.quds': '''
use quds:web as web

onRequest(req: Object, res: Object):
    prev = req.get("trace", "")
    req.set("trace", prev + "->admin")
    web.requireAuth(redirectTo: "/login")
    web.requireRole("admin")
''',
        'app/admin/_layout.qhtml': '''
<section id="admin-layout">{% slot %}</section>
''',
        'app/admin/dashboard.qhtml': '''
---
user = web.user()
---
<h1>Admin {{ user["name"] }} ({{ req.get("trace") }})</h1>
''',
        'app/auth_login.quds': '''
use quds:web as web

onPost(req: Object, res: Object):
    role = req.input("role", "user")
    pw = req.input("password", "secret")
    hashed = web.hashPassword(pw, rounds: 1000)
    ok = web.verifyPassword(pw, hashed)
    bad = web.verifyPassword("wrong", hashed)
    user = map:
        "name": "Mohammed"
        "role": role
    web.login(user)
    return map:
        "verified": ok
        "rejectedWrong": not bad
        "role": role
''',
      });

      final engine = QudsWebEngine(files: fs);

      // 1. Unauthenticated access to /admin/dashboard redirects to /login
      final unauth = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/admin/dashboard'));
      expect(unauth.statusCode, 302);
      expect(unauth.headers['location'], '/login');
      expect(unauth.headers['x-mw-root'], '1');

      // 2. Login as non-admin -> 403 Forbidden by requireRole("admin")
      final loginUser = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/auth_login',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'role': 'viewer', 'password': 'my-password'}),
      ));
      expect(loginUser.statusCode, 200, reason: loginUser.bodyText);
      final loginData = jsonDecode(loginUser.bodyText) as Map<String, Object?>;
      expect(loginData['verified'], isTrue);
      expect(loginData['rejectedWrong'], isTrue);
      final sessCookie = loginUser.setCookies.first;

      final forbidden = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/admin/dashboard',
        headers: {'cookie': '${sessCookie.name}=${sessCookie.value}'},
      ));
      expect(forbidden.statusCode, 403);

      // 3. Login as admin -> passes both middlewares and wraps nested layouts!
      final loginAdmin = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/auth_login',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'role': 'admin', 'password': 'top-secret'}),
      ));
      final adminCookie = loginAdmin.setCookies.first;

      final ok = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/admin/dashboard',
        headers: {'cookie': '${adminCookie.name}=${adminCookie.value}'},
      ));
      expect(ok.statusCode, 200, reason: ok.bodyText);
      expect(ok.bodyText,
          contains('<div id="root-layout" data-trace="root-&gt;admin">'));
      expect(ok.bodyText, contains('<section id="admin-layout">'));
      expect(ok.bodyText, contains('<h1>Admin Mohammed (root-&gt;admin)</h1>'));
    });
  });

  group('3. Real-Time SSE, WebSockets & Chunked Streaming SSR', () {
    test(
        'streams live SSE events, WebSocket messages, and SSR chunks over real HTTP',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_rt_test_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      Directory('${tmp.path}/app').createSync(recursive: true);
      File('${tmp.path}/quds_web.yaml')
          .writeAsStringSync('mode: web\nhost: 127.0.0.1\nport: 0\n');
      File('${tmp.path}/app/events.quds').writeAsStringSync('''
use quds:web as web

onGet(req: Object, res: Object):
    res.sse(channel: "alerts", initialEvent: "welcome", initialData: "connected")
''');
      File('${tmp.path}/app/publish.quds').writeAsStringSync('''
use quds:web as web

onPost(req: Object, res: Object):
    msg = req.input("msg", "ping")
    delivered = web.publish("alerts", "alert", msg)
    return map:
        "delivered": delivered
''');
      File('${tmp.path}/app/ws.quds').writeAsStringSync('''
use quds:web as web

onGet(req: Object, res: Object):
    res.websocket(channel: "room1")
''');
      File('${tmp.path}/app/stream.quds').writeAsStringSync('''
use quds:web as web

onGet(req: Object, res: Object):
    res.writeChunk("<div id='chunk-1'>First</div>")
    res.writeChunk("<div id='chunk-2'>Second</div>")
''');

      final server =
          QudsHttpServer(rootDir: tmp.path, port: 0, host: '127.0.0.1');
      await server.start();
      addTearDown(() => server.close(force: true));

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      // A. Chunked Streaming SSR
      final streamReq = await client.getUrl(server.uri.resolve('/stream'));
      final streamRes = await streamReq.close();
      expect(streamRes.statusCode, 200);
      final streamBody = await utf8.decoder.bind(streamRes).join();
      expect(streamBody,
          "<div id='chunk-1'>First</div><div id='chunk-2'>Second</div>");

      // B. Live SSE subscription + web.publish delivery
      final sseReq = await client.getUrl(server.uri.resolve('/events'));
      final sseRes = await sseReq.close();
      expect(sseRes.statusCode, 200);
      expect(sseRes.headers.contentType?.mimeType, 'text/event-stream');

      final sseBuffer = StringBuffer();
      final gotAlert = Completer<void>();
      final sseSub = utf8.decoder.bind(sseRes).listen((chunk) {
        sseBuffer.write(chunk);
        if (sseBuffer.toString().contains('data: code-blue') &&
            !gotAlert.isCompleted) {
          gotAlert.complete();
        }
      });

      // Give subscriber a brief moment to register, then publish via HTTP route
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final pubReq = await client.postUrl(server.uri.resolve('/publish'));
      pubReq.headers.contentType = ContentType.json;
      pubReq.write(jsonEncode({'msg': 'code-blue'}));
      final pubRes = await pubReq.close();
      final pubBody = jsonDecode(await utf8.decoder.bind(pubRes).join()) as Map;
      expect(pubBody['delivered'], greaterThanOrEqualTo(1));

      await gotAlert.future.timeout(const Duration(seconds: 5));
      expect(sseBuffer.toString(), contains('event: welcome'));
      expect(sseBuffer.toString(), contains('data: connected'));
      expect(sseBuffer.toString(), contains('event: alert'));
      expect(sseBuffer.toString(), contains('data: code-blue'));
      await sseSub.cancel();

      // C. Live WebSocket upgrade & room broadcast
      final wsUrl = 'ws://127.0.0.1:${server.port}/ws';
      final ws = await WebSocket.connect(wsUrl);
      final wsMsg = Completer<String>();
      ws.listen((data) {
        if (!wsMsg.isCompleted) wsMsg.complete('$data');
      });
      await Future<void>.delayed(const Duration(milliseconds: 50));
      server.eventBus.publish('room1', 'chat', 'hello-ws');
      final received = await wsMsg.future.timeout(const Duration(seconds: 5));
      final decodedWs = jsonDecode(received) as Map<String, Object?>;
      expect(decodedWs['event'], 'chat');
      expect(decodedWs['data'], 'hello-ws');
      await ws.close();
    });
  });

  group('4. Database & Auth Scaffolding (sqlite / postgres / auth)', () {
    test(
        'scaffolds sqlite, postgres, fluent Query Builder, migrations, and auth',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_db_scaffold_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final sqliteDir = '${tmp.path}/sqlite_app';
      final resSqlite = await addPubPluginToProject(
        sqliteDir,
        'sqlite',
        runPubGet: false,
      );
      expect(
          File(resSqlite.pubspecPath).readAsStringSync(), contains('sqlite3:'));
      expect(File(resSqlite.pluginFilePath).readAsStringSync(),
          contains('host:db'));
      final qb = File('$sqliteDir/lib/db.quds').readAsStringSync();
      expect(qb, contains('class QueryBuilder:'));
      // Verify the generated Pure-Quds Query Builder parses cleanly!
      expect(() => Parser(Lexer().tokenize(qb, file: 'lib/db.quds')).parse(),
          returnsNormally);
      expect(File('$sqliteDir/migrations/001_init.sql').existsSync(), isTrue);

      final pgDir = '${tmp.path}/pg_app';
      final resPg = await addPubPluginToProject(
        pgDir,
        'postgres',
        runPubGet: false,
      );
      expect(File(resPg.pubspecPath).readAsStringSync(), contains('postgres:'));
      expect(File(resPg.pluginFilePath).readAsStringSync(),
          contains('Connection.open'));
      expect(File('$pgDir/lib/db.quds').existsSync(), isTrue);
      expect(File('$pgDir/migrations/001_init.sql').readAsStringSync(),
          contains('SERIAL PRIMARY KEY'));

      final authDir = '${tmp.path}/auth_app';
      await addPubPluginToProject(authDir, 'auth', runPubGet: false);
      expect(File('$authDir/app/_middleware.quds').existsSync(), isTrue);
      expect(File('$authDir/app/login.qhtml').existsSync(), isTrue);
      expect(File('$authDir/app/logout.quds').existsSync(), isTrue);
    });
  });

  group('5. LSP Intelligence Inside .qhtml Templates', () {
    test(
        'provides diagnostics, completions, hover, and formatting via LspSession',
        () {
      final session = LspSession();
      addTearDown(session.dispose);

      const uri = 'file:///workspace/app/index.qhtml';
      const validQhtml = '''
---
patientName = "أحمد"
---
<div q-get="/refresh">
  <h1>{{ patientName }}</h1>
  <?quds
    web.
  ?>
</div>
''';

      // 1. Open valid-ish doc and request completions on `web.`
      session.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uri,
            'languageId': 'qhtml',
            'version': 1,
            'text': validQhtml,
          },
        },
      });

      final webComp = session.handle({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'textDocument/completion',
        'params': {
          'textDocument': {'uri': uri},
          'position': {'line': 6, 'character': 8}, // right after `web.`
        },
      });
      final items = (webComp.response!['result']['items'] as List)
          .cast<Map<String, dynamic>>();
      final labels = items.map((e) => e['label']).toSet();
      expect(labels,
          containsAll(['asset', 'publish', 'reactivity', 'requireAuth']));

      // 2. Completion inside {{ ... }} suggests local frontmatter variable `patientName`
      final localComp = session.handle({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'textDocument/completion',
        'params': {
          'textDocument': {'uri': uri},
          'position': {'line': 4, 'character': 12},
        },
      });
      final localLabels = (localComp.response!['result']['items'] as List)
          .map((e) => (e as Map)['label'])
          .toSet();
      expect(localLabels, contains('patientName'));

      // 3. Hover on `q-get` HTML attribute returns Quds Live documentation
      final attrHover = session.handle({
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'textDocument/hover',
        'params': {
          'textDocument': {'uri': uri},
          'position': {'line': 3, 'character': 7}, // on `q-get`
        },
      });
      expect(
        '${attrHover.response!['result']['contents']['value']}',
        contains('Quds Live'),
      );

      // 4. Hover on local variable `patientName` inside `{{ patientName }}`
      final varHover = session.handle({
        'jsonrpc': '2.0',
        'id': 4,
        'method': 'textDocument/hover',
        'params': {
          'textDocument': {'uri': uri},
          'position': {'line': 4, 'character': 12},
        },
      });
      expect(
        '${varHover.response!['result']['contents']['value']}',
        contains('patientName = "أحمد"'),
      );

      // 5. Diagnostics catch unclosed `<?quds` block cleanly
      final broken = session.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didChange',
        'params': {
          'textDocument': {'uri': uri, 'version': 2},
          'contentChanges': [
            {'text': '<div><?quds x = 1</div>'},
          ],
        },
      });
      final diags = broken.notifications.first['params']['diagnostics'] as List;
      expect(diags, isNotEmpty);
      expect('${(diags.first as Map)['code']}', 'E809');
    });
  });
}
