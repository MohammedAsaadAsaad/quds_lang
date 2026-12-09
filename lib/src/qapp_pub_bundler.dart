/// General-purpose pub.dev / Dart package bundler for `.qapp` archives.
///
/// Resolves pure-Dart dependencies declared under `"dependencies"` in
/// `quds_app.json`, transpiles their `lib/**/*.dart` sources into Quds 1.2
/// (`packages/<pkg>/lib/**/*.quds`) using [convertDartToQuds], and returns the
/// generated virtual files so the Quds interpreter can execute
/// `use package:<pkg>/<entry>.dart` with zero host-side specialization.
library;

import 'dart:convert';
import 'dart:io';

import 'dart_migrator.dart';
import 'interpreter/platform_channel_shim.dart';

/// Result of bundling `pub.dev` / local Dart dependencies for a `.qapp`.
class QappPubBundleResult {
  const QappPubBundleResult({
    required this.files,
    required this.bundledPackages,
    this.shimmedPackages = const [],
    this.autoRequiredCapabilities = const [],
    this.warnings = const [],
  });

  /// Virtual workspace paths (`packages/<pkg>/lib/...quds`) -> Quds source.
  final Map<String, String> files;

  /// Names of all resolved packages bundled into [files] (pure Dart + shimmed).
  final List<String> bundledPackages;

  /// Names of Flutter platform-channel packages satisfied via Quds Host Shims.
  final List<String> shimmedPackages;

  /// Canonical Host capabilities automatically required by [shimmedPackages].
  final List<String> autoRequiredCapabilities;

  /// Non-fatal warnings encountered during transpilation.
  final List<String> warnings;
}

