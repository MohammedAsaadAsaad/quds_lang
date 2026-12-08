/// General-purpose `pub.dev` registry search, package metadata inspector,
/// version list resolver, and Quds compatibility analyzer.
///
/// Queries the official `pub.dev` REST API (`api/search`, `api/packages/<name>`,
/// `api/packages/<name>/score`) and classifies every package version by its
/// exact compatibility with:
/// - **Quds `.qapp` Interpreter + Compiled AOT** (pure Dart 3 packages)
/// - **Quds Compiled Flutter/Dart Apps Only** (Flutter SDK / native plugins / FFI)
/// - **Incompatible** (retracted or pre-Dart-3 legacy SDK constraints)
library;

import 'dart:convert';
import 'dart:io';

import 'interpreter/platform_channel_shim.dart';

/// Compatibility classification for a `pub.dev` package version in Quds.
enum QudsPubCompatibilityTier {
  /// Pure Dart 3 package: works in interpreted `.qapp` bundles AND compiled Quds apps.
  qappFull(
      'qapp_full', 'Quds .qapp + Compiled', 'متوافق بالكامل (.qapp + مترجَم)'),

  /// Popular Flutter `MethodChannel` package bridged inside `.qapp` via Quds
  /// Player's Host-enforced 28-capability Platform Channel Shim (`quds:channels`).
  qappShimmed(
    'qapp_shimmed',
    'Quds .qapp Host Shim',
    'مدعوم عبر جسر مشغّل قدس (.qapp Shim)',
  ),

  /// Depends on Flutter SDK / native plugin / FFI without a Host Shim: works
  /// in compiled Quds Flutter apps, NOT directly inside interpreted `.qapp`.
  compiledFlutter(
    'compiled_flutter',
    'Quds Flutter Compiled Only',
    'مشاريع Flutter قدس فقط (غير مفسّر)',
  ),

  /// Retracted or incompatible legacy Dart SDK constraint (e.g. `<3.0.0`).
  incompatible('incompatible', 'Incompatible', 'غير متوافق مع قدس');

  const QudsPubCompatibilityTier(this.id, this.labelEn, this.labelAr);

  final String id;
  final String labelEn;
  final String labelAr;

  String displayLabel({required bool isArabic}) => isArabic ? labelAr : labelEn;
}

/// Analyzed metadata for a single published version of a `pub.dev` package.
class QudsPubVersionInfo {
  const QudsPubVersionInfo({
    required this.version,
    required this.published,
    required this.sdkConstraint,
    required this.retracted,
    required this.compatibility,
    required this.reasonEn,
    required this.reasonAr,
    required this.dependencies,
    this.requiredHostCapabilities = const [],
  });

  final String version;
  final String published;
  final String sdkConstraint;
  final bool retracted;
  final QudsPubCompatibilityTier compatibility;
  final String reasonEn;
  final String reasonAr;
  final List<String> dependencies;
  final List<String> requiredHostCapabilities;

  bool get isQappCompatible =>
      compatibility == QudsPubCompatibilityTier.qappFull ||
      compatibility == QudsPubCompatibilityTier.qappShimmed;
  bool get isPureDartQapp => compatibility == QudsPubCompatibilityTier.qappFull;
  bool get isShimmedQapp =>
      compatibility == QudsPubCompatibilityTier.qappShimmed;
  bool get isQudsUsable =>
      compatibility != QudsPubCompatibilityTier.incompatible;

  String displayReason({required bool isArabic}) =>
      isArabic ? reasonAr : reasonEn;
}

/// Compact search result entry from `pub.dev`.
class QudsPubSearchHit {
  const QudsPubSearchHit({
    required this.name,
    required this.description,
    required this.latestVersion,
    required this.compatibility,
    this.requiredHostCapabilities = const [],
    this.likes = 0,
    this.pubPoints = 0,
    this.maxPubPoints = 160,
  });

  final String name;
  final String description;
  final String latestVersion;
  final QudsPubCompatibilityTier compatibility;
  final List<String> requiredHostCapabilities;
  final int likes;
  final int pubPoints;
  final int maxPubPoints;

  bool get isQappCompatible =>
      compatibility == QudsPubCompatibilityTier.qappFull ||
      compatibility == QudsPubCompatibilityTier.qappShimmed;
}

