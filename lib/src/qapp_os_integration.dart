/// **Cross-Platform `.qapp` OS Icon & Launcher Integration Generators** — 100% Pure Dart.
///
/// Generates native OS icons and app launcher descriptors directly from the
/// PNG icon embedded inside any `.qapp` executable bundle:
/// - **Windows**: Genuine `.ico` container wrapping PNG (Vista–Windows 11) +
///   PowerShell `.lnk` desktop shortcut & `.qapp` registry association script.
/// - **Linux**: Freedesktop `.desktop` launcher entry + MIME type XML
///   (`application/x-quds-app`) + XDG `.thumbnailer` so file managers display
///   each `.qapp` file's own embedded icon!
/// - **macOS**: Genuine `.icns` container (`ic08`/`ic09` PNG chunk) +
///   lightweight `.app/Contents/Info.plist` & launcher stub.
/// - **Android**: Pinned Shortcut metadata descriptor (`QudsAndroidShortcutSpec`)
///   for installing an independent home-screen icon via `Quds Player`.
library;

import 'dart:typed_data';

import 'interpreter/qapp_format.dart';

/// Reads `(width, height)` from a PNG IHDR header, or returns `null` if invalid.
(int, int)? readPngDimensions(Uint8List pngBytes) {
  if (pngBytes.length < 24) return null;
  const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < 8; i++) {
    if (pngBytes[i] != sig[i]) return null;
  }
  final w = (pngBytes[16] << 24) |
      (pngBytes[17] << 16) |
      (pngBytes[18] << 8) |
      pngBytes[19];
  final h = (pngBytes[20] << 24) |
      (pngBytes[21] << 16) |
      (pngBytes[22] << 8) |
      pngBytes[23];
  if (w <= 0 || h <= 0) return null;
  return (w, h);
}

/// Encodes a PNG image into a valid Windows `.ico` file (PNG-in-ICO format,
/// natively supported by Windows Vista, 7, 8, 10, and 11).
Uint8List encodePngAsWindowsIco(Uint8List pngBytes) {
  final dims = readPngDimensions(pngBytes);
  final w = dims?.$1 ?? 256;
  final h = dims?.$2 ?? 256;
  // In ICO format, 256px (or larger) is stored as 0.
  final bWidth = w >= 256 ? 0 : (w & 0xFF);
  final bHeight = h >= 256 ? 0 : (h & 0xFF);

  const headerLen = 6 + 16; // ICONDIR (6) + 1 ICONDIRENTRY (16)
  final out = Uint8List(headerLen + pngBytes.length);
  final bd = ByteData.sublistView(out);

  // ICONDIR
  bd.setUint16(0, 0, Endian.little); // Reserved = 0
  bd.setUint16(2, 1, Endian.little); // Type = 1 (ICO)
  bd.setUint16(4, 1, Endian.little); // Count = 1 image

  // ICONDIRENTRY
  out[6] = bWidth;
  out[7] = bHeight;
  out[8] = 0; // Color palette count
  out[9] = 0; // Reserved
  bd.setUint16(10, 1, Endian.little); // Color planes
  bd.setUint16(12, 32, Endian.little); // Bits per pixel
  bd.setUint32(14, pngBytes.length, Endian.little); // Byte size of PNG
  bd.setUint32(18, headerLen, Endian.little); // Offset to PNG data

  out.setRange(headerLen, out.length, pngBytes);
  return out;
}

/// Encodes a PNG image into a valid macOS `.icns` icon container using the
/// standard PNG chunk types (`ic08` for <=256px, `ic09` for <=512px, `ic10` for 1024px).
Uint8List encodePngAsMacIcns(Uint8List pngBytes) {
  final dims = readPngDimensions(pngBytes);
  final side = dims == null ? 256 : (dims.$1 > dims.$2 ? dims.$1 : dims.$2);
  final List<int> chunkType;
  if (side >= 1024) {
    chunkType = const [0x69, 0x63, 0x31, 0x30]; // 'ic10'
  } else if (side >= 512) {
    chunkType = const [0x69, 0x63, 0x30, 0x39]; // 'ic09'
  } else {
    chunkType = const [0x69, 0x63, 0x30, 0x38]; // 'ic08'
  }

  final chunkLen = 8 + pngBytes.length;
  final totalLen = 8 + chunkLen;
  final out = Uint8List(totalLen);
  final bd = ByteData.sublistView(out);

  // ICNS header: 'icns' + total file length (BE)
  out.setRange(0, 4, const [0x69, 0x63, 0x6E, 0x73]);
  bd.setUint32(4, totalLen, Endian.big);

  // PNG icon chunk header: type + chunk length (BE)
  out.setRange(8, 12, chunkType);
  bd.setUint32(12, chunkLen, Endian.big);
  out.setRange(16, totalLen, pngBytes);
  return out;
}

/// Descriptor for installing a native Android Pinned Home-Screen Shortcut via
/// `Quds Player` (`MethodChannel('quds.runtime/shortcuts')`).
class QudsAndroidShortcutSpec {
  const QudsAndroidShortcutSpec({
    required this.id,
    required this.shortLabel,
    required this.longLabel,
    required this.qappPath,
    this.iconPngBytes,
  });

  final String id;
  final String shortLabel;
  final String longLabel;
  final String qappPath;
  final Uint8List? iconPngBytes;

