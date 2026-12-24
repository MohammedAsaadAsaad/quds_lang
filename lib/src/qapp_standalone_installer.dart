/// **Cross-Platform Desktop Standalone `.qapp` OS App Installer** — 100% Pure Dart.
///
/// Installs any `.qapp` package as a first-class standalone OS application
/// (Chrome PWA / WebAPK style — no runtime duplication, separate taskbar/dock
/// identity, OS app menu entry, and clean OS uninstaller) on:
/// - **Linux**: Freedesktop `.desktop` application + `hicolor` PNG icon +
///   executable `~/.local/bin/quds-app-*` wrapper + `StartupWMClass` matching.
/// - **Windows**: Start Menu & Desktop `.lnk` launchers stamped with a unique
///   `System.AppUserModel.ID` (`dev.quds.qapp.<id>`) + genuine `.ico` icon +
///   `HKCU\...\Uninstall\QudsApp_<id>` registration (appears in Windows Settings
///   -> Installed Apps with native Uninstall!).
/// - **macOS**: Genuine `~/Applications/<Name>.app` bundle with `Info.plist`,
///   `AppIcon.icns`, executable `Contents/MacOS/launch`, and LaunchServices
///   registration (`lsregister`).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'interpreter/qapp_format.dart';
import 'qapp_os_integration.dart';

/// Installation status of a `.qapp` registered as a standalone OS application.
class QudsStandaloneOsStatus {
  const QudsStandaloneOsStatus({
    required this.installed,
    required this.osAppId,
    this.installLocation = '',
    this.versionName = '',
  });

  final bool installed;
  final String osAppId;
  final String installLocation;
  final String versionName;
}

/// Outcome of installing or updating a `.qapp` as a standalone OS application.
class QudsStandaloneOsResult {
  const QudsStandaloneOsResult({
    required this.ok,
    required this.osAppId,
    this.installLocation = '',
    this.createdPaths = const <String>[],
    required this.message,
  });

  final bool ok;
  final String osAppId;
  final String installLocation;
  final List<String> createdPaths;
  final String message;
}

/// Pure-Dart standalone `.qapp` installer for Linux, Windows, and macOS.
abstract final class QudsDesktopStandaloneInstaller {
  /// Produces the canonical OS application identifier (`dev.quds.qapp.<safe>`)
  /// shared across Android, Linux (`StartupWMClass` & `.desktop`), Windows
  /// (`AppUserModelID`), and macOS (`CFBundleIdentifier`).
  static String canonicalOsAppId(String qappId) {
    final safe = _sanitizeSlug(qappId);
    return 'dev.quds.qapp.$safe';
  }

  static String _sanitizeSlug(String qappId) {
    final sb = StringBuffer();
    for (final code in qappId.trim().toLowerCase().codeUnits) {
      final isLower = code >= 97 && code <= 122;
      final isDigit = code >= 48 && code <= 57;
      sb.write((isLower || isDigit) ? String.fromCharCode(code) : '_');
    }
    var suffix = sb.toString().replaceAll(RegExp(r'^_+|_+$'), '');
    if (suffix.isEmpty) suffix = 'app';
    if (suffix.length > 60) {
      suffix = suffix.substring(0, 60).replaceAll(RegExp(r'_+$'), '');
    }
    if (suffix.isEmpty ||
        suffix.codeUnitAt(0) < 97 ||
        suffix.codeUnitAt(0) > 122) {
      suffix = 'q_$suffix';
    }
    return suffix;
  }

  static String _sanitizeFileName(String raw, String fallback) {
    final cleaned = raw
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? fallback : cleaned;
  }

  static String _resolveHomeDir(String? override) {
    if (override != null && override.isNotEmpty) return override;
    final env = Platform.environment;
    return env['HOME'] ?? env['USERPROFILE'] ?? Directory.systemTemp.path;
  }

  static String _resolvePlayerExe(String? override) {
    if (override != null && override.isNotEmpty) return override;
    final exe = Platform.resolvedExecutable;
    if (exe.isNotEmpty) return exe;
    return Platform.isWindows ? 'quds_player.exe' : 'quds_player';
  }

