import 'dart:io';
import 'dart:typed_data';

import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

/// Minimal valid 1x1 transparent PNG bytes (IHDR + IDAT + IEND).
Uint8List _samplePngBytes() => Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG sig
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR len + type
      0x00, 0x00, 0x01, 0x00, // width = 256
      0x00, 0x00, 0x01, 0x00, // height = 256
      0x08, 0x06, 0x00, 0x00, 0x00, 0x5C, 0x72, 0xA8, 0x66,
      0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ]);

void main() {
  group('QAPP1 Executable Package Format (.qapp)', () {
    test(
        'round-trips signed .qapp with O(1) embedded PNG icon & workspace execution',
        () async {
      final keyPair = generateEd25519KeyPair();
      final icon = _samplePngBytes();
      final manifest = QudsAppManifest(
        id: 'dawn_wings',
        name: 'Dawn Wings',
        nameAr: 'أجنحة الفجر',
        version: '1.0.0',
        author: 'Quds Team',
        description: 'Illustrated flight arcade game',
        descriptionAr: 'لعبة طيران برسوم حقيقية',
        category: 'game',
        hostType: QudsRuntimeType.ui,
        profile: 'arcade',
        compatibility: const QudsRuntimeCompatibility(
          minRuntime: '1.2.0',
          maxRuntime: '<2.0.0',
          languageSpec: '1.2',
          bytecodeAbi: 1,
        ),
        requiredCapabilities: const ['quds:math@1', 'quds:viz@2'],
        optionalCapabilities: const ['host:haptics@1'],
        iconPath: 'assets/icon.png',
      );

      final pkg = QappPackage.build(
        manifest: manifest,
        files: const {
          'main.quds':
              'use quds:math as math\nprint("score={math.pow(2, 5)}")\n',
        },
        iconPng: icon,
        assets: {
          'assets/data.json': Uint8List.fromList('{"ok":true}'.codeUnits),
        },
      );

      final encoded = QappCodec.encode(pkg, signingSeed: keyPair.seed);
      expect(QappCodec.isQappBytes(encoded), isTrue);

      // O(1) fast icon extraction directly from header without decoding payload
      final fastIcon = QappCodec.extractIcon(encoded);
      expect(fastIcon, isNotNull);
      expect(fastIcon, orderedEquals(icon));

      // Verified decode + runtime enforcement
      final decoded = QappCodec.decode(
        encoded,
        trustedPublicKeys: [keyPair.publicKey],
        requireSignature: true,
        enforceRuntime: QudsRuntimeInfo.currentPlayer,
      );
      expect(decoded.isSigned, isTrue);
      expect(decoded.signatureVerified, isTrue);
      expect(decoded.trustedSigner, isTrue);
      expect(decoded.hasEmbeddedIcon, isTrue);
      expect(
          decoded.package.manifest.displayName(isArabic: true), 'أجنحة الفجر');

      // Reconstruct workspace and execute cleanly
      final ws = decoded.package.toWorkspace();
      expect(ws.binaryAssets.containsKey('assets/icon.png'), isTrue);
      expect(ws.readFile('assets/data.json'), '{"ok":true}');

      final session = QudsSession();
      session.attachWorkspace(ws);
      final run =
          await session.run(ws.readFile('main.quds')!, file: 'main.quds');
      expect(run.succeeded, isTrue, reason: '${run.error}');
      expect(run.printedLines, contains('score=32'));
      await session.dispose();

      // Tamper detection (flipping a byte in payload must fail SHA-256 / signature)
      final tampered = Uint8List.fromList(encoded);
      tampered[tampered.length - 120] ^= 0xFF;
      expect(
        () => QappCodec.decode(tampered),
        throwsA(isA<QappException>().having((e) => e.code, 'code', 'QAPP02')),
      );
    });

    test(
        'enforces minRuntime, maxRuntime, runtimeType, ABI & capability compatibility',
        () {
      final manifest = QudsAppManifest(
        id: 'future_app',
        name: 'Future App',
        version: '2.0.0',
        hostType: QudsRuntimeType.ui,
        compatibility: const QudsRuntimeCompatibility(
          minRuntime: '1.5.0',
          maxRuntime: '<2.0.0',
          bytecodeAbi: 2,
        ),
        requiredCapabilities: const ['quds:viz@2', 'quds:audio@1'],
        optionalCapabilities: const ['host:bluetooth@1'],
      );

      // Older runtime 1.2.0 -> rejected with needsRuntimeUpgrade
      final oldReport = QappCodec.checkCompatibility(
        manifest,
        QudsRuntimeInfo.currentPlayer,
      );
      expect(oldReport.compatible, isFalse);
      expect(oldReport.needsRuntimeUpgrade, isTrue);
      expect(oldReport.userMessage(isArabic: true), contains('1.5.0'));

      // Headless core runtime cannot run a `ui` app
      const coreNew = QudsRuntimeInfo(
        runtimeVersion: '1.6.0',
        bytecodeAbi: 2,
        hostType: QudsRuntimeType.core,
        capabilities: {'quds:math': 1},
      );
      final coreReport = QappCodec.checkCompatibility(manifest, coreNew);
      expect(coreReport.compatible, isFalse);
      expect(coreReport.missingRequiredCapabilities, contains('quds:viz@2'));

      // Newer Player runtime (1.8.0, ABI v3) with source fallback -> compatible + auto-recompile!
      const newerPlayer = QudsRuntimeInfo(
        runtimeVersion: '1.8.0',
        bytecodeAbi: 3,
        hostType: QudsRuntimeType.ui,
        capabilities: {'quds:viz': 3, 'quds:audio': 1},
      );
      final upgradeReport = QappCodec.checkCompatibility(
        manifest,
        newerPlayer,
        hasSourceFallback: true,
      );
      expect(upgradeReport.compatible, isTrue);
      expect(upgradeReport.needsSourceRecompile, isTrue);
      expect(upgradeReport.missingOptionalCapabilities,
          contains('host:bluetooth@1'));

      // Bytecode-only (no source fallback) on newer ABI v3 -> rejected cleanly
      final bytecodeOnlyReport = QappCodec.checkCompatibility(
        manifest,
        newerPlayer,
        hasSourceFallback: false,
      );
      expect(bytecodeOnlyReport.compatible, isFalse);

      // Runtime >= 2.0.0 violates maxRuntime <2.0.0
      const major2 = QudsRuntimeInfo(
        runtimeVersion: '2.0.0',
        bytecodeAbi: 2,
        hostType: QudsRuntimeType.ui,
        capabilities: {'quds:viz': 2, 'quds:audio': 1},
      );
      expect(
          QappCodec.checkCompatibility(manifest, major2).compatible, isFalse);

      // decode(enforceRuntime: ...) throws QAPP07 on incompatible runtime
      final pkg = QappPackage.build(
        manifest: manifest,
        files: const {'main.quds': 'x = 1\n'},
      );
      final bytes = QappCodec.encode(pkg);
      expect(
        () => QappCodec.decode(bytes,
            enforceRuntime: QudsRuntimeInfo.currentPlayer),
        throwsA(isA<QappException>().having((e) => e.code, 'code', 'QAPP07')),
      );
    });

    test(
        'generates valid Windows .ico, macOS .icns, Linux .desktop/.thumbnailer & Android shortcuts',
        () {
      final png = _samplePngBytes();
      expect(readPngDimensions(png), (256, 256));

      // Windows ICO header checks (00 00 01 00 01 00 + PNG payload at offset 22)
      final ico = encodePngAsWindowsIco(png);
      expect(ico.length, 22 + png.length);
      expect(ico[2], 1); // type = ICO
      expect(ico[4], 1); // count = 1
      expect(ico[6], 0); // 256px encoded as 0
      expect(ico.sublist(22), orderedEquals(png));

      // macOS ICNS header checks ('icns' + 'ic08' chunk + PNG payload)
      final icns = encodePngAsMacIcns(png);
      expect(String.fromCharCodes(icns.sublist(0, 4)), 'icns');
      expect(String.fromCharCodes(icns.sublist(8, 12)), 'ic08');
      expect(icns.sublist(16), orderedEquals(png));

      const manifest = QudsAppManifest(
        id: 'quds_calc',
        name: 'Quds Calculator',
        nameAr: 'حاسبة قدس',
        version: '1.0.0',
        category: 'app',
      );

      final desktop = QappOsIntegration.buildLinuxDesktopEntry(
        manifest: manifest,
        qappPath: '/home/user/.quds/apps/quds_calc/quds_calc.qapp',
        iconPngPath: '/home/user/.quds/apps/quds_calc/icon.png',
      );
      expect(desktop, contains('Name[ar]=حاسبة قدس'));
      expect(
          desktop, contains('Icon=/home/user/.quds/apps/quds_calc/icon.png'));

      expect(QappOsIntegration.buildLinuxMimeXml(),
          contains('application/x-quds-app'));
      expect(QappOsIntegration.buildLinuxThumbnailer(),
          contains('--extract-icon'));
      expect(QappOsIntegration.buildMacInfoPlist(manifest: manifest),
          contains('AppIcon.icns'));
      expect(
        QappOsIntegration.buildWindowsShortcutPowerShell(
          manifest: manifest,
          qappPath: r'C:\quds\quds_calc.qapp',
          icoPath: r'C:\quds\icon.ico',
        ),
        contains('IconLocation'),
      );

      final androidSc = QappOsIntegration.buildAndroidShortcut(
        manifest: manifest,
        qappPath: '/data/quds_calc.qapp',
        iconPngBytes: png,
        isArabic: true,
      );
      expect(androidSc.shortLabel, 'حاسبة قدس');
      expect(androidSc.toChannelMap()['iconPng'], isNotNull);
    });

    test(
        'QudsPluginHost.loadQpkg enforces QPKG07 runtime compatibility when requested',
        () async {
      final manifest = QudsPluginManifest(
        id: 'modern_plugin',
        name: 'Modern Plugin',
        version: '1.0.0',
        hooks: const ['onTick'],
        compatibility: const QudsRuntimeCompatibility(minRuntime: '2.0.0'),
      );
      final pkg = QpkgPackage.build(
        manifest: manifest,
        files: const {'main.quds': 'onTick(x: int) -> int = x + 1\n'},
      );
      final encoded = QpkgCodec.encode(pkg);
      final host = QudsPluginHost();
      expect(
        () => host.loadQpkg(
          encoded,
          enforceRuntime: QudsRuntimeInfo.currentPlayer,
        ),
        throwsA(isA<QpkgException>().having((e) => e.code, 'code', 'QPKG07')),
      );
    });

    test(
      'CLI `quds app pack`, `inspect --extract-icon`, `install`, and `run` work end-to-end',
      () async {
        final tmp = Directory.systemTemp.createTempSync('quds_qapp_cli_');
        addTearDown(() => tmp.deleteSync(recursive: true));

        final dillPath = '${tmp.path}/quds_cli.dill';
        final compileRes = await Process.run(
          Platform.resolvedExecutable,
          ['compile', 'kernel', 'bin/quds.dart', '-o', dillPath],
        );
        expect(compileRes.exitCode, 0, reason: '${compileRes.stderr}');

        final srcDir = Directory('${tmp.path}/demo_app')..createSync();
        File('${srcDir.path}/main.quds')
            .writeAsStringSync('print("HELLO_QAPP_CLI")\n');
        File('${srcDir.path}/icon.png').writeAsBytesSync(_samplePngBytes());
        final outQapp = '${tmp.path}/demo.qapp';
        final extractedIcon = '${tmp.path}/extracted.png';
        final appsDir = '${tmp.path}/installed_apps';

        final packRes = await Process.run(
          Platform.resolvedExecutable,
          [
            dillPath,
            'app',
            'pack',
            srcDir.path,
            '-o',
            outQapp,
            '--icon',
            '${srcDir.path}/icon.png',
            '--min-runtime',
            '1.2.0',
            '--runtime-type',
            'core',
          ],
        );
        expect(packRes.exitCode, 0, reason: '${packRes.stderr}');
        expect(File(outQapp).existsSync(), isTrue);

        final iconRes = await Process.run(
          Platform.resolvedExecutable,
          [
            dillPath,
            'app',
            'inspect',
            outQapp,
            '--extract-icon',
            extractedIcon,
          ],
        );
        expect(iconRes.exitCode, 0, reason: '${iconRes.stderr}');
        expect(File(extractedIcon).readAsBytesSync(),
            orderedEquals(_samplePngBytes()));

        final installRes = await Process.run(
          Platform.resolvedExecutable,
          [dillPath, 'app', 'install', outQapp, '--dir', appsDir],
        );
        expect(installRes.exitCode, 0, reason: '${installRes.stderr}');
        expect(File('$appsDir/demo_app/icon.png').existsSync(), isTrue);
        expect(File('$appsDir/demo_app/icon.ico').existsSync(), isTrue);
        expect(File('$appsDir/demo_app/icon.icns').existsSync(), isTrue);

        final runRes = await Process.run(
          Platform.resolvedExecutable,
          [dillPath, 'run', outQapp],
        );
        expect(runRes.exitCode, 0, reason: '${runRes.stderr}');
        expect('${runRes.stdout}', contains('HELLO_QAPP_CLI'));
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('manifest supportedPlatforms enforces target OS compatibility', () {
      const winOnly = QudsAppManifest(
        id: 'win_tool',
        name: 'Windows Utility',
        version: '1.0.0',
        supportedPlatforms: ['windows'],
      );
      final bytes = QappCodec.encode(
        QappPackage.build(
          manifest: winOnly,
          files: const {'main.quds': 'x = 1\n'},
        ),
      );
      final info = QappCodec.inspect(bytes);
      expect(info.manifest.supportedPlatforms, equals(['windows']));

      final winReport = QappCodec.checkCompatibility(
        info.manifest,
        QudsRuntimeInfo.currentPlayer.withPlatform('windows'),
      );
      expect(winReport.compatible, isTrue);
      expect(winReport.unsupportedPlatform, isFalse);

      final androidReport = QappCodec.checkCompatibility(
        info.manifest,
        QudsRuntimeInfo.currentPlayer.withPlatform('android'),
      );
      expect(androidReport.compatible, isFalse);
      expect(androidReport.unsupportedPlatform, isTrue);
      expect(androidReport.userMessage(isArabic: true), contains('windows'));
      expect(
        () => QappCodec.decode(
          bytes,
          enforceRuntime: QudsRuntimeInfo.currentPlayer.withPlatform('android'),
        ),
        throwsA(isA<QappException>()),
      );
    });

    test(
      'QappIsolatedRunner runs .qapp in a separate Isolate with dedicated workDir and isolates crashes safely',
      () async {
        final tmpWork = Directory.systemTemp.createTempSync('quds_iso_work_');
        addTearDown(() {
          if (tmpWork.existsSync()) tmpWork.deleteSync(recursive: true);
        });

        final ws = QudsWorkspace(name: 'iso_demo', entryPoint: 'main.quds');
        ws.writeFile('main.quds', '''
use quds:ui as ui

print("WORKDIR=" + __quds_work_dir)

render(data: Map) -> Map:
  return ui.page(title: "Isolated " + "{data["_workDir"]}", body: ui.text("ok"))

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "crash_div":
    bad = 1 ~/ 0
    data["bad"] = bad
  else if action == "hang":
    var i = 0
    while true:
      i += 1
  else:
    data["clicks"] = (data["clicks"] ?? 0) + 1
  return data
''');

        final runner = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: tmpWork.path,
          actionTimeout: const Duration(milliseconds: 900),
          maxSteps: 50000,
        );
        expect(runner.isAlive, isTrue);
        expect(runner.bootPrintedLines, contains('WORKDIR=${tmpWork.path}'));

        final rendered = await runner.render({});
        expect(rendered.ok, isTrue);
        expect(rendered.uiTree?['title'], 'Isolated ${tmpWork.path}');

        final okAct = await runner.dispatchAction('bump', {}, {});
        expect(okAct.ok, isTrue);
        expect(okAct.state?['clicks'], 1);

        // Runtime error inside isolated app does NOT crash host!
        final errAct = await runner.dispatchAction('crash_div', {}, {});
        expect(errAct.ok, isFalse);
        expect(errAct.error, isNotNull);

        // Step limit / runaway loop inside isolated app fails safely without hanging host!
        final hangAct = await runner.dispatchAction('hang', {}, {});
        expect(hangAct.ok, isFalse);
        await runner.dispose();
      },
    );

    test(
      'quds:storage persists key-value settings in workDir/storage.json across isolated .qapp restarts',
      () async {
        final tmpWork = Directory.systemTemp.createTempSync('quds_store_work_');
        addTearDown(() {
          if (tmpWork.existsSync()) tmpWork.deleteSync(recursive: true);
        });

        final ws = QudsWorkspace(name: 'store_demo', entryPoint: 'main.quds');
        ws.writeFile('main.quds', '''
use quds:ui as ui
use quds:storage as storage

render(data: Map) -> Map:
  lang = storage.get("lang", "ar")
  cnt = storage.get("visits", 0)
  return ui.page(
    theme: "light",
    rtl: lang == "ar",
    body: ui.transition(
      routeKey: "{lang}_{cnt}",
      preset: "custom",
      durationMs: 280,
      beginOffsetX: 0.1,
      beginScale: 0.95,
      child: ui.text("lang={lang};visits={cnt}"),
    ),
  )

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "set_en":
    storage.set("lang", "en")
    storage.set("visits", (storage.get("visits", 0) ?? 0) + 1)
  return data
''');

        // First run: default Arabic, then switch to English
        final r1 = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: tmpWork.path,
        );
        final initRender = await r1.render({});
        expect(initRender.ok, isTrue);
        expect(initRender.uiTree?['rtl'], isTrue);
        expect(initRender.uiTree?['theme'], 'light');

        final switched = await r1.dispatchAction('set_en', {}, {});
        expect(switched.ok, isTrue);
        expect(switched.uiTree?['rtl'], isFalse);
        await r1.dispose();

        expect(File('${tmpWork.path}/storage.json').existsSync(), isTrue);

        // Second run (fresh Isolate): automatically restores lang="en" and visits=1!
        final r2 = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: tmpWork.path,
        );
        final reopened = await r2.render({});
        expect(reopened.ok, isTrue);
        expect(reopened.uiTree?['rtl'], isFalse);
        final trans = reopened.uiTree?['body'] as Map?;
        expect(trans?['type'], 'transition');
        expect(trans?['routeKey'], 'en_1');
        expect(trans?['transitionType'], 'custom');
        await r2.dispose();
      },
    );

    test(
      'QappIsolatedRunner drives full lifecycle hooks (create/start/resume/pause/stop/destroy) and QappProcessRegistry terminates running apps on update',
      () async {
        final tmpWork = Directory.systemTemp.createTempSync('quds_lc_work_');
        addTearDown(() {
          if (tmpWork.existsSync()) tmpWork.deleteSync(recursive: true);
        });

        final ws = QudsWorkspace(name: 'lc_app', entryPoint: 'main.quds');
        ws.writeFile('main.quds', '''
use quds:storage as storage
use quds:ui as ui

_appendLog(tag: String) -> void:
  prev = "{storage.get("log", "")}"
  next = if prev.isEmpty: tag else: "{prev},{tag}"
  storage.set("log", next)

onCreate(data: Map) -> Map:
  _appendLog("create")
  data["created"] = true
  return data

onStart(data: Map) -> Map:
  _appendLog("start")
  return data

onResume(data: Map) -> Map:
  _appendLog("resume")
  return data

onPause(data: Map) -> Map:
  _appendLog("pause")
  return data

onStop(data: Map) -> Map:
  _appendLog("stop")
  return data

onDestroy(data: Map, reason: String) -> Map:
  _appendLog("destroy:{reason}")
  return data

onLifecycle(ev: String, data: Map, payload: Map) -> Map:
  data["lastEvent"] = ev
  return data

render(data: Map) -> Map:
  return ui.page(title: "LC", body: ui.text("ok"))
''');

        String? terminatedReason;
        final runner = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: tmpWork.path,
          onTerminated: (r) => terminatedReason = r,
        );

        expect(QappProcessRegistry.isRunning('lc_app'), isTrue);
        expect(runner.lifecycleState, QappLifecycleState.resumed);
        expect(
          runner.lifecycleHistory.map((e) => e.state).toList(),
          [
            QappLifecycleState.created,
            QappLifecycleState.started,
            QappLifecycleState.resumed,
          ],
        );
        expect(runner.lastKnownState['created'], isTrue);
        expect(runner.lastKnownState['lastEvent'], 'resume');

        // Pause -> Stop -> Resume cycle
        await runner.dispatchLifecycle(QappLifecycleState.paused, reason: 'bg');
        await runner.dispatchLifecycle(QappLifecycleState.stopped,
            reason: 'bg');
        await runner.dispatchLifecycle(QappLifecycleState.started,
            reason: 'fg');
        await runner.dispatchLifecycle(QappLifecycleState.resumed,
            reason: 'fg');
        expect(runner.lifecycleState, QappLifecycleState.resumed);

        // Simulate updating the package while running -> QappProcessRegistry terminates it gracefully!
        final terminatedCount =
            await QappProcessRegistry.terminateApp('lc_app', reason: 'update');
        expect(terminatedCount, 1);
        expect(QappProcessRegistry.isRunning('lc_app'), isFalse);
        expect(runner.lifecycleState, QappLifecycleState.destroyed);
        expect(terminatedReason, 'update');

        // Verify the entire lifecycle sequence was persisted to disk in storage.json!
        final saved = File('${tmpWork.path}/storage.json').readAsStringSync();
        expect(
          saved,
          contains(
            'create,start,resume,pause,stop,start,resume,pause,stop,destroy:update',
          ),
        );
      },
    );

    test(
      'quds:workdir browses, reads, writes, edits, renames, copies, and deletes files strictly jailed inside app workDir',
      () async {
        final tmpWork = Directory.systemTemp.createTempSync('quds_wd_fs_');
        addTearDown(() {
          if (tmpWork.existsSync()) tmpWork.deleteSync(recursive: true);
        });

        final ws = QudsWorkspace(name: 'wd_app', entryPoint: 'main.quds');
        ws.writeFile('main.quds', '''
use quds:workdir as wd
use quds:ui as ui

render(data: Map) -> Map:
  names = wd.listNames("notes")
  txt = wd.readText("notes/journal.txt") ?? ""
  return ui.page(title: "WD", body: ui.text("{names.length}|{txt}"))

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "create_files":
    wd.mkdir("notes")
    wd.writeText("notes/draft.txt", "Hello")
    wd.appendText("notes/draft.txt", " Quds!")
    wd.copy("notes/draft.txt", "notes/backup.txt")
    wd.rename("notes/draft.txt", "notes/journal.txt")
    wd.writeJson("meta.json", ["a", "b", "c"])
    data["count"] = wd.list("notes").length
    data["exists"] = wd.exists("notes/journal.txt")
  else if action == "delete_backup":
    wd.delete("notes/backup.txt")
    data["count"] = wd.list("notes").length
  else if action == "escape_attempt":
    wd.readText("../outside.txt")
  else if action == "abs_escape":
    wd.writeText("/tmp/pwned.txt", "no")
  return data
''');

        final r1 = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: tmpWork.path,
        );
        final act1 = await r1.dispatchAction('create_files', {}, {});
        expect(act1.ok, isTrue, reason: act1.error);
        expect(act1.state?['count'], 2);
        expect(act1.state?['exists'], isTrue);
        expect(
          File('${tmpWork.path}/notes/journal.txt').readAsStringSync(),
          'Hello Quds!',
        );
        expect(File('${tmpWork.path}/meta.json').existsSync(), isTrue);

        // Path traversal and absolute paths MUST fail safely!
        final esc1 = await r1.dispatchAction('escape_attempt', {}, {});
        expect(esc1.ok, isFalse);
        expect(esc1.error, contains('forbidden'));

        final esc2 = await r1.dispatchAction('abs_escape', {}, {});
        expect(esc2.ok, isFalse);
        expect(esc2.error, contains('escapes'));

        final del = await r1.dispatchAction('delete_backup', {}, {});
        expect(del.ok, isTrue);
        expect(del.state?['count'], 1);
        await r1.dispose();

        // Reopen in fresh Isolate -> workDir files persist on disk!
        final r2 = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: tmpWork.path,
        );
        final ren = await r2.render({});
        expect(ren.ok, isTrue);
        final body = ren.uiTree?['body'] as Map?;
        expect(body?['text'], '1|Hello Quds!');
        await r2.dispose();
      },
    );

    test(
        'QudsAppManifest tags normalize, deduplicate, and round-trip inside signed .qapp bundles',
        () {
      expect(
        QudsAppManifest.parseTagsString(
            '#رياضيات, 3D، #3d ; أدوات ,  رياضيات '),
        equals(['رياضيات', '3D', 'أدوات']),
      );
      final manifest = QudsAppManifest(
        id: 'tagged_demo',
        name: 'Tagged Demo',
        nameAr: 'تطبيق موسوم',
        version: '1.0.0',
        tags: QudsAppManifest.normalizeTags(['#رياضيات', '3D', '3d', 'تعليمي']),
      );
      final pkg = QappPackage.build(
        manifest: manifest,
        files: const {'main.quds': 'x = 1\n'},
      );
      final kp = generateEd25519KeyPair();
      final bytes = QappCodec.encode(pkg, signingSeed: kp.seed);
      final inspected = QappCodec.inspect(bytes);
      expect(inspected.manifest.tags, equals(['رياضيات', '3D', 'تعليمي']));
      final decoded = QappCodec.decode(bytes);
      expect(
          decoded.package.manifest.tags, equals(['رياضيات', '3D', 'تعليمي']));
    });
  });
}
