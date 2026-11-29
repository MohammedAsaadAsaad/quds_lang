/// Extensible Quds Web Framework CLI Engine (`QudsFrameworkCli` + `quds:cli`).
///
/// Enables frameworks authored 100% in Quds + `.qhtml` + `.stub` files to ship
/// their own artisan-style CLI code generators (e.g. `make:page`, `make:resource`,
/// `make:endpoint`, `make:component`, `make:guard`) invoked via:
///
/// ```bash
/// quds craft list
/// quds craft make:page billing --title="الفواتير"
/// quds craft make:resource invoices
/// ```
library;

import 'dart:io';

import '../interpreter/exceptions.dart';
import '../interpreter/host_bridge.dart';
import '../interpreter/policy.dart';
import '../interpreter/session.dart';
import '../interpreter/values.dart';
import 'env_loader.dart';
import 'io_server.dart';
import 'web_config.dart';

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
    this.error,
  });

  final int exitCode;
  final List<String> logs;
  final List<String> writtenFiles;
  final String? error;

  bool get succeeded => exitCode == 0 && error == null;
}

/// Discovers and executes custom `.quds` CLI commands shipped by a Quds Web
/// framework (`<framework>/commands/*.quds`) or local project (`cli/commands/*.quds`).
class QudsFrameworkCli {
  QudsFrameworkCli(String projectDir, {String? frameworkDir})
      : projectDir = Directory(projectDir).absolute.path,
        _explicitFrameworkDir = frameworkDir;

  final String projectDir;
  final String? _explicitFrameworkDir;

