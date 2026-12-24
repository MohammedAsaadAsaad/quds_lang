import 'dart:io';
import 'dart:typed_data';

import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

/// Minimal valid 1x1 PNG bytes (89 50 4E 47 ... IEND) for icon encoding tests.
Uint8List _samplePngBytes() => Uint8List.fromList(const [
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      0x00,
      0x00,
      0x00,
      0x0D,
      0x49,
      0x48,
      0x44,
      0x52,
      0x00,
      0x00,
      0x00,
      0x01,
      0x00,
      0x00,
      0x00,
      0x01,
      0x08,
      0x06,
      0x00,
      0x00,
      0x00,
      0x1F,
      0x15,
      0xC4,
      0x89,
      0x00,
      0x00,
      0x00,
      0x0A,
      0x49,
      0x44,
      0x41,
      0x54,
      0x78,
      0x9C,
      0x63,
      0x00,
      0x01,
      0x00,
      0x00,
      0x05,
      0x00,
      0x01,
      0x0D,
      0x0A,
      0x2D,
      0xB4,
      0x00,
      0x00,
      0x00,
      0x00,
      0x49,
      0x45,
      0x4E,
      0x44,
      0xAE,
      0x42,
      0x60,
      0x82,
    ]);

QudsAppManifest _sampleManifest() => const QudsAppManifest(
      id: 'quds.prayer_times_pro',
      name: 'Prayer Times Pro',
      nameAr: 'مواقيت الصلاة',
      version: '5.5.0',
      description: 'Prayer times & Qibla compass',
      descriptionAr: 'مواقيت الصلاة وبوصلة القبلة',
      author: 'Quds Team',
      entryPoint: 'main.quds',
    );

