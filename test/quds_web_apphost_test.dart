import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

/// Writes a minimal runnable Quds Web project in [dir] returning [marker]
/// on `/` and `/api/ping`.
void _writeMiniQudsSite(Directory dir, {required String marker}) {
  dir.createSync(recursive: true);
  final app = Directory('${dir.path}${Platform.pathSeparator}app')
    ..createSync(recursive: true);
  final api = Directory('${app.path}${Platform.pathSeparator}api')
    ..createSync(recursive: true);

  File('${app.path}${Platform.pathSeparator}index.qhtml').writeAsStringSync(
    '<!doctype html><html><body><h1>$marker</h1></body></html>',
  );
  File('${api.path}${Platform.pathSeparator}ping.quds').writeAsStringSync('''
onGet(req: Object, res: Object):
    return map:
        "site": "$marker"
        "ok": true
''');
}

Future<({int status, String body, HttpHeaders headers})> _httpGet(
  int port,
  String path, {
  String? hostHeader,
  Map<String, String> extraHeaders = const {},
}) async {
  final client = HttpClient();
  try {
    final req = await client.getUrl(Uri.parse('http://127.0.0.1:$port$path'));
    req.followRedirects = false;
    if (hostHeader != null) {
      req.headers.set(HttpHeaders.hostHeader, hostHeader);
    }
    extraHeaders.forEach((k, v) => req.headers.set(k, v));
    final resp = await req.close();
    final body = await utf8.decodeStream(resp);
    return (status: resp.statusCode, body: body, headers: resp.headers);
  } finally {
    client.close(force: true);
  }
}

/// Controllable loopback worker handle for deterministic crash & Rapid-Fail tests.
class _CrashableWorker implements QudsSiteWorkerHandle {
  _CrashableWorker({
    required this.siteName,
    required this.server,
    required this.startedAt,
  });

  @override
  final String siteName;
  final HttpServer server;
  @override
  final DateTime startedAt;
  bool crashed = false;

  @override
  String get host => '127.0.0.1';

  @override
  int get port => server.port;

  @override
  int get workerPid => pid;

  @override
  bool get isAlive => !crashed;

  @override
  Future<double> rssMb() async => 32.0;

  Future<void> simulateCrash() async {
    crashed = true;
    await server.close(force: true);
  }

  @override
  Future<void> stop({int gracefulDrainMs = 5000}) async {
    crashed = true;
    await server.close(force: true);
  }
}