/// Full inspected `pub.dev` package details including all versions & per-version
/// Quds compatibility classification.
class QudsPubPackageDetails {
  const QudsPubPackageDetails({
    required this.name,
    required this.description,
    required this.latestVersion,
    required this.versions,
    required this.overallCompatibility,
    this.requiredHostCapabilities = const [],
    this.recommendedQappVersion,
    this.recommendedCompiledVersion,
    this.homepage = '',
    this.repository = '',
    this.publisher = '',
    this.likes = 0,
    this.pubPoints = 0,
    this.maxPubPoints = 160,
    this.downloads = 0,
    this.isDiscontinued = false,
  });

  final String name;
  final String description;
  final String latestVersion;
  final List<QudsPubVersionInfo> versions;
  final QudsPubCompatibilityTier overallCompatibility;
  final List<String> requiredHostCapabilities;
  final String? recommendedQappVersion;
  final String? recommendedCompiledVersion;
  final String homepage;
  final String repository;
  final String publisher;
  final int likes;
  final int pubPoints;
  final int maxPubPoints;
  final int downloads;
  final bool isDiscontinued;

  int get qappCompatibleCount =>
      versions.where((v) => v.isQappCompatible).length;
  int get usableVersionCount => versions.where((v) => v.isQudsUsable).length;
}

/// Optional HTTP override for deterministic offline testing.
typedef QudsPubHttpGetter = Future<String?> Function(Uri uri);

/// Official `pub.dev` client + Quds compatibility analyzer.
class QudsPubRegistryClient {
  QudsPubRegistryClient._();

  static const String _baseUrl = 'https://pub.dev/api';

  /// Optional test hook overriding outbound HTTP calls.
  static QudsPubHttpGetter? testHttpGetter;

  /// Last network-level exception message (e.g. offline / DNS / timeout), if any.
  static String? lastNetworkError;