/// Resolves [dependencies] (in standard `pubspec.yaml` map syntax, e.g.
/// `{"quds_formula_parser": "^0.1.0", "flutter_secure_storage": "^9.2.0"}`)
/// and bundles:
/// 1. Supported Flutter `MethodChannel` packages via Quds Host Shims
///    (`QudsChannelShimCatalog`), backed by Host-enforced 28-capability checks.
/// 2. Pure-Dart `pub.dev` / local packages via `dart pub get` +
///    [convertDartToQuds] into `packages/<pkg>/lib/**/*.quds`.
Future<QappPubBundleResult> bundleQappPubDependencies(
  Map<String, Object?> dependencies, {
  Map<String, Object?>? dependencyOverrides,
  String? projectDirPath,
  bool offlineFirst = true,
}) async {
  if (dependencies.isEmpty) {
    return const QappPubBundleResult(files: {}, bundledPackages: []);
  }

  final outFiles = <String, String>{};
  final bundledNames = <String>[];
  final shimmedNames = <String>[];
  final autoCaps = <String>{};
  final warnings = <String>[];
  final dartDeps = <String, Object?>{};

  for (final entry in dependencies.entries) {
    final pkgName = entry.key.trim();
    if (pkgName.isEmpty) continue;
    final shimSpec = QudsChannelShimCatalog.byPackage(pkgName);
    if (shimSpec != null) {
      outFiles[shimSpec.shimEntryPath] = shimSpec.shimSource;
      shimmedNames.add(shimSpec.packageName);
      bundledNames.add(shimSpec.packageName);
      autoCaps.addAll(shimSpec.requiredCapabilities);
    } else {
      dartDeps[pkgName] = entry.value;
    }
  }

  if (dartDeps.isEmpty) {
    bundledNames.sort();
    shimmedNames.sort();
    final sortedCaps = autoCaps.toList()..sort();
    return QappPubBundleResult(
      files: outFiles,
      bundledPackages: bundledNames,
      shimmedPackages: shimmedNames,
      autoRequiredCapabilities: sortedCaps,
      warnings: warnings,
    );
  }

  // On Android / iOS (no `dart` CLI binary), or if local `dart pub get` is
  // unavailable, use our 100% pure-Dart `pub.dev` tarball fetcher + TAR
  // extractor so real pub.dev packages install directly on mobile devices!
  final hasPathOrGit = dartDeps.values.any((v) => v is Map);
  if ((Platform.isAndroid || Platform.isIOS) && !hasPathOrGit) {
    final direct = await downloadAndConvertPubPackagesDirect(dartDeps);
    outFiles.addAll(direct.files);
    for (final b in direct.bundledPackages) {
      if (!bundledNames.contains(b)) bundledNames.add(b);
    }
    for (final s in direct.shimmedPackages) {
      if (!shimmedNames.contains(s)) shimmedNames.add(s);
    }
    autoCaps.addAll(direct.autoRequiredCapabilities);
    warnings.addAll(direct.warnings);
    bundledNames.sort();
    shimmedNames.sort();
    final sortedCaps = autoCaps.toList()..sort();
    return QappPubBundleResult(
      files: outFiles,
      bundledPackages: bundledNames,
      shimmedPackages: shimmedNames,
      autoRequiredCapabilities: sortedCaps,
      warnings: warnings,
    );
  }

  final tempDir = Directory.systemTemp.createTempSync('quds_qapp_deps_');
  try {
    final baseUri = projectDirPath != null
        ? Directory(projectDirPath).absolute.uri
        : Directory.current.absolute.uri;

    final pubspec = StringBuffer()
      ..writeln('name: _quds_qapp_dep_resolver')
      ..writeln('publish_to: none')
      ..writeln('environment:')
      ..writeln("  sdk: '>=3.0.0 <4.0.0'")
      ..writeln('dependencies:');
    _writeDepMap(pubspec, dartDeps, baseUri);
    if (dependencyOverrides != null && dependencyOverrides.isNotEmpty) {
      pubspec.writeln('dependency_overrides:');
      _writeDepMap(pubspec, dependencyOverrides, baseUri);
    }

    File('${tempDir.path}/pubspec.yaml').writeAsStringSync(pubspec.toString());

    ProcessResult? pubRes;
    try {
      if (offlineFirst) {
        pubRes = await Process.run(
          'dart',
          ['pub', 'get', '--offline', '--no-example'],
          workingDirectory: tempDir.path,
        );
      }
      if (pubRes == null || pubRes.exitCode != 0) {
        pubRes = await Process.run(
          'dart',
          ['pub', 'get', '--no-example'],
          workingDirectory: tempDir.path,
        );
      }
    } on ProcessException {
      // No `dart` CLI on this device — fall back to pure-Dart pub.dev tarball downloader!
      if (!hasPathOrGit) {
        final direct = await downloadAndConvertPubPackagesDirect(dartDeps);
        outFiles.addAll(direct.files);
        for (final b in direct.bundledPackages) {
          if (!bundledNames.contains(b)) bundledNames.add(b);
        }
        for (final s in direct.shimmedPackages) {
          if (!shimmedNames.contains(s)) shimmedNames.add(s);
        }
        autoCaps.addAll(direct.autoRequiredCapabilities);
        warnings.addAll(direct.warnings);
        bundledNames.sort();
        shimmedNames.sort();
        final sortedCaps = autoCaps.toList()..sort();
        return QappPubBundleResult(
          files: outFiles,
          bundledPackages: bundledNames,
          shimmedPackages: shimmedNames,
          autoRequiredCapabilities: sortedCaps,
          warnings: warnings,
        );
      }
      rethrow;
    }
    if (pubRes.exitCode != 0) {
      throw StateError(
        'Failed to resolve qapp dependencies via `dart pub get`:\n'
        '${pubRes.stderr}\n${pubRes.stdout}',
      );
    }

    final pkgCfgFile = File('${tempDir.path}/.dart_tool/package_config.json');
    if (!pkgCfgFile.existsSync()) {
      throw StateError(
        'Missing .dart_tool/package_config.json after `dart pub get`.',
      );
    }

    final cfg = jsonDecode(pkgCfgFile.readAsStringSync()) as Map;
    final packages = (cfg['packages'] as List? ?? const <Object?>[]);
    final cfgDirUri = pkgCfgFile.parent.absolute.uri;

    for (final raw in packages) {
      if (raw is! Map) continue;
      final name = '${raw['name'] ?? ''}';
      if (name.isEmpty || name == '_quds_qapp_dep_resolver') continue;
      if (shimmedNames.contains(name)) continue;
      if (name == 'meta') {
        _emitMetaStub(outFiles);
        bundledNames.add(name);
        continue;
      }
      final rootUriRaw = '${raw['rootUri'] ?? ''}';
      final packageUriRaw = '${raw['packageUri'] ?? 'lib/'}';
      if (rootUriRaw.isEmpty) continue;

      final normalizedRoot =
          rootUriRaw.endsWith('/') ? rootUriRaw : '$rootUriRaw/';
      final rootUri = cfgDirUri.resolve(normalizedRoot);
      final libUri = rootUri.resolve(packageUriRaw);
      final libDir = Directory.fromUri(libUri);
      if (!libDir.existsSync()) continue;

      final libPrefix =
          libDir.path.replaceAll('\\', '/').replaceFirst(RegExp(r'/$'), '');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      var fileCount = 0;
      for (final f in dartFiles) {
        final full = f.path.replaceAll('\\', '/');
        final rel = full.startsWith('$libPrefix/')
            ? full.substring(libPrefix.length + 1)
            : full;
        final conv = convertDartToQuds(
          f.readAsStringSync(),
          packageName: name,
          currentRelativePath: 'lib/$rel',
          autoRenameKeywords: true,
        );
        if (conv.qudsSource == null) {
          throw StateError(
            'Failed to bundle Dart package `$name` ($rel):\n'
            '${conv.issues.map((i) => '  - $i').join('\n')}',
          );
        }
        final qudsRel = rel.replaceFirst(RegExp(r'\.dart$'), '.quds');
        outFiles['packages/$name/lib/$qudsRel'] = conv.qudsSource!;
        fileCount++;
        for (final issue in conv.issues) {
          warnings.add('$name/$rel: $issue');
        }
      }
      if (fileCount > 0) {
        bundledNames.add(name);
      }
    }

    bundledNames.sort();
    shimmedNames.sort();
    final sortedCaps = autoCaps.toList()..sort();
    return QappPubBundleResult(
      files: outFiles,
      bundledPackages: bundledNames,
      shimmedPackages: shimmedNames,
      autoRequiredCapabilities: sortedCaps,
      warnings: warnings,
    );
  } finally {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  }
}

