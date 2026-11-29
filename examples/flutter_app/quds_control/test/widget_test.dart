import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/web_server.dart';
import 'package:quds_control/main.dart';
import 'package:quds_control/models/panel_node.dart';
import 'package:quds_control/services/local_embedded_node.dart';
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
    });
    test(
        'LocalEmbeddedQudsNode hosts 2 real in-process QudsHttpServers + QudsPanelServer and handles real HTTP bursts',
        () async {
      final localDir = Directory.systemTemp.createTempSync('quds_local_node_');
      final embedded = LocalEmbeddedQudsNode(
        customBaseDir: localDir.path,
        preferredPanelPort: 0,
      );
      try {
        final node = await embedded.startAndPair(apiClient);
        expect(embedded.isRunning, isTrue);
        expect(embedded.panelUri, isNotNull);

        final sv = await apiClient.fetchServers(node);
        expect(sv.servers.length, 2);
        expect(sv.servers.every((s) => s.running), isTrue);

        final site1 = sv.servers.first;
        final burst = await embedded.sendRealHttpBurst(
          site1.port,
          path: site1.mode == 'apiOnly' ? '/status' : '/',
          count: 6,
        );
        expect(burst.succeeded, 6);

        final afterBurst = await apiClient.fetchServers(node);
        final updated1 =
            afterBurst.servers.firstWhere((s) => s.port == site1.port);
        expect(updated1.totalRequests, greaterThanOrEqualTo(8));

        // Stopping site 1 must NOT unregister or stop site 2 (same PID!)
        await apiClient.stopServer(node, '${site1.port}');
        final afterStop = await apiClient.fetchServers(node);
        final liveRemaining =
            afterStop.servers.where((s) => s.running).toList();
        expect(liveRemaining.length, 1);
      } finally {
        await embedded.stop();
        if (localDir.existsSync()) localDir.deleteSync(recursive: true);
      }
    });
  });

  group('Quds Control Flutter Widget UI', () {
    testWidgets(
        'renders Arabic RTL onboarding and opens QR/Ed25519 pair dialog',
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
      expect(find.text('تشغيل سيرفر قدس محلي حقيقي الآن'), findsOneWidget);

      await tester.tap(find.text('ربط سيرفر بعيد (QR / Ed25519)'));
      await tester.pumpAndSettle();
      expect(find.text('ربط سيرفر قدس جديد (QR / Ed25519)'), findsOneWidget);

      // Toggle language to English
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome to Quds Control'), findsOneWidget);
    });
  });
}