  /// Evaluates a single `pubspec` JSON map for Quds compatibility.
  static ({
    QudsPubCompatibilityTier tier,
    String reasonEn,
    String reasonAr,
    String sdkConstraint,
    List<String> depNames,
    List<String> requiredHostCapabilities,
  }) evaluatePubspecCompatibility(
    Map<String, Object?> pubspec, {
    bool retracted = false,
    String packageName = '',
  }) {
    final resolvedName = (packageName.trim().isNotEmpty
            ? packageName
            : '${pubspec['name'] ?? ''}')
        .trim()
        .toLowerCase();
    final env = pubspec['environment'];
    final sdkRaw = env is Map ? '${env['sdk'] ?? ''}'.trim() : '';
    final depsRaw = pubspec['dependencies'];
    final depMap = <String, Object?>{
      if (depsRaw is Map)
        for (final e in depsRaw.entries) '${e.key}': e.value,
    };
    final depNames = depMap.keys.toList()..sort();

    if (retracted) {
      return (
        tier: QudsPubCompatibilityTier.incompatible,
        reasonEn: 'Version was retracted by its publisher.',
        reasonAr: 'تم سحب هذا الإصدار من قِبل الناشر.',
        sdkConstraint: sdkRaw.isEmpty ? 'any' : sdkRaw,
        depNames: depNames,
        requiredHostCapabilities: const [],
      );
    }

    if (!_supportsDart3(sdkRaw)) {
      return (
        tier: QudsPubCompatibilityTier.incompatible,
        reasonEn:
            'Requires legacy Dart SDK ($sdkRaw) incompatible with Dart 3 / Quds 1.2.',
        reasonAr:
            'يتطلب إصدار Dart قديم ($sdkRaw) غير متوافق مع Dart 3 / قدس 1.2.',
        sdkConstraint: sdkRaw.isEmpty ? 'unknown' : sdkRaw,
        depNames: depNames,
        requiredHostCapabilities: const [],
      );
    }

    // Check if this package is directly supported in `.qapp` via Quds Host Shim!
    final shimSpec = resolvedName.isNotEmpty
        ? QudsChannelShimCatalog.byPackage(resolvedName)
        : null;
    if (shimSpec != null) {
      final capsLabel = shimSpec.requiredCapabilities.isEmpty
          ? 'none'
          : shimSpec.requiredCapabilities.join(', ');
      return (
        tier: QudsPubCompatibilityTier.qappShimmed,
        reasonEn:
            'Supported inside .qapp via Quds Host Channel Shim (${shimSpec.summaryEn} Required Host capability: $capsLabel).',
        reasonAr:
            'مدعومة داخل .qapp عبر جسر قنوات مشغّل قدس — ${shimSpec.summaryAr}',
        sdkConstraint: sdkRaw.isEmpty ? '>=3.0.0 <4.0.0' : sdkRaw,
        depNames: depNames,
        requiredHostCapabilities: shimSpec.requiredCapabilities,
      );
    }

    // Detect Flutter SDK or native FFI/plugin dependencies
    final hasFlutterSection = pubspec['flutter'] is Map &&
        ((pubspec['flutter'] as Map).containsKey('plugin') ||
            (pubspec['flutter'] as Map).containsKey('uses-material-design'));
    final hasFlutterDep = depMap.containsKey('flutter') ||
        depMap.containsKey('flutter_web_plugins') ||
        depMap.containsKey('flutter_plugin_android_lifecycle') ||
        depMap.containsKey('plugin_platform_interface') ||
        depMap.values.any((v) => v is Map && '${v['sdk'] ?? ''}' == 'flutter');
    final hasNativeFfi = depMap.containsKey('ffi') ||
        depMap.containsKey('win32') ||
        depMap.containsKey('jni') ||
        depMap.containsKey('objective_c') ||
        depMap.containsKey('sqlite3');

    if (hasFlutterDep || hasFlutterSection) {
      return (
        tier: QudsPubCompatibilityTier.compiledFlutter,
        reasonEn:
            'Depends on Flutter SDK/plugins without a Host Shim — works in compiled Quds Flutter builds, not inside interpreted .qapp.',
        reasonAr:
            'تعتمد على حزمة Flutter أصلية بلا جسر — تعمل في تطبيقات قدس المترجَمة ولا تُضمَّن داخل .qapp المفسَّر.',
        sdkConstraint: sdkRaw.isEmpty ? '>=3.0.0 <4.0.0' : sdkRaw,
        depNames: depNames,
        requiredHostCapabilities: const [],
      );
    }

    if (hasNativeFfi) {
      return (
        tier: QudsPubCompatibilityTier.compiledFlutter,
        reasonEn:
            'Uses native FFI bindings — supported in compiled Quds AOT builds, not sandboxed .qapp.',
        reasonAr:
            'تستخدم ربط FFI أصلي — تعمل في البناء المترجَم فقط وليس داخل معزول .qapp.',
        sdkConstraint: sdkRaw.isEmpty ? '>=3.0.0 <4.0.0' : sdkRaw,
        depNames: depNames,
        requiredHostCapabilities: const [],
      );
    }

    return (
      tier: QudsPubCompatibilityTier.qappFull,
      reasonEn:
          'Pure Dart 3 package — auto-bundles inside .qapp interpreter AND compiles cleanly.',
      reasonAr:
          'حزمة Dart 3 نقية — تُضمَّن تلقائياً داخل .qapp المفسَّر وتعمل في البناء المترجَم.',
      sdkConstraint: sdkRaw.isEmpty ? '>=3.0.0 <4.0.0' : sdkRaw,
      depNames: depNames,
      requiredHostCapabilities: const [],
    );
  }

  /// Checks whether a pubspec `environment.sdk` constraint accepts Dart 3.x.
  static bool _supportsDart3(String raw) {
    final s = raw.trim();
    if (s.isEmpty || s == 'any') return true;
    // Caret syntax: ^3.x.y supports Dart 3; ^2.x.y implies <3.0.0!
    if (s.startsWith('^')) {
      final major = int.tryParse(s.substring(1).split('.').first);
      return major != null && major >= 3;
    }
    // Check explicit upper bound `<X.Y.Z`
    final upperMatch = RegExp(r'<\s*=?\s*(\d+)\.(\d+)').firstMatch(s);
    if (upperMatch != null) {
      final major = int.tryParse(upperMatch.group(1)!) ?? 0;
      if (major < 3) return false;
      if (major == 3 &&
          !s.contains('<=3') &&
          (int.tryParse(upperMatch.group(2)!) ?? 0) == 0) {
        return false; // `<3.0.0` excludes Dart 3!
      }
    }
    // Reject Dart 1 constraints like `<2.0.0`
    if (RegExp(r'<\s*2\.').hasMatch(s)) return false;
    return true;
  }

