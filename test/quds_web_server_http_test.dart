import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

Future<({int status, Map<String, String> headers, String body})> _httpRequest(
  HttpClient client,
  String method,
  Uri uri, {
  Map<String, String> headers = const {},
  String? body,
}) async {
  final req = await client.openUrl(method, uri);
  req.followRedirects = false;
  for (final e in headers.entries) {
    req.headers.set(e.key, e.value);
  }
  if (body != null) {
    final bytes = utf8.encode(body);
    req.headers.contentLength = bytes.length;
    req.add(bytes);
  }
  final res = await req.close();
  final text = await utf8.decoder.bind(res).join();
  final respHeaders = <String, String>{};
  res.headers.forEach((name, values) {
    respHeaders[name.toLowerCase()] = values.join(', ');
  });
  return (status: res.statusCode, headers: respHeaders, body: text);
}

void main() {
  group(
      'Real HTTP Server, Declarative Native C FFI, External pub Plugin, & Hot-Swap',
      () {
    test(
        'example/quds_med_portal full responsive app/ portal works end-to-end with native C FFI (7 functions), package:crypto, and Quds Framework Kit',
        () async {
      final portalDir = Directory('example/quds_med_portal').absolute;
      final pluginFiles = discoverPluginFiles(portalDir.path);
      expect(pluginFiles,
          containsAll(['crypto_plugin.dart', 'store_plugin.dart']));

      final runner = generateAutoPluginRunner(portalDir.path, pluginFiles);
      expect(runner.existsSync(), isTrue);

      final proc = await Process.start(
        Platform.resolvedExecutable,
        ['run', runner.path, '--host', '127.0.0.1', '--port', '0'],
        workingDirectory: portalDir.path,
      );

      final client = HttpClient();
      final readyCompleter = Completer<String>();
      final outSub = utf8.decoder
          .bind(proc.stdout)
          .transform(const LineSplitter())
          .listen((line) {
        if (!readyCompleter.isCompleted && line.contains('http://127.0.0.1:')) {
          readyCompleter.complete(line);
        }
      });
      final errSub = proc.stderr.listen((_) {});
      try {
        final readyLine =
            await readyCompleter.future.timeout(const Duration(seconds: 25));

        final urlMatch =
            RegExp(r'http://127\.0\.0\.1:\d+').firstMatch(readyLine);
        expect(urlMatch, isNotNull, reason: 'Server banner: $readyLine');
        final baseUri = Uri.parse(urlMatch!.group(0)!);

        // 1. GET / renders responsive Desktop sidebar + Mobile bottom nav + Framework KPI cards + C v202605 + HMAC
        final home = await _httpRequest(client, 'GET', baseUri.resolve('/'));
        expect(home.status, 200);
        expect(home.body, contains('بوابة قُدس الطبية الذكية'));
        expect(home.body, contains('class="sidebar"'));
        expect(home.body, contains('class="mobile-bottom-nav"'));
        expect(home.body, contains('202605')); // expanded native C engine!
        expect(home.body, contains('خالد منصور'));
        expect(home.body, contains('HMAC:'));

        // Verify versioned CSS asset URL and immutable client caching + 304
        final cssMatch =
            RegExp(r'/css/portal\.css\?v=([0-9a-f]+)').firstMatch(home.body);
        expect(cssMatch, isNotNull);
        final cssRes = await _httpRequest(
            client, 'GET', baseUri.resolve(cssMatch!.group(0)!));
        expect(cssRes.status, 200);
        expect(cssRes.headers['content-type'], contains('text/css'));
        expect(cssRes.headers['cache-control'], contains('immutable'));
        expect(cssRes.body, contains('@media (max-width: 960px)'));
        final css304 = await _httpRequest(
          client,
          'GET',
          baseUri.resolve(cssMatch.group(0)!),
          headers: {'if-none-match': cssRes.headers['etag']!},
        );
        expect(css304.status, 304);

        // 2. Patients directory + search filter
        final dirPage = await _httpRequest(
            client, 'GET', baseUri.resolve('/patients?q=فاطمة'));
        expect(dirPage.status, 200);
        expect(dirPage.body, contains('فاطمة الزهراء'));
        expect(dirPage.body, isNot(contains('عمر الحسن')));

        // 3. Dynamic patient EHR detail /patients/101 (C NEWS2, Shock Index, MAP, BMI, HMAC)
        final pt =
            await _httpRequest(client, 'GET', baseUri.resolve('/patients/101'));
        expect(pt.status, 200);
        expect(pt.body, contains('خالد منصور'));
        expect(pt.body, contains('1.35')); // shock_index(124, 92)
        expect(pt.body, contains('69.3')); // MAP(92, 58)
        expect(pt.body, contains('CRITICAL'));

        // 4. POST /patients/101/vitals updates vitals & clinical notes live
        final vitUpdate = await _httpRequest(
          client,
          'POST',
          baseUri.resolve('/patients/101/vitals'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'hr': 88,
            'spo2': 98,
            'bp': 118,
            'dia': 76,
            'note': 'تحسّن ملحوظ بعد العلاج',
          }),
        );
        expect(vitUpdate.status, 200);
        final vitJson = jsonDecode(vitUpdate.body) as Map<String, Object?>;
        expect(vitJson['ok'], isTrue);
        expect(vitJson['tier'], 'STABLE');

        // 5. POST /patients/103/discharge toggles discharge status
        final disRes = await _httpRequest(
          client,
          'POST',
          baseUri.resolve('/patients/103/discharge'),
          headers: const {'content-type': 'application/json'},
          body: '{}',
        );
        expect(disRes.status, 200);
        expect((jsonDecode(disRes.body) as Map)['ok'], isTrue);

        // 6. Interactive bedside Triage Calculator (/triage) using 4 C native functions
        final triage = await _httpRequest(
          client,
          'GET',
          baseUri.resolve(
              '/triage?hr=132&spo2=90&bp=88&dia=55&weight=80&height=175'),
        );
        expect(triage.status, 200);
        expect(triage.body, contains('CRITICAL'));
        expect(triage.body, contains('66.0')); // MAP(88, 55)
        expect(triage.body, contains('26.1')); // BMI(80, 175)

        // 7. Pharmacy & Renal Dosing (/pharmacy + POST /pharmacy/prescribe)
        final pharm =
            await _httpRequest(client, 'GET', baseUri.resolve('/pharmacy'));
        expect(pharm.status, 200);
        expect(pharm.body, contains('Vancomycin IV'));

        final rxPost = await _httpRequest(
          client,
          'POST',
          baseUri.resolve('/pharmacy/prescribe'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'patientId': 104, // eGFR = 36 -> C renal_dose_factor = 0.50!
            'drug': 'Meropenem IV',
            'baseDoseMg': 1000,
            'frequency': 'كل 8 ساعات',
          }),
        );
        expect(rxPost.status, 201);
        final rxJson = jsonDecode(rxPost.body) as Map<String, Object?>;
        expect(rxJson['ok'], isTrue);
        expect(rxJson['renal_factor'], 0.5);
        final rxRec = rxJson['prescription'] as Map<String, Object?>;
        expect(rxRec['adjustedDoseMg'], 500);
        expect((rxRec['signature'] as String).length, 64);

        // 8. Multi-chart server-rendered SVG analytics (/analytics)
        final analytics =
            await _httpRequest(client, 'GET', baseUri.resolve('/analytics'));
        expect(analytics.status, 200);
        expect(RegExp(r'<svg\b').allMatches(analytics.body).length,
            greaterThanOrEqualTo(2));

        // 9. Settings, Embedded <?quds ?> Showcase, & Login pages
        final settings =
            await _httpRequest(client, 'GET', baseUri.resolve('/settings'));
        expect(settings.status, 200);
        expect(settings.body, contains('quds craft list'));
        expect(settings.body, contains('فحص ذاتي مولّد مباشرة عبر'));
        expect(settings.body, contains('embedded-list'));

        final embedded = await _httpRequest(
          client,
          'GET',
          baseUri.resolve(
            '/embedded?note=%3Cscript%3Exss()%3C%2Fscript%3E&min_score=5',
          ),
        );
        expect(embedded.status, 200);
        expect(embedded.body, contains('حقن أكواد قُدس داخل HTML'));
        expect(embedded.body, contains('alert-banner'));
        expect(embedded.body, contains('embedded-list'));
        // Verify <?= ?> escaped user input while <?!= ?> rendered trusted badge HTML
        expect(embedded.body, contains('&lt;script&gt;xss()&lt;/script&gt;'));
        expect(embedded.body, isNot(contains('<script>xss()</script>')));
        expect(
          embedded.body,
          contains('<span class="badge badge-ok">HTML موثوق'),
        );

        final loginPost = await _httpRequest(
          client,
          'POST',
          baseUri.resolve('/login'),
          headers: const {'content-type': 'application/x-www-form-urlencoded'},
          body: 'staffName=Dr+Nadia&staffRole=ICU+Consultant',
        );
        expect(loginPost.status, 302);
        expect(loginPost.headers['set-cookie'], contains('QUDS_SESSID='));

        // 10. POST /patients/create_profile (JSON) + HMAC verification + /api/stats + /api/export.csv
        final created = await _httpRequest(
          client,
          'POST',
          baseUri.resolve('/patients/create_profile'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'name': 'نورة السالم',
            'department': 'العناية المركزة ICU',
            'hr': 134,
            'spo2': 89,
            'bp': 88,
            'dia': 54,
          }),
        );
        expect(created.status, 201);
        final createdJson = jsonDecode(created.body) as Map<String, Object?>;
        expect(createdJson['ok'], isTrue);
        expect(createdJson['news2'], 9);
        expect(createdJson['tier'], 'CRITICAL');
        expect(createdJson['shock_index'], 1.52);
        final sig = createdJson['signature'] as String;
        expect(sig.length, 64);

        final patMap = createdJson['patient'] as Map<String, Object?>;
        final verify = await _httpRequest(
          client,
          'POST',
          baseUri.resolve('/api/verify-signature'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'id': patMap['id'],
            'name': patMap['name'],
            'news2': createdJson['news2'],
            'signature': sig,
          }),
        );
        expect(verify.status, 200);
        expect((jsonDecode(verify.body) as Map)['valid'], isTrue);

        final statsRes =
            await _httpRequest(client, 'GET', baseUri.resolve('/api/stats'));
        expect(statsRes.status, 200);
        final statsJson = jsonDecode(statsRes.body) as Map<String, Object?>;
        expect(statsJson['ok'], isTrue);
        expect((statsJson['meta'] as Map)['engine_version'], 202605);

        final csvRes = await _httpRequest(
            client, 'GET', baseUri.resolve('/api/export.csv'));
        expect(csvRes.status, 200);
        expect(csvRes.headers['content-type'], contains('text/csv'));
        expect(csvRes.body, contains('id,name,department,bed'));
        expect(csvRes.body, contains('نورة السالم'));

        // 11. GET /api/patients -> 200 + ETag -> conditional 304
        final apiList =
            await _httpRequest(client, 'GET', baseUri.resolve('/api/patients'));
        expect(apiList.status, 200);
        final api304 = await _httpRequest(
          client,
          'GET',
          baseUri.resolve('/api/patients'),
          headers: {'if-none-match': apiList.headers['etag']!},
        );
        expect(api304.status, 304);

        // 12. Protected server files are strictly blocked (404)
        for (final secret in [
          '/.env',
          '/quds_web.yaml',
          '/app/_layout.qhtml'
        ]) {
          final blocked =
              await _httpRequest(client, 'GET', baseUri.resolve(secret));
          expect(blocked.status, 404, reason: '$secret must not be exposed');
        }
      } finally {
        client.close(force: true);
        proc.kill();
        await proc.exitCode;
        await outSub.cancel();
        await errSub.cancel();
      }
    });

    test(
        'example/quds_rest_api runs in pure apiOnly mode with app/ folder, JSON errors, CORS, and ETag/304',
        () async {
      final server = QudsHttpServer(
        rootDir: 'example/quds_rest_api',
        host: '127.0.0.1',
        port: 0,
      );
      await server.start();
      final client = HttpClient();
      try {
        expect(server.engine.config.mode, QudsWebMode.apiOnly);

        final health =
            await _httpRequest(client, 'GET', server.uri.resolve('/health'));
        expect(health.status, 200);
        expect(health.headers['access-control-allow-origin'], '*');
        expect((jsonDecode(health.body) as Map)['status'], 'healthy');

        final health304 = await _httpRequest(
          client,
          'GET',
          server.uri.resolve('/health'),
          headers: {'if-none-match': health.headers['etag']!},
        );
        expect(health304.status, 304);

        final postRes = await _httpRequest(
          client,
          'POST',
          server.uri.resolve('/patients/create_profile'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({'name': 'Tariq', 'hr': 90, 'spo2': 98}),
        );
        expect(postRes.status, 201);
        expect((jsonDecode(postRes.body) as Map)['ok'], isTrue);

        final wrongMethod = await _httpRequest(
          client,
          'GET',
          server.uri.resolve('/patients/create_profile'),
        );
        expect(wrongMethod.status, 405);
        expect(wrongMethod.headers['allow'], 'POST');
        expect(
            wrongMethod.headers['content-type'], contains('application/json'));
      } finally {
        client.close(force: true);
        await server.close(force: true);
      }
    });

    test(
        'on-disk surgical hot-swap reloads modified app/*.quds and .env without restarting server',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_web_hotswap_');
      try {
        scaffoldQudsWebProject(tmp.path, mode: QudsWebMode.apiOnly);
        File('${tmp.path}/app/greet.quds').writeAsStringSync('''
onGet(req: Object, res: Object):
    res.cache(maxAge: 60, public: true)
    return map:
        "msg": "v1"
        "app": req.env("APP_NAME", "default")
''');

        final server = QudsHttpServer(
          rootDir: tmp.path,
          host: '127.0.0.1',
          port: 0,
        );
        await server.start();
        final client = HttpClient();
        try {
          final r1 =
              await _httpRequest(client, 'GET', server.uri.resolve('/greet'));
          expect(r1.status, 200);
          expect((jsonDecode(r1.body) as Map)['msg'], 'v1');
          final etag1 = r1.headers['etag']!;

          final r2 =
              await _httpRequest(client, 'GET', server.uri.resolve('/greet'));
          expect(r2.headers['x-quds-cache'], 'HIT');

          File('${tmp.path}/app/greet.quds').writeAsStringSync('''
onGet(req: Object, res: Object):
    res.cache(maxAge: 60, public: true)
    return map:
        "msg": "v2-hot-swapped"
        "app": req.env("APP_NAME", "default")
''');
          File('${tmp.path}/.env').writeAsStringSync(
            'APP_NAME=HotReloadedApp\nQUDS_MODE=api\nQUDS_CACHE_VERSION=v1\n',
          );

          final r3 = await _httpRequest(
            client,
            'GET',
            server.uri.resolve('/greet'),
            headers: {'if-none-match': etag1},
          );
          expect(r3.status, 200);
          final j3 = jsonDecode(r3.body) as Map<String, Object?>;
          expect(j3['msg'], 'v2-hot-swapped');
          expect(j3['app'], 'HotReloadedApp');
        } finally {
          client.close(force: true);
          await server.close(force: true);
        }
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });

    test(
        'scaffoldQudsWebProject creates app/ structure and addPubPluginToProject generates plugin',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_web_cli_');
      try {
        scaffoldQudsWebProject(tmp.path, mode: QudsWebMode.full);
        expect(File('${tmp.path}/.env').existsSync(), isTrue);
        expect(File('${tmp.path}/quds_web.yaml').existsSync(), isTrue);
        expect(File('${tmp.path}/app/index.qhtml').existsSync(), isTrue);
        expect(File('${tmp.path}/app/_layout.qhtml').existsSync(), isTrue);

        final addRes = await addPubPluginToProject(
          tmp.path,
          'crypto',
          versionConstraint: '^3.0.7',
          qudsSdkPath: Directory.current.absolute.path,
          runPubGet: false,
        );
        expect(File(addRes.pubspecPath).readAsStringSync(),
            contains('crypto: ^3.0.7'));
        expect(File(addRes.pluginFilePath).existsSync(), isTrue);
        expect(discoverPluginFiles(tmp.path), contains('crypto_plugin.dart'));

        final runner =
            generateAutoPluginRunner(tmp.path, discoverPluginFiles(tmp.path));
        expect(runner.readAsStringSync(), contains('crypto_plugin.dart'));
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });
}