  /// Resolves the active framework directory from explicit override,
  /// `quds_web.yaml` (`framework:`), or local `framework/` folder.
  Directory? resolveFrameworkDir() {
    if (_explicitFrameworkDir != null && _explicitFrameworkDir.isNotEmpty) {
      final d = Directory(_explicitFrameworkDir);
      return d.existsSync() ? d.absolute : null;
    }
    final files = DirectoryWebFileSource(projectDir);
    final cfgEntry =
        files.readFile('quds_web.yaml') ?? files.readFile('quds_web.yml');
    final cfg = QudsWebConfig.resolve(yamlSource: cfgEntry?.text);
    final raw = cfg.frameworkPath;
    if (raw != null && raw.isNotEmpty) {
      final d = Directory(raw).isAbsolute
          ? Directory(raw)
          : Directory('$projectDir${Platform.pathSeparator}$raw');
      if (d.existsSync()) return d.absolute;
    }
    final local = Directory('$projectDir${Platform.pathSeparator}framework');
    return local.existsSync() ? local.absolute : null;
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
  /// framework commands with the same name).
  Future<List<QudsFrameworkCommandInfo>> discoverCommands() async {
    final byName = <String, QudsFrameworkCommandInfo>{};

    final fwDir = resolveFrameworkDir();
    if (fwDir != null) {
      final fwCmdDir =
          Directory('${fwDir.path}${Platform.pathSeparator}commands');
      if (fwCmdDir.existsSync()) {
        for (final info in await _scanCommandDir(fwCmdDir, 'framework')) {
          byName[info.name] = info;
        }
      }
    }

    final projCmdDir = Directory(
      '$projectDir${Platform.pathSeparator}cli${Platform.pathSeparator}commands',
    );
    if (projCmdDir.existsSync()) {
      for (final info in await _scanCommandDir(projCmdDir, 'project')) {
        byName[info.name] = info;
      }
    }

    final list = byName.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  Future<List<QudsFrameworkCommandInfo>> _scanCommandDir(
    Directory dir,
    String sourceLabel,
  ) async {
    final out = <QudsFrameworkCommandInfo>[];
    final files = dir
        .listSync(followLinks: false)
        .whereType<File>()
        .where((f) => f.path.endsWith('.quds'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    for (final file in files) {
      final src = file.readAsStringSync();
      final baseName = file.uri.pathSegments.last;
      final defaultName =
          baseName.substring(0, baseName.length - 5).replaceFirst('_', ':');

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

  /// Executes a named framework/project CLI command with raw CLI arguments.
  Future<QudsFrameworkCliResult> runCommand(
    String commandName,
    List<String> rawArgs, {
    bool echoToStdout = false,
  }) async {
    final commands = await discoverCommands();
    QudsFrameworkCommandInfo? match;
    for (final c in commands) {
      if (c.name == commandName ||
          c.name.replaceAll(':', '_') == commandName.replaceAll(':', '_')) {
        match = c;
        break;
      }
    }

    if (match == null) {
      return QudsFrameworkCliResult(
        exitCode: 64,
        logs: const [],
        writtenFiles: const [],
        error:
            'Unknown craft command "$commandName". Run `quds craft list` to see available commands.',
      );
    }

    final parsed = _parseCliArgs(rawArgs);
    final logs = <String>[];
    final writtenFiles = <String>[];

    void logLine(String prefix, String msg) {
      final line = prefix.isEmpty ? msg : '$prefix $msg';
      logs.add(line);
      if (echoToStdout) stdout.writeln(line);
    }

    // Load project .env for cli.env(...)
    final fileSource = DirectoryWebFileSource(projectDir);
    final envEntry = fileSource.readFile('.env');
    final envLocalEntry = fileSource.readFile('.env.local');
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

    final fwDir = resolveFrameworkDir();
    final appDirName = resolveAppDirName();

    File resolveProjectFile(String relPath, QudsCallContext ctx) {
      final norm =
          relPath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
      if (norm.isEmpty || norm.split('/').contains('..')) {
        throw QudsRuntimeException(
          'cli path "$relPath" escapes the project root.',
          ctx.span,
        );
      }
      final target = File(
        '$projectDir${Platform.pathSeparator}${norm.replaceAll('/', Platform.pathSeparator)}',
      ).absolute;
      if (target.path != projectDir &&
          !target.path.startsWith('$projectDir${Platform.pathSeparator}')) {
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
      final sep = Platform.pathSeparator;
      final candidates = <File>[
        File(
            '$projectDir${sep}cli${sep}stubs$sep${clean.replaceAll('/', sep)}'),
        if (fwDir != null)
          File('${fwDir.path}${sep}stubs$sep${clean.replaceAll('/', sep)}'),
        File('$projectDir$sep${clean.replaceAll('/', sep)}'),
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
        .function('projectDir', (p, n, c) => projectDir)
        .function('appDir', (p, n, c) => appDirName)
        .function('env', (p, n, c) {
          final k = p.isNotEmpty ? '${p[0]}' : '';
          final def = p.length > 1 ? p[1]?.toString() : null;
          return envStore.get(k, def);
        })
        .function('exists', (p, n, c) {
          final f = resolveProjectFile('${p[0]}', c);
          return f.existsSync();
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
        .function('mkdir', (p, n, c) {
          final f = resolveProjectFile('${p[0]}', c);
          Directory(f.path).createSync(recursive: true);
          return true;
        })
        .function('listFiles', (p, n, c) {
          final rel = p.isNotEmpty ? '${p[0]}' : '';
          return fileSource.listFiles(prefix: rel);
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

    final basePolicy = QudsExecutionPolicy.scientific();
    final session = QudsSession(
      policy: basePolicy.copyWith(
        allowImports: true,
        allowedLibraries: {
          ...?basePolicy.allowedLibraries,
          'quds:cli',
        },
      ),
      allowTopLevelRebind: true,
    );
    session.registerHostModule(cliMod);

    try {
      final src = File(match.filePath).readAsStringSync();
      final loadRes = await session.run(src, file: match.filePath);
      if (!loadRes.succeeded) {
        return QudsFrameworkCliResult(
          exitCode: 1,
          logs: logs,
          writtenFiles: writtenFiles,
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
          error: '${execRes.error}',
        );
      }

      final code = execRes.value is num ? (execRes.value as num).toInt() : 0;
      return QudsFrameworkCliResult(
        exitCode: code,
        logs: logs,
        writtenFiles: writtenFiles,
      );
    } finally {
      await session.dispose();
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
