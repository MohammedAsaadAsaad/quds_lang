import 'dart:io';
import 'dart:typed_data';

import 'package:quds/interpreter.dart';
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
  });
}