  static String _shEscape(String value) =>
      "'${value.replaceAll("'", "'\"'\"'")}'";

  static String _psSingleQuote(String value) =>
      "'${value.replaceAll("'", "''")}'";

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  // ---------------------------------------------------------------------------
  // Unified Dispatcher
  // ---------------------------------------------------------------------------

  static Future<QudsStandaloneOsStatus> checkInstalled({
    required String packageId,
    String? platformOverride,
    String? homeDirOverride,
    String? localAppDataOverride,
  }) async {
    final os = (platformOverride ?? Platform.operatingSystem).toLowerCase();
    if (os == 'linux') {
      return checkLinux(
        packageId: packageId,
        homeDirOverride: homeDirOverride,
      );
    }
    if (os == 'windows') {
      return checkWindows(
        packageId: packageId,
        localAppDataOverride: localAppDataOverride,
      );
    }
    if (os == 'macos') {
      return checkMacOS(
        packageId: packageId,
        homeDirOverride: homeDirOverride,
      );
    }
    return QudsStandaloneOsStatus(
      installed: false,
      osAppId: canonicalOsAppId(packageId),
    );
  }

  static Future<QudsStandaloneOsResult> install({
    required QudsAppManifest manifest,
    required String qappPath,
    Uint8List? iconPng,
    bool isArabic = true,
    String? platformOverride,
    String? homeDirOverride,
    String? localAppDataOverride,
    String? appDataOverride,
    String? playerExecutableOverride,
    bool runSystemCommands = true,
  }) async {
    final os = (platformOverride ?? Platform.operatingSystem).toLowerCase();
    if (os == 'linux') {
      return installLinux(
        manifest: manifest,
        qappPath: qappPath,
        iconPng: iconPng,
        isArabic: isArabic,
        homeDirOverride: homeDirOverride,
        playerExecutableOverride: playerExecutableOverride,
        runSystemCommands: runSystemCommands,
      );
    }
    if (os == 'windows') {
      return installWindows(
        manifest: manifest,
        qappPath: qappPath,
        iconPng: iconPng,
        isArabic: isArabic,
        localAppDataOverride: localAppDataOverride,
        appDataOverride: appDataOverride,
        playerExecutableOverride: playerExecutableOverride,
        runSystemCommands: runSystemCommands,
      );
    }
    if (os == 'macos') {
      return installMacOS(
        manifest: manifest,
        qappPath: qappPath,
        iconPng: iconPng,
        isArabic: isArabic,
        homeDirOverride: homeDirOverride,
        playerExecutableOverride: playerExecutableOverride,
        runSystemCommands: runSystemCommands,
      );
    }
    return QudsStandaloneOsResult(
      ok: false,
      osAppId: canonicalOsAppId(manifest.id),
      message: isArabic
          ? 'تثبيت التطبيق المستقل غير مدعوم على نظام $os.'
          : 'Standalone OS app installation is not supported on $os.',
    );
  }

  static Future<bool> uninstall({
    required String packageId,
    String? platformOverride,
    String? homeDirOverride,
    String? localAppDataOverride,
    bool runSystemCommands = true,
  }) async {
    final os = (platformOverride ?? Platform.operatingSystem).toLowerCase();
    if (os == 'linux') {
      return uninstallLinux(
        packageId: packageId,
        homeDirOverride: homeDirOverride,
        runSystemCommands: runSystemCommands,
      );
    }
    if (os == 'windows') {
      return uninstallWindows(
        packageId: packageId,
        localAppDataOverride: localAppDataOverride,
        runSystemCommands: runSystemCommands,
      );
    }
    if (os == 'macos') {
      return uninstallMacOS(
        packageId: packageId,
        homeDirOverride: homeDirOverride,
        runSystemCommands: runSystemCommands,
      );
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // 1. LINUX (Freedesktop XDG .desktop + hicolor icon + ~/.local/bin wrapper)
  // ---------------------------------------------------------------------------

  static Future<QudsStandaloneOsStatus> checkLinux({
    required String packageId,
    String? homeDirOverride,
  }) async {
    final home = _resolveHomeDir(homeDirOverride);
    final osAppId = canonicalOsAppId(packageId);
    final desktopFile =
        File('$home/.local/share/applications/$osAppId.desktop');
    if (!desktopFile.existsSync()) {
      return QudsStandaloneOsStatus(installed: false, osAppId: osAppId);
    }
    var ver = '';
    try {
      for (final line in desktopFile.readAsLinesSync()) {
        if (line.startsWith('X-Quds-Version=')) {
          ver = line.substring('X-Quds-Version='.length).trim();
          break;
        }
      }
    } catch (_) {}
    return QudsStandaloneOsStatus(
      installed: true,
      osAppId: osAppId,
      installLocation: desktopFile.path,
      versionName: ver,
    );
  }

  static Future<QudsStandaloneOsResult> installLinux({
    required QudsAppManifest manifest,
    required String qappPath,
    Uint8List? iconPng,
    bool isArabic = true,
    String? homeDirOverride,
    String? playerExecutableOverride,
    bool runSystemCommands = true,
  }) async {
    final home = _resolveHomeDir(homeDirOverride);
    final exe = _resolvePlayerExe(playerExecutableOverride);
    final slug = _sanitizeSlug(manifest.id);
    final osAppId = canonicalOsAppId(manifest.id);
    final displayName = manifest.displayName(isArabic: isArabic);
    final created = <String>[];

    final appsDir = Directory('$home/.local/share/applications')
      ..createSync(recursive: true);
    final binDir = Directory('$home/.local/bin')..createSync(recursive: true);
    final iconsDir = Directory('$home/.local/share/icons/hicolor/256x256/apps')
      ..createSync(recursive: true);

    var iconValue = 'application-x-executable';
    var iconFilePath = '';
    if (iconPng != null && iconPng.isNotEmpty) {
      final iconFile = File('${iconsDir.path}/quds-app-$slug.png');
      iconFile.writeAsBytesSync(iconPng, flush: true);
      iconFilePath = iconFile.path;
      iconValue = iconFile.path;
      created.add(iconFile.path);
    }

    final wrapperFile = File('${binDir.path}/quds-app-$slug');
    final iconArg =
        iconFilePath.isNotEmpty ? ' --icon ${_shEscape(iconFilePath)}' : '';
    final wrapperContent = '#!/bin/sh\n'
        'exec ${_shEscape(exe)} '
        '--launch ${_shEscape(qappPath)} '
        '--app-id ${_shEscape(manifest.id)} '
        '--title ${_shEscape(displayName)}'
        '$iconArg "\$@"\n';
    wrapperFile.writeAsStringSync(wrapperContent, flush: true);
    created.add(wrapperFile.path);

    if (runSystemCommands && !Platform.isWindows) {
      try {
        await Process.run('chmod', ['755', wrapperFile.path]);
      } catch (_) {}
    }

    final cat = manifest.category == 'game' ? 'Game;' : 'Utility;';
    final nameEn =
        manifest.name.trim().isNotEmpty ? manifest.name.trim() : displayName;
    final nameArLine = manifest.nameAr.trim().isNotEmpty
        ? 'Name[ar]=${manifest.nameAr.trim()}\n'
        : '';
    final descEn = manifest.description.trim().isNotEmpty
        ? manifest.description.trim()
        : 'Quds Standalone Application';
    final descArLine = manifest.descriptionAr.trim().isNotEmpty
        ? 'Comment[ar]=${manifest.descriptionAr.trim()}\n'
        : '';

    final desktopContent = '[Desktop Entry]\n'
        'Type=Application\n'
        'Version=1.0\n'
        'Name=$nameEn\n'
        '$nameArLine'
        'Comment=$descEn\n'
        '$descArLine'
        'Exec="${wrapperFile.path}"\n'
        'TryExec=${wrapperFile.path}\n'
        'Icon=$iconValue\n'
        'Terminal=${manifest.hostType == QudsRuntimeType.core ? 'true' : 'false'}\n'
        'Categories=$cat\n'
        'StartupNotify=true\n'
        'StartupWMClass=$osAppId\n'
        'X-Quds-Package-Id=${manifest.id}\n'
        'X-Quds-Version=${manifest.version}\n';

    final desktopFile = File('${appsDir.path}/$osAppId.desktop');
    desktopFile.writeAsStringSync(desktopContent, flush: true);
    created.add(desktopFile.path);

    if (runSystemCommands && Platform.isLinux) {
      try {
        await Process.run('chmod', ['644', desktopFile.path]);
      } catch (_) {}
      try {
        await Process.run('update-desktop-database', [appsDir.path]);
      } catch (_) {}
      try {
        await Process.run(
          'gtk-update-icon-cache',
          ['-f', '-t', '$home/.local/share/icons/hicolor'],
        );
      } catch (_) {}
    }

    return QudsStandaloneOsResult(
      ok: true,
      osAppId: osAppId,
      installLocation: desktopFile.path,
      createdPaths: created,
      message: isArabic
          ? 'تم تثبيت «$displayName» كتطبيق لينكس مستقل في قائمة التطبيقات!'
          : 'Installed "$displayName" as a standalone Linux application!',
    );
  }

  static Future<bool> uninstallLinux({
    required String packageId,
    String? homeDirOverride,
    bool runSystemCommands = true,
  }) async {
    final home = _resolveHomeDir(homeDirOverride);
    final slug = _sanitizeSlug(packageId);
    final osAppId = canonicalOsAppId(packageId);
    var removedAny = false;

    for (final path in [
      '$home/.local/share/applications/$osAppId.desktop',
      '$home/.local/bin/quds-app-$slug',
      '$home/.local/share/icons/hicolor/256x256/apps/quds-app-$slug.png',
    ]) {
      final f = File(path);
      if (f.existsSync()) {
        f.deleteSync();
        removedAny = true;
      }
    }

    if (runSystemCommands && Platform.isLinux) {
      try {
        await Process.run(
          'update-desktop-database',
          ['$home/.local/share/applications'],
        );
      } catch (_) {}
    }
    return removedAny;
  }

  // ---------------------------------------------------------------------------
  // 2. WINDOWS (Start Menu + Desktop .lnk with AUMID + HKCU Uninstall Registry)
  // ---------------------------------------------------------------------------

  static String _resolveWindowsLocalAppData(String? override) {
    if (override != null && override.isNotEmpty) return override;
    final env = Platform.environment;
    return env['LOCALAPPDATA'] ??
        '${env['USERPROFILE'] ?? Directory.systemTemp.path}\\AppData\\Local';
  }

  static String _resolveWindowsAppData(String? override) {
    if (override != null && override.isNotEmpty) return override;
    final env = Platform.environment;
    return env['APPDATA'] ??
        '${env['USERPROFILE'] ?? Directory.systemTemp.path}\\AppData\\Roaming';
  }

  static Future<QudsStandaloneOsStatus> checkWindows({
    required String packageId,
    String? localAppDataOverride,
  }) async {
    final localAppData = _resolveWindowsLocalAppData(localAppDataOverride);
    final slug = _sanitizeSlug(packageId);
    final osAppId = canonicalOsAppId(packageId);
    final sep = localAppData.contains('\\') ? '\\' : Platform.pathSeparator;
    final metaFile = File(
      '$localAppData${sep}QudsPlayer${sep}StandaloneApps$sep$slug${sep}metadata.json',
    );
    if (!metaFile.existsSync()) {
      return QudsStandaloneOsStatus(installed: false, osAppId: osAppId);
    }
    var ver = '';
    var loc = metaFile.parent.path;
    try {
      final decoded = jsonDecode(metaFile.readAsStringSync());
      if (decoded is Map) {
        ver = '${decoded['version'] ?? ''}';
        final lnk = '${decoded['startMenuLnk'] ?? ''}';
        if (lnk.isNotEmpty) loc = lnk;
      }
    } catch (_) {}
    return QudsStandaloneOsStatus(
      installed: true,
      osAppId: osAppId,
      installLocation: loc,
      versionName: ver,
    );
  }

  static Future<QudsStandaloneOsResult> installWindows({
    required QudsAppManifest manifest,
    required String qappPath,
    Uint8List? iconPng,
    bool isArabic = true,
    String? localAppDataOverride,
    String? appDataOverride,
    String? playerExecutableOverride,
    bool runSystemCommands = true,
  }) async {
    final localAppData = _resolveWindowsLocalAppData(localAppDataOverride);
    final appData = _resolveWindowsAppData(appDataOverride);
    final exe = _resolvePlayerExe(playerExecutableOverride);
    final slug = _sanitizeSlug(manifest.id);
    final osAppId = canonicalOsAppId(manifest.id);
    final displayName = manifest.displayName(isArabic: isArabic);
    final safeName = _sanitizeFileName(displayName, slug);
    final sep = localAppData.contains('\\') ? '\\' : Platform.pathSeparator;
    final created = <String>[];

    final appDir = Directory(
      '$localAppData${sep}QudsPlayer${sep}StandaloneApps$sep$slug',
    )..createSync(recursive: true);

    var icoPath = '';
    if (iconPng != null && iconPng.isNotEmpty) {
      final icoFile = File('${appDir.path}${sep}icon.ico');
      icoFile.writeAsBytesSync(encodePngAsWindowsIco(iconPng), flush: true);
      icoPath = icoFile.path;
      created.add(icoFile.path);
    }

    final startMenuDir =
        '$appData\\Microsoft\\Windows\\Start Menu\\Programs\\Quds Apps';
    final startMenuLnk = '$startMenuDir\\$safeName.lnk';
    final uninstallRegPath =
        'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\QudsApp_$slug';

    final uninstallScript = File('${appDir.path}${sep}uninstall.ps1');
    uninstallScript.writeAsStringSync(
      _buildWindowsUninstallPowerShell(
        startMenuLnk: startMenuLnk,
        desktopFileName: '$safeName.lnk',
        uninstallRegPath: uninstallRegPath,
        appDirPath: appDir.path,
      ),
      flush: true,
    );
    created.add(uninstallScript.path);

    final launchArgs = _buildWindowsLaunchArgs(
      qappPath: qappPath,
      packageId: manifest.id,
      title: displayName,
      icoPath: icoPath,
    );

    final installScript = File('${appDir.path}${sep}install.ps1');
    installScript.writeAsStringSync(
      _buildWindowsInstallPowerShell(
        displayName: displayName,
        version: manifest.version,
        publisher: manifest.author.trim().isNotEmpty
            ? manifest.author.trim()
            : 'Quds Runtime',
        description: manifest.description.trim().isNotEmpty
            ? manifest.description.trim()
            : displayName,
        playerExe: exe,
        arguments: launchArgs,
        icoPath: icoPath,
        aumid: osAppId,
        startMenuDir: startMenuDir,
        startMenuLnk: startMenuLnk,
        desktopFileName: '$safeName.lnk',
        uninstallRegPath: uninstallRegPath,
        uninstallScriptPath: uninstallScript.path,
      ),
      flush: true,
    );
    created.add(installScript.path);

    final metaFile = File('${appDir.path}${sep}metadata.json');
    metaFile.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'packageId': manifest.id,
        'osAppId': osAppId,
        'displayName': displayName,
        'version': manifest.version,
        'qappPath': qappPath,
        'icoPath': icoPath,
        'startMenuLnk': startMenuLnk,
        'uninstallRegPath': uninstallRegPath,
        'uninstallScript': uninstallScript.path,
        'installedAt': DateTime.now().toUtc().toIso8601String(),
      }),
      flush: true,
    );
    created.add(metaFile.path);

    if (runSystemCommands && Platform.isWindows) {
      final res = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          installScript.path,
        ],
      );
      if (res.exitCode != 0) {
        return QudsStandaloneOsResult(
          ok: false,
          osAppId: osAppId,
          installLocation: appDir.path,
          createdPaths: created,
          message: isArabic
              ? 'تعذّر إكمال تثبيت تطبيق ويندوز: ${res.stderr}'
              : 'Windows standalone install failed: ${res.stderr}',
        );
      }
    }

    return QudsStandaloneOsResult(
      ok: true,
      osAppId: osAppId,
      installLocation: startMenuLnk,
      createdPaths: created,
      message: isArabic
          ? 'تم تثبيت «$displayName» كتطبيق ويندوز مستقل (قائمة ابدأ + سطح المكتب + التطبيقات المثبّتة)!'
          : 'Installed "$displayName" as a standalone Windows app (Start Menu, Desktop & Installed Apps)!',
    );
  }

  static Future<bool> uninstallWindows({
    required String packageId,
    String? localAppDataOverride,
    bool runSystemCommands = true,
  }) async {
    final localAppData = _resolveWindowsLocalAppData(localAppDataOverride);
    final slug = _sanitizeSlug(packageId);
    final sep = localAppData.contains('\\') ? '\\' : Platform.pathSeparator;
    final appDir = Directory(
      '$localAppData${sep}QudsPlayer${sep}StandaloneApps$sep$slug',
    );
    if (!appDir.existsSync()) return false;

    final uninstallScript = File('${appDir.path}${sep}uninstall.ps1');
    if (runSystemCommands &&
        Platform.isWindows &&
        uninstallScript.existsSync()) {
      try {
        await Process.run(
          'powershell.exe',
          [
            '-NoProfile',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            uninstallScript.path,
          ],
        );
      } catch (_) {}
    }
    if (appDir.existsSync()) {
      appDir.deleteSync(recursive: true);
    }
    return true;
  }

  static String _buildWindowsLaunchArgs({
    required String qappPath,
    required String packageId,
    required String title,
    required String icoPath,
  }) {
    String q(String s) => '"${s.replaceAll('"', '\\"')}"';
    final parts = <String>[
      '--launch',
      q(qappPath),
      '--app-id',
      q(packageId),
      '--title',
      q(title),
    ];
    if (icoPath.isNotEmpty) {
      parts.addAll(['--icon', q(icoPath)]);
    }
    return parts.join(' ');
  }

  static String _buildWindowsInstallPowerShell({
    required String displayName,
    required String version,
    required String publisher,
    required String description,
    required String playerExe,
    required String arguments,
    required String icoPath,
    required String aumid,
    required String startMenuDir,
    required String startMenuLnk,
    required String desktopFileName,
    required String uninstallRegPath,
    required String uninstallScriptPath,
  }) {
    return '''
\$ErrorActionPreference = 'Stop'
\$StartMenuDir = ${_psSingleQuote(startMenuDir)}
if (-not (Test-Path \$StartMenuDir)) { New-Item -ItemType Directory -Path \$StartMenuDir -Force | Out-Null }

\$DesktopDir = [Environment]::GetFolderPath('Desktop')
\$StartMenuLnk = ${_psSingleQuote(startMenuLnk)}
\$DesktopLnk = Join-Path \$DesktopDir ${_psSingleQuote(desktopFileName)}
\$TargetExe = ${_psSingleQuote(playerExe)}
\$LaunchArgs = ${_psSingleQuote(arguments)}
\$IconPath = ${_psSingleQuote(icoPath)}
\$Aumid = ${_psSingleQuote(aumid)}
\$Desc = ${_psSingleQuote(description)}

\$WshShell = New-Object -ComObject WScript.Shell
foreach (\$lnkPath in @(\$StartMenuLnk, \$DesktopLnk)) {
  \$sc = \$WshShell.CreateShortcut(\$lnkPath)
  \$sc.TargetPath = \$TargetExe
  \$sc.Arguments = \$LaunchArgs
  \$sc.Description = \$Desc
  if (\$IconPath -and (Test-Path \$IconPath)) {
    \$sc.IconLocation = "\$IconPath,0"
  }
  \$sc.Save()
}

# Stamp System.AppUserModel.ID onto shortcuts so Windows Taskbar groups this app independently
try {
  Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class QudsShortcutAumid {
  [StructLayout(LayoutKind.Sequential, Pack = 4)]
  public struct PROPERTYKEY {
    public Guid fmtid;
    public uint pid;
  }

  [StructLayout(LayoutKind.Explicit)]
  public struct PROPVARIANT {
    [FieldOffset(0)] public ushort vt;
    [FieldOffset(8)] public IntPtr ptr;
  }

  [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IPropertyStore {
    int GetCount(out uint cProps);
    int GetAt(uint iProp, out PROPERTYKEY pkey);
    int GetValue(ref PROPERTYKEY key, out PROPVARIANT pv);
    int SetValue(ref PROPERTYKEY key, ref PROPVARIANT pv);
    int Commit();
  }

  [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
  private static extern int SHGetPropertyStoreFromParsingName(
      string pszPath, IntPtr pbc, uint flags, ref Guid riid, out IPropertyStore ppv);

  [DllImport("ole32.dll")]
  private static extern int PropVariantClear(ref PROPVARIANT pvar);

  public static void SetAumid(string lnkPath, string aumid) {
    Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
    IPropertyStore store;
    int hr = SHGetPropertyStoreFromParsingName(lnkPath, IntPtr.Zero, 2, ref iid, out store);
    if (hr != 0 || store == null) return;
    PROPERTYKEY key = new PROPERTYKEY {
      fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"),
      pid = 5
    };
    PROPVARIANT pv = new PROPVARIANT {
      vt = 31, // VT_LPWSTR
      ptr = Marshal.StringToCoTaskMemUni(aumid)
    };
    try {
      store.SetValue(ref key, ref pv);
      store.Commit();
    } finally {
      PropVariantClear(ref pv);
      Marshal.ReleaseComObject(store);
    }
  }
}
"@ -ErrorAction SilentlyContinue
  [QudsShortcutAumid]::SetAumid(\$StartMenuLnk, \$Aumid)
  [QudsShortcutAumid]::SetAumid(\$DesktopLnk, \$Aumid)
} catch {}

# Register in HKCU Uninstall so the app appears natively in Windows Settings -> Installed Apps
\$RegPath = ${_psSingleQuote(uninstallRegPath)}
if (-not (Test-Path \$RegPath)) { New-Item -Path \$RegPath -Force | Out-Null }
Set-ItemProperty -Path \$RegPath -Name 'DisplayName' -Value ${_psSingleQuote(displayName)}
Set-ItemProperty -Path \$RegPath -Name 'DisplayVersion' -Value ${_psSingleQuote(version)}
Set-ItemProperty -Path \$RegPath -Name 'Publisher' -Value ${_psSingleQuote(publisher)}
if (\$IconPath -and (Test-Path \$IconPath)) {
  Set-ItemProperty -Path \$RegPath -Name 'DisplayIcon' -Value \$IconPath
}
\$UninstCmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"${uninstallScriptPath.replaceAll('"', '`"')}`""
Set-ItemProperty -Path \$RegPath -Name 'UninstallString' -Value \$UninstCmd
Set-ItemProperty -Path \$RegPath -Name 'QuietUninstallString' -Value \$UninstCmd
Set-ItemProperty -Path \$RegPath -Name 'NoModify' -Type DWord -Value 1
Set-ItemProperty -Path \$RegPath -Name 'NoRepair' -Type DWord -Value 1
''';
  }

  static String _buildWindowsUninstallPowerShell({
    required String startMenuLnk,
    required String desktopFileName,
    required String uninstallRegPath,
    required String appDirPath,
  }) {
    return '''
\$ErrorActionPreference = 'SilentlyContinue'
\$StartMenuLnk = ${_psSingleQuote(startMenuLnk)}
\$DesktopLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) ${_psSingleQuote(desktopFileName)}
if (Test-Path \$StartMenuLnk) { Remove-Item -Force \$StartMenuLnk }
if (Test-Path \$DesktopLnk) { Remove-Item -Force \$DesktopLnk }
\$RegPath = ${_psSingleQuote(uninstallRegPath)}
if (Test-Path \$RegPath) { Remove-Item -Recurse -Force \$RegPath }
\$AppDir = ${_psSingleQuote(appDirPath)}
if (Test-Path \$AppDir) { Remove-Item -Recurse -Force \$AppDir }
''';
  }

  // ---------------------------------------------------------------------------
  // 3. macOS (Native ~/Applications/<Name>.app Bundle + AppIcon.icns + lsregister)
  // ---------------------------------------------------------------------------

  static File _macMetaFile(String home, String slug) => File(
        '$home/Library/Application Support/QudsPlayer/standalone/$slug.json',
      );

  static Future<QudsStandaloneOsStatus> checkMacOS({
    required String packageId,
    String? homeDirOverride,
  }) async {
    final home = _resolveHomeDir(homeDirOverride);
    final slug = _sanitizeSlug(packageId);
    final osAppId = canonicalOsAppId(packageId);
    final meta = _macMetaFile(home, slug);
    if (!meta.existsSync()) {
      return QudsStandaloneOsStatus(installed: false, osAppId: osAppId);
    }
    try {
      final decoded = jsonDecode(meta.readAsStringSync());
      if (decoded is Map) {
        final bundlePath = '${decoded['bundlePath'] ?? ''}';
        final ver = '${decoded['version'] ?? ''}';
        if (bundlePath.isNotEmpty && Directory(bundlePath).existsSync()) {
          return QudsStandaloneOsStatus(
            installed: true,
            osAppId: osAppId,
            installLocation: bundlePath,
            versionName: ver,
          );
        }
      }
    } catch (_) {}
    return QudsStandaloneOsStatus(installed: false, osAppId: osAppId);
  }

  static Future<QudsStandaloneOsResult> installMacOS({
    required QudsAppManifest manifest,
    required String qappPath,
    Uint8List? iconPng,
    bool isArabic = true,
    String? homeDirOverride,
    String? playerExecutableOverride,
    bool runSystemCommands = true,
  }) async {
    final home = _resolveHomeDir(homeDirOverride);
    final exe = _resolvePlayerExe(playerExecutableOverride);
    final slug = _sanitizeSlug(manifest.id);
    final osAppId = canonicalOsAppId(manifest.id);
    final displayName = manifest.displayName(isArabic: isArabic);
    final safeName = _sanitizeFileName(displayName, slug);
    final created = <String>[];

    // If previously installed under a different display name, remove old bundle cleanly
    final meta = _macMetaFile(home, slug);
    if (meta.existsSync()) {
      try {
        final prev = jsonDecode(meta.readAsStringSync());
        if (prev is Map) {
          final oldPath = '${prev['bundlePath'] ?? ''}';
          if (oldPath.isNotEmpty &&
              oldPath != '$home/Applications/$safeName.app' &&
              Directory(oldPath).existsSync()) {
            Directory(oldPath).deleteSync(recursive: true);
          }
        }
      } catch (_) {}
    }

    final bundleDir = Directory('$home/Applications/$safeName.app')
      ..createSync(recursive: true);
    final macOsDir = Directory('${bundleDir.path}/Contents/MacOS')
      ..createSync(recursive: true);
    final resDir = Directory('${bundleDir.path}/Contents/Resources')
      ..createSync(recursive: true);

    var iconPngPath = '';
    if (iconPng != null && iconPng.isNotEmpty) {
      final icnsFile = File('${resDir.path}/AppIcon.icns');
      icnsFile.writeAsBytesSync(encodePngAsMacIcns(iconPng), flush: true);
      created.add(icnsFile.path);

      final pngFile = File('${resDir.path}/AppIcon.png');
      pngFile.writeAsBytesSync(iconPng, flush: true);
      iconPngPath = pngFile.path;
      created.add(pngFile.path);
    }

    final plistFile = File('${bundleDir.path}/Contents/Info.plist');
    plistFile.writeAsStringSync(
      '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>launch</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon.icns</string>
  <key>CFBundleIdentifier</key>
  <string>${_xmlEscape(osAppId)}</string>
  <key>CFBundleName</key>
  <string>${_xmlEscape(displayName)}</string>
  <key>CFBundleDisplayName</key>
  <string>${_xmlEscape(displayName)}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${_xmlEscape(manifest.version)}</string>
  <key>CFBundleVersion</key>
  <string>${_xmlEscape(manifest.version)}</string>
  <key>LSMinimumSystemVersion</key>
  <string>11.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>QudsPackageId</key>
  <string>${_xmlEscape(manifest.id)}</string>
</dict>
</plist>
''',
      flush: true,
    );
    created.add(plistFile.path);

    final launchFile = File('${macOsDir.path}/launch');
    final iconArg =
        iconPngPath.isNotEmpty ? ' --icon ${_shEscape(iconPngPath)}' : '';
    launchFile.writeAsStringSync(
      '#!/bin/sh\n'
      'exec ${_shEscape(exe)} '
      '--launch ${_shEscape(qappPath)} '
      '--app-id ${_shEscape(manifest.id)} '
      '--title ${_shEscape(displayName)}'
      '$iconArg "\$@"\n',
      flush: true,
    );
    created.add(launchFile.path);

    meta.parent.createSync(recursive: true);
    meta.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'packageId': manifest.id,
        'osAppId': osAppId,
        'displayName': displayName,
        'version': manifest.version,
        'bundlePath': bundleDir.path,
        'installedAt': DateTime.now().toUtc().toIso8601String(),
      }),
      flush: true,
    );
    created.add(meta.path);

    if (runSystemCommands && !Platform.isWindows) {
      try {
        await Process.run('chmod', ['755', launchFile.path]);
      } catch (_) {}
      if (Platform.isMacOS) {
        try {
          await Process.run(
            '/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister',
            ['-f', bundleDir.path],
          );
        } catch (_) {}
      }
    }

    return QudsStandaloneOsResult(
      ok: true,
      osAppId: osAppId,
      installLocation: bundleDir.path,
      createdPaths: created,
      message: isArabic
          ? 'تم تثبيت «$displayName» كتطبيق macOS مستقل في مجلد التطبيقات (~/Applications)!'
          : 'Installed "$displayName" as a standalone macOS .app in ~/Applications!',
    );
  }

  static Future<bool> uninstallMacOS({
    required String packageId,
    String? homeDirOverride,
    bool runSystemCommands = true,
  }) async {
    final home = _resolveHomeDir(homeDirOverride);
    final slug = _sanitizeSlug(packageId);
    final meta = _macMetaFile(home, slug);
    var removed = false;
    if (meta.existsSync()) {
      try {
        final decoded = jsonDecode(meta.readAsStringSync());
        if (decoded is Map) {
          final bundlePath = '${decoded['bundlePath'] ?? ''}';
          if (bundlePath.isNotEmpty) {
            final dir = Directory(bundlePath);
            if (dir.existsSync()) {
              dir.deleteSync(recursive: true);
              removed = true;
            }
          }
        }
      } catch (_) {}
      meta.deleteSync();
      removed = true;
    }
    return removed;
  }
}
