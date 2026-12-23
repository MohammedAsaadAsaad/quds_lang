import 'dart:io';
import 'dart:typed_data';

import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

void main() {
  group('QudsDataBackupCodec (.qbak)', () {
    late Directory tmpRoot;

    setUp(() {
      tmpRoot = Directory.systemTemp.createTempSync('quds_qbak_test_');
    });

    tearDown(() {
      if (tmpRoot.existsSync()) {
        tmpRoot.deleteSync(recursive: true);
      }
    });

    test('encrypted selective export, inspect, tamper rejection & restore', () {
      final app1Dir = Directory('${tmpRoot.path}/src_app1')..createSync();
      final app2Dir = Directory('${tmpRoot.path}/src_app2')..createSync();
      File('${app1Dir.path}/prefs.json')
          .writeAsStringSync('{"city":"Khan Yunis","tasbih":99}');
      Directory('${app1Dir.path}/sub').createSync();
      File('${app1Dir.path}/sub/note.txt').writeAsStringSync('سلام من قدس');
      File('${app2Dir.path}/score.json').writeAsStringSync('{"high":4200}');

      final bytes = QudsDataBackupCodec.exportWorkDirs(
        items: [
          QudsAppDataExportItem(
            packageId: 'org.quds.prayer_times',
            appName: 'مواقيت الصلاة',
            workDirPath: app1Dir.path,
          ),
          QudsAppDataExportItem(
            packageId: 'org.quds.game',
            appName: 'لعبة قدس',
            workDirPath: app2Dir.path,
          ),
        ],
        password: 'Quds#Secret2026',
      );

      final summary = QudsDataBackupCodec.inspect(bytes);
      expect(summary.encrypted, isTrue);
      expect(summary.apps.length, 2);
      expect(summary.apps.first.packageId, 'org.quds.prayer_times');

      // Wrong password must fail cleanly
      final dstDir = Directory('${tmpRoot.path}/dst')..createSync();
      final wrongRes = QudsDataBackupCodec.restore(
        bytes: bytes,
        workDirResolver: (id) => '${dstDir.path}/$id',
        password: 'wrong-password',
      );
      expect(wrongRes.ok, isFalse);

      // Tampering a ciphertext byte must fail HMAC verification
      final tampered = Uint8List.fromList(bytes);
      tampered[tampered.length - 1] ^= 0xFF;
      final tamperRes = QudsDataBackupCodec.restore(
        bytes: tampered,
        workDirResolver: (id) => '${dstDir.path}/$id',
        password: 'Quds#Secret2026',
      );
      expect(tamperRes.ok, isFalse);

      // Selective restore of only org.quds.prayer_times
      final okRes = QudsDataBackupCodec.restore(
        bytes: bytes,
        workDirResolver: (id) => '${dstDir.path}/$id',
        selectedPackageIds: const {'org.quds.prayer_times'},
        password: 'Quds#Secret2026',
      );
      expect(okRes.ok, isTrue);
      expect(okRes.restoredApps, 1);
      expect(okRes.restoredFiles, 2);
      expect(
        File('${dstDir.path}/org.quds.prayer_times/prefs.json')
            .readAsStringSync(),
        '{"city":"Khan Yunis","tasbih":99}',
      );
      expect(
        File('${dstDir.path}/org.quds.prayer_times/sub/note.txt')
            .readAsStringSync(),
        'سلام من قدس',
      );
      expect(Directory('${dstDir.path}/org.quds.game').existsSync(), isFalse);
    });

    test('unencrypted backup roundtrip works without password', () {
      final appDir = Directory('${tmpRoot.path}/plain_src')..createSync();
      File('${appDir.path}/data.txt').writeAsStringSync('plain-ok');

      final bytes = QudsDataBackupCodec.exportWorkDirs(
        items: [
          QudsAppDataExportItem(
            packageId: 'org.quds.plain',
            appName: 'Plain',
            workDirPath: appDir.path,
          ),
        ],
      );
      final summary = QudsDataBackupCodec.inspect(bytes);
      expect(summary.encrypted, isFalse);

      final dst = Directory('${tmpRoot.path}/plain_dst')..createSync();
      final res = QudsDataBackupCodec.restore(
        bytes: bytes,
        workDirResolver: (id) => '${dst.path}/$id',
      );
      expect(res.ok, isTrue);
      expect(
        File('${dst.path}/org.quds.plain/data.txt').readAsStringSync(),
        'plain-ok',
      );
    });
  });
}
