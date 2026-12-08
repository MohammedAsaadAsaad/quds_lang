import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:quds/src/toolchain_update.dart';
import 'package:test/test.dart';

void main() {
  group(
      'Point 7 — Smart self-updating Native AOT CLI with SHA-256 verification',
      () {
    test(
        'maps OS names to exact GitHub Release CLI asset names & install paths',
        () {
      expect(
          nativeCliAssetNameForOs(os: 'linux'), equals('Quds-CLI-Linux-x64'));
      expect(nativeCliAssetNameForOs(os: 'macos'), equals('Quds-CLI-macOS'));
      expect(
        nativeCliAssetNameForOs(os: 'windows'),
        equals('Quds-CLI-Windows-x64.exe'),
      );
      expect(
        nativeCliInstallFile(os: 'linux', environment: {'HOME': '/home/dev'})
            ?.path,
        equals('/home/dev/.quds/bin/quds'),
      );
      expect(
        nativeCliInstallFile(
          os: 'windows',
          environment: {'LOCALAPPDATA': r'C:\Users\dev\AppData\Local'},
        )?.path,
        equals(r'C:\Users\dev\AppData\Local\Quds\bin\quds.exe'),
      );
      expect(
        isRunningCompiledAotBinary(
            resolvedExecutable: '/home/dev/.quds/bin/quds'),
        isTrue,
      );
      expect(
        isRunningCompiledAotBinary(
            resolvedExecutable: '/usr/lib/dart/bin/dart'),
        isFalse,
      );
    });

    test('parses single-line and multi-line SHA256SUMS checksum formats', () {
      const digestA =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      const digestB =
          'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

      expect(parseSha256ChecksumText(digestA), equals(digestA));
      expect(
        parseSha256ChecksumText(
          '$digestA  Quds-CLI-Linux-x64\n$digestB  Quds-CLI-macOS\n',
          assetName: 'Quds-CLI-macOS',
        ),
        equals(digestB),
      );
    });

    test(
        'downloads binary from HTTP release server, verifies SHA-256, sets +x, and rejects tampered checksums',
        () async {
      final tmp = await Directory.systemTemp.createTemp('quds_aot_update_');
      final payload = utf8.encode('#!/bin/sh\necho "QUDS_AOT_SELF_UPDATED"\n');
      final goodHash = sha256.convert(payload).toString();
      const badHash =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        await server.close(force: true);
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });

      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/v0.2.1/Quds-CLI-Linux-x64') {
          req.response
            ..statusCode = HttpStatus.ok
            ..add(payload);
        } else if (path == '/v0.2.1/Quds-CLI-Linux-x64.sha256') {
          req.response
            ..statusCode = HttpStatus.ok
            ..write('$goodHash  Quds-CLI-Linux-x64\n');
        } else if (path == '/bad.sha256') {
          req.response
            ..statusCode = HttpStatus.ok
            ..write('$badHash  Quds-CLI-Linux-x64\n');
        } else {
          req.response.statusCode = HttpStatus.notFound;
        }
        await req.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final target = File('${tmp.path}/bin/quds');

      // 1. Valid download + SHA-256 verified install
      final ok = await updateNativeAotCliBinary(
        targetVersion: '0.2.1',
        os: 'linux',
        targetFileOverride: target,
        environment: {'QUDS_AOT_RELEASE_BASE_URL': baseUrl},
        requireChecksum: true,
      );
      expect(ok.success, isTrue, reason: ok.error);
      expect(ok.verifiedChecksum, isTrue);
      expect(ok.sha256Hex, equals(goodHash));
      expect(target.existsSync(), isTrue);
      if (Platform.isLinux || Platform.isMacOS) {
        final run = await Process.run(target.path, const []);
        expect(run.exitCode, equals(0));
        expect('${run.stdout}'.trim(), equals('QUDS_AOT_SELF_UPDATED'));
      }

      // 2. Tampered SHA-256 must fail cleanly and NOT overwrite existing binary
      final tamperedTarget = File('${tmp.path}/bin/quds_tampered');
      final bad = await updateNativeAotCliBinary(
        targetVersion: '0.2.1',
        os: 'linux',
        targetFileOverride: tamperedTarget,
        downloadUrlOverride: '$baseUrl/v0.2.1/Quds-CLI-Linux-x64',
        checksumUrlOverride: '$baseUrl/bad.sha256',
        requireChecksum: true,
      );
      expect(bad.success, isFalse);
      expect(bad.verifiedChecksum, isFalse);
      expect(bad.error, contains('SHA-256 verification failed'));
      expect(tamperedTarget.existsSync(), isFalse);
    });
  });
}
