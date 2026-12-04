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
      buf.writeln("  $name: ${_yamlQuote(constraint.isEmpty ? 'any' : constraint)}");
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
