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
        'example/quds_med_portal boots via auto-generated plugin runner with native C FFI + external package:crypto',
        () async {
      final portalDir = Directory('example/quds_med_portal').absolute;
      final pluginFiles = discoverPluginFiles(portalDir.path);
      expect(pluginFiles,
          containsAll(['crypto_plugin.dart', 'store_plugin.dart']));

      final runner = generateAutoPluginRunner(portalDir.path, pluginFiles);
      expect(runner.existsSync(), isTrue);

      // Boot real server on ephemeral port (port 0 -> picks free port) via dart run!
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

        // 1. GET / renders RTL Arabic portal using BOTH native:vitals (C) & host:crypto (pub)
        final home = await _httpRequest(client, 'GET', baseUri.resolve('/'));
        expect(home.status, 200);
        expect(home.body, contains('بوابة قُدس الطبية الذكية'));
        expect(home.body, contains('202604')); // from native/libquds_vitals.so
        expect(home.body, contains('خالد منصور'));
        expect(home.body, contains('HMAC:'));

        // Verify versioned CSS asset URL and immutable client caching + 304!
        final cssMatch =
            RegExp(r'/css/portal\.css\?v=([0-9a-f]+)').firstMatch(home.body);
        expect(cssMatch, isNotNull);
        final cssRes = await _httpRequest(
            client, 'GET', baseUri.resolve(cssMatch!.group(0)!));
        expect(cssRes.status, 200);
        expect(cssRes.headers['content-type'], contains('text/css'));
        expect(cssRes.headers['cache-control'], contains('immutable'));
        final css304 = await _httpRequest(
          client,
          'GET',
          baseUri.resolve(cssMatch.group(0)!),
          headers: {'if-none-match': cssRes.headers['etag']!},
        );
        expect(css304.status, 304);

        // 2. Dynamic route GET /patients/101 -> C NEWS2 + Shock Index + HMAC-SHA256
        final pt =
            await _httpRequest(client, 'GET', baseUri.resolve('/patients/101'));
        expect(pt.status, 200);
        expect(pt.body, contains('خالد منصور'));
        expect(pt.body, contains('1.35')); // shock_index(124, 92) from C!
        expect(pt.body, contains('CRITICAL'));

        // 3. Server-rendered SVG analytics page via quds:viz
        final analytics =
            await _httpRequest(client, 'GET', baseUri.resolve('/analytics'));
        expect(analytics.status, 200);
        expect(analytics.body, contains('<svg'));

        // 4. POST /patients/create_profile (JSON) -> C scoring + package:crypto HMAC
        final created = await _httpRequest(
          client,
          'POST',
          baseUri.resolve('/patients/create_profile'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'name': 'نورة السالم',
            'department': 'العناية المركزة',
            'hr': 134,
            'spo2': 89,
            'bp': 88,
          }),
        );
        expect(created.status, 201);
        final createdJson = jsonDecode(created.body) as Map<String, Object?>;
        expect(createdJson['ok'], isTrue);
        expect(
            createdJson['news2'], 9); // 3 (HR>=131) + 3 (SpO2<=91) + 3 (BP<=90)
        expect(createdJson['tier'], 'CRITICAL');
        expect(createdJson['shock_index'], 1.52);
        final sig = createdJson['signature'] as String;
        expect(sig.length, 64); // SHA-256 hex digest from package:crypto!

        // 5. POST /api/verify-signature confirms HMAC-SHA256 validity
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

        // 6. GET /api/patients -> 200 + ETag -> conditional 304
        final apiList =
            await _httpRequest(client, 'GET', baseUri.resolve('/api/patients'));
        expect(apiList.status, 200);
        final apiEtag = apiList.headers['etag']!;
        final api304 = await _httpRequest(
          client,
          'GET',
          baseUri.resolve('/api/patients'),
          headers: {'if-none-match': apiEtag},
        );
        expect(api304.status, 304);

        // 7. Protected server files are strictly blocked (404)
        for (final secret in [
          '/.env',
          '/quds_web.yaml',
          '/routes/_layout.qhtml'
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
        'example/quds_rest_api runs in pure apiOnly mode with JSON errors, CORS, and ETag/304',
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

        // Wrong method -> 405 JSON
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
        'on-disk surgical hot-swap reloads modified .quds and .env without restarting server',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_web_hotswap_');
      try {
        scaffoldQudsWebProject(tmp.path, mode: QudsWebMode.apiOnly);
        File('${tmp.path}/routes/greet.quds').writeAsStringSync('''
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

          // Second call is surgical cache HIT
          final r2 =
              await _httpRequest(client, 'GET', server.uri.resolve('/greet'));
          expect(r2.headers['x-quds-cache'], 'HIT');

          // Edit BOTH routes/greet.quds AND .env on disk while server stays running!
          File('${tmp.path}/routes/greet.quds').writeAsStringSync('''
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
          expect(r3.status, 200); // ETag changed -> fresh 200!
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
        'scaffoldQudsWebProject and addPubPluginToProject generate ready projects and plugins',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_web_cli_');
      try {
        scaffoldQudsWebProject(tmp.path, mode: QudsWebMode.full);
        expect(File('${tmp.path}/.env').existsSync(), isTrue);
        expect(File('${tmp.path}/quds_web.yaml').existsSync(), isTrue);
        expect(File('${tmp.path}/routes/index.qhtml').existsSync(), isTrue);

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
