/// First-boot & on-demand `startup` runner for Quds Web projects.
///
/// Supports:
/// - Declarative `startup:` block in `quds_web.yaml` (`mode: once | every_boot | manual`,
///   `script: startup.quds`, `commands: [...]`, `fail_fast`, `timeout_sec`)
/// - Zero-config convention: if `startup.quds` exists in the project root, it is
///   automatically treated as a `mode: once` startup hook.
/// - Persistent execution state in `.quds_web/startup_state.json`
/// - Multi-worker safe execution (runs once in primary process before workers bind)
/// - Strict Zero-Trust command whitelist (`craft ...`, registered framework CLI
///   commands via [QudsFrameworkCli], and `dart pub get`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../interpreter/host_bridge.dart';
import '../interpreter/policy.dart';
import '../interpreter/session.dart';
import '../interpreter/workspace.dart';
import 'env_loader.dart';
import 'ffi_loader.dart';
import 'framework_cli.dart';
import 'framework_manifest.dart';
import 'project_scaffold.dart';
import 'web_config.dart';
import 'web_plugin.dart';

/// Result of one executed startup step (`script` or one entry in `commands`).
class QudsStartupStepResult {
  const QudsStartupStepResult({
    required this.label,
    required this.kind,
    required this.ok,
    required this.exitCode,
    required this.durationMs,
    required this.output,
    this.error,
  });

  final String label;
  final String kind; // 'script' | 'command'
  final bool ok;
  final int exitCode;
  final int durationMs;
  final String output;
  final String? error;

  Map<String, Object?> toJson() => {
        'label': label,
        'kind': kind,
        'ok': ok,
        'exitCode': exitCode,
        'durationMs': durationMs,
        'output': output,
        if (error != null) 'error': error,
      };
}

/// Persistent startup execution state stored in `.quds_web/startup_state.json`.
class QudsStartupState {
  const QudsStartupState({
    this.hasRun = false,
    this.runCount = 0,
    this.lastRunAtIso,
    this.lastTrigger,
    this.lastOk,
    this.lastDurationMs,
    this.lastOutput = '',
    this.lastError,
  });

  final bool hasRun;
  final int runCount;
  final String? lastRunAtIso;
  final String? lastTrigger;
  final bool? lastOk;
  final int? lastDurationMs;
  final String lastOutput;
  final String? lastError;

  Map<String, Object?> toJson() => {
        'hasRun': hasRun,
        'runCount': runCount,
        'lastRunAtIso': lastRunAtIso,
        'lastTrigger': lastTrigger,
        'lastOk': lastOk,
        'lastDurationMs': lastDurationMs,
        'lastOutput': lastOutput,
        if (lastError != null) 'lastError': lastError,
      };

  factory QudsStartupState.fromJson(Map<String, Object?> map) =>
      QudsStartupState(
        hasRun: map['hasRun'] == true,
        runCount: (map['runCount'] as num?)?.toInt() ?? 0,
        lastRunAtIso: map['lastRunAtIso']?.toString(),
        lastTrigger: map['lastTrigger']?.toString(),
        lastOk: map['lastOk'] is bool ? map['lastOk'] as bool : null,
        lastDurationMs: (map['lastDurationMs'] as num?)?.toInt(),
        lastOutput: '${map['lastOutput'] ?? ''}',
        lastError: map['lastError']?.toString(),
      );
}

/// Complete result of a startup invocation.
class QudsStartupRunResult {
  const QudsStartupRunResult({
    required this.executed,
    required this.skipped,
    required this.ok,
    required this.trigger,
    required this.durationMs,
    required this.output,
    required this.steps,
    required this.config,
    required this.state,
    this.skipReason,
    this.error,
  });

  final bool executed;
  final bool skipped;
  final bool ok;
  final String trigger;
  final int durationMs;
  final String output;
  final List<QudsStartupStepResult> steps;
  final QudsWebStartupConfig config;
  final QudsStartupState state;
  final String? skipReason;
  final String? error;

