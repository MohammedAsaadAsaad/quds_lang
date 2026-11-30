import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/web_server.dart';
import 'package:quds_control/main.dart';
import 'package:quds_control/models/panel_node.dart';
import 'package:quds_control/services/local_panel_controller.dart';
import 'package:quds_control/services/node_vault.dart';
import 'package:quds_control/services/panel_api_client.dart';

void main() {
  group('Quds Control End-to-End Ed25519 Client <-> Real QudsPanelServer', () {
    late Directory tempRoot;
    late Directory siteDir;
    late File siteLog;
    late QudsHttpServer liveSite;
    late QudsServerControlChannel controlChannel;
    late QudsWebServerRegistry registry;
    late QudsPanelStore store;
    late QudsPanelServer panel;
    late QudsPanelApiClient apiClient;

    setUp(() async {
      HttpOverrides.global = null;
      tempRoot = Directory.systemTemp.createTempSync('quds_control_e2e_');
      siteDir = Directory('${tempRoot.path}/sites/portal')
        ..createSync(recursive: true);
      File('${siteDir.path}/index.qhtml')
          .writeAsStringSync('<h1>Quds Portal</h1>');
      File('${siteDir.path}/.env').writeAsStringSync(
        'QUDS_WEB_MAX_MEMORY_MB=512\nAPP_SECRET=ultra_secret_token_999\n',
      );
      siteLog = File('${tempRoot.path}/portal.log')
        ..writeAsStringSync('[INFO] Portal online\n[200] GET /\n');

      registry =
          QudsWebServerRegistry(registryDir: '${tempRoot.path}/registry');
      liveSite = QudsHttpServer(
        rootDir: siteDir.path,
        host: '127.0.0.1',
        port: 0,
      );
      await liveSite.start();
      controlChannel = QudsServerControlChannel(
        server: liveSite,
        registry: registry,
        logFile: siteLog.path,
      );
      await controlChannel.start();

      store = QudsPanelStore(
        dataDir: '${tempRoot.path}/panel_data',
        allowedSiteRoots: ['${tempRoot.path}/sites'],
        pbkdf2Iterations: 1500,
      );
      store.ensureBootstrapAdmin(
        username: 'admin',
        password: 'AdminStrongPassword!2026',
      );
      panel = QudsPanelServer(
        store: store,
        registry: registry,
        host: '127.0.0.1',
        port: 0,
      );
      await panel.start();
      apiClient = QudsPanelApiClient();
    });

    tearDown(() async {
      await panel.close(force: true);
      await controlChannel.close();
      await liveSite.close(force: true);
      if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
    });

    test(
        'pairs via QR payload + Ed25519 and manages live server over signed API + SSE',
        () async {
      final challenge = store.createPairingChallenge(
        role: QudsPanelRole.admin,
        createdBy: 'admin',
        label: 'Production EU',
      );
      final qrJson = jsonEncode({
        'v': 1,
        'type': 'quds-panel-pair',
        'url': panel.uri.toString(),
        'code': challenge.code,
        'role': 'admin',
        'label': 'Production EU',
      });
      final parsedQr = QudsPairingPayload.tryParse(qrJson);
      expect(parsedQr, isNotNull);
      expect(parsedQr!.url, panel.uri.toString());
      expect(parsedQr.code, challenge.code);

      // Pair using zero-password Ed25519
      final node = await apiClient.pairWithNode(
        baseUrl: parsedQr.url,
        code: parsedQr.code,
        deviceName: 'Flutter Desktop Test',
        nodeLabel: parsedQr.label,
      );
      expect(node.role, 'admin');
      expect(node.fingerprint.length, 16);

      // Persist & reload from QudsNodeVault
      final vault = QudsNodeVault(customDir: '${tempRoot.path}/vault');
      await vault.saveNodes([node]);
      final reloaded = await vault.loadNodes();
      expect(reloaded.length, 1);
      expect(reloaded.first.deviceId, node.deviceId);
      expect(reloaded.first.seedBase64Url, node.seedBase64Url);

      // Signed Overview & Servers
      expect(await apiClient.checkHealth(node), isTrue);
      final ov = await apiClient.fetchOverview(node);
      expect(ov.liveServers, 1);

      final sv = await apiClient.fetchServers(node);
      expect(sv.servers.length, 1);
      expect(sv.servers.first.port, liveSite.port);

      // Signed Bump Cache
      final bumped = await apiClient.bumpCache(node, '${liveSite.port}', 'v88');
      expect(bumped, 'v88');

      // Signed Live .env Read (masked secrets) & Hot-Swap Write
      final envEntries = await apiClient.fetchEnv(node, '${liveSite.port}');
      final secretEntry = envEntries.firstWhere((e) => e.key == 'APP_SECRET');
      expect(secretEntry.secret, isTrue);
      expect(secretEntry.value, QudsPanelStore.maskedSecretSentinel);

      final changed = await apiClient.updateEnv(node, '${liveSite.port}', {
        'QUDS_WEB_MAX_MEMORY_MB': '1024',
        'APP_SECRET': QudsPanelStore.maskedSecretSentinel,
      });
      expect(changed, contains('QUDS_WEB_MAX_MEMORY_MB'));
      final diskEnv = File('${siteDir.path}/.env').readAsStringSync();
      expect(diskEnv, contains('QUDS_WEB_MAX_MEMORY_MB=1024'));
      expect(diskEnv, contains('APP_SECRET=ultra_secret_token_999'));

      // Signed Deploy Templates & Audit Log
      final templates =
          await apiClient.fetchDeployTemplates(node, '${liveSite.port}');
      expect(templates['systemd'], contains('qweb serve'));
      expect(templates['caddy'], contains('reverse_proxy'));
      expect(templates['nginx'], contains('proxy_pass'));

      final audit = await apiClient.fetchAudit(node);
      expect(audit.any((e) => e['event'] == 'env_updated'), isTrue);

      // Signed Live Telemetry SSE Stream
      final firstTelemetry = await apiClient
          .streamTelemetry(node)
          .first
          .timeout(const Duration(seconds: 4));
      expect(firstTelemetry.servers.length, 1);
      expect(firstTelemetry.overview.liveServers, 1);

      // Signed Live Log SSE Stream
      final firstLog = await apiClient
          .streamLogs(node, '${liveSite.port}')
          .firstWhere((line) => line.contains('Portal online'))
          .timeout(const Duration(seconds: 4));
      expect(firstLog, contains('Portal online'));

      // Signed Remote Site Creation inside allowedSiteRoots
      final createdSite = await apiClient.createSite(
        node,
        name: 'shop_site',
        appName: 'Quds Shop',
        port: 8097,
        autoStart: false,
      );
      expect(createdSite.createdFiles, contains('quds_web.yaml'));
      expect(createdSite.createdFiles, contains('app/index.qhtml'));
      expect(
          File('${createdSite.rootDir}/app/index.qhtml').existsSync(), isTrue);

      // Signed Remote File Manager: list, stat, read, edit/upload, mkdir, rename, delete
      final listing = await apiClient.listFiles(node, '${liveSite.port}');
      expect(listing.entries.any((e) => e.name == 'index.qhtml'), isTrue);
      final envMeta = listing.entries.firstWhere((e) => e.name == '.env');
      expect(envMeta.isProtected, isTrue);

      final stat =
          await apiClient.statFile(node, '${liveSite.port}', 'index.qhtml');
      expect(stat.isEditable, isTrue);
      expect(stat.sha256, isNotNull);

      final content =
          await apiClient.readFile(node, '${liveSite.port}', 'index.qhtml');
      expect(content.content, contains('Quds Portal'));

      // Edit & re-upload atomically with SHA-256 optimistic lock
      await apiClient.writeFile(
        node,
        '${liveSite.port}',
        path: 'index.qhtml',
        content: '<h1>Quds Portal v2</h1>',
        expectedSha256: content.sha256,
      );
      expect(
        File('${siteDir.path}/index.qhtml').readAsStringSync(),
        '<h1>Quds Portal v2</h1>',
      );

      // mkdir + base64 upload + rename + delete
      await apiClient.createDirectory(node, '${liveSite.port}', 'assets');
      await apiClient.writeFile(
        node,
        '${liveSite.port}',
        path: 'assets/data.bin',
        content: base64Encode([1, 2, 3, 4]),
        encoding: 'base64',
        createOnly: true,
      );
      await apiClient.renameFile(
        node,
        '${liveSite.port}',
        from: 'assets/data.bin',
        to: 'assets/renamed.bin',
      );
      expect(File('${siteDir.path}/assets/renamed.bin').readAsBytesSync(),
          [1, 2, 3, 4]);
      await apiClient.deleteFile(
          node, '${liveSite.port}', 'assets/renamed.bin');
      expect(File('${siteDir.path}/assets/renamed.bin').existsSync(), isFalse);

      // Security checks: .env raw read & traversal must throw HTTP 403
      await expectLater(
        apiClient.readFile(node, '${liveSite.port}', '.env'),
        throwsA(isA<QudsPanelApiException>()
            .having((e) => e.statusCode, 'statusCode', 403)),
      );
      await expectLater(
        apiClient.readFile(node, '${liveSite.port}', '../../etc/passwd'),
        throwsA(isA<QudsPanelApiException>()
            .having((e) => e.statusCode, 'statusCode', 403)),
      );
    });
  });

  group('Quds Control Flutter Widget UI', () {
    testWidgets(
        'renders Arabic RTL remote-only onboarding (without local host demo) and opens QR/Ed25519 pair dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vault = QudsNodeVault(inMemoryOnly: true);
      await tester.pumpWidget(QudsControlApp(vault: vault));
      await tester.pumpAndSettle();

      expect(find.text('Quds Control'), findsOneWidget);
      expect(find.text('مرحباً في Quds Control'), findsOneWidget);
      expect(find.byKey(const Key('btn-start-local-panel')), findsOneWidget);
      expect(find.byKey(const Key('btn-local-panel-settings')), findsOneWidget);

      await tester.tap(find.text('ربط سيرفر بعيد (QR / Ed25519)'));
      await tester.pumpAndSettle();
      expect(find.text('ربط سيرفر قدس جديد (QR / Ed25519)'), findsOneWidget);

      // Toggle language to English
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome to Quds Control'), findsOneWidget);
      expect(find.text('Start Local Panel'), findsOneWidget);
    });
  });

  group('QudsLocalPanelController (In-App Start, Security & Remote Access)',
      () {
    test(
        'enforces fail-closed remote security, starts on custom port, pairs local admin, and generates role-scoped remote credentials',
        () async {
      HttpOverrides.global = null;
      final tmp = Directory.systemTemp.createTempSync('quds_local_panel_ctrl_');
      final reg = QudsWebServerRegistry(registryDir: '${tmp.path}/reg');
      final ctrl = QudsLocalPanelController(
        customHomeDir: tmp.path,
        registry: reg,
      );
      final api = QudsPanelApiClient();
      addTearDown(() async {
        await ctrl.stop();
        ctrl.dispose();
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });

      await ctrl.initialize();

      // 1. Fail-closed: remote 0.0.0.0 without TLS or behindTlsProxy MUST be rejected
      await expectLater(
        () => ctrl.start(
          overrideConfig: QudsLocalPanelConfig(
            port: 19290,
            allowRemote: true,
            behindTlsProxy: false,
            sitesRoot: '${tmp.path}/sites',
          ),
          apiClient: api,
        ),
        throwsA(isA<StateError>()),
      );
      expect(ctrl.isRunning, isFalse);

      // 2. Start on custom free port with remote mode + behindTlsProxy + IP allowlist
      final freePort = await QudsWebServerRegistry.findFreePort(
        '127.0.0.1',
        19300,
        maxAttempts: 100,
      );
      expect(freePort, isNotNull);
      final localAdmin = await ctrl.start(
        overrideConfig: QudsLocalPanelConfig(
          port: freePort!,
          allowRemote: true,
          behindTlsProxy: true,
          allowedIps: const ['127.0.0.1', '192.168.1.0/24'],
          sitesRoot: '${tmp.path}/sites',
          publicUrl: 'https://my-office.example.com',
        ),
        apiClient: api,
      );
      expect(ctrl.isRunning, isTrue);
      expect(localAdmin, isNotNull);
      expect(localAdmin!.role, 'admin');
      expect(await api.checkHealth(localAdmin), isTrue);

      // 3. Generate remote Ed25519 pairing credentials with restricted `viewer` role
      final viewerBundle = ctrl.generateRemotePairing(
        role: QudsPanelRole.viewer,
        label: 'Remote Phone',
      );
      expect(viewerBundle.role, QudsPanelRole.viewer);
      expect(viewerBundle.url, 'https://my-office.example.com');
      final parsedPayload =
          QudsPairingPayload.tryParse(viewerBundle.qrPayloadJson);
      expect(parsedPayload, isNotNull);
      expect(parsedPayload!.code, viewerBundle.code);

      // Claim the pairing code over loopback HTTP and verify RBAC enforcement
      final remoteViewer = await api.pairWithNode(
        baseUrl: ctrl.localBaseUrl,
        code: viewerBundle.code,
        deviceName: 'Remote Phone',
      );
      expect(remoteViewer.role, 'viewer');
      expect(await api.fetchOverview(remoteViewer), isNotNull);
      // Viewer MUST be rejected (403) when attempting admin-only device pairing creation
      await expectLater(
        () => api.createPairingChallenge(
          remoteViewer,
          role: QudsPanelRole.admin,
        ),
        throwsA(
          isA<QudsPanelApiException>()
              .having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // 4. Local admin CAN create pairing challenges over the signed API too
      final apiChallenge = await api.createPairingChallenge(
        localAdmin,
        role: QudsPanelRole.operator,
        label: 'Work Laptop',
      );
      expect(apiChallenge.pairingCode, isNotEmpty);
      expect(apiChallenge.role, 'operator');

      // 5. Generate PBKDF2 remote web dashboard user with `operator` role
      final webUser = ctrl.generateRemoteWebUser(
        username: 'ops_member',
        role: QudsPanelRole.operator,
      );
      expect(webUser.username, 'ops_member');
      expect(webUser.password.length, 18);
      expect(webUser.role, QudsPanelRole.operator);
      expect(
        ctrl.store!.listUsers().any(
              (u) =>
                  u.username == 'ops_member' &&
                  u.role == QudsPanelRole.operator,
            ),
        isTrue,
      );

      await ctrl.stop();
      expect(ctrl.isRunning, isFalse);
    });
  });
}
