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
        ProcessResult gen;
        try {
          gen = Process.runSync('openssl', [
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
        } on ProcessException {
          // Skip cleanly if openssl is not present on host OS.
          return;
        }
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

    test(
      'Default values exist for every server, concurrency, RAM, cache, session, and VM knob',
      () {
        final cfg = QudsWebConfig.resolve();
        expect(cfg.mode, QudsWebMode.full);
        expect(cfg.host, '127.0.0.1');
        expect(cfg.port, 8080);
        expect(cfg.cacheVersion, 'v1');
        expect(cfg.production, isFalse);
        expect(cfg.sandbox, isFalse);
        expect(cfg.workers, 1);
        expect(cfg.maxConcurrentRequests, 256);
        expect(cfg.backlog, 128);
        expect(cfg.idleTimeoutSec, 60);
        expect(cfg.maxMemoryMb, 0);
        expect(cfg.maxCacheEntries, 500);
        expect(cfg.maxSessions, 10000);
        expect(cfg.sessionTtlMinutes, 60);
        expect(cfg.maxRateLimitIps, 4096);
        expect(cfg.gzip, isTrue);
        expect(cfg.gzipMinBytes, 1024);
        expect(cfg.securityHeaders, isFalse);
        expect(cfg.rateLimitPerMinute, 0);
        expect(cfg.maxBodyBytes, 10 * 1024 * 1024);
        expect(cfg.requestTimeoutMs, 30000);
        expect(cfg.trustProxy, isFalse);
        expect(cfg.healthEndpoints, isTrue);
        expect(cfg.gracefulShutdownMs, 5000);
        expect(cfg.vmMaxSteps, 500000);
        expect(cfg.vmMaxCollectionLength, 50000);
        expect(cfg.vmMaxStringLength, 2000000);
        expect(cfg.vmMaxCallDepth, 128);
      },
    );

    test(
      '.env & .env.local configure every server/RAM/concurrency/VM knob and obey precedence (CLI > .env.local > .env > quds_web.yaml > default)',
      () {
        final dotEnv = QudsEnvLoader.parse('''
QUDS_MODE=api
QUDS_HOST=0.0.0.0
QUDS_PORT=9090
QUDS_CACHE_VERSION=v7
QUDS_CORS=https://app.example.com
QUDS_PROD=true
QUDS_SANDBOX=true
QUDS_WORKERS=auto
QUDS_MAX_CONCURRENT_REQUESTS=64
QUDS_BACKLOG=256
QUDS_IDLE_TIMEOUT_SEC=45
QUDS_MAX_MEMORY_MB=512
QUDS_MAX_CACHE_ENTRIES=120
QUDS_MAX_SESSIONS=2500
QUDS_SESSION_TTL_MIN=30
QUDS_MAX_RATE_LIMIT_IPS=1024
QUDS_GZIP=false
QUDS_GZIP_MIN_BYTES=2048
QUDS_SECURITY_HEADERS=true
QUDS_RATE_LIMIT=180
QUDS_MAX_BODY_MB=15
QUDS_REQUEST_TIMEOUT_MS=12000
QUDS_TRUST_PROXY=true
QUDS_HEALTH_ENDPOINTS=false
QUDS_GRACEFUL_SHUTDOWN_MS=9000
QUDS_VM_MAX_STEPS=250000
QUDS_VM_MAX_COLLECTION=8000
QUDS_VM_MAX_STRING=500000
QUDS_VM_MAX_CALL_DEPTH=64
''');
        final dotEnvLocal = QudsEnvLoader.parse('''
QUDS_MAX_MEMORY_MB=768
QUDS_MAX_CONCURRENT_REQUESTS=128
''');
        final store = QudsEnvStore(
          dotEnv: dotEnv,
          dotEnvLocal: dotEnvLocal,
        );

        final cfg = QudsWebConfig.resolve(
          yamlSource: '''
mode: web
port: 8000
workers: 2
max_memory_mb: 256
max_concurrent_requests: 32
''',
          env: store,
          portOverride: 9999, // CLI wins over .env
        );

        expect(cfg.mode, QudsWebMode.apiOnly);
        expect(cfg.host, '0.0.0.0');
        expect(cfg.port, 9999); // CLI override
        expect(cfg.cacheVersion, 'v7');
        expect(cfg.corsOrigin, 'https://app.example.com');
        expect(cfg.production, isTrue);
        expect(cfg.sandbox, isTrue);
        expect(cfg.workers, 0); // auto
        expect(cfg.maxConcurrentRequests, 128); // .env.local beats .env & yaml
        expect(cfg.backlog, 256);
        expect(cfg.idleTimeoutSec, 45);
        expect(cfg.maxMemoryMb, 768); // .env.local beats .env & yaml
        expect(cfg.maxCacheEntries, 120);
        expect(cfg.maxSessions, 2500);
        expect(cfg.sessionTtlMinutes, 30);
        expect(cfg.maxRateLimitIps, 1024);
        expect(cfg.gzip, isFalse);
        expect(cfg.gzipMinBytes, 2048);
        expect(cfg.securityHeaders, isTrue);
        expect(cfg.rateLimitPerMinute, 180);
        expect(cfg.maxBodyBytes, 15 * 1024 * 1024);
        expect(cfg.requestTimeoutMs, 12000);
        expect(cfg.trustProxy, isTrue);
        expect(cfg.healthEndpoints, isFalse);
        expect(cfg.gracefulShutdownMs, 9000);
        expect(cfg.vmMaxSteps, 250000);
        expect(cfg.vmMaxCollectionLength, 8000);
        expect(cfg.vmMaxStringLength, 500000);
        expect(cfg.vmMaxCallDepth, 64);
      },
    );

    test(
      'QUDS_MAX_CONCURRENT_REQUESTS in .env enforces backpressure (503 + X-Quds-Overload: concurrency) and recovers when slot frees',
      () async {
        File('${tmpDir.path}/.env').writeAsStringSync(
          'QUDS_MAX_CONCURRENT_REQUESTS=1\n',
        );

        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 1,
          gzip: false,
        );
        await server.start(host: '127.0.0.1', port: 0);
        final base = server.uri.toString();

        try {
          // Hold 1 active request open while streaming a slow POST body.
          final slowClient = HttpClient()..autoUncompress = false;
          final slowReq = await slowClient.postUrl(Uri.parse('$base/echo'));
          slowReq.headers.set('content-type', 'text/plain');
          slowReq.write('part1-');
          await slowReq.flush();
          // Give the server event loop a brief moment to accept & enter handler.
          await Future<void>.delayed(const Duration(milliseconds: 50));

          // 2nd concurrent request must be shed immediately with 503.
          final shed = await _rawRequest('GET', '$base/');
          expect(shed.status, 503);
          expect(shed.headers.value('x-quds-overload'), 'concurrency');
          expect(shed.headers.value('retry-after'), '1');
          final shedJson =
              jsonDecode(utf8.decode(shed.bytes)) as Map<String, dynamic>;
          expect(shedJson['maxConcurrentRequests'], 1);

          // Built-in health/metrics still work while overloaded.
          final metricsRes = await _rawRequest('GET', '$base/_quds/metrics');
          expect(metricsRes.status, 200);
          final metricsJson =
              jsonDecode(utf8.decode(metricsRes.bytes)) as Map<String, dynamic>;
          expect((metricsJson['overloaded503'] as num).toInt(),
              greaterThanOrEqualTo(1));

          // Finish slow POST request; verify it completes with 200.
          slowReq.write('part2');
          final slowRes = await slowReq.close();
          final slowBody = await utf8.decoder.bind(slowRes).join();
          expect(slowRes.statusCode, 200);
          expect(jsonDecode(slowBody)['bytes'], 11);
          slowClient.close(force: true);

          // Once slot is freed, normal GET succeeds again.
          await Future<void>.delayed(const Duration(milliseconds: 20));
          final recovered = await _rawRequest('GET', '$base/');
          expect(recovered.status, 200);
        } finally {
          await server.close(force: false);
        }
      },
    );

    test(
      'QUDS_MAX_MEMORY_MB in .env triggers live RSS memory guard (503 + cache trim), keeps probes alive, and recovers on .env hot-swap',
      () async {
        File('${tmpDir.path}/.env').writeAsStringSync(
          'QUDS_MAX_MEMORY_MB=1\n',
        );

        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 1,
          gzip: false,
        );
        await server.start(host: '127.0.0.1', port: 0);
        final base = server.uri.toString();

        try {
          // Process RSS is always > 1 MB, so traffic must be shed with 503.
          final shed = await _rawRequest('GET', '$base/');
          expect(shed.status, 503);
          expect(shed.headers.value('x-quds-overload'), 'memory');
          expect(shed.headers.value('retry-after'), '2');
          final body =
              jsonDecode(utf8.decode(shed.bytes)) as Map<String, dynamic>;
          expect(body['maxMemoryMb'], 1);
          expect((body['rssMb'] as num).toDouble(), greaterThan(1.0));

          // Health & metrics endpoints are never shed by RSS guard.
          final health = await _rawRequest('GET', '$base/_quds/health');
          expect(health.status, 200);

          final prom = await _rawRequest(
            'GET',
            '$base/_quds/metrics?format=prometheus',
          );
          expect(prom.status, 200);
          final promText = utf8.decode(prom.bytes);
          expect(promText, contains('quds_http_503_memory_total 1'));
          expect(promText, contains('quds_process_rss_mb '));
          expect(promText, contains('quds_process_max_memory_mb 1'));

          // Live .env hot-swap lifts memory ceiling without restart.
          File('${tmpDir.path}/.env').writeAsStringSync(
            'QUDS_MAX_MEMORY_MB=0 # unlimited\n',
          );
          final ok = await _rawRequest('GET', '$base/');
          expect(ok.status, 200);
          expect(utf8.decode(ok.bytes), contains('Cache v1'));
        } finally {
          await server.close(force: false);
        }
      },
    );

    test(
      'QUDS_VM_MAX_COLLECTION in .env enforces per-request VM memory budget and hot-swaps live without restart',
      () async {
        File('${tmpDir.path}/app/alloc.quds').writeAsStringSync('''
use quds:web as web

onGet(req: Object, res: Object):
    var items = []
    var i = 0
    while i < 25:
        items.add(i)
        i = i + 1
    return map:
        "count": items.length
''');
        File('${tmpDir.path}/.env').writeAsStringSync(
          'QUDS_VM_MAX_COLLECTION=5\n',
        );

        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 1,
          gzip: false,
        );
        await server.start(host: '127.0.0.1', port: 0);
        final base = server.uri.toString();

        try {
          // Fails safely with HTTP 500 when list exceeds 5 items (server stays alive).
          final blocked = await _rawRequest('GET', '$base/alloc');
          expect(blocked.status, 500);

          // Hot-swap .env to raise VM collection limit without restarting server.
          File('${tmpDir.path}/.env').writeAsStringSync(
            'QUDS_VM_MAX_COLLECTION=100\n',
          );
          final ok = await _rawRequest('GET', '$base/alloc');
          expect(ok.status, 200);
          final data =
              jsonDecode(utf8.decode(ok.bytes)) as Map<String, dynamic>;
          expect(data['count'], 25);
        } finally {
          await server.close(force: false);
        }
      },
    );

    test(
      'QUDS_MAX_SESSIONS, QUDS_MAX_CACHE_ENTRIES, and QUDS_GZIP_MIN_BYTES in .env bound RAM and tune compression live',
      () async {
        for (var i = 1; i <= 4; i++) {
          File('${tmpDir.path}/app/r$i.quds').writeAsStringSync('''
use quds:web as web

onGet(req: Object, res: Object):
    return map:
        "route": $i
''');
        }
        File('${tmpDir.path}/app/sess.quds').writeAsStringSync('''
use quds:web as web

onGet(req: Object, res: Object):
    web.setSession("seen", "yes")
    return map:
        "ok": true
''');
        File('${tmpDir.path}/.env').writeAsStringSync('''
QUDS_MAX_CACHE_ENTRIES=2
QUDS_MAX_SESSIONS=3
QUDS_GZIP=true
QUDS_GZIP_MIN_BYTES=100000
''');

        final server = QudsHttpServer(
          rootDir: tmpDir.path,
          workers: 1,
        );
        await server.start(host: '127.0.0.1', port: 0);
        final base = server.uri.toString();

        try {
          // Compile 4 distinct routes; bytecode cache must stay <= 2.
          for (var i = 1; i <= 4; i++) {
            final r = await _rawRequest('GET', '$base/r$i');
            expect(r.status, 200);
          }
          expect(server.engine.cachedArtifacts, lessThanOrEqualTo(2));

          // Create 6 distinct sessions; session store must stay <= 3 (LRU evicted).
          for (var i = 0; i < 6; i++) {
            final r = await _rawRequest('GET', '$base/sess');
            expect(r.status, 200);
          }
          expect(server.engine.activeSessions, lessThanOrEqualTo(3));

          // Gzip threshold is 100,000 bytes -> ~4KB index page is NOT gzipped.
          final noGz = await _rawRequest(
            'GET',
            '$base/',
            headers: {'accept-encoding': 'gzip'},
          );
          expect(noGz.status, 200);
          expect(noGz.headers.value('content-encoding'), isNull);

          // Hot-swap QUDS_GZIP_MIN_BYTES down to 256 -> now gzipped!
          File('${tmpDir.path}/.env').writeAsStringSync('''
QUDS_MAX_CACHE_ENTRIES=2
QUDS_MAX_SESSIONS=3
QUDS_GZIP=true
QUDS_GZIP_MIN_BYTES=256
''');
          final withGz = await _rawRequest(
            'GET',
            '$base/',
            headers: {'accept-encoding': 'gzip'},
          );
          expect(withGz.status, 200);
          expect(withGz.headers.value('content-encoding'), 'gzip');
        } finally {
          await server.close(force: false);
        }
      },
    );
  });
}