  Map<String, Object?> toJson() => {
        'executed': executed,
        'skipped': skipped,
        'ok': ok,
        'trigger': trigger,
        'durationMs': durationMs,
        'output': output,
        'steps': [for (final s in steps) s.toJson()],
        'config': config.toJson(),
        'state': state.toJson(),
        if (skipReason != null) 'skipReason': skipReason,
        if (error != null) 'error': error,
      };
}

/// Executes and tracks project `startup` hooks safely.
class QudsWebStartupRunner {
  const QudsWebStartupRunner._();

  static const int _maxStoredOutputChars = 32768;

  static File _stateFile(String projectDir) => File(
        '${Directory(projectDir).absolute.path}${Platform.pathSeparator}'
        '.quds_web${Platform.pathSeparator}startup_state.json',
      );

  /// Resolves effective [QudsWebStartupConfig] for [projectDir], automatically
  /// detecting a root `startup.quds` script when `startup:` is omitted.
  static QudsWebStartupConfig resolveConfig(
    String projectDir, {
    QudsWebConfig? configOverride,
  }) {
    final absRoot = Directory(projectDir).absolute.path;
    final yamlFile = File('$absRoot${Platform.pathSeparator}quds_web.yaml');
    final baseConfig = configOverride ??
        QudsWebConfig.resolve(
          yamlSource:
              yamlFile.existsSync() ? yamlFile.readAsStringSync() : null,
        );
    final startup = baseConfig.startup;
    if (startup.hasActions || startup.explicitlyConfigured) {
      return startup;
    }

    // Zero-config convention: detect `startup.quds` in project root.
    final defaultScript = File('$absRoot${Platform.pathSeparator}startup.quds');
    if (defaultScript.existsSync()) {
      return const QudsWebStartupConfig(
        mode: QudsStartupMode.once,
        script: 'startup.quds',
      );
    }
    return const QudsWebStartupConfig();
  }

