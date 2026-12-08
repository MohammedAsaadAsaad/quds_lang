import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'cli_ui.dart';
import 'toolchain.dart';

/// Result of checking pub.dev for a newer Quds CLI release.
class QudsUpdateInfo {
  /// Creates an update check result.
  const QudsUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    this.fromCache = false,
  });

  /// Installed Quds CLI version.
  final String currentVersion;

  /// Latest eligible version available on pub.dev.
  final String latestVersion;

  /// Whether [latestVersion] came from the local cache.
  final bool fromCache;

  /// Whether [latestVersion] is strictly newer than [currentVersion].
  bool get hasUpdate => compareQudsVersions(latestVersion, currentVersion) > 0;
}

/// Returns `true` if [version] contains a SemVer prerelease suffix (e.g. `-alpha.4`).
bool isPrereleaseVersion(String version) {
  final withoutBuild = version.trim().split('+').first;
  return withoutBuild.contains('-');
}

/// Compares two SemVer version strings (`< 0` if `a < b`, `0` if equal, `> 0` if `a > b`).
int compareQudsVersions(String a, String b) {
  final pa = _ParsedSemVer.tryParse(a);
  final pb = _ParsedSemVer.tryParse(b);
  if (pa == null && pb == null) return a.compareTo(b);
  if (pa == null) return -1;
  if (pb == null) return 1;
  if (pa.major != pb.major) return pa.major.compareTo(pb.major);
  if (pa.minor != pb.minor) return pa.minor.compareTo(pb.minor);
  if (pa.patch != pb.patch) return pa.patch.compareTo(pb.patch);
  final aPre = pa.prerelease;
  final bPre = pb.prerelease;
  if (aPre.isEmpty && bPre.isEmpty) return 0;
  if (aPre.isEmpty) return 1; // Stable > prerelease
  if (bPre.isEmpty) return -1;
  final len = aPre.length < bPre.length ? aPre.length : bPre.length;
  for (var i = 0; i < len; i++) {
    final ai = int.tryParse(aPre[i]);
    final bi = int.tryParse(bPre[i]);
    if (ai != null && bi != null) {
      if (ai != bi) return ai.compareTo(bi);
    } else if (ai != null) {
      return -1; // Numeric identifiers have lower precedence than non-numeric.
    } else if (bi != null) {
      return 1;
    } else {
      final cmp = aPre[i].compareTo(bPre[i]);
      if (cmp != 0) return cmp;
    }
  }
  return aPre.length.compareTo(bPre.length);
}

class _ParsedSemVer {
  const _ParsedSemVer(this.major, this.minor, this.patch, this.prerelease);

  final int major;
  final int minor;
  final int patch;
  final List<String> prerelease;

  static _ParsedSemVer? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final withoutBuild = trimmed.split('+').first;
    final dashIndex = withoutBuild.indexOf('-');
    final core =
        dashIndex == -1 ? withoutBuild : withoutBuild.substring(0, dashIndex);
    final pre = dashIndex == -1
        ? const <String>[]
        : withoutBuild.substring(dashIndex + 1).split('.');
    final parts = core.split('.');
    if (parts.length != 3) return null;
    final major = int.tryParse(parts[0]);
    final minor = int.tryParse(parts[1]);
    final patch = int.tryParse(parts[2]);
    if (major == null || minor == null || patch == null) return null;
    return _ParsedSemVer(major, minor, patch, pre);
  }
}

/// Selects the highest eligible version from [versions] relative to [currentVersion].
///
/// Prefers the highest stable version when one exists and is >= [currentVersion].
/// Falls back to prereleases when [includePrerelease] is true, [currentVersion]
/// is already a prerelease, or no stable release has been published yet.
String? selectLatestPubVersion(
  Iterable<String> versions, {
  required String currentVersion,
  bool includePrerelease = false,
}) {
  final valid = <String>[];
  for (final v in versions) {
    if (_ParsedSemVer.tryParse(v) != null) valid.add(v.trim());
  }
  if (valid.isEmpty) return null;

  final stable = valid.where((v) => !isPrereleaseVersion(v)).toList()
    ..sort(compareQudsVersions);
  final all = List<String>.from(valid)..sort(compareQudsVersions);

  final bestStable = stable.isEmpty ? null : stable.last;
  final bestAny = all.last;

  if (bestStable != null &&
      compareQudsVersions(bestStable, currentVersion) > 0) {
    if (!includePrerelease) return bestStable;
    return compareQudsVersions(bestAny, bestStable) > 0 ? bestAny : bestStable;
  }

  final allowPre = includePrerelease ||
      isPrereleaseVersion(currentVersion) ||
      bestStable == null;
  if (allowPre && compareQudsVersions(bestAny, currentVersion) > 0) {
    return bestAny;
  }
  return bestStable ?? bestAny;
}