  /// Searches `pub.dev` packages matching [query] and returns enriched hits
  /// with description, latest version, score, and Quds compatibility tier.
  static Future<List<QudsPubSearchHit>> searchPackages(
    String query, {
    int limit = 8,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) return const [];

    final candidates = <String>[];
    final exactSlug = RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(clean.toLowerCase())
        ? clean.toLowerCase()
        : null;
    if (exactSlug != null) {
      candidates.add(exactSlug);
    }

    final searchUri = Uri.parse(
      '$_baseUrl/search?q=${Uri.encodeQueryComponent(clean)}',
    );
    final raw = await _httpGet(searchUri);
    if (raw != null) {
      try {
        final obj = jsonDecode(raw);
        if (obj is Map && obj['packages'] is List) {
          for (final item in obj['packages'] as List) {
            if (item is Map) {
              final pkg = '${item['package'] ?? ''}'.trim();
              if (pkg.isNotEmpty && !candidates.contains(pkg)) {
                candidates.add(pkg);
              }
            }
            if (candidates.length >= limit) break;
          }
        }
      } catch (_) {}
    }

    final capped = candidates.take(limit).toList();
    if (capped.isEmpty) return const [];

    final detailsList = await Future.wait([
      for (final name in capped) fetchPackageDetails(name, maxVersions: 5),
    ]);

    final hits = <QudsPubSearchHit>[];
    for (final d in detailsList) {
      if (d == null) continue;
      hits.add(
        QudsPubSearchHit(
          name: d.name,
          description: d.description,
          latestVersion: d.latestVersion,
          compatibility: d.overallCompatibility,
          requiredHostCapabilities: d.requiredHostCapabilities,
          likes: d.likes,
          pubPoints: d.pubPoints,
          maxPubPoints: d.maxPubPoints,
        ),
      );
    }
    return hits;
  }