void main() {
  group('Quds Web Multi-Site AppHost, Edge Gateway, CLI & Panel', () {
    late Directory tempRoot;
    late String registryDir;
    late Directory shopDir;
    late Directory clinicDir;
    late Directory vdirFolder;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('quds_apphost_test_');
      registryDir = '${tempRoot.path}${Platform.pathSeparator}registry';
      shopDir = Directory('${tempRoot.path}${Platform.pathSeparator}shop');
      clinicDir = Directory('${tempRoot.path}${Platform.pathSeparator}clinic');
      vdirFolder =
          Directory('${tempRoot.path}${Platform.pathSeparator}shared_downloads')
            ..createSync(recursive: true);

      _writeMiniQudsSite(shopDir, marker: 'SHOP_SITE');
      _writeMiniQudsSite(clinicDir, marker: 'CLINIC_SITE');
      File('${vdirFolder.path}${Platform.pathSeparator}guide.txt')
          .writeAsStringSync('Quds Virtual Directory File Content');
      File('${tempRoot.path}${Platform.pathSeparator}secret.txt')
          .writeAsStringSync('TOP_SECRET_DO_NOT_LEAK');
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('QudsHostCatalog persists pools, sites, bindings, CIDR & rules', () {
      final catalog = QudsHostCatalog(registryDir: registryDir);

      // Built-in DefaultAppPool is always present and cannot be removed.
      expect(
          catalog.listPools().map((p) => p.name), contains('DefaultAppPool'));
      expect(() => catalog.removePool('DefaultAppPool'), throwsStateError);

      catalog.upsertPool(
        const QudsAppPoolConfig(
          name: 'ShopPool',
          workers: 2,
          maxMemoryMb: 4096,
          rapidFailMaxCrashes: 3,
          rapidFailWindowSeconds: 120,
        ),
      );

      catalog.upsertSite(
        QudsSiteDefinition(
          name: 'shop',
          rootDir: shopDir.path,
          pool: 'ShopPool',
          bindings: [
            QudsSiteBinding.parse('shop.local:8080'),
            QudsSiteBinding.parse('*.shop.local:8080'),
          ],
        ),
      );

      // Cannot delete a pool still referenced by a site.
      expect(() => catalog.removePool('ShopPool'), throwsStateError);

      // Reload from disk via a fresh catalog instance.
      final reloaded = QudsHostCatalog(registryDir: registryDir);
      final shop = reloaded.getSite('shop');
      expect(shop, isNotNull);
      expect(shop!.pool, equals('ShopPool'));
      expect(shop.bindings.length, equals(2));

      // Exact > wildcard host resolution.
      expect(
        reloaded
            .resolveSiteForRequest(
                incomingHost: 'shop.local', protocol: 'http', port: 8080)
            ?.name,
        equals('shop'),
      );
      expect(
        reloaded
            .resolveSiteForRequest(
                incomingHost: 'api.shop.local', protocol: 'http', port: 8080)
            ?.name,
        equals('shop'),
      );

      // IP / CIDR evaluation.
      expect(
        QudsSiteIpFilter.isAllowed(
          clientIp: '10.20.30.40',
          allow: const ['10.0.0.0/8'],
          deny: const ['10.20.30.40'],
        ),
        isFalse,
      );
      expect(
        QudsSiteIpFilter.isAllowed(
          clientIp: '10.20.30.41',
          allow: const ['10.0.0.0/8'],
          deny: const ['10.20.30.40'],
        ),
        isTrue,
      );
    });

    test(
      'QudsEdgeGateway multi-site routing, VDirs, Rewrites, Headers, IP Deny & Zero-Downtime Recycle',
      () async {
        final catalog = QudsHostCatalog(registryDir: registryDir);
        catalog.upsertPool(
          const QudsAppPoolConfig(
            name: 'ShopPool',
            workers: 1,
            gracefulDrainMs: 300,
          ),
        );
        catalog.upsertSite(
          QudsSiteDefinition(
            name: 'shop',
            rootDir: shopDir.path,
            pool: 'ShopPool',
            bindings: [
              QudsSiteBinding.parse('shop.local:80'),
              QudsSiteBinding.parse('*.shop.local:80'),
            ],
            virtualDirs: [
              QudsVirtualDir(
                urlPrefix: '/downloads',
                physicalPath: vdirFolder.path,
                directoryBrowsing: true,
              ),
            ],
            rewriteRules: const [
              QudsRewriteRule(
                name: 'legacy-item',
                pattern: r'^/legacy/([0-9]+)$',
                target: '/items/\$1',
                type: QudsRewriteType.redirect301,
              ),
              QudsRewriteRule(
                name: 'alias-ping',
                pattern: r'^/v1/ping$',
                target: '/api/ping',
                type: QudsRewriteType.rewrite,
              ),
            ],
            customHeaders: const {'X-Quds-Edge': 'Quds-Gateway'},
            removeHeaders: const ['x-powered-by'],
          ),
        );
        catalog.upsertSite(
          QudsSiteDefinition(
            name: 'clinic',
            rootDir: clinicDir.path,
            pool: 'DefaultAppPool',
            bindings: [QudsSiteBinding.parse('clinic.local:80')],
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

        final port = gw.boundHttpPort;

        // 1. Multi-site Host routing on the SAME port.
        final shopResp = await _httpGet(port, '/', hostHeader: 'shop.local');
        expect(shopResp.status, equals(200));
        expect(shopResp.body, contains('SHOP_SITE'));
        expect(shopResp.headers.value('x-quds-edge'), equals('Quds-Gateway'));

        final wildcardResp =
            await _httpGet(port, '/', hostHeader: 'cdn.shop.local');
        expect(wildcardResp.status, equals(200));
        expect(wildcardResp.body, contains('SHOP_SITE'));

        final clinicResp =
            await _httpGet(port, '/', hostHeader: 'clinic.local');
        expect(clinicResp.status, equals(200));
        expect(clinicResp.body, contains('CLINIC_SITE'));

        final unknownResp =
            await _httpGet(port, '/', hostHeader: 'unknown.local');
        expect(unknownResp.status, equals(404));

        // 2. URL Redirect (301 with capture group) & Internal Rewrite.
        final redir =
            await _httpGet(port, '/legacy/42', hostHeader: 'shop.local');
        expect(redir.status, equals(301));
        expect(redir.headers.value('location'), equals('/items/42'));

        final rewritten =
            await _httpGet(port, '/v1/ping', hostHeader: 'shop.local');
        expect(rewritten.status, equals(200));
        final pingJson = jsonDecode(rewritten.body) as Map;
        expect(pingJson['site'], equals('SHOP_SITE'));
        expect(pingJson['ok'], isTrue);

        // 3. Virtual Directory serving + ETag 304 + path traversal block.
        final vdirResp = await _httpGet(
          port,
          '/downloads/guide.txt',
          hostHeader: 'shop.local',
        );
        expect(vdirResp.status, equals(200));
        expect(vdirResp.body, equals('Quds Virtual Directory File Content'));
        final etag = vdirResp.headers.value(HttpHeaders.etagHeader);
        expect(etag, isNotNull);

        final vdir304 = await _httpGet(
          port,
          '/downloads/guide.txt',
          hostHeader: 'shop.local',
          extraHeaders: {HttpHeaders.ifNoneMatchHeader: etag!},
        );
        expect(vdir304.status, equals(304));

        final traversal = await _httpGet(
          port,
          '/downloads/%2e%2e/secret.txt',
          hostHeader: 'shop.local',
        );
        expect(traversal.status, anyOf(equals(403), equals(404)));
        expect(traversal.body, isNot(contains('TOP_SECRET')));

        // 4. Force HTTPS 301 Redirect.
        catalog.updateSite('clinic', (s) => s.copyWith(forceHttps: true));
        final httpsRedir = await _httpGet(port, '/appointments?day=mon',
            hostHeader: 'clinic.local');
        expect(httpsRedir.status, equals(301));
        expect(
          httpsRedir.headers.value('location'),
          equals('https://clinic.local/appointments?day=mon'),
        );
        catalog.updateSite('clinic', (s) => s.copyWith(forceHttps: false));

        // 5. IP Deny -> 403 Forbidden.
        catalog.addIpRule('clinic', cidrOrIp: '127.0.0.1', allow: false);
        final denied = await _httpGet(port, '/', hostHeader: 'clinic.local');
        expect(denied.status, equals(403));
        catalog.removeIpRule('clinic', cidrOrIp: '127.0.0.1', allow: false);

        // 6. Zero-Downtime Rolling Recycle via IPC QudsGatewayClient.
        final client = QudsGatewayClient(registryDir: registryDir);
        final beforeStatus = await client.status();
        expect(beforeStatus?['running'], isTrue);
        final beforeSites = (beforeStatus!['sites'] as List)
            .cast<Map>()
            .firstWhere((s) => s['name'] == 'shop');
        final oldPort = beforeSites['upstreamPort'] as int;
        expect(oldPort, greaterThan(0));

        final recycleRes = await client.recyclePool('ShopPool');
        expect(recycleRes?['ok'], isTrue);
        expect(recycleRes?['recycled'], contains('shop'));

        final afterStatus = await client.status();
        final afterSites = (afterStatus!['sites'] as List)
            .cast<Map>()
            .firstWhere((s) => s['name'] == 'shop');
        expect(afterSites['upstreamPort'], isNot(equals(oldPort)));
        expect(afterSites['totalRecycles'], equals(1));

        // Site remains 100% live immediately after zero-downtime recycle!
        final postRecycle = await _httpGet(port, '/', hostHeader: 'shop.local');
        expect(postRecycle.status, equals(200));
        expect(postRecycle.body, contains('SHOP_SITE'));
      },
    );

    test(
        'App Pool Watchdog auto-restarts once and trips Rapid-Fail Protection (503)',
        () async {
      final catalog = QudsHostCatalog(registryDir: registryDir);
      catalog.upsertPool(
        const QudsAppPoolConfig(
          name: 'FragilePool',
          rapidFailMaxCrashes: 2,
          rapidFailWindowSeconds: 300,
          autoRestart: true,
        ),
      );
      catalog.upsertSite(
        QudsSiteDefinition(
          name: 'fragile',
          rootDir: shopDir.path,
          pool: 'FragilePool',
          bindings: [QudsSiteBinding.parse('fragile.local:80')],
        ),
      );

      final spawned = <_CrashableWorker>[];
      final gw = QudsEdgeGateway(
        catalog: catalog,
        httpHost: '127.0.0.1',
        httpPort: 0,
        watchdogInterval: Duration.zero,
        workerLauncher: ({required site, required pool, required port}) async {
          final srv = await HttpServer.bind('127.0.0.1', 0);
          srv.listen((req) async {
            req.response.statusCode = 200;
            req.response.write('OK:${srv.port}');
            await req.response.close();
          });
          final w = _CrashableWorker(
            siteName: site.name,
            server: srv,
            startedAt: DateTime.now().toUtc(),
          );
          spawned.add(w);
          return w;
        },
      );
      await gw.start();
      addTearDown(() => gw.close(force: true));

      expect(spawned.length, equals(1));
      final ok1 =
          await _httpGet(gw.boundHttpPort, '/', hostHeader: 'fragile.local');
      expect(ok1.status, equals(200));

      // 1st crash -> Watchdog auto-restarts seamlessly.
      await spawned.last.simulateCrash();
      await gw.runWatchdogTick();
      expect(spawned.length, equals(2));
      final ok2 =
          await _httpGet(gw.boundHttpPort, '/', hostHeader: 'fragile.local');
      expect(ok2.status, equals(200));

      // 2nd crash within window -> Rapid-Fail Protection trips site to `failed` (503).
      await spawned.last.simulateCrash();
      await gw.runWatchdogTick();
      expect(spawned.length, equals(2)); // Did NOT spin-restart.

      final failedResp =
          await _httpGet(gw.boundHttpPort, '/', hostHeader: 'fragile.local');
      expect(failedResp.status, equals(503));
      expect(failedResp.body, contains('Rapid-Fail'));
      expect(catalog.getSite('fragile')?.state, equals(QudsSiteState.failed));
    });

    test(
        'Headless CLI (`site`, `pool`, `service`) & OS/web.config exporters work with zero GUI',
        () async {
      final out = StringBuffer();
      final err = StringBuffer();

      Future<int> cli(String sub, List<String> args) async {
        out.clear();
        err.clear();
        return runQudsWebHostCli(
          sub,
          args,
          registryDir: registryDir,
          out: out,
          err: err,
        );
      }

      expect(
        await cli('pool', [
          'add',
          'ApiPool',
          '--workers',
          '4',
          '--max-memory-mb',
          '768',
          '--rapid-fail',
          '3:180',
        ]),
        equals(0),
      );
      expect(await cli('pool', ['list', '--json']), equals(0));
      final poolsJson = jsonDecode(out.toString()) as Map;
      expect(
        (poolsJson['pools'] as List).map((e) => (e as Map)['name']),
        containsAll(['DefaultAppPool', 'ApiPool']),
      );

      expect(
        await cli('site', [
          'add',
          'portal',
          '--root',
          shopDir.path,
          '--host',
          'portal.example.com:80',
          '--pool',
          'ApiPool',
        ]),
        equals(0),
      );
      expect(
        await cli('site', ['bind', 'portal', 'https://portal.example.com:443']),
        equals(0),
      );
      expect(
        await cli('site',
            ['vdir', 'add', 'portal', '/files', vdirFolder.path, '--browse']),
        equals(0),
      );
      expect(
        await cli('site', [
          'rewrite',
          'add',
          'portal',
          'old-blog',
          r'^/blog/(.*)$',
          r'/articles/$1',
          '--type',
          'redirect301',
        ]),
        equals(0),
      );
      expect(
        await cli(
            'site', ['header', 'set', 'portal', 'X-Frame-Options', 'DENY']),
        equals(0),
      );
      expect(
        await cli('site', ['ip', 'deny', 'portal', '198.51.100.0/24']),
        equals(0),
      );
      expect(await cli('site', ['info', 'portal', '--json']), equals(0));
      final infoJson = jsonDecode(out.toString()) as Map;
      expect(infoJson['pool'], equals('ApiPool'));
      expect((infoJson['bindings'] as List).length, equals(2));
      expect((infoJson['virtualDirs'] as List).length, equals(1));
      expect((infoJson['rewriteRules'] as List).length, equals(1));
      expect((infoJson['customHeaders'] as Map)['X-Frame-Options'],
          equals('DENY'));
      expect(infoJson['ipDeny'], contains('198.51.100.0/24'));

      // Service & XML web.config exporters.
      expect(
        await cli('service',
            ['generate', '--target', 'systemd', '--http-port', '80']),
        equals(0),
      );
      expect(out.toString(), contains('[Unit]'));
      expect(out.toString(), contains('web gateway start --http-port 80'));

      expect(
        await cli('service', ['generate', '--target', 'windows']),
        equals(0),
      );
      expect(out.toString(), contains('Register-ScheduledTask'));

      expect(
        await cli('service', ['generate', '--target', 'launchd']),
        equals(0),
      );
      expect(out.toString(), contains('<key>KeepAlive</key>'));

      expect(
        await cli('service',
            ['web-config', shopDir.path, '--mode', 'managed-process']),
        equals(0),
      );
      expect(out.toString(), contains('httpPlatformHandler'));
      expect(out.toString(), contains('%HTTP_PLATFORM_PORT%'));

      expect(
        await cli('service', [
          'web-config',
          shopDir.path,
          '--mode',
          'reverse-proxy',
          '--upstream-port',
          '8080',
        ]),
        equals(0),
      );
      expect(out.toString(), contains('http://127.0.0.1:8080/{R:1}'));
    });

    test(
        'QudsPanelServer /api/host/* REST API integrates with QudsHostCatalog & QudsEdgeGateway',
        () async {
      final registry = QudsWebServerRegistry(registryDir: registryDir);
      final store = QudsPanelStore(
        dataDir: '${tempRoot.path}${Platform.pathSeparator}panel_data',
        allowedSiteRoots: [tempRoot.path],
      );
      store.ensureBootstrapAdmin(
          username: 'admin', password: 'StrongPassword123!');

      // Pair an Ed25519 admin device (same auth mechanism used by Quds Control).
      final challenge = store.createPairingChallenge(
        role: QudsPanelRole.admin,
        createdBy: 'admin',
      );
      final kp = generateEd25519KeyPair();
      final device = store.claimPairing(
        code: challenge.code,
        deviceName: 'Test-Control-App',
        publicKeyBase64Url: kp.publicKeyBase64Url,
        ip: '127.0.0.1',
      )!;

      final panel = QudsPanelServer(
        store: store,
        registry: registry,
        host: '127.0.0.1',
        port: 0,
      );
      await panel.start();
      addTearDown(() => panel.close(force: true));

      final gw = QudsEdgeGateway(
        catalog: QudsHostCatalog(registryDir: registryDir),
        registry: registry,
        httpHost: '127.0.0.1',
        httpPort: 0,
        inProcessWorkers: true,
        watchdogInterval: Duration.zero,
      );
      await gw.start();
      addTearDown(() => gw.close(force: true));

      Future<({int status, Map<String, Object?> body})> signedCall(
        String method,
        String path, [
        Object? jsonBody,
      ]) async {
        final bytes =
            jsonBody != null ? utf8.encode(jsonEncode(jsonBody)) : <int>[];
        final headers = signDeviceRequestHeaders(
          deviceId: device.id,
          seed: kp.seed,
          method: method,
          pathAndQuery: path,
          bodyBytes: bytes,
        );
        final client = HttpClient();
        try {
          final req = await client.openUrl(
            method,
            Uri.parse('http://127.0.0.1:${panel.boundPort}$path'),
          );
          headers.forEach((k, v) => req.headers.set(k, v));
          if (jsonBody != null) {
            req.headers.contentType = ContentType.json;
            req.add(bytes);
          }
          final resp = await req.close();
          final txt = await utf8.decodeStream(resp);
          return (
            status: resp.statusCode,
            body: (jsonDecode(txt) as Map).cast<String, Object?>(),
          );
        } finally {
          client.close(force: true);
        }
      }

      // Create pool via REST API.
      final poolRes = await signedCall('POST', '/api/host/pools', {
        'name': 'ControlPool',
        'workers': 2,
        'maxMemoryMb': 4096,
      });
      expect(poolRes.status, equals(200));
      expect(poolRes.body['ok'], isTrue);

      // Register site via REST API (auto-reloads live gateway!).
      final siteRes = await signedCall('POST', '/api/host/sites', {
        'name': 'shop_api',
        'rootDir': shopDir.path,
        'pool': 'ControlPool',
        'bindings': [
          {'protocol': 'http', 'host': 'shop-api.local', 'port': 80},
        ],
        'autoStart': true,
        'enabled': true,
      });
      expect(siteRes.status, equals(200));

      // Verify live gateway immediately routes to the newly registered site!
      var liveHit = await _httpGet(
        gw.boundHttpPort,
        '/',
        hostHeader: 'shop-api.local',
      );
      for (var attempt = 0;
          attempt < 60 && (liveHit.status == 503 || liveHit.status == 502);
          attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        liveHit = await _httpGet(
          gw.boundHttpPort,
          '/',
          hostHeader: 'shop-api.local',
        );
      }
      expect(liveHit.status, equals(200), reason: 'body: ${liveHit.body}');
      expect(liveHit.body, contains('SHOP_SITE'));

      // Recycle site via Panel REST API.
      final recycleRes =
          await signedCall('POST', '/api/host/sites/shop_api/recycle');
      expect(recycleRes.status, equals(200));
      expect(recycleRes.body['ok'], isTrue);

      // Fetch gateway + sites + web.config export via Panel REST API.
      final gwRes = await signedCall('GET', '/api/host/gateway');
      expect(gwRes.status, equals(200));
      expect((gwRes.body['gateway'] as Map)['running'], isTrue);

      final exportRes = await signedCall(
        'GET',
        '/api/host/export-service?target=web-config-process',
      );
      expect(exportRes.status, equals(200));
      expect(exportRes.body['filename'], equals('web.config'));
      expect('${exportRes.body['content']}', contains('httpPlatformHandler'));
    });
  });
}