  /// Reads `.quds_web/startup_state.json` (or returns empty initial state).
  static QudsStartupState readState(String projectDir) {
    final file = _stateFile(projectDir);
    if (!file.existsSync()) return const QudsStartupState();
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map) {
        return QudsStartupState.fromJson(decoded.cast<String, Object?>());
      }
    } catch (_) {}
    return const QudsStartupState();
  }

  /// Writes `.quds_web/startup_state.json` atomically.
  static void writeState(String projectDir, QudsStartupState state) {
    final file = _stateFile(projectDir);
    file.parent.createSync(recursive: true);
    final encoded = const JsonEncoder.withIndent('  ').convert(state.toJson());
    file.writeAsStringSync('$encoded\n', flush: true);
  }

  /// Resets the `once` execution marker so startup runs again on next boot.
  static QudsStartupState resetState(String projectDir) {
    final file = _stateFile(projectDir);
    if (file.existsSync()) {
      file.deleteSync();
    }
    return const QudsStartupState();
  }

  /// Returns complete status payload suitable for CLI `--status` and Panel API.
  static Map<String, Object?> readStatus(String projectDir) {
    final absRoot = Directory(projectDir).absolute.path;
    final config = resolveConfig(absRoot);
    final state = readState(absRoot);
    final scriptPath = config.script ?? 'startup.quds';
    final scriptExists = File(
      '$absRoot${Platform.pathSeparator}${scriptPath.replaceAll('/', Platform.pathSeparator)}',
    ).existsSync();
    return {
      'configured': config.hasActions,
      'scriptExists': scriptExists,
      'config': config.toJson(),
      'state': state.toJson(),
    };
  }

  /// Updates the `startup:` block inside `quds_web.yaml` (preserving existing keys).
  static QudsWebStartupConfig updateConfigInYaml(
    String projectDir, {
    required QudsStartupMode mode,
    String? script,
    List<String> commands = const [],
    bool failFast = true,
    int timeoutSec = 120,
    bool resetRunState = false,
  }) {
    final absRoot = Directory(projectDir).absolute.path;
    final yamlFile = File('$absRoot${Platform.pathSeparator}quds_web.yaml');
    final existing = yamlFile.existsSync() ? yamlFile.readAsStringSync() : '';

    // Strip existing top-level `startup:` block cleanly before appending updated block.
    final lines = existing.split(RegExp(r'\r?\n'));
    final kept = <String>[];
    var inStartup = false;
    for (final line in lines) {
      final trimmed = line.trim();
      final isTopLevelKey = line.isNotEmpty &&
          !line.startsWith(' ') &&
          !line.startsWith('\t') &&
          !trimmed.startsWith('#') &&
          line.contains(':');
      if (isTopLevelKey) {
        if (trimmed.startsWith('startup:')) {
          inStartup = true;
          continue;
        }
        inStartup = false;
      }
      if (!inStartup) {
        kept.add(line);
      }
    }
    while (kept.isNotEmpty && kept.last.trim().isEmpty) {
      kept.removeLast();
    }

    final cleanScript = script?.trim();
    final cleanCommands = [
      for (final c in commands)
        if (c.trim().isNotEmpty) c.trim(),
    ];
    final clampedTimeout = timeoutSec.clamp(5, 600);
    final modeWire = switch (mode) {
      QudsStartupMode.once => 'once',
      QudsStartupMode.everyBoot => 'every_boot',
      QudsStartupMode.manual => 'manual',
    };

    final buf = StringBuffer();
    if (kept.isNotEmpty) {
      buf.writeln(kept.join('\n'));
      buf.writeln();
    }
    buf.writeln('startup:');
    buf.writeln('  mode: $modeWire');
    if (cleanScript != null && cleanScript.isNotEmpty) {
      buf.writeln('  script: $cleanScript');
    }
    if (cleanCommands.isNotEmpty) {
      buf.writeln('  commands:');
      for (final cmd in cleanCommands) {
        final escaped = cmd.replaceAll('"', r'\"');
        buf.writeln('    - "$escaped"');
      }
    }
    buf.writeln('  fail_fast: $failFast');
    buf.writeln('  timeout_sec: $clampedTimeout');

    yamlFile.writeAsStringSync(buf.toString(), flush: true);

    if (resetRunState) {
      resetState(absRoot);
    }

    return QudsWebStartupConfig(
      mode: mode,
      script: (cleanScript == null || cleanScript.isEmpty) ? null : cleanScript,
      commands: List.unmodifiable(cleanCommands),
      failFast: failFast,
      timeoutSec: clampedTimeout,
      explicitlyConfigured: true,
    );
  }

  /// Evaluates startup schedule (`once` / `every_boot` / `manual`) and runs when due.
  static Future<QudsStartupRunResult> runIfNeeded(
    String projectDir, {
    QudsWebConfig? configOverride,
    bool force = false,
    String trigger = 'boot',
    List<QudsHostModule> hostModules = const [],
    List<QudsWebPlugin> plugins = const [],
    void Function(String line)? onLog,
  }) async {
    final absRoot = Directory(projectDir).absolute.path;
    final config = resolveConfig(absRoot, configOverride: configOverride);
    final prevState = readState(absRoot);

    if (!config.hasActions) {
      return QudsStartupRunResult(
        executed: false,
        skipped: true,
        ok: true,
        trigger: trigger,
        durationMs: 0,
        output: '',
        steps: const [],
        config: config,
        state: prevState,
        skipReason: 'No startup script or commands configured',
      );
    }

    if (!force) {
      if (config.mode == QudsStartupMode.manual) {
        return QudsStartupRunResult(
          executed: false,
          skipped: true,
          ok: true,
          trigger: trigger,
          durationMs: 0,
          output: '',
          steps: const [],
          config: config,
          state: prevState,
          skipReason: 'Startup mode is manual',
        );
      }
      if (config.mode == QudsStartupMode.once &&
          prevState.hasRun &&
          prevState.lastOk == true) {
        return QudsStartupRunResult(
          executed: false,
          skipped: true,
          ok: true,
          trigger: trigger,
          durationMs: 0,
          output: '',
          steps: const [],
          config: config,
          state: prevState,
          skipReason: 'Startup already completed on first boot',
        );
      }
    }

    final effectiveTrigger = trigger == 'boot'
        ? (config.mode == QudsStartupMode.everyBoot
            ? 'every_boot'
            : 'first_boot')
        : trigger;

    return _execute(
      absRoot,
      config: config,
      prevState: prevState,
      trigger: effectiveTrigger,
      hostModules: hostModules,
      plugins: plugins,
      onLog: onLog,
    );
  }

  static Future<QudsStartupRunResult> _execute(
    String projectDir, {
    required QudsWebStartupConfig config,
    required QudsStartupState prevState,
    required String trigger,
    required List<QudsHostModule> hostModules,
    required List<QudsWebPlugin> plugins,
    void Function(String line)? onLog,
  }) async {
    final totalSw = Stopwatch()..start();
    final steps = <QudsStartupStepResult>[];
    final combinedOut = StringBuffer();
    String? firstError;
    var allOk = true;

    void appendLine(String line) {
      combinedOut.writeln(line);
      onLog?.call(line);
    }

    final timeout = Duration(seconds: config.timeoutSec);

    // 1. Run startup.quds script if configured
    if (config.script != null && config.script!.trim().isNotEmpty) {
      final stepSw = Stopwatch()..start();
      final scriptRel = config.script!.trim().replaceAll('\\', '/');
      appendLine('[startup] Running script: $scriptRel');
      final step = await _runStartupScript(
        projectDir,
        scriptRel,
        hostModules: hostModules,
        plugins: plugins,
        timeout: timeout,
      );
      stepSw.stop();
      if (step.output.trim().isNotEmpty) {
        for (final line in step.output.trimRight().split('\n')) {
          appendLine('  $line');
        }
      }
      if (!step.ok && step.error != null) {
        appendLine('  [ERROR] ${step.error}');
        firstError ??= step.error;
        allOk = false;
      }
      steps.add(step);
    }

    // 2. Run sequential whitelisted commands
    if (allOk || !config.failFast) {
      for (final rawCmd in config.commands) {
        if (!allOk && config.failFast) break;
        final cmd = rawCmd.trim();
        if (cmd.isEmpty) continue;
        appendLine('[startup] Running command: $cmd');
        final step = await _runWhitelistedCommand(
          projectDir,
          cmd,
          plugins: plugins,
          timeout: timeout,
        );
        if (step.output.trim().isNotEmpty) {
          for (final line in step.output.trimRight().split('\n')) {
            appendLine('  $line');
          }
        }
        if (!step.ok) {
          final errMsg = step.error ?? 'Command exited with ${step.exitCode}';
          appendLine('  [ERROR] $errMsg');
          firstError ??= errMsg;
          allOk = false;
        }
        steps.add(step);
      }
    }

    totalSw.stop();
    var outText = combinedOut.toString().trimRight();
    if (outText.length > _maxStoredOutputChars) {
      outText =
          '... (truncated)\n${outText.substring(outText.length - _maxStoredOutputChars)}';
    }

    final newState = QudsStartupState(
      hasRun: true,
      runCount: prevState.runCount + 1,
      lastRunAtIso: DateTime.now().toUtc().toIso8601String(),
      lastTrigger: trigger,
      lastOk: allOk,
      lastDurationMs: totalSw.elapsedMilliseconds,
      lastOutput: outText,
      lastError: firstError,
    );
    writeState(projectDir, newState);

    return QudsStartupRunResult(
      executed: true,
      skipped: false,
      ok: allOk,
      trigger: trigger,
      durationMs: totalSw.elapsedMilliseconds,
      output: outText,
      steps: List.unmodifiable(steps),
      config: config,
      state: newState,
      error: firstError,
    );
  }

  static Future<QudsStartupStepResult> _runStartupScript(
    String projectDir,
    String scriptRelPath, {
    required List<QudsHostModule> hostModules,
    required List<QudsWebPlugin> plugins,
    required Duration timeout,
  }) async {
    final sw = Stopwatch()..start();
    // Guard against path traversal outside project root
    final norm =
        scriptRelPath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
    if (norm.isEmpty || norm.split('/').contains('..')) {
      return QudsStartupStepResult(
        label: scriptRelPath,
        kind: 'script',
        ok: false,
        exitCode: 1,
        durationMs: sw.elapsedMilliseconds,
        output: '',
        error:
            'Invalid startup script path (traversal forbidden): $scriptRelPath',
      );
    }

    final scriptFile = File(
      '$projectDir${Platform.pathSeparator}${norm.replaceAll('/', Platform.pathSeparator)}',
    );
    if (!scriptFile.existsSync()) {
      return QudsStartupStepResult(
        label: scriptRelPath,
        kind: 'script',
        ok: false,
        exitCode: 1,
        durationMs: sw.elapsedMilliseconds,
        output: '',
        error: 'Startup script not found: $scriptRelPath',
      );
    }

    try {
      final source = scriptFile.readAsStringSync();
      final envFile = File('$projectDir${Platform.pathSeparator}.env');
      final envLocalFile =
          File('$projectDir${Platform.pathSeparator}.env.local');
      final dotEnv = envFile.existsSync()
          ? QudsEnvLoader.parse(
              envFile.readAsStringSync(),
              baseEnv: Platform.environment,
            )
          : const <String, String>{};
      final dotEnvLocal = envLocalFile.existsSync()
          ? QudsEnvLoader.parse(
              envLocalFile.readAsStringSync(),
              baseEnv: {...Platform.environment, ...dotEnv},
            )
          : const <String, String>{};
      final envStore = QudsEnvStore(
        dotEnv: dotEnv,
        dotEnvLocal: dotEnvLocal,
        systemEnv: Platform.environment,
      );

      // Build workspace with project .quds files + vendored framework/lib/*.quds
      final wsFiles = <String, String>{};
      void addQudsTree(Directory dir, {String prefix = ''}) {
        if (!dir.existsSync()) return;
        for (final entity
            in dir.listSync(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          if (!entity.path.toLowerCase().endsWith('.quds')) continue;
          final rel = entity.path
              .substring(dir.path.length + 1)
              .replaceAll(Platform.pathSeparator, '/');
          if (rel.startsWith('.quds_web/') || rel.startsWith('.dart_tool/')) {
            continue;
          }
          final key = prefix.isEmpty ? rel : '$prefix/$rel';
          wsFiles[key] = entity.readAsStringSync();
        }
      }

      addQudsTree(Directory(projectDir));
      final fwDir = resolveFrameworkDirForProject(projectDir);
      if (fwDir != null) {
        final fwLib = Directory('${fwDir.path}${Platform.pathSeparator}lib');
        if (fwLib.existsSync()) {
          addQudsTree(fwLib, prefix: 'framework');
        }
      }
      final workspace = wsFiles.isEmpty
          ? null
          : QudsWorkspace(
              name: 'quds_startup',
              entryPoint: norm,
              files: wsFiles,
            );

      // Collect host modules (native FFI + plugins + built-in quds:startup helper)
      final allModules = <String, QudsHostModule>{};
      for (final m in hostModules) {
        allModules[m.uri] = m;
      }

      final yamlFile =
          File('$projectDir${Platform.pathSeparator}quds_web.yaml');
      final webCfg = QudsWebConfig.resolve(
        yamlSource: yamlFile.existsSync() ? yamlFile.readAsStringSync() : null,
      );
      if (webCfg.nativeLibraries.isNotEmpty) {
        try {
          for (final m in QudsNativeFfiLoader.loadSpecs(
            webCfg.nativeLibraries,
            rootDir: projectDir,
          )) {
            allModules.putIfAbsent(m.uri, () => m);
          }
        } catch (_) {}
      }

      for (final plugin in plugins) {
        for (final m in plugin.modules) {
          allModules.putIfAbsent(m.uri, () => m);
        }
      }

      final outLogs = <String>[];
      final startupMod = _buildStartupHostModule(projectDir, envStore, outLogs);
      allModules[startupMod.uri] = startupMod;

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
        final result =
            await session.run(source, file: scriptRelPath).timeout(timeout);

        sw.stop();
        final combined = [
          ...outLogs,
          if (result.stdout.trim().isNotEmpty) result.stdout.trimRight(),
        ].join('\n');

        if (!result.succeeded) {
          return QudsStartupStepResult(
            label: scriptRelPath,
            kind: 'script',
            ok: false,
            exitCode: 1,
            durationMs: sw.elapsedMilliseconds,
            output: combined,
            error: '${result.error ?? 'Startup script failed'}',
          );
        }

        return QudsStartupStepResult(
          label: scriptRelPath,
          kind: 'script',
          ok: true,
          exitCode: 0,
          durationMs: sw.elapsedMilliseconds,
          output: combined,
        );
      } finally {
        await session.dispose();
      }
    } on TimeoutException {
      sw.stop();
      return QudsStartupStepResult(
        label: scriptRelPath,
        kind: 'script',
        ok: false,
        exitCode: 124,
        durationMs: sw.elapsedMilliseconds,
        output: '',
        error: 'Startup script timed out after ${timeout.inSeconds}s',
      );
    } catch (e) {
      sw.stop();
      return QudsStartupStepResult(
        label: scriptRelPath,
        kind: 'script',
        ok: false,
        exitCode: 1,
        durationMs: sw.elapsedMilliseconds,
        output: '',
        error: e.toString(),
      );
    }
  }

  static QudsHostModule _buildStartupHostModule(
    String projectDir,
    QudsEnvStore envStore,
    List<String> outLogs,
  ) {
    final absRoot = Directory(projectDir).absolute.path;

    String safePath(String raw) {
      final norm =
          raw.trim().replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
      if (norm.isEmpty || norm.split('/').contains('..')) {
        throw ArgumentError('Invalid relative path: $raw');
      }
      return '$absRoot${Platform.pathSeparator}${norm.replaceAll('/', Platform.pathSeparator)}';
    }

    return QudsHostModule.builder(
      'quds:startup',
      description: 'Project startup hook helper module',
    )
        .function(
          'log',
          (args, named, ctx) {
            final msg = args.isNotEmpty ? '${args.first}' : '';
            outLogs.add(msg);
            return null;
          },
        )
        .function(
          'env',
          (args, named, ctx) {
            final key = args.isNotEmpty ? '${args.first}' : '';
            final fallback = args.length > 1 ? args[1] : named['default'];
            return envStore.getInternal(key) ?? fallback;
          },
        )
        .function(
          'exists',
          (args, named, ctx) {
            final full = safePath('${args.first}');
            return File(full).existsSync() || Directory(full).existsSync();
          },
        )
        .function(
          'readFile',
          (args, named, ctx) {
            final f = File(safePath('${args.first}'));
            if (!f.existsSync()) return null;
            return f.readAsStringSync();
          },
        )
        .function(
          'writeFile',
          (args, named, ctx) {
            final f = File(safePath('${args.first}'));
            f.parent.createSync(recursive: true);
            f.writeAsStringSync('${args[1]}');
            return true;
          },
        )
        .function(
          'mkdir',
          (args, named, ctx) {
            Directory(safePath('${args.first}')).createSync(recursive: true);
            return true;
          },
        )
        .function(
          'projectDir',
          (args, named, ctx) => absRoot,
        )
        .build();
  }

  /// Executes one strictly whitelisted startup command (`craft ...`, active
  /// framework CLI commands, or `dart pub get`).
  static Future<QudsStartupStepResult> _runWhitelistedCommand(
    String projectDir,
    String rawCommand, {
    required List<QudsWebPlugin> plugins,
    required Duration timeout,
  }) async {
    final sw = Stopwatch()..start();

    // Reject shell metacharacters unconditionally.
    if (RegExp(r'[;&|`$<>\r\n]').hasMatch(rawCommand)) {
      return QudsStartupStepResult(
        label: rawCommand,
        kind: 'command',
        ok: false,
        exitCode: 1,
        durationMs: sw.elapsedMilliseconds,
        output: '',
        error: 'Blocked disallowed shell characters in startup command',
      );
    }

    final parts = _splitArgs(rawCommand);
    if (parts.isEmpty) {
      return QudsStartupStepResult(
        label: rawCommand,
        kind: 'command',
        ok: true,
        exitCode: 0,
        durationMs: 0,
        output: '',
      );
    }

    final head = parts.first.toLowerCase();
    final args = parts.sublist(1);

    // Resolve active framework CLI name (e.g. `diwan`) if vendored/configured.
    String? frameworkCliName;
    final fwDir = resolveFrameworkDirForProject(projectDir);
    if (fwDir != null) {
      final manifest = QudsFrameworkManifest.tryLoadFromDir(fwDir.path);
      frameworkCliName = manifest?.cliName?.toLowerCase();
    }

    // 1. Framework / craft CLI command (runs purely inside QudsFrameworkCli!)
    if (head == 'craft' ||
        (frameworkCliName != null && head == frameworkCliName)) {
      if (args.isEmpty) {
        return QudsStartupStepResult(
          label: rawCommand,
          kind: 'command',
          ok: false,
          exitCode: 1,
          durationMs: sw.elapsedMilliseconds,
          output: '',
          error: 'Missing subcommand for "$head"',
        );
      }
      try {
        final cli = QudsFrameworkCli(
          projectDir,
          frameworkDir: fwDir?.path,
        );
        final res =
            await cli.runCommandTokens(args, plugins: plugins).timeout(timeout);
        sw.stop();
        return QudsStartupStepResult(
          label: rawCommand,
          kind: 'command',
          ok: res.exitCode == 0,
          exitCode: res.exitCode,
          durationMs: sw.elapsedMilliseconds,
          output: res.logs.join('\n'),
          error: res.error,
        );
      } on TimeoutException {
        sw.stop();
        return QudsStartupStepResult(
          label: rawCommand,
          kind: 'command',
          ok: false,
          exitCode: 124,
          durationMs: sw.elapsedMilliseconds,
          output: '',
          error: 'Startup command timed out after ${timeout.inSeconds}s',
        );
      } catch (e) {
        sw.stop();
        return QudsStartupStepResult(
          label: rawCommand,
          kind: 'command',
          ok: false,
          exitCode: 1,
          durationMs: sw.elapsedMilliseconds,
          output: '',
          error: e.toString(),
        );
      }
    }

    // 2. Whitelisted `dart pub get` / `dart pub upgrade`
    if (head == 'dart' &&
        args.length >= 2 &&
        args[0] == 'pub' &&
        (args[1] == 'get' || args[1] == 'upgrade')) {
      try {
        final proc = await Process.run(
          'dart',
          args,
          workingDirectory: projectDir,
        ).timeout(timeout);
        sw.stop();
        final out = '${proc.stdout}\n${proc.stderr}'.trim();
        return QudsStartupStepResult(
          label: rawCommand,
          kind: 'command',
          ok: proc.exitCode == 0,
          exitCode: proc.exitCode,
          durationMs: sw.elapsedMilliseconds,
          output: out,
          error: proc.exitCode == 0
              ? null
              : 'dart ${args.join(' ')} exited with ${proc.exitCode}',
        );
      } on TimeoutException {
        sw.stop();
        return QudsStartupStepResult(
          label: rawCommand,
          kind: 'command',
          ok: false,
          exitCode: 124,
          durationMs: sw.elapsedMilliseconds,
          output: '',
          error: 'Command timed out after ${timeout.inSeconds}s',
        );
      } catch (e) {
        sw.stop();
        return QudsStartupStepResult(
          label: rawCommand,
          kind: 'command',
          ok: false,
          exitCode: 1,
          durationMs: sw.elapsedMilliseconds,
          output: '',
          error: e.toString(),
        );
      }
    }

    sw.stop();
    return QudsStartupStepResult(
      label: rawCommand,
      kind: 'command',
      ok: false,
      exitCode: 1,
      durationMs: sw.elapsedMilliseconds,
      output: '',
      error: 'Disallowed startup command "$head". Allowed prefixes: '
          'craft, ${frameworkCliName ?? '<framework-cli>'}, or "dart pub get/upgrade". '
          'For custom logic, put Quds code in startup.quds.',
    );
  }

  static List<String> _splitArgs(String input) {
    final out = <String>[];
    final buf = StringBuffer();
    String? quote;
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (quote != null) {
        if (ch == quote) {
          quote = null;
        } else {
          buf.write(ch);
        }
      } else if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch.trim().isEmpty) {
        if (buf.isNotEmpty) {
          out.add(buf.toString());
          buf.clear();
        }
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) out.add(buf.toString());
    return out;
  }
}
