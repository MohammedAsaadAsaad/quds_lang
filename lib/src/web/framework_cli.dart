/// Extensible Quds Web Framework CLI Engine (`QudsFrameworkCli` + `quds:cli`).
///
/// Enables third-party and community frameworks authored in Quds + `.qhtml` +
/// `.stub` files (with optional external `pub.dev` plugins and declarative
/// C/Rust `native:` FFI libraries) to ship ergonomic nested CLI commands:
///
/// ```bash
/// diwan new site my_shop
/// cd my_shop
/// diwan new model Person
/// diwan migrate
/// diwan add pub slugify
/// ```
library;

import 'dart:io';

import '../interpreter/exceptions.dart';
import '../interpreter/host_bridge.dart';
import '../interpreter/policy.dart';
import '../interpreter/session.dart';
import '../interpreter/values.dart';
import '../interpreter/workspace.dart';
import 'env_loader.dart';
import 'ffi_loader.dart';
import 'framework_manifest.dart';
import 'io_server.dart';
import 'project_scaffold.dart';
import 'web_config.dart';
import 'web_plugin.dart';

/// Metadata for a discovered Quds framework or project CLI command.
class QudsFrameworkCommandInfo {
  const QudsFrameworkCommandInfo({
    required this.name,
    required this.description,
    required this.filePath,
    required this.sourceLabel,
    this.usage = '',
  });

  final String name;
  final String description;
  final String filePath;
  final String sourceLabel; // 'project' | 'framework'
  final String usage;
}

/// Execution outcome of a framework CLI command.
class QudsFrameworkCliResult {
  const QudsFrameworkCliResult({
    required this.exitCode,
    required this.logs,
    required this.writtenFiles,
    this.createdProjectDir,
    this.error,
  });

  final int exitCode;
  final List<String> logs;
  final List<String> writtenFiles;
  final String? createdProjectDir;
  final String? error;

  bool get succeeded => exitCode == 0 && error == null;
}

/// Result of scaffolding a new Quds Web project paired with a vendored framework.
class QudsFrameworkProjectScaffoldResult {
  const QudsFrameworkProjectScaffoldResult({
    required this.projectDir,
    required this.frameworkName,
    required this.vendoredFrameworkDir,
    required this.createdFiles,
    this.addedPubPackages = const [],
    this.onCreateResult,
  });

  final String projectDir;
  final String frameworkName;
  final String vendoredFrameworkDir;
  final List<String> createdFiles;
  final List<String> addedPubPackages;
  final QudsFrameworkCliResult? onCreateResult;
}

/// Discovers and executes custom `.quds` CLI commands shipped by a Quds Web
/// framework (`<framework>/commands/**/*.quds`) or local project
/// (`cli/commands/**/*.quds`).
class QudsFrameworkCli {
  QudsFrameworkCli(
    String projectDir, {
    String? frameworkDir,
    String? qudsSdkPath,
  })  : projectDir = Directory(projectDir).absolute.path,
        _explicitFrameworkDir = frameworkDir,
        _qudsSdkPath = qudsSdkPath;

  final String projectDir;
  final String? _explicitFrameworkDir;
  final String? _qudsSdkPath;

  /// Resolves the active framework directory from explicit override,
  /// `quds_web.yaml` (`framework:`), installed registry fallback, or local
  /// `framework/` folder.
  Directory? resolveFrameworkDir() {
    if (_explicitFrameworkDir != null && _explicitFrameworkDir.isNotEmpty) {
      final d = Directory(_explicitFrameworkDir);
      if (d.existsSync()) return d.absolute;
      final installed =
          QudsFrameworkRegistry().findByNameOrCli(_explicitFrameworkDir);
      if (installed != null && Directory(installed.path).existsSync()) {
        return Directory(installed.path).absolute;
      }
      return null;
    }
    return resolveFrameworkDirForProject(projectDir);
  }

