/// Semantic version comparison, installed version stamp reader/writer, and
/// GitHub Releases checker for automatic `Quds Web Control` upgrades inside
/// the Quds Desktop Installer.
library;

import 'dart:convert';
import 'dart:io';

import 'models.dart';

/// Parsed semantic version `major.minor.patch+build`.
class QudsSemver implements Comparable<QudsSemver> {
  const QudsSemver({
    required this.major,
    required this.minor,
    required this.patch,
    this.build = 0,
  });

  final int major;
  final int minor;
  final int patch;
  final int build;

  static QudsSemver? tryParse(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?').firstMatch(clean);
    if (m == null) return null;
    return QudsSemver(
      major: int.parse(m.group(1)!),
      minor: int.parse(m.group(2)!),
      patch: int.parse(m.group(3)!),
      build: m.group(4) != null ? int.parse(m.group(4)!) : 0,
    );
  }

  /// Returns `true` when [candidate] is strictly newer than [installed].
  static bool isNewer(String? candidate, String? installed) {
    final c = tryParse(candidate);
    if (c == null) return false;
    final i = tryParse(installed);
    if (i == null) return true;
    return c.compareTo(i) > 0;
  }

  @override
  int compareTo(QudsSemver other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    return build.compareTo(other.build);
  }

  @override
  String toString() =>
      build > 0 ? '$major.$minor.$patch+$build' : '$major.$minor.$patch';
}

/// Metadata describing an available downloadable `Quds Web Control` desktop release.
class QudsWebControlReleaseInfo {
  const QudsWebControlReleaseInfo({
    required this.version,
    required this.assetName,
    required this.downloadUrl,
    this.tagName = '',
    this.sha256,
  });

  final String version;
  final String assetName;
  final String downloadUrl;
  final String tagName;
  final String? sha256;
}

/// Checks installed version stamps and queries GitHub Releases for newer
/// Quds Developer Tools desktop packages (`Quds IDE`, `Quds Player`,
/// `Quds Studio`, and `Quds Web Control`).
class QudsWebControlReleaseChecker {
  const QudsWebControlReleaseChecker({
    this.repoSlug = 'MohammedAsaadAsaad/quds_lang',
    this.bundledControlVersion = '4.0.0+7',
    this.bundledStudioVersion = '7.4.0+22',
    this.bundledIdeVersion = '2.7.0+12',
    this.bundledPlayerVersion = '2.1.1+17',
    this.fetchReleasesOverride,
    this.downloadBytesOverride,
  });

  final String repoSlug;
  final String bundledControlVersion;
  final String bundledStudioVersion;
  final String bundledIdeVersion;
  final String bundledPlayerVersion;

  /// Optional test hook returning parsed GitHub releases list JSON.
  final Future<List<Map<String, Object?>>> Function()? fetchReleasesOverride;

  /// Optional test hook returning raw archive bytes for a download URL.
  final Future<List<int>> Function(String url)? downloadBytesOverride;

  static const String versionStampFileName = 'quds_web_control_version.json';
  static const String studioVersionStampFileName = 'quds_studio_version.json';
  static const String ideVersionStampFileName = 'quds_ide_version.json';
  static const String playerVersionStampFileName = 'quds_player_version.json';

  static String expectedAssetName(DesktopOs os) => switch (os) {
        DesktopOs.windows => 'Quds-Web-Control-Windows-x64.zip',
        DesktopOs.macos => 'Quds-Web-Control-macOS.zip',
        DesktopOs.linux => 'Quds-Web-Control-Linux-x64.tar.gz',
      };

  static String expectedStudioAssetName(DesktopOs os) => switch (os) {
        DesktopOs.windows => 'Quds-Studio-Windows-x64.zip',
        DesktopOs.macos => 'Quds-Studio-macOS.zip',
        DesktopOs.linux => 'Quds-Studio-Linux-x64.tar.gz',
      };

  static String expectedIdeAssetName(DesktopOs os) => switch (os) {
        DesktopOs.windows => 'Quds-IDE-Windows-x64.zip',
        DesktopOs.macos => 'Quds-IDE-macOS.zip',
        DesktopOs.linux => 'Quds-IDE-Linux-x64.tar.gz',
      };

