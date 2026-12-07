import 'dart:io';

import 'package:quds/src/package_lockfile.dart';
import 'package:quds/src/security_auditor.dart';
import 'package:test/test.dart';

void main() {
  group('Wave 2 Pillar 7 — Deterministic quds.lock & Security Auditor', () {
    test(
        'generateQudsLockfile produces deterministic SHA-256 digests and detects tampering',
        () {
      final dir = Directory.systemTemp.createTempSync('quds_lock_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final pubspec = File('${dir.path}/pubspec.yaml')
        ..writeAsStringSync('name: lock_demo\n');
      final libDir = Directory('${dir.path}/lib')..createSync();
      final appFile = File('${libDir.path}/main.quds')
        ..writeAsStringSync('main():\n  print("locked")\n');

      final lock1 = generateQudsLockfile(dir);
      final lock2 = generateQudsLockfile(dir);

      expect(lock1.entries.length, 2);
      expect(lock1.rootDigest, lock2.rootDigest);
      expect(lock1.toJsonString(), lock2.toJsonString());

      // JSON round-trip & clean verification
      final reloaded = QudsLockfile.fromJsonString(lock1.toJsonString());
      expect(verifyQudsLockfile(dir, reloaded), isEmpty);

      // Tamper with appFile -> SHA-256 mismatch
      appFile.writeAsStringSync('main():\n  print("tampered")\n');
      final mismatch = verifyQudsLockfile(dir, reloaded);
      expect(mismatch, hasLength(1));
      expect(mismatch.single, contains('SHA-256 mismatch'));

      // Restore appFile, delete pubspec, add unlocked file
      appFile.writeAsStringSync('main():\n  print("locked")\n');
      pubspec.deleteSync();
      File('${libDir.path}/extra.quds').writeAsStringSync('x = 1\n');
      final drift = verifyQudsLockfile(dir, reloaded);
      expect(drift.any((m) => m.contains('Missing locked file')), isTrue);
      expect(drift.any((m) => m.contains('Unlocked file added')), isTrue);
    });

    test(
        'auditQudsFiles classifies elevated capabilities and clean sandbox files',
        () {
      final dir = Directory.systemTemp.createTempSync('quds_audit_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final cleanFile = File('${dir.path}/pure.quds')..writeAsStringSync('''
use "quds:math" as m
main():
  print(m.sqrt(9))
''');
      final riskyFile = File('${dir.path}/privileged.quds')
        ..writeAsStringSync('''
use "quds:ffi" as ffi
use "dart:io" as io
use "quds:workdir" as wd
use "quds:storage" as kv
use "host:camera" as cam

main():
  print("audit me")
''');

      final cleanReport = auditQudsFiles([cleanFile]);
      expect(cleanReport.filesScanned, 1);
      expect(cleanReport.findings, isEmpty);
      expect(cleanReport.formatSummary(), contains('pure sandbox-safe'));

      final riskyReport = auditQudsFiles([cleanFile, riskyFile]);
      expect(riskyReport.filesScanned, 2);
      expect(riskyReport.highRiskCount, 2);
      expect(riskyReport.mediumRiskCount, 2);
      expect(riskyReport.lowRiskCount, 1);
      expect(
        riskyReport.findings.map((f) => f.capability),
        containsAll([
          'native.ffi',
          'sys.io',
          'fs.workdir',
          'storage.kv',
          'host:camera'
        ]),
      );
      expect(riskyReport.formatSummary(), contains('2 high, 2 medium, 1 low'));
    });
  });
}
