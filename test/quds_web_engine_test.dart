import 'dart:convert';
import 'dart:typed_data';

import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';
import 'package:test/test.dart';

void main() {
  group('.env & quds_web.yaml configuration', () {
    test(
        'parses .env comments, quotes, export, and interpolation with precedence',
        () {
      final base = QudsEnvLoader.parse('''
# Main environment
APP_NAME="Quds Portal"
export API_HOST=api.quds.dev
API_URL="https://\${API_HOST}/v1"
RAW_SINGLE='keep \${API_HOST} literal'
PORT=9090 # inline comment
DEBUG=true
''');
      final local = QudsEnvLoader.parse('''
PORT=9191
LOCAL_ONLY=yes
''', baseEnv: base);

      final store = QudsEnvStore(
        dotEnv: base,
        dotEnvLocal: local,
        systemEnv: const {'APP_NAME': 'Prod Override'},
      );

      expect(store.get('APP_NAME'), 'Prod Override');
      expect(store.get('API_URL'), 'https://api.quds.dev/v1');
      expect(store.get('RAW_SINGLE'), r'keep ${API_HOST} literal');
      expect(store.getInt('PORT'), 9191);
      expect(store.getBool('DEBUG'), isTrue);
      expect(store.getBool('LOCAL_ONLY'), isTrue);
      expect(store.get('MISSING', 'fallback'), 'fallback');
    });

    test('resolves quds_web.yaml with native FFI specs and .env overrides', () {
      const yaml = '''
mode: api
host: 0.0.0.0
port: 8085
cache_version: v2
cors: "*"
allowed_env:
  - APP_NAME
  - PUBLIC_KEY
native:
  vitals:
    library:
      linux: native/libquds_vitals.so
      windows: native/quds_vitals.dll
    functions:
      news2_score: "int32(int32, int32, int32)"
      shock_index: "double(int32, int32)"
''';
      final env = QudsEnvStore(dotEnv: const {'QUDS_PORT': '9999'});
      final cfg = QudsWebConfig.resolve(yamlSource: yaml, env: env);

      expect(cfg.mode, QudsWebMode.apiOnly);
      expect(cfg.host, '0.0.0.0');
      expect(cfg.port, 9999); // .env overrides yaml
      expect(cfg.cacheVersion, 'v2');
      expect(cfg.corsOrigin, '*');
      expect(cfg.allowedEnv, ['APP_NAME', 'PUBLIC_KEY']);
      expect(cfg.nativeLibraries['vitals']?.pathForPlatform('linux'),
          'native/libquds_vitals.so');
      expect(
          cfg.nativeLibraries['vitals']?.functions['news2_score']?.paramTypes,
          ['int32', 'int32', 'int32']);
    });

    test(
        'blocks HTTP access to .env, quds_web.yaml, plugins, native, and private files',
        () async {
      final fs = MemoryWebFileSource({
        '.env': 'SECRET_KEY=top-secret',
        '.env.local': 'DB_PASS=1234',
        'quds_web.yaml': 'mode: web',
        'routes/_layout.qhtml': '<html>{% slot %}</html>',
        'routes/index.qhtml': '<h1>Home</h1>',
        'plugins/crypto_plugin.dart': '// dart code',
        'native/libtest.so': 'binary',
      });
      final engine = QudsWebEngine(files: fs);

      for (final p in [
        '/.env',
        '/.env.local',
        '/quds_web.yaml',
        '/routes/_layout.qhtml',
        '/_layout.qhtml',
        '/plugins/crypto_plugin.dart',
        '/native/libtest.so',
        '/../.env',
      ]) {
        final res = await engine.handle(QudsWebRequest(method: 'GET', path: p));
        expect(res.statusCode, 404,
            reason: 'Protected path $p must return 404');
      }
    });
  });

  group('.qhtml transpiler & rendering', () {
    test(
        'escapes XSS in {{ }} while preserving {{{ }}} raw output and control blocks',
        () async {
      final fs = MemoryWebFileSource({
        'routes/_layout.qhtml':
            '<!DOCTYPE html><body><main>{% slot %}</main></body>',
        'routes/index.qhtml': '''
---
name = req.query("name", "Guest")
rawBadge = "<b>SAFE</b>"
items = ["Alpha", "Beta"]
---
<h1>Hello {{ name }}</h1>
<div>{{{ rawBadge }}}</div>
{# hidden comment #}
{% if items.length > 0 %}
<ul>
{% for item in items %}
  <li>{{ item }}</li>
{% endfor %}
</ul>
{% endif %}
''',
      });

      final engine = QudsWebEngine(files: fs);
      final res = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/',
        queryParams: const {'name': '<script>alert(1)</script>'},
      ));

      expect(res.statusCode, 200);
      expect(res.bodyText, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      expect(res.bodyText, isNot(contains('<script>alert(1)</script>')));
      expect(res.bodyText, contains('<b>SAFE</b>'));
      expect(res.bodyText, contains('<li>Alpha</li>'));
      expect(res.bodyText, contains('<li>Beta</li>'));
      expect(res.bodyText, isNot(contains('hidden comment')));
      expect(res.bodyText, contains('<main>'));
    });

    test('reports clear CompilerException on unclosed template blocks', () {
      expect(
        () => QudsQhtmlTranspiler.transpile('{% if true %}<p>oops</p>',
            filePath: 'bad.qhtml'),
        throwsA(isA<CompilerException>()),
      );
    });
  });

  group('Dual routing, auto-return, req.require, and API-only mode', () {
    test(
        'supports explicit routes.quds (POST /patients/create_profile), file verb handlers, 405, and req.require',
        () async {
      final fs = MemoryWebFileSource({
        '.env': 'APP_NAME=ClinicAPI',
        'routes.quds': '''
use quds:web as web

createProfile(req: Object, res: Object):
    body = req.require(["name", "hr"])
    res.status(201)
    return map:
        "ok": true
        "name": body["name"]
        "hr": body["hr"]
        "app": req.env("APP_NAME")

getPatient(req: Object, res: Object):
    return map:
        "id": req.param("id")

router = web.router()
router.post("/patients/create_profile", createProfile)
router.get("/patients/:id", getPatient)
''',
        'routes/status.quds': '''
onGet(req: Object, res: Object):
    return map:
        "alive": true
''',
      });

      final engine = QudsWebEngine(
        files: fs,
        modeOverride: QudsWebMode.apiOnly,
        corsOverride: '*',
      );

      // 1. Valid POST /patients/create_profile
      final r1 = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/patients/create_profile',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'name': 'Layla', 'hr': 84}),
      ));
      expect(r1.statusCode, 201);
      expect(r1.headers['access-control-allow-origin'], '*');
      final j1 = jsonDecode(r1.bodyText) as Map<String, Object?>;
      expect(j1['ok'], isTrue);
      expect(j1['name'], 'Layla');
      expect(j1['app'], 'ClinicAPI');

      // 2. Missing required field -> 400 JSON
      final r2 = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/patients/create_profile',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'name': 'Layla'}),
      ));
      expect(r2.statusCode, 400);
      final j2 = jsonDecode(r2.bodyText) as Map<String, Object?>;
      expect(j2['missing'], ['hr']);

      // 3. Wrong verb GET /patients/create_profile -> 405 with Allow: POST
      final r3 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/patients/create_profile',
      ));
      expect(r3.statusCode, 405);
      expect(r3.headers['allow'], 'POST');

      // 4. Dynamic param GET /patients/42
      final r4 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/patients/42',
      ));
      expect(r4.statusCode, 200);
      expect((jsonDecode(r4.bodyText) as Map)['id'], '42');

      // 5. File-based route onGet + 405 on DELETE
      final r5 =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/status'));
      expect(r5.statusCode, 200);
      expect((jsonDecode(r5.bodyText) as Map)['alive'], isTrue);

      final r6 = await engine
          .handle(QudsWebRequest(method: 'DELETE', path: '/status'));
      expect(r6.statusCode, 405);
      expect(r6.headers['allow'], 'GET');

      // 6. CORS preflight OPTIONS -> 204
      final rOpt = await engine
          .handle(QudsWebRequest(method: 'OPTIONS', path: '/status'));
      expect(rOpt.statusCode, 204);
    });

    test(
        'apiOnly mode disables .qhtml templates and guarantees JSON 404 errors',
        () async {
      final fs = MemoryWebFileSource({
        'routes/index.qhtml': '<h1>Should not serve in API mode</h1>',
        'routes/ping.quds': '''
onGet(req: Object, res: Object):
    return map:
        "pong": true
''',
      });
      final engine = QudsWebEngine(
        files: fs,
        modeOverride: QudsWebMode.apiOnly,
      );

      final rHtml =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/'));
      expect(rHtml.statusCode, 404);
      expect(rHtml.contentType, contains('application/json'));
      expect((jsonDecode(rHtml.bodyText) as Map)['status'], 404);

      final rPing =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/ping'));
      expect(rPing.statusCode, 200);
      expect((jsonDecode(rPing.bodyText) as Map)['pong'], isTrue);
    });
  });

  group(
      'Versioned client HTTP caching, surgical server cache, and optional plugins',
      () {
    test(
        'supports ETag, 304 Not Modified, version bump invalidation, and versioned static assets',
        () async {
      final fs = MemoryWebFileSource({
        'public/css/app.css': 'body { color: #fff; }',
        'routes/index.qhtml': '''
---
res.cache(maxAge: 120, public: true)
---
<link href="{{ web.asset('/css/app.css') }}"/>
<p>Version: {{ web.cacheVersion() }}</p>
''',
      });

      final engine = QudsWebEngine(files: fs, cacheVersionOverride: 'v1');

      // First GET / -> 200 with ETag and versioned CSS link
      final r1 = await engine.handle(QudsWebRequest(method: 'GET', path: '/'));
      expect(r1.statusCode, 200);
      expect(r1.headers['cache-control'], 'public, max-age=120');
      expect(r1.headers['x-quds-cache-version'], 'v1');
      final etag1 = r1.headers['etag']!;
      expect(etag1, isNotEmpty);

      final assetMatch =
          RegExp(r'/css/app\.css\?v=([0-9a-f]+)').firstMatch(r1.bodyText);
      expect(assetMatch, isNotNull);
      final assetVer1 = assetMatch!.group(1)!;

      // Conditional GET / with matching If-None-Match -> 304 Not Modified
      final r304 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/',
        headers: {'if-none-match': etag1},
      ));
      expect(r304.statusCode, 304);
      expect(r304.buildBodyBytes(), isEmpty);
      expect(engine.stats.notModified304, 1);

      // Bump cache version to v2 -> same If-None-Match now gets fresh 200 OK + new asset hash!
      engine.bumpCacheVersion('v2');
      final r2 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/',
        headers: {'if-none-match': etag1},
      ));
      expect(r2.statusCode, 200);
      expect(r2.headers['x-quds-cache-version'], 'v2');
      expect(r2.headers['etag'], isNot(equals(etag1)));
      final assetVer2 = RegExp(r'/css/app\.css\?v=([0-9a-f]+)')
          .firstMatch(r2.bodyText)!
          .group(1)!;
      expect(assetVer2, isNot(equals(assetVer1)));

      // Static asset with ?v= gets immutable Cache-Control + 304 on ETag match
      final rCss = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/css/app.css',
        queryParams: {'v': assetVer2},
      ));
      expect(rCss.statusCode, 200);
      expect(rCss.headers['cache-control'], contains('immutable'));
      final css304 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/css/app.css',
        queryParams: {'v': assetVer2},
        headers: {'if-none-match': rCss.headers['etag']!},
      ));
      expect(css304.statusCode, 304);
    });

    test(
        'surgical server hot-swap recompiles ONLY the modified file while keeping others cached',
        () async {
      final fs = MemoryWebFileSource({
        'routes/a.qhtml': '<p>A-v1</p>',
        'routes/b.qhtml': '<p>B-v1</p>',
      });
      final engine = QudsWebEngine(files: fs);

      // Initial warm-up: both MISS
      final a1 = await engine.handle(QudsWebRequest(method: 'GET', path: '/a'));
      final b1 = await engine.handle(QudsWebRequest(method: 'GET', path: '/b'));
      expect(a1.headers['x-quds-cache'], 'MISS');
      expect(b1.headers['x-quds-cache'], 'MISS');
      expect(a1.bodyText, '<p>A-v1</p>');

      // Repeat -> both HIT
      final a2 = await engine.handle(QudsWebRequest(method: 'GET', path: '/a'));
      final b2 = await engine.handle(QudsWebRequest(method: 'GET', path: '/b'));
      expect(a2.headers['x-quds-cache'], 'HIT');
      expect(b2.headers['x-quds-cache'], 'HIT');

      // Surgically replace ONLY routes/a.qhtml
      fs.writeText('routes/a.qhtml', '<p>A-v2-UPDATED</p>');
      final a3 = await engine.handle(QudsWebRequest(method: 'GET', path: '/a'));
      final b3 = await engine.handle(QudsWebRequest(method: 'GET', path: '/b'));

      expect(a3.bodyText, '<p>A-v2-UPDATED</p>');
      expect(a3.headers['x-quds-cache'], 'MISS');
      expect(
          b3.headers['x-quds-cache'], 'HIT'); // untouched file stayed cached!
      expect(engine.stats.recompiles, 1);
    });

    test('supports optional decoupled QudsWebPlugin lifecycle and host modules',
        () async {
      var started = false;
      var stopped = false;
      final plugin = QudsWebPlugin(
        name: 'custom_calc',
        onStart: () => started = true,
        onStop: () => stopped = true,
        modules: [
          QudsHostModule.builder('host:calc')
              .function('triple', (p, n, c) => (p[0] as num) * 3)
              .build(),
        ],
      );

      final fs = MemoryWebFileSource({
        'routes/calc.quds': '''
use host:calc as calc

onGet(req: Object, res: Object):
    return map:
        "result": calc.triple(14)
''',
      });

      final engine = QudsWebEngine(files: fs, plugins: [plugin]);
      await engine.startPlugins();
      expect(started, isTrue);

      final res =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/calc'));
      expect(res.statusCode, 200);
      expect((jsonDecode(res.bodyText) as Map)['result'], 42);

      await engine.stopPlugins();
      expect(stopped, isTrue);
    });

    test('enforces sandbox allowed_env filtering on .env secrets', () async {
      final fs = MemoryWebFileSource({
        '.env': 'PUBLIC_NAME=Quds\nTOP_SECRET=do-not-leak',
        'quds_web.yaml': '''
sandbox: true
allowed_env:
  - PUBLIC_NAME
''',
        'routes/check.quds': '''
onGet(req: Object, res: Object):
    return map:
        "pub": req.env("PUBLIC_NAME", "none")
        "sec": req.env("TOP_SECRET", "blocked")
''',
      });

      final engine = QudsWebEngine(files: fs);
      final res =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/check'));
      expect(res.statusCode, 200);
      final body = jsonDecode(res.bodyText) as Map<String, Object?>;
      expect(body['pub'], 'Quds');
      expect(body['sec'], 'blocked');
    });

    test('binary static assets return exact bytes and proper MIME type',
        () async {
      final fs = MemoryWebFileSource();
      final fakePng = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
      fs.writeBytes('public/img/logo.png', fakePng);

      final engine = QudsWebEngine(files: fs);
      final res = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/img/logo.png'));
      expect(res.statusCode, 200);
      expect(res.contentType, 'image/png');
      expect(res.buildBodyBytes(), equals(fakePng));
    });

    test('PHP-style <?quds ... ?>, <?= ?>, and <?!= ?> render HTML cleanly',
        () async {
      final fs = MemoryWebFileSource({
        'app/php_style.qhtml': '''
---
title = "قائمة المرضى"
unsafe = "<script>alert(1)</script>"
badge = "<strong>عاجل</strong>"
items = ["أحمد", "سارة", "عمر"]
---
<?xml version="1.0"?>
<section>
  <h1><?= title ?></h1>
  <p><?= unsafe ?></p>
  <div><?!= badge ?></div>
  <ul>
    <?quds
      for name in items:
        echo("<li>" + esc(name) + "</li>")
      echo "<li class='extra'>مرحبا</li>"
      print "<li class='printed'>تمت الطباعة</li>"
      marker = "?>"
      print("<span>" + esc(marker) + "</span>")
    ?>
  </ul>
  {% if items.length > 0 %}
    <?quds
      if items.length == 3:
        echo("<p>Count: 3</p>")
    ?>
  {% endif %}
</section>
''',
      });

      final engine = QudsWebEngine(files: fs);
      final res = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/php_style'));
      expect(res.statusCode, 200, reason: res.bodyText);
      expect(res.bodyText, contains('<?xml version="1.0"?>'));
      expect(res.bodyText, contains('<h1>قائمة المرضى</h1>'));
      expect(res.bodyText, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      expect(res.bodyText, contains('<div><strong>عاجل</strong></div>'));
      expect(res.bodyText, contains('<li>أحمد</li>'));
      expect(res.bodyText, contains('<li>سارة</li>'));
      expect(res.bodyText, contains('<li>عمر</li>'));
      expect(res.bodyText, contains("<li class='extra'>مرحبا</li>"));
      expect(res.bodyText, contains("<li class='printed'>تمت الطباعة</li>"));
      expect(res.bodyText, contains('<span>?&gt;</span>'));
      expect(res.bodyText, contains('<p>Count: 3</p>'));
    });

    test(
        'formatQhtml formats hybrid frontmatter, HTML, directives, and <?quds ?> idempotently',
        () {
      const messy = '''
---
x=1+2
items=["a","b"]
---
<div>
<ul>
{% for item in items %}
<li>{{ item }}</li>
{% endfor %}
<?quds
for name in items:
    echo("<li>"+name+"</li>")
?>
</ul>
<style>
.card { color: red; }
</style>
</div>
''';
      final formatted = formatQhtml(messy, indent: 2);
      expect(formatted, contains('x = 1 + 2'));
      expect(formatted, contains('  <ul>\n'));
      expect(formatted, contains('    {% for item in items %}\n'));
      expect(formatted, contains('      <li>{{ item }}</li>\n'));
      expect(formatted, contains('    <?quds\n'));
      expect(formatted, contains('      for name in items:\n'));
      expect(formatted, contains('        echo("<li>" + name + "</li>")\n'));
      expect(formatted, contains('    ?>\n'));
      expect(formatted, contains('.card { color: red; }'));
      // Idempotent
      expect(formatQhtml(formatted, indent: 2), formatted);
    });
  });
}