  /// Resolves the project's primary pages directory (`app` by default).
  String resolveAppDirName() {
    final files = DirectoryWebFileSource(projectDir);
    final cfgEntry =
        files.readFile('quds_web.yaml') ?? files.readFile('quds_web.yml');
    final cfg = QudsWebConfig.resolve(yamlSource: cfgEntry?.text);
    if (cfg.routesDir != null && cfg.routesDir!.isNotEmpty) {
      return cfg.routesDir!.replaceAll(RegExp(r'^/+|/+$'), '');
    }
    final appDir = Directory('$projectDir${Platform.pathSeparator}app');
    if (appDir.existsSync()) return 'app';
    final routesDir = Directory('$projectDir${Platform.pathSeparator}routes');
    if (routesDir.existsSync()) return 'routes';
    return 'app';
  }

  /// Lists all discovered Quds CLI commands (project commands override
  /// framework commands with the same normalized name).
  Future<List<QudsFrameworkCommandInfo>> discoverCommands({
    bool includeProjectCommands = true,
  }) async {
    final byKey = <String, QudsFrameworkCommandInfo>{};

    final fwDir = resolveFrameworkDir();
    if (fwDir != null) {
      final fwCmdDir =
          Directory('${fwDir.path}${Platform.pathSeparator}commands');
      if (fwCmdDir.existsSync()) {
        for (final info in await _scanCommandDir(fwCmdDir, 'framework')) {
          byKey[_normalizeCommandKey(info.name)] = info;
        }
      }
    }

    if (includeProjectCommands) {
      final projCmdDir = Directory(
        '$projectDir${Platform.pathSeparator}cli${Platform.pathSeparator}commands',
      );
      if (projCmdDir.existsSync()) {
        for (final info in await _scanCommandDir(projCmdDir, 'project')) {
          byKey[_normalizeCommandKey(info.name)] = info;
        }
      }
    }

    final list = byKey.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  static String _normalizeCommandKey(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll(':', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');

  Future<List<QudsFrameworkCommandInfo>> _scanCommandDir(
    Directory rootDir,
    String sourceLabel,
  ) async {
    final out = <QudsFrameworkCommandInfo>[];
    final files = rootDir
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((f) => f.path.endsWith('.quds'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    final rootNorm = rootDir.absolute.path.replaceAll('\\', '/');
    for (final file in files) {
      final src = file.readAsStringSync();
      final fullNorm = file.absolute.path.replaceAll('\\', '/');
      var rel = fullNorm.startsWith('$rootNorm/')
          ? fullNorm.substring(rootNorm.length + 1)
          : file.uri.pathSegments.last;
      if (rel.endsWith('.quds')) {
        rel = rel.substring(0, rel.length - 5);
      }

      // Nested `commands/new/model.quds` -> default name `"new model"`.
      // Flat `commands/make_page.quds` -> default name `"make:page"`.
      final String defaultName;
      if (rel.contains('/')) {
        defaultName = rel.replaceAll('/', ' ').replaceAll('_', '-');
      } else {
        defaultName = rel.replaceFirst('_', ':');
      }

      // Extract metadata via fast static header scan (zero side effects!)
      final nameMatch =
          RegExp(r'''^\s*commandName\s*=\s*["']([^"']+)["']''', multiLine: true)
              .firstMatch(src);
      final descMatch =
          RegExp(r'''^\s*description\s*=\s*["']([^"']+)["']''', multiLine: true)
              .firstMatch(src);
      final usageMatch =
          RegExp(r'''^\s*usage\s*=\s*["']([^"']+)["']''', multiLine: true)
              .firstMatch(src);

      out.add(QudsFrameworkCommandInfo(
        name: nameMatch?.group(1) ?? defaultName,
        description: descMatch?.group(1) ?? 'Custom Quds CLI command',
        usage: usageMatch?.group(1) ?? '',
        filePath: file.path,
        sourceLabel: sourceLabel,
      ));
    }
    return out;
  }

  /// Resolves the longest matching multi-word (or colon-separated) command
  /// prefix from raw CLI [tokens] (e.g. `["new", "model", "Person"]` ->
  /// matches `"new model"` with remaining args `["Person"]`) and executes it.
  Future<QudsFrameworkCliResult> runCommandTokens(
    List<String> tokens, {
    bool echoToStdout = false,
    List<QudsWebPlugin> plugins = const [],
    List<QudsHostModule> hostModules = const [],
    bool globalMode = false,
  }) async {
    if (tokens.isEmpty) {
      return const QudsFrameworkCliResult(
        exitCode: 64,
        logs: [],
        writtenFiles: [],
        error: 'No craft command specified.',
      );
    }

    final commands = await discoverCommands(
      includeProjectCommands: !globalMode,
    );

    // Find the longest leading non-flag prefix matching a discovered command.
    var maxPrefix = 0;
    while (maxPrefix < tokens.length && !tokens[maxPrefix].startsWith('-')) {
      maxPrefix++;
    }
    if (maxPrefix > 4) maxPrefix = 4;

    QudsFrameworkCommandInfo? matched;
    var matchedLen = 0;
    for (var len = maxPrefix; len >= 1; len--) {
      final candidate = tokens.sublist(0, len).join(' ');
      final found = _findCommandMatch(commands, candidate);
      if (found != null) {
        matched = found;
        matchedLen = len;
        break;
      }
    }

    if (matched == null) {
      return QudsFrameworkCliResult(
        exitCode: 64,
        logs: const [],
        writtenFiles: const [],
        error:
            'Unknown craft command "${tokens.first}". Run `quds craft list` to see available commands.',
      );
    }

    return _executeMatchedCommand(
      matched,
      tokens.sublist(matchedLen),
      echoToStdout: echoToStdout,
      plugins: plugins,
      hostModules: hostModules,
      globalMode: globalMode,
    );
  }

  /// Executes a named framework/project CLI command with raw CLI arguments.
  Future<QudsFrameworkCliResult> runCommand(
    String commandName,
    List<String> rawArgs, {
    bool echoToStdout = false,
    List<QudsWebPlugin> plugins = const [],
    List<QudsHostModule> hostModules = const [],
    bool globalMode = false,
  }) async {
    final commands = await discoverCommands(
      includeProjectCommands: !globalMode,
    );
    final match = _findCommandMatch(commands, commandName);
    if (match == null) {
      return QudsFrameworkCliResult(
        exitCode: 64,
        logs: const [],
        writtenFiles: const [],
        error:
            'Unknown craft command "$commandName". Run `quds craft list` to see available commands.',
      );
    }
    return _executeMatchedCommand(
      match,
      rawArgs,
      echoToStdout: echoToStdout,
      plugins: plugins,
      hostModules: hostModules,
      globalMode: globalMode,
    );
  }

  QudsFrameworkCommandInfo? _findCommandMatch(
    List<QudsFrameworkCommandInfo> commands,
    String candidate,
  ) {
    final candNorm = _normalizeCommandKey(candidate);
    final candUnderscore = candNorm.replaceAll(' ', '_');
    for (final c in commands) {
      final cNorm = _normalizeCommandKey(c.name);
      if (cNorm == candNorm || cNorm.replaceAll(' ', '_') == candUnderscore) {
        return c;
      }
    }
    return null;
  }

  Future<QudsFrameworkCliResult> _executeMatchedCommand(
    QudsFrameworkCommandInfo match,
    List<String> rawArgs, {
    required bool echoToStdout,
    required List<QudsWebPlugin> plugins,
    required List<QudsHostModule> hostModules,
    required bool globalMode,
  }) async {
    final fwDir = resolveFrameworkDir();
    final fwManifest =
        fwDir != null ? QudsFrameworkManifest.tryLoadFromDir(fwDir.path) : null;

    if (globalMode) {
      if (fwManifest == null || !fwManifest.isGlobalCommand(match.name)) {
        return QudsFrameworkCliResult(
          exitCode: 64,
          logs: const [],
          writtenFiles: const [],
          error:
              'Command "${match.name}" requires an existing Quds Web project. '
              'Run it inside a project directory, or use a global command '
              '(${fwManifest?.globalCommands.join(', ') ?? 'none'}).',
        );
      }
    }

    final parsed = _parseCliArgs(rawArgs);
    final logs = <String>[];
    final writtenFiles = <String>[];
    String? createdProjectRoot;

    // Active root jailed for file operations; in globalMode this starts null
    // until `cli.createProject(dir)` establishes the newly created project dir.
    String activeRoot() {
      if (!globalMode) return projectDir;
      if (createdProjectRoot != null) return createdProjectRoot!;
      throw StateError(
        'Global craft commands must call cli.createProject(dir) before '
        'reading or writing project files.',
      );
    }

    void logLine(String prefix, String msg) {
      final line = prefix.isEmpty ? msg : '$prefix $msg';
      logs.add(line);
      if (echoToStdout) stdout.writeln(line);
    }

    // Load project .env for cli.env(...)
    final fileSource = DirectoryWebFileSource(projectDir);
    final envEntry = globalMode ? null : fileSource.readFile('.env');
    final envLocalEntry = globalMode ? null : fileSource.readFile('.env.local');
    final dotEnv = envEntry != null
        ? QudsEnvLoader.parse(envEntry.text, baseEnv: Platform.environment)
        : const <String, String>{};
    final dotEnvLocal = envLocalEntry != null
        ? QudsEnvLoader.parse(
            envLocalEntry.text,
            baseEnv: {...Platform.environment, ...dotEnv},
          )
        : const <String, String>{};
    final envStore = QudsEnvStore(
      dotEnv: dotEnv,
      dotEnvLocal: dotEnvLocal,
      systemEnv: Platform.environment,
    );

    final appDirName = globalMode ? 'app' : resolveAppDirName();

    File resolveProjectFile(String relPath, QudsCallContext ctx) {
      final root = activeRoot();
      final norm =
          relPath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
      if (norm.isEmpty || norm.split('/').contains('..')) {
        throw QudsRuntimeException(
          'cli path "$relPath" escapes the project root.',
          ctx.span,
        );
      }
      final target = File(
        '$root${Platform.pathSeparator}${norm.replaceAll('/', Platform.pathSeparator)}',
      ).absolute;
      if (target.path != root &&
          !target.path.startsWith('$root${Platform.pathSeparator}')) {
        throw QudsRuntimeException(
          'cli path "$relPath" escapes the project root.',
          ctx.span,
        );
      }
      return target;
    }

    String readStubFile(String stubRel, QudsCallContext ctx) {
      final clean =
          stubRel.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
      if (clean.split('/').contains('..')) {
        throw QudsRuntimeException(
          'Invalid stub path "$stubRel".',
          ctx.span,
        );
      }
      final sep = Platform.pathSeparator;
      final candidates = <File>[
        if (!globalMode)
          File(
              '$projectDir${sep}cli${sep}stubs$sep${clean.replaceAll('/', sep)}'),
        if (fwDir != null)
          File('${fwDir.path}${sep}stubs$sep${clean.replaceAll('/', sep)}'),
        if (!globalMode) File('$projectDir$sep${clean.replaceAll('/', sep)}'),
      ];
      for (final f in candidates) {
        if (f.existsSync()) return f.readAsStringSync();
      }
      throw QudsRuntimeException(
          'Stub template not found: "$stubRel".', ctx.span);
    }

    final cliMod = QudsHostModule.builder(
      'quds:cli',
      description: 'Project-scoped Quds Framework CLI generator helpers.',
    )
        .function(
            'projectDir',
            (p, n, c) =>
                globalMode ? (createdProjectRoot ?? projectDir) : projectDir)
        .function('frameworkDir', (p, n, c) => fwDir?.path ?? '')
        .function('appDir', (p, n, c) => appDirName)
        .function('env', (p, n, c) {
          final k = p.isNotEmpty ? '${p[0]}' : '';
          final def = p.length > 1 ? p[1]?.toString() : null;
          return envStore.get(k, def);
        })
        .function('createProject', (p, n, c) async {
          if (!globalMode) {
            throw QudsRuntimeException(
              'cli.createProject() is only available inside global_commands.',
              c.span,
            );
          }
          final rawDir = p.isNotEmpty ? '${p[0]}'.trim() : '';
          final normDir =
              rawDir.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
          if (normDir.isEmpty ||
              normDir.startsWith('/') ||
              RegExp(r'^[A-Za-z]:').hasMatch(rawDir) ||
              normDir.split('/').contains('..')) {
            throw QudsRuntimeException(
              'Invalid project directory "$rawDir": must be a safe relative folder name.',
              c.span,
            );
          }
          final sep = Platform.pathSeparator;
          final target =
              Directory('$projectDir$sep${normDir.replaceAll('/', sep)}')
                  .absolute;
          if (!target.path.startsWith('$projectDir$sep')) {
            throw QudsRuntimeException(
              'Project directory "$rawDir" escapes the current working directory.',
              c.span,
            );
          }

          final modeStr = (n['mode']?.toString() ?? 'web').toLowerCase();
          final mode =
              modeStr == 'api' ? QudsWebMode.apiOnly : QudsWebMode.full;
          final overwrite = (n['overwrite'] as bool?) ?? false;
          final copyFw = (n['copyFramework'] as bool?) ?? true;
          final runPubGet = (n['runPubGet'] as bool?) ?? false;
          final appName = n['name']?.toString();
          final host = n['host']?.toString() ?? '127.0.0.1';
          final port = n['port'] is num ? (n['port'] as num).toInt() : 8080;

          final created = scaffoldQudsWebProject(
            target.path,
            mode: mode,
            appName: appName,
            host: host,
            port: port,
            overwrite: overwrite,
          );
          for (final rel in created) {
            writtenFiles.add('$normDir/$rel');
          }

          if (copyFw && fwDir != null && fwDir.existsSync()) {
            final vendored = Directory('${target.path}${sep}framework');
            if (vendored.existsSync()) vendored.deleteSync(recursive: true);
            QudsFrameworkRegistry.copyFrameworkDirectory(fwDir, vendored);
            _ensureFrameworkFieldInYaml(target.path, './framework');
            final m = QudsFrameworkManifest.tryLoadFromDir(vendored.path);
            if (m != null) {
              await syncFrameworkDependenciesToProject(
                target.path,
                m,
                qudsSdkPath: _qudsSdkPath,
                runPubGet: runPubGet,
              );
            }
          }

          createdProjectRoot = target.path;
          logLine('[CREATE]',
              '$normDir/ (Quds Web + ${fwManifest?.name ?? 'framework'})');
          return target.path;
        })
        .function('exists', (p, n, c) {
          final f = resolveProjectFile('${p[0]}', c);
          return f.existsSync() || Directory(f.path).existsSync();
        })
        .function('readFile', (p, n, c) {
          final f = resolveProjectFile('${p[0]}', c);
          if (!f.existsSync()) return '';
          return f.readAsStringSync();
        })
        .function('writeFile', (p, n, c) {
          final rel = '${p[0]}';
          final content = p.length > 1 ? '${p[1]}' : '';
          final overwrite = (n['overwrite'] as bool?) ?? false;
          final f = resolveProjectFile(rel, c);
          if (f.existsSync() && !overwrite) {
            logLine(
                '[SKIP]', '$rel (already exists; pass --force to overwrite)');
            return false;
          }
          f.parent.createSync(recursive: true);
          f.writeAsStringSync(content);
          final normalizedRel = rel.replaceAll('\\', '/');
          writtenFiles.add(normalizedRel);
          logLine('[CREATE]', normalizedRel);
          return true;
        })
        .function('deleteFile', (p, n, c) {
          final rel = '${p[0]}';
          final f = resolveProjectFile(rel, c);
          if (!f.existsSync()) return false;
          f.deleteSync();
          logLine('[DELETE]', rel.replaceAll('\\', '/'));
          return true;
        })
        .function('mkdir', (p, n, c) {
          final f = resolveProjectFile('${p[0]}', c);
          Directory(f.path).createSync(recursive: true);
          return true;
        })
        .function('listFiles', (p, n, c) {
          final rel = p.isNotEmpty ? '${p[0]}' : '';
          return DirectoryWebFileSource(activeRoot()).listFiles(prefix: rel);
        })
        .function('addPubPackage', (p, n, c) async {
          final pkg = p.isNotEmpty ? '${p[0]}'.trim() : '';
          if (pkg.isEmpty) {
            throw QudsRuntimeException(
                'cli.addPubPackage requires a package name.', c.span);
          }
          final version = n['version']?.toString() ?? 'any';
          final runPubGet = (n['runPubGet'] as bool?) ?? true;
          final res = await addPubPluginToProject(
            activeRoot(),
            pkg,
            versionConstraint: version,
            qudsSdkPath: _qudsSdkPath,
            runPubGet: runPubGet,
          );
          logLine('[PUB]',
              'Added ${res.packageName} (${res.versionConstraint}) -> ${res.pluginFilePath}');
          return {
            'package': res.packageName,
            'version': res.versionConstraint,
            'pluginFile': res.pluginFilePath,
            'exitCode': res.pubGetExitCode,
          };
        })
        .function('addNativeLib', (p, n, c) {
          final name = p.isNotEmpty ? '${p[0]}'.trim() : '';
          if (name.isEmpty) {
            throw QudsRuntimeException(
                'cli.addNativeLib requires a library name.', c.span);
          }
          final rawFuncs = n['functions'];
          final funcs = <String, String>{};
          if (rawFuncs is Map) {
            for (final e in rawFuncs.entries) {
              funcs['${e.key}'] = '${e.value}';
            }
          }
          final file = addNativeLibraryToProjectConfig(
            activeRoot(),
            name: name,
            defaultPath: n['library']?.toString(),
            linuxPath: n['linux']?.toString(),
            macosPath: n['macos']?.toString(),
            windowsPath: n['windows']?.toString(),
            functions: funcs,
          );
          logLine('[NATIVE]', 'Registered native:$name in ${file.path}');
          return true;
        })
        .function('renderStub', (p, n, c) {
          final stubName = '${p[0]}';
          var text = readStubFile(stubName, c);
          final vars = <String, Object?>{
            if (p.length > 1 && p[1] is Map)
              for (final e in (p[1] as Map).entries) '${e.key}': e.value,
            ...n,
          };
          for (final e in vars.entries) {
            text = text.replaceAll('__${e.key}__', '${e.value ?? ''}');
            text = text.replaceAll('{{${e.key}}}', '${e.value ?? ''}');
            text = text.replaceAll('{{ ${e.key} }}', '${e.value ?? ''}');
          }
          return text;
        })
        .function('pascalCase', (p, n, c) => _toPascalCase('${p[0]}'))
        .function('camelCase', (p, n, c) => _toCamelCase('${p[0]}'))
        .function('snakeCase', (p, n, c) => _toSnakeCase('${p[0]}'))
        .function('kebabCase', (p, n, c) => _toKebabCase('${p[0]}'))
        .function('info', (p, n, c) {
          logLine('[INFO]', p.isNotEmpty ? '${p[0]}' : '');
          return null;
        })
        .function('success', (p, n, c) {
          logLine('[OK]', p.isNotEmpty ? '${p[0]}' : '');
          return null;
        })
        .function('warn', (p, n, c) {
          logLine('[WARN]', p.isNotEmpty ? '${p[0]}' : '');
          return null;
        })
        .function('error', (p, n, c) {
          logLine('[ERROR]', p.isNotEmpty ? '${p[0]}' : '');
          return null;
        })
        .build();

    // Build workspace combining project `lib/` + `framework/lib/` so craft
    // commands can import `use framework.<mod>` and `use lib.<mod>`!
    final wsFiles = <String, String>{};
    if (fwDir != null && fwDir.existsSync()) {
      final fwSource = DirectoryWebFileSource(fwDir.path);
      for (final p in fwSource.listFiles(prefix: 'lib')) {
        if (!p.endsWith('.quds')) continue;
        final e = fwSource.readFile(p);
        if (e != null) {
          wsFiles['framework/${p.substring(4)}'] = e.text;
        }
      }
    }
    if (!globalMode) {
      for (final p in fileSource.listFiles(prefix: 'lib')) {
        if (!p.endsWith('.quds')) continue;
        final e = fileSource.readFile(p);
        if (e != null) {
          wsFiles[p] = e.text;
        }
      }
    }
    final workspace = wsFiles.isEmpty
        ? null
        : QudsWorkspace(
            name: fwManifest?.name ?? 'quds_craft',
            entryPoint: 'craft_entry.quds',
            files: wsFiles,
          );

    // Collect all host modules: cliMod + native FFI (framework + project) + plugins + explicit
    final allModules = <String, QudsHostModule>{
      cliMod.uri: cliMod,
    };
    if (fwDir != null &&
        fwManifest != null &&
        fwManifest.nativeLibraries.isNotEmpty) {
      for (final m in QudsNativeFfiLoader.loadSpecs(
        fwManifest.nativeLibraries,
        rootDir: fwDir.path,
      )) {
        allModules[m.uri] = m;
      }
    }
    if (!globalMode) {
      final cfgEntry = fileSource.readFile('quds_web.yaml') ??
          fileSource.readFile('quds_web.yml');
      if (cfgEntry != null) {
        final cfg = QudsWebConfig.resolve(yamlSource: cfgEntry.text);
        if (cfg.nativeLibraries.isNotEmpty) {
          for (final m in QudsNativeFfiLoader.loadAll(
            cfg,
            rootDir: projectDir,
          )) {
            allModules[m.uri] = m;
          }
        }
      }
    }
    for (final p in plugins) {
      for (final m in p.modules) {
        allModules[m.uri] = m;
      }
    }
    for (final m in hostModules) {
      allModules[m.uri] = m;
    }

    final basePolicy = QudsExecutionPolicy.scientific();
    final session = QudsSession(
      policy: basePolicy.copyWith(
        allowImports: true,
        allowedLibraries: {
          ...?basePolicy.allowedLibraries,
          ...allModules.keys,
        },
      ),
      projectWorkspace: workspace,
      allowTopLevelRebind: true,
    );
    for (final m in allModules.values) {
      session.registerHostModule(m);
    }

    try {
      final src = File(match.filePath).readAsStringSync();
      final loadRes = await session.run(src, file: match.filePath);
      if (!loadRes.succeeded) {
        return QudsFrameworkCliResult(
          exitCode: 1,
          logs: logs,
          writtenFiles: writtenFiles,
          createdProjectDir: createdProjectRoot,
          error: '${loadRes.error}',
        );
      }

      session.setVariable('__cli_args', parsed.positional);
      session.setVariable('__cli_flags', parsed.flags);
      final execRes = await session.run(
        'run(__cli_args, __cli_flags)',
        file: '${match.filePath}::run',
      );
      if (!execRes.succeeded) {
        return QudsFrameworkCliResult(
          exitCode: 1,
          logs: logs,
          writtenFiles: writtenFiles,
          createdProjectDir: createdProjectRoot,
          error: '${execRes.error}',
        );
      }

      final code = execRes.value is num ? (execRes.value as num).toInt() : 0;
      return QudsFrameworkCliResult(
        exitCode: code,
        logs: logs,
        writtenFiles: writtenFiles,
        createdProjectDir: createdProjectRoot,
      );
    } finally {
      await session.dispose();
    }
  }

  static void _ensureFrameworkFieldInYaml(
      String projectDir, String frameworkValue) {
    final sep = Platform.pathSeparator;
    final cfgFile = File('$projectDir${sep}quds_web.yaml');
    if (!cfgFile.existsSync()) {
      cfgFile.writeAsStringSync('framework: $frameworkValue\n');
      return;
    }
    final content = cfgFile.readAsStringSync();
    final rx = RegExp(r'^framework\s*:.*$', multiLine: true);
    if (rx.hasMatch(content)) {
      cfgFile.writeAsStringSync(
        content.replaceFirst(rx, 'framework: $frameworkValue'),
      );
    } else {
      final sepNl = content.endsWith('\n') ? '' : '\n';
      cfgFile.writeAsStringSync('$content${sepNl}framework: $frameworkValue\n');
    }
  }

  /// Scaffolds a standalone Quds Web project paired with a vendored copy of
  /// [frameworkSource] (local path, Git URL, or installed registry name),
  /// merges the framework's `pub.dev` dependencies, and runs `on_create` if
  /// declared in `framework.yaml`.
  static Future<QudsFrameworkProjectScaffoldResult>
      scaffoldProjectWithFramework(
    String targetDir, {
    required String frameworkSource,
    required QudsWebMode mode,
    String? appName,
    String host = '127.0.0.1',
    int port = 8080,
    bool overwrite = false,
    bool runPubGet = true,
    String? qudsSdkPath,
    QudsFrameworkRegistry? registry,
  }) async {
    Directory? tempCloneDir;
    Directory resolvedFwDir;

    final reg = registry ?? QudsFrameworkRegistry();
    final fromRegistry = reg.findByNameOrCli(frameworkSource);
    if (fromRegistry != null && Directory(fromRegistry.path).existsSync()) {
      resolvedFwDir = Directory(fromRegistry.path).absolute;
    } else if (QudsFrameworkRegistry.isGitSource(frameworkSource)) {
      tempCloneDir = Directory.systemTemp.createTempSync('quds_fw_new_');
      final proc = await Process.run(
        'git',
        ['clone', '--depth', '1', frameworkSource, tempCloneDir.path],
      );
      if (proc.exitCode != 0) {
        tempCloneDir.deleteSync(recursive: true);
        throw StateError(
          'Failed to clone framework "$frameworkSource": ${proc.stderr}',
        );
      }
      resolvedFwDir = tempCloneDir;
    } else {
      resolvedFwDir = Directory(frameworkSource).absolute;
      if (!resolvedFwDir.existsSync()) {
        throw StateError(
          'Framework "$frameworkSource" was not found locally or in installed frameworks.',
        );
      }
    }

    try {
      final created = scaffoldQudsWebProject(
        targetDir,
        mode: mode,
        appName: appName,
        host: host,
        port: port,
        overwrite: overwrite,
      );

      final absTarget = Directory(targetDir).absolute.path;
      final sep = Platform.pathSeparator;
      final vendoredDir = Directory('$absTarget${sep}framework');
      if (vendoredDir.existsSync()) {
        vendoredDir.deleteSync(recursive: true);
      }
      QudsFrameworkRegistry.copyFrameworkDirectory(resolvedFwDir, vendoredDir);
      _ensureFrameworkFieldInYaml(absTarget, './framework');

      final manifest = QudsFrameworkManifest.tryLoadFromDir(vendoredDir.path) ??
          const QudsFrameworkManifest(name: 'framework');

      final depSync = await syncFrameworkDependenciesToProject(
        absTarget,
        manifest,
        qudsSdkPath: qudsSdkPath,
        runPubGet: runPubGet,
      );

      QudsFrameworkCliResult? onCreateRes;
      if (manifest.onCreateCommand != null &&
          manifest.onCreateCommand!.isNotEmpty) {
        var hookName = manifest.onCreateCommand!;
        if (hookName.startsWith('commands/')) {
          hookName = hookName.substring('commands/'.length);
        }
        if (hookName.endsWith('.quds')) {
          hookName = hookName.substring(0, hookName.length - 5);
        }
        hookName = hookName.replaceAll('/', ' ');
        final cli = QudsFrameworkCli(absTarget, qudsSdkPath: qudsSdkPath);
        onCreateRes = await cli.runCommand(hookName, const []);
      }

      return QudsFrameworkProjectScaffoldResult(
        projectDir: absTarget,
        frameworkName: manifest.name,
        vendoredFrameworkDir: vendoredDir.absolute.path,
        createdFiles: [
          ...created,
          if (onCreateRes != null) ...onCreateRes.writtenFiles,
        ],
        addedPubPackages: depSync.addedPackages,
        onCreateResult: onCreateRes,
      );
    } finally {
      if (tempCloneDir != null && tempCloneDir.existsSync()) {
        try {
          tempCloneDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  static ({List<String> positional, Map<String, Object?> flags}) _parseCliArgs(
    List<String> rawArgs,
  ) {
    final pos = <String>[];
    final flags = <String, Object?>{};
    for (var i = 0; i < rawArgs.length; i++) {
      final a = rawArgs[i];
      if (a.startsWith('--')) {
        final body = a.substring(2);
        final eq = body.indexOf('=');
        if (eq > 0) {
          flags[body.substring(0, eq)] = body.substring(eq + 1);
        } else if (i + 1 < rawArgs.length && !rawArgs[i + 1].startsWith('-')) {
          flags[body] = rawArgs[++i];
        } else {
          flags[body] = true;
        }
      } else {
        pos.add(a);
      }
    }
    return (positional: pos, flags: flags);
  }

  static List<String> _splitWords(String raw) {
    final spaced = raw
        .replaceAllMapped(
            RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m.group(1)} ${m.group(2)}')
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), ' ')
        .trim();
    if (spaced.isEmpty) return const [];
    return spaced.split(RegExp(r'\s+')).map((w) => w.toLowerCase()).toList();
  }

  static String _toPascalCase(String raw) => _splitWords(raw)
      .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
      .join();

  static String _toCamelCase(String raw) {
    final p = _toPascalCase(raw);
    if (p.isEmpty) return '';
    return '${p[0].toLowerCase()}${p.substring(1)}';
  }

  static String _toSnakeCase(String raw) => _splitWords(raw).join('_');
  static String _toKebabCase(String raw) => _splitWords(raw).join('-');
}
