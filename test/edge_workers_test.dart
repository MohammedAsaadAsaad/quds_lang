import 'dart:convert';
import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/web_server.dart';
import 'package:test/test.dart';

void main() {
  group('Milestone 2 — Quds Edge Workers (Multi-Tenant Serverless on qweb)',
      () {
    test(
        'Multi-tenant KV isolation, env secrets, signed .qbc deploy, and live HTTP dispatch',
        () async {
      final keys = generateEd25519KeyPair();
      final runtime = QudsEdgeWorkerRuntime(
        trustedDeployPublicKey: keys.publicKey,
      );
      final server = QudsEdgeWorkerServer(
        runtime: runtime,
        adminToken: 'edge-secret',
      );
      final uri = await server.start(port: 0);
      final http = HttpClient();

      try {
        // Deploy Tenant A from source.
        runtime.deploySource(
          name: 'tenant-a',
          tenantId: 'org-alpha',
          env: {'API_TIER': 'pro'},
          source: '''
handle(req: Map) -> Map:
  hits = kv.incr("hits")
  name = req["query"]["name"] ?? "guest"
  print("served {name} hit={hits}")
  headers = map:
    "X-Tenant": "alpha"
  body = map:
    "hello": name
    "hits": hits
    "tier": env["API_TIER"]
  return map:
    "status": 200
    "headers": headers
    "body": body
''',
        );

        // Deploy Tenant B from signed .qbc bundle!
        final bundleB = QbcBundle.compileFromSources(
          entryPoint: 'worker.quds',
          files: {
            'worker.quds': '''
handle(req: Map) -> Map:
  hits = kv.incr("hits")
  body = map:
    "tenant": "beta"
    "hits": hits
    "a_leak": kv.get("only_in_a")
  return map:
    "status": 201
    "body": body
''',
          },
        );
        final signedQbcB =
            QbcCodec.encodeBundle(bundleB, signingSeed: keys.seed);
        runtime.deployQbc(
          name: 'tenant-b',
          tenantId: 'org-beta',
          qbcBytes: signedQbcB,
        );

        // 1. Hit Tenant A twice -> hits increments to 1 then 2!
        Future<(int, Map<String, Object?>, HttpHeaders)> getJson(
            String path) async {
          final req = await http.getUrl(uri.resolve(path));
          final res = await req.close();
          final body = await utf8.decoder.bind(res).join();
          return (
            res.statusCode,
            Map<String, Object?>.from(jsonDecode(body) as Map),
            res.headers,
          );
        }

        final (s1, b1, h1) = await getJson('/w/tenant-a?name=Quds');
        expect(s1, 200);
        expect(b1['hello'], 'Quds');
        expect(b1['hits'], 1);
        expect(b1['tier'], 'pro');
        expect(h1.value('x-tenant'), 'alpha');
        expect(h1.value('x-quds-worker-version'), '1');

        final (s2, b2, _) = await getJson('/w/tenant-a?name=Edge');
        expect(s2, 200);
        expect(b2['hits'], 2);

        // 2. Hit Tenant B -> completely isolated KV (starts at hits=1, cannot see Tenant A)!
        final (sb, bb, _) = await getJson('/w/tenant-b');
        expect(sb, 201);
        expect(bb['tenant'], 'beta');
        expect(bb['hits'], 1);
        expect(bb['a_leak'], isNull);

        // 3. Control plane lists workers + captures logs & telemetry!
        final (sl, logsJson, _) = await getJson('/api/workers/tenant-a/logs');
        expect(sl, 200);
        expect((logsJson['logs'] as List).length, 2);
        expect((logsJson['telemetry'] as Map)['okRequests'], 2);
      } finally {
        http.close(force: true);
        await server.close(force: true);
      }
    });

    test(
        'Enforces CPU maxSteps quota, Token-Bucket rate limit (429), and zero-downtime atomic hot-swap under concurrency',
        () async {
      final runtime = QudsEdgeWorkerRuntime();

      // 1. Infinite loop worker is killed strictly by maxSteps without crashing runtime!
      runtime.deploySource(
        name: 'spin',
        quota: const QudsWorkerQuota(maxSteps: 1000, timeoutMs: 200),
        source: '''
handle(req: Map) -> int:
  var i = 0
  while true:
    i = i + 1
  return i
''',
      );
      final spinRes = await runtime.invoke(
        'spin',
        const QudsWorkerRequest(method: 'GET', path: '/'),
      );
      expect(spinRes.statusCode, 429);
      expect(spinRes.quotaExceeded, isTrue);
      expect(runtime.telemetryFor('spin')!.quotaViolationRequests, 1);

      // 2. Token-bucket rate limiter caps bursts cleanly with HTTP 429!
      runtime.deploySource(
        name: 'limited',
        quota: const QudsWorkerQuota(maxRequestsPerSecond: 3),
        source: 'handle(req: Map) -> String:\n  return "ok"\n',
      );
      var okCount = 0;
      var limitedCount = 0;
      for (var i = 0; i < 6; i++) {
        final r = await runtime.invoke(
          'limited',
          const QudsWorkerRequest(method: 'GET', path: '/'),
        );
        if (r.statusCode == 200) okCount++;
        if (r.rateLimited && r.statusCode == 429) limitedCount++;
      }
      expect(okCount, 3);
      expect(limitedCount, 3);

      // 3. Zero-downtime atomic hot-swap preserves tenant KV while upgrading v1 -> v2!
      runtime.deploySource(
        name: 'hotswap',
        source: '''
handle(req: Map) -> String:
  n = kv.incr("c")
  return "v1:{n}"
''',
      );
      final r1 = await runtime.invoke(
        'hotswap',
        const QudsWorkerRequest(method: 'GET', path: '/'),
      );
      expect(r1.body, 'v1:1');
      expect(r1.workerVersion, 1);

      // Hot-swap to v2 while firing concurrent invocations!
      final inflight = <Future<QudsWorkerResponse>>[
        for (var i = 0; i < 4; i++)
          runtime.invoke(
            'hotswap',
            const QudsWorkerRequest(method: 'GET', path: '/'),
          ),
      ];
      runtime.deploySource(
        name: 'hotswap',
        source: '''
handle(req: Map) -> String:
  n = kv.incr("c")
  return "v2:{n}"
''',
      );
      final after = await Future.wait([
        ...inflight,
        runtime.invoke(
          'hotswap',
          const QudsWorkerRequest(method: 'GET', path: '/'),
        ),
      ]);
      for (final r in after) {
        expect(r.statusCode, 200);
      }
      expect(after.last.workerVersion, 2);
      expect(after.last.body, startsWith('v2:'));
      expect(runtime.telemetryFor('hotswap')!.errorRequests, 0);
    });
  });
}