/// Default path for the cached update-check metadata file.
File? updateCheckCacheFile({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final home = Platform.isWindows
      ? (env['USERPROFILE'] ?? env['HOME'])
      : (env['HOME'] ?? env['USERPROFILE']);
  if (home == null || home.isEmpty) return null;
  final sep = Platform.pathSeparator;
  return File('$home$sep.quds${sep}update_check.json');
}

/// Checks pub.dev (or a local cache) for a newer Quds CLI version.
///
/// Returns `null` silently if offline, opted out, timed out, or unparseable.
Future<QudsUpdateInfo?> checkForQudsUpdate({
  required String currentVersion,
  bool useCache = true,
  bool allowNetwork = true,
  bool includePrerelease = false,
  Duration timeout = const Duration(seconds: 2),
  Duration cacheTtl = const Duration(hours: 6),
  String? apiUrlOverride,
  File? cacheFileOverride,
  Map<String, String>? environment,
}) async {
  if (currentVersion.trim().isEmpty) return null;
  final env = environment ?? Platform.environment;
  if (env['QUDS_NO_UPDATE_CHECK'] == '1') return null;
  if (useCache && env['CI'] == 'true') return null;

  final cacheFile = cacheFileOverride ?? updateCheckCacheFile(environment: env);
  if (useCache && cacheFile != null) {
    final cached = _readCachedUpdate(
      cacheFile,
      currentVersion: currentVersion,
      cacheTtl: cacheTtl,
      includePrerelease: includePrerelease,
    );
    if (cached != null) return cached;
  }

  if (!allowNetwork || env['QUDS_INSTALL_OFFLINE'] == '1') return null;

  final base = (apiUrlOverride ??
          env['QUDS_UPDATE_API_URL'] ??
          '${(env['PUB_HOSTED_URL'] ?? 'https://pub.dev').replaceAll(RegExp(r'/+$'), '')}/api/packages/quds')
      .trim();
  final uri = Uri.tryParse(base);
  if (uri == null) return null;

  final versions = await _fetchPubVersions(uri, timeout: timeout);
  if (versions == null || versions.isEmpty) return null;

  final latest = selectLatestPubVersion(
    versions,
    currentVersion: currentVersion,
    includePrerelease: includePrerelease,
  );
  if (latest == null) return null;

  if (cacheFile != null) {
    _writeCachedUpdate(cacheFile, versions);
  }
  return QudsUpdateInfo(
    currentVersion: currentVersion,
    latestVersion: latest,
    fromCache: false,
  );
}

QudsUpdateInfo? _readCachedUpdate(
  File cacheFile, {
  required String currentVersion,
  required Duration cacheTtl,
  required bool includePrerelease,
}) {
  try {
    if (!cacheFile.existsSync()) return null;
    final decoded = jsonDecode(cacheFile.readAsStringSync());
    if (decoded is! Map) return null;
    final checkedAtMs = decoded['checkedAtMs'];
    if (checkedAtMs is! int) return null;
    final age = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(checkedAtMs));
    if (age.isNegative || age > cacheTtl) return null;
    final rawVersions = decoded['versions'];
    final versions = <String>[];
    if (rawVersions is List) {
      for (final item in rawVersions) {
        if (item is String) versions.add(item);
      }
    } else if (decoded['latest'] is String) {
      versions.add(decoded['latest'] as String);
    }
    if (versions.isEmpty) return null;
    final latest = selectLatestPubVersion(
      versions,
      currentVersion: currentVersion,
      includePrerelease: includePrerelease,
    );
    if (latest == null) return null;
    return QudsUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latest,
      fromCache: true,
    );
  } on Object {
    return null;
  }
}

