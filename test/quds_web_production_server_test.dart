import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

Future<({int status, List<int> bytes, HttpHeaders headers})> _rawRequest(
  String method,
  String url, {
  Map<String, String>? headers,
  List<int>? body,
  bool acceptSelfSigned = false,
}) async {
  final client = HttpClient()..autoUncompress = false;
  if (acceptSelfSigned) {
    client.badCertificateCallback = (_, __, ___) => true;
  }
  try {
    final req = await client.openUrl(method, Uri.parse(url));
    req.followRedirects = false;
    headers?.forEach(req.headers.set);
    if (body != null) {
      req.add(body);
    }
    final res = await req.close();
    final chunks = <int>[];
    await for (final c in res) {
      chunks.addAll(c);
    }
    return (status: res.statusCode, bytes: chunks, headers: res.headers);
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('Production QudsHttpServer Suite', () {
    late Directory tmpDir;

    setUp(() {
      tmpDir = Directory.systemTemp.createTempSync('quds_prod_srv_');
      Directory('${tmpDir.path}/app').createSync(recursive: true);
      Directory('${tmpDir.path}/public').createSync(recursive: true);

      File('${tmpDir.path}/quds_web.yaml').writeAsStringSync('''
name: prod_demo
mode: web
app_dir: app
public_dir: public
cache_version: v1
''');

      File('${tmpDir.path}/app/index.qhtml').writeAsStringSync('''
---
ver = web.cacheVersion()
var big = ""
var i = 0
while i < 80:
    big = big + "Quds Web Production Multi-Core Server Payload Line! "
    i = i + 1
---
<!DOCTYPE html>
<html>
<head><title>Prod Demo {{ ver }}</title></head>
<body>
  <h1>Cache {{ ver }}</h1>
  <p>{{ big }}</p>
</body>
</html>
''');

      File('${tmpDir.path}/app/echo.quds').writeAsStringSync('''
use quds:web as web

onPost(req: Object, res: Object):
    return map:
        "ok": true
        "bytes": req.rawBody().length
''');
    });

    tearDown(() {
      if (tmpDir.existsSync()) {
        tmpDir.deleteSync(recursive: true);
      }
    });

    test(
      'Multi-core Isolate cluster (workers: 4) handles 160 concurrent requests with 0 errors, distributes load across workers, and syncs bumpCacheVersion',
      () async {
        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 4,
          gzip: false,
          logRequests: false,
        );
        await server.start(host: '127.0.0.1', port: 0);
        expect(server.workerCount, 4);
        final base = server.uri.toString();

        try {
          final seenWorkers = <String>{};
          var ok = 0;
          final client = HttpClient()
            ..maxConnectionsPerHost = 32
            ..autoUncompress = false;

          var next = 0;
          Future<void> runWorker() async {
            while (true) {
              final i = next++;
              if (i >= 160) break;
              final req = await client.getUrl(Uri.parse('$base/'));
              // Close connection occasionally to encourage OS kernel distribution
              // across shared sockets on loopback.
              if (i % 4 == 0) req.headers.set('connection', 'close');
              final res = await req.close();
              final w = res.headers.value('x-quds-worker');
              if (w != null) seenWorkers.add(w);
              await res.drain<void>();
              if (res.statusCode == 200) ok++;
            }
          }

          await Future.wait(List.generate(32, (_) => runWorker()));
          client.close(force: true);

          expect(ok, 160);
          expect(seenWorkers.length, greaterThanOrEqualTo(2),
              reason:
                  'Expected multiple workers to handle load, saw $seenWorkers');

          final metrics = await server.collectClusterMetrics();
          expect(metrics.workers, 4);
          expect(metrics.totalRequests, greaterThanOrEqualTo(160));
          expect(metrics.serverErrors5xx, 0);

          // Synchronized cache version bump across ALL 4 isolates
          server.bumpCacheVersion('v99');
          await Future<void>.delayed(const Duration(milliseconds: 60));

          for (var i = 0; i < 12; i++) {
            final r = await _rawRequest(
              'GET',
              '$base/',
              headers: {'connection': 'close'},
            );
            expect(r.status, 200);
            expect(utf8.decode(r.bytes), contains('Cache v99'));
          }
        } finally {
          await server.close(force: false);
        }
      },
    );

    test(
      'Gzip compression, Security Headers, X-Request-Id, and /_quds/health|ready|metrics (JSON & Prometheus)',
      () async {
        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 1,
          gzip: true,
          securityHeaders: true,
          healthEndpoints: true,
        );
        await server.start(host: '127.0.0.1', port: 0);
        final base = server.uri.toString();

        try {
          // 1. Gzip + Security headers + custom X-Request-Id echo
          final gzRes = await _rawRequest(
            'GET',
            '$base/',
            headers: {
              'accept-encoding': 'gzip, deflate',
              'x-request-id': 'req-trace-42',
            },
          );
          expect(gzRes.status, 200);
          expect(gzRes.headers.value('content-encoding'), 'gzip');
          expect(gzRes.headers.value('vary'), contains('Accept-Encoding'));
          expect(gzRes.headers.value('x-request-id'), 'req-trace-42');
          expect(gzRes.headers.value('x-content-type-options'), 'nosniff');
          expect(gzRes.headers.value('x-frame-options'), 'SAMEORIGIN');
          expect(
            gzRes.headers.value('referrer-policy'),
            'strict-origin-when-cross-origin',
          );
          final decoded = utf8.decode(gzip.decode(gzRes.bytes));
          expect(decoded, contains('Quds Web Production Multi-Core Server'));
          expect(gzRes.bytes.length, lessThan(decoded.length ~/ 3));

          // 2. Built-in /_quds/health
          final health = await _rawRequest('GET', '$base/_quds/health');
          expect(health.status, 200);
          final hJson =
              jsonDecode(utf8.decode(health.bytes)) as Map<String, dynamic>;
          expect(hJson['status'], 'ok');
          expect(hJson['workers'], 1);

          // 3. Built-in /_quds/ready
          final ready = await _rawRequest('GET', '$base/_quds/ready');
          expect(ready.status, 200);
          final rJson =
              jsonDecode(utf8.decode(ready.bytes)) as Map<String, dynamic>;
          expect(rJson['ready'], isTrue);

          // 4. Built-in /_quds/metrics (JSON + Prometheus)
          final mJsonRes = await _rawRequest('GET', '$base/_quds/metrics');
          expect(mJsonRes.status, 200);
          final mJson =
              jsonDecode(utf8.decode(mJsonRes.bytes)) as Map<String, dynamic>;
          expect((mJson['compressedResponses'] as num).toInt(),
              greaterThanOrEqualTo(1));

          final mProm = await _rawRequest(
            'GET',
            '$base/_quds/metrics?format=prometheus',
          );
          expect(mProm.status, 200);
          final promText = utf8.decode(mProm.bytes);
          expect(promText, contains('quds_http_requests_total'));
          expect(promText, contains('quds_http_gzip_total 1'));
          expect(promText, contains('quds_http_workers 1'));
        } finally {
          await server.close(force: false);
        }
      },
    );

    test(
      'Per-IP Rate Limiting (429 + Retry-After + trustProxy) and Max Body Size (413)',
      () async {
        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 1,
          rateLimitPerMinute: 3,
          trustProxy: true,
          maxBodyBytes: 256,
        );
        await server.start(host: '127.0.0.1', port: 0);
        final base = server.uri.toString();

        try {
          // 3 requests from IP A pass
          for (var i = 0; i < 3; i++) {
            final r = await _rawRequest(
              'GET',
              '$base/',
              headers: {'x-forwarded-for': '203.0.113.10'},
            );
            expect(r.status, 200);
            expect(r.headers.value('x-ratelimit-limit'), '3');
          }

          // 4th request from IP A gets 429 Too Many Requests
          final blocked = await _rawRequest(
            'GET',
            '$base/',
            headers: {'x-forwarded-for': '203.0.113.10'},
          );
          expect(blocked.status, 429);
          expect(blocked.headers.value('retry-after'), isNotNull);

          // Request from IP B still passes
          final ipB = await _rawRequest(
            'GET',
            '$base/',
            headers: {'x-forwarded-for': '203.0.113.20'},
          );
          expect(ipB.status, 200);

          // Oversized POST body (>256 bytes) gets 413 Payload Too Large
          final bigBody = utf8.encode('x' * 1024);
          final tooBig = await _rawRequest(
            'POST',
            '$base/echo',
            headers: {
              'x-forwarded-for': '203.0.113.30',
              'content-type': 'text/plain',
            },
            body: bigBody,
          );
          expect(tooBig.status, 413);
          final json413 =
              jsonDecode(utf8.decode(tooBig.bytes)) as Map<String, dynamic>;
          expect(json413['status'], 413);

          // Small POST body passes
          final smallOk = await _rawRequest(
            'POST',
            '$base/echo',
            headers: {
              'x-forwarded-for': '203.0.113.31',
              'content-type': 'text/plain',
            },
            body: utf8.encode('hello-quds'),
          );
          expect(smallOk.status, 200);
          final jsonOk =
              jsonDecode(utf8.decode(smallOk.bytes)) as Map<String, dynamic>;
          expect(jsonOk['bytes'], 10);
        } finally {
          await server.close(force: false);
        }
      },
    );

    test(
      'Native HTTPS/TLS (bindSecure + HSTS header) with PEM certificate & key',
      () async {
        final certPath = '${tmpDir.path}/cert.pem';
        final keyPath = '${tmpDir.path}/key.pem';
        final gen = Process.runSync('openssl', [
          'req',
          '-x509',
          '-newkey',
          'rsa:2048',
          '-keyout',
          keyPath,
          '-out',
          certPath,
          '-days',
          '1',
          '-nodes',
          '-subj',
          '/CN=127.0.0.1',
        ]);
        if (gen.exitCode != 0) {
          // Skip cleanly if openssl is not present on host OS.
          return;
        }

        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 2,
          securityHeaders: true,
          tlsCertPath: certPath,
          tlsKeyPath: keyPath,
        );
        await server.start(host: '127.0.0.1', port: 0);
        expect(server.isTls, isTrue);
        expect(server.uri.scheme, 'https');
        expect(server.workerCount, 2);

        try {
          final res = await _rawRequest(
            'GET',
            '${server.uri}/',
            acceptSelfSigned: true,
          );
          expect(res.status, 200);
          expect(
            res.headers.value('strict-transport-security'),
            contains('max-age=31536000'),
          );
          final bodyText = res.headers.value('content-encoding') == 'gzip'
              ? utf8.decode(gzip.decode(res.bytes))
              : utf8.decode(res.bytes);
          expect(bodyText, contains('Cache v1'));
        } finally {
          await server.close(force: false);
        }
      },
    );

    test('quds_web.yaml parses workers: auto and all production directives',
        () {
      final cfg = QudsWebConfig.resolve(
        yamlSource: '''
mode: api
workers: auto
gzip: true
security_headers: true
rate_limit: 120
max_body_mb: 25
request_timeout_ms: 15000
trust_proxy: true
health_endpoints: true
graceful_shutdown_ms: 8000
''',
      );
      expect(cfg.mode, QudsWebMode.apiOnly);
      expect(cfg.workers, 0); // auto
      expect(cfg.gzip, isTrue);
      expect(cfg.securityHeaders, isTrue);
      expect(cfg.rateLimitPerMinute, 120);
      expect(cfg.maxBodyBytes, 25 * 1024 * 1024);
      expect(cfg.requestTimeoutMs, 15000);
      expect(cfg.trustProxy, isTrue);
      expect(cfg.healthEndpoints, isTrue);
      expect(cfg.gracefulShutdownMs, 8000);
    });
  });
}
