import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

void main() {
  group('Quds Web Full Platform Capabilities (Features 1-4 & 6-10)', () {
    test('1. Auth, JWT (HS256), Roles, and Named Policies', () async {
      final files = MemoryWebFileSource({
        '.env': 'JWT_SECRET=super-secret-quds-signing-key\n',
        'routes.quds': '''
use quds:web as web

router = web.router()

@web.auth(roles: ["admin"], policy: "verified_org")
secret_handler(req: Object, res: Object):
    u = web.user()
    return map:
        "ok": true
        "sub": u["sub"]
        "org": u["org"]

router.get("/api/secret", secret_handler, summary: "Protected admin endpoint", roles: ["admin"])
''',
      });

      final engine = QudsWebEngine(files: files);
      addTearDown(engine.shutdown);

      engine.authPolicies.register(
        'verified_org',
        (user, req) => user['verified'] == true && user['org'] == 'quds',
      );

      final client = QudsWebTestClient(engine);

      // Unauthenticated -> 401
      final unauth = await client.get('/api/secret');
      expect(unauth.statusCode, equals(401));

      // Valid JWT but wrong role -> 403
      final userTok = QudsJwt.sign(
        {
          'sub': 'u1',
          'roles': ['viewer'],
          'verified': true,
          'org': 'quds'
        },
        secret: 'super-secret-quds-signing-key',
        expiresInSeconds: 600,
      );
      client.setBearerToken(userTok);
      final wrongRole = await client.get('/api/secret');
      expect(wrongRole.statusCode, equals(403));

      // Valid JWT + admin role, but policy fails (verified=false) -> 403
      final unverifiedAdmin = QudsJwt.sign(
        {
          'sub': 'u2',
          'roles': ['admin'],
          'verified': false,
          'org': 'quds'
        },
        secret: 'super-secret-quds-signing-key',
        expiresInSeconds: 600,
      );
      client.setBearerToken(unverifiedAdmin);
      final deniedPolicy = await client.get('/api/secret');
      expect(deniedPolicy.statusCode, equals(403));

      // Expired JWT -> 401
      final expiredTok = QudsJwt.sign(
        {
          'sub': 'u3',
          'roles': ['admin'],
          'verified': true,
          'org': 'quds'
        },
        secret: 'super-secret-quds-signing-key',
        expiresInSeconds: 1,
        now: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      );
      client.setBearerToken(expiredTok);
      final expiredResp = await client.get('/api/secret');
      expect(expiredResp.statusCode, equals(401));

      // Valid JWT + admin role + passing policy -> 200
      final validAdmin = QudsJwt.sign(
        {
          'sub': 'admin-42',
          'roles': ['admin'],
          'verified': true,
          'org': 'quds'
        },
        secret: 'super-secret-quds-signing-key',
        expiresInSeconds: 600,
      );
      client.setBearerToken(validAdmin);
      final ok = await client.get('/api/secret');
      expect(ok.statusCode, equals(200));
      expect(ok.jsonMap()['sub'], equals('admin-42'));
      expect(ok.jsonMap()['org'], equals('quds'));
    });

    test(
        '2. Multipart Uploads & Streaming File Download with HTTP Range 206 / 416',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('quds_upload_range_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final appDir = Directory('${tempDir.path}${Platform.pathSeparator}app')
        ..createSync(recursive: true);
      final sampleFile =
          File('${tempDir.path}${Platform.pathSeparator}alphabet.bin')
            ..writeAsStringSync('ABCDEFGHIJKLMNOPQRSTUVWXYZ');

      File('${appDir.path}${Platform.pathSeparator}upload.quds')
          .writeAsStringSync('''
onPost(req: Object, res: Object):
    f = req.file("doc")
    return map:
        "title": req.post("title")
        "filename": f["filename"]
        "size": f["size"]
        "text": f["text"]
        "count": req.files().length
''');
      File('${appDir.path}${Platform.pathSeparator}media.quds')
          .writeAsStringSync('''
onGet(req: Object, res: Object):
    if req.query("download") == "1":
        res.download("alphabet.bin", filename: "letters.txt")
    else:
        res.streamFile("alphabet.bin", contentType: "application/octet-stream")
''');

      // Test Multipart Upload in-memory via QudsWebTestClient
      final engine = QudsWebEngine(files: DirectoryWebFileSource(tempDir.path));
      final testClient = QudsWebTestClient(engine);
      final up = await testClient.postMultipart(
        '/upload',
        fields: {'title': 'Quarterly Report'},
        files: [
          (
            field: 'doc',
            filename: 'report.txt',
            bytes: Uint8List.fromList(utf8.encode('Hello Quds Multipart!')),
            contentType: 'text/plain',
          ),
        ],
      );
      expect(up.statusCode, equals(200));
      expect(up.jsonMap()['title'], equals('Quarterly Report'));
      expect(up.jsonMap()['filename'], equals('report.txt'));
      expect(up.jsonMap()['text'], equals('Hello Quds Multipart!'));
      expect(up.jsonMap()['count'], equals(1));
      await engine.shutdown();

      // Test Real HTTP Range (206 Partial Content & 416) & Content-Disposition Download
      final server = QudsHttpServer(
        rootDir: tempDir.path,
        host: '127.0.0.1',
        port: 0,
        workers: 1,
      );
      await server.start();
      addTearDown(() => server.close(force: true));

      final httpClient = HttpClient();
      addTearDown(() => httpClient.close(force: true));

      // Partial range bytes=0-9 -> ABCDEFGHIJ
      final r1 = await httpClient
          .getUrl(Uri.parse('http://127.0.0.1:${server.port}/media'));
      r1.headers.set(HttpHeaders.rangeHeader, 'bytes=0-9');
      final resp1 = await r1.close();
      expect(resp1.statusCode, equals(206));
      expect(
          resp1.headers.value(HttpHeaders.acceptRangesHeader), equals('bytes'));
      expect(
        resp1.headers.value(HttpHeaders.contentRangeHeader),
        equals('bytes 0-9/${sampleFile.lengthSync()}'),
      );
      expect(await utf8.decodeStream(resp1), equals('ABCDEFGHIJ'));

      // Unsatisfiable range -> 416
      final r2 = await httpClient
          .getUrl(Uri.parse('http://127.0.0.1:${server.port}/media'));
      r2.headers.set(HttpHeaders.rangeHeader, 'bytes=500-600');
      final resp2 = await r2.close();
      await resp2.drain<void>();
      expect(resp2.statusCode, equals(416));

      // Attachment download header
      final r3 = await httpClient.getUrl(
          Uri.parse('http://127.0.0.1:${server.port}/media?download=1'));
      final resp3 = await r3.close();
      expect(resp3.statusCode, equals(200));
      expect(
        resp3.headers.value('content-disposition'),
        contains('attachment; filename="letters.txt"'),
      );
      expect(
          await utf8.decodeStream(resp3), equals('ABCDEFGHIJKLMNOPQRSTUVWXYZ'));
    });

    test(
        '3. Schema Validation, RFC 7807 ProblemDetails, OpenAPI 3.1 & Interactive Docs',
        () async {
      final files = MemoryWebFileSource({
        '.env': 'APP_NAME=Quds Store API\n',
        'routes.quds': '''
use quds:web as web

router = web.router()

create_user(req: Object, res: Object):
    emailRule = map:
        "type": "string"
        "required": true
        "email": true
    ageRule = map:
        "type": "int"
        "required": true
        "min": 18
        "max": 120
    roleRule = map:
        "type": "string"
        "oneOf": ["user", "admin"]
        "default": "user"
    schema = map:
        "email": emailRule
        "age": ageRule
        "role": roleRule
    data = req.validate(schema)
    return map:
        "created": true
        "user": data

docEmail = map:
    "type": "string"
    "required": true
    "email": true
docAge = map:
    "type": "int"
    "required": true
    "min": 18
docSchema = map:
    "email": docEmail
    "age": docAge

router.post("/api/users", create_user, summary: "Create a user account", tags: ["users"], schema: docSchema)
''',
      });

      final engine = QudsWebEngine(files: files);
      addTearDown(engine.shutdown);
      final client = QudsWebTestClient(engine);

      // Invalid payload -> 422 application/problem+json
      final bad = await client.post(
        '/api/users',
        jsonBody: {'email': 'not-an-email', 'age': 12},
      );
      expect(bad.statusCode, equals(422));
      expect(bad.contentType, contains('application/problem+json'));
      final badJson = bad.jsonMap();
      expect(badJson['status'], equals(422));
      final errs = badJson['errors'] as Map;
      expect(errs.containsKey('email'), isTrue);
      expect(errs.containsKey('age'), isTrue);

      // Valid payload -> 200 with coerced int + default role
      final good = await client.post(
        '/api/users',
        jsonBody: {'email': 'dev@quds.org', 'age': '29'},
      );
      expect(good.statusCode, equals(200));
      final u = good.jsonMap()['user'] as Map;
      expect(u['age'], equals(29));
      expect(u['role'], equals('user'));

      // OpenAPI 3.1.0 spec + Interactive Docs
      final specResp = await client.get('/_quds/openapi.json');
      expect(specResp.statusCode, equals(200));
      final spec = specResp.jsonMap();
      expect(spec['openapi'], equals('3.1.0'));
      expect((spec['info'] as Map)['title'], equals('Quds Store API'));
      final paths = spec['paths'] as Map;
      expect(paths.containsKey('/api/users'), isTrue);

      final docsResp = await client.get('/_quds/docs');
      expect(docsResp.statusCode, equals(200));
      expect(docsResp.text, contains('Quds Store API'));
      expect(docsResp.text, contains('/_quds/openapi.json'));
    });

    test(
        '4. Dependency Injection Container (Singleton, Scoped auto-dispose, Transient)',
        () async {
      final files = MemoryWebFileSource({
        'app/di.quds': '''
onGet(req: Object, res: Object):
    s1 = req.service("singleton")
    s2 = req.service("singleton")
    sc1 = req.service("scoped")
    sc2 = req.service("scoped")
    t1 = req.service("transient")
    t2 = req.service("transient")
    return map:
        "sameSingleton": s1 == s2
        "singletonId": s1
        "sameScoped": sc1 == sc2
        "scopedId": sc1
        "diffTransient": t1 != t2
''',
      });

      var singletonCreated = 0;
      var scopedCreated = 0;
      var scopedDisposed = 0;
      var transientCreated = 0;

      final engine = QudsWebEngine(files: files);
      addTearDown(engine.shutdown);

      engine.services
          .registerSingleton('singleton', (_) => 'sing_${++singletonCreated}');
      engine.services.registerScoped(
        'scoped',
        (_) => 'scope_${++scopedCreated}',
        onDispose: (_) => scopedDisposed++,
      );
      engine.services
          .registerTransient('transient', (_) => 'tr_${++transientCreated}');

      final client = QudsWebTestClient(engine);

      final r1 = await client.get('/di');
      expect(r1.statusCode, equals(200));
      expect(r1.jsonMap()['sameSingleton'], isTrue);
      expect(r1.jsonMap()['sameScoped'], isTrue);
      expect(r1.jsonMap()['diffTransient'], isTrue);
      expect(r1.jsonMap()['scopedId'], equals('scope_1'));
      expect(
          scopedDisposed, equals(1)); // Automatically disposed after request 1!

      final r2 = await client.get('/di');
      expect(r2.jsonMap()['singletonId'], equals('sing_1'));
      expect(r2.jsonMap()['scopedId'], equals('scope_2'));
      expect(
          scopedDisposed, equals(2)); // Automatically disposed after request 2!
    });

    test(
        '6. Background Jobs, 5-field Cron Matcher, Retries & Graceful Shutdown',
        () async {
      // Cron expression matching
      final cron = QudsCronSchedule.parse('*/15 9-17 * * 1-5');
      expect(
          cron.matches(DateTime(2026, 11, 30, 10, 30)), isTrue); // Monday 10:30
      expect(cron.matches(DateTime(2026, 11, 30, 10, 31)), isFalse);
      expect(cron.matches(DateTime(2026, 11, 29, 10, 30)), isFalse); // Sunday

      final files = MemoryWebFileSource({
        'app/dispatch.quds': '''
use quds:web as web

onPost(req: Object, res: Object):
    payload = map:
        "to": req.input("to")
    job = web.enqueueJob("send_email", payload, maxRetries: 2)
    return map:
        "queued": true
        "jobId": job["id"]
''',
      });

      final engine = QudsWebEngine(files: files);
      var attempts = 0;
      String? deliveredTo;
      engine.jobs.registerHandler('send_email', (payload) async {
        attempts++;
        if (attempts == 1) {
          throw StateError('Transient SMTP failure');
        }
        deliveredTo = payload['to']?.toString();
      });

      var cronRuns = 0;
      engine.jobs.scheduleCron('heartbeat', '*/5 * * * *', () {
        cronRuns++;
      });

      final client = QudsWebTestClient(engine);
      final resp =
          await client.post('/dispatch', jsonBody: {'to': 'ops@quds.org'});
      expect(resp.statusCode, equals(200));

      await engine.jobs.drain();
      expect(attempts, equals(2));
      expect(deliveredTo, equals('ops@quds.org'));
      expect(engine.jobs.completedJobs, equals(1));

      expect(await engine.jobs.tickCron(DateTime(2026, 11, 30, 12, 15)),
          equals(1));
      expect(cronRuns, equals(1));

      await engine.shutdown();
    });

    test(
        '7. Realtime Hub Rooms/Presence & QudsEdgeGateway Bidirectional WebSocket Proxy',
        () async {
      // 7a. Realtime Hub rooms, targeted user delivery, and presence
      final hub = QudsRealtimeHub();
      final aliceFrames = <String>[];
      final bobFrames = <String>[];
      final c1 = hub.connect(aliceFrames.add, userId: 'alice');
      final c2 = hub.connect(bobFrames.add, userId: 'bob');
      hub.join(c1.connectionId, 'chat:general');
      hub.join(c2.connectionId, 'chat:general');

      expect(hub.members('chat:general').length, equals(2));
      expect(
          hub.broadcast('chat:general', 'msg', {'text': 'Salam'}), equals(2));
      expect(aliceFrames.single, contains('Salam'));
      expect(bobFrames.single, contains('Salam'));

      expect(hub.sendToUser('alice', 'dm', {'secret': 7}), equals(1));
      expect(aliceFrames.length, equals(2));
      expect(bobFrames.length, equals(1));

      hub.disconnect(c1.connectionId);
      expect(hub.members('chat:general').length, equals(1));

      // 7b. Real WebSocket Upgrade Proxy through QudsEdgeGateway
      final tempRoot = Directory.systemTemp.createTempSync('quds_ws_proxy_');
      addTearDown(() {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      });
      final siteDir =
          Directory('${tempRoot.path}${Platform.pathSeparator}ws_site');
      final appDir = Directory('${siteDir.path}${Platform.pathSeparator}app')
        ..createSync(recursive: true);
      File('${appDir.path}${Platform.pathSeparator}ws.quds')
          .writeAsStringSync('''
onGet(req: Object, res: Object):
    res.websocket(channel: "live_room")
''');

      final catalog = QudsHostCatalog(
        registryDir: '${tempRoot.path}${Platform.pathSeparator}reg',
      );
      catalog.upsertSite(
        QudsSiteDefinition(
          name: 'ws_site',
          rootDir: siteDir.path,
          bindings: [QudsSiteBinding.parse('ws.local:80')],
        ),
      );

      final gw = QudsEdgeGateway(
        catalog: catalog,
        httpHost: '127.0.0.1',
        httpPort: 0,
        inProcessWorkers: true,
        watchdogInterval: Duration.zero,
      );
      await gw.start();
      addTearDown(() => gw.close(force: true));

      final ws = await WebSocket.connect(
        'ws://127.0.0.1:${gw.boundHttpPort}/ws',
        headers: {'host': 'ws.local'},
      );
      final received = Completer<String>();
      final sub = ws.listen((msg) {
        if (!received.isCompleted) received.complete('$msg');
      });
      ws.add('hello-through-gateway');
      final echoed = await received.future.timeout(const Duration(seconds: 5));
      expect(echoed, contains('hello-through-gateway'));
      await sub.cancel();
      await ws.close();
    });

    test(
        '8. Cross-Worker FileSharedStore Sessions & Output Caching with Tag Invalidation',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('quds_shared_store_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final storePath = '${tempDir.path}${Platform.pathSeparator}shared.json';

      final files = MemoryWebFileSource({
        'app/session_demo.quds': '''
use quds:web as web

onPost(req: Object, res: Object):
    web.setSession("who", req.input("who"))
    return map:
        "saved": true

onGet(req: Object, res: Object):
    return map:
        "who": web.session("who", "guest")
''',
        'app/catalog.quds': '''
use quds:web as web

onGet(req: Object, res: Object):
    res.outputCache(ttl: 60, tags: ["catalog"])
    var hits = web.cacheGet("render_count")
    if hits == null:
        hits = 0
    hits = hits + 1
    web.cacheSet("render_count", hits)
    return map:
        "renders": hits
''',
      });

      // Two separate QudsWebEngine instances sharing the same FileSharedStore
      // (simulating two isolated worker processes).
      final engine1 = QudsWebEngine(
        files: files,
        sharedStore: FileSharedStore(storePath),
      );
      final engine2 = QudsWebEngine(
        files: files,
        sharedStore: FileSharedStore(storePath),
      );
      addTearDown(() async {
        await engine1.shutdown();
        await engine2.shutdown();
      });

      final client1 = QudsWebTestClient(engine1);
      final setResp =
          await client1.post('/session_demo', jsonBody: {'who': 'Mohammed'});
      expect(setResp.statusCode, equals(200));

      // Transfer session cookie to engine2 -> reads the exact same session!
      final client2 = QudsWebTestClient(engine2);
      client2.cookies.addAll(client1.cookies);
      final readResp = await client2.get('/session_demo');
      expect(readResp.statusCode, equals(200));
      expect(readResp.jsonMap()['who'], equals('Mohammed'));

      // Output Caching + Tag Invalidation across workers
      final c1 = await client1.get('/catalog');
      expect(c1.header('x-quds-output-cache'), equals('MISS'));
      expect(c1.jsonMap()['renders'], equals(1));

      final c2 = await client2.get('/catalog');
      expect(c2.header('x-quds-output-cache'), equals('HIT'));
      expect(c2.jsonMap()['renders'], equals(1));

      // Invalidate tag -> next request re-renders!
      engine2.sharedStore.invalidateTag('catalog');
      final c3 = await client2.get('/catalog');
      expect(c3.header('x-quds-output-cache'), equals('MISS'));
      expect(c3.jsonMap()['renders'], equals(2));
    });

    test(
        '9. Built-in i18n (RTL/LTR + Accept-Language) & Structured Request Tracing',
        () async {
      final files = MemoryWebFileSource({
        'locales/ar.json': jsonEncode({
          'greeting': 'مرحباً {name}',
        }),
        'locales/en.json': jsonEncode({
          'greeting': 'Hello {name}',
        }),
        'app/hello.quds': '''
use quds:web as web

onGet(req: Object, res: Object):
    params = map:
        "name": "قدس"
    return map:
        "locale": web.locale()
        "dir": web.dir()
        "msg": web.t("greeting", params)
        "reqId": web.requestId()
''',
      });

      final traced = <QudsRequestTrace>[];
      final engine = QudsWebEngine(
        files: files,
        tracer: QudsRequestTracer(onLog: traced.add),
      );
      addTearDown(engine.shutdown);

      final client = QudsWebTestClient(engine);
      client.setLocaleHeader('ar-PS,ar;q=0.9,en;q=0.5');

      final arResp = await client.get(
        '/hello',
        headers: {'x-request-id': 'trace-custom-77'},
      );
      expect(arResp.statusCode, equals(200));
      expect(arResp.jsonMap()['locale'], equals('ar'));
      expect(arResp.jsonMap()['dir'], equals('rtl'));
      expect(arResp.jsonMap()['msg'], equals('مرحباً قدس'));
      expect(arResp.jsonMap()['reqId'], equals('trace-custom-77'));
      expect(arResp.header('x-request-id'), equals('trace-custom-77'));
      expect(arResp.header('content-language'), equals('ar'));
      expect(arResp.header('server-timing'), contains('total;dur='));

      // Override via query ?lang=en
      final enResp = await client.get('/hello?lang=en');
      expect(enResp.jsonMap()['locale'], equals('en'));
      expect(enResp.jsonMap()['dir'], equals('ltr'));
      expect(enResp.jsonMap()['msg'], equals('Hello قدس'));

      expect(traced.length, equals(2));
      expect(traced.first.toJson()['requestId'], equals('trace-custom-77'));
    });

    test(
        '10. Binary Framed RPC (/rpc/...) & Headless `quds web test` CLI Runner',
        () async {
      // 10a. Binary Framed RPC transport
      final engine = QudsWebEngine(files: MemoryWebFileSource({}));
      addTearDown(engine.shutdown);
      engine.rpc.register('MathService', 'Add', (payload, req) {
        final a = (payload['a'] as num).toInt();
        final b = (payload['b'] as num).toInt();
        return {'sum': a + b};
      });

      final client = QudsWebTestClient(engine);
      final rpcRes =
          await client.callRpc('MathService', 'Add', {'a': 19, 'b': 23});
      expect(rpcRes.grpcStatus, equals('0'));
      expect((rpcRes.payload as Map)['sum'], equals(42));

      final missingRpc =
          await client.callRpc('MathService', 'UnknownMethod', const {});
      expect(missingRpc.grpcStatus, equals('12')); // UNIMPLEMENTED

      // 10b. Headless `quds web test` running a real `.quds` integration test file
      final projDir = Directory.systemTemp.createTempSync('quds_web_test_cli_');
      addTearDown(() {
        if (projDir.existsSync()) projDir.deleteSync(recursive: true);
      });
      final appDir = Directory('${projDir.path}${Platform.pathSeparator}app')
        ..createSync(recursive: true);
      final testsDir =
          Directory('${projDir.path}${Platform.pathSeparator}tests')
            ..createSync(recursive: true);

      File('${appDir.path}${Platform.pathSeparator}ping.quds')
          .writeAsStringSync('''
onGet(req: Object, res: Object):
    return map:
        "pong": true
        "version": 2
''');
      File('${testsDir.path}${Platform.pathSeparator}ping_test.quds')
          .writeAsStringSync('''
use quds:web_test as wt

r = wt.get("/ping")
wt.assertEq(r["status"], 200)
wt.assertEq(r["json"]["pong"], true)
wt.assertEq(r["json"]["version"], 2)
''');

      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runQudsWebTestRunner(
        [projDir.path, '--json'],
        out: out,
        err: err,
      );
      expect(code, equals(0), reason: err.toString());
      final summary = jsonDecode(out.toString()) as Map;
      expect(summary['ok'], isTrue);
      expect(summary['passed'], equals(1));
      expect(summary['failed'], equals(0));
    });
  });
}
