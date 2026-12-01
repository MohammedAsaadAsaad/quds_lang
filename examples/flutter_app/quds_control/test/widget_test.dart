import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/web_server.dart';
import 'package:quds_control/main.dart';
import 'package:quds_control/models/panel_node.dart';
import 'package:quds_control/pages/server_detail_page.dart';
import 'package:quds_control/services/browser_launcher.dart';
import 'package:quds_control/services/local_panel_controller.dart';
import 'package:quds_control/services/local_workspace_service.dart';
import 'package:quds_control/services/node_vault.dart';
import 'package:quds_control/services/panel_api_client.dart';
import 'package:quds_control/widgets/smart_code_editor.dart';

void main() {
  group('Quds Web Control End-to-End Ed25519 Client <-> Real QudsPanelServer',
      () {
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

      // v4.0: Host Hardware Specs
      final hostSpecs = await apiClient.fetchHostSpecs(node, refresh: true);
      expect(hostSpecs.hostname, isNotEmpty);
      expect(hostSpecs.cpuCores, greaterThan(0));
      expect(ov.hostSpecs, isNotNull);

      // v4.0: Pull -> Edit Locally -> Diff -> Push Back
      final wsSvc = LocalWorkspaceService(
        baseDirOverride: '${tempRoot.path}/local_workspaces',
      );
      final targetServer = sv.servers.first;
      final pulled = await wsSvc.pullFromRemote(
        node: node,
        server: targetServer,
        apiClient: apiClient,
      );
      expect(pulled.fileCount, greaterThanOrEqualTo(1));
      expect(File('${pulled.localDir}/.env').existsSync(), isFalse);
      expect(wsSvc.computeDiff(pulled.localDir).hasChanges, isFalse);

      // Edit locally & add a new local file
      File('${pulled.localDir}/index.qhtml')
          .writeAsStringSync('<h1>Edited Locally!</h1>');
      File('${pulled.localDir}/local_new.quds').writeAsStringSync('x = 42\n');
      final diff = wsSvc.computeDiff(pulled.localDir);
      expect(diff.modified, contains('index.qhtml'));
      expect(diff.added, contains('local_new.quds'));

      // Push changes back to remote server
      await wsSvc.pushToRemote(
        node: node,
        server: targetServer,
        apiClient: apiClient,
        localDir: pulled.localDir,
        bumpCache: true,
      );
      expect(File('${siteDir.path}/index.qhtml').readAsStringSync(),
          '<h1>Edited Locally!</h1>');
      expect(File('${siteDir.path}/local_new.quds').readAsStringSync(),
          'x = 42\n');
      expect(wsSvc.computeDiff(pulled.localDir).hasChanges, isFalse);

      // v4.0: Remote Package Add / Update / Remove
      final afterAdd = await apiClient.addProjectPackage(
        node,
        '${liveSite.port}',
        name: 'http',
        version: '^1.2.0',
        runPubGet: false,
      );
      expect(
        afterAdd.dependencies
            .any((d) => d.name == 'http' && d.constraint == '^1.2.0'),
        isTrue,
      );
      final afterUpd = await apiClient.updateProjectPackage(
        node,
        '${liveSite.port}',
        name: 'http',
        version: '^1.2.2',
        runPubUpgrade: false,
      );
      expect(
        afterUpd.dependencies
            .any((d) => d.name == 'http' && d.constraint == '^1.2.2'),
        isTrue,
      );
      final afterRem = await apiClient.removeProjectPackage(
        node,
        '${liveSite.port}',
        name: 'http',
        runPubGet: false,
      );
      expect(afterRem.dependencies.any((d) => d.name == 'http'), isFalse);

      // v4.0: Remote Startup Config & On-Demand Trigger
      await apiClient.writeFile(
        node,
        '${liveSite.port}',
        path: 'startup.quds',
        content: 'use quds:startup as s\ns.writeFile("data/boot.txt", "ok")\n',
      );
      await apiClient.updateStartupConfig(
        node,
        '${liveSite.port}',
        mode: 'once',
        script: 'startup.quds',
        resetState: true,
      );
      final runRes = await apiClient.runStartup(node, '${liveSite.port}');
      expect(runRes.hasRun, isTrue);
      expect(runRes.lastOk, isTrue);
      expect(File('${siteDir.path}/data/boot.txt').readAsStringSync(), 'ok');
    });
  });

  group('Quds Web Control Smart Multi-Language Editor & UI', () {
    test(
        'detects languages, validates diagnostics, formats, and suggests completions',
        () {
      expect(WebEditorLanguage.detectFromPath('app/index.qhtml'),
          WebEditorLanguage.qhtml);
      expect(WebEditorLanguage.detectFromPath('models/user.quds'),
          WebEditorLanguage.quds);
      expect(WebEditorLanguage.detectFromPath('quds_web.yaml'),
          WebEditorLanguage.yaml);
      expect(WebEditorLanguage.detectFromPath('migrations/001.sql'),
          WebEditorLanguage.sql);
      expect(WebEditorLanguage.detectFromPath('config.json'),
          WebEditorLanguage.json);

      // JSON diagnostics & pretty format
      final badJson = analyzeWebDocument('{invalid}', WebEditorLanguage.json);
      expect(badJson, isNotEmpty);
      expect(badJson.first.isError, isTrue);
      final formattedJson =
          formatWebCode('{"ok":true,"n":1}', WebEditorLanguage.json);
      expect(formattedJson, contains('\n  "ok": true'));

      // YAML completions for quds_web.yaml include startup:
      final yamlComps = computeWebCompletions(
        'start',
        5,
        WebEditorLanguage.yaml,
        filePath: 'quds_web.yaml',
      );
      expect(yamlComps.any((c) => c.label.startsWith('startup')), isTrue);

      // QHTML completions include q-get & HTML5 tags
      final qhtmlComps = computeWebCompletions(
        '<button q-',
        10,
        WebEditorLanguage.qhtml,
        filePath: 'app/index.qhtml',
      );
      expect(qhtmlComps.any((c) => c.label.contains('q-get')), isTrue);

      // HTML5 tags, closing tag inference, tag-specific attrs & attr values
      final htmlTagComps = computeWebCompletions(
        '<di',
        3,
        WebEditorLanguage.html,
        filePath: 'public/index.html',
      );
      final divSug = htmlTagComps.firstWhere((c) => c.label == '<div>');
      expect(divSug.insertText, '<div></div>');
      expect(divSug.replaceLength, 3);
      expect(divSug.cursorOffset, 5);

      final htmlCloseComps = computeWebCompletions(
        '<section><article>hi</',
        22,
        WebEditorLanguage.html,
        filePath: 'public/index.html',
      );
      expect(htmlCloseComps.first.label, '</article>');

      final inputAttrComps = computeWebCompletions(
        '<input pl',
        9,
        WebEditorLanguage.html,
        filePath: 'public/index.html',
      );
      expect(inputAttrComps.any((c) => c.label == 'placeholder'), isTrue);

      final inputTypeVals = computeWebCompletions(
        '<input type="em',
        15,
        WebEditorLanguage.html,
        filePath: 'public/index.html',
      );
      expect(inputTypeVals.any((c) => c.label == 'email'), isTrue);

      // Embedded <script> inside HTML/QHTML delegates to JS/DOM completions!
      final embeddedScriptSrc = '<div></div>\n<script>\ndocument.qu';
      final embeddedJs = computeWebCompletions(
        embeddedScriptSrc,
        embeddedScriptSrc.length,
        WebEditorLanguage.qhtml,
        filePath: 'app/page.qhtml',
      );
      expect(embeddedJs.any((c) => c.label == 'querySelector'), isTrue);

      // Embedded <style> inside HTML delegates to CSS property/value completions!
      final embeddedStyleSrc = '<style>\n.card { display: fl';
      final embeddedCss = computeWebCompletions(
        embeddedStyleSrc,
        embeddedStyleSrc.length,
        WebEditorLanguage.html,
        filePath: 'public/index.html',
      );
      expect(embeddedCss.any((c) => c.label == 'flex'), isTrue);

      // JavaScript / TypeScript: dot-members, local symbols, TS keywords
      final jsDoc = 'const userList = [];\nconsole.lo';
      final jsConsole = computeWebCompletions(
        jsDoc,
        jsDoc.length,
        WebEditorLanguage.javascript,
        filePath: 'public/app.js',
      );
      expect(jsConsole.any((c) => c.label == 'log'), isTrue);

      final jsLocalSrc = 'const myTotalPrice = 99;\nmyTot';
      final jsLocal = computeWebCompletions(
        jsLocalSrc,
        jsLocalSrc.length,
        WebEditorLanguage.javascript,
        filePath: 'public/app.js',
      );
      expect(jsLocal.any((c) => c.label == 'myTotalPrice'), isTrue);

      final tsIface = computeWebCompletions(
        'inter',
        5,
        WebEditorLanguage.javascript,
        filePath: 'src/types.ts',
      );
      expect(tsIface.any((c) => c.label == 'interface'), isTrue);

      // CSS custom var(--...) extraction + property values
      final cssSrc =
          ':root { --brand-emerald: #10b981; }\n.btn { color: var(--br';
      final cssVarComps = computeWebCompletions(
        cssSrc,
        cssSrc.length,
        WebEditorLanguage.css,
        filePath: 'public/app.css',
      );
      expect(cssVarComps.any((c) => c.label == 'var(--brand-emerald)'), isTrue);

      // SQL live table extraction after FROM
      final sqlSrc =
          'CREATE TABLE orders (id INTEGER PRIMARY KEY);\nSELECT * FROM ord';
      final sqlComps = computeWebCompletions(
        sqlSrc,
        sqlSrc.length,
        WebEditorLanguage.sql,
        filePath: 'migrations/001.sql',
      );
      expect(sqlComps.any((c) => c.label == 'orders'), isTrue);

      // YAML nested startup: subkeys & value completions
      final yamlNested = 'startup:\n  mode: on';
      final yamlModeVals = computeWebCompletions(
        yamlNested,
        yamlNested.length,
        WebEditorLanguage.yaml,
        filePath: 'quds_web.yaml',
      );
      expect(yamlModeVals.any((c) => c.label == 'once'), isTrue);

      // JSON value vs key context
      final jsonValSrc = '{"enabled": tr';
      final jsonVals = computeWebCompletions(
        jsonValSrc,
        jsonValSrc.length,
        WebEditorLanguage.json,
        filePath: 'config.json',
      );
      expect(jsonVals.any((c) => c.label == 'true'), isTrue);

      // .env key & value context
      final envVals = computeWebCompletions(
        'QUDS_WORKERS=au',
        15,
        WebEditorLanguage.env,
        filePath: '.env',
      );
      expect(envVals.any((c) => c.label == 'auto'), isTrue);

      // Dart import URI context
      final dartImport = "import 'package:quds/web";
      final dartComps = computeWebCompletions(
        dartImport,
        dartImport.length,
        WebEditorLanguage.dart,
        filePath: 'plugins/auth.dart',
      );
      expect(dartComps.any((c) => c.label == 'package:quds/web_server.dart'),
          isTrue);

      // Markdown code fence completion
      final mdComps = computeWebCompletions(
        '```ht',
        5,
        WebEditorLanguage.markdown,
        filePath: 'README.md',
      );
      expect(mdComps.any((c) => c.label == '```html'), isTrue);
    });

    testWidgets(
        'renders Arabic RTL Quds Web Control onboarding and opens QR/Ed25519 pair dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vault = QudsNodeVault(inMemoryOnly: true);
      await tester.pumpWidget(QudsControlApp(vault: vault));
      await tester.pumpAndSettle();

      expect(find.text('Quds Web Control'), findsOneWidget);
      expect(find.text('مرحباً في Quds Web Control'), findsOneWidget);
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
      expect(find.text('Welcome to Quds Web Control'), findsOneWidget);
      expect(find.text('Start Local Panel'), findsOneWidget);
    });

    testWidgets(
        'renders QudsWebSmartEditor with mobile ActionChip bar and desktop cursor-anchored floating dropdown',
        (tester) async {
      // 1. Mobile layout (< 700px): horizontal ActionChip strip
      tester.view.physicalSize = const Size(430, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final ctrl = SmartCodeTextController(
        text: '<di',
        language: WebEditorLanguage.html,
      );
      ctrl.selection = const TextSelection.collapsed(offset: 3);
      addTearDown(ctrl.dispose);

      var packagesOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QudsWebSmartEditor(
              controller: ctrl,
              filePath: 'public/index.html',
              isArabic: true,
              onOpenPackages: () => packagesOpened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HTML'), findsOneWidget);
      final divChip = find.widgetWithText(ActionChip, '<div>');
      expect(divChip, findsOneWidget);
      await tester.tap(divChip);
      await tester.pumpAndSettle();
      // Replaces `<di` cleanly (no duplicate `<<`) and places caret inside `<div>|</div>`
      expect(ctrl.text, '<div></div>');
      expect(ctrl.selection.baseOffset, 5);

      expect(find.text('الحزم'), findsOneWidget);
      await tester.tap(find.text('الحزم'));
      expect(packagesOpened, isTrue);

      // 2. Desktop layout (>= 700px): cursor-anchored floating IDE dropdown
      tester.view.physicalSize = const Size(1280, 800);
      ctrl.value = const TextEditingValue(
        text: '\n',
        selection: TextSelection.collapsed(offset: 1),
      );
      await tester.pumpAndSettle();
      // Focusing on an empty line must NOT auto-open the completion popup
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);

      // Actively typing `<di` opens the cursor-anchored dropdown
      await tester.enterText(find.byType(TextField), '<di');
      ctrl.selection = const TextSelection.collapsed(offset: 3);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('desktop_completion_popup')), findsOneWidget);
      expect(find.byType(ActionChip), findsNothing);
      final popupItem = find.byKey(const Key('desktop_completion_<div>'));
      expect(popupItem, findsOneWidget);

      // Clicking or pressing Enter inserts `<div></div>` AND immediately hides the popup!
      await tester.tap(popupItem);
      await tester.pumpAndSettle();
      expect(ctrl.text, '<div></div>');
      expect(ctrl.selection.baseOffset, 5);
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);

      // Typing `<di` again and pressing Tab inserts AND immediately hides the popup!
      await tester.enterText(find.byType(TextField), '<di');
      ctrl.selection = const TextSelection.collapsed(offset: 3);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('desktop_completion_popup')), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(ctrl.text, '<div></div>');
      expect(ctrl.selection.baseOffset, 5);
      expect(find.byKey(const Key('desktop_completion_popup')), findsNothing);

      // 3. Ctrl+X cuts full current line when no text is selected
      ctrl.value = const TextEditingValue(
        text: '<p>one</p>\n<p>two</p>\n<p>three</p>',
        selection: TextSelection.collapsed(offset: 14),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(ctrl.text, '<p>one</p>\n<p>three</p>');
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

    test('resolveBrowsableServerUrl maps wildcard and remote hosts cleanly',
        () {
      const localNode = QudsControlNode(
        id: 'n1',
        label: 'Local',
        baseUrl: 'http://127.0.0.1:9443',
        deviceId: 'd1',
        role: 'admin',
        seedBase64Url: '',
        publicKeyBase64Url: '',
        fingerprint: 'fp',
        pairedAtIso: '2026-01-01T00:00:00Z',
      );
      const remoteNode = QudsControlNode(
        id: 'n2',
        label: 'Remote LAN',
        baseUrl: 'http://192.168.1.42:9443',
        deviceId: 'd2',
        role: 'admin',
        seedBase64Url: '',
        publicKeyBase64Url: '',
        fingerprint: 'fp2',
        pairedAtIso: '2026-01-01T00:00:00Z',
      );

      const wildcardSrv = QudsManagedServer(
        id: 't1',
        rootDir: '/srv/shop',
        host: '0.0.0.0',
        port: 8080,
        uri: 'http://0.0.0.0:8080',
        mode: 'full',
        workers: 1,
        production: false,
        running: true,
        pid: 123,
        rssMb: 20,
        maxMemoryMb: 256,
        totalRequests: 5,
        activeConnections: 1,
        cacheHits: 4,
        cacheMisses: 1,
      );
      expect(
        resolveBrowsableServerUrl(localNode, wildcardSrv),
        equals('http://127.0.0.1:8080'),
      );
      expect(
        resolveBrowsableServerUrl(remoteNode, wildcardSrv),
        equals('http://192.168.1.42:8080'),
      );

      const loopbackSrv = QudsManagedServer(
        id: 't2',
        rootDir: '/srv/blog',
        host: '127.0.0.1',
        port: 8787,
        uri: 'http://127.0.0.1:8787',
        mode: 'full',
        workers: 1,
        production: false,
        running: true,
        pid: 124,
        rssMb: 18,
        maxMemoryMb: 256,
      );
      expect(
        resolveBrowsableServerUrl(localNode, loopbackSrv),
        equals('http://127.0.0.1:8787'),
      );
      expect(
        resolveBrowsableServerUrl(remoteNode, loopbackSrv),
        equals('http://192.168.1.42:8787'),
      );
    });

    testWidgets(
        'ServerDetailPage renders browsable URL and Open Site in Browser button',
        (tester) async {
      const node = QudsControlNode(
        id: 'n1',
        label: 'Local',
        baseUrl: 'http://127.0.0.1:9443',
        deviceId: 'd1',
        role: 'admin',
        seedBase64Url: '',
        publicKeyBase64Url: '',
        fingerprint: 'fp',
        pairedAtIso: '2026-01-01T00:00:00Z',
      );
      const server = QudsManagedServer(
        id: 't1',
        rootDir: '/srv/quds_shop',
        host: '0.0.0.0',
        port: 8085,
        uri: 'http://0.0.0.0:8085',
        mode: 'full',
        workers: 1,
        production: false,
        running: true,
        pid: 420,
        rssMb: 24,
        maxMemoryMb: 256,
        totalRequests: 12,
        activeConnections: 2,
        cacheHits: 9,
        cacheMisses: 1,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ServerDetailPage(
            node: node,
            initialServer: server,
            apiClient: QudsPanelApiClient(),
            isArabic: true,
            onChanged: () async {},
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('btn_open_server_browser')), findsOneWidget);
      expect(find.byKey(const Key('btn_appbar_open_browser')), findsOneWidget);
      expect(find.byKey(const Key('btn_copy_server_url')), findsOneWidget);
      expect(find.text('http://127.0.0.1:8085'), findsOneWidget);
      expect(find.text('فتح الموقع في المتصفح'), findsOneWidget);
    });
  });
}
