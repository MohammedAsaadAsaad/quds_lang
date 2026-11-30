/// Framework manifest (`framework.yaml`) parser and local framework registry
/// (`~/.quds/frameworks/registry.json` + cross-platform CLI shims).
///
/// Enables third-party and community frameworks written in Quds + `.qhtml` +
/// `.stub` files (optionally bundling external `pub.dev` dependencies, Dart
/// `QudsWebPlugin` bridges under `plugins/`, and declarative C/Rust `native:`
/// FFI libraries) to be installed once via `qweb framework install`, expose an
/// ergonomic CLI command (e.g. `diwan new site my_shop`, `diwan new model User`),
/// and vendor themselves into each generated project (`./framework/`) for
/// complete per-project version independence.
library;

import 'dart:convert';
import 'dart:io';

import 'web_config.dart';

/// Reserved executable names that a third-party framework CLI may never claim.
const Set<String> qudsReservedFrameworkCliNames = {
  'quds',
  'qweb',
  'dart',
  'flutter',
  'pub',
  'git',
  'sh',
  'bash',
  'zsh',
  'cmd',
  'powershell',
  'pwsh',
  'node',
  'npm',
  'python',
  'python3',
};

/// Declarative manifest parsed from `<frameworkDir>/framework.yaml`.
class QudsFrameworkManifest {
  const QudsFrameworkManifest({
    required this.name,
    this.version = '0.1.0',
    this.cliName,
    this.description = '',
    this.onCreateCommand,
    this.globalCommands = const [],
    this.pubDependencies = const {},
    this.pluginPaths = const [],
    this.nativeLibraries = const {},
  });

  final String name;
  final String version;
  final String? cliName;
  final String description;

  /// Optional craft command executed automatically right after `qweb new --framework`
  /// (e.g. `"on_create"` or `"commands/on_create.quds"`).
  final String? onCreateCommand;

  /// Commands permitted to execute outside an existing Quds Web project
  /// (e.g. `["new site", "new api"]`).
  final List<String> globalCommands;

  /// External `pub.dev` package dependencies required by the framework's
  /// `plugins/*_plugin.dart` bridges (e.g. `{"sqlite3": "^2.4.0", "crypto": "^3.0.7"}`).
  final Map<String, String> pubDependencies;

  /// Explicit plugin file paths relative to `<frameworkDir>` (if empty,
  /// `<frameworkDir>/plugins/*_plugin.dart` are auto-discovered).
  final List<String> pluginPaths;

  /// Declarative C/Rust native shared libraries shipped with the framework.
  final Map<String, QudsNativeLibrarySpec> nativeLibraries;

  /// Normalized CLI command name (falls back to [name] when valid).
  String get effectiveCliName => (cliName ?? name).trim().toLowerCase();

  bool isGlobalCommand(String commandName) {
    final norm = _normalizeCommandKey(commandName);
    for (final g in globalCommands) {
      if (_normalizeCommandKey(g) == norm) return true;
    }
    return false;
  }