/// Installs a single `pub.dev` or Host-Shimmed package directly in 100% pure
/// Dart (ZERO `dart` CLI required — works on Android, iOS, and Desktop!) and
/// returns all generated `packages/<pkg>/lib/**/*.quds` files + capabilities.
Future<QappPubBundleResult> installSingleQappPubPackage(
  String packageName, {
  String constraint = 'any',
}) {
  return downloadAndConvertPubPackagesDirect({packageName: constraint});
}

/// 100% Pure-Dart `pub.dev` package downloader + USTAR TAR extractor +
/// Dart-to-Quds transpiler. Works natively on Android/iOS where no `dart` CLI
/// exists, downloading real `.tar.gz` archives from `https://pub.dev` and
/// recursively resolving pure-Dart transitive dependencies.
Future<QappPubBundleResult> downloadAndConvertPubPackagesDirect(
  Map<String, Object?> dependencies, {
  int maxDepth = 4,
}) async {
  final outFiles = <String, String>{};
  final bundledNames = <String>{};
  final shimmedNames = <String>{};
  final autoCaps = <String>{};
  final warnings = <String>[];
  final visited = <String>{};

  Future<void> installPkg(String rawName, String constraint, int depth) async {
    final name = rawName.trim().toLowerCase();
    if (name.isEmpty || visited.contains(name) || depth > maxDepth) return;
    if (name == 'flutter' ||
        name == 'flutter_web_plugins' ||
        name == 'flutter_test' ||
        name == 'plugin_platform_interface') {
      return;
    }
    visited.add(name);

    if (name == 'meta') {
      _emitMetaStub(outFiles);
      bundledNames.add(name);
      return;
    }

    // 1. Host-Shimmed MethodChannel package -> emit immediately (works offline!)
    final shimSpec = QudsChannelShimCatalog.byPackage(name);
    if (shimSpec != null) {
      outFiles[shimSpec.shimEntryPath] = shimSpec.shimSource;
      shimmedNames.add(shimSpec.packageName);
      bundledNames.add(shimSpec.packageName);
      autoCaps.addAll(shimSpec.requiredCapabilities);
      return;
    }

    // 2. Fetch live package metadata from pub.dev API
    final metaRaw = await _directHttpGetBytes(
      Uri.parse('https://pub.dev/api/packages/${Uri.encodeComponent(name)}'),
      acceptJson: true,
    );
    if (metaRaw == null || metaRaw.isEmpty) {
      warnings.add('Could not fetch pub.dev metadata for `$name`.');
      return;
    }

    final decoded = jsonDecode(utf8.decode(metaRaw));
    if (decoded is! Map) return;
    final chosen = _pickMatchingPubVersion(decoded, constraint);
    if (chosen == null) {
      warnings.add('No published version found on pub.dev for `$name`.');
      return;
    }
    final archiveUrl = '${chosen['archive_url'] ?? ''}'.trim();
    if (archiveUrl.isEmpty) {
      warnings.add('Missing archive_url for `$name`.');
      return;
    }

    // 3. Download real `.tar.gz` archive and extract `lib/**/*.dart`
    final gzBytes = await _directHttpGetBytes(Uri.parse(archiveUrl));
    if (gzBytes == null || gzBytes.isEmpty) {
      warnings.add('Failed to download tarball for `$name`.');
      return;
    }
    final tarBytes = gzip.decode(gzBytes);
    final tarEntries = _extractUstarTarFiles(tarBytes);

    var fileCount = 0;
    final sortedPaths = tarEntries.keys.toList()..sort();
    for (final rawPath in sortedPaths) {
      final norm =
          rawPath.replaceAll('\\', '/').replaceFirst(RegExp(r'^\./'), '');
      if (!norm.startsWith('lib/') || !norm.endsWith('.dart')) continue;
      final rel = norm.substring(4);
      final dartSrc = utf8.decode(tarEntries[rawPath]!, allowMalformed: true);
      final conv = convertDartToQuds(
        dartSrc,
        packageName: name,
        currentRelativePath: 'lib/$rel',
        autoRenameKeywords: true,
      );
      if (conv.qudsSource == null) {
        warnings.add('Skipped untranspilable file $name/$norm');
        continue;
      }
      final qudsRel = rel.replaceFirst(RegExp(r'\.dart$'), '.quds');
      outFiles['packages/$name/lib/$qudsRel'] = conv.qudsSource!;
      fileCount++;
    }
    if (fileCount > 0) {
      bundledNames.add(name);
    }

    // 4. Recursively install pure-Dart or shimmed transitive dependencies
    final ps = chosen['pubspec'];
    if (ps is Map && ps['dependencies'] is Map) {
      final subDeps = ps['dependencies'] as Map;
      for (final e in subDeps.entries) {
        final subName = '${e.key}'.trim();
        final subVal = e.value;
        if (subVal is Map && '${subVal['sdk'] ?? ''}' == 'flutter') continue;
        final subConstraint = subVal is String ? subVal : 'any';
        await installPkg(subName, subConstraint, depth + 1);
      }
    }
  }

  for (final e in dependencies.entries) {
    final c = e.value is String ? (e.value as String) : 'any';
    await installPkg(e.key, c, 0);
  }

  final sortedBundled = bundledNames.toList()..sort();
  final sortedShimmed = shimmedNames.toList()..sort();
  final sortedCaps = autoCaps.toList()..sort();
  return QappPubBundleResult(
    files: outFiles,
    bundledPackages: sortedBundled,
    shimmedPackages: sortedShimmed,
    autoRequiredCapabilities: sortedCaps,
    warnings: warnings,
  );
}