  Map<String, Object?> toChannelMap() => {
        'id': id,
        'shortLabel': shortLabel,
        'longLabel': longLabel,
        'qappPath': qappPath,
        if (iconPngBytes != null) 'iconPng': iconPngBytes,
      };
}

/// Pure-Dart generators for Linux, Windows, macOS, and Android `.qapp` launchers
/// and file-manager icon handlers.
abstract final class QappOsIntegration {
  /// Generates a Freedesktop `.desktop` launcher entry for Linux GNOME/KDE/XFCE.
  static String buildLinuxDesktopEntry({
    required QudsAppManifest manifest,
    required String qappPath,
    required String iconPngPath,
    String playerCommand = 'quds app run',
  }) {
    final cat = manifest.category == 'game' ? 'Game;' : 'Utility;Development;';
    final nameArLine =
        manifest.nameAr.isNotEmpty ? '\nName[ar]=${manifest.nameAr}' : '';
    final commentArLine = manifest.descriptionAr.isNotEmpty
        ? '\nComment[ar]=${manifest.descriptionAr}'
        : '';
    return '''[Desktop Entry]
Type=Application
Version=1.0
Name=${manifest.name}$nameArLine
Comment=${manifest.description.isEmpty ? 'Quds Application' : manifest.description}$commentArLine
Exec=$playerCommand "$qappPath"
Icon=$iconPngPath
Terminal=${manifest.hostType == QudsRuntimeType.core ? 'true' : 'false'}
Categories=$cat
StartupWMClass=quds-${manifest.id}
''';
  }

  /// Generates Linux shared-mime-info XML registering `.qapp` and `.qpkg`.
  static String buildLinuxMimeXml() => '''<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="application/x-quds-app">
    <comment>Quds Executable Application (.qapp)</comment>
    <comment xml:lang="ar">تطبيق قدس التنفيذي (.qapp)</comment>
    <magic priority="80">
      <match type="string" offset="0" value="QAPP\\x01"/>
    </magic>
    <glob pattern="*.qapp"/>
  </mime-type>
  <mime-type type="application/x-quds-package">
    <comment>Quds Source Package (.qpkg)</comment>
    <comment xml:lang="ar">حزمة مشروع قدس القابلة للتحرير (.qpkg)</comment>
    <magic priority="80">
      <match type="string" offset="0" value="QPKG\\x01"/>
    </magic>
    <glob pattern="*.qpkg"/>
  </mime-type>
</mime-info>
''';

  /// Generates a Linux XDG `.thumbnailer` config so Nautilus/Dolphin/Thunar
  /// display every `.qapp` file's own embedded PNG icon directly in file managers.
  static String buildLinuxThumbnailer({String qudsBin = 'quds'}) =>
      '''[Thumbnailer Entry]
TryExec=$qudsBin
Exec=$qudsBin app inspect %i --extract-icon %o
MimeType=application/x-quds-app;
''';

  /// Generates a macOS `.app/Contents/Info.plist` for a lightweight `.qapp`
  /// launcher bundle carrying its own `.icns` app icon.
  static String buildMacInfoPlist({
    required QudsAppManifest manifest,
    String bundleIdPrefix = 'dev.quds.app',
  }) {
    final safeId = manifest.id.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '-');
    return '''<?xml version="1.0" encoding="UTF-8"?>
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
  <string>$bundleIdPrefix.$safeId</string>
  <key>CFBundleName</key>
  <string>${_xmlEscape(manifest.name)}</string>
  <key>CFBundleDisplayName</key>
  <string>${_xmlEscape(manifest.name)}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${_xmlEscape(manifest.version)}</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
''';
  }

  /// Generates a macOS executable stub inside `<App>.app/Contents/MacOS/launch`.
  static String buildMacLaunchScript({
    required String qappPath,
    String playerCommand = 'quds app run',
  }) =>
      '''#!/bin/sh
exec $playerCommand "$qappPath"
''';

  /// Generates a Windows PowerShell script that creates a Desktop `.lnk`
  /// shortcut carrying the app's `.ico` icon.
  static String buildWindowsShortcutPowerShell({
    required QudsAppManifest manifest,
    required String qappPath,
    required String icoPath,
    String playerExe = 'quds-player.exe',
  }) {
    final safeName = manifest.name.replaceAll('"', '');
    return '''\$WshShell = New-Object -ComObject WScript.Shell
\$Desktop = [Environment]::GetFolderPath('Desktop')
\$Shortcut = \$WshShell.CreateShortcut((Join-Path \$Desktop "$safeName.lnk"))
\$Shortcut.TargetPath = "$playerExe"
\$Shortcut.Arguments = '"$qappPath"'
\$Shortcut.IconLocation = "$icoPath,0"
\$Shortcut.Description = "${manifest.description.replaceAll('"', '')}"
\$Shortcut.Save()
''';
  }

  /// Builds an Android pinned-shortcut specification for [manifest].
  static QudsAndroidShortcutSpec buildAndroidShortcut({
    required QudsAppManifest manifest,
    required String qappPath,
    Uint8List? iconPngBytes,
    bool isArabic = false,
  }) =>
      QudsAndroidShortcutSpec(
        id: 'qapp_${manifest.id}',
        shortLabel: manifest.displayName(isArabic: isArabic),
        longLabel: manifest.displayName(isArabic: isArabic),
        qappPath: qappPath,
        iconPngBytes: iconPngBytes,
      );

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