  /// Fetches full `pub.dev` metadata, score, and analyzed version list for
  /// [packageName]. Returns `null` if the package does not exist or network fails.
  static Future<QudsPubPackageDetails?> fetchPackageDetails(
    String packageName, {
    int maxVersions = 30,
  }) async {
    final clean = packageName.trim().toLowerCase();
    if (clean.isEmpty) return null;

    final pkgUri =
        Uri.parse('$_baseUrl/packages/${Uri.encodeComponent(clean)}');
    final scoreUri =
        Uri.parse('$_baseUrl/packages/${Uri.encodeComponent(clean)}/score');
    final responses = await Future.wait([_httpGet(pkgUri), _httpGet(scoreUri)]);
    final rawPkg = responses[0];
    if (rawPkg == null || rawPkg.isEmpty) return null;

    Map<String, Object?> pkgJson;
    try {
      final decoded = jsonDecode(rawPkg);
      if (decoded is! Map) return null;
      pkgJson = {for (final e in decoded.entries) '${e.key}': e.value};
    } catch (_) {
      return null;
    }

    int likes = 0;
    int pubPoints = 0;
    int maxPubPoints = 160;
    int downloads = 0;
    String publisher = '';
    final rawScore = responses[1];
    if (rawScore != null && rawScore.isNotEmpty) {
      try {
        final scoreObj = jsonDecode(rawScore);
        if (scoreObj is Map) {
          likes = _asInt(scoreObj['likeCount']);
          pubPoints = _asInt(scoreObj['grantedPoints']);
          maxPubPoints = _asInt(scoreObj['maxPoints'], fallback: 160);
          downloads = _asInt(scoreObj['downloadCount30Days']);
          final tags = scoreObj['tags'];
          if (tags is List) {
            for (final t in tags) {
              final s = '$t';
              if (s.startsWith('publisher:')) {
                publisher = s.substring('publisher:'.length);
                break;
              }
            }
          }
        }
      } catch (_) {}
    }

    final pkgNameResolved = '${pkgJson['name'] ?? clean}';
    final latestObj = pkgJson['latest'];
    final latestPubspec = latestObj is Map && latestObj['pubspec'] is Map
        ? <String, Object?>{
            for (final e in (latestObj['pubspec'] as Map).entries)
              '${e.key}': e.value,
          }
        : <String, Object?>{};
    final latestVer =
        latestObj is Map ? '${latestObj['version'] ?? ''}'.trim() : '';

    final rawVersions = pkgJson['versions'];
    final parsedVersions = <QudsPubVersionInfo>[];
    if (rawVersions is List) {
      // pub.dev returns oldest -> newest; reverse so newest comes first
      final rev = rawVersions.reversed.take(maxVersions);
      for (final rv in rev) {
        if (rv is! Map) continue;
        final verStr = '${rv['version'] ?? ''}'.trim();
        if (verStr.isEmpty) continue;
        final retracted = rv['retracted'] == true;
        final publishedRaw = '${rv['published'] ?? ''}';
        final published =
            publishedRaw.length >= 10 ? publishedRaw.substring(0, 10) : '';
        final ps = rv['pubspec'] is Map
            ? <String, Object?>{
                for (final e in (rv['pubspec'] as Map).entries)
                  '${e.key}': e.value,
              }
            : <String, Object?>{};
        final eval = evaluatePubspecCompatibility(
          ps,
          retracted: retracted,
          packageName: pkgNameResolved,
        );
        parsedVersions.add(
          QudsPubVersionInfo(
            version: verStr,
            published: published,
            sdkConstraint: eval.sdkConstraint,
            retracted: retracted,
            compatibility: eval.tier,
            reasonEn: eval.reasonEn,
            reasonAr: eval.reasonAr,
            dependencies: eval.depNames,
            requiredHostCapabilities: eval.requiredHostCapabilities,
          ),
        );
      }
    }

    QudsPubVersionInfo? recQappInfo;
    String? recCompiled;
    for (final v in parsedVersions) {
      if (recQappInfo == null &&
          v.isQappCompatible &&
          !v.version.contains('-')) {
        recQappInfo = v;
      }
      if (recCompiled == null && v.isQudsUsable && !v.version.contains('-')) {
        recCompiled = v.version;
      }
    }
    recQappInfo ??= parsedVersions.where((v) => v.isQappCompatible).firstOrNull;
    recCompiled ??= parsedVersions
        .where((v) => v.isQudsUsable)
        .map((v) => v.version)
        .firstOrNull;

    final latestEval = evaluatePubspecCompatibility(
      latestPubspec,
      packageName: pkgNameResolved,
    );
    final overall = recQappInfo != null
        ? recQappInfo.compatibility
        : (recCompiled != null
            ? QudsPubCompatibilityTier.compiledFlutter
            : latestEval.tier);
    final reqHostCaps = recQappInfo != null
        ? recQappInfo.requiredHostCapabilities
        : latestEval.requiredHostCapabilities;

    return QudsPubPackageDetails(
      name: pkgNameResolved,
      description: '${latestPubspec['description'] ?? ''}'.trim(),
      latestVersion: latestVer.isNotEmpty
          ? latestVer
          : (parsedVersions.isNotEmpty ? parsedVersions.first.version : ''),
      versions: parsedVersions,
      overallCompatibility: overall,
      requiredHostCapabilities: reqHostCaps,
      recommendedQappVersion: recQappInfo?.version,
      recommendedCompiledVersion: recCompiled,
      homepage: '${latestPubspec['homepage'] ?? ''}'.trim(),
      repository: '${latestPubspec['repository'] ?? ''}'.trim(),
      publisher: publisher,
      likes: likes,
      pubPoints: pubPoints,
      maxPubPoints: maxPubPoints,
      downloads: downloads,
      isDiscontinued: pkgJson['isDiscontinued'] == true,
    );
  }

  static int _asInt(Object? v, {int fallback = 0}) {
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse('${v ?? ''}') ?? fallback;
  }

  static Future<String?> _httpGet(Uri uri) async {
    final override = testHttpGetter;
    if (override != null) {
      lastNetworkError = null;
      return override(uri);
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
        final req =
            await client.getUrl(uri).timeout(const Duration(seconds: 15));
        req.headers.set('Accept', 'application/vnd.pub.v2+json');
        req.headers.set('User-Agent', 'QudsIDE/2.2.0 (quds_lang)');
        final resp = await req.close().timeout(const Duration(seconds: 15));
        if (resp.statusCode != 200) {
          await resp.drain<void>();
          lastNetworkError = null;
          return null;
        }
        lastNetworkError = null;
        return await utf8
            .decodeStream(resp)
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        lastNetworkError = '$e';
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        return null;
      } finally {
        client?.close(force: true);
      }
    }
    return null;
  }
}