Map<Object?, Object?>? _pickMatchingPubVersion(
  Map<Object?, Object?> pkgJson,
  String constraint,
) {
  final clean = constraint.trim();
  final versions = pkgJson['versions'];
  if (clean.isNotEmpty && clean != 'any' && versions is List) {
    final exactTarget = clean.startsWith('^')
        ? clean.substring(1).trim()
        : clean.replaceFirst(RegExp(r'^[>=<~\s]+'), '').trim();
    // 1. Exact version match if requested
    for (final v in versions.reversed) {
      if (v is Map && '${v['version'] ?? ''}'.trim() == exactTarget) {
        return v;
      }
    }
    // 2. Same major match for caret constraint (e.g. ^0.1.0 -> latest 0.1.x or 0.x)
    final reqParts = exactTarget.split('.');
    if (clean.startsWith('^') && reqParts.length >= 2) {
      for (final v in versions.reversed) {
        if (v is! Map || v['retracted'] == true) continue;
        final ver = '${v['version'] ?? ''}'.trim();
        if (ver.contains('-')) continue;
        final parts = ver.split('.');
        if (parts.length >= 2 && parts[0] == reqParts[0]) {
          if (reqParts[0] != '0' || parts[1] == reqParts[1]) {
            return v;
          }
        }
      }
    }
  }
  final latest = pkgJson['latest'];
  if (latest is Map) return latest;
  if (versions is List && versions.isNotEmpty && versions.last is Map) {
    return versions.last as Map;
  }
  return null;
}

