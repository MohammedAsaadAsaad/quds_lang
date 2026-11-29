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
  });
}
