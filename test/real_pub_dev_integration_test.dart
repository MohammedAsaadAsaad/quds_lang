import 'dart:io';

import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

void main() {
  group(
      'LIVE pub.dev 4-Tier Classification & Real .qapp Platform Channel Shim E2E',
      () {
    late Directory tempRoot;

    setUp(() {
      QudsPubRegistryClient.testHttpGetter = null;
      tempRoot = Directory.systemTemp.createTempSync('quds_real_pub_e2e_');
    });

    tearDown(() async {
      await QappServiceRegistry.stopAll();
      await QappProcessRegistry.terminateAll(reason: 'real_pub_e2e_teardown');
      await QappHostCapabilityBridge.releaseAllResources();
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test(
      'LIVE pub.dev API classifies real packages across all 4 compatibility tiers',
      () async {
        // Tier 1: Pure Dart 3 -> qappFull
        final formula = await QudsPubRegistryClient.fetchPackageDetails(
            'quds_formula_parser');
        expect(formula, isNotNull,
            reason:
                'Live fetch failed: ${QudsPubRegistryClient.lastNetworkError}');
        expect(
            formula!.overallCompatibility, QudsPubCompatibilityTier.qappFull);
        expect(formula.recommendedQappVersion, isNotNull);
        expect(formula.requiredHostCapabilities, isEmpty);

        final pathPkg = await QudsPubRegistryClient.fetchPackageDetails('path');
        expect(pathPkg, isNotNull);
        expect(
            pathPkg!.overallCompatibility, QudsPubCompatibilityTier.qappFull);

        // Tier 2: Popular Flutter MethodChannel plugins -> qappShimmed + exact Host capabilities
        final expectedShims = <String, List<String>>{
          'shared_preferences': ['storage'],
          'path_provider': ['workdir'],
          'url_launcher': ['intent.open'],
          'flutter_secure_storage': ['keystore'],
          'local_auth': ['biometrics'],
          'wakelock_plus': ['wakelock'],
          'flutter_local_notifications': ['notifications'],
          'geolocator': ['location.foreground'],
          'device_info_plus': [],
          'connectivity_plus': ['network'],
        };

        final shimDetails = await Future.wait([
          for (final name in expectedShims.keys)
            QudsPubRegistryClient.fetchPackageDetails(name, maxVersions: 5),
        ]);
        var idx = 0;
        for (final entry in expectedShims.entries) {
          final d = shimDetails[idx++];
          expect(d, isNotNull, reason: 'Failed live fetch for ${entry.key}');
          expect(
            d!.overallCompatibility,
            QudsPubCompatibilityTier.qappShimmed,
            reason: '${entry.key} should be qappShimmed',
          );
          expect(
            d.requiredHostCapabilities,
            equals(entry.value),
            reason: '${entry.key} requiredHostCapabilities mismatch',
          );
          expect(
            d.recommendedQappVersion,
            isNotNull,
            reason: '${entry.key} should have a recommended .qapp version',
          );
        }

        // Tier 3: Unshimmed native Flutter plugin -> compiledFlutter
        final webview = await QudsPubRegistryClient.fetchPackageDetails(
          'webview_flutter',
          maxVersions: 5,
        );
        expect(webview, isNotNull);
        expect(
          webview!.overallCompatibility,
          QudsPubCompatibilityTier.compiledFlutter,
        );

        // Tier 4: Legacy Dart 2 SDK -> incompatible
        final legacyUi = await QudsPubRegistryClient.fetchPackageDetails(
          'quds_ui_kit',
          maxVersions: 5,
        );
        expect(legacyUi, isNotNull);
        expect(
          legacyUi!.overallCompatibility,
          QudsPubCompatibilityTier.incompatible,
        );
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test(
      'Bundles REAL pub.dev quds_formula_parser + 6 MethodChannel Shims into signed .qapp and executes with Host permission enforcement',
      () async {
        final bundle = await bundleQappPubDependencies(
          const {
            'quds_formula_parser': '^0.1.0',
            'shared_preferences': '^2.3.0',
            'flutter_secure_storage': '^9.2.0',
            'path_provider': '^2.1.0',
            'url_launcher': '^6.3.0',
            'wakelock_plus': '^1.2.0',
            'device_info_plus': '^10.1.0',
          },
          offlineFirst: false,
        );

        expect(bundle.bundledPackages, contains('quds_formula_parser'));
        expect(
          bundle.shimmedPackages,
          containsAll([
            'device_info_plus',
            'flutter_secure_storage',
            'path_provider',
            'shared_preferences',
            'url_launcher',
            'wakelock_plus',
          ]),
        );
        expect(
          bundle.autoRequiredCapabilities,
          containsAll(
              ['intent.open', 'keystore', 'storage', 'wakelock', 'workdir']),
        );

        final mainSource = '''
use package:quds_formula_parser/quds_formula_parser.dart as fp
use package:shared_preferences/shared_preferences.dart as prefs
use package:flutter_secure_storage/flutter_secure_storage.dart as secure
use package:path_provider/path_provider.dart as paths
use package:url_launcher/url_launcher.dart as launcher
use package:wakelock_plus/wakelock_plus.dart as wake
use package:device_info_plus/device_info_plus.dart as devinfo
use quds:channels as ch

render(data: Map) -> Map:
  out = Map()
  out["result"] = data["result"]
  return out

onAction(action: String, data: Map, payload: Map) async -> Map:
  next = Map()
  if action == "eval_formula":
    parser = fp.FormulaParser(provider: fp.FormulaProvider.defaultInstance)
    f1 = parser.parse("2 + 3 * 4")
    s1 = fp.FormulaInfixToPostfixConvertor(formula: f1)
    r1 = s1.evaluate()
    f2 = parser.parse("(10 + 5) * 2")
    s2 = fp.FormulaInfixToPostfixConvertor(formula: f2)
    r2 = s2.evaluate()
    res = Map()
    res["v1"] = r1.value
    res["v2"] = r2.value
    next["result"] = res
  if action == "test_prefs":
    await prefs.setString("user", "QudsDev")
    await prefs.setInt("score", 42)
    await prefs.setBool("pro", true)
    res = Map()
    res["user"] = await prefs.getString("user")
    res["score"] = await prefs.getInt("score")
    res["pro"] = await prefs.getBool("pro")
    next["result"] = res
  if action == "test_paths_and_device":
    res = Map()
    res["docs"] = await paths.getApplicationDocumentsDirectory()
    res["tmp"] = await paths.getTemporaryDirectory()
    res["device"] = await devinfo.deviceInfo()
    next["result"] = res
  if action == "secure_write":
    next["result"] = await secure.write("jwt_token", "eyJ_live_quds_secret")
  if action == "secure_read":
    res = Map()
    res["val"] = await secure.read("jwt_token")
    next["result"] = res
  if action == "wake_enable":
    next["result"] = await wake.enable()
  if action == "url_check_and_launch":
    res = Map()
    res["can"] = await launcher.canLaunchUrl("https://pub.dev")
    res["launch"] = await launcher.launchUrl("https://pub.dev")
    next["result"] = res
  if action == "clipboard_channel":
    wArgs = Map()
    wArgs["text"] = "QUDS_SHIM_CLIPBOARD_OK"
    wRes = await ch.invoke("flutter/platform", "Clipboard.setData", wArgs)
    rRes = await ch.invoke("flutter/platform", "Clipboard.getData", Map())
    res = Map()
    res["write"] = wRes
    res["read"] = rRes
    next["result"] = res
  if action == "unknown_channel":
    next["result"] = await ch.invoke("com.custom/printer", "print", Map())
  return next
''';

        final keyPair = generateEd25519KeyPair();
        final pkg = QappPackage.build(
          manifest: QudsAppManifest(
            id: 'com.quds.test.real_pub_shim_e2e',
            name: 'Real Pub + Shim E2E',
            version: '1.0.0',
            entryPoint: 'main.quds',
            requiredCapabilities: bundle.autoRequiredCapabilities,
          ),
          files: {
            ...bundle.files,
            'main.quds': mainSource,
          },
        );

        final bytes = QappCodec.encode(pkg, signingSeed: keyPair.seed);
        final decoded = QappCodec.decode(
          bytes,
          trustedPublicKeys: [keyPair.publicKey],
        );
        expect(decoded.signatureVerified, isTrue);

        final openedUrls = <String>[];
        QappHostCapabilityBridge.setPlatformDelegate(
          QappPlatformCapabilityDelegate(
            onOpenExternalUrl: (url) async {
              openedUrls.add(url);
              return true;
            },
          ),
        );

        final workDir = Directory('${tempRoot.path}/app_work')..createSync();
        final runner = await QappIsolatedRunner.spawn(
          workspace: decoded.package.toWorkspace(),
          workDirPath: workDir.path,
          instanceId: 'real_pub_e2e_inst',
          deniedCapabilities: const {
            'keystore',
            'intent.open',
            'wakelock',
            'clipboard.read',
          },
        );

        // 1. Real pub.dev `quds_formula_parser` execution!
        final fRes = await runner.dispatchAction('eval_formula', {}, {});
        expect(fRes.ok, isTrue, reason: '${fRes.error}');
        final fMap = (fRes.state?['result'] as Map?) ?? const {};
        expect(fMap['v1'], 14);
        expect(fMap['v2'], 30);

        // 2. Shimmed `shared_preferences` persisted to `<workDir>/.quds_shared_prefs.json`!
        final pRes = await runner.dispatchAction('test_prefs', {}, {});
        expect(pRes.ok, isTrue, reason: '${pRes.error}');
        final pMap = (pRes.state?['result'] as Map?) ?? const {};
        expect(pMap['user'], 'QudsDev');
        expect(pMap['score'], 42);
        expect(pMap['pro'], isTrue);
        final prefsFile = File('${workDir.path}/.quds_shared_prefs.json');
        expect(prefsFile.existsSync(), isTrue);
        expect(prefsFile.readAsStringSync(), contains('QudsDev'));

        // 3. Shimmed `path_provider` (jailed strictly inside workDir!) + `device_info_plus`
        final dRes =
            await runner.dispatchAction('test_paths_and_device', {}, {});
        expect(dRes.ok, isTrue, reason: '${dRes.error}');
        final dMap = (dRes.state?['result'] as Map?) ?? const {};
        expect(dMap['docs'], '${workDir.path}/documents');
        expect(dMap['tmp'], '${workDir.path}/tmp');
        expect((dMap['device'] as Map)['runtime'], 'Quds Player');

        // 4. Shimmed `flutter_secure_storage` MUST be BLOCKED when `keystore` is denied!
        final secBlocked = await runner.dispatchAction('secure_write', {}, {});
        expect(secBlocked.ok, isTrue, reason: '${secBlocked.error}');
        final secBlockedVal = (secBlocked.state?['result'] as Map?) ?? const {};
        expect(secBlockedVal['ok'], isFalse);
        expect(secBlockedVal['denied'], isTrue);

        // 5. Shimmed `wakelock_plus` MUST be BLOCKED when `wakelock` is denied!
        final wakeBlocked = await runner.dispatchAction('wake_enable', {}, {});
        expect(wakeBlocked.ok, isTrue, reason: '${wakeBlocked.error}');
        expect(((wakeBlocked.state?['result'] as Map?) ?? const {})['denied'],
            isTrue);

        // 6. Host live-grants `keystore`, `intent.open`, `wakelock`, `clipboard.read`!
        runner.updateDeniedCapabilities(const <String>{});
        await Future<void>.delayed(const Duration(milliseconds: 50));

        // 7. `flutter_secure_storage` now encrypts into `.quds_keystore.enc` and decrypts cleanly!
        final secWrite = await runner.dispatchAction('secure_write', {}, {});
        expect(secWrite.ok, isTrue, reason: '${secWrite.error}');
        expect(((secWrite.state?['result'] as Map?) ?? const {})['ok'], isTrue);
        final keystoreFile = File('${workDir.path}/.quds_keystore.enc');
        expect(keystoreFile.existsSync(), isTrue);
        expect(
          keystoreFile.readAsStringSync().contains('eyJ_live_quds_secret'),
          isFalse,
          reason:
              'Keystore on disk MUST be encrypted ciphertext, never plaintext!',
        );
        final secRead = await runner.dispatchAction('secure_read', {}, {});
        expect(secRead.ok, isTrue, reason: '${secRead.error}');
        final secReadVal =
            (((secRead.state?['result'] as Map?) ?? const {})['val'] as Map?) ??
                const {};
        expect(secReadVal['ok'], isTrue);
        expect(secReadVal['value'], 'eyJ_live_quds_secret');

        // 8. `wakelock_plus` now succeeds via Host bridge!
        final wakeOk = await runner.dispatchAction('wake_enable', {}, {});
        expect(wakeOk.ok, isTrue, reason: '${wakeOk.error}');
        expect(((wakeOk.state?['result'] as Map?) ?? const {})['ok'], isTrue);

        // 9. `url_launcher` now opens https://pub.dev via Host `intent.open`!
        final urlOk =
            await runner.dispatchAction('url_check_and_launch', {}, {});
        expect(urlOk.ok, isTrue, reason: '${urlOk.error}');
        final urlMap = (urlOk.state?['result'] as Map?) ?? const {};
        expect(urlMap['can'], isTrue);
        expect((urlMap['launch'] as Map)['ok'], isTrue);
        expect(openedUrls, contains('https://pub.dev'));

        // 10. Direct `quds:channels.invoke("flutter/platform", "Clipboard.*")` round-trip!
        final clipRes =
            await runner.dispatchAction('clipboard_channel', {}, {});
        expect(clipRes.ok, isTrue, reason: '${clipRes.error}');
        final clipMap = (clipRes.state?['result'] as Map?) ?? const {};
        expect((clipMap['write'] as Map)['ok'], isTrue);
        expect((clipMap['read'] as Map)['text'], 'QUDS_SHIM_CLIPBOARD_OK');

        // 11. Unsupported custom native channel fails cleanly with actionable message!
        final unkRes = await runner.dispatchAction('unknown_channel', {}, {});
        expect(unkRes.ok, isTrue, reason: '${unkRes.error}');
        final unkMap = (unkRes.state?['result'] as Map?) ?? const {};
        expect(unkMap['ok'], isFalse);
        expect(unkMap['unsupportedChannel'], isTrue);

        QappHostCapabilityBridge.setPlatformDelegate(
          const QappPlatformCapabilityDelegate(),
        );
        await runner.terminate();
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );

    test(
      'Mobile pure-Dart tarball installer (ZERO dart CLI) installs quds_formula_parser from live pub.dev and resolves bare `use quds_formula_parser as par` with ZERO E900 errors',
      () async {
        final direct = await installSingleQappPubPackage(
          'quds_formula_parser',
          constraint: '^0.1.0',
        );
        expect(direct.bundledPackages, contains('quds_formula_parser'));
        expect(
          direct.files.keys,
          contains('packages/quds_formula_parser/lib/quds_formula_parser.quds'),
        );

        final mainSrc = '''
use quds_formula_parser as par

parser = par.FormulaParser(provider: par.FormulaProvider.defaultInstance)
f = parser.parse("7 * 6")
conv = par.FormulaInfixToPostfixConvertor(formula: f)
conv.evaluate().value
''';
        final ws = QudsWorkspace(
          name: 'mobile_ide_demo',
          entryPoint: 'main.quds',
          files: {
            ...direct.files,
            'main.quds': mainSrc,
          },
        );

        // 1. Editor engine MUST recognize `use quds_formula_parser as par` with ZERO errors!
        final engine = QudsEditorEngine(workspace: ws);
        final analysis = engine.analyze(mainSrc, file: 'main.quds');
        final errors = analysis.diagnostics
            .where((d) => d.severity == QudsDiagnosticSeverity.error)
            .toList();
        expect(
          errors,
          isEmpty,
          reason:
              'Unexpected editor errors: ${errors.map((e) => '${e.code}: ${e.message}')}',
        );

        // 2. Interpreter MUST execute `use quds_formula_parser as par` and return 42!
        final session = QudsSession(
          policy: QudsExecutionPolicy.standard(maxSteps: 1000000),
        );
        session.attachWorkspace(ws);
        final runRes = await session.run(mainSrc, file: 'main.quds');
        await session.dispose();
        expect(runRes.succeeded, isTrue, reason: '${runRes.error}');
        expect(runRes.value, 42);
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );
  });
}