  static String _normalizeCommandKey(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll(':', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Parses `framework.yaml` text into a typed [QudsFrameworkManifest].
  static QudsFrameworkManifest parse(
    String yamlSource, {
    String fallbackName = 'framework',
  }) {
    final yaml = parseQudsSimpleYaml(yamlSource);
    final rawName = (yaml['name']?.toString() ?? fallbackName).trim();
    final name = rawName.isEmpty ? fallbackName : rawName;
    final version = (yaml['version']?.toString() ?? '0.1.0').trim();
    final rawCli = yaml['cli']?.toString().trim();
    final cliName = (rawCli == null || rawCli.isEmpty) ? null : rawCli;
    final description = (yaml['description']?.toString() ?? '').trim();
    final rawOnCreate = yaml['on_create']?.toString().trim();
    final onCreateCommand =
        (rawOnCreate == null || rawOnCreate.isEmpty) ? null : rawOnCreate;

    final globals = <String>[];
    final rawGlobals = yaml['global_commands'];
    if (rawGlobals is List) {
      for (final item in rawGlobals) {
        final s = '$item'.trim();
        if (s.isNotEmpty) globals.add(s);
      }
    }

    final deps = <String, String>{};
    final rawDeps = yaml['dependencies'];
    if (rawDeps is Map<String, Object?>) {
      for (final e in rawDeps.entries) {
        final pkg = e.key.trim();
        final ver = e.value?.toString().trim() ?? 'any';
        if (pkg.isNotEmpty) {
          deps[pkg] = ver.isEmpty ? 'any' : ver;
        }
      }
    }

    final plugins = <String>[];
    final rawPlugins = yaml['plugins'];
    if (rawPlugins is List) {
      for (final item in rawPlugins) {
        final s = '$item'.trim();
        if (s.isNotEmpty) plugins.add(s);
      }
    }

    final natives = parseNativeLibrariesFromYaml(yaml['native']);

    return QudsFrameworkManifest(
      name: name,
      version: version.isEmpty ? '0.1.0' : version,
      cliName: cliName,
      description: description,
      onCreateCommand: onCreateCommand,
      globalCommands: List.unmodifiable(globals),
      pubDependencies: Map.unmodifiable(deps),
      pluginPaths: List.unmodifiable(plugins),
      nativeLibraries: Map.unmodifiable(natives),
    );
  }

  /// Reads and parses `<dir>/framework.yaml` (or `.yml`) if present; returns
  /// a default manifest named after the directory if no manifest file exists.
  static QudsFrameworkManifest? tryLoadFromDir(String frameworkDir) {
    final dir = Directory(frameworkDir).absolute;
    if (!dir.existsSync()) return null;
    final sep = Platform.pathSeparator;
    final yamlFile = File('${dir.path}${sep}framework.yaml');
    final ymlFile = File('${dir.path}${sep}framework.yml');
    final file = yamlFile.existsSync()
        ? yamlFile
        : (ymlFile.existsSync() ? ymlFile : null);
    final dirName = dir.uri.pathSegments.lastWhere(
      (s) => s.isNotEmpty,
      orElse: () => 'framework',
    );
    if (file == null) {
      return QudsFrameworkManifest(name: dirName);
    }
    return parse(file.readAsStringSync(), fallbackName: dirName);
  }
}

/// One installed framework entry recorded in `~/.quds/frameworks/registry.json`.
class QudsInstalledFrameworkRecord {
  const QudsInstalledFrameworkRecord({
    required this.name,
    required this.version,
    required this.cliName,
    required this.path,
    required this.source,
    required this.linked,
    required this.installedAt,
    this.description = '',
    this.shimPath,
  });

  final String name;
  final String version;
  final String cliName;
  final String path;
  final String source;
  final bool linked;
  final String installedAt;
  final String description;
  final String? shimPath;

  Map<String, Object?> toJson() => {
        'name': name,
        'version': version,
        'cliName': cliName,
        'path': path,
        'source': source,
        'linked': linked,
        'installedAt': installedAt,
        'description': description,
        if (shimPath != null) 'shimPath': shimPath,
      };

  static QudsInstalledFrameworkRecord fromJson(Map<String, Object?> json) =>
      QudsInstalledFrameworkRecord(
        name: '${json['name'] ?? ''}',
        version: '${json['version'] ?? '0.1.0'}',
        cliName: '${json['cliName'] ?? json['name'] ?? ''}',
        path: '${json['path'] ?? ''}',
        source: '${json['source'] ?? ''}',
        linked: json['linked'] == true,
        installedAt: '${json['installedAt'] ?? ''}',
        description: '${json['description'] ?? ''}',
        shimPath: json['shimPath']?.toString(),
      );
}

/// Manages installed Quds Web frameworks under `~/.quds/frameworks/` and their
/// cross-platform CLI shim launchers in the user's `pub-cache/bin` directory.
class QudsFrameworkRegistry {
  QudsFrameworkRegistry({
    String? frameworksHome,
    String? shimBinDir,
  })  : frameworksHome =
            Directory(frameworksHome ?? defaultFrameworksHome()).absolute.path,
        shimBinDir = Directory(shimBinDir ?? defaultShimBinDir()).absolute.path;

  final String frameworksHome;
  final String shimBinDir;

  static String defaultFrameworksHome() {
    final envOverride = Platform.environment['QUDS_FRAMEWORKS_HOME'];
    if (envOverride != null && envOverride.trim().isNotEmpty) {
      return envOverride.trim();
    }
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.current.path;
    final sep = Platform.pathSeparator;
    return '$home$sep.quds${sep}frameworks';
  }

  static String defaultShimBinDir() {
    final envOverride = Platform.environment['QUDS_SHIM_BIN_DIR'];
    if (envOverride != null && envOverride.trim().isNotEmpty) {
      return envOverride.trim();
    }
    final pubCache = Platform.environment['PUB_CACHE'];
    final sep = Platform.pathSeparator;
    if (pubCache != null && pubCache.trim().isNotEmpty) {
      return '${pubCache.trim()}${sep}bin';
    }
    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'] ??
          '${Platform.environment['USERPROFILE'] ?? Directory.current.path}\\AppData\\Local';
      return '$localAppData\\Pub\\Cache\\bin';
    }
    final home = Platform.environment['HOME'] ?? Directory.current.path;
    return '$home$sep.pub-cache${sep}bin';
  }

  File get _registryFile =>
      File('$frameworksHome${Platform.pathSeparator}registry.json');

  List<QudsInstalledFrameworkRecord> list() {
    if (!_registryFile.existsSync()) return const [];
    try {
      final decoded = jsonDecode(_registryFile.readAsStringSync());
      if (decoded is! Map<String, Object?>) return const [];
      final raw = decoded['frameworks'];
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map<String, Object?>)
            QudsInstalledFrameworkRecord.fromJson(item),
      ]..sort((a, b) => a.name.compareTo(b.name));
    } catch (_) {
      return const [];
    }
  }

  QudsInstalledFrameworkRecord? findByNameOrCli(String nameOrCli) {
    final key = nameOrCli.trim().toLowerCase();
    for (final rec in list()) {
      if (rec.name.toLowerCase() == key || rec.cliName.toLowerCase() == key) {
        return rec;
      }
    }
    return null;
  }

  void _saveAll(List<QudsInstalledFrameworkRecord> records) {
    _registryFile.parent.createSync(recursive: true);
    final payload = const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'frameworks': [for (final r in records) r.toJson()],
    });
    _registryFile.writeAsStringSync('$payload\n');
  }

  static bool isGitSource(String source) {
    final s = source.trim().toLowerCase();
    return s.startsWith('http://') ||
        s.startsWith('https://') ||
        s.startsWith('git@') ||
        s.startsWith('ssh://') ||
        s.endsWith('.git');
  }

  static void validateCliName(String cliName) {
    final clean = cliName.trim().toLowerCase();
    if (!RegExp(r'^[a-z][a-z0-9_-]{1,31}$').hasMatch(clean)) {
      throw ArgumentError(
        'Invalid framework CLI name "$cliName". Must match ^[a-z][a-z0-9_-]{1,31}\$.',
      );
    }
    if (qudsReservedFrameworkCliNames.contains(clean)) {
      throw ArgumentError(
        'Framework CLI name "$cliName" is reserved and cannot be overridden.',
      );
    }
  }

  /// Installs a Quds Web framework from a local directory path or Git URL,
  /// registers it in `registry.json`, and creates its CLI shim launcher in
  /// [shimBinDir] (unless [createShim] is false).
  Future<QudsInstalledFrameworkRecord> install(
    String source, {
    bool link = false,
    bool force = false,
    bool createShim = true,
  }) async {
    final sep = Platform.pathSeparator;
    Directory? tempCloneDir;
    Directory sourceDir;

    if (isGitSource(source)) {
      if (link) {
        throw ArgumentError('--link can only be used with a local directory.');
      }
      tempCloneDir = Directory.systemTemp.createTempSync('quds_fw_git_');
      final proc = await Process.run(
        'git',
        ['clone', '--depth', '1', source, tempCloneDir.path],
      );
      if (proc.exitCode != 0) {
        tempCloneDir.deleteSync(recursive: true);
        throw StateError(
          'Failed to clone framework "$source": ${proc.stderr}',
        );
      }
      sourceDir = tempCloneDir;
    } else {
      sourceDir = Directory(source).absolute;
      if (!sourceDir.existsSync()) {
        throw StateError('Framework directory not found: ${sourceDir.path}');
      }
    }

    try {
      final manifest = QudsFrameworkManifest.tryLoadFromDir(sourceDir.path);
      if (manifest == null) {
        throw StateError('Could not load framework from ${sourceDir.path}');
      }
      final cliName = manifest.effectiveCliName;
      validateCliName(cliName);

      final existing = list();
      final conflict = existing.where((r) =>
          r.name.toLowerCase() == manifest.name.toLowerCase() ||
          r.cliName.toLowerCase() == cliName);
      if (conflict.isNotEmpty && !force) {
        final c = conflict.first;
        throw StateError(
          'Framework "${c.name}" (cli: "${c.cliName}") is already installed. '
          'Pass --force to replace it.',
        );
      }

      String installedPath;
      if (link) {
        installedPath = sourceDir.path;
      } else {
        final dest = Directory('$frameworksHome$sep${manifest.name}');
        if (dest.existsSync()) {
          dest.deleteSync(recursive: true);
        }
        dest.createSync(recursive: true);
        copyFrameworkDirectory(sourceDir, dest);
        installedPath = dest.absolute.path;
      }

      String? shimPath;
      if (createShim) {
        shimPath = _writeCliShim(manifest.name, cliName);
      }

      final record = QudsInstalledFrameworkRecord(
        name: manifest.name,
        version: manifest.version,
        cliName: cliName,
        path: installedPath,
        source: source,
        linked: link,
        installedAt: DateTime.now().toUtc().toIso8601String(),
        description: manifest.description,
        shimPath: shimPath,
      );

      final updated = [
        for (final r in existing)
          if (r.name.toLowerCase() != manifest.name.toLowerCase() &&
              r.cliName.toLowerCase() != cliName)
            r,
        record,
      ];
      _saveAll(updated);
      return record;
    } finally {
      if (tempCloneDir != null && tempCloneDir.existsSync()) {
        try {
          tempCloneDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Uninstalls a registered framework and removes its CLI shim cleanly.
  bool remove(String nameOrCli) {
    final existing = list();
    final target = findByNameOrCli(nameOrCli);
    if (target == null) return false;

    // Delete stored copy (never delete user's dev directory when --link was used).
    if (!target.linked) {
      final dir = Directory(target.path);
      if (dir.existsSync() &&
          dir.absolute.path
              .startsWith('$frameworksHome${Platform.pathSeparator}')) {
        dir.deleteSync(recursive: true);
      }
    }

    // Remove shim file
    final shimFilePath = target.shimPath ?? _shimFilePath(target.cliName);
    final shimFile = File(shimFilePath);
    if (shimFile.existsSync()) {
      shimFile.deleteSync();
    }

    final remaining = [
      for (final r in existing)
        if (r.name.toLowerCase() != target.name.toLowerCase()) r,
    ];
    _saveAll(remaining);
    return true;
  }

  String _shimFilePath(String cliName) {
    final sep = Platform.pathSeparator;
    return Platform.isWindows
        ? '$shimBinDir$sep$cliName.bat'
        : '$shimBinDir$sep$cliName';
  }

  String _writeCliShim(String frameworkName, String cliName) {
    Directory(shimBinDir).createSync(recursive: true);
    final path = _shimFilePath(cliName);
    final file = File(path);
    if (Platform.isWindows) {
      file.writeAsStringSync(
        '@echo off\r\n'
        'REM Generated by Quds Web (`qweb framework install`)\r\n'
        'qweb framework run $frameworkName %*\r\n',
      );
    } else {
      file.writeAsStringSync(
        '#!/usr/bin/env sh\n'
        '# Generated by Quds Web (`qweb framework install`)\n'
        'exec qweb framework run $frameworkName "\$@"\n',
      );
      Process.runSync('chmod', ['+x', path]);
    }
    return path;
  }

  /// Copies a framework directory cleanly while skipping `.git`, `.dart_tool`,
  /// and `build` metadata folders.
  static void copyFrameworkDirectory(Directory src, Directory dst) {
    dst.createSync(recursive: true);
    final sep = Platform.pathSeparator;
    for (final entity in src.listSync(followLinks: false)) {
      final name = entity.uri.pathSegments
          .lastWhere((s) => s.isNotEmpty, orElse: () => '');
      if (name.isEmpty ||
          name == '.git' ||
          name == '.dart_tool' ||
          name == 'build' ||
          name == '.quds_web') {
        continue;
      }
      final targetPath = '${dst.path}$sep$name';
      if (entity is Directory) {
        copyFrameworkDirectory(entity, Directory(targetPath));
      } else if (entity is File) {
        entity.copySync(targetPath);
      }
    }
  }
}