  static String expectedPlayerAssetName(DesktopOs os) => switch (os) {
        DesktopOs.windows => 'Quds-Player-Windows-x64.zip',
        DesktopOs.macos => 'Quds-Player-macOS.zip',
        DesktopOs.linux => 'Quds-Player-Linux-x64.tar.gz',
      };

  /// Reads the installed version stamp from [installDir] (or returns `null`).
  static String? readInstalledVersion(String installDir) =>
      _readStamp(installDir, versionStampFileName);

  /// Reads the installed Quds Studio version stamp from [installDir].
  static String? readInstalledStudioVersion(String installDir) =>
      _readStamp(installDir, studioVersionStampFileName);

  /// Reads the installed Quds IDE version stamp from [installDir].
  static String? readInstalledIdeVersion(String installDir) =>
      _readStamp(installDir, ideVersionStampFileName);

  /// Reads the installed Quds Player version stamp from [installDir].
  static String? readInstalledPlayerVersion(String installDir) =>
      _readStamp(installDir, playerVersionStampFileName);

  static String? _readStamp(String installDir, String fileName) {
    final sep = Platform.pathSeparator;
    final stampFile = File('$installDir$sep$fileName');
    if (stampFile.existsSync()) {
      try {
        final decoded = jsonDecode(stampFile.readAsStringSync());
        if (decoded is Map && decoded['version'] != null) {
          return '${decoded['version']}'.trim();
        }
      } catch (_) {}
    }
    // Check macOS Info.plist fallback
    final plist = File('$installDir/Contents/Info.plist');
    if (plist.existsSync()) {
      try {
        final text = plist.readAsStringSync();
        final m = RegExp(
          r'<key>CFBundleShortVersionString</key>\s*<string>([^<]+)</string>',
        ).firstMatch(text);
        if (m != null) return m.group(1)!.trim();
      } catch (_) {}
    }
    return null;
  }

  /// Writes `quds_web_control_version.json` inside [installDir].
  static void writeInstalledVersion(
    String installDir, {
    required String version,
    String source = 'installer',
  }) =>
      _writeStamp(
        installDir,
        fileName: versionStampFileName,
        appName: 'Quds Web Control',
        version: version,
        source: source,
      );

  /// Writes `quds_studio_version.json` inside [installDir].
  static void writeInstalledStudioVersion(
    String installDir, {
    required String version,
    String source = 'installer',
  }) =>
      _writeStamp(
        installDir,
        fileName: studioVersionStampFileName,
        appName: 'Quds Studio',
        version: version,
        source: source,
      );

  /// Writes `quds_ide_version.json` inside [installDir].
  static void writeInstalledIdeVersion(
    String installDir, {
    required String version,
    String source = 'installer',
  }) =>
      _writeStamp(
        installDir,
        fileName: ideVersionStampFileName,
        appName: 'Quds IDE',
        version: version,
        source: source,
      );

  /// Writes `quds_player_version.json` inside [installDir].
  static void writeInstalledPlayerVersion(
    String installDir, {
    required String version,
    String source = 'installer',
  }) =>
      _writeStamp(
        installDir,
        fileName: playerVersionStampFileName,
        appName: 'Quds Player',
        version: version,
        source: source,
      );

