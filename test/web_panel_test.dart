import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

Uint8List _hexToBytes(String hex) {
  final clean = hex.replaceAll(RegExp(r'\s+'), '');
  final out = Uint8List(clean.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String _bytesToHex(List<int> bytes) {
  const hex = '0123456789abcdef';
  final buf = StringBuffer();
  for (final b in bytes) {
    buf
      ..write(hex[b >> 4])
      ..write(hex[b & 0x0f]);
  }
  return buf.toString();
}

Future<({int status, HttpHeaders headers, String body, List<Cookie> cookies})>
    _httpReq(
  String method,
  Uri uri, {
  Map<String, String> headers = const {},
  List<Cookie> cookies = const [],
  Object? jsonBody,
}) async {
  final client = HttpClient();
  try {
    final req = await client.openUrl(method, uri);
    headers.forEach((k, v) => req.headers.set(k, v));
    for (final c in cookies) {
      req.cookies.add(c);
    }
    if (jsonBody != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(jsonBody));
    }
    final res = await req.close();
    final body = await utf8.decoder.bind(res).join();
    return (
      status: res.statusCode,
      headers: res.headers,
      body: body,
      cookies: res.cookies,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('Panel Crypto Primitives', () {
    test('PBKDF2-HMAC-SHA256 hash & constant-time verify', () {
      final hash =
          hashPanelPassword('CorrectHorseBattery99!', iterations: 2000);
      expect(hash, startsWith(r'qpanel$pbkdf2-sha256$2000$'));
      expect(verifyPanelPassword('CorrectHorseBattery99!', hash), isTrue);
      expect(verifyPanelPassword('WrongPassword!', hash), isFalse);
      expect(verifyPanelPassword('', hash), isFalse);
    });

    test('Base32 & RFC 6238 TOTP 2FA with anti-replay step', () {
      // RFC 6238 / RFC 4226 standard ASCII secret "12345678901234567890"
      final secret = base32Encode(utf8.encode('12345678901234567890'));
      expect(secret, 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ');
      expect(utf8.decode(base32Decode(secret)), '12345678901234567890');
      // RFC 4226 Appendix D test vectors for SHA-1 HOTP
      expect(computeHotp(secret, 0), '755224');
      expect(computeHotp(secret, 1), '287082');

      final t = DateTime.utc(2026, 11, 29, 12, 0, 15);
      final code = computeTotp(secret, timestamp: t);
      final step = verifyTotp(secret, code, timestamp: t);
      expect(step, isNotNull);
      // Replaying the exact same step must be rejected.
      expect(
        verifyTotp(secret, code, timestamp: t, lastAcceptedStep: step),
        isNull,
      );
      expect(
        totpProvisioningUri(username: 'admin', secretBase32: secret),
        contains('otpauth://totp/'),
      );
    });

    test('RFC 8032 Ed25519 test vectors + tamper rejection', () {
      // RFC 8032 Section 7.1 — Test 1 (empty message)
      final seed1 = _hexToBytes(
        '9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60',
      );
      final expectedPub1 =
          'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a';
      final expectedSig1 =
          'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
          '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b';

      final pub1 = ed25519PublicKeyFromSeed(seed1);
      expect(_bytesToHex(pub1), expectedPub1);
      final sig1 = ed25519Sign(seed1, const []);
      expect(_bytesToHex(sig1), expectedSig1);
      expect(ed25519Verify(pub1, const [], sig1), isTrue);
      // Tampered message must fail
      expect(ed25519Verify(pub1, [0x00], sig1), isFalse);
      // Tampered signature must fail
      final badSig = Uint8List.fromList(sig1)..[0] ^= 0x01;
      expect(ed25519Verify(pub1, const [], badSig), isFalse);

      // RFC 8032 Section 7.1 — Test 2 (1-byte message 0x72)
      final seed2 = _hexToBytes(
        '4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb',
      );
      final pub2 = ed25519PublicKeyFromSeed(seed2);
      expect(
        _bytesToHex(pub2),
        '3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c',
      );
      final sig2 = ed25519Sign(seed2, const [0x72]);
      expect(
        _bytesToHex(sig2),
        '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da'
        '085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00',
      );
      expect(ed25519Verify(pub2, const [0x72], sig2), isTrue);
    });

    test('IP allowlist exact + IPv4 CIDR matching', () {
      final list =
          QudsIpAllowlist(['127.0.0.1', '10.20.0.0/16', '100.64.0.0/10']);
      expect(list.allows('127.0.0.1'), isTrue);
      expect(list.allows('::ffff:127.0.0.1'), isTrue);
      expect(list.allows('10.20.5.99'), isTrue);
      expect(list.allows('100.100.1.2'), isTrue);
      expect(list.allows('192.168.1.5'), isFalse);
      expect(list.allows('10.21.0.1'), isFalse);
    });
  });

  group('QudsPanelServer Hardened Control Plane Integration', () {
    late Directory tempRoot;
    late Directory panelDataDir;
    late Directory registryDir;
    late Directory siteDir;
    late Directory outsideDir;
    late File siteLogFile;
    late QudsHttpServer liveSite;
    late QudsServerControlChannel controlChannel;
    late QudsWebServerRegistry registry;
    late QudsPanelStore store;
    late QudsPanelServer panel;

    setUp(() async {
      tempRoot = Directory.systemTemp.createTempSync('quds_panel_test_');
      panelDataDir = Directory('${tempRoot.path}/panel_data')..createSync();
      registryDir = Directory('${tempRoot.path}/registry')..createSync();
      siteDir = Directory('${tempRoot.path}/sites/demo')
        ..createSync(recursive: true);
      outsideDir = Directory('${tempRoot.path}/outside')..createSync();

      File('${siteDir.path}/index.qhtml').writeAsStringSync(
        '<h1>Hello from Quds Managed Site</h1>',
      );
      File('${siteDir.path}/.env').writeAsStringSync('''
QUDS_WEB_MAX_MEMORY_MB=512
APP_SECRET=super_secret_do_not_leak_123
DB_PASSWORD=top_secret_db_pass
''');
      siteLogFile = File('${tempRoot.path}/demo_site.log')
        ..writeAsStringSync('[INFO] Demo site started\n[200] GET /\n');

      registry = QudsWebServerRegistry(registryDir: registryDir.path);
      liveSite = QudsHttpServer(
        rootDir: siteDir.path,
        host: '127.0.0.1',
        port: 0,
      );
      await liveSite.start();
      controlChannel = QudsServerControlChannel(
        server: liveSite,
        registry: registry,
        logFile: siteLogFile.path,
      );
      await controlChannel.start();

      store = QudsPanelStore(
        dataDir: panelDataDir.path,
        allowedSiteRoots: ['${tempRoot.path}/sites'],
        pbkdf2Iterations: 1500, // Fast for unit test; prod defaults to 120,000
      );
      store.ensureBootstrapAdmin(
        username: 'admin',
        password: 'AdminStrongPassword!2026',
      );
      store.createUser(
        username: 'viewer1',
        password: 'ViewerStrongPassword!2026',
        role: QudsPanelRole.viewer,
      );
      store.createUser(
        username: 'ops1',
        password: 'OperatorStrongPassword!2026',
        role: QudsPanelRole.operator,
      );

      panel = QudsPanelServer(
        store: store,
        registry: registry,
        host: '127.0.0.1',
        port: 0,
      );
      await panel.start();
    });

    tearDown(() async {
      await panel.close(force: true);
      await controlChannel.close();
      await liveSite.close(force: true);
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('refuses non-loopback binding without TLS or --behind-tls-proxy',
        () async {
      final unsafePanel = QudsPanelServer(
        store: store,
        registry: registry,
        host: '0.0.0.0',
        port: 0,
      );
      await expectLater(unsafePanel.start(), throwsStateError);
    });

    test('serves strict-CSP embedded dashboard & blocks unauthenticated API',
        () async {
      final home = await _httpReq('GET', panel.uri.resolve('/'));
      expect(home.status, 200);
      expect(home.body, contains('Quds Web Panel'));
      expect(
        home.headers.value('content-security-policy'),
        contains("script-src 'self'"),
      );
      expect(home.headers.value('x-frame-options'), 'DENY');
      expect(home.headers.value('x-content-type-options'), 'nosniff');

      final js = await _httpReq('GET', panel.uri.resolve('/assets/app.js'));
      expect(js.status, 200);

      final health = await _httpReq('GET', panel.uri.resolve('/api/health'));
      expect(health.status, 200);
      expect(jsonDecode(health.body)['service'], 'quds-web-panel');

      final unauth = await _httpReq('GET', panel.uri.resolve('/api/servers'));
      expect(unauth.status, 401);
      expect(unauth.headers.value('cache-control'), 'no-store');
    });

    test('brute-force lockout triggers 429 after 5 failed logins', () async {
      for (var i = 0; i < 5; i++) {
        final r = await _httpReq(
          'POST',
          panel.uri.resolve('/api/auth/login'),
          jsonBody: {'username': 'admin', 'password': 'wrong-password-$i'},
        );
        expect(r.status, 401);
      }
      final locked = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {'username': 'admin', 'password': 'AdminStrongPassword!2026'},
      );
      expect(locked.status, 429);
      expect(locked.headers.value('retry-after'), isNotNull);
    });

    test(
        'web login + CSRF + 2FA TOTP + IPC isolation + .env write-only secrets + SSE',
        () async {
      // 1. Login as admin
      final login = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {
          'username': 'admin',
          'password': 'AdminStrongPassword!2026',
        },
      );
      expect(login.status, 200);
      final loginJson = jsonDecode(login.body) as Map<String, Object?>;
      final csrf = loginJson['csrfToken'] as String;
      final cookies = login.cookies;
      expect(
          cookies.any((c) => c.name == 'quds_panel_sid' && c.httpOnly), isTrue);

      // 2. CSRF protection blocks mutating POST without X-Quds-CSRF
      final noCsrf = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/${liveSite.port}/bump-cache'),
        cookies: cookies,
        jsonBody: {'version': 'v99'},
      );
      expect(noCsrf.status, 403);

      // 3. List servers verifies IPC controlToken is NEVER leaked
      final serversRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers'),
        cookies: cookies,
      );
      expect(serversRes.status, 200);
      expect(serversRes.body, isNot(contains('controlToken')));
      expect(serversRes.body, isNot(contains('controlPort')));
      final servers = (jsonDecode(serversRes.body)['servers'] as List);
      expect(servers.length, 1);
      expect((servers.first as Map)['port'], liveSite.port);

      // 4. Live bump-cache with valid CSRF succeeds over IPC
      final bump = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/${liveSite.port}/bump-cache'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'version': 'v42'},
      );
      expect(bump.status, 200);
      expect(jsonDecode(bump.body)['cacheVersion'], 'v42');

      // 5. Path traversal guard blocks starting outside allowedSiteRoots
      final escape = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/start'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'rootDir': outsideDir.path, 'port': 18999},
      );
      expect(escape.status, 403);

      // 6. Live .env editor masks secrets (write-only) & blocks CR/LF injection
      final envGet = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers/${liveSite.port}/env'),
        cookies: cookies,
      );
      expect(envGet.status, 200);
      expect(envGet.body, isNot(contains('super_secret_do_not_leak_123')));
      expect(envGet.body, isNot(contains('top_secret_db_pass')));
      expect(envGet.body, contains(QudsPanelStore.maskedSecretSentinel));
      expect(envGet.body, contains('512'));

      // Reject newline injection
      final badEnv = await _httpReq(
        'PUT',
        panel.uri.resolve('/api/servers/${liveSite.port}/env'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'updates': {'QUDS_WEB_MAX_MEMORY_MB': '256\nEVIL=1'},
        },
      );
      expect(badEnv.status, 400);

      // Valid update preserves masked secrets untouched
      final putEnv = await _httpReq(
        'PUT',
        panel.uri.resolve('/api/servers/${liveSite.port}/env'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'updates': {
            'QUDS_WEB_MAX_MEMORY_MB': '768',
            'APP_SECRET': QudsPanelStore.maskedSecretSentinel,
          },
        },
      );
      expect(putEnv.status, 200);
      final rawEnvOnDisk = File('${siteDir.path}/.env').readAsStringSync();
      expect(rawEnvOnDisk, contains('QUDS_WEB_MAX_MEMORY_MB=768'));
      expect(rawEnvOnDisk, contains('APP_SECRET=super_secret_do_not_leak_123'));

      // 7. Enable TOTP 2FA & verify second login requires TOTP
      final totpSetup = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/totp/setup'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {},
      );
      expect(totpSetup.status, 200);
      final secret = jsonDecode(totpSetup.body)['secret'] as String;
      final code = computeTotp(secret);
      final totpEnable = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/totp/enable'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'code': code},
      );
      expect(totpEnable.status, 200);

      final loginStep1 = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {
          'username': 'admin',
          'password': 'AdminStrongPassword!2026',
        },
      );
      expect(loginStep1.status, 200);
      expect(jsonDecode(loginStep1.body)['requiresTotp'], isTrue);

      // 8. SSE live telemetry stream delivers immediate snapshot
      final sseClient = HttpClient();
      try {
        final sseReq = await sseClient.getUrl(
          panel.uri.resolve('/api/events/stream'),
        );
        for (final c in cookies) {
          sseReq.cookies.add(c);
        }
        final sseRes = await sseReq.close();
        expect(sseRes.statusCode, 200);
        expect(
          sseRes.headers.value(HttpHeaders.contentTypeHeader),
          contains('text/event-stream'),
        );
        final firstLine = await utf8.decoder
            .bind(sseRes)
            .transform(const LineSplitter())
            .firstWhere((l) => l.startsWith('data: '))
            .timeout(const Duration(seconds: 4));
        final payload =
            jsonDecode(firstLine.substring(6)) as Map<String, Object?>;
        expect((payload['servers'] as List).length, 1);
      } finally {
        sseClient.close(force: true);
      }

      // 9. SSE live log stream delivers initial tail
      final logClient = HttpClient();
      try {
        final logReq = await logClient.getUrl(
          panel.uri.resolve('/api/servers/${liveSite.port}/logs/stream'),
        );
        for (final c in cookies) {
          logReq.cookies.add(c);
        }
        final logRes = await logReq.close();
        expect(logRes.statusCode, 200);
        final line = await utf8.decoder
            .bind(logRes)
            .transform(const LineSplitter())
            .firstWhere((l) => l.contains('Demo site started'))
            .timeout(const Duration(seconds: 4));
        expect(line, contains('Demo site started'));
      } finally {
        logClient.close(force: true);
      }

      // 10. Audit log recorded actions without leaking secrets
      final auditRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/audit'),
        cookies: cookies,
      );
      expect(auditRes.status, 200);
      expect(auditRes.body, contains('env_updated'));
      expect(auditRes.body, contains('cache_bumped'));
      expect(auditRes.body, isNot(contains('super_secret_do_not_leak_123')));
      expect(auditRes.body, isNot(contains('AdminStrongPassword!2026')));

      // 11. Panic revoke invalidates active sessions immediately
      final revoke = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/revoke-all'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {},
      );
      expect(revoke.status, 200);
      final afterRevoke = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers'),
        cookies: cookies,
      );
      expect(afterRevoke.status, 401);
    });

    test('RBAC enforces viewer < operator < admin boundaries', () async {
      final vLogin = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {
          'username': 'viewer1',
          'password': 'ViewerStrongPassword!2026'
        },
      );
      expect(vLogin.status, 200);
      final vCsrf = jsonDecode(vLogin.body)['csrfToken'] as String;
      final vCookies = vLogin.cookies;

      // Viewer CAN read overview & templates
      expect(
        (await _httpReq('GET', panel.uri.resolve('/api/overview'),
                cookies: vCookies))
            .status,
        200,
      );
      expect(
        (await _httpReq(
                'GET',
                panel.uri
                    .resolve('/api/deploy/templates?target=${liveSite.port}'),
                cookies: vCookies))
            .status,
        200,
      );
      // Viewer CANNOT bump cache, read .env, or list users
      expect(
        (await _httpReq('POST',
                panel.uri.resolve('/api/servers/${liveSite.port}/bump-cache'),
                cookies: vCookies,
                headers: {'X-Quds-CSRF': vCsrf},
                jsonBody: {'version': 'v2'}))
            .status,
        403,
      );
      expect(
        (await _httpReq(
                'GET', panel.uri.resolve('/api/servers/${liveSite.port}/env'),
                cookies: vCookies))
            .status,
        403,
      );
      expect(
        (await _httpReq('GET', panel.uri.resolve('/api/users'),
                cookies: vCookies))
            .status,
        403,
      );

      // Operator CAN bump cache, CANNOT edit .env or create users
      final oLogin = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {
          'username': 'ops1',
          'password': 'OperatorStrongPassword!2026'
        },
      );
      final oCsrf = jsonDecode(oLogin.body)['csrfToken'] as String;
      final oCookies = oLogin.cookies;

      expect(
        (await _httpReq('POST',
                panel.uri.resolve('/api/servers/${liveSite.port}/bump-cache'),
                cookies: oCookies,
                headers: {'X-Quds-CSRF': oCsrf},
                jsonBody: {'version': 'v55'}))
            .status,
        200,
      );
      expect(
        (await _httpReq(
                'GET', panel.uri.resolve('/api/servers/${liveSite.port}/env'),
                cookies: oCookies))
            .status,
        403,
      );
      expect(
        (await _httpReq('GET', panel.uri.resolve('/api/users'),
                cookies: oCookies))
            .status,
        403,
      );
    });

    test(
        'Ed25519 QR device pairing, signed requests, anti-replay, and revocation',
        () async {
      // Admin creates one-time pairing code
      final login = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {'username': 'admin', 'password': 'AdminStrongPassword!2026'},
      );
      final csrf = jsonDecode(login.body)['csrfToken'] as String;
      final cookies = login.cookies;

      final createPair = await _httpReq(
        'POST',
        panel.uri.resolve('/api/pairing/create'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'role': 'operator', 'label': 'My Pixel Phone'},
      );
      expect(createPair.status, 200);
      final pairCode = jsonDecode(createPair.body)['pairingCode'] as String;

      // Flutter app generates Ed25519 keypair locally and claims pairing (no password!)
      final kp = generateEd25519KeyPair();
      final claim = await _httpReq(
        'POST',
        panel.uri.resolve('/api/pairing/claim'),
        jsonBody: {
          'code': pairCode,
          'deviceName': 'Pixel 9 Pro',
          'publicKeyBase64Url': kp.publicKeyBase64Url,
        },
      );
      expect(claim.status, 200);
      final devId = (jsonDecode(claim.body)['device'] as Map)['id'] as String;

      // Reusing single-use pairing code must fail
      final reuseClaim = await _httpReq(
        'POST',
        panel.uri.resolve('/api/pairing/claim'),
        jsonBody: {
          'code': pairCode,
          'deviceName': 'Attacker',
          'publicKeyBase64Url': generateEd25519KeyPair().publicKeyBase64Url,
        },
      );
      expect(reuseClaim.status, 401);

      // Signed GET /api/servers succeeds without cookie or CSRF!
      final signedHeaders = signDeviceRequestHeaders(
        deviceId: devId,
        seed: kp.seed,
        method: 'GET',
        pathAndQuery: '/api/servers',
      );
      final devServers = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers'),
        headers: signedHeaders,
      );
      expect(devServers.status, 200);

      // Replaying the EXACT same signed headers (same nonce) MUST be rejected!
      final replay = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers'),
        headers: signedHeaders,
      );
      expect(replay.status, 401);

      // Signed POST bump-cache succeeds (operator role)
      final bumpBodyMap = {'version': 'v77'};
      final bumpHeaders = signDeviceRequestHeaders(
        deviceId: devId,
        seed: kp.seed,
        method: 'POST',
        pathAndQuery: '/api/servers/${liveSite.port}/bump-cache',
        bodyBytes: utf8.encode(jsonEncode(bumpBodyMap)),
      );
      final devBump = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/${liveSite.port}/bump-cache'),
        headers: bumpHeaders,
        jsonBody: bumpBodyMap,
      );
      expect(devBump.status, 200);
      expect(jsonDecode(devBump.body)['cacheVersion'], 'v77');

      // Operator device is blocked by RBAC from admin-only /api/users
      final usersHeaders = signDeviceRequestHeaders(
        deviceId: devId,
        seed: kp.seed,
        method: 'GET',
        pathAndQuery: '/api/users',
      );
      final devUsers = await _httpReq(
        'GET',
        panel.uri.resolve('/api/users'),
        headers: usersHeaders,
      );
      expect(devUsers.status, 403);

      // Revoke device -> immediate rejection
      final rev = await _httpReq(
        'DELETE',
        panel.uri.resolve('/api/devices/$devId'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
      );
      expect(rev.status, 200);

      final afterRevHeaders = signDeviceRequestHeaders(
        deviceId: devId,
        seed: kp.seed,
        method: 'GET',
        pathAndQuery: '/api/servers',
      );
      final afterRev = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers'),
        headers: afterRevHeaders,
      );
      expect(afterRev.status, 401);
    });

    test(
        'remote site creation (POST /api/sites/create) enforces allowed roots, folder name safety, and overwrite guard',
        () async {
      final login = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {'username': 'admin', 'password': 'AdminStrongPassword!2026'},
      );
      final csrf = jsonDecode(login.body)['csrfToken'] as String;
      final cookies = login.cookies;

      // Reject traversal / invalid folder names
      final badName = await _httpReq(
        'POST',
        panel.uri.resolve('/api/sites/create'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'name': '../escape', 'port': 8091},
      );
      expect(badName.status, 400);

      // Reject parent outside allowedSiteRoots
      final outsideParent = await _httpReq(
        'POST',
        panel.uri.resolve('/api/sites/create'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'name': 'evil_site',
          'parentRoot': Directory.systemTemp.path,
          'port': 8092,
        },
      );
      expect(outsideParent.status, 403);

      // Create a valid new site inside allowedSiteRoots
      final created = await _httpReq(
        'POST',
        panel.uri.resolve('/api/sites/create'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'name': 'storefront',
          'appName': 'Quds Storefront',
          'mode': 'full',
          'port': 8095,
          'autoStart': false,
        },
      );
      expect(created.status, 201, reason: created.body);
      final createdJson = jsonDecode(created.body) as Map<String, Object?>;
      final rootDir = createdJson['rootDir'] as String;
      expect(File('$rootDir/quds_web.yaml').existsSync(), isTrue);
      expect(File('$rootDir/app/index.qhtml').existsSync(), isTrue);
      expect(
        File('$rootDir/quds_web.yaml').readAsStringSync(),
        contains('port: 8095'),
      );

      // Duplicate create without overwrite fails with 409 Conflict
      final dup = await _httpReq(
        'POST',
        panel.uri.resolve('/api/sites/create'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'name': 'storefront', 'port': 8095},
      );
      expect(dup.status, 409);

      // Newly created saved site is immediately browsable via its saved port!
      final filesRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers/8095/files'),
        cookies: cookies,
      );
      expect(filesRes.status, 200);
      final entries = (jsonDecode(filesRes.body)['entries'] as List)
          .cast<Map<String, Object?>>();
      expect(entries.any((e) => e['name'] == 'quds_web.yaml'), isTrue);
      expect(
          entries.any((e) => e['name'] == 'app' && e['type'] == 'dir'), isTrue);
    });

    test(
        'hardened remote file manager supports explore, stat, edit/upload, mkdir, rename, delete and blocks traversal, symlinks, secrets, and RBAC violations',
        () async {
      final adminLogin = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {'username': 'admin', 'password': 'AdminStrongPassword!2026'},
      );
      final adminCsrf = jsonDecode(adminLogin.body)['csrfToken'] as String;
      final adminCookies = adminLogin.cookies;

      // Also create a viewer Ed25519 device to verify RBAC read-only enforcement
      final viewerChallenge = store.createPairingChallenge(
        role: QudsPanelRole.viewer,
        createdBy: 'admin',
      );
      final viewerKp = generateEd25519KeyPair();
      final claimRes = await _httpReq(
        'POST',
        panel.uri.resolve('/api/pairing/claim'),
        jsonBody: {
          'code': viewerChallenge.code,
          'deviceName': 'ReadOnly Phone',
          'publicKeyBase64Url': viewerKp.publicKeyBase64Url,
        },
      );
      expect(claimRes.status, 200);
      final viewerDevId =
          (jsonDecode(claimRes.body)['device'] as Map)['id'] as String;

      // Seed extra files in live site for security tests
      File('${siteDir.path}/.env.example').writeAsStringSync('APP_NAME=Demo\n');
      File('${siteDir.path}/server.key')
          .writeAsStringSync('-----BEGIN PRIVATE KEY-----\nSECRET\n');
      Directory('${siteDir.path}/.git').createSync();
      File('${siteDir.path}/.git/config').writeAsStringSync('[core]\n');

      // Seed an outside file + symlink inside siteDir attempting jail escape
      final outsideSecret = File('${tempRoot.path}/outside_secret.txt')
        ..writeAsStringSync('TOP_SECRET_OUTSIDE');
      final escapeLink = Link('${siteDir.path}/escape_link.txt');
      escapeLink.createSync(outsideSecret.path);

      final target = '${liveSite.port}';

      // 1. Directory listing shows .env as protected and hides symlinks
      final listRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers/$target/files'),
        cookies: adminCookies,
      );
      expect(listRes.status, 200);
      final listJson = jsonDecode(listRes.body) as Map<String, Object?>;
      final entries =
          (listJson['entries'] as List).cast<Map<String, Object?>>();
      final envEntry = entries.firstWhere((e) => e['name'] == '.env');
      expect(envEntry['isProtected'], isTrue);
      expect(envEntry['isEditable'], isFalse);
      expect(entries.any((e) => e['name'] == 'escape_link.txt'), isFalse);

      // 2. Stat returns metadata, sha256, permissions, lineCount
      final statRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers/$target/files/stat?path=index.qhtml'),
        cookies: adminCookies,
      );
      expect(statRes.status, 200);
      final statObj =
          (jsonDecode(statRes.body)['stat'] as Map).cast<String, Object?>();
      expect(statObj['type'], 'file');
      expect(statObj['isEditable'], isTrue);
      expect(statObj['sha256'], isA<String>());
      expect((statObj['sha256'] as String).length, 64);
      final origSha = statObj['sha256'] as String;

      // 3. Read non-secret file & .env.example succeeds
      final readRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers/$target/files/read?path=index.qhtml'),
        cookies: adminCookies,
      );
      expect(readRes.status, 200);
      expect(jsonDecode(readRes.body)['content'],
          contains('Hello from Quds Managed Site'));

      final exampleRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers/$target/files/read?path=.env.example'),
        cookies: adminCookies,
      );
      expect(exampleRes.status, 200);

      // 4. Protected secret files (.env, server.key, .git/config) are STRICTLY blocked (403)
      for (final secretPath in ['.env', 'server.key', '.git/config']) {
        final blockedRead = await _httpReq(
          'GET',
          panel.uri.resolve(
              '/api/servers/$target/files/read?path=${Uri.encodeQueryComponent(secretPath)}'),
          cookies: adminCookies,
        );
        expect(blockedRead.status, 403, reason: 'Should block $secretPath');

        final blockedWrite = await _httpReq(
          'PUT',
          panel.uri.resolve('/api/servers/$target/files/write'),
          cookies: adminCookies,
          headers: {'X-Quds-CSRF': adminCsrf},
          jsonBody: {'path': secretPath, 'content': 'pwned'},
        );
        expect(blockedWrite.status, 403,
            reason: 'Should block write to $secretPath');
      }

      // 5. Path traversal (..) and symlink escape are STRICTLY blocked (403)
      final traversal = await _httpReq(
        'GET',
        panel.uri.resolve(
            '/api/servers/$target/files/read?path=${Uri.encodeQueryComponent('../../etc/passwd')}'),
        cookies: adminCookies,
      );
      expect(traversal.status, 403);

      final symlinkEscape = await _httpReq(
        'GET',
        panel.uri
            .resolve('/api/servers/$target/files/read?path=escape_link.txt'),
        cookies: adminCookies,
      );
      expect(symlinkEscape.status, 403);

      // 6. Optimistic concurrency (expectedSha256 mismatch -> 409; match -> 200)
      final staleWrite = await _httpReq(
        'PUT',
        panel.uri.resolve('/api/servers/$target/files/write'),
        cookies: adminCookies,
        headers: {'X-Quds-CSRF': adminCsrf},
        jsonBody: {
          'path': 'index.qhtml',
          'content': '<h1>stale</h1>',
          'expectedSha256': '0' * 64,
        },
      );
      expect(staleWrite.status, 409);

      final okWrite = await _httpReq(
        'PUT',
        panel.uri.resolve('/api/servers/$target/files/write'),
        cookies: adminCookies,
        headers: {'X-Quds-CSRF': adminCsrf},
        jsonBody: {
          'path': 'index.qhtml',
          'content': '<h1>Updated from Quds Control</h1>',
          'expectedSha256': origSha,
        },
      );
      expect(okWrite.status, 200);
      expect(
        File('${siteDir.path}/index.qhtml').readAsStringSync(),
        '<h1>Updated from Quds Control</h1>',
      );

      // 7. Binary base64 upload + mkdir + rename + delete
      final mkRes = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/files/mkdir'),
        cookies: adminCookies,
        headers: {'X-Quds-CSRF': adminCsrf},
        jsonBody: {'path': 'public/img'},
      );
      expect(mkRes.status, 201);

      final pngBytes = [137, 80, 78, 71, 13, 10, 26, 10, 0, 1, 2, 3];
      final uploadRes = await _httpReq(
        'PUT',
        panel.uri.resolve('/api/servers/$target/files/write'),
        cookies: adminCookies,
        headers: {'X-Quds-CSRF': adminCsrf},
        jsonBody: {
          'path': 'public/img/logo.png',
          'encoding': 'base64',
          'content': base64Encode(pngBytes),
          'createOnly': true,
        },
      );
      expect(uploadRes.status, 200);
      expect(File('${siteDir.path}/public/img/logo.png').readAsBytesSync(),
          pngBytes);

      final renameRes = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/files/rename'),
        cookies: adminCookies,
        headers: {'X-Quds-CSRF': adminCsrf},
        jsonBody: {
          'from': 'public/img/logo.png',
          'to': 'public/img/brand.png',
        },
      );
      expect(renameRes.status, 200);
      expect(File('${siteDir.path}/public/img/brand.png').existsSync(), isTrue);

      final delRes = await _httpReq(
        'DELETE',
        panel.uri.resolve(
            '/api/servers/$target/files?path=${Uri.encodeQueryComponent('public/img/brand.png')}'),
        cookies: adminCookies,
        headers: {'X-Quds-CSRF': adminCsrf},
      );
      expect(delRes.status, 200);
      expect(
          File('${siteDir.path}/public/img/brand.png').existsSync(), isFalse);

      // 8. Viewer RBAC: can read non-secret files, blocked (403) from writing/deleting
      final viewerReadPath = '/api/servers/$target/files/read?path=index.qhtml';
      final viewerReadRes = await _httpReq(
        'GET',
        panel.uri.resolve(viewerReadPath),
        headers: signDeviceRequestHeaders(
          deviceId: viewerDevId,
          seed: viewerKp.seed,
          method: 'GET',
          pathAndQuery: viewerReadPath,
        ),
      );
      expect(viewerReadRes.status, 200);

      final viewerWriteBody = {'path': 'hack.quds', 'content': 'x = 1'};
      final viewerWriteRes = await _httpReq(
        'PUT',
        panel.uri.resolve('/api/servers/$target/files/write'),
        headers: signDeviceRequestHeaders(
          deviceId: viewerDevId,
          seed: viewerKp.seed,
          method: 'PUT',
          pathAndQuery: '/api/servers/$target/files/write',
          bodyBytes: utf8.encode(jsonEncode(viewerWriteBody)),
        ),
        jsonBody: viewerWriteBody,
      );
      expect(viewerWriteRes.status, 403);

      // 9. Audit log recorded both mutations and security blocks
      final auditEvents =
          store.readRecentAudit(limit: 100).map((e) => e['event']);
      expect(auditEvents, contains('file_written'));
      expect(auditEvents, contains('dir_created'));
      expect(auditEvents, contains('file_renamed'));
      expect(auditEvents, contains('file_deleted'));
      expect(auditEvents, contains('file_secret_blocked'));
      expect(auditEvents, contains('file_path_blocked'));
      expect(auditEvents, contains('file_symlink_blocked'));
    });

    test(
        'host specs, sync pull/push (with 409 conflict & secret exclusion), package add/update/remove, and startup run APIs',
        () async {
      final login = await _httpReq(
        'POST',
        panel.uri.resolve('/api/auth/login'),
        jsonBody: {'username': 'admin', 'password': 'AdminStrongPassword!2026'},
      );
      final csrf = jsonDecode(login.body)['csrfToken'] as String;
      final cookies = login.cookies;
      final target = '${liveSite.port}';

      // 1. Host hardware specs endpoint + overview host telemetry
      final hostRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/host/specs?refresh=true'),
        cookies: cookies,
      );
      expect(hostRes.status, 200, reason: hostRes.body);
      final hostJson =
          (jsonDecode(hostRes.body)['host'] as Map).cast<String, Object?>();
      expect(hostJson['hostname'], isNotEmpty);
      expect((hostJson['cpuCores'] as num).toInt(), greaterThan(0));
      expect(
          hostJson['healthStatus'], anyOf('healthy', 'elevated', 'critical'));

      final ovRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/overview'),
        cookies: cookies,
      );
      expect(ovRes.status, 200);
      expect(jsonDecode(ovRes.body)['host'], isA<Map>());

      // 2. Sync manifest excludes .env secrets and returns SHA-256 hashes
      final manifestRes = await _httpReq(
        'GET',
        panel.uri.resolve('/api/servers/$target/sync/manifest'),
        cookies: cookies,
      );
      expect(manifestRes.status, 200, reason: manifestRes.body);
      final manifestFiles = (jsonDecode(manifestRes.body)['files'] as List)
          .cast<Map<String, Object?>>();
      expect(manifestFiles.any((f) => f['path'] == '.env'), isFalse);
      final indexEntry = manifestFiles.firstWhere(
        (f) =>
            '${f['path']}'.endsWith('index.qhtml') ||
            '${f['path']}' == 'quds_web.yaml',
      );
      final pullPath = '${indexEntry['path']}';
      final pullSha = '${indexEntry['sha256']}';

      // 3. Sync batch pull
      final pullRes = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/sync/pull'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'paths': [pullPath, '.env']
        },
      );
      expect(pullRes.status, 200);
      final pulledFiles = (jsonDecode(pullRes.body)['files'] as List)
          .cast<Map<String, Object?>>();
      expect(pulledFiles.length, 1);
      expect(pulledFiles.first['path'], pullPath);

      // 4. Sync push adds new file and updates existing file with matching SHA
      final pushRes = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/sync/push'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'upserts': [
            {
              'path': 'app/synced_note.txt',
              'content': 'hello from local workspace',
              'encoding': 'utf8',
            },
            {
              'path': pullPath,
              'content': '${pulledFiles.first['content']}\n<!-- synced -->',
              'encoding': 'utf8',
              'expectedSha256': pullSha,
            },
          ],
          'deletes': const <String>[],
          'bumpCache': true,
        },
      );
      expect(pushRes.status, 200, reason: pushRes.body);
      expect(File('${siteDir.path}/app/synced_note.txt').readAsStringSync(),
          'hello from local workspace');

      // 5. Stale SHA push returns 409 Conflict
      final conflictRes = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/sync/push'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'upserts': [
            {
              'path': pullPath,
              'content': 'stale overwrite',
              'encoding': 'utf8',
              'expectedSha256': pullSha, // old hash!
            },
          ],
        },
      );
      expect(conflictRes.status, 409);

      // 6. Packages add / update / remove
      final addPkg = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/packages/add'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'name': 'crypto', 'version': '^3.0.3', 'runPubGet': false},
      );
      expect(addPkg.status, 200, reason: addPkg.body);
      expect(
        (jsonDecode(addPkg.body)['dependencies'] as List).any((d) =>
            (d as Map)['name'] == 'crypto' && d['constraint'] == '^3.0.3'),
        isTrue,
      );

      final updPkg = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/packages/update'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'name': 'crypto',
          'version': '^3.0.6',
          'runPubUpgrade': false,
        },
      );
      expect(updPkg.status, 200, reason: updPkg.body);
      expect(
        (jsonDecode(updPkg.body)['dependencies'] as List).any((d) =>
            (d as Map)['name'] == 'crypto' && d['constraint'] == '^3.0.6'),
        isTrue,
      );

      final remPkg = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/packages/remove'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'name': 'crypto', 'runPubGet': false},
      );
      expect(remPkg.status, 200, reason: remPkg.body);
      expect(
        (jsonDecode(remPkg.body)['dependencies'] as List)
            .any((d) => (d as Map)['name'] == 'crypto'),
        isFalse,
      );

      // 7. Startup config + manual remote run
      File('${siteDir.path}/startup.quds').writeAsStringSync('''
use quds:startup as s
s.writeFile("data/init_marker.txt", "initialized_ok")
s.log("Remote startup executed")
''');

      final cfgRes = await _httpReq(
        'PUT',
        panel.uri.resolve('/api/servers/$target/startup/config'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {
          'mode': 'once',
          'script': 'startup.quds',
          'commands': const <String>[],
          'resetState': true,
        },
      );
      expect(cfgRes.status, 200, reason: cfgRes.body);

      final runRes = await _httpReq(
        'POST',
        panel.uri.resolve('/api/servers/$target/startup/run'),
        cookies: cookies,
        headers: {'X-Quds-CSRF': csrf},
        jsonBody: {'force': true},
      );
      expect(runRes.status, 200, reason: runRes.body);
      expect(jsonDecode(runRes.body)['ok'], isTrue);
      expect(
        File('${siteDir.path}/data/init_marker.txt').readAsStringSync(),
        'initialized_ok',
      );
    });
  });

  group('CLI qweb new / qweb init project scaffolding', () {
    test(
        'scaffoldQudsWebProject supports custom port/host and refuses silent overwrite',
        () {
      final tmp = Directory.systemTemp.createTempSync('quds_scaffold_test_');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });

      final created = scaffoldQudsWebProject(
        '${tmp.path}/mysite',
        mode: QudsWebMode.full,
        appName: 'My Portal',
        host: '0.0.0.0',
        port: 8099,
      );
      expect(created, contains('quds_web.yaml'));
      expect(created, contains('app/index.qhtml'));
      expect(
        File('${tmp.path}/mysite/quds_web.yaml').readAsStringSync(),
        allOf(contains('host: 0.0.0.0'), contains('port: 8099')),
      );
      expect(
        File('${tmp.path}/mysite/.env').readAsStringSync(),
        allOf(contains('APP_NAME=My Portal'), contains('QUDS_PORT=8099')),
      );

      // Second call without overwrite throws StateError
      expect(
        () => scaffoldQudsWebProject(
          '${tmp.path}/mysite',
          mode: QudsWebMode.full,
        ),
        throwsStateError,
      );

      // Explicit overwrite: true succeeds
      final overwritten = scaffoldQudsWebProject(
        '${tmp.path}/mysite',
        mode: QudsWebMode.apiOnly,
        port: 9001,
        overwrite: true,
      );
      expect(overwritten, contains('routes.quds'));
      expect(
        File('${tmp.path}/mysite/quds_web.yaml').readAsStringSync(),
        contains('mode: api'),
      );
    });

    test('qweb new & qweb init CLI execute cleanly', () async {
      final tmp = Directory.systemTemp.createTempSync('quds_qweb_cli_test_');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });

      final sitePath = '${tmp.path}/blog_site';
      final res = await Process.run(
        Platform.resolvedExecutable,
        [
          'bin/qweb.dart',
          'new',
          sitePath,
          '--port',
          '8088',
          '--name',
          'BlogApp'
        ],
        workingDirectory: Directory.current.path,
      );
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
      expect(File('$sitePath/quds_web.yaml').existsSync(), isTrue);
      expect(File('$sitePath/app/index.qhtml').existsSync(), isTrue);
      expect(
        File('$sitePath/quds_web.yaml').readAsStringSync(),
        contains('port: 8088'),
      );

      // Re-running without --force exits non-zero (73)
      final dup = await Process.run(
        Platform.resolvedExecutable,
        ['bin/qweb.dart', 'new', sitePath],
        workingDirectory: Directory.current.path,
      );
      expect(dup.exitCode, isNot(0));

      // qweb init --api inside a fresh directory
      final apiDir = Directory('${tmp.path}/api_service')..createSync();
      final initRes = await Process.run(
        Platform.resolvedExecutable,
        ['bin/qweb.dart', 'init', apiDir.path, '--api', '--port', '8090'],
        workingDirectory: Directory.current.path,
      );
      expect(initRes.exitCode, 0,
          reason: '${initRes.stdout}\n${initRes.stderr}');
      expect(File('${apiDir.path}/routes.quds').existsSync(), isTrue);
      expect(File('${apiDir.path}/app/index.qhtml').existsSync(), isFalse);
      expect(
        File('${apiDir.path}/quds_web.yaml').readAsStringSync(),
        contains('mode: api'),
      );
    }, timeout: const Timeout(Duration(seconds: 90)));
  });
}
