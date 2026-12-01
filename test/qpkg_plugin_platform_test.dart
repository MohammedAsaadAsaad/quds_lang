import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Milestone 3 — Quds Universal Plugin Platform (.qpkg Signed Plugins)',
      () {
    test(
        'Encodes, signs, verifies, inspects .qpkg packages and rejects tampering or untrusted keys',
        () {
      final trustedKeys = generateEd25519KeyPair();
      final rogueKeys = generateEd25519KeyPair();

      final pkg = QpkgPackage.build(
        manifest: const QudsPluginManifest(
          id: 'discount_engine',
          name: 'Discount Engine',
          version: '1.2.0',
          author: 'Quds Team',
          hooks: ['onPrice'],
          requestedCapabilities: ['host:pricing'],
          priority: 20,
        ),
        files: {
          'main.quds': '''
onPrice(order: Map) -> Map:
  return map:
    "total": order["total"] * 0.85
''',
        },
        assets: {
          'rules.json': Uint8List.fromList(utf8.encode('{"discount":0.15}')),
          'badge.bin': Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]),
        },
        metadata: const {'license': 'MIT'},
      );

      final signedBytes = QpkgCodec.encode(pkg, signingSeed: trustedKeys.seed);
      final inspectTrusted = QpkgCodec.inspect(
        signedBytes,
        trustedPublicKeys: [trustedKeys.publicKey],
      );
      expect(inspectTrusted.manifest.id, 'discount_engine');
      expect(inspectTrusted.isSigned, isTrue);
      expect(inspectTrusted.signatureVerified, isTrue);
      expect(inspectTrusted.trustedSigner, isTrue);
      expect(inspectTrusted.assetPaths, ['badge.bin', 'rules.json']);
      expect(inspectTrusted.metadata['license'], 'MIT');

      // 1-bit tamper in payload must fail SHA-256 verification (QPKG02).
      final tampered = Uint8List.fromList(signedBytes);
      tampered[50] ^= 0x01;
      expect(
        () => QpkgCodec.decode(
          tampered,
          trustedPublicKeys: [trustedKeys.publicKey],
        ),
        throwsA(
          isA<QpkgException>().having((e) => e.code, 'code', 'QPKG02'),
        ),
      );

      // Signed by untrusted key must fail trust store check (QPKG03).
      final rogueBytes = QpkgCodec.encode(pkg, signingSeed: rogueKeys.seed);
      expect(
        () => QpkgCodec.decode(
          rogueBytes,
          trustedPublicKeys: [trustedKeys.publicKey],
        ),
        throwsA(
          isA<QpkgException>().having((e) => e.code, 'code', 'QPKG03'),
        ),
      );

      // Unsigned package rejected when requireSignature=true (QPKG03).
      final unsignedBytes = QpkgCodec.encode(pkg);
      expect(
        () => QpkgCodec.decode(unsignedBytes, requireSignature: true),
        throwsA(
          isA<QpkgException>().having((e) => e.code, 'code', 'QPKG03'),
        ),
      );
    });

    test(
        'QudsPluginHost.loadQpkg enforces trust store, strict capabilities, embedded assets, and atomic rollback-safe hot-swap',
        () async {
      final signer = generateEd25519KeyPair();
      final host = QudsPluginHost(
        trustedPublicKeys: [signer.publicKey],
        requireSignedQpkg: true,
      );
      host.registerCapability(
        (QudsHostModuleBuilder('host:pricing')
              ..function('taxRate', (pos, named, ctx) => 0.20))
            .build(),
      );

      // Plugin A (v1) requests host:pricing and ships a JSON asset.
      Uint8List buildSignedPlugin({
        required String id,
        required String version,
        required int priority,
        required List<String> hooks,
        List<String> caps = const [],
        required String source,
        Map<String, Uint8List> assets = const {},
      }) {
        final pkg = QpkgPackage.build(
          manifest: QudsPluginManifest(
            id: id,
            name: id,
            version: version,
            priority: priority,
            hooks: hooks,
            requestedCapabilities: caps,
          ),
          files: {'main.quds': source},
          assets: assets,
        );
        return QpkgCodec.encode(pkg, signingSeed: signer.seed);
      }

      final taxV1 = buildSignedPlugin(
        id: 'regional_tax',
        version: '1.0.0',
        priority: 10,
        hooks: ['onPrice'],
        caps: ['host:pricing'],
        assets: {
          'config.json': Uint8List.fromList(utf8.encode('{"region":"EU"}')),
        },
        source: '''
use host:pricing as pricing

onPrice(order: Map) -> Map:
  rate = pricing.taxRate()
  return map:
    "total": order["total"] * (1.0 + rate)
    "version": "1.0.0"
''',
      );

      // Strict capability check rejects if host:pricing is NOT granted!
      await expectLater(
        () => host.loadQpkg(
          taxV1,
          grantedCapabilities: const {},
          strictCapabilities: true,
        ),
        throwsA(
          isA<QpkgException>().having((e) => e.code, 'code', 'QPKG06'),
        ),
      );

      // Grant host:pricing -> loads cleanly!
      final resV1 = await host.loadQpkg(
        taxV1,
        grantedCapabilities: const {'host:pricing'},
        strictCapabilities: true,
      );
      expect(resV1.succeeded, isTrue, reason: '${resV1.error}');
      expect(host.qpkgInfoOf('regional_tax')?.trustedSigner, isTrue);
      expect(
        host.getPluginTextAsset('regional_tax', 'config.json'),
        '{"region":"EU"}',
      );
      expect(host.listPluginAssets('regional_tax'), ['config.json']);

      final r1 = await host.dispatchHook(
        'onPrice',
        {'total': 100.0},
        mode: QudsPluginHookMode.waterfall,
      );
      expect((r1.finalValue as Map)['total'], closeTo(120.0, 1e-6));
      expect((r1.finalValue as Map)['version'], '1.0.0');

      // Atomic hot-swap to v2 (adds fixed handling fee of +5).
      final taxV2 = buildSignedPlugin(
        id: 'regional_tax',
        version: '2.0.0',
        priority: 10,
        hooks: ['onPrice'],
        caps: ['host:pricing'],
        source: '''
use host:pricing as pricing

onPrice(order: Map) -> Map:
  rate = pricing.taxRate()
  return map:
    "total": order["total"] * (1.0 + rate) + 5.0
    "version": "2.0.0"
''',
      );
      final resV2 = await host.loadQpkg(
        taxV2,
        grantedCapabilities: const {'host:pricing'},
        strictCapabilities: true,
      );
      expect(resV2.succeeded, isTrue, reason: '${resV2.error}');

      final r2 = await host.dispatchHook(
        'onPrice',
        {'total': 100.0},
        mode: QudsPluginHookMode.waterfall,
      );
      expect((r2.finalValue as Map)['total'], closeTo(125.0, 1e-6));
      expect((r2.finalValue as Map)['version'], '2.0.0');

      // Broken v3 fails to initialize -> atomic rollback preserves live v2!
      final brokenV3 = buildSignedPlugin(
        id: 'regional_tax',
        version: '3.0.0-broken',
        priority: 10,
        hooks: ['onPrice'],
        caps: ['host:pricing'],
        source: 'onPrice(order: Map) -> Map:\n  x = @@@ syntax error\n',
      );
      final resV3 = await host.loadQpkg(
        brokenV3,
        grantedCapabilities: const {'host:pricing'},
        strictCapabilities: true,
      );
      expect(resV3.succeeded, isFalse);

      // v2 is STILL live and serving!
      final rStillV2 = await host.dispatchHook(
        'onPrice',
        {'total': 100.0},
        mode: QudsPluginHookMode.waterfall,
      );
      expect((rStillV2.finalValue as Map)['version'], '2.0.0');
      expect((rStillV2.finalValue as Map)['total'], closeTo(125.0, 1e-6));

      await host.dispose();
    });

    test(
      'CLI end-to-end: quds plugin init -> pack --sign -> inspect --pubkey -> loadQpkg',
      () async {
        final tmp = Directory.systemTemp.createTempSync('quds_qpkg_cli_');
        try {
          final keyPrefix = '${tmp.path}/publisher';
          final pluginDir = '${tmp.path}/my_plugin';
          final qpkgFile = '${tmp.path}/my_plugin.qpkg';

          Future<ProcessResult> runCli(List<String> args) => Process.run(
                Platform.resolvedExecutable,
                ['bin/quds.dart', ...args],
              );

          final kRes = await runCli(['keygen', '-o', keyPrefix]);
          expect(kRes.exitCode, 0, reason: '${kRes.stderr}');

          final initRes = await runCli(
              ['plugin', 'init', 'Demo Transform', '--dir', pluginDir]);
          expect(initRes.exitCode, 0, reason: '${initRes.stderr}');

          final packRes = await runCli([
            'plugin',
            'pack',
            pluginDir,
            '-o',
            qpkgFile,
            '--sign',
            '$keyPrefix.key',
          ]);
          expect(packRes.exitCode, 0, reason: '${packRes.stderr}');
          expect(File(qpkgFile).existsSync(), isTrue);

          final inspectRes = await runCli([
            'plugin',
            'inspect',
            qpkgFile,
            '--pubkey',
            '$keyPrefix.pub',
            '--json',
          ]);
          expect(inspectRes.exitCode, 0, reason: '${inspectRes.stderr}');
          final inspectJson =
              jsonDecode(inspectRes.stdout as String) as Map<String, dynamic>;
          expect(inspectJson['isSigned'], isTrue);
          expect(inspectJson['trustedSigner'], isTrue);
          expect(inspectJson['assetPaths'], ['README.txt']);

          // Load CLI-produced .qpkg directly into QudsPluginHost and invoke hook!
          final pubBytes = decodeBase64UrlStrict(
            File('$keyPrefix.pub').readAsStringSync().trim(),
          );
          final host = QudsPluginHost(
            trustedPublicKeys: [pubBytes],
            requireSignedQpkg: true,
          );
          final loadRes = await host.loadQpkg(
            File(qpkgFile).readAsBytesSync(),
            grantedCapabilities: const {'quds:math'},
            strictCapabilities: true,
          );
          expect(loadRes.succeeded, isTrue, reason: '${loadRes.error}');
          expect(
            host.getPluginTextAsset('demo_transform', 'README.txt'),
            contains('demo_transform'),
          );

          final hookRes = await host.dispatchHook(
            'onTransform',
            {'value': 42},
            mode: QudsPluginHookMode.waterfall,
          );
          expect(hookRes.succeededCount, 1);
          final out = hookRes.finalValue as Map;
          expect(out['value'], 42);
          expect(out['plugin'], 'demo_transform');
          await host.dispose();
        } finally {
          tmp.deleteSync(recursive: true);
        }
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });
}