  static void _writeStamp(
    String installDir, {
    required String fileName,
    required String appName,
    required String version,
    required String source,
  }) {
    final sep = Platform.pathSeparator;
    final stampFile = File('$installDir$sep$fileName');
    stampFile.parent.createSync(recursive: true);
    stampFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert({
            'name': appName,
            'version': version,
            'source': source,
            'installedAtIso': DateTime.now().toUtc().toIso8601String()
          })}\n',
      flush: true,
    );
  }

  /// Queries GitHub Releases (with a short 4s timeout) for the newest release
  /// carrying a prebuilt `Quds Web Control` desktop archive for [os].
  Future<QudsWebControlReleaseInfo?> fetchLatestForOs(DesktopOs os) =>
      _fetchAssetForOs(
        targetAsset: expectedAssetName(os).toLowerCase(),
        versionPattern: RegExp(
          r'Quds\s+Web\s+Control\s+v?(\d+\.\d+\.\d+(?:\+\d+)?)',
          caseSensitive: false,
        ),
        fallbackVersion: bundledControlVersion,
      );

  /// Queries GitHub Releases for the newest prebuilt `Quds Studio` archive for [os].
  Future<QudsWebControlReleaseInfo?> fetchLatestStudioForOs(DesktopOs os) =>
      _fetchAssetForOs(
        targetAsset: expectedStudioAssetName(os).toLowerCase(),
        versionPattern: RegExp(
          r'Quds\s+Studio\s+v?(\d+\.\d+\.\d+(?:\+\d+)?)',
          caseSensitive: false,
        ),
        fallbackVersion: bundledStudioVersion,
      );

  /// Queries GitHub Releases for the newest prebuilt `Quds IDE` archive for [os].
  Future<QudsWebControlReleaseInfo?> fetchLatestIdeForOs(DesktopOs os) =>
      _fetchAssetForOs(
        targetAsset: expectedIdeAssetName(os).toLowerCase(),
        versionPattern: RegExp(
          r'Quds\s+IDE\s+v?(\d+\.\d+\.\d+(?:\+\d+)?)',
          caseSensitive: false,
        ),
        fallbackVersion: bundledIdeVersion,
      );

  /// Queries GitHub Releases for the newest prebuilt `Quds Player` archive for [os].
  Future<QudsWebControlReleaseInfo?> fetchLatestPlayerForOs(DesktopOs os) =>
      _fetchAssetForOs(
        targetAsset: expectedPlayerAssetName(os).toLowerCase(),
        versionPattern: RegExp(
          r'Quds\s+Player\s+v?(\d+\.\d+\.\d+(?:\+\d+)?)',
          caseSensitive: false,
        ),
        fallbackVersion: bundledPlayerVersion,
      );

  Future<QudsWebControlReleaseInfo?> _fetchAssetForOs({
    required String targetAsset,
    required RegExp versionPattern,
    required String fallbackVersion,
  }) async {
    try {
      final releases = fetchReleasesOverride != null
          ? await fetchReleasesOverride!()
          : await _fetchGitHubReleases();

      for (final rel in releases) {
        final tag = '${rel['tag_name'] ?? ''}'.trim();
        final body = '${rel['body'] ?? ''}';
        final assets = (rel['assets'] as List?) ?? const [];

        Map<String, Object?>? matchedAsset;
        for (final a in assets) {
          if (a is! Map) continue;
          final name = '${a['name'] ?? ''}'.trim().toLowerCase();
          if (name == targetAsset) {
            matchedAsset = a.cast<String, Object?>();
            break;
          }
        }
        if (matchedAsset == null) continue;

        final downloadUrl =
            '${matchedAsset['browser_download_url'] ?? ''}'.trim();
        if (downloadUrl.isEmpty) continue;

        final verMatch = versionPattern.firstMatch(
          '${rel['name'] ?? ''}\n$body',
        );
        final ver = verMatch?.group(1) ??
            QudsSemver.tryParse(tag)?.toString() ??
            fallbackVersion;

        return QudsWebControlReleaseInfo(
          version: ver,
          assetName: '${matchedAsset['name']}',
          downloadUrl: downloadUrl,
          tagName: tag,
        );
      }
    } catch (_) {
      // Offline or rate-limited -> fall back gracefully.
    }
    return null;
  }

  Future<List<Map<String, Object?>>> _fetchGitHubReleases() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final uri = Uri.https('api.github.com', '/repos/$repoSlug/releases', {
        'per_page': '5',
      });
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 4));
      req.headers.set(HttpHeaders.userAgentHeader, 'Quds-Installer/2.0');
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final res = await req.close().timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return const [];
      final text = await utf8.decoder
          .bind(res)
          .join()
          .timeout(const Duration(seconds: 4));
      final decoded = jsonDecode(text);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map) item.cast<String, Object?>(),
      ];
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads [url] to [destinationFile] cleanly.
  Future<bool> downloadAsset(String url, File destinationFile) async {
    if (downloadBytesOverride != null) {
      final bytes = await downloadBytesOverride!(url);
      destinationFile.parent.createSync(recursive: true);
      destinationFile.writeAsBytesSync(bytes, flush: true);
      return true;
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      req.headers.set(HttpHeaders.userAgentHeader, 'Quds-Installer/2.0');
      final res = await req.close().timeout(const Duration(seconds: 60));
      if (res.statusCode < 200 || res.statusCode >= 300) return false;
      destinationFile.parent.createSync(recursive: true);
      final sink = destinationFile.openWrite();
      await res.pipe(sink);
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