Future<List<int>?> _directHttpGetBytes(
  Uri uri, {
  bool acceptJson = false,
}) async {
  for (var attempt = 0; attempt < 2; attempt++) {
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 20));
      if (acceptJson) {
        req.headers.set('Accept', 'application/vnd.pub.v2+json');
      }
      req.headers.set('User-Agent', 'QudsIDE/2.3.0 (quds_lang)');
      final resp = await req.close().timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final chunks = <int>[];
      await for (final chunk in resp.timeout(const Duration(seconds: 25))) {
        chunks.addAll(chunk);
      }
      return chunks;
    } catch (_) {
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

/// Pure-Dart POSIX USTAR + GNU LongName (`typeflag == 'L'`) TAR extractor.
Map<String, List<int>> _extractUstarTarFiles(List<int> bytes) {
  final out = <String, List<int>>{};
  var offset = 0;
  String? gnuLongName;

  String readCString(int start, int length) {
    final end = (start + length).clamp(0, bytes.length);
    var actualEnd = start;
    while (actualEnd < end && bytes[actualEnd] != 0) {
      actualEnd++;
    }
    return utf8.decode(bytes.sublist(start, actualEnd), allowMalformed: true);
  }

  while (offset + 512 <= bytes.length) {
    var allZero = true;
    for (var i = 0; i < 512; i++) {
      if (bytes[offset + i] != 0) {
        allZero = false;
        break;
      }
    }
    if (allZero) break;

    final rawName = readCString(offset, 100);
    final sizeOctal = readCString(offset + 124, 12).trim();
    final size = int.tryParse(sizeOctal, radix: 8) ?? 0;
    final typeFlag = bytes[offset + 156];
    final prefix = readCString(offset + 345, 155);

    offset += 512;
    if (size < 0 || offset + size > bytes.length) break;
    final payload = bytes.sublist(offset, offset + size);
    final padded = ((size + 511) ~/ 512) * 512;
    offset += padded;

    // GNU LongName extension ('L' == 76)
    if (typeFlag == 76) {
      var len = payload.length;
      while (len > 0 && payload[len - 1] == 0) {
        len--;
      }
      gnuLongName = utf8.decode(payload.sublist(0, len), allowMalformed: true);
      continue;
    }

    final fullName =
        gnuLongName ?? (prefix.isNotEmpty ? '$prefix/$rawName' : rawName);
    gnuLongName = null;

    // Regular file: typeflag == 0 or '0' (48)
    if (typeFlag == 0 || typeFlag == 48) {
      out[fullName] = payload;
    }
  }
  return out;
}

void _writeDepMap(
  StringBuffer buf,
  Map<String, Object?> deps,
  Uri baseUri,
) {
  for (final entry in deps.entries) {
    final name = entry.key.trim();
    if (name.isEmpty) continue;
    final spec = entry.value;
    if (spec == null || spec is String) {
      final constraint = (spec as String?)?.trim() ?? 'any';
      buf.writeln(
          "  $name: ${_yamlQuote(constraint.isEmpty ? 'any' : constraint)}");
    } else if (spec is Map) {
      buf.writeln('  $name:');
      spec.forEach((k, v) {
        final key = '$k';
        if (key == 'path' && v is String) {
          final resolved = Directory(v).isAbsolute
              ? v
              : Directory.fromUri(baseUri.resolve(v)).path;
          buf.writeln('    path: ${_yamlQuote(resolved)}');
        } else if (v is Map) {
          buf.writeln('    $key:');
          v.forEach((sk, sv) {
            buf.writeln('      $sk: ${_yamlQuote('$sv')}');
          });
        } else {
          buf.writeln('    $key: ${_yamlQuote('$v')}');
        }
      });
    }
  }
}

String _yamlQuote(String s) {
  final escaped = s.replaceAll("'", "''");
  return "'$escaped'";
}

void _emitMetaStub(Map<String, String> outFiles) {
  const metaSrc = '''
# Lightweight Quds stub for Dart compile-time annotation package `meta`.
class _MetaAnnotation:
  reason: String
  init(this.reason = "")

immutable = _MetaAnnotation("immutable")
internal = _MetaAnnotation("internal")
visibleForTesting = _MetaAnnotation("visibleForTesting")
visibleForOverriding = _MetaAnnotation("visibleForOverriding")
mustCallSuper = _MetaAnnotation("mustCallSuper")
nonVirtual = _MetaAnnotation("nonVirtual")
optionalTypeArgs = _MetaAnnotation("optionalTypeArgs")
alwaysThrows = _MetaAnnotation("alwaysThrows")
experimental = _MetaAnnotation("experimental")
doNotStore = _MetaAnnotation("doNotStore")
redeclare = _MetaAnnotation("redeclare")
useResult = _MetaAnnotation("useResult")
''';
  outFiles['packages/meta/lib/meta.quds'] = metaSrc;
  outFiles['packages/meta/lib/meta_meta.quds'] =
      '# Stub for package:meta/meta_meta.dart\n';
  outFiles['packages/meta/lib/dart2js.quds'] =
      '# Stub for package:meta/dart2js.dart\n';
}