void _writeCachedUpdate(File cacheFile, List<String> versions) {
  try {
    cacheFile.parent.createSync(recursive: true);
    cacheFile.writeAsStringSync(
      '${jsonEncode({
            'checkedAtMs': DateTime.now().millisecondsSinceEpoch,
            'versions': versions,
          })}\n',
    );
  } on Object {
    // Best-effort cache write; ignore permission or filesystem errors.
  }
}

Future<List<String>?> _fetchPubVersions(
  Uri uri, {
  required Duration timeout,
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(uri).timeout(timeout);
    request.headers
        .set(HttpHeaders.acceptHeader, 'application/vnd.pub.v2+json');
    request.headers.set(HttpHeaders.userAgentHeader, 'quds-cli');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) return null;
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    final decoded = jsonDecode(body);
    if (decoded is! Map) return null;
    final rawVersions = decoded['versions'];
    final out = <String>[];
    if (rawVersions is List) {
      for (final entry in rawVersions) {
        if (entry is Map) {
          if (entry['retracted'] == true) continue;
          final v = entry['version'];
          if (v is String && v.isNotEmpty) out.add(v);
        } else if (entry is String && entry.isNotEmpty) {
          out.add(entry);
        }
      }
    }
    if (out.isEmpty) {
      final latest = decoded['latest'];
      if (latest is Map && latest['version'] is String) {
        out.add(latest['version'] as String);
      }
    }
    return out;
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Prints a concise update-available notice to `stderr` unless quiet.
void printUpdateBanner(QudsUpdateInfo info, {CliUi? ui, IOSink? sink}) {
  final activeUi = ui ?? CliUi.current;
  if (!info.hasUpdate || activeUi.quiet) return;
  activeUi.clearProgress();
  final out = sink ?? stderr;
  final arrow = activeUi.color ? '→' : '->';
  final header = activeUi.yellow(
    'Update available: ${info.currentVersion} $arrow ${info.latestVersion}',
  );
  final cmd = activeUi.cyan('quds update');
  out.writeln();
  out.writeln(header);
  out.writeln('Run `$cmd` to upgrade.');
}

/// Checks pub.dev and upgrades a hosted `quds` global installation.
Future<int> updateHostedQudsPackage({
  required String currentVersion,
  required String dartExecutable,
  bool checkOnly = false,
  bool includePrerelease = false,
  bool refreshEditors = true,
  String? apiUrlOverride,
  File? cacheFileOverride,
  Map<String, String>? environment,
}) async {
  final ui = CliUi.current;
  final env = environment ?? Platform.environment;
  final info = await ui.spin(
    'Checking pub.dev for Quds updates',
    () => checkForQudsUpdate(
      currentVersion: currentVersion,
      useCache: false,
      allowNetwork: true,
      includePrerelease: includePrerelease,
      timeout: const Duration(seconds: 15),
      apiUrlOverride: apiUrlOverride,
      cacheFileOverride: cacheFileOverride,
      environment: env,
    ),
  );
  if (info == null) {
    ui.clearProgress();
    stderr.writeln(
        'Could not check pub.dev for updates (offline or unreachable).');
    return 1;
  }
  if (!info.hasUpdate) {
    ui.clearProgress();
    stdout.writeln(ui.formatStatusLine(
        '[ok] Quds is already up to date ($currentVersion).'));
    return 0;
  }
  if (checkOnly) {
    ui.clearProgress();
    stdout.writeln(ui.formatStatusLine(
      '[note] Update available: ${info.currentVersion} -> ${info.latestVersion}. Run `quds update` to upgrade.',
    ));
    return 0;
  }

  final watch = Stopwatch()..start();
  final activateResult = await ui.spin(
    'Updating Quds CLI (${info.currentVersion} -> ${info.latestVersion})',
    () => Process.run(
      dartExecutable,
      ['pub', 'global', 'activate', 'quds', info.latestVersion],
      environment: env,
    ),
  );
  final rawOut = '${activateResult.stdout}'.trim();
  final rawErr = '${activateResult.stderr}'.trim();
  if (activateResult.exitCode != 0) {
    ui.clearProgress();
    if (rawOut.isNotEmpty) stdout.writeln(rawOut);
    if (rawErr.isNotEmpty) stderr.writeln(rawErr);
    stderr.writeln('Failed to activate quds ${info.latestVersion}.');
    return activateResult.exitCode;
  }
  if (ui.verbose) {
    ui.clearProgress();
    if (rawOut.isNotEmpty) stdout.writeln(rawOut);
    if (rawErr.isNotEmpty) stderr.writeln(rawErr);
  }
  ui.clearProgress();
  stdout.writeln(ui.formatStatusLine(
    '[ok] Updated Quds CLI: ${info.currentVersion} -> ${info.latestVersion}.',
  ));

  if (refreshEditors) {
    final home = homeDirectory();
    final bin = pubBin(home);
    final qudsBin = File(
        '$bin${Platform.pathSeparator}${Platform.isWindows ? 'quds.bat' : 'quds'}');
    if (qudsBin.existsSync()) {
      final args = <String>[
        'install',
        '--no-update',
        if (ui.verbose) '--verbose',
        if (ui.quiet) '--quiet',
      ];
      final child = await Process.start(
        Platform.isWindows ? 'cmd.exe' : qudsBin.path,
        Platform.isWindows ? ['/c', qudsBin.path, ...args] : args,
        mode: ProcessStartMode.inheritStdio,
        environment: {...env, 'QUDS_NO_UPDATE_CHECK': '1'},
      );
      final code = await child.exitCode;
      if (code != 0) return code;
    }
  }
  ui.done('Quds updated to ${info.latestVersion}', elapsed: watch.elapsed);
  return 0;
}

/// Updates only a clean compiler checkout, preserving local work and ancestry.
/// A detached checkout may fast-forward; divergence is never merged or reset.
Future<bool> updateCompilerCheckout(Directory root,
    {void Function(String)? report}) async {
  final output = report ?? stdout.writeln;
  Future<ProcessResult> git(List<String> args) =>
      Process.run('git', ['-C', root.path, ...args],
          environment: {'GIT_TERMINAL_PROMPT': '0'});
  try {
    final top = await git(['rev-parse', '--show-toplevel']);
    if (top.exitCode != 0 ||
        Directory('${top.stdout}'.trim()).resolveSymbolicLinksSync() !=
            root.resolveSymbolicLinksSync()) {
      throw StateError('The compiler is not a standalone Git checkout. '
          'Use --no-update to install these files, or install from the GitHub checkout.');
    }
    final status = await git(['status', '--porcelain', '--untracked-files=no']);
    if (status.exitCode != 0 || '${status.stdout}'.trim().isNotEmpty) {
      throw StateError('The compiler checkout has tracked local changes. '
          'Commit or stash them first, or use --no-update to install the current files.');
    }
    output('Checking origin/main for Quds updates...');
    final fetched = await git(['fetch', 'origin', 'main']);
    if (fetched.exitCode != 0) {
      throw StateError('Update fetch failed: ${fetched.stderr}');
    }
    final merged = await git(['merge', '--ff-only', 'FETCH_HEAD']);
    if (merged.exitCode != 0) {
      throw StateError(
          'The update could not fast-forward; local work was preserved. ${merged.stderr}');
    }
    output('${merged.stdout}'.trim());
    return true;
  } on Object catch (error) {
    output('Quds update failed: $error');
    return false;
  }
}

/// Default GitHub Releases base URL for precompiled Native AOT `quds` CLI binaries.
const qudsGitHubReleasesBaseUrl =
    'https://github.com/MohammedAsaadAsaad/quds_lang/releases/download';

/// Result of downloading and installing a precompiled Native AOT `quds` CLI binary.
class QudsNativeCliUpdateResult {
  const QudsNativeCliUpdateResult({
    required this.success,
    required this.version,
    required this.assetName,
    this.installedPath,
    this.sha256Hex,
    this.verifiedChecksum = false,
    this.error,
  });

  final bool success;
  final String version;
  final String assetName;
  final String? installedPath;
  final String? sha256Hex;
  final bool verifiedChecksum;
  final String? error;
}

/// Returns the GitHub Release asset name for the Native AOT `quds` CLI on [os].
String nativeCliAssetNameForOs({String? os}) {
  final targetOs = (os ?? Platform.operatingSystem).toLowerCase();
  return switch (targetOs) {
    'windows' => 'Quds-CLI-Windows-x64.exe',
    'macos' => 'Quds-CLI-macOS',
    _ => 'Quds-CLI-Linux-x64',
  };
}

/// Returns the standard Native AOT `quds` CLI installation path for [os].
File? nativeCliInstallFile({
  Map<String, String>? environment,
  String? os,
}) {
  final env = environment ?? Platform.environment;
  final targetOs = (os ?? Platform.operatingSystem).toLowerCase();
  final sep = targetOs == 'windows' ? r'\' : '/';
  if (targetOs == 'windows') {
    final local = env['LOCALAPPDATA'];
    if (local != null && local.isNotEmpty) {
      return File('$local${sep}Quds${sep}bin${sep}quds.exe');
    }
    final home = env['USERPROFILE'] ?? env['HOME'];
    if (home == null || home.isEmpty) return null;
    return File('$home$sep.quds${sep}bin${sep}quds.exe');
  }
  final home = env['HOME'] ?? env['USERPROFILE'];
  if (home == null || home.isEmpty) return null;
  return File('$home$sep.quds${sep}bin${sep}quds');
}

/// Returns `true` when the current process is a precompiled Native AOT `quds`
/// executable rather than `dart run` / `pub global`.
bool isRunningCompiledAotBinary({String? resolvedExecutable}) {
  final exe = (resolvedExecutable ?? Platform.resolvedExecutable)
      .split(RegExp(r'[/\\]'))
      .last
      .toLowerCase();
  return exe != 'dart' && exe != 'dart.exe' && exe.contains('quds');
}

/// Extracts an expected lowercase 64-hex SHA-256 digest for [assetName] from a
/// `.sha256` or `SHA256SUMS.txt` file body, or `null` if not found.
String? parseSha256ChecksumText(String content, {String? assetName}) {
  final lines = content
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toList();
  final hexPattern = RegExp(r'^([0-9a-fA-F]{64})(?:\s+\*?(.+))?$');
  String? singleHex;
  for (final line in lines) {
    final m = hexPattern.firstMatch(line);
    if (m == null) continue;
    final digest = m.group(1)!.toLowerCase();
    final name = m.group(2)?.trim();
    if (name == null || name.isEmpty) {
      singleHex ??= digest;
      continue;
    }
    if (assetName != null &&
        (name == assetName ||
            name.endsWith('/$assetName') ||
            name.endsWith('\\$assetName'))) {
      return digest;
    }
  }
  return lines.length == 1 ? singleHex : null;
}

/// Downloads the precompiled Native AOT `quds` CLI for [targetVersion] from
/// GitHub Releases (preserving ~25ms CLI startup), verifies its SHA-256 digest
/// when available (or required via [requireChecksum]), and atomically replaces
/// the installed binary.
Future<QudsNativeCliUpdateResult> updateNativeAotCliBinary({
  required String targetVersion,
  String? os,
  File? targetFileOverride,
  String? downloadUrlOverride,
  String? checksumUrlOverride,
  String? expectedSha256,
  bool requireChecksum = false,
  Duration timeout = const Duration(seconds: 45),
  Map<String, String>? environment,
}) async {
  final env = environment ?? Platform.environment;
  final targetOs = (os ?? Platform.operatingSystem).toLowerCase();
  final assetName = nativeCliAssetNameForOs(os: targetOs);
  final cleanVersion = targetVersion.trim().replaceFirst(RegExp(r'^v'), '');
  final targetFile = targetFileOverride ??
      nativeCliInstallFile(environment: env, os: targetOs);
  if (targetFile == null) {
    return QudsNativeCliUpdateResult(
      success: false,
      version: cleanVersion,
      assetName: assetName,
      error: 'Could not determine Native AOT CLI install path (HOME not set).',
    );
  }

  final releaseBase =
      (env['QUDS_AOT_RELEASE_BASE_URL'] ?? qudsGitHubReleasesBaseUrl)
          .replaceAll(RegExp(r'/+$'), '');
  final binaryUrl =
      downloadUrlOverride ?? '$releaseBase/v$cleanVersion/$assetName';
  final checksumUrl = checksumUrlOverride ?? '$binaryUrl.sha256';

  final binaryUri = Uri.tryParse(binaryUrl);
  if (binaryUri == null) {
    return QudsNativeCliUpdateResult(
      success: false,
      version: cleanVersion,
      assetName: assetName,
      error: 'Invalid Native AOT CLI download URL: $binaryUrl',
    );
  }

  final bytes = await _downloadBytes(binaryUri, timeout: timeout);
  if (bytes == null || bytes.isEmpty) {
    return QudsNativeCliUpdateResult(
      success: false,
      version: cleanVersion,
      assetName: assetName,
      error:
          'Failed to download Native AOT CLI asset `$assetName` from $binaryUrl.',
    );
  }

  final actualHash = sha256.convert(bytes).toString().toLowerCase();
  var expectedHash = expectedSha256?.trim().toLowerCase();
  if (expectedHash == null || expectedHash.isEmpty) {
    final cUri = Uri.tryParse(checksumUrl);
    if (cUri != null) {
      final sumBytes = await _downloadBytes(
        cUri,
        timeout: const Duration(seconds: 10),
      );
      if (sumBytes != null) {
        expectedHash = parseSha256ChecksumText(
          utf8.decode(sumBytes, allowMalformed: true),
          assetName: assetName,
        );
      }
    }
  }

  var verified = false;
  if (expectedHash != null && expectedHash.isNotEmpty) {
    if (actualHash != expectedHash) {
      return QudsNativeCliUpdateResult(
        success: false,
        version: cleanVersion,
        assetName: assetName,
        sha256Hex: actualHash,
        verifiedChecksum: false,
        error:
            'SHA-256 verification failed for `$assetName`: expected $expectedHash, got $actualHash.',
      );
    }
    verified = true;
  } else if (requireChecksum) {
    return QudsNativeCliUpdateResult(
      success: false,
      version: cleanVersion,
      assetName: assetName,
      sha256Hex: actualHash,
      verifiedChecksum: false,
      error: 'SHA-256 checksum required but unavailable at $checksumUrl.',
    );
  }

  final tmpFile = File('${targetFile.path}.download.tmp');
  try {
    targetFile.parent.createSync(recursive: true);
    await tmpFile.writeAsBytes(bytes, flush: true);

    if (targetOs == 'windows' && targetFile.existsSync()) {
      final backup = File('${targetFile.path}.old');
      if (backup.existsSync()) {
        try {
          backup.deleteSync();
        } catch (_) {}
      }
      targetFile.renameSync(backup.path);
    }

    if (targetFile.existsSync()) {
      targetFile.deleteSync();
    }
    tmpFile.renameSync(targetFile.path);

    if (targetOs != 'windows') {
      await Process.run('chmod', ['+x', targetFile.path]);
    }

    return QudsNativeCliUpdateResult(
      success: true,
      version: cleanVersion,
      assetName: assetName,
      installedPath: targetFile.path,
      sha256Hex: actualHash,
      verifiedChecksum: verified,
    );
  } on Object catch (err) {
    if (tmpFile.existsSync()) {
      try {
        tmpFile.deleteSync();
      } catch (_) {}
    }
    return QudsNativeCliUpdateResult(
      success: false,
      version: cleanVersion,
      assetName: assetName,
      sha256Hex: actualHash,
      verifiedChecksum: verified,
      error: 'Failed to install Native AOT CLI to ${targetFile.path}: $err',
    );
  }
}

Future<List<int>?> _downloadBytes(
  Uri uri, {
  required Duration timeout,
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(uri).timeout(timeout);
    request.followRedirects = true;
    request.maxRedirects = 5;
    request.headers.set(HttpHeaders.userAgentHeader, 'quds-cli-updater');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) return null;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}