void main() {
  group('QudsDesktopStandaloneInstaller', () {
    test('canonicalOsAppId produces deterministic cross-platform identifiers',
        () {
      expect(
        QudsDesktopStandaloneInstaller.canonicalOsAppId(
            'quds.prayer_times_pro'),
        equals('dev.quds.qapp.quds_prayer_times_pro'),
      );
      expect(
        QudsDesktopStandaloneInstaller.canonicalOsAppId('123-My App'),
        equals('dev.quds.qapp.q_123_my_app'),
      );
    });

    test(
        'Linux: installs XDG .desktop, hicolor PNG icon, executable wrapper, checks status & uninstalls',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_linux_standalone_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final manifest = _sampleManifest();
      final qappPath = '${tmp.path}/quds.prayer_times_pro.qapp';

      final before = await QudsDesktopStandaloneInstaller.checkInstalled(
        packageId: manifest.id,
        platformOverride: 'linux',
        homeDirOverride: tmp.path,
      );
      expect(before.installed, isFalse);

      final res = await QudsDesktopStandaloneInstaller.install(
        manifest: manifest,
        qappPath: qappPath,
        iconPng: _samplePngBytes(),
        isArabic: true,
        platformOverride: 'linux',
        homeDirOverride: tmp.path,
        playerExecutableOverride: '/usr/local/bin/quds_player',
        runSystemCommands: true,
      );
      expect(res.ok, isTrue);
      expect(res.osAppId, equals('dev.quds.qapp.quds_prayer_times_pro'));

      final desktopFile = File(
        '${tmp.path}/.local/share/applications/dev.quds.qapp.quds_prayer_times_pro.desktop',
      );
      final wrapperFile =
          File('${tmp.path}/.local/bin/quds-app-quds_prayer_times_pro');
      final iconFile = File(
        '${tmp.path}/.local/share/icons/hicolor/256x256/apps/quds-app-quds_prayer_times_pro.png',
      );

      expect(desktopFile.existsSync(), isTrue);
      expect(wrapperFile.existsSync(), isTrue);
      expect(iconFile.existsSync(), isTrue);

      final desktopText = desktopFile.readAsStringSync();
      expect(desktopText, contains('[Desktop Entry]'));
      expect(desktopText, contains('Name=Prayer Times Pro'));
      expect(desktopText, contains('Name[ar]=مواقيت الصلاة'));
      expect(desktopText,
          contains('StartupWMClass=dev.quds.qapp.quds_prayer_times_pro'));
      expect(desktopText, contains('X-Quds-Version=5.5.0'));

      final wrapperText = wrapperFile.readAsStringSync();
      expect(wrapperText, contains('--launch'));
      expect(wrapperText, contains('--app-id'));
      expect(wrapperText, contains('--title'));
      expect(wrapperText, contains('--icon'));

      final after = await QudsDesktopStandaloneInstaller.checkInstalled(
        packageId: manifest.id,
        platformOverride: 'linux',
        homeDirOverride: tmp.path,
      );
      expect(after.installed, isTrue);
      expect(after.versionName, equals('5.5.0'));

      final removed = await QudsDesktopStandaloneInstaller.uninstall(
        packageId: manifest.id,
        platformOverride: 'linux',
        homeDirOverride: tmp.path,
        runSystemCommands: false,
      );
      expect(removed, isTrue);
      expect(desktopFile.existsSync(), isFalse);
      expect(wrapperFile.existsSync(), isFalse);
      expect(iconFile.existsSync(), isFalse);
    });

    test(
        'Windows: generates .ico, AUMID PowerShell installer, HKCU Uninstall registration & uninstaller',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_win_standalone_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final localAppData = '${tmp.path}/Local';
      final appData = '${tmp.path}/Roaming';
      final manifest = _sampleManifest();

      final res = await QudsDesktopStandaloneInstaller.install(
        manifest: manifest,
        qappPath: 'C:\\Users\\Dev\\quds_apps\\prayer.qapp',
        iconPng: _samplePngBytes(),
        isArabic: true,
        platformOverride: 'windows',
        localAppDataOverride: localAppData,
        appDataOverride: appData,
        playerExecutableOverride:
            'C:\\Program Files\\QudsPlayer\\quds_player.exe',
        runSystemCommands: false,
      );
      expect(res.ok, isTrue);
      expect(res.osAppId, equals('dev.quds.qapp.quds_prayer_times_pro'));

      final appDir =
          '$localAppData/QudsPlayer/StandaloneApps/quds_prayer_times_pro';
      final icoFile = File('$appDir/icon.ico');
      final installPs = File('$appDir/install.ps1');
      final uninstallPs = File('$appDir/uninstall.ps1');
      final metaFile = File('$appDir/metadata.json');

      expect(icoFile.existsSync(), isTrue);
      expect(installPs.existsSync(), isTrue);
      expect(uninstallPs.existsSync(), isTrue);
      expect(metaFile.existsSync(), isTrue);

      // Verify valid ICO header (00 00 01 00 01 00)
      final icoBytes = icoFile.readAsBytesSync();
      expect(icoBytes.sublist(0, 6), equals([0, 0, 1, 0, 1, 0]));

      // Verify AUMID stamping & HKCU Uninstall registry registration in install.ps1
      final psText = installPs.readAsStringSync();
      expect(psText, contains('SHGetPropertyStoreFromParsingName'));
      expect(psText, contains('dev.quds.qapp.quds_prayer_times_pro'));
      expect(psText,
          contains('CurrentVersion\\Uninstall\\QudsApp_quds_prayer_times_pro'));
      expect(psText, contains('--app-id'));
      expect(psText, contains('--title'));
      expect(psText, contains('--icon'));

      final status = await QudsDesktopStandaloneInstaller.checkInstalled(
        packageId: manifest.id,
        platformOverride: 'windows',
        localAppDataOverride: localAppData,
      );
      expect(status.installed, isTrue);
      expect(status.versionName, equals('5.5.0'));

      final removed = await QudsDesktopStandaloneInstaller.uninstall(
        packageId: manifest.id,
        platformOverride: 'windows',
        localAppDataOverride: localAppData,
        runSystemCommands: false,
      );
      expect(removed, isTrue);
      expect(Directory(appDir).existsSync(), isFalse);
    });

    test(
        'macOS: creates ~/Applications/<Name>.app bundle with Info.plist, .icns, executable launch & uninstalls',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_mac_standalone_');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final manifest = _sampleManifest();
      final res = await QudsDesktopStandaloneInstaller.install(
        manifest: manifest,
        qappPath: '${tmp.path}/quds.prayer_times_pro.qapp',
        iconPng: _samplePngBytes(),
        isArabic: true,
        platformOverride: 'macos',
        homeDirOverride: tmp.path,
        playerExecutableOverride:
            '/Applications/Quds Player.app/Contents/MacOS/quds_player',
        runSystemCommands: true,
      );
      expect(res.ok, isTrue);
      expect(res.osAppId, equals('dev.quds.qapp.quds_prayer_times_pro'));

      final bundlePath = '${tmp.path}/Applications/مواقيت الصلاة.app';
      final plistFile = File('$bundlePath/Contents/Info.plist');
      final launchFile = File('$bundlePath/Contents/MacOS/launch');
      final icnsFile = File('$bundlePath/Contents/Resources/AppIcon.icns');
      final pngFile = File('$bundlePath/Contents/Resources/AppIcon.png');

      expect(plistFile.existsSync(), isTrue);
      expect(launchFile.existsSync(), isTrue);
      expect(icnsFile.existsSync(), isTrue);
      expect(pngFile.existsSync(), isTrue);

      // Verify valid ICNS header ('icns')
      final icnsBytes = icnsFile.readAsBytesSync();
      expect(String.fromCharCodes(icnsBytes.sublist(0, 4)), equals('icns'));

      final plistText = plistFile.readAsStringSync();
      expect(plistText,
          contains('<string>dev.quds.qapp.quds_prayer_times_pro</string>'));
      expect(plistText, contains('<string>مواقيت الصلاة</string>'));
      expect(plistText, contains('<string>5.5.0</string>'));

      final launchText = launchFile.readAsStringSync();
      expect(launchText, contains('--launch'));
      expect(launchText, contains('--app-id'));
      expect(launchText, contains('--title'));
      expect(launchText, contains('--icon'));

      final status = await QudsDesktopStandaloneInstaller.checkInstalled(
        packageId: manifest.id,
        platformOverride: 'macos',
        homeDirOverride: tmp.path,
      );
      expect(status.installed, isTrue);
      expect(status.installLocation, equals(bundlePath));

      final removed = await QudsDesktopStandaloneInstaller.uninstall(
        packageId: manifest.id,
        platformOverride: 'macos',
        homeDirOverride: tmp.path,
        runSystemCommands: false,
      );
      expect(removed, isTrue);
      expect(Directory(bundlePath).existsSync(), isFalse);
    });
  });
}
