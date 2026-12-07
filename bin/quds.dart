import 'package:quds/src/toolchain_update.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:yaml_edit/yaml_edit.dart';

import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:quds/quds.dart';
import 'package:quds/web_server.dart';
import 'package:quds/src/flutter_project.dart';
import 'package:quds/src/flutter_live.dart';
import 'package:quds/src/flutter_debug_live.dart';
import 'package:quds/src/libraries.dart'
    show libraryTarget, resolveLibraryPath, packageUsesFlutter, packageFileInfo;
import 'package:quds/src/walk.dart';
import 'package:quds/src/sdk.dart';
import 'package:quds/src/cli_ui.dart';
import 'package:quds/src/compile_bundle_writer.dart';
import 'package:quds/src/coverage_lcov.dart';
import 'package:quds/src/doc_html_site.dart';
import 'package:quds/src/linter.dart';
import 'package:quds/src/linter_fixer.dart';
import 'package:quds/src/package_lockfile.dart';
import 'package:quds/src/parallel_package_builder.dart';
import 'package:quds/src/rich_diagnostic_formatter.dart';
import 'package:quds/src/security_auditor.dart';
import 'package:quds/src/toolchain.dart';

Future<void> main(List<String> rawArguments) async {
  final parsed = extractGlobalCliFlags(rawArguments);
  CliUi.current = CliUi.detect(verbose: parsed.verbose, quiet: parsed.quiet);
  final arguments = parsed.arguments;
  if (arguments.isEmpty) {
    _usage();
    return;
  }
  final first = arguments.first;
  if (first == '--version' || first == '-v' || first == 'version') {
    await _version(arguments);
    return;
  }
  if (first.endsWith('.quds') && !first.startsWith('-')) {
    await _run(['run', ...arguments]);
    return;
  }
  const qudsHelpCommands = {
    'build',
    'compile',
    'analyze',
    'lint',
    'test',
    'format',
    'fix',
    'create',
    'doc',
    'migrate',
    'benchmark',
    'doctor',
    'install',
    'update',
    'lsp',
    'debug',
  };
  if (qudsHelpCommands.contains(first) &&
      first != 'compile' &&
      _hasHelpFlag(arguments.skip(1))) {
    _help(['help', first]);
    return;
  }
  switch (first) {
    case 'build':
      if (arguments.length > 1 &&
          const {
            'apk',
            'appbundle',
            'web',
            'linux',
            'windows',
            'macos',
            'ios',
            'ipa',
            'bundle'
          }.contains(arguments[1])) {
        await _run(['run', ...arguments.skip(2)], buildTarget: arguments[1]);
      } else {
        await _build(arguments);
      }
      await _maybeNotifyCachedUpdate();
    case 'compile':
      await _compile(arguments);
    case 'run':
      if (arguments.length >= 2 &&
          arguments[1].toLowerCase().endsWith('.qapp')) {
        await _appCommand(['run', ...arguments.skip(1)]);
      } else {
        await _run(arguments);
      }
      await _maybeNotifyCachedUpdate();
    case 'analyze':
      await _analyze(arguments);
      await _maybeNotifyCachedUpdate();
    case 'lint':
      _lint(arguments);
    case 'audit':
      _audit(arguments);
    case 'lock':
      _lock(arguments);
    case 'test':
      await _test(arguments);
      await _maybeNotifyCachedUpdate();
    case 'format':
      await _format(arguments);
    case 'fix':
      _fix(arguments);
    case 'create':
      await _create(arguments);
      await _maybeNotifyCachedUpdate();
    case 'doc-preview':
      await _docPreviewService();
    case 'flutter':
      await _flutterCommand(arguments.skip(1).toList());
    case 'dart':
      await _dartCommand(arguments.skip(1).toList());
    case 'devtools':
      await _devtools(arguments.skip(1).toList());
    case 'info':
      await _info(arguments.skip(1).toList());
    case 'pub':
      await _pubCommand(arguments.skip(1).toList());
    case 'add':
    case 'remove':
    case 'get':
    case 'upgrade':
    case 'outdated':
    case 'deps':
    case 'publish':
      await _pub(first, arguments);
    case 'doc':
      await _doc(arguments);
    case 'migrate':
      await _migrate(arguments);
    case 'benchmark':
      await _benchmark(arguments);
    case 'help':
    case '--help':
    case '-h':
      _help(arguments);
    case 'doctor':
      await _doctor(arguments);
    case 'install':
      await _install(arguments);
    case 'update':
      await _update(arguments);
    case 'lsp':
      final session = LspSession()..background = true;
      _serve(session);
    case 'debug':
      await _debug(arguments);
    case 'eval':
      await _eval(arguments.skip(1).toList());
    case 'repl':
      await _repl(arguments.skip(1).toList());
    case 'serve':
      await _webServe(arguments.skip(1).toList());
    case 'ps':
      await _webPs();
    case 'stop':
      await _webStop(arguments.skip(1).toList());
    case 'web':
      await _webCommand(arguments.skip(1).toList());
    case 'craft':
      await _craftCommand(arguments.skip(1).toList());
    case 'keygen':
      await _keygenCommand(arguments.skip(1).toList());
    case 'compile-qbc':
      await _compileQbcCommand(arguments.skip(1).toList());
    case 'verify-qbc':
      await _verifyQbcCommand(arguments.skip(1).toList());
    case 'run-qbc':
      await _runQbcCommand(arguments.skip(1).toList());
    case 'push':
      await _pushCommand(arguments.skip(1).toList());
    case 'worker':
      await _workerCommand(arguments.skip(1).toList());
    case 'plugin':
      await _pluginCommand(arguments.skip(1).toList());
    case 'app':
      await _appCommand(arguments.skip(1).toList());
    default:
      _usage();
  }
}

bool _hasHelpFlag(Iterable<String> args) {
  for (final arg in args) {
    if (arg == '--') return false;
    if (arg == '-h' || arg == '--help') return true;
  }
  return false;
}

Future<void> _version(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln('Usage: quds --version');
    exitCode = 64;
    return;
  }
  final root = await _compilerRoot();
  var version = root == null ? '' : _pubspecVersion(root);
  if (version.isEmpty) {
    version = const String.fromEnvironment('quds.version');
  }
  final dartVersion = Platform.version.split(' ').first;
  stdout.writeln(version.isEmpty
      ? 'Quds CLI (Dart $dartVersion)'
      : 'Quds CLI $version (Dart $dartVersion)');
  if (version.isNotEmpty) {
    await _maybeNotifyUpdate(version, allowNetwork: true);
  }
}

Future<void> _dartCommand(List<String> arguments) async {
  if (arguments.isEmpty) {
    stderr.writeln('Usage: quds dart <arguments>');
    exitCode = 64;
    return;
  }
  final child = await Process.start(_dartExecutable(), arguments,
      mode: ProcessStartMode.inheritStdio);
  exitCode = await child.exitCode;
}

Future<void> _devtools(List<String> arguments) async {
  final child = await Process.start(
      _dartExecutable(), ['devtools', ...arguments],
      mode: ProcessStartMode.inheritStdio);
  exitCode = await child.exitCode;
}

Future<void> _info(List<String> arguments) async {
  final root = await _compilerRoot();
  final version = root == null ? '' : _pubspecVersion(root);
  if (version.isNotEmpty && !_hasHelpFlag(arguments)) {
    stdout.writeln('Quds CLI $version');
  }
  final child = await Process.start(_dartExecutable(), ['info', ...arguments],
      mode: ProcessStartMode.inheritStdio);
  exitCode = await child.exitCode;
}

/// Prints process output with generated `.dart` frames rewritten to `.quds`.
void _writeQuds(
    Object? outText, Object? errText, String? sourceMap, String generatedName) {
  stdout.write(_atQuds(outText, sourceMap, generatedName));
  stderr.write(_atQuds(errText, sourceMap, generatedName));
}

String _atQuds(Object? text, String? sourceMap, String generatedName,
    {String? qudsSource}) {
  final value = text is String ? text : '';
  if (sourceMap == null || value.isEmpty) return value;
  final decoded = jsonDecode(sourceMap);
  if (decoded is! Map) return value;
  final data = Map<String, Object?>.from(decoded);
  data['file'] = generatedName;
  final mapped = mapStack(value, jsonEncode(data));
  if (qudsSource == null) return mapped;
  return preferQudsSnippet(mapped, qudsSource);
}

void _usage() {
  stderr.writeln('Usage: quds <command> [options] [arguments]');
  stderr.writeln(
      'Global options: -V/--verbose (details), -q/--quiet, -v/--version, -h/--help');
  stderr.writeln('Run `quds help` for the full command list.');
  exitCode = 64;
}

void _help(List<String> arguments) {
  if ((arguments.first == 'help' && arguments.length > 2) ||
      (arguments.first != 'help' && arguments.length != 1)) {
    stderr.writeln('Usage: quds help [command]');
    exitCode = 64;
    return;
  }
  final topic =
      arguments.first == 'help' && arguments.length == 2 ? arguments[1] : null;
  final text = _helpText(topic);
  if (text == null) {
    stderr.writeln('Unknown command: $topic');
    stderr.writeln('Run `quds help` for the command list.');
    exitCode = 64;
    return;
  }
  stdout.write(text);
}

String? _helpText(String? topic) {
  const entries = <String, String>{
    'run': 'quds run [vm-options] [input.quds] [arguments] [-e <code>] [-d device] [--debug|--profile|--release] [flutter arguments]\n'
        '    Run a Quds program (or evaluate a snippet with -e/--eval). Supports Dart VM options (--enable-asserts, -D/--define, --observe, --verbosity) and Flutter hot reload.\n',
    'build': 'quds build [--watch] <input.quds>\n'
        '    Compile to Dart under .dart_tool/quds/out/ (defaults to lib/main.quds or main.quds). --watch rebuilds when a source changes.\n'
        'quds build --package [dir]\n'
        '    Compile all lib/**/*.quds files to lib/**/*.dart beside sources for Quds and Dart/Flutter publishing.\n'
        'quds build <apk|appbundle|web|linux|windows|macos|ios|ipa|bundle> [Quds target and Flutter options]\n'
        '    Build a Flutter application from lib/main.quds or an explicit .quds target.\n',
    'compile': 'quds compile <exe|aot-snapshot|jit-snapshot|kernel|js|wasm> [options] <input.quds>\n'
        '    Compile a Quds program to a native binary, snapshot, JavaScript, or WebAssembly via Dart.\n'
        '    Forwards Dart compile options (-o/--output, -D/--define, -O0..-O4, --target-os, --target-arch, etc.).\n',
    'test': 'quds test [file.quds|dir ...] [-n/--name <regex>] [-N/--plain-name <text>] [--fail-fast] [--[no-]enable-asserts] [-r/--reporter <compact|expanded>]\n'
        '    Run Quds test declarations (defaults to test/ when no target is given).\n',
    'benchmark':
        'quds benchmark <input.quds> [--baseline <microseconds>] [--measure] [--warmup <count>] [--repeat <count>]\n'
            '    Check debug/release output; --measure separates Quds compilation, Dart AOT compilation and AOT process execution including startup.\n',
    'analyze':
        'quds analyze [--fatal-infos] [--[no-]fatal-warnings] [file.quds|dir ...]\n'
            '    Compile and run dart analyze on Quds file(s) or directory (defaults to the current directory).\n',
    'format':
        'quds format [file.quds|dir ...] [--check|--set-exit-if-changed] [-o/--output <write|show|none>] [--stdout] [--indent N] [-l/--width/--line-length N] [--no-single-line-if]\n'
            '    Format Quds source files in place (defaults to the current directory).\n',
    'fix': 'quds fix [--dry-run|-n|--apply] [file.quds|dir ...]\n'
        '    Preview (--dry-run, default) or apply (--apply) safe automated fixes (missing shadow/var/(), unused use imports).\n',
    'doc': 'quds doc [-o/--output <path>] <input.quds|dir>\n'
        '    Print /// documentation (or write HTML with -o <out.html|dir>).\n'
        'quds doc test <input.quds>\n'
        '    Check documentation examples.\n'
        'quds doc html <input.quds> <output.html>\n'
        '    Write the documentation as HTML.\n',
    'create': 'quds create --f <name>\n'
        '    Create a Flutter app whose program is lib/main.quds (aliases: -f, --flutter, -t flutter).\n'
        'quds create . [--platforms=linux,android,web] [flutter create arguments]\n'
        '    Add Flutter platform support in the current project, preserving Quds sources.\n'
        'quds create [-t/--template <console|cli|package|flutter>] [--force] [--[no-]pub] <name>\n'
        '    Create a new Quds project or publishable Quds package.\n',
    'migrate': 'quds migrate [project-dir] [--check|--dry-run] [--yes|-y] [--keep-dart]\n'
        '    Inspect a Dart or Flutter project for Quds compatibility, back up lib/ under .quds_backup/, ask confirmation, and migrate lib/**/*.dart to .quds.\n'
        'quds migrate <quds.yaml>\n'
        '    Write language: 1.2 to a quds.yaml file. A file pinned to another version is left unchanged.\n',
    'pub':
        'quds pub [arguments]\n    Forward all pub commands (add, remove, get, upgrade, outdated, deps, publish, ...) to Dart, or Flutter in a Flutter project.\n',
    'get':
        'quds get\n    Forward to native pub get (Flutter in Flutter projects).\n',
    'add':
        'quds add <package>[:^x.y.z]\n    Forward to native pub add (Flutter in Flutter projects). Supports version constraints like `quds add http:^1.2.0`.\n',
    'remove':
        'quds remove <package>\n    Forward to native pub remove (Flutter in Flutter projects).\n',
    'upgrade': 'quds upgrade [arguments]\n    Forward to native pub upgrade.\n',
    'outdated':
        'quds outdated [arguments]\n    Forward to native pub outdated.\n',
    'deps': 'quds deps [arguments]\n    Forward to native pub deps.\n',
    'publish': 'quds publish [arguments]\n    Forward to native pub publish.\n',
    'doctor': 'quds doctor\n'
        '    Check Dart, the quds command, Flutter, and the editors on this machine.\n',
    'install': 'quds install [--no-update]\n'
        '    Update a Git checkout (or use the active pub.dev install), activate Quds, and install VS Code / editor support.\n'
        '    --no-update skips the repository update and installs the current files.\n',
    'update': 'quds update [--check] [--no-editors] [--pre]\n'
        '    Check pub.dev (or a Git checkout) and upgrade Quds CLI and editor extensions to the latest version.\n'
        '    --check checks for a newer release without installing.\n'
        '    --no-editors skips refreshing VS Code / JetBrains / Claude extensions.\n'
        '    --pre includes prerelease versions even when on a stable release.\n',
    'web': 'quds web <serve|restart|ps|list|stop|logs|bump-cache|panel|add|remove|craft> [options]\n'
        '    Manage Quds Web servers, hardened control panel, plugins, and framework generators (shorthand: `qweb <subcommand>`).\n'
        '    Top-level aliases `quds serve`, `quds ps`, `quds stop`, and `quds craft` remain available.\n',
    'info': 'quds info [arguments]\n'
        '    Show Quds and Dart diagnostic tooling information.\n',
    'lsp': 'quds lsp\n'
        '    Serve the language protocol on standard input and output.\n',
    'debug': 'quds debug <input.quds>\n'
        '    Proxy the debug adapter. A Flutter package uses flutter debug-adapter.\n',
    'devtools': 'quds devtools [arguments]\n'
        '    Launch Dart DevTools.\n',
    'dart': 'quds dart <arguments>\n'
        '    Forward any Dart CLI command with its normal arguments.\n',
    'flutter': 'quds flutter <arguments>\n'
        '    Forward Flutter commands, including clean, with their normal arguments.\n',
    'help': 'quds help [command]\n'
        '    Show every command, or detailed usage for one command.\n',
    'version': 'quds --version\n'
        '    Print the Quds CLI and Dart SDK versions.\n',
  };

  bool useColor;
  try {
    useColor = stdout.hasTerminal &&
        stdout.supportsAnsiEscapes &&
        !Platform.environment.containsKey('NO_COLOR');
  } catch (_) {
    useColor = false;
  }
  String heading(String text) => useColor ? '\x1b[1;36m$text\x1b[0m' : text;
  String strong(String text) => useColor ? '\x1b[1m$text\x1b[0m' : text;
  String muted(String text) => useColor ? '\x1b[2m$text\x1b[0m' : text;

  if (topic != null) {
    final entry = entries[topic];
    if (entry == null) return null;
    final buffer = StringBuffer();
    buffer.writeln(heading('Quds — $topic'));
    buffer.writeln();
    buffer.writeln(entry.trimRight());
    buffer.writeln();
    buffer.writeln(muted(
        'Global options: -V/--verbose (or -v after command) for detailed steps, -q/--quiet to hide live progress.'));
    return buffer.toString();
  }

  const sections = <(String, List<String>)>[
    ('Build & Run', ['run', 'build', 'compile', 'test', 'benchmark']),
    ('Web Engine (shorthand: qweb)', ['web']),
    ('Code Quality & Docs', ['analyze', 'format', 'fix', 'doc']),
    (
      'Projects & Packages',
      [
        'create',
        'migrate',
        'pub',
        'get',
        'add',
        'remove',
        'upgrade',
        'outdated',
        'deps',
        'publish',
      ]
    ),
    (
      'Toolchain & Editors',
      [
        'doctor',
        'install',
        'update',
        'info',
        'lsp',
        'debug',
        'devtools',
        'dart',
        'flutter',
        'help',
        'version',
      ]
    ),
  ];

  final buffer = StringBuffer();
  buffer
      .writeln(strong('Quds CLI — General-purpose language compiling to Dart'));
  buffer.writeln('Usage: quds <command> [options] [arguments]');
  buffer.writeln();
  buffer.writeln(heading('Global Options'));
  buffer.writeln(
      '  -V, --verbose        Show detailed step-by-step progress and timings (or -v after a command).');
  buffer.writeln(
      '  -q, --quiet          Hide live progress indicators on interactive terminals.');
  buffer.writeln(
      '  -v, --version        Print the Quds CLI and Dart SDK versions.');
  buffer.writeln(
      '  -h, --help           Show this help, or `quds <command> --help` for one command.');
  buffer.writeln();
  for (final (title, commands) in sections) {
    buffer.writeln(heading(title));
    for (final name in commands) {
      final entry = entries[name]!;
      for (final line in entry.trimRight().split('\n')) {
        buffer.writeln('  $line');
      }
    }
    buffer.writeln();
  }
  return buffer.toString();
}

void _reportCompilerError(CompilerException error, {String? source}) {
  String? resolved = source;
  if (resolved == null &&
      error.span.file.isNotEmpty &&
      error.span.file != '<input>') {
    final file = File(error.span.file);
    if (file.existsSync()) {
      try {
        resolved = file.readAsStringSync();
      } catch (_) {}
    }
  }
  if (resolved != null) {
    final diag = QudsRichDiagnostic.fromCompilerException(error);
    stderr.write(
      renderRustStyleDiagnostic(
        diag,
        resolved,
        color: stderr.supportsAnsiEscapes,
      ),
    );
    return;
  }
  stderr.writeln(formatRichDiagnostic(error, source: source));
}

void _fix(List<String> arguments) {
  var apply = false;
  var dryRun = false;
  final targets = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--apply') {
      apply = true;
    } else if (arg == '--dry-run' || arg == '-n') {
      dryRun = true;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for quds fix: $arg');
      stderr.writeln(
          'Usage: quds fix [--dry-run|-n|--apply] [file.quds|dir ...]');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  if (apply && dryRun) {
    stderr.writeln('Cannot combine --dry-run and --apply.');
    exitCode = 64;
    return;
  }
  final effectiveTargets = targets.isEmpty ? const ['.'] : targets;
  final files = <File>[];
  void collectDir(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.') || name == 'build' || name == 'quds_gen') {
        continue;
      }
      if (entity is Directory) {
        collectDir(entity);
      } else if (entity is File && name.endsWith('.quds')) {
        files.add(entity);
      }
    }
  }

  for (final target in effectiveTargets) {
    final dir = Directory(target);
    final file = File(target);
    if (dir.existsSync()) {
      collectDir(dir);
    } else if (file.existsSync()) {
      files.add(file);
    } else {
      stderr.writeln('Path not found: $target');
      exitCode = 64;
      return;
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    stdout.writeln('No .quds files found.');
    return;
  }

  final ui = CliUi.current;
  final watch = Stopwatch()..start();
  var totalFixes = 0;
  var changedFiles = 0;
  for (var i = 0; i < files.length; i++) {
    final file = files[i];
    ui.step(i + 1, files.length, 'Checking ${file.path}');
    final source = file.readAsStringSync();
    final result = fixQudsSource(source, file: file.path);
    if (!result.changed) continue;
    ui.clearProgress();
    changedFiles++;
    totalFixes += result.fixes.length;
    for (final fix in result.fixes) {
      stdout.writeln(
          '${file.path}:${fix.line}: [${fix.code}] ${fix.description}');
    }
    if (apply) {
      file.writeAsStringSync(result.source);
    }
  }
  ui.clearProgress();

  if (totalFixes == 0) {
    stdout.writeln('Nothing to fix!');
  } else if (apply) {
    stdout.writeln(
        'Applied $totalFixes fix${totalFixes == 1 ? '' : 'es'} in $changedFiles file${changedFiles == 1 ? '' : 's'}.');
  } else {
    stdout.writeln(
        '$totalFixes proposed fix${totalFixes == 1 ? '' : 'es'} in $changedFiles file${changedFiles == 1 ? '' : 's'}. Run with --apply to write changes.');
  }
  ui.detail(
      'Checked ${files.length} file(s) in ${ui.formatDuration(watch.elapsed)}.');
}

Future<void> _doctor(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln('Usage: quds doctor');
    exitCode = 64;
    return;
  }
  final ui = CliUi.current;
  final watch = Stopwatch()..start();
  final root = await _compilerRoot();
  final version = root == null ? '' : _pubspecVersion(root);
  stdout.writeln(ui.bold(version.isEmpty ? 'Quds CLI' : 'Quds CLI $version'));
  final lines = <String>[
    ui.phase('Checking Dart SDK', _dartCheck),
  ];
  final quds = commandOnPath('quds');
  if (quds == null) {
    lines.add(
        '[note] quds is not on PATH. Add ${pubBin(homeDirectory())} to PATH.');
  } else {
    lines.add('[ok] quds ($quds)');
  }
  final qweb = commandOnPath('qweb');
  if (qweb != null) {
    lines.add('[ok] qweb ($qweb)');
  }
  final flutter = commandOnPath('flutter');
  lines.add(flutter == null
      ? '[note] Flutter was not found. Flutter apps need Flutter.'
      : await ui.spin('Checking Flutter SDK', () => _flutterLine(flutter)));
  lines.addAll(ui.phase('Checking installed editors', editorReport));
  if (version.isNotEmpty) {
    final update = await checkForQudsUpdate(
      currentVersion: version,
      useCache: true,
      allowNetwork: true,
    );
    if (update != null && update.hasUpdate) {
      lines.add(
        '[note] Update available: ${update.currentVersion} -> ${update.latestVersion}. Run `quds update` to upgrade.',
      );
    }
  }
  for (final line in lines) {
    stdout.writeln(ui.formatStatusLine(line));
  }
  ui.detail('Doctor completed in ${ui.formatDuration(watch.elapsed)}.');
  if (lines.any((line) => line.startsWith('[missing]'))) exitCode = 1;
}

/// Package config of this `quds` tool, so generated tests can import matcher.
String? _packageConfigPath() {
  var directory = File.fromUri(Platform.script).parent;
  for (var hop = 0; hop < 8; hop++) {
    final candidate = File(
        '${directory.path}${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}package_config.json');
    if (candidate.existsSync()) return candidate.path;
    final parent = directory.parent;
    if (parent.path == directory.path) break;
    directory = parent;
  }
  return null;
}

List<String> _withPackages(List<String> args, {File? input}) {
  var config = _packageConfigPath();
  if (input != null) {
    final root = _packageRoot(input.absolute.parent);
    final project = File('${root.path}/.dart_tool/package_config.json');
    if (project.existsSync() && project.path != config) {
      // The program's pub resolution wins. Matcher and other tool helpers are
      // available to temporary Quds test drivers without replacing app packages.
      final packages = <String, Map<String, dynamic>>{};
      for (final file in [if (config != null) File(config), project]) {
        final decoded = jsonDecode(file.readAsStringSync()) as Map;
        for (final raw in decoded['packages'] as List) {
          final entry = Map<String, dynamic>.from(raw as Map);
          entry['rootUri'] =
              file.uri.resolve(entry['rootUri'] as String).toString();
          packages[entry['name'] as String] = entry;
        }
      }
      final output = File('${root.path}/.dart_tool/quds/package_config.json');
      final names = packages.keys.toList()..sort();
      final text = jsonEncode({
        'configVersion': 2,
        'packages': [for (final name in names) packages[name]]
      });
      output.parent.createSync(recursive: true);
      if (!output.existsSync() || output.readAsStringSync() != text) {
        output.writeAsStringSync(text);
      }
      config = output.path;
    }
  }
  if (config == null) return args;
  return ['--packages=$config', ...args];
}

/// The Dart VM. An AOT `quds` binary is not itself the VM.
String _dartExecutable() {
  final resolved = Platform.resolvedExecutable;
  final base = resolved.split(Platform.pathSeparator).last.toLowerCase();
  if (base == 'dart' || base == 'dart.exe') return resolved;
  final found = commandOnPath('dart');
  if (found != null) return found;
  final home = Platform.environment['HOME'];
  final root = Platform.environment['FLUTTER_ROOT'];
  final candidates = [
    if (root != null && root.isNotEmpty) '$root/bin/dart',
    if (home != null && home.isNotEmpty) '$home/development/flutter/bin/dart',
    if (home != null && home.isNotEmpty) '$home/flutter/bin/dart',
    '/usr/lib/dart/bin/dart',
    '/usr/bin/dart',
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) return path;
  }
  return resolved;
}

String _dartCheck() {
  final executable = _dartExecutable();
  try {
    final reported = Process.runSync(executable, ['--version']);
    final raw = '${reported.stdout}${reported.stderr}';
    final match = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(raw);
    if (match == null) {
      return '[missing] Dart version was not recognized ($executable).';
    }
    final major = int.parse(match.group(1)!);
    final minor = int.parse(match.group(2)!);
    final patch = int.parse(match.group(3)!);
    final supported = major == 3 && (minor > 3 || (minor == 3 && patch >= 0));
    if (!supported) {
      return '[missing] Dart ${match.group(0)} is outside >=3.3.0 <4.0.0.';
    }
    return '[ok] Dart ${match.group(0)} ($executable)';
  } on ProcessException catch (error) {
    return '[missing] Dart did not run: ${error.message}';
  }
}

Future<String> _flutterLine(String executable) async {
  try {
    final result = await Process.run(executable, ['--version']);
    final text = '${result.stdout}'.trim();
    final line = (text.isEmpty ? '${result.stderr}' : text).trim();
    final first = line.split('\n').first.trim();
    if (result.exitCode != 0 || first.isEmpty) {
      return '[note] Flutter at $executable did not report a version.';
    }
    return '[ok] $first ($executable)';
  } on ProcessException catch (error) {
    return '[note] Flutter at $executable did not run: ${error.message}';
  }
}

Future<void> _install(List<String> arguments) async {
  if (arguments.length > 2 ||
      arguments.length == 2 && arguments[1] != '--no-update') {
    stderr.writeln('Usage: quds install [--no-update]');
    exitCode = 64;
    return;
  }
  final root = await _compilerRoot();
  if (root == null) {
    stderr.writeln('The quds package root was not found.');
    exitCode = 1;
    return;
  }
  if (!arguments.contains('--no-update') && !isHostedPubCachePackage(root)) {
    if (!await updateCompilerCheckout(root, report: stderr.writeln)) {
      exitCode = 1;
      return;
    }
    // Start the updated source, including its extension manifest/file list.
    final dart = _dartExecutable();
    final child = await Process.start(
        dart, ['run', 'bin/quds.dart', 'install', '--no-update'],
        workingDirectory: root.path, mode: ProcessStartMode.inheritStdio);
    exitCode = await child.exitCode;
    return;
  }
  final source = Directory(
      '${root.path}${Platform.pathSeparator}editors${Platform.pathSeparator}vscode');
  for (final name in _extensionFiles) {
    if (!_extensionFile(source, name).existsSync()) {
      stderr.writeln('The editor extension is missing ${name}.');
      exitCode = 1;
      return;
    }
  }
  final package =
      jsonDecode(_extensionFile(source, 'package.json').readAsStringSync());
  if (package is! Map) {
    stderr.writeln('editors/vscode/package.json is not an object.');
    exitCode = 1;
    return;
  }
  final id = '${package['publisher']}.${package['name']}-${package['version']}';
  exitCode = await installToolchain(
    packageRoot: root,
    extensionSource: source,
    extensionId: id,
    extensionFiles: _extensionFiles,
    vsixBytes: () => _vsixBytes(source, package),
  );
  if (exitCode == 0 && !arguments.contains('--no-update')) {
    final version = _pubspecVersion(root);
    if (version.isNotEmpty) {
      await _maybeNotifyUpdate(version, allowNetwork: true);
    }
  }
}

Future<void> _update(List<String> arguments) async {
  var checkOnly = false;
  var refreshEditors = true;
  var includePrerelease = false;
  for (final arg in arguments.skip(1)) {
    switch (arg) {
      case '--check':
        checkOnly = true;
      case '--no-editors':
        refreshEditors = false;
      case '--pre':
      case '--prerelease':
        includePrerelease = true;
      default:
        stderr.writeln('Usage: quds update [--check] [--no-editors] [--pre]');
        exitCode = 64;
        return;
    }
  }
  final root = await _compilerRoot();
  if (root == null) {
    stderr.writeln('The quds package root was not found.');
    exitCode = 1;
    return;
  }
  final currentVersion = _pubspecVersion(root);
  if (isHostedPubCachePackage(root) || checkOnly) {
    exitCode = await updateHostedQudsPackage(
      currentVersion: currentVersion.isEmpty ? '0.0.0' : currentVersion,
      dartExecutable: _dartExecutable(),
      checkOnly: checkOnly,
      includePrerelease: includePrerelease,
      refreshEditors: refreshEditors,
    );
    return;
  }
  if (!await updateCompilerCheckout(root, report: stderr.writeln)) {
    exitCode = 1;
    return;
  }
  final dart = _dartExecutable();
  if (!refreshEditors) {
    exitCode = activateCommand(root) ? 0 : 1;
    return;
  }
  final ui = CliUi.current;
  final child = await Process.start(
    dart,
    [
      'run',
      'bin/quds.dart',
      'install',
      '--no-update',
      if (ui.verbose) '--verbose',
      if (ui.quiet) '--quiet',
    ],
    workingDirectory: root.path,
    mode: ProcessStartMode.inheritStdio,
  );
  exitCode = await child.exitCode;
}

Future<void> _maybeNotifyUpdate(
  String currentVersion, {
  required bool allowNetwork,
}) async {
  final ui = CliUi.current;
  if (ui.quiet) return;
  final info = await checkForQudsUpdate(
    currentVersion: currentVersion,
    useCache: true,
    allowNetwork: allowNetwork,
  );
  if (info != null && info.hasUpdate) {
    printUpdateBanner(info, ui: ui);
  }
}

Future<void> _maybeNotifyCachedUpdate() async {
  final ui = CliUi.current;
  if (ui.quiet || !ui.interactive) return;
  final root = await _compilerRoot();
  if (root == null) return;
  final version = _pubspecVersion(root);
  if (version.isEmpty) return;
  await _maybeNotifyUpdate(version, allowNetwork: false);
}

const _extensionFiles = [
  'package.json',
  'extension.js',
  'language-configuration.json',
  'qhtml-language-configuration.json',
  'README.md',
  'syntaxes/quds.tmLanguage.json',
  'syntaxes/qhtml.tmLanguage.json',
  'icons/quds.png',
];

Future<Directory?> _compilerRoot() async {
  final uri =
      await Isolate.resolvePackageUri(Uri.parse('package:quds/quds.dart'));
  if (uri == null) return null;
  return File.fromUri(uri).parent.parent;
}

String _pubspecVersion(Directory root) {
  final pubspec = File('${root.path}${Platform.pathSeparator}pubspec.yaml');
  if (!pubspec.existsSync()) return '';
  return RegExp(r'^version:\s*(\S+)', multiLine: true)
          .firstMatch(pubspec.readAsStringSync())
          ?.group(1) ??
      '';
}

File _extensionFile(Directory source, String name) {
  return File([source.path, ...name.split('/')].join(Platform.pathSeparator));
}

List<int> _vsixBytes(Directory source, Map<dynamic, dynamic> package) {
  String xml(Object? value) => '$value'
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
  final manifest = '''
<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Language="en-US" Id="${xml(package['name'])}" Version="${xml(package['version'])}" Publisher="${xml(package['publisher'])}"/>
    <DisplayName>${xml(package['displayName'])}</DisplayName>
    <Description xml:space="preserve">${xml(package['description'])}</Description>
  </Metadata>
  <Installation>
    <InstallationTarget Id="Microsoft.VisualStudio.Code"/>
  </Installation>
  <Dependencies/>
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/>
  </Assets>
</PackageManifest>
''';
  const types = '''
<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension=".json" ContentType="application/json"/>
  <Default Extension=".js" ContentType="application/javascript"/>
  <Default Extension=".md" ContentType="text/markdown"/>
  <Default Extension=".png" ContentType="image/png"/>
  <Default Extension=".vsixmanifest" ContentType="text/xml"/>
</Types>
''';
  final files = <String, List<int>>{
    '[Content_Types].xml': utf8.encode(types),
    'extension.vsixmanifest': utf8.encode(manifest),
    for (final name in _extensionFiles)
      'extension/$name': _extensionFile(source, name).readAsBytesSync(),
  };
  return _storeZip(files);
}

List<int> _storeZip(Map<String, List<int>> files) {
  final local = BytesBuilder();
  final central = BytesBuilder();
  var offset = 0;
  for (final entry in files.entries) {
    final name = utf8.encode(entry.key.replaceAll('\\', '/'));
    final data = entry.value;
    final crc = _crc32(data);
    final header = BytesBuilder();
    _add32(header, 0x04034b50);
    _add16(header, 20);
    _add16(header, 0);
    _add16(header, 0);
    _add16(header, 0);
    _add16(header, 0);
    _add32(header, crc);
    _add32(header, data.length);
    _add32(header, data.length);
    _add16(header, name.length);
    _add16(header, 0);
    header.add(name);
    final headerBytes = header.toBytes();
    local.add(headerBytes);
    local.add(data);
    final directory = BytesBuilder();
    _add32(directory, 0x02014b50);
    _add16(directory, 20);
    _add16(directory, 20);
    _add16(directory, 0);
    _add16(directory, 0);
    _add16(directory, 0);
    _add16(directory, 0);
    _add32(directory, crc);
    _add32(directory, data.length);
    _add32(directory, data.length);
    _add16(directory, name.length);
    _add16(directory, 0);
    _add16(directory, 0);
    _add16(directory, 0);
    _add16(directory, 0);
    _add32(directory, 0);
    _add32(directory, offset);
    directory.add(name);
    central.add(directory.toBytes());
    offset += headerBytes.length + data.length;
  }
  final localBytes = local.toBytes();
  final centralBytes = central.toBytes();
  final end = BytesBuilder();
  _add32(end, 0x06054b50);
  _add16(end, 0);
  _add16(end, 0);
  _add16(end, files.length);
  _add16(end, files.length);
  _add32(end, centralBytes.length);
  _add32(end, localBytes.length);
  _add16(end, 0);
  return [...localBytes, ...centralBytes, ...end.toBytes()];
}

int _crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      final mix = (crc & 1) == 1 ? 0xedb88320 : 0;
      crc = (crc >> 1) ^ mix;
    }
  }
  return (crc ^ 0xffffffff) & 0xffffffff;
}

void _add16(BytesBuilder out, int value) {
  out.addByte(value & 0xff);
  out.addByte((value >> 8) & 0xff);
}

void _add32(BytesBuilder out, int value) {
  out.addByte(value & 0xff);
  out.addByte((value >> 8) & 0xff);
  out.addByte((value >> 16) & 0xff);
  out.addByte((value >> 24) & 0xff);
}

const _generatedHeader = '// Generated by Quds MVP-0. Do not edit.\n';
// Bump when previously generated Dart cannot satisfy the current lowering ABI.
const _generatedAbi = 'provider-defaults-v16';
final _watched = <String>{};
final _compiledHash = <String, String>{};

Future<void> _build(List<String> arguments) async {
  int? jobs;
  final filtered = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--jobs' || arg == '-j') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg (expected integer or "auto").');
        exitCode = 64;
        return;
      }
      final raw = arguments[++i];
      if (raw == 'auto') {
        jobs = 0;
      } else {
        final parsed = int.tryParse(raw);
        if (parsed == null || parsed < 1) {
          stderr.writeln('Invalid --jobs value: $raw');
          exitCode = 64;
          return;
        }
        jobs = parsed;
      }
    } else if (arg.startsWith('--jobs=')) {
      final raw = arg.substring('--jobs='.length);
      if (raw == 'auto') {
        jobs = 0;
      } else {
        final parsed = int.tryParse(raw);
        if (parsed == null || parsed < 1) {
          stderr.writeln('Invalid --jobs value: $raw');
          exitCode = 64;
          return;
        }
        jobs = parsed;
      }
    } else {
      filtered.add(arg);
    }
  }
  if (filtered.isNotEmpty && filtered.first == '--package') {
    if (filtered.length > 2) {
      stderr.writeln('Usage: quds build --package [dir] [--jobs=<N|auto>]');
      exitCode = 64;
      return;
    }
    final target = filtered.length == 2 ? filtered[1] : '.';
    await _buildPackage(Directory(target), jobs: jobs);
    return;
  }
  final watch = filtered.isNotEmpty && filtered.first == '--watch';
  final rest = watch ? filtered.skip(1).toList() : filtered;
  if (rest.length > 1) {
    stderr.writeln(
        'Usage: quds build [--watch] [input.quds] | quds build --package [dir] [--jobs=<N|auto>]');
    exitCode = 64;
    return;
  }
  File input;
  if (rest.isEmpty) {
    final root = _packageRoot(Directory.current);
    input = File(
        '${root.path}/${File('${root.path}/lib/main.quds').existsSync() ? 'lib/main.quds' : 'main.quds'}');
    if (!input.existsSync()) {
      stderr.writeln(
          'No lib/main.quds or main.quds found. Specify a .quds entry point.');
      exitCode = 64;
      return;
    }
  } else {
    final path = rest.single;
    if (!path.endsWith('.quds')) {
      stderr.writeln(
          'Usage: quds build [--watch] [input.quds] | quds build --package [dir] [--jobs=<N|auto>]');
      exitCode = 64;
      return;
    }
    input = File(path);
  }
  if (!watch) {
    final ui = CliUi.current;
    final total = Stopwatch()..start();
    ui.phase('Compiling ${input.path}', () => _writeTree(input, <String>{}));
    if (exitCode == 0) {
      ui.done('Build finished for ${input.path}', elapsed: total.elapsed);
    }
    return;
  }
  CliUi.current
      .status('Watching ${input.path} for changes (Ctrl+C to stop)...');
  await _watch(input);
}

Future<void> _compile(List<String> arguments) async {
  const targets = {
    'exe',
    'aot-snapshot',
    'jit-snapshot',
    'kernel',
    'js',
    'wasm',
  };
  if (arguments.length < 2 ||
      arguments[1] == '-h' ||
      arguments[1] == '--help') {
    _help(['help', 'compile']);
    return;
  }
  final target = arguments[1];
  if (!targets.contains(target)) {
    stderr.writeln('Unknown compile target: $target');
    stderr.writeln(
        'Supported targets: exe, aot-snapshot, jit-snapshot, kernel, js, wasm');
    exitCode = 64;
    return;
  }
  final rest = arguments.skip(2).toList();
  if (_hasHelpFlag(rest)) {
    final helpProc = await Process.start(
      _dartExecutable(),
      ['compile', target, '--help'],
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await helpProc.exitCode;
    return;
  }
  const valuedFlags = {
    '-o',
    '--output',
    '-D',
    '--define',
    '-p',
    '--packages',
    '-S',
    '--save-debugging-info',
    '--depfile',
    '--target-os',
    '--target-arch',
    '--verbosity',
    '--extra-gen-snapshot-options',
    '--extra-compiler-option',
    '--dump-info',
    '--server-snapshots',
    '-m',
  };
  final flags = <String>[];
  final trainingArgs = <String>[];
  String? entry;
  String? explicitOutput;
  var hasOutput = false;
  var hasPackages = false;
  var emitWasmHtml = false;
  for (var i = 0; i < rest.length; i++) {
    final arg = rest[i];
    if (arg == '--') {
      trainingArgs.addAll(rest.skip(i + 1));
      break;
    }
    if (arg == '--html' && target == 'wasm') {
      emitWasmHtml = true;
      continue;
    }
    if (entry != null && target == 'jit-snapshot' && !arg.startsWith('-')) {
      trainingArgs.add(arg);
      continue;
    }
    if (arg == '-o' || arg == '--output') {
      hasOutput = true;
      if (i + 1 < rest.length) explicitOutput = rest[i + 1];
    } else if (arg.startsWith('--output=')) {
      hasOutput = true;
      explicitOutput = arg.substring('--output='.length);
    } else if (arg.startsWith('-o') &&
        arg.length > 2 &&
        !arg.startsWith('--')) {
      hasOutput = true;
      explicitOutput = arg.substring(2);
    }
    if (arg == '-p' || arg == '--packages' || arg.startsWith('--packages=')) {
      hasPackages = true;
    }
    if (valuedFlags.contains(arg)) {
      if (i + 1 >= rest.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      flags.add(arg);
      flags.add(rest[++i]);
    } else if (arg.startsWith('-')) {
      flags.add(arg);
    } else if (entry == null && arg.endsWith('.quds')) {
      entry = arg;
    } else if (target == 'jit-snapshot' && entry != null) {
      trainingArgs.add(arg);
    } else {
      stderr.writeln('Expected a .quds input file, got: $arg');
      exitCode = 64;
      return;
    }
  }
  final root = _packageRoot(Directory.current);
  final input = entry != null
      ? File(entry)
      : File(
          '${root.path}/${File('${root.path}/lib/main.quds').existsSync() ? 'lib/main.quds' : 'main.quds'}');
  if (!input.existsSync()) {
    stderr.writeln(entry == null
        ? 'No lib/main.quds or main.quds found. Specify a .quds entry point.'
        : 'Cannot open file: ${input.path}');
    exitCode = entry == null ? 64 : 74;
    return;
  }
  final ui = CliUi.current;
  final total = Stopwatch()..start();
  try {
    final output = ui.phase(
      'Compiling ${input.path} to Dart',
      () => _ensureOutput(input),
    );
    if (output == null) return;
    final compileArgs = <String>['compile', target, ...flags];
    String? targetOutput = explicitOutput;
    if (!hasOutput) {
      final stem = input.path.endsWith('.quds')
          ? input.path.substring(0, input.path.length - 5)
          : input.path;
      final ext = switch (target) {
        'exe' => '.exe',
        'aot-snapshot' => '.aot',
        'jit-snapshot' => '.jit',
        'kernel' => '.dill',
        'js' => '.js',
        'wasm' => '.wasm',
        _ => '',
      };
      targetOutput = '$stem$ext';
      compileArgs.addAll(['-o', targetOutput]);
    }
    if (!hasPackages && target != 'js' && target != 'wasm') {
      final pkgArgs = _withPackages(const [], input: input);
      compileArgs.addAll(pkgArgs);
    }
    compileArgs.add(output.path);
    compileArgs.addAll(trainingArgs);
    ui.status(targetOutput == null
        ? 'Building $target from ${input.path}...'
        : 'Building $target -> $targetOutput...');
    ui.detail('Running: ${_dartExecutable()} ${compileArgs.join(' ')}');
    final child = await Process.start(
      _dartExecutable(),
      compileArgs,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await child.exitCode;
    if (exitCode == 0) {
      var sizeSuffix = '';
      if (targetOutput != null) {
        final outFile = File(targetOutput);
        if (outFile.existsSync()) {
          sizeSuffix = ' (${formatArtifactSize(outFile.lengthSync())})';
        }
        if (emitWasmHtml && target == 'wasm') {
          final htmlFile = writeWasmHtmlHarness(targetOutput);
          ui.detail('Generated WasmGC HTML runner -> ${htmlFile.path}');
        }
      }
      ui.done(
        targetOutput == null
            ? 'Compiled $target'
            : 'Compiled $target -> $targetOutput$sizeSuffix',
        elapsed: total.elapsed,
      );
    }
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  }
}

Future<void> _buildPackage(Directory target, {int? jobs}) async {
  if (!target.existsSync()) {
    stderr.writeln('Directory not found: ${target.path}');
    exitCode = 64;
    return;
  }
  final root = _packageRoot(target.absolute);
  if (!File('${root.path}/pubspec.yaml').existsSync()) {
    stderr.writeln('No pubspec.yaml found for ${target.path}');
    exitCode = 64;
    return;
  }
  final libDir = Directory('${root.path}/lib');
  if (!libDir.existsSync()) {
    stderr.writeln('No lib/ directory found in ${root.path}');
    exitCode = 64;
    return;
  }
  final sources = <File>[];
  void collect(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.') || name == 'quds_gen' || name == '_quds_sdk') {
        continue;
      }
      if (entity is Directory) {
        collect(entity);
      } else if (entity is File && name.endsWith('.quds')) {
        sources.add(entity);
      }
    }
  }

  collect(libDir);
  sources.sort((a, b) => a.path.compareTo(b.path));
  if (sources.isEmpty) {
    stdout.writeln('No .quds files found under ${libDir.path}');
    return;
  }
  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  var builtCount = 0;
  final sdkDir = Directory('${root.path}/lib/src/_quds_sdk');

  final effectiveJobs = jobs ?? (sources.length >= 4 ? 0 : 1);
  final useParallel = effectiveJobs != 1 && sources.length >= 2;
  if (useParallel) {
    final sdkDirMap = <String, String>{};
    for (final input in sources) {
      final output =
          File('${input.path.substring(0, input.path.length - 5)}.dart');
      final runtime = File('${sdkDir.path}/quds_readonly.dart');
      final runtimeUri = _relativeGeneratedUri(output.parent, runtime);
      sdkDirMap[input.path] =
          runtimeUri.substring(0, runtimeUri.lastIndexOf('/') + 1);
    }
    ui.status(
        'Compiling ${sources.length} file(s) in parallel across worker isolates...');
    final summary = await compileQudsFilesInParallel(
      sources,
      jobs: effectiveJobs,
      sdkDirectoryByPath: sdkDirMap,
    );
    for (final item in summary.results) {
      if (!item.succeeded) {
        stderr.writeln(
          '${item.inputPath}:${item.errorLine ?? 1}:${item.errorColumn ?? 1}: '
          'error[${item.errorCode ?? 'E000'}]: ${item.errorMessage ?? 'Compilation failed'}',
        );
        exitCode = 65;
        return;
      }
      final output = File(
          '${item.inputPath.substring(0, item.inputPath.length - 5)}.dart');
      final existing = output.existsSync() ? output.readAsStringSync() : null;
      if (existing != null && !existing.startsWith(_generatedHeader)) {
        stderr.writeln(
            'Refusing to overwrite non-generated file: ${output.path}');
        exitCode = 73;
        return;
      }
      for (final (fileName, bundleSrc) in item.bundles) {
        final bundleOut = File('${output.parent.path}/$fileName');
        bundleOut.parent.createSync(recursive: true);
        if (!bundleOut.existsSync() ||
            bundleOut.readAsStringSync() != bundleSrc) {
          bundleOut.writeAsStringSync(bundleSrc);
        }
      }
      final dartCode = item.dartSource!;
      if (existing != null && existing == dartCode) {
        stdout.writeln('Unchanged ${output.path}');
        continue;
      }
      output.parent.createSync(recursive: true);
      output.writeAsStringSync(dartCode);
      builtCount++;
      stdout.writeln('Built ${output.path}');
    }
    ui.done(
      'Package build finished ($builtCount rebuilt, ${sources.length - builtCount} unchanged, ${summary.workerCount} workers)',
      elapsed: totalWatch.elapsed,
    );
    return;
  }

  for (var i = 0; i < sources.length; i++) {
    final input = sources[i];
    ui.step(i + 1, sources.length, 'Building ${input.path}');
    try {
      final source = input.readAsStringSync();
      var result = compile(source, file: input.path);
      final output =
          File('${input.path.substring(0, input.path.length - 5)}.dart');
      if (result.bundles.isNotEmpty) {
        final runtime = File('${sdkDir.path}/quds_readonly.dart');
        final runtimeUri = _relativeGeneratedUri(output.parent, runtime);
        final directory =
            runtimeUri.substring(0, runtimeUri.lastIndexOf('/') + 1);
        result = relocateGeneratedLibraries(result, directory);
      }
      final existing = output.existsSync() ? output.readAsStringSync() : null;
      if (existing != null && !existing.startsWith(_generatedHeader)) {
        ui.clearProgress();
        stderr.writeln(
            'Refusing to overwrite non-generated file: ${output.path}');
        exitCode = 73;
        return;
      }
      writeSdkBundles(output.parent.path, result);
      ui.clearProgress();
      if (existing != null && existing == result.dart) {
        stdout.writeln('Unchanged ${output.path}');
        continue;
      }
      output.parent.createSync(recursive: true);
      output.writeAsStringSync(result.dart);
      builtCount++;
      stdout.writeln('Built ${output.path}');
    } on CompilerException catch (error) {
      ui.clearProgress();
      _reportCompilerError(error);
      exitCode = 65;
      return;
    } on FileSystemException catch (error) {
      ui.clearProgress();
      stderr.writeln(error.message);
      exitCode = 74;
      return;
    }
  }
  ui.done(
    'Package build finished ($builtCount rebuilt, ${sources.length - builtCount} unchanged)',
    elapsed: totalWatch.elapsed,
  );
}

Future<void> _watch(File input) async {
  var stamp = '';
  var manifestStamp = '';
  final ownerRoot = _packageRoot(input.absolute.parent);
  List<String> manifestFiles() => [
        for (final name in const ['pubspec.yaml', 'quds.yaml'])
          if (File('${ownerRoot.path}/$name').existsSync())
            File('${ownerRoot.path}/$name')
                .absolute
                .uri
                .normalizePath()
                .toFilePath(),
      ];

  while (exitCode == 0) {
    final currentManifests = manifestFiles();
    final nextManifestStamp = _stamp(currentManifests);
    final manifestChanged =
        manifestStamp.isNotEmpty && nextManifestStamp != manifestStamp;
    if (manifestChanged) {
      stdout.writeln('Dependencies changed; refreshing project...');
      final pubspec = File('${ownerRoot.path}/pubspec.yaml');
      if (pubspec.existsSync()) {
        final offline = await Process.run(
          Platform.resolvedExecutable,
          ['pub', 'get', '--offline'],
          workingDirectory: ownerRoot.path,
        );
        if (offline.exitCode != 0) {
          await Process.run(
            Platform.resolvedExecutable,
            ['pub', 'get'],
            workingDirectory: ownerRoot.path,
          );
        }
      }
    }
    if (_watched.isEmpty ||
        manifestChanged ||
        _stamp(_watched.toList()) != stamp) {
      _watched.clear();
      _compiledHash.clear();
      if (!_writeTree(input, <String>{})) return;
      for (final manifest in manifestFiles()) {
        _watched.add(manifest);
      }
      final pkgConfig =
          File('${ownerRoot.path}/.dart_tool/package_config.json');
      if (pkgConfig.existsSync()) {
        _watched.add(pkgConfig.absolute.uri.normalizePath().toFilePath());
      }
      // The baseline is the bytes this build read. Re-reading after "Built"
      // would miss a write that landed while that line was still flushing.
      stamp = _baseline();
      manifestStamp = _stamp(manifestFiles());
      await stdout.flush();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

String _baseline() {
  final ordered = _watched.toList()..sort();
  final buffer = StringBuffer();
  for (final path in ordered) {
    final hash = _compiledHash[path];
    buffer.write(hash == null ? _stamp([path]) : '$path $hash\n');
  }
  return buffer.toString();
}

bool _writeTree(File input, Set<String> seen,
    {bool announce = true,
    bool flutter = false,
    Compilation? initial,
    Directory? projectRoot,
    String? configOrigin}) {
  final path = input.absolute.uri.normalizePath().toFilePath();
  if (!seen.add(path)) return exitCode == 0;
  try {
    final bytes = input.readAsBytesSync();
    _compiledHash[path] = sha256Hex(bytes);
    final ownerRoot = projectRoot ?? _packageRoot(input.absolute.parent);
    final origin = configOrigin ?? path;
    final destination = _outputFileForRoot(input, ownerRoot,
        flutter: flutter, configOrigin: origin);
    if (initial == null &&
        _cachedOutput(input, destination, projectRoot: ownerRoot)) {
      if (announce) stdout.writeln('Unchanged ${destination.path}');
      _watched.add(path);
      final saved = jsonDecode(
          _cacheFile(input, projectRoot: ownerRoot).readAsStringSync()) as Map;
      final cachedPaths = (saved['paths'] as List?)?.cast<String>() ?? const [];
      for (final dependency in cachedPaths) {
        if (dependency.endsWith('.dart')) {
          _watched.add(dependency);
          continue;
        }
        if (!dependency.endsWith('.quds')) continue;
        _watched.add(dependency);
        if (dependency == path) continue;
        if (!_writeTree(File(dependency), seen,
            announce: announce,
            flutter: flutter,
            projectRoot: ownerRoot,
            configOrigin: origin)) {
          return false;
        }
      }
      return exitCode == 0;
    }
    final source = utf8.decode(bytes);
    final result =
        initial ?? compile(source, file: input.path, packageConfigFrom: origin);
    final artifactRoot =
        flutter ? Directory('${ownerRoot.path}/.dart_tool/quds/out') : null;
    if (!_emitGenerated(input, result,
        announce: announce,
        destination: destination,
        artifactRoot: artifactRoot,
        projectRoot: ownerRoot,
        configOrigin: origin,
        flutter: flutter,
        sourceText: source)) {
      return false;
    }
    _watched.add(path);
    for (final dependency in result.dependencies) {
      if (dependency.endsWith('.dart')) {
        _watched.add(dependency);
        continue;
      }
      if (!dependency.endsWith('.quds')) continue;
      _watched.add(dependency);
      if (dependency == path) continue;
      if (!_writeTree(File(dependency), seen,
          announce: announce,
          flutter: flutter,
          projectRoot: ownerRoot,
          configOrigin: origin)) {
        return false;
      }
    }
    return exitCode == 0;
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
    return false;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
    return false;
  }
}

Compilation _rewriteTreeImports(File input, Compilation result, File output,
    Directory ownerRoot, String origin, bool flutter, String? sourceText) {
  final inputPath = input.absolute.uri.normalizePath().toFilePath();
  var rewritten = false;
  walkAst(result.program, (node) {
    if (node is! ImportDeclaration || node.uri.startsWith('quds:')) return;
    final target =
        resolveLibraryPath(inputPath, node.uri, packageConfigFrom: origin);
    if (target == null || !File(target).existsSync()) return;
    final needsRewrite = node.uri.startsWith('package:') ||
        node.uri.startsWith('generated:') ||
        !_isUnderDirectory(target, ownerRoot.path) ||
        !_isUnderDirectory(inputPath, ownerRoot.path);
    if (!needsRewrite) return;
    final targetOutput = _outputFileForRoot(File(target), ownerRoot,
        flutter: flutter, configOrigin: origin);
    final relative = _relativeGeneratedUri(output.parent, targetOutput);
    if (result.semantics.resolvedImports[node] != relative) {
      result.semantics.resolvedImports[node] = relative;
      rewritten = true;
    }
  });
  for (final entry in result.semantics.backendTypeImports.entries.toList()) {
    String? target;
    if (entry.value.startsWith('package:')) {
      target =
          resolveLibraryPath(inputPath, entry.value, packageConfigFrom: origin);
    } else {
      final uri = Uri.tryParse(entry.value);
      final dartPath = uri == null
          ? null
          : uri.scheme == 'file'
              ? uri.toFilePath()
              : !uri.hasScheme
                  ? Uri.file(inputPath).resolve(entry.value).toFilePath()
                  : null;
      if (dartPath != null && dartPath.endsWith('.dart')) {
        target = '${dartPath.substring(0, dartPath.length - 5)}.quds';
      }
    }
    if (target == null || !File(target).existsSync()) continue;
    final targetOutput = _outputFileForRoot(File(target), ownerRoot,
        flutter: flutter, configOrigin: origin);
    final relative = _relativeGeneratedUri(output.parent, targetOutput);
    if (entry.value != relative) {
      result.semantics.backendTypeImports[entry.key] = relative;
      rewritten = true;
    }
  }
  if (!rewritten) return result;
  final emitter = DartEmitter(result.semantics);
  final dart = emitter.emit(result.program);
  final source =
      sourceText ?? (input.existsSync() ? input.readAsStringSync() : null);
  return Compilation(result.program, result.semantics, dart,
      sourceMap: source == null
          ? result.sourceMap
          : sourceMapFor(emitter, output.path, input.path,
              program: result.program, source: source),
      dependencies: result.dependencies,
      models: result.models,
      bundles: result.bundles);
}

bool _emitGenerated(File input, Compilation result,
    {bool announce = true,
    File? destination,
    Directory? artifactRoot,
    Directory? projectRoot,
    String? configOrigin,
    bool flutter = false,
    String? sourceText}) {
  final ownerRoot = projectRoot ?? _packageRoot(input.absolute.parent);
  final origin = configOrigin ?? input.absolute.path;
  final output = destination ??
      _outputFileForRoot(input, ownerRoot,
          flutter: flutter, configOrigin: origin);
  result = _rewriteTreeImports(
      input, result, output, ownerRoot, origin, flutter, sourceText);
  final shared =
      artifactRoot ?? Directory('${ownerRoot.path}/.dart_tool/quds/out');
  final runtime = File('${shared.path}/quds_readonly.dart');
  final runtimeUri = _relativeGeneratedUri(output.parent, runtime);
  final directory = runtimeUri.substring(0, runtimeUri.lastIndexOf('/') + 1);
  result = relocateGeneratedLibraries(result, directory);
  final existing = output.existsSync() ? output.readAsStringSync() : null;
  if (existing != null && !existing.startsWith(_generatedHeader)) {
    stderr.writeln('Refusing to overwrite non-generated file: ${output.path}');
    exitCode = 73;
    return false;
  }
  final isLocal = _isUnderDirectory(input.absolute.path, ownerRoot.path);
  if (isLocal) {
    _writeModels(input, result);
  }
  writeSdkBundles(output.parent.path, result);
  final paths = {...result.dependencies, input.absolute.path}.toList()..sort();
  final sources = _digestListed(paths, input);
  final outputDigest = sha256Hex(utf8.encode(result.dart));
  final cache = _cacheFile(input, projectRoot: ownerRoot);
  if (existing != null &&
      existing == result.dart &&
      _cacheFresh(cache, sources, outputDigest)) {
    if (announce) stdout.writeln('Unchanged ${output.path}');
    return true;
  }
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(result.dart);
  if (result.sourceMap != null) {
    File('${output.path}.map').writeAsStringSync(result.sourceMap!);
  }
  cache.parent.createSync(recursive: true);
  cache.writeAsStringSync(jsonEncode({
    'abi': _generatedAbi,
    'sources': sources,
    'output': outputDigest,
    'artifacts': {
      if (result.sourceMap != null)
        '${output.absolute.path}.map':
            sha256Hex(utf8.encode(result.sourceMap!)),
      for (final bundle in result.bundles)
        File('${output.parent.path}/${bundle.fileName}')
            .absolute
            .uri
            .normalizePath()
            .toFilePath(): sha256Hex(utf8.encode(bundle.source)),
    },
    'paths': paths,
    'generated': [for (final model in result.models) model.fileName],
  }));
  if (announce) stdout.writeln('Built ${output.path}');
  return true;
}

bool _isUnderDirectory(String filePath, String directoryPath) {
  final file = _canonicalPathCli(filePath);
  final dir = _canonicalPathCli(directoryPath);
  final prefix = dir.endsWith('/') ? dir : '$dir/';
  return Platform.isWindows
      ? file.toLowerCase().startsWith(prefix.toLowerCase())
      : file.startsWith(prefix);
}

String _canonicalPathCli(String path) {
  final file = File(path);
  if (file.existsSync()) {
    try {
      return file.resolveSymbolicLinksSync().replaceAll('\\', '/');
    } on FileSystemException {/* fall through */}
  }
  final dir = Directory(path);
  if (dir.existsSync()) {
    try {
      return dir.resolveSymbolicLinksSync().replaceAll('\\', '/');
    } on FileSystemException {/* fall through */}
  }
  return File(path)
      .absolute
      .uri
      .normalizePath()
      .toFilePath()
      .replaceAll('\\', '/');
}

/// Generated Dart lives under the package's `.dart_tool/quds/out`, mirroring
/// the source path. A lone file with no package root uses its own directory.
File _outputFile(File input) {
  final root = _packageRoot(input.absolute.parent);
  return _outputFileForRoot(input, root);
}

File _outputFileForRoot(File input, Directory ownerRoot,
    {bool flutter = false, String? configOrigin}) {
  final absolute = input.absolute;
  final sep = Platform.pathSeparator;
  final baseOut = '${ownerRoot.path}$sep.dart_tool${sep}quds${sep}out';
  if (_isUnderDirectory(absolute.path, ownerRoot.path)) {
    if (flutter) return _flutterGenerated(input, ownerRoot);
    final fileCanon = _canonicalPathCli(absolute.path);
    final rootCanon = _canonicalPathCli(ownerRoot.path);
    final prefix = rootCanon.endsWith('/') ? rootCanon : '$rootCanon/';
    final relative = fileCanon.substring(prefix.length).replaceAll('/', sep);
    final dartName = relative.endsWith('.quds')
        ? '${relative.substring(0, relative.length - 5)}.dart'
        : '$relative.dart';
    return File('$baseOut$sep$dartName');
  }
  final info = packageFileInfo(absolute.path, packageConfigFrom: configOrigin);
  if (info != null) {
    final rel = info.relativeInsideLib.replaceAll('/', sep);
    final dartRel = rel.endsWith('.quds')
        ? '${rel.substring(0, rel.length - 5)}.dart'
        : '$rel.dart';
    return File('$baseOut${sep}_packages$sep${info.name}$sep$dartRel');
  }
  final hash = sha256Hex(utf8.encode(absolute.path)).substring(0, 12);
  final name = absolute.uri.pathSegments.last;
  final dartName = name.endsWith('.quds')
      ? '${name.substring(0, name.length - 5)}.dart'
      : '$name.dart';
  return File('$baseOut${sep}_external$sep$hash$sep$dartName');
}

Directory _packageRoot(Directory start) {
  var current = start;
  while (true) {
    if (File('${current.path}/pubspec.yaml').existsSync() ||
        File('${current.path}/quds.yaml').existsSync()) {
      return current;
    }
    final parent = current.parent;
    if (parent.path == current.path) return start;
    current = parent;
  }
}

File _cacheFile(File input, {Directory? projectRoot}) {
  final name = sha256Hex(utf8.encode(input.absolute.path));
  if (projectRoot != null &&
      !_isUnderDirectory(input.absolute.path, projectRoot.path)) {
    return File('${projectRoot.path}/.dart_tool/quds/cache/$name.json');
  }
  return File('${input.parent.path}/.dart_tool/quds/cache/$name.json');
}

bool _cacheFresh(File cache, String sources, String output) {
  if (!cache.existsSync()) return false;
  final saved = jsonDecode(cache.readAsStringSync());
  return saved is Map &&
      saved['sources'] == sources &&
      saved['output'] == output &&
      _artifactsFresh(saved);
}

bool _artifactsFresh(Map saved) {
  if (saved['abi'] != _generatedAbi) return false;
  final artifacts = saved['artifacts'];
  if (artifacts is! Map) return false; // invalidate pre-graph caches once
  for (final entry in artifacts.entries) {
    if (entry.key is! String || entry.value is! String) return false;
    final file = File(entry.key as String);
    if (!file.existsSync() ||
        sha256Hex(file.readAsBytesSync()) != entry.value) {
      return false;
    }
  }
  return true;
}

void _writeModels(File input, Compilation result) {
  final cache = _cacheFile(input);
  final previous = _savedGenerated(cache);
  final current = <String>[];
  final directory = Directory('${input.parent.path}/generated');
  for (final model in result.models) {
    current.add(model.fileName);
    final file = File('${directory.path}/${model.fileName}');
    file.parent.createSync(recursive: true);
    if (!file.existsSync() || file.readAsStringSync() != model.source) {
      file.writeAsStringSync(model.source);
    }
    final map = File('${file.path}.map');
    if (!map.existsSync() || map.readAsStringSync() != model.sourceMap) {
      map.writeAsStringSync(model.sourceMap);
    }
  }
  for (final name in previous) {
    if (current.contains(name)) continue;
    final file = File('${directory.path}/$name');
    if (file.existsSync()) file.deleteSync();
    final map = File('${file.path}.map');
    if (map.existsSync()) map.deleteSync();
  }
}

List<String> _savedGenerated(File cache) {
  if (!cache.existsSync()) return const [];
  final saved = jsonDecode(cache.readAsStringSync());
  if (saved is! Map) return const [];
  final names = saved['generated'];
  if (names is! List) return const [];
  return [for (final name in names) '$name'];
}

String _digestListed(List<String> paths, File input) {
  final bytes = BytesBuilder();
  bytes.add(utf8.encode('language ${_languageVersion(input)}\n'));
  for (final path in paths) {
    bytes.add(utf8.encode('$path\n'));
    final file = File(path);
    if (file.existsSync()) bytes.add(file.readAsBytesSync());
    bytes.add(const [0]);
  }
  bytes.add(utf8.encode('sdk\n'));
  bytes.add(utf8.encode(sdkDigestMaterial()));
  bytes.add(const [0]);
  return sha256Hex(bytes.takeBytes());
}

/// True when the generated Dart still matches the sources recorded last time.
bool _cachedOutput(File input, File output, {Directory? projectRoot}) {
  if (!output.existsSync()) return false;
  final cache = _cacheFile(input, projectRoot: projectRoot);
  if (!cache.existsSync()) return false;
  final saved = jsonDecode(cache.readAsStringSync());
  if (saved is! Map) return false;
  final paths = saved['paths'];
  if (paths is! List || paths.isEmpty) return false;
  final listed = [for (final path in paths) '$path'];
  final digest = _digestListed(listed, input);
  final outputDigest = sha256Hex(utf8.encode(output.readAsStringSync()));
  return saved['sources'] == digest &&
      saved['output'] == outputDigest &&
      _artifactsFresh(saved);
}

File? _ensureOutput(File input,
    [Set<String>? visited, Directory? projectRoot, String? configOrigin]) {
  final seen = visited ?? <String>{};
  final path = input.absolute.uri.normalizePath().toFilePath();
  final ownerRoot = projectRoot ?? _packageRoot(input.absolute.parent);
  final origin = configOrigin ?? path;
  final output = _outputFileForRoot(input, ownerRoot, configOrigin: origin);
  if (!seen.add(path)) return output;
  final List<String> dependencies;
  final cached = _cachedOutput(input, output, projectRoot: ownerRoot);
  if (cached) {
    final saved =
        jsonDecode(_cacheFile(input, projectRoot: ownerRoot).readAsStringSync())
            as Map;
    dependencies = (saved['paths'] as List).cast<String>();
  } else {
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path, packageConfigFrom: origin);
    if (!_emitGenerated(input, result,
        announce: false,
        destination: output,
        projectRoot: ownerRoot,
        configOrigin: origin,
        sourceText: source)) {
      return null;
    }
    dependencies = result.dependencies;
  }
  for (final dependency in dependencies) {
    if (!dependency.endsWith('.quds') || dependency == path) continue;
    if (_ensureOutput(File(dependency), seen, ownerRoot, origin) == null) {
      return null;
    }
  }
  // A rebuilt dependency may replace a shared SDK bundle. Revalidate a cached
  // caller afterwards so it never calls helper names from the previous bundle.
  if (cached && !_cachedOutput(input, output, projectRoot: ownerRoot)) {
    final source = input.readAsStringSync();
    final result = compile(source, file: input.path, packageConfigFrom: origin);
    if (!_emitGenerated(input, result,
        announce: false,
        destination: output,
        projectRoot: ownerRoot,
        configOrigin: origin,
        sourceText: source)) {
      return null;
    }
  }
  return output;
}

String _languageVersion(File input) {
  final yaml = File('${input.parent.path}/quds.yaml');
  if (!yaml.existsSync()) return '1.2';
  final match = RegExp(r'^[ \t]*language:[ \t]*"?([^"\s#]+)"?', multiLine: true)
      .firstMatch(yaml.readAsStringSync());
  return match?.group(1) ?? '1.2';
}

String _stamp(List<String> paths) {
  final ordered = [...paths]..sort();
  final buffer = StringBuffer();
  for (final path in ordered) {
    final file = File(path);
    if (!file.existsSync()) {
      buffer.write('$path missing\n');
      continue;
    }
    buffer.write('$path ${sha256Hex(file.readAsBytesSync())}\n');
  }
  return buffer.toString();
}

Future<void> _run(List<String> arguments, {String? buildTarget}) async {
  final options = <String>[];
  final programArguments = <String>[];
  String? entry;
  String? evalCode;
  final rest = arguments.skip(1).toList();
  final separator = rest.indexOf('--');
  final toolArguments = separator < 0 ? rest : rest.take(separator).toList();
  if (toolArguments.contains('--help') || toolArguments.contains('-h')) {
    _help(['help', buildTarget == null ? 'run' : 'build']);
    return;
  }
  const valued = {
    '-d',
    '--device-id',
    '--dart-define',
    '--dart-define-from-file',
    '--flavor',
    '--web-port',
    '--web-hostname',
    '--web-renderer',
    '--route',
    '--device-timeout',
    '--target-platform',
    '--dds-port',
    '--host-vmservice-port',
    '-D',
    '--define',
    '--verbosity',
    '--write-service-info',
  };
  for (var i = 0; i < rest.length; i++) {
    final arg = rest[i];
    if (arg == '--') {
      programArguments.addAll(rest.skip(i + 1));
      break;
    }
    if (arg == '-e' || arg == '--eval' || arg.startsWith('--eval=')) {
      if (arg.startsWith('--eval=')) {
        evalCode = arg.substring('--eval='.length);
      } else {
        if (++i >= rest.length) {
          stderr.writeln('Missing code for $arg.');
          exitCode = 64;
          return;
        }
        evalCode = rest[i];
      }
      continue;
    }
    if (arg == '-t' ||
        arg == '--target' ||
        arg.startsWith('--target=') ||
        (arg.startsWith('-t') && !arg.startsWith('--'))) {
      final String target;
      if (arg == '-t' || arg == '--target') {
        if (++i >= rest.length) {
          stderr.writeln('Missing Quds target.');
          exitCode = 64;
          return;
        }
        target = rest[i];
      } else {
        target =
            arg.startsWith('--target=') ? arg.substring(9) : arg.substring(2);
      }
      if (entry != null || !target.endsWith('.quds')) {
        stderr.writeln('Specify one .quds entry point.');
        exitCode = 64;
        return;
      }
      entry = target;
    } else if (valued.contains(arg)) {
      options.add(arg);
      if (++i >= rest.length) {
        stderr.writeln('Missing value for $arg.');
        exitCode = 64;
        return;
      }
      options.add(rest[i]);
    } else if (entry == null && !arg.startsWith('-') && arg.endsWith('.quds')) {
      entry = arg;
    } else {
      options.add(arg);
    }
  }
  Directory? evalTemp;
  if (evalCode != null) {
    if (entry != null || buildTarget != null) {
      stderr.writeln(
          'Cannot combine -e/--eval with a .quds file or platform build.');
      exitCode = 64;
      return;
    }
    evalTemp = Directory.systemTemp.createTempSync('quds-eval-');
    final trimmed = evalCode.trimLeft();
    final hasMain = RegExp(r'(^|\n)main\s*\(').hasMatch(trimmed);
    final source = hasMain
        ? '$evalCode\n'
        : 'main():\n${evalCode.split('\n').map((line) => '  $line').join('\n')}\n';
    final evalFile = File('${evalTemp.path}/eval.quds')
      ..writeAsStringSync(source);
    entry = evalFile.path;
  }
  final root = _packageRoot(Directory.current);
  final input = entry != null
      ? File(entry)
      : File(
          '${root.path}/${File('${root.path}/lib/main.quds').existsSync() ? 'lib/main.quds' : 'main.quds'}');
  if (entry == null && !input.existsSync()) {
    stderr.writeln(
        'No lib/main.quds or main.quds found. Specify a .quds entry point.');
    exitCode = 64;
    return;
  }
  try {
    if (evalTemp == null && _flutterPackage(input)) {
      await _runFlutter(
          input,
          [
            ...options,
            if (programArguments.isNotEmpty) ...programArguments,
          ],
          buildTarget: buildTarget);
      return;
    }
    if (buildTarget != null) {
      stderr.writeln('Platform builds require a Flutter project.');
      exitCode = 64;
      return;
    }
    final vmFlags = <String>[];
    final plainArgs = <String>[];
    for (var i = 0; i < options.length; i++) {
      final arg = options[i];
      if (!arg.startsWith('-')) {
        plainArgs.add(arg);
        continue;
      }
      if (arg == '--enable-asserts' ||
          arg == '--no-enable-asserts' ||
          arg == '--observe' ||
          arg.startsWith('--observe=') ||
          arg == '--enable-vm-service' ||
          arg.startsWith('--enable-vm-service=') ||
          arg == '--pause-isolates-on-start' ||
          arg == '--pause-isolates-on-exit' ||
          arg == '--pause-isolates-on-unhandled-exceptions' ||
          arg == '--disable-service-auth-codes' ||
          arg.startsWith('--write-service-info=') ||
          arg.startsWith('--verbosity=') ||
          arg.startsWith('--define=') ||
          (arg.startsWith('-D') && arg.length > 2)) {
        if (arg != '--no-enable-asserts') vmFlags.add(arg);
      } else if (arg == '-D' || arg == '--define') {
        if (i + 1 >= options.length) {
          stderr.writeln('Missing value for $arg.');
          exitCode = 64;
          return;
        }
        vmFlags.add('-D${options[++i]}');
      } else if (arg == '--verbosity' || arg == '--write-service-info') {
        if (i + 1 >= options.length) {
          stderr.writeln('Missing value for $arg.');
          exitCode = 64;
          return;
        }
        vmFlags.add('$arg=${options[++i]}');
      } else {
        stderr.writeln(
            'Unknown flag for quds run: $arg. Pass program flags after --.');
        exitCode = 64;
        return;
      }
    }
    final ui = CliUi.current;
    final runWatch = Stopwatch()..start();
    final output = ui.phase(
      'Compiling ${evalTemp == null ? input.path : 'snippet'}',
      () => _ensureOutput(input),
    );
    if (output == null) return;
    final mapFile = File('${output.path}.map');
    final sourceMap = mapFile.existsSync() ? mapFile.readAsStringSync() : null;
    final generatedName = output.uri.pathSegments.last;
    final qudsSource = input.existsSync() ? input.readAsStringSync() : null;
    final launchArgs = _withPackages(
        [...vmFlags, output.path, ...plainArgs, ...programArguments],
        input: evalTemp == null ? input : null);
    ui.detail('Running: ${_dartExecutable()} ${launchArgs.join(' ')}');
    final process = await Process.start(
      _dartExecutable(),
      launchArgs,
      workingDirectory: evalTemp == null
          ? _packageRoot(input.absolute.parent).path
          : Directory.current.path,
    );
    final streams = Future.wait([
      _copyMapped(process.stdout, stdout, sourceMap, generatedName,
          qudsSource: qudsSource),
      _copyMapped(process.stderr, stderr, sourceMap, generatedName,
          qudsSource: qudsSource),
    ]);
    exitCode = await process.exitCode;
    await streams;
    ui.detail(
        'Exited with code $exitCode (${ui.formatDuration(runWatch.elapsed)}).');
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  } finally {
    if (evalTemp != null && evalTemp.existsSync()) {
      evalTemp.deleteSync(recursive: true);
    }
  }
}

Future<void> _copyMapped(Stream<List<int>> input, IOSink output,
    String? sourceMap, String generatedName,
    {String? qudsSource}) async {
  final pending = StringBuffer();
  await for (final chunk in input.transform(utf8.decoder)) {
    pending.write(chunk);
    final text = pending.toString();
    final end = text.lastIndexOf('\n');
    if (end < 0) continue;
    pending.clear();
    pending.write(text.substring(end + 1));
    output.write(_atQuds(text.substring(0, end + 1), sourceMap, generatedName,
        qudsSource: qudsSource));
  }
  if (pending.isNotEmpty) {
    output.write(_atQuds(pending.toString(), sourceMap, generatedName,
        qudsSource: qudsSource));
  }
}

// Stage Quds modules at unique temporary URIs. Re-emitting directives from AST
// preserves source libraries and gives every module the same SDK bundle identity.
(File, Compilation) _temporaryDartTree(
    File input, Compilation root, Directory directory) {
  String canonical(String path) =>
      File(path).absolute.uri.normalizePath().toFilePath();
  String fileUri(String path) =>
      Uri.file(path).toString().replaceAll(r'$', '%24').replaceAll("'", '%27');
  final inputPath = canonical(input.path);
  final paths = <String>{
    inputPath,
    for (final path in root.dependencies)
      if (path.endsWith('.quds')) canonical(path)
  }.toList();
  final targets = {
    for (var i = 0; i < paths.length; i++)
      paths[i]: File('${directory.path}/module$i.dart')
  };
  Compilation? stagedRoot;
  for (final path in paths) {
    final compiled = path == inputPath
        ? root
        : compile(File(path).readAsStringSync(),
            file: path, packageConfigFrom: inputPath);
    walkAst(compiled.program, (node) {
      if (node is ImportDeclaration && !node.uri.startsWith('quds:')) {
        final target =
            resolveLibraryPath(path, node.uri, packageConfigFrom: inputPath);
        final staged = target == null ? null : targets[canonical(target)];
        if (staged != null) {
          compiled.semantics.resolvedImports[node] = fileUri(staged.path);
        } else {
          final uri = libraryTarget(node.uri);
          if (uri.endsWith('.dart') && !Uri.parse(uri).hasScheme) {
            compiled.semantics.resolvedImports[node] =
                fileUri(Uri.file(path).resolve(uri).toFilePath());
          }
        }
      } else if (node is PartDirective && node.uri.endsWith('.quds')) {
        final target = canonical(Uri.file(path).resolve(node.uri).toFilePath());
        if (targets[target] case final staged?) {
          compiled.semantics.resolvedParts[node] = fileUri(staged.path);
        }
      }
    });
    for (final entry
        in compiled.semantics.backendTypeImports.entries.toList()) {
      String? sourcePath;
      if (entry.value.startsWith('package:')) {
        sourcePath =
            resolveLibraryPath(path, entry.value, packageConfigFrom: inputPath);
      } else {
        final uri = Uri.parse(entry.value);
        final typePath = uri.scheme == 'file'
            ? uri.toFilePath()
            : !uri.hasScheme
                ? Uri.file(path).resolve(entry.value).toFilePath()
                : null;
        if (typePath != null && typePath.endsWith('.dart')) {
          sourcePath = '${typePath.substring(0, typePath.length - 5)}.quds';
        }
      }
      if (sourcePath == null) continue;
      final target = targets[canonical(sourcePath)];
      if (target != null) {
        compiled.semantics.backendTypeImports[entry.key] = fileUri(target.path);
      }
    }
    final emitter = DartEmitter(compiled.semantics);
    final dart = emitter.emit(compiled.program);
    final target = targets[path]!;
    target.writeAsStringSync(dart);
    writeSdkBundles(directory.path, compiled);
    if (path == inputPath) {
      stagedRoot = Compilation(compiled.program, compiled.semantics, dart,
          sourceMap: sourceMapFor(emitter, target.path, path,
              program: compiled.program, source: input.readAsStringSync()),
          dependencies: compiled.dependencies,
          models: compiled.models,
          bundles: compiled.bundles);
    }
  }
  return (targets[inputPath]!, stagedRoot!);
}

Future<void> _analyze(List<String> arguments) async {
  final dartFlags = <String>[];
  final targets = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--fatal-infos' ||
        arg == '--fatal-warnings' ||
        arg == '--no-fatal-warnings') {
      dartFlags.add(arg);
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for analyze: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  if (targets.isEmpty) targets.add('.');

  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (!target.endsWith('.quds')) {
        stderr.writeln('Expected a .quds file: $target');
        exitCode = 64;
        return;
      }
      final file = File(target);
      if (seen.add(file.absolute.path)) files.add(file);
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    stdout.writeln('No .quds files found.');
    return;
  }

  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  final singleExplicitFile =
      targets.length == 1 && FileSystemEntity.isFileSync(targets.first);
  var worstExit = 0;
  var failedCount = 0;
  for (var i = 0; i < files.length; i++) {
    final input = files[i];
    final label = files.length == 1
        ? 'Analyzing ${input.path}'
        : '[${i + 1}/${files.length}] Analyzing ${input.path}';
    final code = await _analyzeOne(
      input,
      dartFlags,
      quietSuccess: !singleExplicitFile,
      progressLabel: label,
    );
    if (code != 0) {
      failedCount++;
      if (worstExit == 0) worstExit = code;
    }
  }
  ui.clearProgress();
  if (!singleExplicitFile) {
    if (failedCount == 0) {
      stdout.writeln(
          'Analyzed ${files.length} file${files.length == 1 ? '' : 's'}: no issues found.');
    } else {
      stderr.writeln(
          'Analyzed ${files.length} file${files.length == 1 ? '' : 's'}: $failedCount failed.');
    }
  }
  ui.detail(
      'Analysis finished in ${ui.formatDuration(totalWatch.elapsed)} (${files.length - failedCount}/${files.length} clean).');
  exitCode = worstExit;
}

Future<int> _analyzeOne(
  File input,
  List<String> dartFlags, {
  bool quietSuccess = false,
  String? progressLabel,
}) async {
  final ui = CliUi.current;
  final label = progressLabel ?? 'Analyzing ${input.path}';
  try {
    final result = ui.phase(
      'Compiling ${input.path}',
      () => compile(input.readAsStringSync(), file: input.path),
    );
    final directory = Directory.systemTemp.createTempSync('quds-analyze-');
    try {
      final (output, staged) = _temporaryDartTree(input, result, directory);
      final analyzeArgs =
          _withPackages(['analyze', ...dartFlags, output.path], input: input);
      ui.detail('Running: ${_dartExecutable()} ${analyzeArgs.join(' ')}');
      final analysis = await ui.spin(
        label,
        () => Process.run(_dartExecutable(), analyzeArgs),
      );
      if (!quietSuccess || analysis.exitCode != 0) {
        _writeQuds(analysis.stdout, analysis.stderr, staged.sourceMap,
            output.uri.pathSegments.last);
      }
      return analysis.exitCode;
    } finally {
      directory.deleteSync(recursive: true);
    }
  } on CompilerException catch (error) {
    ui.clearProgress();
    _reportCompilerError(error);
    return 65;
  } on FileSystemException catch (error) {
    ui.clearProgress();
    stderr.writeln(error.message);
    return 74;
  }
}

void _lint(List<String> arguments) {
  var strict = false;
  var fix = false;
  var jsonFormat = false;
  String? configPath;
  final targets = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--strict') {
      strict = true;
    } else if (arg == '--fix') {
      fix = true;
    } else if (arg == '--format=json') {
      jsonFormat = true;
    } else if (arg == '--format' && i + 1 < arguments.length) {
      final fmt = arguments[++i];
      if (fmt != 'json' && fmt != 'text') {
        stderr.writeln('Unknown --format value: $fmt (expected text or json)');
        exitCode = 64;
        return;
      }
      jsonFormat = fmt == 'json';
    } else if (arg == '--config' && i + 1 < arguments.length) {
      configPath = arguments[++i];
    } else if (arg.startsWith('--config=')) {
      configPath = arg.substring('--config='.length);
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for lint: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  final root = _packageRoot(Directory.current);
  final config = configPath != null
      ? QudsLintConfig.fromYaml(File(configPath).readAsStringSync(),
          strictOverride: strict)
      : QudsLintConfig.loadFor(root, strictOverride: strict);

  if (targets.isEmpty) {
    targets.add(Directory('lib').existsSync() ? 'lib' : '.');
  }
  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (target.endsWith('.quds')) files.add(File(target));
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  final findings = <QudsLintDiagnostic>[];
  var totalFixes = 0;
  var fixedFiles = 0;
  for (final file in files) {
    final src = file.readAsStringSync();
    if (fix) {
      final res = autoFixLintIssues(src, file: file.path, config: config);
      if (res.changed) {
        file.writeAsStringSync(res.source);
        totalFixes += res.appliedFixes.length;
        fixedFiles++;
        if (!jsonFormat) {
          for (final applied in res.appliedFixes) {
            stdout.writeln(
              'Fixed ${file.path}:${applied.line} [${applied.rule}] — ${applied.description}',
            );
          }
        }
      }
      findings.addAll(res.remainingDiagnostics);
    } else {
      findings.addAll(
        lintQudsSource(
          src,
          file: file.path,
          config: config,
        ),
      );
    }
  }
  if (jsonFormat) {
    final rich = [
      for (final d in findings)
        QudsRichDiagnostic(
          code: d.rule,
          severity: d.severity.name,
          message: d.message,
          span: SourceSpan(d.line, d.column, 1, file: d.file),
        ),
    ];
    stdout.writeln(formatRichDiagnosticsJson(rich));
    if (findings.isNotEmpty && config.strict) exitCode = 1;
    return;
  }
  for (final d in findings) {
    stdout.writeln(d);
  }
  if (fix && totalFixes > 0) {
    stdout.writeln(
        'Applied $totalFixes auto-fix(es) across $fixedFiles file(s).');
  }
  if (findings.isEmpty) {
    stdout.writeln('No lint issues found across ${files.length} file(s).');
  } else {
    stdout.writeln(
        '${findings.length} lint issue(s) found across ${files.length} file(s).');
    if (config.strict) exitCode = 1;
  }
}

void _lock(List<String> arguments) {
  var verify = false;
  var targetDir = '.';
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--verify' || arg == '--check') {
      verify = true;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for lock: $arg');
      stderr.writeln('Usage: quds lock [--verify] [dir]');
      exitCode = 64;
      return;
    } else {
      targetDir = arg;
    }
  }
  final root = Directory(targetDir).absolute;
  if (!root.existsSync()) {
    stderr.writeln('Directory not found: $targetDir');
    exitCode = 74;
    return;
  }
  final lockFile = File('${root.path}/quds.lock');
  if (verify) {
    if (!lockFile.existsSync()) {
      stderr.writeln(
          'No quds.lock found in ${root.path}. Run `quds lock` first.');
      exitCode = 1;
      return;
    }
    final expected = QudsLockfile.fromJsonString(lockFile.readAsStringSync());
    final issues = verifyQudsLockfile(root, expected);
    if (issues.isEmpty) {
      stdout.writeln(
        'Verified quds.lock (${expected.entries.length} file(s), root ${expected.rootDigest.substring(0, 12)}).',
      );
      return;
    }
    for (final issue in issues) {
      stderr.writeln('  - $issue');
    }
    stderr.writeln(
        'Lockfile verification failed (${issues.length} mismatch(es)).');
    exitCode = 1;
    return;
  }

  final generated = generateQudsLockfile(root);
  lockFile.writeAsStringSync('${generated.toJsonString()}\n');
  stdout.writeln(
    'Wrote ${lockFile.path} (${generated.entries.length} file(s), root ${generated.rootDigest.substring(0, 12)}).',
  );
}

void _audit(List<String> arguments) {
  var strict = false;
  var verifyLock = false;
  final targets = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--strict') {
      strict = true;
    } else if (arg == '--verify-lock') {
      verifyLock = true;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for audit: $arg');
      stderr
          .writeln('Usage: quds audit [--strict] [--verify-lock] [targets...]');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  if (targets.isEmpty) {
    targets.add(Directory('lib').existsSync() ? 'lib' : '.');
  }
  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open target: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (target.endsWith('.quds')) files.add(File(target));
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  final report = auditQudsFiles(files);
  stdout.write(report.formatSummary());

  if (verifyLock) {
    final root = _packageRoot(Directory.current);
    final lockFile = File('${root.path}/quds.lock');
    if (!lockFile.existsSync()) {
      stderr.writeln('quds.lock missing in ${root.path}.');
      exitCode = 1;
      return;
    }
    final expected = QudsLockfile.fromJsonString(lockFile.readAsStringSync());
    final issues = verifyQudsLockfile(root, expected);
    if (issues.isNotEmpty) {
      for (final issue in issues) {
        stderr.writeln('  [LOCK] $issue');
      }
      exitCode = 1;
      return;
    }
    stdout.writeln(
        'Lockfile verified: ${expected.entries.length} file(s) intact.');
  }

  if (strict && report.highRiskCount > 0) {
    exitCode = 1;
  }
}

Future<void> _test(List<String> arguments) async {
  final regexPatterns = <String>[];
  final plainPatterns = <String>[];
  var failFast = false;
  var enableAsserts = true;
  var reporter = 'compact';
  String? coveragePath;
  final targets = <String>[];

  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '-n' || arg == '--name') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing pattern for $arg');
        exitCode = 64;
        return;
      }
      regexPatterns.add(arguments[++i]);
    } else if (arg.startsWith('--name=')) {
      regexPatterns.add(arg.substring('--name='.length));
    } else if (arg == '-N' || arg == '--plain-name') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing substring for $arg');
        exitCode = 64;
        return;
      }
      plainPatterns.add(arguments[++i]);
    } else if (arg.startsWith('--plain-name=')) {
      plainPatterns.add(arg.substring('--plain-name='.length));
    } else if (arg == '--fail-fast') {
      failFast = true;
    } else if (arg == '--enable-asserts') {
      enableAsserts = true;
    } else if (arg == '--no-enable-asserts') {
      enableAsserts = false;
    } else if (arg == '--coverage') {
      coveragePath = 'coverage/lcov.info';
    } else if (arg.startsWith('--coverage=')) {
      coveragePath = arg.substring('--coverage='.length);
    } else if (arg == '-r' || arg == '--reporter') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      reporter = arguments[++i];
    } else if (arg.startsWith('--reporter=')) {
      reporter = arg.substring('--reporter='.length);
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for test: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }
  if (reporter != 'compact' && reporter != 'expanded') {
    stderr
        .writeln('Unknown reporter: $reporter (expected compact or expanded)');
    exitCode = 64;
    return;
  }
  for (final pattern in regexPatterns) {
    try {
      RegExp(pattern);
    } on FormatException catch (error) {
      stderr.writeln('Invalid --name regex "$pattern": ${error.message}');
      exitCode = 64;
      return;
    }
  }

  final explicitSingleFile =
      targets.length == 1 && FileSystemEntity.isFileSync(targets.first);
  if (targets.isEmpty) {
    if (Directory('test').existsSync()) {
      targets.add('test');
    } else {
      targets.add('.');
    }
  }

  final rootDir = _packageRoot(Directory.current);
  final isFlutterProject =
      _flutterPackage(File('${rootDir.path}/lib/main.quds'));
  final dartTestFiles = <String>[];
  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (isFlutterProject && target.endsWith('.dart')) {
        dartTestFiles.add(target);
        continue;
      }
      if (!target.endsWith('.quds')) {
        stderr.writeln('Expected a .quds file: $target');
        exitCode = 64;
        return;
      }
      final file = File(target);
      if (seen.add(file.absolute.path)) files.add(file);
    } else if (type == FileSystemEntityType.directory) {
      final collected = <File>[];
      _collectQudsFiles(Directory(target), collected, <String>{});
      final namedTests =
          collected.where((f) => f.path.endsWith('_test.quds')).toList();
      final selected = namedTests.isNotEmpty
          ? namedTests
          : collected.where((f) {
              final text = f.readAsStringSync();
              return RegExp(r'^(test|group)\s+"|^when\s+test\s*:',
                      multiLine: true)
                  .hasMatch(text);
            }).toList();
      for (final file in selected) {
        if (seen.add(file.absolute.path)) files.add(file);
      }
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  final hasFlutterDartTests = isFlutterProject &&
      (dartTestFiles.isNotEmpty ||
          targets.any((t) {
            final dir = Directory(t);
            return dir.existsSync() &&
                dir
                    .listSync(recursive: true)
                    .any((e) => e is File && e.path.endsWith('_test.dart'));
          }));
  Future<int> runFlutterDartTests() async {
    final flutterExe = _flutterExecutable();
    if (flutterExe == null) {
      stderr.writeln('Flutter was not found. Install Flutter and retry.');
      return 1;
    }
    final entryFile = File('${rootDir.path}/lib/main.quds');
    if (entryFile.existsSync()) {
      final built =
          _writeTree(entryFile, <String>{}, announce: false, flutter: true);
      if (!built) {
        return exitCode == 0 ? 65 : exitCode;
      }
    }
    final flutterArgs = <String>[
      'test',
      '-r',
      reporter,
      for (final p in regexPatterns) ...['--name', p],
      for (final p in plainPatterns) ...['--plain-name', p],
      ...dartTestFiles,
    ];
    final child = await Process.start(flutterExe, flutterArgs,
        mode: ProcessStartMode.inheritStdio);
    return await child.exitCode;
  }

  if (files.isEmpty && hasFlutterDartTests) {
    exitCode = await runFlutterDartTests();
    return;
  }
  if (files.isEmpty) {
    stderr.writeln('No test files found.');
    exitCode = 1;
    return;
  }

  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  var passedSuites = 0;
  var worstExit = 0;
  for (var i = 0; i < files.length; i++) {
    final input = files[i];
    if (!explicitSingleFile || reporter == 'expanded') {
      ui.clearProgress();
      stdout.writeln('==> ${input.path}');
    }
    final label = files.length == 1
        ? 'Running ${input.path}'
        : '[${i + 1}/${files.length}] Running ${input.path}';
    final code = await _runTestFile(
      input,
      regexPatterns: regexPatterns,
      plainPatterns: plainPatterns,
      failFast: failFast,
      enableAsserts: enableAsserts,
      reporter: reporter,
      progressLabel: label,
    );
    if (code == 0) {
      passedSuites++;
    } else {
      if (worstExit == 0) worstExit = code;
      if (failFast) break;
    }
  }
  ui.clearProgress();
  if (!explicitSingleFile || reporter == 'expanded') {
    stdout.writeln(
        '$passedSuites/${files.length} test file${files.length == 1 ? '' : 's'} passed.');
  }
  if (hasFlutterDartTests && (worstExit == 0 || !failFast)) {
    final flutterCode = await runFlutterDartTests();
    if (flutterCode != 0 && worstExit == 0) worstExit = flutterCode;
  }
  if (coveragePath != null && files.isNotEmpty) {
    final reports = <QudsFileCoverage>[];
    for (final f in files) {
      reports.add(await collectQudsFileCoverage(
        f.readAsStringSync(),
        filePath: f.path,
      ));
    }
    final outFile = writeLcovFile(reports, coveragePath);
    stdout.writeln('Wrote LCOV coverage -> ${outFile.path}');
    stdout.write(formatCoverageSummary(reports));
  }
  ui.detail(
      'Test run finished in ${ui.formatDuration(totalWatch.elapsed)} ($passedSuites/${files.length} suites passed).');
  exitCode = worstExit;
}

Iterable<Statement> _activeTestStatements(
    List<Statement> statements, SemanticModel semantics) sync* {
  for (final statement in statements) {
    if (semantics.skipped.contains(statement)) continue;
    if (statement is WhenStatement) {
      yield* _activeTestStatements(statement.body, semantics);
    } else {
      yield statement;
    }
  }
}

Future<int> _runTestFile(
  File input, {
  required List<String> regexPatterns,
  required List<String> plainPatterns,
  required bool failFast,
  required bool enableAsserts,
  String reporter = 'compact',
  String? progressLabel,
}) async {
  final ui = CliUi.current;
  final label = progressLabel ?? 'Running ${input.path}';
  try {
    final source = input.readAsStringSync();
    final isFlutterTest = _flutterPackage(input) &&
        (source.contains('package:flutter/') ||
            source.contains('package:flutter_test/'));
    final result = ui.phase(
      'Compiling ${input.path}',
      () => compile(source,
          file: input.path, testing: true, flutter: isFlutterTest),
    );
    if (isFlutterTest) {
      final flutterExe = _flutterExecutable();
      if (flutterExe == null) {
        stderr.writeln('Flutter was not found. Install Flutter and retry.');
        return 1;
      }
      final built = _writeTree(input, <String>{},
          announce: false, flutter: true, initial: result);
      if (!built) return exitCode == 0 ? 65 : exitCode;
      final root = _packageRoot(input.absolute.parent);
      final generated = _flutterGenerated(input, root);
      final activeTop =
          _activeTestStatements(result.program.statements, result.semantics)
              .toList();
      final hasMain = activeTop
          .whereType<FunctionDeclaration>()
          .any((f) => f.name == 'main');
      if (!hasMain) {
        final tests = activeTop.whereType<TestDeclaration>().toList();
        final calls = [
          for (final test in tests)
            '  await ${result.semantics.declarations[test]!.dartName}();',
        ].join('\n');
        final existing = generated.readAsStringSync();
        generated.writeAsStringSync(
            '$existing\nFuture<void> main() async {\n$calls\n}\n');
      }
      final flutterArgs = <String>[
        'test',
        '-r',
        reporter,
        for (final p in regexPatterns) ...['--name', p],
        for (final p in plainPatterns) ...['--plain-name', p],
        generated.path,
      ];
      ui.detail('Running: $flutterExe ${flutterArgs.join(' ')}');
      final run = await ui.spin(
        label,
        () => Process.run(flutterExe, flutterArgs, workingDirectory: root.path),
      );
      _writeQuds(run.stdout, run.stderr, result.sourceMap,
          generated.uri.pathSegments.last);
      return run.exitCode;
    }
    final activeTop =
        _activeTestStatements(result.program.statements, result.semantics)
            .toList();
    final tests = activeTop.whereType<TestDeclaration>().toList();
    final hasFilter = regexPatterns.isNotEmpty || plainPatterns.isNotEmpty;
    bool matchesName(String name) {
      for (final pattern in regexPatterns) {
        if (!RegExp(pattern).hasMatch(name)) return false;
      }
      for (final plain in plainPatterns) {
        if (!name.contains(plain)) return false;
      }
      return true;
    }

    final legacy = activeTop
        .whereType<FunctionDeclaration>()
        .where((function) =>
            (function.name == 'test' || function.name.startsWith('test')) &&
            function.parameters.isEmpty &&
            function.generator.isEmpty &&
            (!hasFilter || matchesName(function.name)))
        .toList();
    bool hasTest(TestDeclaration declaration) =>
        declaration.kind == 'test' ||
        declaration.body.whereType<TestDeclaration>().any(hasTest);
    if (!tests.any(hasTest) && legacy.isEmpty) {
      stderr.writeln('No tests found in ${input.path}');
      return 1;
    }
    // Use a separate driver so a source main() cannot bypass test discovery.
    // Only this appended bridge sees private generated test declarations.
    final occupied = result.semantics.declarations.values
        .expand((symbol) => [symbol.name, symbol.dartName])
        .toSet();
    var entry = 'qudsTestEntrypoint';
    var suffix = 0;
    while (occupied.contains(entry)) {
      entry = 'qudsTestEntrypoint${++suffix}';
    }
    final setup = StringBuffer();
    if (tests.isNotEmpty && failFast) {
      setup.writeln('  _qTestFailFast = true;');
    }
    if (tests.isNotEmpty && hasFilter) {
      final checks = <String>[
        for (final p in regexPatterns)
          'RegExp(${jsonEncode(p).replaceAll(r'$', r'\$')}).hasMatch(name)',
        for (final p in plainPatterns)
          'name.contains(${jsonEncode(p).replaceAll(r'$', r'\$')})',
      ];
      setup.writeln('  _qTestFilter = (name) => ${checks.join(' && ')};');
    }
    final calls = [
      ...tests.map((test) =>
          '  await ${result.semantics.declarations[test]!.dartName}();'),
      ...legacy.map((function) => '  ${function.isAsync ? 'await ' : ''}'
          '${result.semantics.declarations[function]!.dartName}();'),
    ].join('\n');
    // A raw failure count of 256 becomes a successful exit on POSIX.
    final status = tests.isNotEmpty ? '_qTestFailed == 0 ? 0 : 1' : '0';
    final projectPackageConfig = File(
        '${_packageRoot(input.absolute.parent).path}/.dart_tool/package_config.json');
    if (result.dart.contains('package:matcher/') &&
        _packageConfigPath() == null &&
        !projectPackageConfig.existsSync()) {
      stderr.writeln('Could not find the package config for matcher');
      return 1;
    }
    final directory = Directory.systemTemp.createTempSync('quds-test-');
    try {
      final (suite, staged) = _temporaryDartTree(input, result, directory);
      suite.writeAsStringSync('${staged.dart}\nFuture<int> $entry() async {\n'
          '$setup$calls\n  return $status;\n}\n');
      final suiteUri = jsonEncode(suite.uri.toString()).replaceAll(r'$', r'\$');
      final output = File('${directory.path}/main.dart')
        ..writeAsStringSync("import 'dart:io' as io;\n"
            'import $suiteUri as suite;\n'
            'Future<void> main() async {\n'
            '  io.exitCode = await suite.$entry();\n}\n');
      final runArgs = _withPackages(
          [if (enableAsserts) '--enable-asserts', output.path],
          input: input);
      ui.detail('Running: ${_dartExecutable()} ${runArgs.join(' ')}');
      final run = await ui.spin(
        label,
        () => Process.run(_dartExecutable(), runArgs),
      );
      _writeQuds(run.stdout, run.stderr, staged.sourceMap,
          suite.uri.pathSegments.last);
      return run.exitCode;
    } finally {
      directory.deleteSync(recursive: true);
    }
  } on CompilerException catch (error) {
    ui.clearProgress();
    _reportCompilerError(error);
    return 65;
  } on FileSystemException catch (error) {
    ui.clearProgress();
    stderr.writeln(error.message);
    return 74;
  }
}

Future<void> _format(List<String> arguments) async {
  var check = false;
  var outputMode = 'write';
  int? cliIndent;
  int? cliWidth;
  bool? cliSingleLineIf;
  var stdinQhtml = false;
  final targets = <String>[];

  int? parsePositiveInt(String flag, String raw) {
    final value = int.tryParse(raw);
    if (value == null || value < 1) {
      stderr.writeln('Invalid value for $flag: $raw');
      exitCode = 64;
      return null;
    }
    return value;
  }

  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--check' || arg == '--set-exit-if-changed') {
      check = true;
    } else if (arg == '--stdin-qhtml') {
      stdinQhtml = true;
    } else if (arg == '--stdout') {
      outputMode = 'show';
    } else if (arg == '-o' || arg == '--output') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      outputMode = arguments[++i];
    } else if (arg.startsWith('--output=')) {
      outputMode = arg.substring('--output='.length);
    } else if (arg == '--no-single-line-if') {
      cliSingleLineIf = false;
    } else if (arg == '--indent') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for --indent');
        exitCode = 64;
        return;
      }
      final parsed = parsePositiveInt('--indent', arguments[++i]);
      if (parsed == null) return;
      cliIndent = parsed;
    } else if (arg.startsWith('--indent=')) {
      final parsed =
          parsePositiveInt('--indent', arg.substring('--indent='.length));
      if (parsed == null) return;
      cliIndent = parsed;
    } else if (arg == '-l' || arg == '--width' || arg == '--line-length') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      final parsed = parsePositiveInt(arg, arguments[++i]);
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('--width=')) {
      final parsed =
          parsePositiveInt('--width', arg.substring('--width='.length));
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('--line-length=')) {
      final parsed = parsePositiveInt(
          '--line-length', arg.substring('--line-length='.length));
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('-l') && arg.length > 2) {
      final parsed = parsePositiveInt('-l', arg.substring(2));
      if (parsed == null) return;
      cliWidth = parsed;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for format: $arg');
      exitCode = 64;
      return;
    } else {
      targets.add(arg);
    }
  }

  QudsFormatConfig configForDir(Directory start) {
    var dir = start.absolute;
    while (true) {
      final manifest = File('${dir.path}${Platform.pathSeparator}quds.yaml');
      if (manifest.existsSync()) {
        try {
          return parseQudsFormatConfig(manifest.readAsStringSync());
        } catch (_) {
          return const QudsFormatConfig();
        }
      }
      final parent = dir.parent;
      if (parent.path == dir.path) return const QudsFormatConfig();
      dir = parent;
    }
  }

  if (!const {'write', 'show', 'none'}.contains(outputMode)) {
    stderr.writeln(
        'Invalid value for --output: $outputMode (expected write, show, or none)');
    exitCode = 64;
    return;
  }
  final toStdout = outputMode == 'show';
  final dryRun = outputMode == 'none' || check;

  if (stdinQhtml) {
    final cfg = configForDir(Directory.current);
    final source = await utf8.decoder.bind(stdin).join();
    final formatted = formatQhtml(
      source,
      indent: cliIndent ?? cfg.indent,
      width: cliWidth ?? cfg.width,
      singleLineIf: cliSingleLineIf ?? cfg.singleLineIf,
    );
    stdout.write(formatted);
    if (check && formatted != source) exitCode = 1;
    return;
  }

  if (targets.isEmpty) targets.add('.');

  final files = <File>[];
  final seen = <String>{};
  for (final target in targets) {
    final type = FileSystemEntity.typeSync(target);
    if (type == FileSystemEntityType.notFound) {
      stderr.writeln('Cannot open file: $target');
      exitCode = 74;
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (!target.endsWith('.quds') && !target.endsWith('.qhtml')) {
        stderr.writeln('Expected a .quds or .qhtml file: $target');
        exitCode = 64;
        return;
      }
      final file = File(target);
      final key = file.absolute.path;
      if (seen.add(key)) files.add(file);
    } else if (type == FileSystemEntityType.directory) {
      _collectQudsFiles(Directory(target), files, seen, includeQhtml: true);
    }
  }

  if (toStdout && files.length != 1) {
    stderr.writeln(
        '--stdout / --output=show requires a single .quds or .qhtml file.');
    exitCode = 64;
    return;
  }

  files.sort((a, b) => a.path.compareTo(b.path));
  var changed = 0;
  var hadError = false;
  final singleFileTarget =
      targets.length == 1 && FileSystemEntity.isFileSync(targets.first);

  final ui = CliUi.current;
  final formatWatch = Stopwatch()..start();
  for (var i = 0; i < files.length; i++) {
    final input = files[i];
    if (!toStdout) {
      ui.step(i + 1, files.length, 'Formatting ${input.path}');
    }
    try {
      final cfg = configForDir(input.parent);
      final indent = cliIndent ?? cfg.indent;
      final width = cliWidth ?? cfg.width;
      final singleLineIf = cliSingleLineIf ?? cfg.singleLineIf;
      final source = input.readAsStringSync();
      final String formatted;
      if (input.path.endsWith('.qhtml')) {
        formatted = formatQhtml(
          source,
          indent: indent,
          width: width,
          singleLineIf: singleLineIf,
        );
      } else {
        Parser(Lexer().tokenize(source, file: input.path)).parse();
        formatted = formatQuds(
          source,
          indent: indent,
          width: width,
          singleLineIf: singleLineIf,
        );
      }
      if (toStdout) {
        stdout.write(formatted);
        if (check && formatted != source) exitCode = 1;
        return;
      }
      final diff = formatted != source;
      if (dryRun) {
        if (diff) {
          ui.clearProgress();
          changed++;
          stdout.writeln('Unformatted ${input.path}');
        }
      } else {
        if (diff) {
          input.writeAsStringSync(formatted);
          changed++;
        }
        if (singleFileTarget || diff) {
          ui.clearProgress();
          stdout.writeln('Formatted ${input.path}');
        }
      }
    } on CompilerException catch (error) {
      ui.clearProgress();
      _reportCompilerError(error);
      hadError = true;
      exitCode = 65;
    } on FileSystemException catch (error) {
      ui.clearProgress();
      stderr.writeln(error.message);
      hadError = true;
      exitCode = 74;
    }
  }
  ui.clearProgress();
  if (!toStdout) {
    ui.detail(
        'Formatted ${files.length} file(s) ($changed changed) in ${ui.formatDuration(formatWatch.elapsed)}.');
  }

  if (hadError) return;
  if (check) {
    if (changed > 0) {
      exitCode = 1;
    }
    return;
  }
  if (!singleFileTarget) {
    stdout.writeln(
        'Formatted ${files.length} file${files.length == 1 ? '' : 's'} ($changed changed).');
  }
}

void _collectQudsFiles(
  Directory dir,
  List<File> out,
  Set<String> seen, {
  bool includeQhtml = false,
}) {
  const skipped = {
    '.git',
    '.dart_tool',
    '.quds_backup',
    '.quds_web',
    'build',
    'node_modules',
  };
  for (final entity in dir.listSync(followLinks: false)) {
    final name = entity.uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .lastOrNull;
    if (entity is Directory) {
      if (name != null && skipped.contains(name)) continue;
      _collectQudsFiles(entity, out, seen, includeQhtml: includeQhtml);
    } else if (entity is File &&
        (entity.path.endsWith('.quds') ||
            (includeQhtml && entity.path.endsWith('.qhtml')))) {
      final key = entity.absolute.path;
      if (seen.add(key)) out.add(entity);
    }
  }
}

Future<void> _create(List<String> arguments) async {
  if (arguments.length >= 2 && arguments[1] == '.') {
    await _createPlatforms(arguments.skip(2).toList());
    return;
  }
  if (arguments.length >= 2 &&
      (arguments[1] == 'web' || arguments[1] == 'api')) {
    final defaultMode =
        arguments[1] == 'api' ? QudsWebMode.apiOnly : QudsWebMode.full;
    await _webNewProject(
      arguments.skip(2).toList(),
      defaultMode: defaultMode,
      allowDefaultCurrentDir: false,
      commandLabel: 'quds create ${arguments[1]}',
    );
    return;
  }
  if (arguments.length >= 2 && arguments[1] == 'flutter') {
    if (arguments.length != 3) {
      stderr.writeln('Usage: quds create --f <name>');
      exitCode = 64;
      return;
    }
    await _createFlutter(arguments[2]);
    return;
  }
  var template = 'console';
  var force = false;
  var runPub = false;
  var withCodePush = false;
  String? name;
  String? webHost;
  int? webPort;
  String? webAppName;
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--f' || arg == '-f' || arg == '--flutter') {
      template = 'flutter';
    } else if (arg == '--codepush') {
      withCodePush = true;
      if (template == 'console') template = 'flutter';
    } else if (arg == '--web' || arg == '-w') {
      template = 'web';
    } else if (arg == '--api') {
      template = 'api';
    } else if (arg == '-t' || arg == '--template') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing template name for $arg');
        exitCode = 64;
        return;
      }
      template = arguments[++i];
    } else if (arg.startsWith('--template=')) {
      template = arg.substring('--template='.length);
    } else if (arg == '--port' && i + 1 < arguments.length) {
      webPort = int.tryParse(arguments[++i]);
    } else if (arg.startsWith('--port=')) {
      webPort = int.tryParse(arg.substring('--port='.length));
    } else if (arg == '--host' && i + 1 < arguments.length) {
      webHost = arguments[++i];
    } else if (arg.startsWith('--host=')) {
      webHost = arg.substring('--host='.length);
    } else if (arg == '--name' && i + 1 < arguments.length) {
      webAppName = arguments[++i];
    } else if (arg.startsWith('--name=')) {
      webAppName = arg.substring('--name='.length);
    } else if (arg == '--force') {
      force = true;
    } else if (arg == '--pub') {
      runPub = true;
    } else if (arg == '--no-pub') {
      runPub = false;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for create: $arg');
      exitCode = 64;
      return;
    } else if (name == null) {
      name = arg;
    } else {
      stderr.writeln(
          'Usage: quds create [--f | --codepush | --web | --api | -t <console|cli|package|flutter|web|api>] [--force] [--[no-]pub] <name>');
      exitCode = 64;
      return;
    }
  }
  if (name == null) {
    stderr.writeln('Usage: quds create <name>');
    stderr.writeln(
        '       quds create web <dir> [--port 8080] [--host 127.0.0.1] [--force]');
    stderr.writeln(
        '       quds create api <dir> [--port 8080] [--host 127.0.0.1] [--force]');
    stderr.writeln('       quds create --f <name> [--codepush]');
    stderr.writeln(
        '       quds create -t <console|cli|package|flutter|web|api> <name>');
    exitCode = 64;
    return;
  }
  if (!const {'console', 'cli', 'package', 'flutter', 'web', 'api'}
      .contains(template)) {
    stderr.writeln(
        'Unknown template: $template (expected console, cli, package, flutter, web, or api)');
    exitCode = 64;
    return;
  }
  if (template == 'web' || template == 'api') {
    await _webNewProject(
      [
        name,
        if (webHost != null) ...['--host', webHost],
        if (webPort != null) ...['--port', '$webPort'],
        if (webAppName != null) ...['--name', webAppName],
        if (force) '--force',
      ],
      defaultMode: template == 'api' ? QudsWebMode.apiOnly : QudsWebMode.full,
      allowDefaultCurrentDir: false,
      commandLabel: 'quds create $template',
    );
    return;
  }
  if (template == 'flutter') {
    await _createFlutter(name, withCodePush: withCodePush);
    return;
  }
  final directory = Directory(name);
  if (directory.existsSync() && !force) {
    stderr.writeln('Directory already exists: $name');
    exitCode = 73;
    return;
  }
  final pkgName = name
      .replaceAll('\\', '/')
      .split('/')
      .where((part) => part.isNotEmpty)
      .last
      .replaceAll('-', '_');
  directory.createSync(recursive: true);
  File('$name/quds.yaml').writeAsStringSync('language: 1.2\nname: $pkgName\n');
  File('$name/pubspec.yaml').writeAsStringSync(
      'name: $pkgName\nversion: 0.1.0\nenvironment:\n  sdk: ">=3.3.0 <4.0.0"\n');
  if (template == 'console') {
    File('$name/main.quds').writeAsStringSync('main():\n  print "$pkgName"\n');
  } else if (template == 'cli') {
    Directory('$name/bin').createSync(recursive: true);
    Directory('$name/lib').createSync(recursive: true);
    Directory('$name/test').createSync(recursive: true);
    File('$name/lib/$pkgName.quds')
        .writeAsStringSync('greet(who: String) -> String = "Hello, {who}!"\n');
    File('$name/bin/$pkgName.quds').writeAsStringSync('''
use package:$pkgName

main(args: List<String>):
  who = if args.isEmpty: "$pkgName" else: args.first
  print greet(who)
''');
    File('$name/test/${pkgName}_test.quds').writeAsStringSync('''
use package:$pkgName

test "greet formats name":
  expect(greet("Quds"), equals("Hello, Quds!"))
''');
  } else if (template == 'package') {
    Directory('$name/lib/src').createSync(recursive: true);
    Directory('$name/test').createSync(recursive: true);
    File('$name/lib/src/${pkgName}_base.quds').writeAsStringSync('''
class ${pkgName[0].toUpperCase()}${pkgName.substring(1)}Info:
  name: String
''');
    File('$name/lib/$pkgName.quds').writeAsStringSync('''
use package:$pkgName/src/${pkgName}_base
export package:$pkgName/src/${pkgName}_base

/// Returns a greeting from $pkgName.
greet(who: String) -> String = "Hello from $pkgName, {who}!"
''');
    File('$name/test/${pkgName}_test.quds').writeAsStringSync('''
use package:$pkgName

test "$pkgName public API":
  expect(greet("Quds"), equals("Hello from $pkgName, Quds!"))
''');
    File('$name/README.md').writeAsStringSync('''
# $pkgName

A Quds package.

- Run tests: `quds test`
- Build Dart files for dual Quds + Dart/Flutter publishing: `quds build --package`
''');
  }
  stdout.writeln('Created $name');
  if (runPub) {
    await _pubCommand(['get', '-C', directory.path]);
  }
}

Future<void> _createPlatforms(List<String> arguments) async {
  if (arguments
      .any((arg) => arg == '--overwrite' || arg == '--overwrite=true')) {
    stderr.writeln(
        'create . preserves existing project files; --overwrite is not supported.');
    exitCode = 64;
    return;
  }
  final flutter = _flutterExecutable();
  if (flutter == null) {
    stderr.writeln('Flutter was not found. Install Flutter and retry.');
    exitCode = 1;
    return;
  }
  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  final root = Directory.current;
  final spec = File('${root.path}/pubspec.yaml');
  String? updatedSpec;
  String? name;
  if (spec.existsSync()) {
    try {
      final editor = YamlEditor(spec.readAsStringSync());
      final values = editor.parseAt([]).value as Map;
      name = values['name'] as String?;
      final dependencies = values['dependencies'];
      if (dependencies == null) {
        editor.update(['dependencies'], <String, Object?>{});
      }
      if (dependencies != null && dependencies is! Map) {
        throw FormatException('dependencies must be a mapping');
      }
      if (dependencies is! Map ||
          dependencies['flutter'] is! Map ||
          dependencies['flutter']['sdk'] != 'flutter') {
        editor.update(['dependencies', 'flutter'], {'sdk': 'flutter'});
      }
      updatedSpec = editor.toString();
    } catch (error) {
      stderr.writeln('Cannot update pubspec.yaml: $error');
      exitCode = 65;
      return;
    }
  }
  final saved = <String, List<int>?>{
    for (final path in [
      'pubspec.yaml',
      'pubspec.lock',
      'quds.yaml',
      'lib/main.dart',
      'test/widget_test.dart'
    ])
      path: File('${root.path}/$path').existsSync()
          ? File('${root.path}/$path').readAsBytesSync()
          : null,
  };
  final forwarded =
      arguments.where((arg) => arg != '--pub' && arg != '--no-pub').toList();
  if (name != null &&
      !arguments.any(
          (a) => a == '--project-name' || a.startsWith('--project-name='))) {
    forwarded.addAll(['--project-name', name]);
  }
  final result = await ui.spin(
    'Running flutter create (adding platforms)',
    () => Process.run(flutter, ['create', ...forwarded, '--no-pub', '.']),
  );
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  for (final entry in saved.entries) {
    final file = File('${root.path}/${entry.key}');
    if (entry.value != null) {
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(entry.value!);
    } else if ({'lib/main.dart', 'test/widget_test.dart'}.contains(entry.key) &&
        file.existsSync()) {
      file.deleteSync();
    }
  }
  if (result.exitCode != 0) {
    exitCode = result.exitCode;
    return;
  }
  if (updatedSpec != null) spec.writeAsStringSync(updatedSpec);
  final entry = File('${root.path}/lib/main.quds');
  if (!entry.existsSync()) {
    entry.parent.createSync(recursive: true);
    entry.writeAsStringSync(flutterApp);
  }
  final configuration = File('${root.path}/quds.yaml');
  if (!configuration.existsSync()) {
    configuration.writeAsStringSync('language: 1.2\n');
  }
  _ignoreGenerated(root.path);
  if (!arguments.contains('--no-pub')) {
    final resolved = await ui.spin(
      'Running flutter pub get',
      () => Process.run(flutter, ['pub', 'get']),
    );
    stdout.write(resolved.stdout);
    stderr.write(resolved.stderr);
    if (resolved.exitCode != 0) {
      exitCode = resolved.exitCode;
      return;
    }
  }
  stdout.writeln('Flutter platforms configured. Run: quds run -d <device>');
  ui.done('Flutter platform setup complete', elapsed: totalWatch.elapsed);
}

Future<void> _createFlutter(String name, {bool withCodePush = false}) async {
  if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
    stderr.writeln(
        'A Flutter project name must start with a letter and use only lowercase letters, digits, and underscores: $name');
    exitCode = 64;
    return;
  }
  if (Directory(name).existsSync()) {
    stderr.writeln('Directory already exists: $name');
    exitCode = 73;
    return;
  }
  final flutter = _flutterExecutable();
  if (flutter == null) {
    stderr.writeln('Flutter was not found. Install Flutter and retry.');
    exitCode = 1;
    return;
  }
  final ui = CliUi.current;
  final totalWatch = Stopwatch()..start();
  final created = await ui.spin(
    'Running flutter create $name',
    () => Process.run(flutter, ['create', name]),
  );
  stdout.write(created.stdout);
  stderr.write(created.stderr);
  if (created.exitCode != 0) {
    exitCode = created.exitCode;
    return;
  }
  final mainDart = File('$name/lib/main.dart');
  if (mainDart.existsSync()) mainDart.deleteSync();
  final widgetTest = File('$name/test/widget_test.dart');
  if (widgetTest.existsSync()) widgetTest.deleteSync();
  Directory('$name/lib').createSync(recursive: true);

  if (withCodePush) {
    final keys = generateEd25519KeyPair();
    Directory('$name/.quds_secrets').createSync(recursive: true);
    File('$name/.quds_secrets/codepush.key')
        .writeAsStringSync('${keys.seedBase64Url}\n');
    File('$name/.quds_secrets/codepush.pub')
        .writeAsStringSync('${keys.publicKeyBase64Url}\n');

    final otaDir = Directory('$name/ota')..createSync(recursive: true);
    const starterOta = '''
use quds:ui as ui

render(data: Map) -> Map:
  qty = data["qty"] ?? 1
  return ui.page(
    title: "Quds CodePush App",
    body: ui.column(
      padding: 16,
      gap: 12,
      children: [
        ui.banner(title: "Live OTA Ready!", tone: "accent"),
        ui.card(
          title: "Starter Screen",
          subtitle: "Count: {qty}",
          trailing: ui.button(label: "+1", primary: true, onTap: "inc"),
        ),
      ],
    ),
  )

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "inc":
    data["qty"] = (data["qty"] ?? 1) + 1
  return data
''';
    File('${otaDir.path}/app.quds').writeAsStringSync(starterOta);
    final baselineBundle = QbcBundle.compileFromSources(
      entryPoint: 'app.quds',
      files: {'app.quds': starterOta},
      metadata: {'appId': name, 'version': '1.0.0'},
    );
    final baselineBytes =
        QbcCodec.encodeBundle(baselineBundle, signingSeed: keys.seed);
    Directory('$name/assets/ota').createSync(recursive: true);
    File('$name/assets/ota/baseline.qbc').writeAsBytesSync(baselineBytes);

    File('$name/lib/main.quds').writeAsStringSync('''
use package:flutter/material.dart
use package:quds_codepush_flutter/quds_codepush_flutter.dart

main():
  runApp:
    QudsCodePushApp.quick:
      appId: "$name"
      serverUrl: "http://127.0.0.1:8790"
      trustedPublicKey: "${keys.publicKeyBase64Url}"
      baselineAsset: "assets/ota/baseline.qbc"
      title: "$name"
''');
    File('$name/quds.yaml').writeAsStringSync('''
language: 1.2
name: $name
codepush:
  app: $name
  channel: prod
  server: http://127.0.0.1:8790
  ota_dir: ota
  entry: app.quds
  baseline: assets/ota/baseline.qbc
  sign_key: .quds_secrets/codepush.key
  pub_key: .quds_secrets/codepush.pub
''');
    final pubspecFile = File('$name/pubspec.yaml');
    if (pubspecFile.existsSync()) {
      var pubspec = pubspecFile.readAsStringSync();
      final root = await _compilerRoot();
      final localPkgDir = root == null
          ? null
          : Directory('${root.path}/packages/quds_codepush_flutter');
      final depLine = localPkgDir != null && localPkgDir.existsSync()
          ? '  quds_codepush_flutter:\n    path: ${localPkgDir.path.replaceAll('\\', '/')}\n'
          : '  quds_codepush_flutter: ^0.1.0\n';
      if (!pubspec.contains('quds_codepush_flutter:')) {
        pubspec = pubspec.replaceFirst(
          'dependencies:\n',
          'dependencies:\n$depLine',
        );
      }
      if (!pubspec.contains('assets/ota/baseline.qbc')) {
        pubspec = pubspec.replaceFirst(
          'uses-material-design: true',
          'uses-material-design: true\n  assets:\n    - assets/ota/baseline.qbc',
        );
      }
      pubspecFile.writeAsStringSync(pubspec);
    }
    _ignoreGenerated(name, extraEntries: const ['.quds_secrets/']);
    stdout.writeln('Created CodePush-ready Quds Flutter project $name');
    stdout.writeln('  1. Edit live OTA screen:  $name/ota/app.quds');
    stdout.writeln('  2. Rebuild baseline .qbc: cd $name && quds push bundle');
    stdout.writeln(
        '  3. Push OTA update:       cd $name && quds push release --version 1.0.1');
    ui.done(
      'Created CodePush-ready Flutter project $name',
      elapsed: totalWatch.elapsed,
    );
    return;
  }

  File('$name/lib/main.quds').writeAsStringSync(flutterApp);
  File('$name/quds.yaml').writeAsStringSync('language: 1.2\nname: $name\n');
  _ignoreGenerated(name);
  stdout.writeln('Created Flutter project $name');
  stdout.writeln('Run it with: quds run $name/lib/main.quds');
  ui.done('Created Flutter project $name', elapsed: totalWatch.elapsed);
}

void _ignoreGenerated(String name, {List<String> extraEntries = const []}) {
  final ignore = File('$name/.gitignore');
  final entries = ['.dart_tool/', ...extraEntries];
  var text = ignore.existsSync() ? ignore.readAsStringSync() : '';
  for (final entry in entries) {
    if (text.contains(entry)) continue;
    final separator = text.isEmpty || text.endsWith('\n') ? '' : '\n';
    text = '$text$separator$entry\n';
  }
  ignore.writeAsStringSync(text);
}

bool _flutterPackage(File input) => packageUsesFlutter(input.path);

String _flutterPlatform(List<String> arguments,
    {String? buildTarget, String? device}) {
  if (buildTarget == 'web') return 'web';
  for (var index = 0; index < arguments.length; index++) {
    final option = arguments[index];
    if ((option == '-d' || option == '--device-id') &&
        index + 1 < arguments.length) {
      device = arguments[++index];
    } else if (option.startsWith('--device-id=')) {
      device = option.substring(12);
    } else if (option.startsWith('-d') &&
        !option.startsWith('--') &&
        option.length > 2) {
      device = option.substring(2);
    }
  }
  return {'chrome', 'edge', 'web-server'}.contains(device) ? 'web' : 'flutter';
}

class _FlutterPreparation {
  const _FlutterPreparation(this.root, this.target, this.relative, this.build,
      this.snapshot, this.failureCode, this.error, this.files);
  final Directory root;
  final File target;
  final String relative;
  final bool Function() build;
  final String Function() snapshot;
  final int Function() failureCode;
  final String? Function() error;
  final List<String> Function() files;
}

_FlutterPreparation _prepareFlutter(File input,
    {bool guardMain = true,
    String targetPlatform = 'flutter',
    void Function(String)? onProgress}) {
  final root = _packageRoot(input.absolute.parent);
  final origin = input.absolute.path;
  final target = _flutterGenerated(input, root);
  final relative = _relativePosix(root, target);
  final tracked = <String>{origin};
  final compiledCache = <String, (String, Compilation)>{};
  late String Function() currentSources;
  var buildFailure = 65;
  String? lastError;
  var lastFiles = <String>[];
  void report(Object error) {
    lastError = '$error';
    stderr.writeln(error);
  }

  String displaySource(File file) {
    final full = file.absolute.path;
    if (_isUnderDirectory(full, root.path)) return _relativePosix(root, file);
    final info = packageFileInfo(full, packageConfigFrom: origin);
    if (info != null) return 'package:${info.name}/${info.relativeInsideLib}';
    return full;
  }

  bool build() {
    final saved = exitCode;
    exitCode = 0;
    buildFailure = 65;
    lastError = null;
    try {
      // Validate the entire dependency graph before touching running output.
      final plan = <(File, Compilation)>[];
      final seen = <String>{};
      void prepare(File file) {
        final path = file.absolute.uri.normalizePath().toFilePath();
        if (!seen.add(path)) return;
        tracked.add(path);
        final cached = compiledCache[path];
        final Compilation compiled;
        if (cached != null &&
            cached.$1 == _stamp({...cached.$2.dependencies, path}.toList())) {
          compiled = cached.$2;
        } else {
          onProgress?.call('Quds: compiling ${displaySource(file)}...');
          final before = currentSources();
          compiled = compile(
            file.readAsStringSync(),
            file: path,
            targetPlatform: targetPlatform,
            flutter: true,
            packageConfigFrom: origin,
          );
          tracked
              .addAll(compiled.dependencies.where((p) => p.endsWith('.quds')));
          if (before == currentSources()) {
            compiledCache[path] =
                (_stamp({...compiled.dependencies, path}.toList()), compiled);
          }
        }
        plan.add((file, compiled));
        for (final dependency in compiled.dependencies) {
          if (dependency.endsWith('.quds')) prepare(File(dependency));
        }
      }

      prepare(input);
      for (final (file, _) in plan) {
        final output =
            _outputFileForRoot(file, root, flutter: true, configOrigin: origin);
        if (output.existsSync() &&
            !output.readAsStringSync().startsWith(_generatedHeader)) {
          report('Refusing to overwrite non-generated file: ${output.path}');
          buildFailure = 73;
          return false;
        }
      }
      onProgress?.call(
          'Quds: emitting ${plan.length} generated Dart file(s) -> .dart_tool/quds/out/...');
      final artifactRoot = Directory(_join(root.path, '.dart_tool/quds/out'));
      for (final (file, compiled) in plan) {
        final output =
            _outputFileForRoot(file, root, flutter: true, configOrigin: origin);
        if (!_emitGenerated(
          file,
          compiled,
          announce: false,
          destination: output,
          artifactRoot: artifactRoot,
          projectRoot: root,
          configOrigin: origin,
          flutter: true,
        )) {
          buildFailure = exitCode == 0 ? 65 : exitCode;
          return false;
        }
      }
      final main = plan.first.$2;
      final generated = target.readAsStringSync();
      if (guardMain && main.sourceMap != null) {
        final marker = '.dart_tool/quds/out/';
        final idx = relative.indexOf(marker);
        final suffix = idx >= 0 ? relative.substring(idx) : relative;
        target.writeAsStringSync(
            _guardGeneratedMain(generated, main.sourceMap!, suffix));
      }
      tracked.addAll(seen);
      lastFiles = seen.toList();
      return true;
    } on CompilerException catch (error) {
      report(error);
      return false;
    } on FileSystemException catch (error) {
      report(error);
      buildFailure = 74;
      return false;
    } finally {
      exitCode = saved;
    }
  }

  String snapshot() {
    final paths = <String>{...tracked};
    void scan(Directory directory) {
      if (!directory.existsSync()) return;
      for (final entity in directory.listSync(followLinks: false)) {
        if (entity is Directory) {
          final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
          if (!{'.git', '.dart_tool', '.quds_backup', 'build', 'quds_gen'}
              .contains(name)) {
            scan(entity);
          }
        } else if (entity is File && entity.path.endsWith('.quds')) {
          paths.add(entity.absolute.path);
        }
      }
    }

    scan(root);
    return _stamp(paths.toList());
  }

  currentSources = snapshot;
  return _FlutterPreparation(root, target, relative, build, snapshot,
      () => buildFailure, () => lastError, () => lastFiles);
}

final _debugFlutterGraphs = <String, _FlutterPreparation>{};

Future<void> _runFlutter(File input, List<String> arguments,
    {String? buildTarget}) async {
  if (arguments.any((arg) =>
      (arg.startsWith('-t') && !arg.startsWith('--')) ||
      {'-t', '--target', '--machine', '--no-machine'}
          .contains(arg.split('=').first))) {
    stderr.writeln(
        'Quds controls the generated target and machine protocol. Use a .quds entry point.');
    exitCode = 64;
    return;
  }
  final modes = arguments
      .where((arg) => {'--debug', '--profile', '--release'}.contains(arg))
      .toSet();
  if (modes.length > 1) {
    stderr.writeln('Choose one of --debug, --profile or --release.');
    exitCode = 64;
    return;
  }
  final live = !arguments.contains('--release') &&
      !arguments.contains('--profile') &&
      !arguments.contains('--no-hot');
  final flutter = _flutterExecutable();
  if (flutter == null) {
    stderr.writeln('Flutter was not found. Install Flutter and retry.');
    exitCode = 1;
    return;
  }
  final actionLabel = buildTarget == null
      ? 'Flutter run${arguments.isEmpty ? '' : ' (${arguments.join(' ')})'}'
      : 'Flutter build $buildTarget${arguments.isEmpty ? '' : ' (${arguments.join(' ')})'}';
  stdout.writeln('Quds: preparing $actionLabel...');
  final prepared = _prepareFlutter(
    input,
    targetPlatform: _flutterPlatform(arguments, buildTarget: buildTarget),
    onProgress: stdout.writeln,
  );
  final root = prepared.root;
  final relative = prepared.relative;
  final build = prepared.build;
  final snapshot = prepared.snapshot;
  final initialSnapshot = snapshot();
  if (!build()) {
    exitCode = prepared.failureCode();
    return;
  }
  stdout.writeln('Built $relative');
  final launchArgs = [
    if (buildTarget == null) 'run' else ...['build', buildTarget],
    '-t',
    relative,
    ...arguments,
  ];
  stdout.writeln('Quds: launching flutter ${launchArgs.join(' ')}...');
  if (!live || buildTarget != null) {
    final process = await Process.start(flutter, launchArgs,
        workingDirectory: root.path,
        environment: desktopLaunchEnvironment(Platform.environment),
        includeParentEnvironment: false,
        mode: ProcessStartMode.inheritStdio);
    exitCode = await process.exitCode;
    return;
  }
  final process = await Process.start(
    flutter,
    ['run', '--machine', '-t', relative, ...arguments],
    workingDirectory: root.path,
    environment: desktopLaunchEnvironment(Platform.environment),
    includeParentEnvironment: false,
  );
  var terminal = stdin.hasTerminal;
  var echo = true;
  var line = true;
  if (terminal) {
    try {
      echo = stdin.echoMode;
      line = stdin.lineMode;
    } on StdinException {
      terminal = false;
    }
  }
  final interrupt = ProcessSignal.sigint
      .watch()
      .listen((_) => process.kill(ProcessSignal.sigint));
  try {
    if (terminal) {
      stdin.echoMode = false;
      stdin.lineMode = false;
    }
    exitCode = await FlutterLiveSession(
            process: process,
            snapshot: snapshot,
            build: build,
            input: stdin,
            initialSnapshot: initialSnapshot)
        .run();
  } finally {
    await interrupt.cancel();
    if (terminal) {
      try {
        stdin.echoMode = echo;
        stdin.lineMode = line;
      } on StdinException {
        // The controlling terminal can close before raw mode is restored.
      }
    }
  }
}

/// Renames generated `main` and reports an escaped error on the Quds line.
///
/// The new `main` is appended, so the lines already recorded in [sourceMap]
/// stay where they are.
String _guardGeneratedMain(String dart, String sourceMap, String suffix) {
  const ignore = '// ignore_for_file: type=lint\n';
  if (!dart.contains(ignore)) return dart;
  final entry = RegExp(r'^(void|Future<void>) main\(([^)]*)\)( async)? \{',
      multiLine: true);
  final match = entry.firstMatch(dart);
  if (match == null) return dart;
  final renamed = dart.replaceFirst(
      entry, '${match[1]} _qMain(${match[2]})${match[3] ?? ''} {');
  final parameters = match[2]!.trim();
  final names = parameters.isEmpty
      ? const <String>[]
      : [
          for (final part in parameters.split(','))
            part.trim().split(RegExp(r'\s+')).last
        ];
  final invoke = names.isEmpty ? '_qMain' : '() => _qMain(${names.join(', ')})';
  final positions = SourcePositions.parse(sourceMap);
  final entries = StringBuffer();
  var first = true;
  for (final entry in positions.byGeneratedLine.entries) {
    if (!first) entries.write(', ');
    first = false;
    final hit = entry.value;
    entries
        .write('${entry.key}: ${jsonEncode('${hit.$1}:${hit.$2}:${hit.$3}')}');
  }
  final withImport = renamed.replaceFirst(
    ignore,
    "import 'dart:async'; // ignore_for_file: type=lint\n",
  );
  final flutter = withImport.contains("package:flutter/");
  final hook = flutter
      ? "FlutterError.onError = (details) { print(details.exceptionAsString()); print(_qMap('\${details.stack}')); }; "
      : '';
  return '''$withImport

const _qLines = <int, String>{$entries};
String _qMap(String stack) {
  final pattern = RegExp(r'([\\w./:+\\-]+\\.dart):(\\d+):(\\d+)');
  return stack.replaceAllMapped(pattern, (match) {
    final path = match[1]!;
    if (!path.endsWith(${jsonEncode(suffix)})) return match[0]!;
    return _qLines[int.parse(match[2]!)] ?? match[0]!;
  });
}

void main(${parameters.isEmpty ? '' : parameters}) {
  $hook runZonedGuarded($invoke, (error, stack) {
    print(error);
    print(_qMap('\$stack'));
  });
}
''';
}

File _flutterGenerated(File input, Directory root) {
  var relative = _relativePosix(root, input.absolute);
  if (relative.endsWith('.quds')) {
    relative = '${relative.substring(0, relative.length - 5)}.dart';
  } else {
    relative = '$relative.dart';
  }
  return File(_join(root.path, '.dart_tool/quds/out/$relative'));
}

String _relativeGeneratedUri(Directory from, File to) {
  final left = from.absolute.uri
      .normalizePath()
      .pathSegments
      .where((s) => s.isNotEmpty)
      .toList();
  final right = to.absolute.uri
      .normalizePath()
      .pathSegments
      .where((s) => s.isNotEmpty)
      .toList();
  var shared = 0;
  while (shared < left.length &&
      shared < right.length &&
      (Platform.isWindows
          ? left[shared].toLowerCase() == right[shared].toLowerCase()
          : left[shared] == right[shared])) {
    shared++;
  }
  return [...List.filled(left.length - shared, '..'), ...right.skip(shared)]
      .map((s) => s == '..' ? s : Uri.encodeComponent(s))
      .join('/');
}

String _relativePosix(Directory root, File file) {
  final rootCanon = _canonicalPathCli(root.path);
  final fileCanon = _canonicalPathCli(file.absolute.path);
  final prefix = rootCanon.endsWith('/') ? rootCanon : '$rootCanon/';
  final matches = Platform.isWindows
      ? fileCanon.toLowerCase().startsWith(prefix.toLowerCase())
      : fileCanon.startsWith(prefix);
  if (matches) return fileCanon.substring(prefix.length);
  return fileCanon;
}

String _join(String root, String relative) {
  final tail = relative.replaceAll('/', Platform.pathSeparator);
  if (root.endsWith(Platform.pathSeparator)) return '$root$tail';
  return '$root${Platform.pathSeparator}$tail';
}

String? _flutterExecutable() {
  final found = commandOnPath('flutter');
  if (found != null) return found;
  final root = Platform.environment['FLUTTER_ROOT'];
  final home = homeDirectory();
  final executable = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final candidates = [
    if (root != null && root.isNotEmpty) '$root/bin/$executable',
    if (home != null && home.isNotEmpty)
      '$home/development/flutter/bin/$executable',
    if (home != null && home.isNotEmpty) '$home/flutter/bin/$executable',
    '/snap/bin/flutter',
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) return path;
  }
  return null;
}

Future<void> _pub(String command, List<String> arguments) async {
  var rest = arguments.skip(1).toList();
  if (command == 'add') {
    final atSpec = RegExp(r'^([a-zA-Z][a-zA-Z0-9_]*)@(.+)$');
    rest = [
      for (final arg in rest)
        if (!arg.startsWith('-') && !arg.contains(':') && atSpec.hasMatch(arg))
          '${atSpec.firstMatch(arg)!.group(1)}:${atSpec.firstMatch(arg)!.group(2)}'
        else
          arg,
    ];
  }
  await _pubCommand([command, ...rest]);
}

Future<void> _flutterCommand(List<String> arguments) async {
  if (arguments.isEmpty) {
    stderr.writeln('Usage: quds flutter <arguments>');
    exitCode = 64;
    return;
  }
  final executable = _flutterExecutable();
  if (executable == null) {
    stderr.writeln('Flutter was not found. Install Flutter and retry.');
    exitCode = 1;
    return;
  }
  final child = await Process.start(executable, arguments,
      mode: ProcessStartMode.inheritStdio);
  exitCode = await child.exitCode;
}

Future<void> _pubCommand(List<String> arguments) async {
  var directory = Directory.current.path;
  for (var i = 0; i < arguments.length; i++) {
    final arg = arguments[i];
    if ((arg == '-C' || arg == '--directory') && i + 1 < arguments.length) {
      directory = arguments[++i];
    } else if (arg.startsWith('-C') && arg.length > 2) {
      directory = arg.substring(2);
    } else if (arg.startsWith('--directory=')) {
      directory = arg.substring(12);
    }
  }
  final flutter = _flutterPackage(File('$directory/_pub.quds'));
  final executable = flutter ? _flutterExecutable() : _dartExecutable();
  if (executable == null) {
    stderr.writeln('Flutter was not found. Install Flutter and retry.');
    exitCode = 1;
    return;
  }
  final tool = flutter ? 'flutter' : 'dart';
  CliUi.current.status('Running $tool pub ${arguments.join(' ')}...');
  final result = await Process.start(executable, ['pub', ...arguments],
      mode: ProcessStartMode.inheritStdio);
  exitCode = await result.exitCode;
}

Future<void> _doc(List<String> arguments) async {
  final testing = arguments.length >= 2 && arguments[1] == 'test';
  final html = arguments.length >= 2 && arguments[1] == 'html';
  if (testing || html) {
    final path = arguments.length >= 3 ? arguments[2] : null;
    final destination = html && arguments.length == 4 ? arguments[3] : null;
    if (path == null ||
        !path.endsWith('.quds') ||
        (html && (destination == null || !destination.endsWith('.html')))) {
      stderr.writeln(testing
          ? 'Usage: quds doc test <input.quds>'
          : 'Usage: quds doc html <input.quds> <output.html>');
      exitCode = 64;
      return;
    }
    final input = File(path);
    try {
      if (testing) {
        _docTest(input);
      } else {
        _docHtml(input, File(destination!));
      }
    } on CompilerException catch (error) {
      _reportCompilerError(error);
      exitCode = 65;
    } on FileSystemException catch (error) {
      stderr.writeln(error.message);
      exitCode = 74;
    }
    return;
  }

  String? outputPath;
  String? target;
  var serve = false;
  var port = 8088;
  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '-o' || arg == '--output') {
      if (i + 1 >= arguments.length) {
        stderr.writeln('Missing value for $arg');
        exitCode = 64;
        return;
      }
      outputPath = arguments[++i];
    } else if (arg.startsWith('--output=')) {
      outputPath = arg.substring('--output='.length);
    } else if (arg == '--serve') {
      serve = true;
    } else if (arg == '--port' && i + 1 < arguments.length) {
      port = int.tryParse(arguments[++i]) ?? 8088;
    } else if (arg.startsWith('--port=')) {
      port = int.tryParse(arg.substring('--port='.length)) ?? 8088;
    } else if (arg.startsWith('-')) {
      stderr.writeln('Unknown option for doc: $arg');
      exitCode = 64;
      return;
    } else if (target == null) {
      target = arg;
    } else {
      stderr.writeln(
          'Usage: quds doc [--serve] [--port <n>] [-o/--output <path>] <input.quds|dir>');
      exitCode = 64;
      return;
    }
  }
  target ??= Directory('lib').existsSync() ? 'lib' : '.';
  final type = FileSystemEntity.typeSync(target);
  if (type == FileSystemEntityType.notFound) {
    stderr.writeln('Cannot open file: $target');
    exitCode = 74;
    return;
  }
  try {
    if (serve) {
      final files = <File>[];
      if (type == FileSystemEntityType.file) {
        files.add(File(target));
      } else {
        _collectQudsFiles(Directory(target), files, <String>{});
      }
      files.sort((a, b) => a.path.compareTo(b.path));
      final siteDir = Directory(outputPath ?? 'doc/api');
      generateSearchableDocSite(files, siteDir);
      final server = await serveDocSite(siteDir, port: port);
      stdout.writeln(
          'Serving Quds searchable docs (${files.length} file(s)) at http://${server.address.address}:${server.port}/');
      stdout.writeln('Press Ctrl+C to stop.');
      await ProcessSignal.sigint.watch().first;
      await server.close(force: true);
      return;
    }
    if (type == FileSystemEntityType.file) {
      if (!target.endsWith('.quds')) {
        stderr.writeln('Usage: quds doc [-o/--output <path>] <input.quds|dir>');
        exitCode = 64;
        return;
      }
      final input = File(target);
      if (outputPath != null) {
        _docHtml(input, File(outputPath));
        return;
      }
      _printFileDocs(input);
      return;
    }
    final files = <File>[];
    _collectQudsFiles(Directory(target), files, <String>{});
    files.sort((a, b) => a.path.compareTo(b.path));
    if (files.isEmpty) {
      stdout.writeln('No .quds files found.');
      return;
    }
    if (outputPath != null) {
      final outDir = Directory(outputPath)..createSync(recursive: true);
      final base = Directory(target).absolute.uri.normalizePath().toFilePath();
      final prefix = base.endsWith(Platform.pathSeparator)
          ? base
          : '$base${Platform.pathSeparator}';
      for (final file in files) {
        var rel = file.absolute.uri.normalizePath().toFilePath();
        if (rel.startsWith(prefix)) rel = rel.substring(prefix.length);
        final htmlRel = rel.endsWith('.quds')
            ? '${rel.substring(0, rel.length - 5)}.html'
            : '$rel.html';
        _docHtml(file, File('${outDir.path}${Platform.pathSeparator}$htmlRel'));
      }
      return;
    }
    for (final file in files) {
      _printFileDocs(file);
    }
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  }
}

void _printFileDocs(File input) {
  final lines = input.readAsLinesSync();
  final docs = <String>[];
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].trimLeft().startsWith('///')) continue;
    final comment = lines[i].trimLeft().substring(3).trim();
    final next = i + 1 < lines.length ? lines[i + 1].trim() : '';
    docs.add(next.isEmpty ? comment : '$next — $comment');
  }
  stdout.write(docs.isEmpty ? '' : '${docs.join('\n')}\n');
}

void _docHtml(File input, File output) {
  final lines = input.readAsLinesSync();
  final title = _escape(input.uri.pathSegments.last);
  final buffer = StringBuffer()
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html><head><meta charset="utf-8"><title>$title</title></head>')
    ..writeln('<body>')
    ..writeln('<h1>$title</h1>');
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].trimLeft().startsWith('///')) continue;
    final comment = lines[i].trimLeft().substring(3).trim();
    final next = i + 1 < lines.length ? lines[i + 1].trim() : '';
    if (next.isNotEmpty && !next.startsWith('///')) {
      buffer.writeln('<h2>${_escape(next)}</h2>');
    }
    buffer.writeln('<p>${_escape(comment)}</p>');
  }
  buffer.writeln('</body></html>');
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(buffer.toString());
  stdout.writeln('Wrote ${output.path}');
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

Future<void> _benchmark(List<String> arguments) async {
  const usage =
      'Usage: quds benchmark <input.quds> [--baseline <microseconds>] '
      '[--measure] [--warmup <count>] [--repeat <count>]';
  final args = [...arguments];
  final measured = args.remove('--measure');
  int? option(String name, int? fallback) {
    final index = args.indexOf(name);
    if (index == -1) return fallback;
    if (index + 1 >= args.length) throw FormatException(usage);
    final value = int.tryParse(args[index + 1]);
    if (value == null || value < 0) {
      throw FormatException('$name must be a nonnegative integer');
    }
    args.removeRange(index, index + 2);
    return value;
  }

  final ui = CliUi.current;
  try {
    final baseline = option('--baseline', null);
    final warmup = option('--warmup', 1)!;
    final repeat = option('--repeat', 5)!;
    if (repeat < 1 ||
        repeat > 100 ||
        warmup > 100 ||
        args.length != 2 ||
        !args[1].endsWith('.quds')) {
      throw FormatException(usage);
    }
    final input = File(args[1]);
    final source = input.readAsStringSync();
    final total = Stopwatch()..start();
    final compileWatch = Stopwatch()..start();
    final result = ui.phase(
      'Compiling ${input.path}',
      () => compile(source, file: input.path),
    );
    compileWatch.stop();
    final directory = Directory.systemTemp.createTempSync('quds-bench-');
    try {
      final stageWatch = Stopwatch()..start();
      final (dart, staged) = _temporaryDartTree(input, result, directory);
      stageWatch.stop();
      final debug = await ui.spin(
        'Checking debug output (${input.path})',
        () => Process.run(
            _dartExecutable(),
            _withPackages(['run', '--enable-asserts', dart.path],
                input: input)),
      );
      final release = await ui.spin(
        'Checking release output (${input.path})',
        () => Process.run(
            _dartExecutable(),
            _withPackages(['run', '--no-enable-asserts', dart.path],
                input: input)),
      );
      if (debug.exitCode != 0 || release.exitCode != 0) {
        stderr.write(_atQuds(
            debug.exitCode != 0 ? debug.stderr : release.stderr,
            staged.sourceMap,
            dart.uri.pathSegments.last));
        exitCode = debug.exitCode != 0 ? debug.exitCode : release.exitCode;
        return;
      }
      if (debug.stdout != release.stdout) {
        stderr.writeln('Debug/release output differs');
        exitCode = 1;
        return;
      }
      stdout.writeln('parity ok');
      if (measured) {
        final compilerSamples = <int>[];
        for (var i = 0; i < warmup + repeat; i++) {
          ui.step(i + 1, warmup + repeat, 'Measuring Quds compilation');
          final watch = Stopwatch()..start();
          final next = compile(source, file: input.path);
          watch.stop();
          if (next.dart != result.dart) {
            throw StateError('Compiler output changed during measurement');
          }
          if (i >= warmup) compilerSamples.add(watch.elapsedMicroseconds);
        }
        ui.clearProgress();
        final binary =
            '${directory.path}/bench${Platform.isWindows ? '.exe' : ''}';
        final aotWatch = Stopwatch()..start();
        final aot = await ui.spin(
          'Compiling AOT executable for benchmark',
          () => Process.run(_dartExecutable(), [
            'compile',
            'exe',
            if (_packageConfigPath() case final config?) '--packages=$config',
            dart.path,
            '-o',
            binary
          ]),
        );
        aotWatch.stop();
        if (aot.exitCode != 0) {
          stderr.write(_atQuds(
              aot.stderr, staged.sourceMap, dart.uri.pathSegments.last));
          exitCode = aot.exitCode;
          return;
        }
        final runtimeSamples = <int>[];
        for (var i = 0; i < warmup + repeat; i++) {
          ui.step(i + 1, warmup + repeat, 'Running AOT benchmark sample');
          final watch = Stopwatch()..start();
          final run = Process.runSync(binary, const []);
          watch.stop();
          if (run.exitCode != 0 || run.stdout != debug.stdout) {
            ui.clearProgress();
            stderr.writeln('Measured AOT execution failed or output differs');
            stderr.write(run.stderr);
            exitCode = run.exitCode == 0 ? 1 : run.exitCode;
            return;
          }
          if (i >= warmup) runtimeSamples.add(watch.elapsedMicroseconds);
        }
        ui.clearProgress();
        Map<String, Object> samples(List<int> values) {
          final sorted = [...values]..sort();
          return {
            'samples_us': values,
            'min_us': sorted.first,
            'median_us': sorted[sorted.length ~/ 2],
            'max_us': sorted.last
          };
        }

        final version = Process.runSync(_dartExecutable(), ['--version']);
        stdout.writeln('metrics ${jsonEncode({
              'schema': 1,
              'input': input.path,
              'source_bytes': utf8.encode(source).length,
              'dart_bytes': utf8.encode(staged.dart).length,
              'dart': '${version.stdout}${version.stderr}'.trim(),
              'os': Platform.operatingSystem,
              'processors': Platform.numberOfProcessors,
              'warmup': warmup,
              'repeat': repeat,
              'initial_quds_compile_us': compileWatch.elapsedMicroseconds,
              'module_staging_us': stageWatch.elapsedMicroseconds,
              'warm_quds_compile': samples(compilerSamples),
              'dart_aot_compile_us': aotWatch.elapsedMicroseconds,
              'aot_process_execution_including_startup':
                  samples(runtimeSamples),
              'output': '${debug.stdout}',
            })}');
      }
      total.stop();
      final elapsed = total.elapsedMicroseconds;
      stdout.writeln('elapsed $elapsed');
      if (baseline != null && elapsed > baseline) {
        stderr.writeln('Benchmark regression: $elapsed > $baseline');
        exitCode = 1;
      }
    } finally {
      directory.deleteSync(recursive: true);
    }
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
  } on CompilerException catch (error) {
    _reportCompilerError(error);
    exitCode = 65;
  } on FileSystemException catch (error) {
    stderr.writeln(error.message);
    exitCode = 74;
  } on ProcessException catch (error) {
    stderr.writeln(error.message);
    exitCode = 69;
  }
}

void _docTest(File input) {
  final source = input.readAsStringSync();
  final program = Parser(Lexer().tokenize(source, file: input.path)).parse();
  final names = <String>{
    for (final statement in program.statements)
      if (statement is FunctionDeclaration) statement.name,
    for (final statement in program.statements)
      if (statement is ClassDeclaration) statement.name,
  };
  final lines = source.split('\n');
  final examples = <String>[];
  final fence = StringBuffer();
  var inFence = false;
  final link = RegExp(r'\[([A-Za-z_][A-Za-z0-9_]*)\](?!\()');
  for (final line in lines) {
    final trimmed = line.trimLeft();
    if (!trimmed.startsWith('///')) continue;
    var body = trimmed.substring(3);
    if (body.startsWith(' ')) body = body.substring(1);
    if (body.startsWith('```')) {
      if (inFence) {
        examples.add(fence.toString());
        fence.clear();
        inFence = false;
      } else {
        inFence = true;
      }
      continue;
    }
    if (inFence) {
      fence.writeln(body);
      continue;
    }
    final found = link.firstMatch(body);
    if (found != null && !names.contains(found.group(1))) {
      throw CompilerException('E200', 'Broken link: ${found.group(1)}',
          SourceSpan(1, 1, 0, file: input.path));
    }
  }
  if (inFence) {
    throw CompilerException('E100', 'A doctest fence is not closed',
        SourceSpan(1, 1, 0, file: input.path));
  }
  for (final example in examples) {
    final directory = Directory.systemTemp.createTempSync('quds-doc-');
    try {
      final compiled = compile(example, file: input.path);
      writeSdkBundles(directory.path, compiled);
      final output = File('${directory.path}/doc.dart')
        ..writeAsStringSync(compiled.dart);
      final run = Process.runSync(
          _dartExecutable(), _withPackages([output.path], input: input));
      if (run.exitCode != 0) {
        stderr.write(run.stdout);
        stderr.write(run.stderr);
        exitCode = 65;
        return;
      }
    } on CompilerException catch (error) {
      _reportCompilerError(error);
      exitCode = 65;
      return;
    } finally {
      directory.deleteSync(recursive: true);
    }
  }
}

Future<void> _migrate(List<String> arguments) async {
  // Keep explicit `quds migrate <path/to/quds.yaml>` language-version migration.
  if (arguments.length == 2 &&
      !arguments[1].startsWith('-') &&
      (arguments[1].endsWith('.yaml') || arguments[1].endsWith('.yml'))) {
    _migrateQudsYaml(arguments[1]);
    return;
  }

  final workerOverride = Platform.environment['QUDS_MIGRATE_WORKER'];
  final Uri? worker =
      workerOverride != null && File(workerOverride).existsSync()
          ? Uri.file(workerOverride)
          : await _resolvePackageWorker('src/dart_migrate_worker.dart');
  if (worker == null) {
    stderr.writeln('Dart-to-Quds migration worker is unavailable.');
    exitCode = 1;
    return;
  }
  final ui = CliUi.current;
  ui.status('Starting Dart-to-Quds migration analyzer...');
  final config = _packageConfigPath();
  final workerEnv = <String, String>{
    ...Platform.environment,
    if (ui.verbose) 'QUDS_VERBOSE': '1',
    if (ui.quiet) 'QUDS_QUIET': '1',
  };
  final child = await Process.start(
    _dartExecutable(),
    [
      if (config != null && !worker.path.endsWith('.dill'))
        '--packages=$config',
      worker.toFilePath(),
      ...arguments.skip(1),
    ],
    environment: workerEnv,
    mode: ProcessStartMode.inheritStdio,
  );
  final termination = Platform.isWindows
      ? null
      : ProcessSignal.sigterm.watch().listen((_) => child.kill());
  try {
    exitCode = await child.exitCode;
  } finally {
    await termination?.cancel();
  }
}

void _migrateQudsYaml(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    file.writeAsStringSync('language: 1.2\n');
    stdout.writeln('Migrated $path to language 1.2');
    return;
  }
  final source = file.readAsStringSync();
  final declared =
      RegExp(r'^[ \t]*language:[ \t]*"?([^"\s#]+)"?', multiLine: true)
          .firstMatch(source)
          ?.group(1);
  if (declared != null && declared != '1.2') {
    stdout.writeln('Left $path on language $declared');
    return;
  }
  if (declared == null) {
    file.writeAsStringSync('language: 1.2\n$source');
  }
  stdout.writeln('Migrated $path to language 1.2');
}

/// Proxies the Debug Adapter Protocol to `dart debug_adapter`.
///
/// A `.quds` program is built first. Breakpoints and stopped frames use the
/// `.quds` line. The Dart adapter debugs the generated file.
Future<void> _debug(List<String> arguments) async {
  final translator = DebugTranslator(build: _debugBuild);
  final target = arguments.length >= 2 ? arguments[1] : null;
  final flutter = target != null && _flutterPackage(File(target));
  final executable = flutter ? _flutterExecutable() : _dartExecutable();
  if (executable == null) {
    stderr.writeln('Flutter was not found. Install Flutter and retry.');
    exitCode = 1;
    return;
  }
  final child = await Process.start(
    executable,
    [flutter ? 'debug-adapter' : 'debug_adapter'],
    environment:
        flutter ? desktopLaunchEnvironment(Platform.environment) : null,
    includeParentEnvironment: !flutter,
    runInShell: Platform.isWindows &&
        (executable.toLowerCase().endsWith('.bat') ||
            executable.toLowerCase().endsWith('.cmd')),
    mode: ProcessStartMode.normal,
  );
  child.stderr.listen(stderr.add);
  var outbound = Future<void>.value();
  void write(Map<String, dynamic> message) {
    outbound = outbound.then((_) async {
      stdout.write(encodeFrame(message));
      await stdout.flush();
    });
  }

  var inbound = Future<void>.value();
  FlutterDebugLive? live;
  void toAdapter(Map<String, dynamic> message) {
    inbound = inbound.then((_) async {
      child.stdin.write(encodeFrame(message));
      await child.stdin.flush();
    });
  }

  void console(String message) => write({
        'seq': 0,
        'type': 'event',
        'event': 'output',
        'body': {'category': 'stderr', 'output': '$message\n'}
      });
  final fromAdapter = _readFrames(child.stdout).listen((message) {
    if (live?.adapterMessage(message) == false) return;
    if (translator.shouldPresent(message)) write(translator.present(message));
  });
  final fromEditor = _readFrames(stdin).listen((message) {
    if (flutter &&
        message['type'] == 'request' &&
        live?.request(message) == true) {
      return;
    }
    String? baseline;
    _FlutterPreparation? prepared;
    if (flutter && message['command'] == 'launch') {
      final config = message['arguments'] as Map?;
      final program = config?['program'];
      final options = config?['toolArgs'] as List? ?? const [];
      final mode = config?['flutterMode'];
      if (program is String && program.endsWith('.quds')) {
        final input = File(program).absolute;
        prepared = _prepareFlutter(input,
            guardMain: false,
            targetPlatform: _flutterPlatform(
                options.map((value) => '$value').toList(),
                device: config?['deviceId'] as String?));
        _debugFlutterGraphs[input.path] = prepared;
        if (mode != 'release' &&
            mode != 'profile' &&
            !options.any((value) =>
                {'--release', '--profile', '--no-hot'}.contains(value))) {
          baseline = prepared.snapshot();
        }
      }
    }
    final action = translator.accept(message);
    if (action.reply != null) write(action.reply!);
    void refreshMaps(_FlutterPreparation graph) {
      for (final path in graph.files()) {
        final generated =
            _flutterGenerated(File(path), _packageRoot(File(path).parent));
        final map = File('${generated.path}.map');
        translator.bind(DebugBinary(path, generated.path,
            map.existsSync() ? map.readAsStringSync() : '',
            cwd: graph.root.path));
      }
    }

    if (action.message != null) {
      if (prepared != null) refreshMaps(prepared);
      if (prepared != null && baseline != null) {
        live?.dispose();
        final graph = prepared;
        live = FlutterDebugLive(
            snapshot: graph.snapshot,
            build: graph.build,
            initialSnapshot: baseline,
            buildError: graph.error,
            refreshMaps: () => refreshMaps(graph),
            send: (value) {
              if (value['type'] == 'response') {
                write(value);
              } else {
                toAdapter(value);
              }
            },
            output: console);
      }
      toAdapter(action.message!);
    }
  });
  try {
    await Future.any(
        [fromEditor.asFuture<void>(), child.exitCode.then((_) {})]);
    live?.dispose();
    await inbound;
    await outbound;
  } finally {
    live?.dispose();
    child.kill();
    await fromEditor.cancel();
    await fromAdapter.cancel();
  }
}

DebugBinary? _debugBuild(String qudsPath, void Function(String message) fail) {
  final input = File(qudsPath);
  if (!input.existsSync()) {
    fail('No such file: $qudsPath');
    return null;
  }
  final absolute = input.absolute.path;
  if (_flutterPackage(input)) {
    final prepared = _debugFlutterGraphs.putIfAbsent(
        absolute, () => _prepareFlutter(input, guardMain: false));
    if (!prepared.build()) {
      fail(prepared.error() ?? 'Quds could not build $absolute');
      return null;
    }
    final map = File('${prepared.target.path}.map');
    return DebugBinary(absolute, prepared.target.path,
        map.existsSync() ? map.readAsStringSync() : '',
        cwd: prepared.root.path);
  }
  try {
    final result = compile(input.readAsStringSync(), file: absolute);
    final saved = exitCode;
    final flutter = _flutterPackage(input);
    final root = _packageRoot(File(absolute).parent);
    final generated =
        flutter ? _flutterGenerated(input, root) : _outputFile(input);
    exitCode = 0;
    final bool built;
    try {
      built = _writeTree(input, <String>{},
          announce: false, flutter: flutter, initial: result);
    } finally {
      exitCode = saved;
    }
    if (!built) {
      fail('Quds could not build the generated dependency graph for $absolute');
      return null;
    }
    final map = result.sourceMap ?? '';
    return DebugBinary(absolute, generated.path, map,
        cwd: flutter ? root.path : null);
  } on CompilerException catch (error) {
    fail('$error');
    return null;
  }
}

Stream<Map<String, dynamic>> _readFrames(Stream<List<int>> input) async* {
  final buffer = <int>[];
  await for (final chunk in input) {
    buffer.addAll(chunk);
    while (true) {
      final headerEnd = _headerEnd(buffer);
      if (headerEnd < 0) break;
      final header = utf8.decode(buffer.sublist(0, headerEnd));
      final match = RegExp(r'Content-Length: (\d+)').firstMatch(header);
      if (match == null) {
        stderr.writeln('Expected a Content-Length header');
        return;
      }
      final length = int.parse(match.group(1)!);
      final start = headerEnd + 4;
      if (buffer.length < start + length) break;
      final body = utf8.decode(buffer.sublist(start, start + length));
      buffer.removeRange(0, start + length);
      final decoded = jsonDecode(body);
      if (decoded is! Map) continue;
      yield decoded
          .map((key, value) => MapEntry(key.toString(), value as dynamic));
    }
  }
}

Future<void> _serve(LspSession session) async {
  // Notifications can arrive while a response is flushing. IOSink must not
  // be written while it is bound to its flush stream; serialize every frame.
  var writes = Future<void>.value();
  void send(Map<String, dynamic> message) {
    final frame = encodeFrame(message);
    writes = writes.then((_) async {
      stdout.write(frame);
      await stdout.flush();
    });
  }

  session.emit = send;
  final buffer = <int>[];
  await for (final chunk in stdin) {
    buffer.addAll(chunk);
    while (true) {
      final headerEnd = _headerEnd(buffer);
      if (headerEnd < 0) break;
      final header = utf8.decode(buffer.sublist(0, headerEnd));
      final match = RegExp(r'Content-Length: (\d+)').firstMatch(header);
      if (match == null) {
        stderr.writeln('Expected a Content-Length header');
        exitCode = 64;
        return;
      }
      final length = int.parse(match.group(1)!);
      final start = headerEnd + 4;
      if (buffer.length < start + length) break;
      final body = utf8.decode(buffer.sublist(start, start + length));
      buffer.removeRange(0, start + length);
      final decoded = jsonDecode(body);
      if (decoded is! Map) continue;
      final message = decoded
          .map((key, value) => MapEntry(key.toString(), value as dynamic));
      final exchange = session.handle(message);
      final frames = [
        if (exchange.response case final response?) response,
        ...exchange.notifications,
      ];
      for (final frame in frames) {
        send(frame);
      }
      if (frames.isNotEmpty) await writes;
    }
  }
}

int _headerEnd(List<int> buffer) {
  for (var i = 0; i + 3 < buffer.length; i++) {
    if (buffer[i] == 13 &&
        buffer[i + 1] == 10 &&
        buffer[i + 2] == 13 &&
        buffer[i + 3] == 10) {
      return i;
    }
  }
  return -1;
}

Future<Uri?> _resolvePackageWorker(String relativeLibPath) async {
  try {
    final resolved = await Isolate.resolvePackageUri(
        Uri.parse('package:quds/$relativeLibPath'));
    if (resolved != null) return resolved;
  } catch (_) {}
  final config = _packageConfigPath();
  if (config != null) {
    final file = File(config);
    final data = jsonDecode(file.readAsStringSync()) as Map;
    for (final entry in data['packages'] as List) {
      if (entry['name'] == 'quds' || entry['name'] == 'quds_lang') {
        var root = file.uri.resolve(entry['rootUri'] as String);
        if (!root.path.endsWith('/')) {
          root = root.replace(path: '${root.path}/');
        }
        return root
            .resolve(entry['packageUri'] as String? ?? 'lib/')
            .resolve(relativeLibPath);
      }
    }
  }
  final compilerRoot = await _compilerRoot();
  if (compilerRoot != null) {
    final candidate = File(
        '${compilerRoot.path}${Platform.pathSeparator}lib${Platform.pathSeparator}$relativeLibPath');
    if (candidate.existsSync()) return candidate.uri;
  }
  return null;
}

// Kept out of normal CLI imports: the Dart documentation AST parser is loaded
// only by this optional editor service, never by build/run/pub/create.
Future<void> _docPreviewService() async {
  final config = _packageConfigPath();
  final library = await _resolvePackageWorker('src/dart_doc_worker.dart');
  if (library == null) {
    stderr.writeln('Documentation preview service unavailable.');
    exitCode = 1;
    return;
  }
  final child = await Process.start(_dartExecutable(),
      [if (config != null) '--packages=$config', library.toFilePath()],
      mode: ProcessStartMode.inheritStdio);
  final termination = Platform.isWindows
      ? null
      : ProcessSignal.sigterm.watch().listen((_) => child.kill());
  try {
    exitCode = await child.exitCode;
  } finally {
    await termination?.cancel();
  }
}

Future<void> _eval(List<String> args) async {
  var sandbox = false;
  final rest = <String>[];
  for (final arg in args) {
    if (arg == '--sandbox') {
      sandbox = true;
    } else if (arg == '--scientific') {
      sandbox = false;
    } else {
      rest.add(arg);
    }
  }
  if (rest.isEmpty) {
    stderr.writeln(
        'Usage: quds eval [--sandbox|--scientific] <code-or-file.quds>');
    exitCode = 64;
    return;
  }
  final target = rest.join(' ');
  final file = File(target);
  final source = file.existsSync() ? file.readAsStringSync() : target;
  final sourceName = file.existsSync() ? file.path : '<eval>';

  final session = QudsSession(
    policy: sandbox
        ? QudsExecutionPolicy.strictSandbox()
        : QudsExecutionPolicy.scientific(),
    allowTopLevelRebind: true,
  );
  final sub = session.events.listen((event) {
    if (event is QudsPrintEvent) {
      stdout.writeln(event.text);
    }
  });
  final result = await session.run(source, file: sourceName);
  await Future<void>.delayed(Duration.zero);
  await sub.cancel();
  await session.dispose();

  if (!result.succeeded) {
    stderr.writeln('${result.error}');
    exitCode = 1;
    return;
  }
  if (result.printedLines.isEmpty && result.value != null) {
    stdout.writeln(qudsFormatValue(result.value));
  }
}

Future<void> _repl(List<String> args) async {
  final sandbox = args.contains('--sandbox');
  final session = QudsSession(
    policy: sandbox
        ? QudsExecutionPolicy.strictSandbox()
        : QudsExecutionPolicy.scientific(),
    allowTopLevelRebind: true,
  );
  final sub = session.events.listen((event) {
    if (event is QudsPrintEvent) {
      stdout.writeln(event.text);
    }
  });

  stdout.writeln(
      'Quds Interactive REPL (${sandbox ? 'strictSandbox' : 'scientific'} mode). '
      'Type :vars, :clear, :quit.');

  final buffer = StringBuffer();
  var inBlock = false;
  while (true) {
    stdout.write(inBlock ? '... ' : 'quds> ');
    final line = stdin.readLineSync();
    if (line == null) break;
    final trimmed = line.trim();

    if (!inBlock && trimmed == ':quit') break;
    if (!inBlock && trimmed == ':clear') {
      session.clear();
      stdout.writeln('Workspace cleared.');
      continue;
    }
    if (!inBlock && trimmed == ':vars') {
      final ws = session.workspace;
      if (ws.isEmpty) {
        stdout.writeln('(workspace empty)');
      } else {
        for (final entry in ws.values) {
          stdout.writeln(
              '  ${entry.mutable ? 'var ' : ''}${entry.name}: ${entry.typeName} = ${entry.summary}');
        }
      }
      continue;
    }

    if (inBlock) {
      if (trimmed.isEmpty) {
        inBlock = false;
        final res = await session.run(buffer.toString(), file: '<repl>');
        buffer.clear();
        if (!res.succeeded) {
          stderr.writeln('${res.error}');
        } else if (res.printedLines.isEmpty && res.value != null) {
          stdout.writeln('=> ${qudsFormatValue(res.value)}');
        }
      } else {
        buffer.writeln(line);
      }
      continue;
    }

    if (trimmed.isEmpty) continue;
    if (trimmed.endsWith(':')) {
      inBlock = true;
      buffer.writeln(line);
      continue;
    }

    final res = await session.run(line, file: '<repl>');
    if (!res.succeeded) {
      stderr.writeln('${res.error}');
    } else if (res.printedLines.isEmpty && res.value != null) {
      stdout.writeln('=> ${qudsFormatValue(res.value)}');
    }
  }

  await sub.cancel();
  await session.dispose();
}

Future<void> _webServe(List<String> args) async {
  var rootDir = '.';
  var hasRootArg = false;
  QudsWebMode? mode;
  String? host;
  int? port;
  String? cacheVersion;
  String? cors;
  String? logFile;
  bool? prod;
  bool? sandbox;
  int? workers;
  bool? gzip;
  bool? securityHeaders;
  int? rateLimit;
  int? maxBodyMb;
  int? timeoutMs;
  bool? trustProxy;
  String? tlsCert;
  String? tlsKey;
  int? maxConcurrent;
  int? maxMemoryMb;
  bool? reactivity;
  var runStartup = false;
  var skipStartup = false;
  var foreground = false;
  var isWorker = false;
  final forwardedArgs = <String>[];

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      stdout.writeln(
        'Usage: quds web serve [dir] (or `qweb serve` / `quds serve`) '
        '[--host 127.0.0.1] [--port 8080] [--mode web|api] '
        '[--workers <N|auto>] [--max-concurrent <N>] [--max-memory-mb <MB>] '
        '[--cache-version v1] [--cors *] [--gzip|--no-gzip] '
        '[--security-headers] [--rate-limit <rpm>] [--max-body-mb <mb>] '
        '[--timeout-ms <ms>] [--trust-proxy] [--tls-cert <pem> --tls-key <pem>] '
        '[--reactivity|--no-reactivity] [--run-startup|--skip-startup] '
        '[--fg|--foreground] [--sandbox] [--prod]',
      );
      stdout.writeln(
        'All settings also support .env / .env.local (QUDS_WORKERS, '
        'QUDS_MAX_CONCURRENT_REQUESTS, QUDS_MAX_MEMORY_MB, QUDS_MAX_CACHE_ENTRIES, etc.).',
      );
      return;
    } else if (a == '--fg' || a == '--foreground') {
      foreground = true;
    } else if (a == '--run-startup') {
      runStartup = true;
      forwardedArgs.add('--run-startup');
    } else if (a == '--skip-startup') {
      skipStartup = true;
      forwardedArgs.add('--skip-startup');
    } else if (a == '--worker') {
      isWorker = true;
      foreground = true;
    } else if (a == '--log-file' && i + 1 < args.length) {
      logFile = args[++i];
    } else if (a == '--mode' && i + 1 < args.length) {
      final v = args[++i];
      mode = v == 'api' ? QudsWebMode.apiOnly : QudsWebMode.full;
      forwardedArgs.addAll(['--mode', v]);
    } else if (a == '--host' && i + 1 < args.length) {
      host = args[++i];
      forwardedArgs.addAll(['--host', host]);
    } else if (a == '--port' && i + 1 < args.length) {
      final raw = args[++i];
      port = int.tryParse(raw);
      forwardedArgs.addAll(['--port', raw]);
    } else if (a == '--cache-version' && i + 1 < args.length) {
      cacheVersion = args[++i];
      forwardedArgs.addAll(['--cache-version', cacheVersion]);
    } else if (a == '--cors' && i + 1 < args.length) {
      cors = args[++i];
      forwardedArgs.addAll(['--cors', cors]);
    } else if (a == '--workers' && i + 1 < args.length) {
      final raw = args[++i].trim().toLowerCase();
      workers = raw == 'auto' ? 0 : int.tryParse(raw);
      if (workers == null) {
        stderr.writeln(
            'Invalid --workers value "$raw". Use an integer or "auto".');
        exitCode = 64;
        return;
      }
      forwardedArgs.addAll(['--workers', raw]);
    } else if (a == '--max-concurrent' && i + 1 < args.length) {
      final raw = args[++i];
      maxConcurrent = int.tryParse(raw);
      forwardedArgs.addAll(['--max-concurrent', raw]);
    } else if (a == '--max-memory-mb' && i + 1 < args.length) {
      final raw = args[++i];
      maxMemoryMb = int.tryParse(raw);
      forwardedArgs.addAll(['--max-memory-mb', raw]);
    } else if (a == '--gzip') {
      gzip = true;
      forwardedArgs.add('--gzip');
    } else if (a == '--no-gzip') {
      gzip = false;
      forwardedArgs.add('--no-gzip');
    } else if (a == '--reactivity') {
      reactivity = true;
      forwardedArgs.add('--reactivity');
    } else if (a == '--no-reactivity') {
      reactivity = false;
      forwardedArgs.add('--no-reactivity');
    } else if (a == '--security-headers') {
      securityHeaders = true;
      forwardedArgs.add('--security-headers');
    } else if (a == '--rate-limit' && i + 1 < args.length) {
      final raw = args[++i];
      rateLimit = int.tryParse(raw);
      forwardedArgs.addAll(['--rate-limit', raw]);
    } else if (a == '--max-body-mb' && i + 1 < args.length) {
      final raw = args[++i];
      maxBodyMb = int.tryParse(raw);
      forwardedArgs.addAll(['--max-body-mb', raw]);
    } else if (a == '--timeout-ms' && i + 1 < args.length) {
      final raw = args[++i];
      timeoutMs = int.tryParse(raw);
      forwardedArgs.addAll(['--timeout-ms', raw]);
    } else if (a == '--trust-proxy') {
      trustProxy = true;
      forwardedArgs.add('--trust-proxy');
    } else if (a == '--tls-cert' && i + 1 < args.length) {
      tlsCert = args[++i];
      forwardedArgs.addAll(['--tls-cert', tlsCert]);
    } else if (a == '--tls-key' && i + 1 < args.length) {
      tlsKey = args[++i];
      forwardedArgs.addAll(['--tls-key', tlsKey]);
    } else if (a == '--prod') {
      prod = true;
      forwardedArgs.add('--prod');
    } else if (a == '--sandbox') {
      sandbox = true;
      forwardedArgs.add('--sandbox');
    } else if (!a.startsWith('-') && !hasRootArg) {
      rootDir = a;
      hasRootArg = true;
    } else {
      stderr.writeln('Unknown option for serve: $a');
      exitCode = 64;
      return;
    }
  }

  final dir = Directory(rootDir).absolute;
  if (!dir.existsSync()) {
    stderr.writeln('Directory not found: ${dir.path}');
    exitCode = 66;
    return;
  }

  final registry = QudsWebServerRegistry();

  // Pre-flight port & existing-server check (outside detached worker child)
  if (!isWorker) {
    final explicitPort = port != null;
    final fs = DirectoryWebFileSource(dir.path);
    final yamlEntry =
        fs.readFile('quds_web.yaml') ?? fs.readFile('quds_web.yml');
    final dotEnvEntry = fs.readFile('.env');
    final dotEnvLocalEntry = fs.readFile('.env.local');
    final envStore = QudsEnvStore(
      dotEnv: dotEnvEntry != null
          ? QudsEnvLoader.parse(dotEnvEntry.text, baseEnv: Platform.environment)
          : const {},
      dotEnvLocal: dotEnvLocalEntry != null
          ? QudsEnvLoader.parse(dotEnvLocalEntry.text,
              baseEnv: Platform.environment)
          : const {},
      systemEnv: Platform.environment,
    );
    final resolvedCfg = QudsWebConfig.resolve(
      yamlSource: yamlEntry?.text,
      env: envStore,
      hostOverride: host,
      portOverride: port,
    );
    final effectiveHost = resolvedCfg.host;
    final effectivePort = resolvedCfg.port;

    void setResolvedPort(int nextPort) {
      port = nextPort;
      // Update forwardedArgs so foreground plugin-runner uses the chosen port too.
      final updated = <String>[];
      var replaced = false;
      for (var i = 0; i < forwardedArgs.length; i++) {
        if (forwardedArgs[i] == '--port' && i + 1 < forwardedArgs.length) {
          updated.addAll(['--port', '$nextPort']);
          i++;
          replaced = true;
        } else {
          updated.add(forwardedArgs[i]);
        }
      }
      if (!replaced) {
        updated.addAll(['--port', '$nextPort']);
      }
      forwardedArgs
        ..clear()
        ..addAll(updated);
    }

    if (effectivePort > 0) {
      final normDir = QudsWebServerRegistry.normalizePath(dir.path);
      final existingOnPort = await registry.findLiveServerByPort(effectivePort);
      if (existingOnPort != null) {
        final sameProject = QudsWebServerRegistry.normalizePath(
              existingOnPort.record.rootDir,
            ) ==
            normDir;
        if (sameProject) {
          stdout.writeln(
            'Restarting existing Quds Web server for this project '
            '(PID ${existingOnPort.record.pid} on port $effectivePort)...',
          );
          await registry.stopByPid(existingOnPort.record.pid);
          await QudsWebServerRegistry.waitForPortRelease(
            effectiveHost,
            effectivePort,
          );
        } else if (!explicitPort) {
          final freePort = await QudsWebServerRegistry.findFreePort(
            effectiveHost,
            effectivePort + 1,
          );
          if (freePort == null) {
            stderr.writeln(
              'Port $effectivePort is in use by another Quds Web server '
              '(PID ${existingOnPort.record.pid}, ${existingOnPort.record.rootDir}), '
              'and no free fallback port was found.',
            );
            stderr.writeln(
              'Stop it with: qweb stop --port $effectivePort  |  or specify a port: qweb serve --port <port>',
            );
            exitCode = 1;
            return;
          }
          stdout.writeln(
            'Port $effectivePort is in use by another Quds Web project '
            '(PID ${existingOnPort.record.pid}) — using free port $freePort instead.',
          );
          setResolvedPort(freePort);
        } else {
          stderr.writeln(
            'Port $effectivePort is already in use by Quds Web server '
            'PID ${existingOnPort.record.pid} (${existingOnPort.record.rootDir}).',
          );
          stderr.writeln('  Stop it:        qweb stop --port $effectivePort');
          stderr.writeln(
              '  Use other port: qweb serve --port ${effectivePort + 1}');
          exitCode = 1;
          return;
        }
      }

      final targetPort = port ?? effectivePort;
      if (targetPort > 0 &&
          !await QudsWebServerRegistry.isPortAvailable(
            effectiveHost,
            targetPort,
          )) {
        if (!explicitPort) {
          final freePort = await QudsWebServerRegistry.findFreePort(
            effectiveHost,
            targetPort + 1,
          );
          if (freePort == null) {
            stderr.writeln(
              'Port $targetPort is already in use on $effectiveHost, '
              'and no free fallback port was found.',
            );
            stderr
                .writeln('Choose another port with: qweb serve --port <port>');
            exitCode = 1;
            return;
          }
          stdout.writeln(
            'Port $targetPort is already in use on $effectiveHost — using free port $freePort instead.',
          );
          setResolvedPort(freePort);
        } else {
          stderr.writeln(
            'Port $targetPort is already in use on $effectiveHost.',
          );
          stderr.writeln(
              'Choose another port with: qweb serve --port ${targetPort + 1}');
          exitCode = 1;
          return;
        }
      }
    }
  }

  // Default mode: spawn an independent background OS process with live IPC!
  if (!foreground && !isWorker) {
    final cliScript = Platform.script.toFilePath();
    final QudsLiveServerStatus status;
    try {
      status = await registry.spawnDetachedServer(
        projectDir: dir.path,
        qudsCliEntrypoint: cliScript,
        dartExecutable: _dartExecutable(),
        mode: mode,
        host: host,
        port: port,
        cacheVersion: cacheVersion,
        cors: cors,
        production: prod,
        sandbox: sandbox,
        workers: workers,
        gzip: gzip,
        securityHeaders: securityHeaders,
        rateLimitPerMinute: rateLimit,
        maxBodyMb: maxBodyMb,
        requestTimeoutMs: timeoutMs,
        trustProxy: trustProxy,
        tlsCertPath: tlsCert,
        tlsKeyPath: tlsKey,
        maxConcurrentRequests: maxConcurrent,
        maxMemoryMb: maxMemoryMb,
        reactivity: reactivity,
      );
    } on Object catch (error) {
      stderr.writeln('Failed to start Quds Web server: $error');
      exitCode = 1;
      return;
    }
    final rec = status.record;
    final memLimitStr = status.maxMemoryMb > 0
        ? '${status.rssMb.toStringAsFixed(1)} / ${status.maxMemoryMb} MB'
        : '${status.rssMb.toStringAsFixed(1)} MB';
    stdout.writeln(
      'Started independent Quds Web server process:\n'
      '  PID:     ${rec.pid}\n'
      '  URL:     ${rec.uri}\n'
      '  Workers: ${status.workers} (max concurrent: ${status.maxConcurrentRequests})\n'
      '  RAM RSS: $memLimitStr\n'
      '  Mode:    ${rec.mode}${status.tls ? ' (HTTPS/TLS)' : ''}\n'
      '  Cache:   ${status.cacheVersion}\n'
      '  Health:  ${rec.uri}/_quds/health  |  Metrics: ${rec.uri}/_quds/metrics\n'
      '  Root:    ${rec.rootDir}\n'
      '  Log:     ${rec.logFile ?? "(stdout)"}\n'
      'Manage with: quds web ps (or qweb ps)  |  quds web stop --port ${rec.port}  |  quds web stop --pid ${rec.pid}',
    );
    return;
  }

  // Foreground / plugin-runner delegation
  final pluginFiles = discoverPluginFiles(dir.path);
  final pubspecFile = File('${dir.path}${Platform.pathSeparator}pubspec.yaml');
  if (pluginFiles.isNotEmpty && !pubspecFile.existsSync() && !isWorker) {
    final fwDir = resolveFrameworkDirForProject(dir.path);
    if (fwDir != null) {
      final fwManifest = QudsFrameworkManifest.tryLoadFromDir(fwDir.path);
      if (fwManifest != null) {
        final sdkRoot = await _compilerRoot();
        await syncFrameworkDependenciesToProject(
          dir.path,
          fwManifest,
          qudsSdkPath: sdkRoot?.path,
          runPubGet: true,
          dartExecutable: _dartExecutable(),
        );
      }
    }
  }
  if (pluginFiles.isNotEmpty && pubspecFile.existsSync() && !isWorker) {
    final pkgConfig = File(
      '${dir.path}${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}package_config.json',
    );
    if (!pkgConfig.existsSync()) {
      stdout.writeln('Resolving plugin dependencies (`dart pub get`)...');
      var pubRes = await Process.run(
        _dartExecutable(),
        ['pub', 'get'],
        workingDirectory: dir.path,
      );
      if (pubRes.exitCode != 0) {
        pubRes = await Process.run(
          _dartExecutable(),
          ['pub', 'get', '--offline'],
          workingDirectory: dir.path,
        );
      }
      if (pubRes.exitCode != 0) {
        stderr.write('${pubRes.stdout}${pubRes.stderr}');
        exitCode = pubRes.exitCode;
        return;
      }
    }
    final runner = generateAutoPluginRunner(dir.path, pluginFiles);
    stdout.writeln(
      'Detected ${pluginFiles.length} plugin(s) in plugins/ -> booting via ${runner.path}',
    );
    final proc = await Process.start(
      _dartExecutable(),
      ['run', runner.path, '--worker', ...forwardedArgs],
      workingDirectory: dir.path,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await proc.exitCode;
    return;
  }

  // Worker or Foreground direct execution (always registers IPC control channel!)
  late final QudsHttpServer server;
  final completer = Completer<void>();
  late final QudsServerControlChannel control;
  try {
    server = QudsHttpServer(
      rootDir: dir.path,
      mode: mode,
      host: host,
      port: port,
      cacheVersion: cacheVersion,
      corsOrigin: cors,
      production: prod,
      sandbox: sandbox,
      workers: workers,
      gzip: gzip,
      securityHeaders: securityHeaders,
      rateLimitPerMinute: rateLimit,
      maxBodyBytes: maxBodyMb != null ? maxBodyMb * 1024 * 1024 : null,
      requestTimeoutMs: timeoutMs,
      trustProxy: trustProxy,
      tlsCertPath: tlsCert,
      tlsKeyPath: tlsKey,
      maxConcurrentRequests: maxConcurrent,
      maxMemoryMb: maxMemoryMb,
      reactivity: reactivity,
      runStartupOnBoot: !skipStartup,
      forceRunStartup: runStartup,
      logRequests: true,
      logFile: logFile,
    );
    await server.start();

    control = QudsServerControlChannel(
      server: server,
      registry: registry,
      logFile: logFile,
      onShutdownRequested: () async {
        await server.close(force: false);
        if (!completer.isCompleted) completer.complete();
      },
    );
    await control.start();
  } on Object catch (error, stack) {
    final msg = '[FATAL] Failed to start Quds Web server: $error\n$stack\n';
    if (logFile != null) {
      File(logFile)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(msg, mode: FileMode.append);
    } else {
      stderr.write(msg);
    }
    exitCode = 1;
    return;
  }

  final banner = 'Quds Web Server running at ${server.uri} '
      '(pid: $pid, workers: ${server.workerCount}, '
      'maxConcurrent: ${server.engine.config.maxConcurrentRequests}, '
      'maxMemMb: ${server.engine.config.maxMemoryMb}, '
      'mode: ${server.engine.config.mode.name}, '
      'gzip: ${server.engine.config.gzip}, '
      'cache: ${server.engine.activeCacheVersion}, '
      'native: ${server.engine.config.nativeLibraries.length})';
  if (logFile != null) {
    File(logFile)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('$banner\n', mode: FileMode.append);
  } else {
    stdout.writeln(banner);
    stdout.writeln(
        'Press Ctrl+C to stop gracefully (or run `quds web stop --port ${server.port}` / `qweb stop --port ${server.port}`).');
  }

  Future<void> triggerGracefulShutdown() async {
    await control.close();
    await server.close(force: false);
    if (!completer.isCompleted) completer.complete();
  }

  StreamSubscription<ProcessSignal>? sigIntSub;
  StreamSubscription<ProcessSignal>? sigTermSub;
  try {
    sigIntSub = ProcessSignal.sigint.watch().listen(
          (_) => triggerGracefulShutdown(),
          onError: (_) {},
        );
  } catch (_) {}
  if (!Platform.isWindows) {
    try {
      sigTermSub = ProcessSignal.sigterm.watch().listen(
            (_) => triggerGracefulShutdown(),
            onError: (_) {},
          );
    } catch (_) {}
  }

  await completer.future;
  await sigIntSub?.cancel();
  await sigTermSub?.cancel();
  await control.close();
}

Future<void> _webPs() async {
  final registry = QudsWebServerRegistry();
  final live = await registry.listLiveServers();
  if (live.isEmpty) {
    stdout.writeln('No running Quds Web server processes.');
    return;
  }
  stdout.writeln(
    '${'PID'.padRight(8)} ${'PORT'.padRight(7)} ${'WORKERS'.padRight(8)} '
    '${'RAM'.padRight(9)} ${'MODE'.padRight(7)} ${'CACHE'.padRight(7)} '
    '${'REQS'.padRight(7)} ${'ACTIVE'.padRight(7)} ${'UPTIME'.padRight(7)} ROOT',
  );
  stdout.writeln('-' * 98);
  for (final s in live) {
    final r = s.record;
    stdout.writeln(
      '${'${r.pid}'.padRight(8)} ${'${r.port}'.padRight(7)} '
      '${'${s.workers}'.padRight(8)} ${'${s.rssMb.toStringAsFixed(0)}MB'.padRight(9)} '
      '${r.mode.padRight(7)} ${s.cacheVersion.padRight(7)} '
      '${'${s.totalRequests}'.padRight(7)} ${'${s.activeConnections}'.padRight(7)} '
      '${'${s.uptimeSeconds}s'.padRight(7)} ${r.rootDir}',
    );
  }
}

Future<void> _webStop(List<String> args) async {
  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    stdout.writeln(
      'Usage: quds stop --port <port> | --pid <pid> | <pid-or-port> | --all',
    );
    return;
  }

  final registry = QudsWebServerRegistry();
  if (args.contains('--all')) {
    final stopped = await registry.stopAll();
    if (stopped.isEmpty) {
      stdout.writeln('No running Quds Web servers to stop.');
    } else {
      for (final r in stopped) {
        stdout.writeln('Stopped PID ${r.pid} (port ${r.port}, ${r.rootDir})');
      }
    }
    return;
  }

  int? targetPort;
  int? targetPid;
  int? rawTarget;
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--port' && i + 1 < args.length) {
      targetPort = int.tryParse(args[++i]);
    } else if (a == '--pid' && i + 1 < args.length) {
      targetPid = int.tryParse(args[++i]);
    } else {
      rawTarget = int.tryParse(a);
    }
  }

  QudsRunningServerRecord? stopped;
  if (targetPort != null) {
    stopped = await registry.stopByPort(targetPort);
  } else if (targetPid != null) {
    stopped = await registry.stopByPid(targetPid);
  } else if (rawTarget != null) {
    stopped = await registry.stopByTarget(rawTarget);
  } else {
    stderr.writeln(
      'Invalid target. Use: quds stop --port <port> | --pid <pid> | --all',
    );
    exitCode = 64;
    return;
  }

  if (stopped == null) {
    stderr
        .writeln('No running Quds Web server matched the specified port/PID.');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Stopped Quds Web server PID ${stopped.pid} (port ${stopped.port}, ${stopped.rootDir}).',
  );
}

Future<void> _webNewProject(
  List<String> args, {
  QudsWebMode defaultMode = QudsWebMode.full,
  bool allowDefaultCurrentDir = false,
  String commandLabel = 'qweb new',
}) async {
  var mode = defaultMode;
  var host = '127.0.0.1';
  var port = 8080;
  var force = false;
  var runPub = true;
  String? appName;
  String? frameworkSource;
  String? targetDir;

  void printUsage(IOSink sink) {
    final dirHint = allowDefaultCurrentDir ? '[dir]' : '<dir>';
    sink.writeln(
      'Usage: $commandLabel $dirHint [--web | --full | --api] [--framework <path|git|name>] [--name <app>] [--host 127.0.0.1] [--port 8080] [--no-pub] [--force]',
    );
  }

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      printUsage(stdout);
      return;
    } else if (a == '--api') {
      mode = QudsWebMode.apiOnly;
    } else if (a == '--web' || a == '--full') {
      mode = QudsWebMode.full;
    } else if (a == '--force' || a == '-f') {
      force = true;
    } else if (a == '--no-pub') {
      runPub = false;
    } else if (a == '--framework' && i + 1 < args.length) {
      frameworkSource = args[++i];
    } else if (a.startsWith('--framework=')) {
      frameworkSource = a.substring('--framework='.length);
    } else if (a == '--port' && i + 1 < args.length) {
      final parsed = int.tryParse(args[++i]);
      if (parsed == null || parsed < 1 || parsed > 65535) {
        stderr.writeln('Invalid port: ${args[i]}');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a.startsWith('--port=')) {
      final raw = a.substring('--port='.length);
      final parsed = int.tryParse(raw);
      if (parsed == null || parsed < 1 || parsed > 65535) {
        stderr.writeln('Invalid port: $raw');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a == '--host' && i + 1 < args.length) {
      host = args[++i];
    } else if (a.startsWith('--host=')) {
      host = a.substring('--host='.length);
    } else if (a == '--name' && i + 1 < args.length) {
      appName = args[++i];
    } else if (a.startsWith('--name=')) {
      appName = a.substring('--name='.length);
    } else if (a.startsWith('-')) {
      stderr.writeln('Unknown option for $commandLabel: $a');
      printUsage(stderr);
      exitCode = 64;
      return;
    } else if (targetDir == null) {
      targetDir = a;
    } else {
      stderr.writeln('Unexpected argument for $commandLabel: $a');
      printUsage(stderr);
      exitCode = 64;
      return;
    }
  }

  if (targetDir == null) {
    if (allowDefaultCurrentDir) {
      targetDir = '.';
    } else {
      printUsage(stderr);
      exitCode = 64;
      return;
    }
  }

  try {
    if (frameworkSource != null && frameworkSource.trim().isNotEmpty) {
      final sdkRoot = await _compilerRoot();
      final res = await QudsFrameworkCli.scaffoldProjectWithFramework(
        targetDir,
        frameworkSource: frameworkSource.trim(),
        mode: mode,
        appName: appName,
        host: host,
        port: port,
        overwrite: force,
        runPubGet: runPub,
        qudsSdkPath: sdkRoot?.path,
      );
      final kind = mode == QudsWebMode.apiOnly ? 'REST API' : 'Web';
      stdout.writeln(
        'Created Quds $kind project in $targetDir with framework "${res.frameworkName}" '
        '(${res.createdFiles.length} files):',
      );
      for (final rel in res.createdFiles) {
        stdout.writeln('  + $rel');
      }
      if (res.addedPubPackages.isNotEmpty) {
        stdout.writeln(
          '  [pub] Synced framework dependencies: ${res.addedPubPackages.join(', ')}',
        );
      }
      if (res.onCreateResult != null && !res.onCreateResult!.succeeded) {
        stderr.writeln(
          'Warning: framework on_create hook failed: ${res.onCreateResult!.error}',
        );
        exitCode = res.onCreateResult!.exitCode == 0
            ? 1
            : res.onCreateResult!.exitCode;
        return;
      }
      stdout.writeln('');
      stdout.writeln('Next steps:');
      stdout.writeln(
        targetDir == '.' ? '  qweb serve' : '  cd $targetDir && qweb serve',
      );
      return;
    }

    final created = scaffoldQudsWebProject(
      targetDir,
      mode: mode,
      appName: appName,
      host: host,
      port: port,
      overwrite: force,
    );
    final kind = mode == QudsWebMode.apiOnly ? 'REST API' : 'Web';
    stdout.writeln(
        'Created Quds $kind project in $targetDir (${created.length} files):');
    for (final rel in created) {
      stdout.writeln('  + $rel');
    }
    stdout.writeln('');
    stdout.writeln('Next steps:');
    if (targetDir == '.') {
      stdout.writeln('  qweb serve');
      stdout.writeln('  qweb panel --sites-root .');
    } else {
      stdout.writeln('  qweb serve $targetDir');
      stdout.writeln('  qweb panel --sites-root $targetDir');
    }
  } on StateError catch (e) {
    stderr.writeln('Error: ${e.message}');
    exitCode = 73;
  } on ArgumentError catch (e) {
    stderr.writeln('Error: ${e.message}');
    exitCode = 64;
  }
}

Future<void> _webStartupCommand(List<String> args) async {
  var dir = '.';
  var hasDir = false;
  var force = false;
  var showStatus = false;
  var reset = false;

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      stdout.writeln(
        'Usage: qweb startup [dir] [--force] [--status] [--reset]\n'
        '  Runs the project startup hook (startup.quds and/or quds_web.yaml startup: commands).\n'
        '  --force   Run even if mode is `once` and it has already completed\n'
        '  --status  Print JSON startup configuration and execution state\n'
        '  --reset   Reset the `once` completion marker so startup runs again on next boot',
      );
      return;
    } else if (a == '--force' || a == '-f') {
      force = true;
    } else if (a == '--status') {
      showStatus = true;
    } else if (a == '--reset') {
      reset = true;
    } else if (!a.startsWith('-') && !hasDir) {
      dir = a;
      hasDir = true;
    } else {
      stderr.writeln('Unknown option for startup: $a');
      exitCode = 64;
      return;
    }
  }

  final absDir = Directory(dir).absolute.path;
  if (!Directory(absDir).existsSync()) {
    stderr.writeln('Directory not found: $absDir');
    exitCode = 66;
    return;
  }

  if (reset) {
    QudsWebStartupRunner.resetState(absDir);
    stdout.writeln('Startup state reset for $absDir');
    if (!force && !showStatus) return;
  }

  if (showStatus) {
    final status = QudsWebStartupRunner.readStatus(absDir);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(status));
    return;
  }

  final res = await QudsWebStartupRunner.runIfNeeded(
    absDir,
    force: force || true,
    trigger: 'cli',
    onLog: stdout.writeln,
  );
  if (res.skipped) {
    stdout.writeln('Startup skipped: ${res.skipReason ?? 'not configured'}');
    return;
  }
  if (!res.ok) {
    stderr.writeln('Startup failed: ${res.error ?? 'unknown error'}');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Startup completed cleanly in ${res.durationMs}ms '
    '(runs: ${res.state.runCount}).',
  );
}

Future<void> _webCommand(List<String> args) async {
  void printWebUsage(IOSink sink) {
    sink.writeln('Usage (shorthand: `qweb <subcommand>`):');
    sink.writeln(
        '  quds web new <dir> [--web | --api] [--framework <path|git|name>] [--name <app>] [--host 127.0.0.1] [--port 8080] [--no-pub] [--force]');
    sink.writeln(
        '  quds web init [dir] [--web | --api] [--framework <path|git|name>] [--name <app>] [--host 127.0.0.1] [--port 8080] [--no-pub] [--force]');
    sink.writeln('  quds web serve [dir] [options]');
    sink.writeln('  quds web restart [dir] [options]');
    sink.writeln('  quds web ps | list');
    sink.writeln('  quds web stop --port <port> | --pid <pid> | --all');
    sink.writeln('  quds web logs <pid-or-port>');
    sink.writeln('  quds web bump-cache <pid-or-port> <new_version>');
    sink.writeln(
        '  quds web panel [--host 127.0.0.1] [--port 9090] [--sites-root <dir>] [--allow-ip <ip/cidr>] [--tls-cert <pem> --tls-key <pem>] [--behind-tls-proxy]');
    sink.writeln(
        '  quds web add <pkg[:^x.y.z|@^x.y.z]> [--version ^x.y.z] [--dir .] [--no-pub]');
    sink.writeln(
        '  quds web remove <pkg> [pkg2 ...] [--dir .] [--keep-plugin] [--no-pub]');
    sink.writeln('  quds web framework <install|list|remove|run> [args...]');
    sink.writeln('  quds web startup [dir] [--force] [--status] [--reset]');
    sink.writeln('  quds web craft [command] [args]');
    sink.writeln(
        '  quds web site <add|list|info|start|stop|restart|recycle|remove|bind|unbind|vdir|rewrite|header|ip>');
    sink.writeln('  quds web pool <add|list|info|recycle|remove>');
    sink.writeln('  quds web gateway <start|status|reload|stop>');
    sink.writeln('  quds web service <generate|web-config>');
    sink.writeln('  quds web test [dir] [--json]');
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printWebUsage(stdout);
    return;
  }
  final sub = args.first;
  if (sub == 'test') {
    exitCode = await runQudsWebTestRunner(args.skip(1).toList());
    return;
  }
  if (sub == 'site' ||
      sub == 'sites' ||
      sub == 'pool' ||
      sub == 'pools' ||
      sub == 'gateway' ||
      sub == 'gw' ||
      sub == 'service' ||
      sub == 'svc') {
    var cliScript = Platform.script.toFilePath();
    if (cliScript.endsWith('${Platform.pathSeparator}qweb.dart')) {
      final sibling =
          '${File(cliScript).parent.path}${Platform.pathSeparator}quds.dart';
      if (File(sibling).existsSync()) {
        cliScript = sibling;
      }
    }
    exitCode = await runQudsWebHostCli(
      sub,
      args.skip(1).toList(),
      qudsCliEntrypoint: cliScript,
    );
    return;
  }
  if (sub == 'new' || sub == 'create') {
    await _webNewProject(
      args.skip(1).toList(),
      defaultMode: QudsWebMode.full,
      allowDefaultCurrentDir: false,
      commandLabel: 'qweb $sub',
    );
    return;
  }
  if (sub == 'init') {
    await _webNewProject(
      args.skip(1).toList(),
      defaultMode: QudsWebMode.full,
      allowDefaultCurrentDir: true,
      commandLabel: 'qweb init',
    );
    return;
  }
  if (sub == 'framework' || sub == 'fw') {
    await _webFrameworkCommand(args.skip(1).toList());
    return;
  }
  if (sub == 'startup') {
    await _webStartupCommand(args.skip(1).toList());
    return;
  }
  if (sub == 'serve' || sub == 'restart') {
    await _webServe(args.skip(1).toList());
    return;
  }
  if (sub == 'list' || sub == 'ps') {
    await _webPs();
    return;
  }
  if (sub == 'stop') {
    await _webStop(args.skip(1).toList());
    return;
  }
  if (sub == 'panel') {
    await _webPanel(args.skip(1).toList());
    return;
  }
  if (sub == 'craft') {
    await _craftCommand(args.skip(1).toList());
    return;
  }
  if (sub == 'bump-cache') {
    if (args.length < 3) {
      stderr.writeln('Usage: quds web bump-cache <pid-or-port> <new_version>');
      exitCode = 64;
      return;
    }
    final target = int.tryParse(args[1]);
    if (target == null) {
      stderr.writeln('Invalid port/PID: ${args[1]}');
      exitCode = 64;
      return;
    }
    final next =
        await QudsWebServerRegistry().bumpCacheVersionByTarget(target, args[2]);
    if (next == null) {
      stderr.writeln('No running server matched $target.');
      exitCode = 1;
      return;
    }
    stdout.writeln('Updated client cache version on $target -> $next');
    return;
  }
  if (sub == 'logs') {
    if (args.length < 2) {
      stderr.writeln('Usage: quds web logs <pid-or-port>');
      exitCode = 64;
      return;
    }
    final target = int.tryParse(args[1]);
    final live = await QudsWebServerRegistry().listLiveServers();
    QudsRunningServerRecord? match;
    for (final s in live) {
      if (s.record.port == target || s.record.pid == target) {
        match = s.record;
        break;
      }
    }
    if (match == null || match.logFile == null) {
      stderr.writeln('No log file found for server $target.');
      exitCode = 1;
      return;
    }
    final f = File(match.logFile!);
    stdout.write(f.existsSync() ? f.readAsStringSync() : '(empty log)\n');
    return;
  }
  if (sub == 'remove' || sub == 'rm' || sub == 'uninstall') {
    final packages = <String>[];
    var dir = '.';
    var keepPlugin = false;
    var runPub = true;
    for (var i = 1; i < args.length; i++) {
      final a = args[i];
      if (a == '-h' || a == '--help') {
        stdout.writeln(
          'Usage: quds web remove <pkg> [pkg2 ...] [--dir .] [--keep-plugin] [--no-pub]',
        );
        return;
      } else if (a == '--dir' && i + 1 < args.length) {
        dir = args[++i];
      } else if (a.startsWith('--dir=')) {
        dir = a.substring('--dir='.length);
      } else if (a == '--keep-plugin') {
        keepPlugin = true;
      } else if (a == '--no-pub') {
        runPub = false;
      } else if (a.startsWith('-')) {
        stderr.writeln('Unknown option for web remove: $a');
        exitCode = 64;
        return;
      } else {
        packages.add(a);
      }
    }
    if (packages.isEmpty) {
      stderr.writeln(
        'Usage: quds web remove <pkg> [pkg2 ...] [--dir .] [--keep-plugin] [--no-pub]',
      );
      exitCode = 64;
      return;
    }

    var anyMissing = false;
    for (var i = 0; i < packages.length; i++) {
      final pkg = packages[i];
      final isLast = i == packages.length - 1;
      try {
        final res = await removePubPluginFromProject(
          dir,
          pkg,
          removePluginFile: !keepPlugin,
          runPubGet: runPub && isLast,
          dartExecutable: _dartExecutable(),
        );
        if (!res.changed) {
          stderr.writeln('Package "$pkg" was not found in $dir.');
          anyMissing = true;
          continue;
        }
        if (res.removedFromPubspec) {
          stdout.writeln('Removed ${res.packageName} from ${res.pubspecPath}');
        }
        for (final f in res.removedFiles) {
          stdout.writeln('Removed $f');
        }
        if (runPub && isLast && res.pubGetExitCode != 0) {
          stderr.writeln(
            'dart pub get exited with ${res.pubGetExitCode}:\n${res.pubGetOutput}',
          );
          exitCode = res.pubGetExitCode;
          return;
        }
      } on ArgumentError catch (e) {
        stderr.writeln(e.message ?? e.toString());
        exitCode = 64;
        return;
      }
    }
    if (anyMissing) {
      exitCode = 1;
    }
    return;
  }

  if (sub != 'add') {
    stderr.writeln('Unknown `quds web` subcommand: $sub');
    printWebUsage(stderr);
    exitCode = 64;
    return;
  }

  final packages = <String>[];
  var version = 'any';
  var dir = '.';
  var runPub = true;
  for (var i = 1; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      stdout.writeln(
        'Usage: quds web add <pkg[:^x.y.z|@^x.y.z]> [--version ^x.y.z] [--dir .] [--no-pub]',
      );
      return;
    } else if (a == '--version' && i + 1 < args.length) {
      version = args[++i];
    } else if (a.startsWith('--version=')) {
      version = a.substring('--version='.length);
    } else if (a == '--dir' && i + 1 < args.length) {
      dir = args[++i];
    } else if (a.startsWith('--dir=')) {
      dir = a.substring('--dir='.length);
    } else if (a == '--no-pub') {
      runPub = false;
    } else if (a.startsWith('-')) {
      stderr.writeln('Unknown option for web add: $a');
      exitCode = 64;
      return;
    } else {
      packages.add(a);
    }
  }
  if (packages.isEmpty) {
    stderr.writeln(
      'Usage: quds web add <pkg[:^x.y.z|@^x.y.z]> [--version ^x.y.z] [--dir .] [--no-pub]',
    );
    exitCode = 64;
    return;
  }
  if (packages.length > 1 && version != 'any') {
    stderr.writeln(
      'Cannot use --version with multiple packages; specify inline versions instead (e.g. `qweb add crypto:^3.0.7 http:^1.2.0`).',
    );
    exitCode = 64;
    return;
  }

  final sdkRoot = await _compilerRoot();
  for (var i = 0; i < packages.length; i++) {
    final rawPkg = packages[i];
    final isLast = i == packages.length - 1;
    try {
      final res = await addPubPluginToProject(
        dir,
        rawPkg,
        versionConstraint: version,
        qudsSdkPath: sdkRoot?.path,
        runPubGet: runPub && isLast,
        dartExecutable: _dartExecutable(),
      );
      if (res.packageName == 'auth') {
        stdout.writeln(
          'Scaffolded built-in auth middleware and routes (${res.pluginFilePath})',
        );
        continue;
      }
      final verb = res.updatedExisting ? 'Updated' : 'Added';
      stdout.writeln(
        '$verb ${res.packageName} (${res.versionConstraint}) in ${res.pubspecPath}',
      );
      stdout.writeln('Generated plugin ${res.pluginFilePath}');
      if (runPub && isLast && res.pubGetExitCode != 0) {
        stderr.writeln(
          'dart pub get exited with ${res.pubGetExitCode}:\n${res.pubGetOutput}',
        );
        exitCode = res.pubGetExitCode;
        return;
      }
      final parsedName = parsePackageVersionSpec(rawPkg).name.toLowerCase();
      final hostAlias = (parsedName == 'sqlite' ||
              parsedName == 'sqlite3' ||
              parsedName == 'postgres')
          ? 'db'
          : parsedName.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
      stdout.writeln(
        'Ready! Import in any route via: use host:$hostAlias as $hostAlias',
      );
    } on ArgumentError catch (e) {
      stderr.writeln(e.message ?? e.toString());
      exitCode = 64;
      return;
    }
  }
  stdout.writeln('Then run: quds web serve $dir (or `qweb serve $dir`)');
}

Future<void> _runCraftTokensWithAutoPlugins(
  String dir,
  List<String> tokens, {
  String? frameworkDir,
  bool globalMode = false,
}) async {
  final absDir = Directory(dir).absolute.path;
  final sdkRoot = await _compilerRoot();
  final sep = Platform.pathSeparator;

  if (!globalMode) {
    final pluginFiles = discoverPluginFiles(absDir, frameworkDir: frameworkDir);
    if (pluginFiles.isNotEmpty) {
      final fwDir = frameworkDir ?? resolveFrameworkDirForProject(absDir)?.path;
      final pubspec = File('$absDir${sep}pubspec.yaml');
      if (!pubspec.existsSync() && fwDir != null) {
        final fwManifest = QudsFrameworkManifest.tryLoadFromDir(fwDir);
        if (fwManifest != null) {
          await syncFrameworkDependenciesToProject(
            absDir,
            fwManifest,
            qudsSdkPath: sdkRoot?.path,
            runPubGet: true,
            dartExecutable: _dartExecutable(),
          );
        }
      }
      if (pubspec.existsSync()) {
        final pkgConfig =
            File('$absDir$sep.dart_tool${sep}package_config.json');
        if (!pkgConfig.existsSync()) {
          var pubRes = await Process.run(
            _dartExecutable(),
            ['pub', 'get'],
            workingDirectory: absDir,
          );
          if (pubRes.exitCode != 0) {
            pubRes = await Process.run(
              _dartExecutable(),
              ['pub', 'get', '--offline'],
              workingDirectory: absDir,
            );
          }
          if (pubRes.exitCode != 0) {
            stderr.write('${pubRes.stdout}${pubRes.stderr}');
            exitCode = pubRes.exitCode;
            return;
          }
        }
        final runner = generateAutoCraftRunner(
          absDir,
          pluginFiles,
          frameworkDir: frameworkDir,
        );
        final proc = await Process.start(
          _dartExecutable(),
          ['run', runner.path, ...tokens],
          workingDirectory: absDir,
          mode: ProcessStartMode.inheritStdio,
        );
        exitCode = await proc.exitCode;
        return;
      }
    }
  }

  final cli = QudsFrameworkCli(
    absDir,
    frameworkDir: frameworkDir,
    qudsSdkPath: sdkRoot?.path,
  );
  final result = await cli.runCommandTokens(
    tokens,
    echoToStdout: true,
    globalMode: globalMode,
  );
  if (!result.succeeded) {
    if (result.error != null) stderr.writeln(result.error);
    exitCode = result.exitCode == 0 ? 1 : result.exitCode;
  }
}

Future<void> _craftCommand(List<String> args) async {
  var dir = '.';
  String? explicitFramework;
  final rest = <String>[];
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--dir' && i + 1 < args.length) {
      dir = args[++i];
    } else if (a.startsWith('--dir=')) {
      dir = a.substring('--dir='.length);
    } else if (a == '--framework' && i + 1 < args.length) {
      explicitFramework = args[++i];
    } else if (a.startsWith('--framework=')) {
      explicitFramework = a.substring('--framework='.length);
    } else {
      rest.add(a);
    }
  }

  final cli = QudsFrameworkCli(dir, frameworkDir: explicitFramework);
  if (rest.isEmpty ||
      rest.first == 'list' ||
      rest.first == '-h' ||
      rest.first == '--help') {
    final cmds = await cli.discoverCommands();
    if (cmds.isEmpty) {
      stdout.writeln(
        'No framework or project CLI commands found in $dir.\n'
        'Add .quds commands under `cli/commands/` or configure `framework:` in quds_web.yaml.',
      );
      return;
    }
    stdout.writeln('Available Quds Craft commands (${cmds.length}):');
    for (final c in cmds) {
      stdout.writeln(
        '  ${c.name.padRight(22)} [${c.sourceLabel}] ${c.description}',
      );
    }
    stdout.writeln('\nRun: qweb craft <command> [args...] [--flags]');
    return;
  }

  await _runCraftTokensWithAutoPlugins(
    dir,
    rest,
    frameworkDir: explicitFramework,
  );
}

Future<void> _webFrameworkCommand(List<String> args) async {
  void printUsage(IOSink sink) {
    sink.writeln('Usage: qweb framework <subcommand> [options]');
    sink.writeln('');
    sink.writeln('Subcommands:');
    sink.writeln(
        '  install <path|git-url> [--link] [--force] [--no-shim]   Install a Quds Web framework and register its CLI');
    sink.writeln(
        '  list                                                    List all installed Quds Web frameworks');
    sink.writeln(
        '  remove <name|cli>                                       Uninstall a framework and remove its CLI shim');
    sink.writeln(
        '  run <name|cli> [args...]                                Execute a framework command (project-first)');
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printUsage(stdout);
    return;
  }

  final sub = args.first;
  final rest = args.skip(1).toList();
  final registry = QudsFrameworkRegistry();

  if (sub == 'list' || sub == 'ls') {
    final items = registry.list();
    if (items.isEmpty) {
      stdout.writeln('No Quds Web frameworks installed yet.');
      stdout.writeln('Install one with: qweb framework install <path|git-url>');
      return;
    }
    stdout.writeln('Installed Quds Web frameworks (${items.length}):');
    for (final r in items) {
      final modeTag = r.linked ? 'linked' : 'installed';
      stdout.writeln(
        '  ${r.name.padRight(16)} cli=${r.cliName.padRight(12)} v${r.version} [$modeTag]  ${r.path}',
      );
      if (r.description.isNotEmpty) {
        stdout.writeln('    ${r.description}');
      }
    }
    return;
  }

  if (sub == 'install' || sub == 'add') {
    var link = false;
    var force = false;
    var createShim = true;
    String? source;
    for (final a in rest) {
      if (a == '--link') {
        link = true;
      } else if (a == '--force' || a == '-f') {
        force = true;
      } else if (a == '--no-shim') {
        createShim = false;
      } else if (a == '-h' || a == '--help') {
        printUsage(stdout);
        return;
      } else if (source == null && !a.startsWith('-')) {
        source = a;
      } else {
        stderr.writeln('Unexpected argument for `qweb framework install`: $a');
        exitCode = 64;
        return;
      }
    }
    if (source == null) {
      stderr.writeln(
          'Usage: qweb framework install <path|git-url> [--link] [--force]');
      exitCode = 64;
      return;
    }
    try {
      final rec = await registry.install(
        source,
        link: link,
        force: force,
        createShim: createShim,
      );
      stdout.writeln(
        'Installed framework "${rec.name}" v${rec.version} -> ${rec.path}',
      );
      if (rec.shimPath != null) {
        stdout
            .writeln('  CLI command ready: `${rec.cliName}` (${rec.shimPath})');
      }
      stdout.writeln('  Try: ${rec.cliName} list');
    } on Object catch (e) {
      stderr.writeln('Error installing framework: $e');
      exitCode = 1;
    }
    return;
  }

  if (sub == 'remove' || sub == 'uninstall' || sub == 'rm') {
    if (rest.isEmpty) {
      stderr.writeln('Usage: qweb framework remove <name|cli>');
      exitCode = 64;
      return;
    }
    final target = rest.first;
    final removed = registry.remove(target);
    if (!removed) {
      stderr.writeln('Framework "$target" is not installed.');
      exitCode = 1;
      return;
    }
    stdout.writeln('Removed framework "$target" and its CLI shim.');
    return;
  }

  if (sub == 'run') {
    if (rest.isEmpty) {
      stderr.writeln('Usage: qweb framework run <name|cli> [command...]');
      exitCode = 64;
      return;
    }
    final fwKey = rest.first;
    final cmdArgs = rest.skip(1).toList();
    var dir = '.';
    final filteredTokens = <String>[];
    for (var i = 0; i < cmdArgs.length; i++) {
      final a = cmdArgs[i];
      if (a == '--dir' && i + 1 < cmdArgs.length) {
        dir = cmdArgs[++i];
      } else if (a.startsWith('--dir=')) {
        dir = a.substring('--dir='.length);
      } else {
        filteredTokens.add(a);
      }
    }

    final absDir = Directory(dir).absolute.path;
    final sep = Platform.pathSeparator;
    final inProject = File('$absDir${sep}quds_web.yaml').existsSync() ||
        File('$absDir${sep}quds_web.yml').existsSync();

    // Project-first resolution (Laravel artisan model!):
    // Inside a project, always prefer the project's pinned `./framework/`.
    Directory? resolvedFw;
    var globalMode = false;
    if (inProject) {
      resolvedFw = resolveFrameworkDirForProject(absDir);
      if (resolvedFw == null) {
        final rec = registry.findByNameOrCli(fwKey);
        if (rec != null && Directory(rec.path).existsSync()) {
          resolvedFw = Directory(rec.path).absolute;
        }
      }
    } else {
      globalMode = true;
      final rec = registry.findByNameOrCli(fwKey);
      if (rec != null && Directory(rec.path).existsSync()) {
        resolvedFw = Directory(rec.path).absolute;
      } else if (Directory(fwKey).existsSync()) {
        resolvedFw = Directory(fwKey).absolute;
      }
    }

    if (resolvedFw == null) {
      stderr.writeln(
        'Framework "$fwKey" is not installed and no local framework was found in $absDir.\n'
        'Install it with: qweb framework install <path|git-url>',
      );
      exitCode = 1;
      return;
    }

    final manifest = QudsFrameworkManifest.tryLoadFromDir(resolvedFw.path);
    final cliLabel = manifest?.effectiveCliName ?? fwKey;

    if (filteredTokens.isEmpty ||
        filteredTokens.first == 'list' ||
        filteredTokens.first == '-h' ||
        filteredTokens.first == '--help') {
      final cli = QudsFrameworkCli(absDir, frameworkDir: resolvedFw.path);
      final cmds = await cli.discoverCommands(
        includeProjectCommands: !globalMode,
      );
      stdout.writeln(
        '${manifest?.name ?? fwKey} v${manifest?.version ?? '0.1.0'} '
        '(${globalMode ? 'global' : 'project: $absDir'})',
      );
      if (manifest != null && manifest.description.isNotEmpty) {
        stdout.writeln('  ${manifest.description}');
      }
      stdout.writeln('\nAvailable commands (${cmds.length}):');
      for (final c in cmds) {
        final isGlob = manifest?.isGlobalCommand(c.name) == true;
        final tag = isGlob ? 'global' : c.sourceLabel;
        stdout.writeln('  ${c.name.padRight(22)} [$tag] ${c.description}');
      }
      stdout.writeln('\nRun: $cliLabel <command> [args...] [--flags]');
      return;
    }

    await _runCraftTokensWithAutoPlugins(
      absDir,
      filteredTokens,
      frameworkDir: resolvedFw.path,
      globalMode: globalMode,
    );
    return;
  }

  stderr.writeln('Unknown `qweb framework` subcommand: $sub');
  printUsage(stderr);
  exitCode = 64;
}

Future<void> _webPanel(List<String> args) async {
  var host = '127.0.0.1';
  var port = 9090;
  String? dataDir;
  String? tlsCert;
  String? tlsKey;
  var behindTlsProxy = false;
  var adminUser = 'admin';
  String? adminPassword = Platform.environment['QUDS_PANEL_ADMIN_PASSWORD'];
  final allowedIps = <String>[];
  final sitesRoots = <String>[];

  void printPanelUsage(IOSink sink) {
    sink.writeln('Usage: quds web panel [options]   (shorthand: `qweb panel`)');
    sink.writeln('');
    sink.writeln(
        'Hardened control plane & web dashboard for running Quds Web servers.');
    sink.writeln('Options:');
    sink.writeln(
        '  --host <host>              Bind host (default: 127.0.0.1; non-loopback requires TLS)');
    sink.writeln('  --port <port>              Bind port (default: 9090)');
    sink.writeln(
        '  --data-dir <dir>           Panel state/audit directory (default: ~/.quds/web/panel)');
    sink.writeln(
        '  --sites-root <dir>         Allowed site root directory (repeatable; defaults to cwd)');
    sink.writeln(
        '  --allow-ip <ip/cidr,...>   Restrict panel access to specific IPs or IPv4 CIDRs');
    sink.writeln(
        '  --tls-cert <pem>           TLS certificate chain PEM for HTTPS');
    sink.writeln('  --tls-key <pem>            TLS private key PEM for HTTPS');
    sink.writeln(
        '  --behind-tls-proxy         Allow non-loopback binding behind an HTTPS reverse proxy');
    sink.writeln(
        '  --admin-user <name>        Initial bootstrap admin username (default: admin)');
    sink.writeln(
        '  --admin-password <pass>    Initial bootstrap admin password (or QUDS_PANEL_ADMIN_PASSWORD)');
  }

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      printPanelUsage(stdout);
      return;
    } else if (a == '--host' && i + 1 < args.length) {
      host = args[++i];
    } else if (a.startsWith('--host=')) {
      host = a.substring('--host='.length);
    } else if (a == '--port' && i + 1 < args.length) {
      final parsed = int.tryParse(args[++i]);
      if (parsed == null || parsed < 0 || parsed > 65535) {
        stderr.writeln('Invalid --port value.');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a.startsWith('--port=')) {
      final parsed = int.tryParse(a.substring('--port='.length));
      if (parsed == null || parsed < 0 || parsed > 65535) {
        stderr.writeln('Invalid --port value.');
        exitCode = 64;
        return;
      }
      port = parsed;
    } else if (a == '--data-dir' && i + 1 < args.length) {
      dataDir = args[++i];
    } else if (a.startsWith('--data-dir=')) {
      dataDir = a.substring('--data-dir='.length);
    } else if (a == '--sites-root' && i + 1 < args.length) {
      sitesRoots.add(args[++i]);
    } else if (a.startsWith('--sites-root=')) {
      sitesRoots.add(a.substring('--sites-root='.length));
    } else if (a == '--allow-ip' && i + 1 < args.length) {
      allowedIps.addAll(args[++i].split(','));
    } else if (a.startsWith('--allow-ip=')) {
      allowedIps.addAll(a.substring('--allow-ip='.length).split(','));
    } else if (a == '--tls-cert' && i + 1 < args.length) {
      tlsCert = args[++i];
    } else if (a.startsWith('--tls-cert=')) {
      tlsCert = a.substring('--tls-cert='.length);
    } else if (a == '--tls-key' && i + 1 < args.length) {
      tlsKey = args[++i];
    } else if (a.startsWith('--tls-key=')) {
      tlsKey = a.substring('--tls-key='.length);
    } else if (a == '--behind-tls-proxy') {
      behindTlsProxy = true;
    } else if (a == '--admin-user' && i + 1 < args.length) {
      adminUser = args[++i];
    } else if (a.startsWith('--admin-user=')) {
      adminUser = a.substring('--admin-user='.length);
    } else if (a == '--admin-password' && i + 1 < args.length) {
      adminPassword = args[++i];
    } else if (a.startsWith('--admin-password=')) {
      adminPassword = a.substring('--admin-password='.length);
    } else {
      stderr.writeln('Unknown option for `quds web panel`: $a');
      printPanelUsage(stderr);
      exitCode = 64;
      return;
    }
  }

  if (sitesRoots.isEmpty) {
    sitesRoots.add(Directory.current.absolute.path);
  }

  final registry = QudsWebServerRegistry();
  final store = QudsPanelStore(
    dataDir: dataDir,
    allowedSiteRoots: sitesRoots,
  );
  final generatedPass = store.ensureBootstrapAdmin(
    username: adminUser,
    password: adminPassword,
  );

  var cliScript = Platform.script.toFilePath();
  if (cliScript.endsWith('${Platform.pathSeparator}qweb.dart')) {
    final sibling =
        '${File(cliScript).parent.path}${Platform.pathSeparator}quds.dart';
    if (File(sibling).existsSync()) {
      cliScript = sibling;
    }
  }

  final panel = QudsPanelServer(
    store: store,
    registry: registry,
    host: host,
    port: port,
    tlsCertPath: tlsCert,
    tlsKeyPath: tlsKey,
    behindTlsProxy: behindTlsProxy,
    allowedIps: allowedIps,
    qudsCliEntrypoint: cliScript,
  );

  try {
    await panel.start();
  } on Object catch (error) {
    stderr.writeln('Failed to start Quds Web Panel: $error');
    exitCode = 1;
    return;
  }

  stdout.writeln('Quds Web Panel running at ${panel.uri}');
  stdout.writeln('  Data dir:      ${store.dataDir}');
  stdout.writeln('  Allowed roots: ${store.allowedSiteRoots.join(", ")}');
  stdout.writeln(
    '  Security:      PBKDF2-SHA256 • 2FA TOTP • Ed25519 Device Auth • CSRF • Strict CSP'
    '${panel.isSecureTransport ? " • TLS" : " • Loopback-Only"}',
  );
  if (generatedPass != null) {
    stdout.writeln('');
    stdout.writeln('Initial admin credentials (shown once):');
    stdout.writeln('  Username: $adminUser');
    stdout.writeln('  Password: $generatedPass');
    stdout.writeln(
        'Tip: Enable 2FA TOTP in the Security tab right after signing in.');
  }
  stdout.writeln('');
  stdout.writeln('Press Ctrl+C to stop Quds Web Panel gracefully.');

  final done = Completer<void>();
  Future<void> shutdown() async {
    if (done.isCompleted) return;
    done.complete();
    await panel.close(force: false);
    stdout.writeln('Quds Web Panel stopped.');
  }

  StreamSubscription<ProcessSignal>? sigInt;
  StreamSubscription<ProcessSignal>? sigTerm;
  sigInt = ProcessSignal.sigint.watch().listen((_) => unawaited(shutdown()));
  if (!Platform.isWindows) {
    sigTerm =
        ProcessSignal.sigterm.watch().listen((_) => unawaited(shutdown()));
  }
  await done.future;
  await sigInt.cancel();
  await sigTerm?.cancel();
}

// ---------------------------------------------------------------------------
// QBC Binary Bytecode & Ed25519 Keygen CLI Commands
// ---------------------------------------------------------------------------

Uint8List _loadKeyFileOrBase64(String pathOrEncoded, int expectedBytes) {
  final f = File(pathOrEncoded);
  final raw =
      f.existsSync() ? f.readAsStringSync().trim() : pathOrEncoded.trim();
  final decoded = decodeBase64UrlStrict(raw);
  if (decoded.length != expectedBytes) {
    throw FormatException(
      'Expected $expectedBytes-byte key in `$pathOrEncoded`, got ${decoded.length} bytes.',
    );
  }
  return decoded;
}

Future<void> _keygenCommand(List<String> args) async {
  var prefix = 'quds_signing';
  for (var i = 0; i < args.length; i++) {
    if ((args[i] == '-o' || args[i] == '--out') && i + 1 < args.length) {
      prefix = args[++i];
    } else if (args[i] == '-h' || args[i] == '--help') {
      stdout.writeln('Usage: quds keygen [-o <prefix>]');
      stdout.writeln(
          'Generates an RFC 8032 Ed25519 signing key pair (<prefix>.key and <prefix>.pub).');
      return;
    }
  }
  final pair = generateEd25519KeyPair();
  final keyFile = File('$prefix.key');
  final pubFile = File('$prefix.pub');
  keyFile.parent.createSync(recursive: true);
  keyFile.writeAsStringSync('${pair.seedBase64Url}\n');
  pubFile.writeAsStringSync('${pair.publicKeyBase64Url}\n');
  stdout.writeln('Generated Ed25519 key pair:');
  stdout.writeln('  Private seed: ${keyFile.path} (KEEP SECRET)');
  stdout.writeln('  Public key:   ${pubFile.path}');
  stdout.writeln('  Fingerprint:  ${pair.fingerprint}');
}

Future<void> _compileQbcCommand(List<String> args) async {
  if (args.isEmpty || args.contains('-h') || args.contains('--help')) {
    stdout.writeln(
        'Usage: quds compile-qbc <input.quds|dir> [-o <out.qbc>] [--sign <keyfile>] [--bundle]');
    return;
  }
  final inputPath = args.first;
  String? outPath;
  String? signPath;
  var forceBundle = false;
  var entryPoint = 'main.quds';
  for (var i = 1; i < args.length; i++) {
    final a = args[i];
    if ((a == '-o' || a == '--out') && i + 1 < args.length) {
      outPath = args[++i];
    } else if ((a == '--sign' || a == '-s') && i + 1 < args.length) {
      signPath = args[++i];
    } else if (a == '--entry' && i + 1 < args.length) {
      entryPoint = args[++i];
    } else if (a == '--bundle') {
      forceBundle = true;
    }
  }

  Uint8List? signingSeed;
  if (signPath != null) {
    signingSeed = _loadKeyFileOrBase64(signPath, 32);
  }

  final dir = Directory(inputPath);
  Uint8List bytes;
  String kindLabel;
  if (dir.existsSync()) {
    final files = <String, String>{};
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.quds')) {
        final rel = entity.path
            .substring(dir.path.length)
            .replaceAll('\\', '/')
            .replaceFirst(RegExp(r'^/'), '');
        files[rel] = entity.readAsStringSync();
      }
    }
    if (files.isEmpty) {
      stderr.writeln('No .quds files found in `$inputPath`.');
      exitCode = 1;
      return;
    }
    if (!files.containsKey(entryPoint)) {
      entryPoint = files.keys.first;
    }
    final bundle = QbcBundle.compileFromSources(
      entryPoint: entryPoint,
      files: files,
    );
    bytes = QbcCodec.encodeBundle(bundle, signingSeed: signingSeed);
    kindLabel =
        'bundle (${files.length} files, ${bundle.compiledPrograms.length} Tier-1)';
    outPath ??= '${dir.path.replaceAll(RegExp(r'[/\\]+$'), '')}.qbc';
  } else {
    final f = File(inputPath);
    if (!f.existsSync()) {
      stderr.writeln('File not found: `$inputPath`.');
      exitCode = 1;
      return;
    }
    final src = f.readAsStringSync();
    final baseName = f.uri.pathSegments.last;
    outPath ??= inputPath.endsWith('.quds')
        ? '${inputPath.substring(0, inputPath.length - 5)}.qbc'
        : '$inputPath.qbc';
    final tier1 = forceBundle
        ? null
        : QudsBytecodeCompiler.tryCompileSource(src, file: baseName);
    if (tier1 != null) {
      bytes = QbcCodec.encodeProgram(tier1, signingSeed: signingSeed);
      kindLabel = 'tier1 (${tier1.functions.length} functions)';
    } else {
      final bundle = QbcBundle.compileFromSources(
        entryPoint: baseName,
        files: {baseName: src},
      );
      bytes = QbcCodec.encodeBundle(bundle, signingSeed: signingSeed);
      kindLabel = 'bundle (1 file)';
    }
  }

  final outFile = File(outPath);
  outFile.parent.createSync(recursive: true);
  outFile.writeAsBytesSync(bytes);
  final info = QbcCodec.inspect(bytes);
  stdout.writeln(
      'Compiled $kindLabel -> ${outFile.path} (${bytes.length} bytes)');
  stdout.writeln('  SHA-256:   ${info.sha256Hex}');
  if (info.isSigned) {
    stdout.writeln('  Signed by: ${info.signerFingerprint}');
  }
}

Future<void> _verifyQbcCommand(List<String> args) async {
  if (args.isEmpty || args.contains('-h') || args.contains('--help')) {
    stdout.writeln('Usage: quds verify-qbc <file.qbc> [--pubkey <pubfile>]');
    return;
  }
  final path = args.first;
  String? pubPath;
  for (var i = 1; i < args.length; i++) {
    if ((args[i] == '--pubkey' || args[i] == '-k') && i + 1 < args.length) {
      pubPath = args[++i];
    }
  }
  final f = File(path);
  if (!f.existsSync()) {
    stderr.writeln('File not found: `$path`.');
    exitCode = 1;
    return;
  }
  final pubKey = pubPath != null ? _loadKeyFileOrBase64(pubPath, 32) : null;
  final info = QbcCodec.inspect(f.readAsBytesSync(), trustedPublicKey: pubKey);
  stdout
      .writeln('QBC Verification: ${info.validEnvelope ? "VALID" : "INVALID"}');
  stdout.writeln(
      '  Format:    QBC v${info.formatVersion} (${info.kind?.name ?? "unknown"})');
  stdout.writeln('  Payload:   ${info.payloadBytes} bytes');
  stdout.writeln(
      '  SHA-256:   ${info.sha256Hex} (${info.sha256Valid ? "ok" : "MISMATCH"})');
  stdout.writeln(
      '  Signed:    ${info.isSigned ? "yes (${info.signerFingerprint})" : "no"}');
  if (info.signatureValid != null) {
    stdout.writeln('  Signature: ${info.signatureValid! ? "ok" : "INVALID"}');
  }
  if (info.trustedSignerMatch != null) {
    stdout.writeln(
        '  Trusted:   ${info.trustedSignerMatch! ? "yes" : "UNTRUSTED"}');
  }
  if (info.bytecodeValid != null) {
    stdout.writeln(
        '  Bytecode:  ${info.bytecodeValid! ? "verified" : "INVALID"}');
  }
  if (info.functionNames.isNotEmpty) {
    stdout.writeln('  Functions: ${info.functionNames.join(", ")}');
  }
  if (info.filePaths.isNotEmpty) {
    stdout.writeln('  Files:     ${info.filePaths.join(", ")}');
  }
  if (info.errors.isNotEmpty) {
    for (final err in info.errors) {
      stderr.writeln('  ERROR: $err');
    }
    exitCode = 1;
  }
}

Future<void> _runQbcCommand(List<String> args) async {
  if (args.isEmpty || args.contains('-h') || args.contains('--help')) {
    stdout.writeln(
        'Usage: quds run-qbc <file.qbc> [--pubkey <pubfile>] [--require-signature]');
    return;
  }
  final path = args.first;
  String? pubPath;
  var requireSig = false;
  for (var i = 1; i < args.length; i++) {
    if ((args[i] == '--pubkey' || args[i] == '-k') && i + 1 < args.length) {
      pubPath = args[++i];
    } else if (args[i] == '--require-signature') {
      requireSig = true;
    }
  }
  final f = File(path);
  if (!f.existsSync()) {
    stderr.writeln('File not found: `$path`.');
    exitCode = 1;
    return;
  }
  final pubKey = pubPath != null ? _loadKeyFileOrBase64(pubPath, 32) : null;
  final session = QudsSession(policy: QudsExecutionPolicy.standard());
  final res = await session.runQbc(
    f.readAsBytesSync(),
    trustedPublicKey: pubKey,
    requireSignature: requireSig,
  );
  for (final line in res.printedLines) {
    stdout.writeln(line);
  }
  if (!res.succeeded) {
    stderr.writeln('Execution failed: ${res.error}');
    exitCode = 1;
  } else if (res.printedLines.isEmpty && res.value != null) {
    stdout.writeln(qudsFormatValue(res.value));
  }
  await session.dispose();
}

// ---------------------------------------------------------------------------
// Quds CodePush OTA CLI (`quds push serve|bundle|release|rollout|rollback|status`)
// ---------------------------------------------------------------------------

Map<String, String> _loadCodePushYamlConfig([String? dirPath]) {
  final file = File(dirPath == null ? 'quds.yaml' : '$dirPath/quds.yaml');
  if (!file.existsSync()) return const {};
  final result = <String, String>{};
  var inSection = false;
  for (final rawLine in file.readAsLinesSync()) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final indent = rawLine.length - rawLine.trimLeft().length;
    if (indent == 0) {
      inSection = trimmed == 'codepush:';
      continue;
    }
    if (!inSection) continue;
    final idx = trimmed.indexOf(':');
    if (idx <= 0) continue;
    final k = trimmed.substring(0, idx).trim();
    var v = trimmed.substring(idx + 1).trim();
    if ((v.startsWith('"') && v.endsWith('"')) ||
        (v.startsWith("'") && v.endsWith("'"))) {
      v = v.substring(1, v.length - 1);
    }
    result[k] = v;
  }
  return result;
}

Future<void> _pushCommand(List<String> args) async {
  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    stdout.writeln('Quds CodePush OTA CLI:');
    stdout.writeln(
        '  quds push serve [--host 127.0.0.1] [--port 8790] [--data .quds_codepush] [--token <secret>] [--pubkey <pub>]');
    stdout.writeln(
        '  quds push bundle [<ota_dir>] [-o <assets/ota/baseline.qbc>] [--sign <key>] [--entry <app.quds>]');
    stdout.writeln(
        '  quds push release [<dir|file.quds>] [--app <id>] [--version <v>] [--channel prod] [--min-native 1.0.0] [--rollout 100] [--sign <key>] [--server <url>] [--token <secret>]');
    stdout.writeln(
        '  quds push rollout [--app <id>] --release <relId> --percent <0..100> [--channel prod] [--server <url>] [--token <secret>]');
    stdout.writeln(
        '  quds push rollback [--app <id>] [--channel prod] [--release <relId>] [--server <url>] [--token <secret>]');
    stdout.writeln('  quds push status [--app <id>] [--server <url>]');
    stdout.writeln(
        '  (Inside a project with `codepush:` in quds.yaml, --app, --sign, --server, --channel, and ota_dir are filled automatically!)');
    return;
  }

  final sub = args.first;
  final rest = args.skip(1).toList();
  final cfg = _loadCodePushYamlConfig();

  String? opt(String name, [String? alias]) {
    for (var i = 0; i < rest.length - 1; i++) {
      if (rest[i] == name || (alias != null && rest[i] == alias)) {
        return rest[i + 1];
      }
    }
    return null;
  }

  String? firstPositional() {
    const valueFlags = {
      '--host',
      '--port',
      '-p',
      '--data',
      '--token',
      '--pubkey',
      '--server',
      '--app',
      '--version',
      '--channel',
      '--min-native',
      '--rollout',
      '--release',
      '--sign',
      '--entry',
      '--percent',
      '-o',
      '--out',
    };
    for (var i = 0; i < rest.length; i++) {
      if (valueFlags.contains(rest[i])) {
        i++;
      } else if (!rest[i].startsWith('-')) {
        return rest[i];
      }
    }
    return null;
  }

  if (sub == 'serve') {
    final host = opt('--host') ?? '127.0.0.1';
    final port = int.tryParse(opt('--port', '-p') ?? '8790') ?? 8790;
    final dataDir = opt('--data') ?? '.quds_codepush';
    final token = opt('--token');
    final pubPath = opt('--pubkey') ?? cfg['pub_key'];
    final pubKey = pubPath != null && pubPath.isNotEmpty
        ? _loadKeyFileOrBase64(pubPath, 32)
        : null;
    final server = QudsCodePushServer(
      dataDir: dataDir,
      adminToken: token,
      trustedPublishPublicKey: pubKey,
    );
    final uri = await server.start(host: host, port: port);
    stdout.writeln('Quds CodePush Server listening at $uri');
    stdout.writeln('  Data dir: $dataDir');
    final done = Completer<void>();
    final subInt = ProcessSignal.sigint.watch().listen((_) {
      if (!done.isCompleted) done.complete();
    });
    await done.future;
    await subInt.cancel();
    await server.close();
    return;
  }

  Map<String, String> collectQudsFiles(String inputPath, String defaultEntry) {
    final files = <String, String>{};
    final dir = Directory(inputPath);
    if (dir.existsSync()) {
      final prefix =
          dir.path.replaceAll('\\', '/').replaceFirst(RegExp(r'/$'), '');
      for (final ent in dir.listSync(recursive: true)) {
        if (ent is File && ent.path.endsWith('.quds')) {
          final full = ent.path.replaceAll('\\', '/');
          final rel = full.startsWith('$prefix/')
              ? full.substring(prefix.length + 1)
              : full;
          files[rel] = ent.readAsStringSync();
        }
      }
    } else {
      final f = File(inputPath);
      if (!f.existsSync()) {
        throw FileSystemException('OTA source not found', inputPath);
      }
      files[f.uri.pathSegments.last] = f.readAsStringSync();
    }
    return files;
  }

  if (sub == 'bundle') {
    final input = firstPositional() ?? cfg['ota_dir'] ?? 'ota';
    final outPath =
        opt('--out', '-o') ?? cfg['baseline'] ?? 'assets/ota/baseline.qbc';
    final appId = opt('--app') ?? cfg['app'] ?? 'quds_app';
    final version = opt('--version') ?? '1.0.0';
    final signPath = opt('--sign') ?? cfg['sign_key'];
    final files = collectQudsFiles(input, cfg['entry'] ?? 'app.quds');
    if (files.isEmpty) {
      stderr.writeln('No .quds files found in $input');
      exitCode = 1;
      return;
    }
    var entryPoint = opt('--entry') ?? cfg['entry'] ?? 'app.quds';
    if (!files.containsKey(entryPoint)) {
      entryPoint = files.keys.first;
    }
    final seed = signPath != null && signPath.isNotEmpty
        ? _loadKeyFileOrBase64(signPath, 32)
        : null;
    final bundle = QbcBundle.compileFromSources(
      entryPoint: entryPoint,
      files: files,
      metadata: {'appId': appId, 'version': version},
    );
    final qbcBytes = QbcCodec.encodeBundle(bundle, signingSeed: seed);
    final outFile = File(outPath)..parent.createSync(recursive: true);
    outFile.writeAsBytesSync(qbcBytes);
    stdout.writeln(
      'Bundled OTA baseline -> ${outFile.path} (${qbcBytes.length} bytes, ${files.length} file(s), ${seed != null ? "Ed25519 signed" : "unsigned"})',
    );
    return;
  }

  final serverUrl = opt('--server') ?? cfg['server'] ?? 'http://127.0.0.1:8790';
  final token = opt('--token');
  final http = HttpClient();
  try {
    Future<(int, String)> postJson(
        String path, Map<String, Object?> body) async {
      final req = await http.postUrl(Uri.parse(serverUrl).resolve(path));
      req.headers.contentType = ContentType.json;
      if (token != null && token.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      req.write(jsonEncode(body));
      final res = await req.close();
      final text = await utf8.decoder.bind(res).join();
      return (res.statusCode, text);
    }

    switch (sub) {
      case 'release':
        final input = firstPositional() ?? cfg['ota_dir'];
        if (input == null || input.isEmpty) {
          stderr.writeln(
              'Missing input file or directory for `quds push release` (or add `codepush: ota_dir:` in quds.yaml).');
          exitCode = 64;
          return;
        }
        final appId = opt('--app') ?? cfg['app'] ?? '';
        final version = opt('--version') ?? '1.0.0';
        final channel = opt('--channel') ?? cfg['channel'] ?? 'prod';
        final minNative = opt('--min-native') ?? '1.0.0';
        final rollout = int.tryParse(opt('--rollout') ?? '100') ?? 100;
        final releaseId =
            opt('--release') ?? 'rel_${DateTime.now().millisecondsSinceEpoch}';
        final signPath = opt('--sign') ?? cfg['sign_key'];
        if (appId.isEmpty || signPath == null || signPath.isEmpty) {
          stderr.writeln(
              'Both --app <id> and --sign <keyfile> are required (or configure `codepush:` in quds.yaml).');
          exitCode = 64;
          return;
        }
        final seed = _loadKeyFileOrBase64(signPath, 32);
        final files = collectQudsFiles(input, cfg['entry'] ?? 'app.quds');
        var entryPoint = opt('--entry') ?? cfg['entry'] ?? 'main.quds';
        if (!files.containsKey(entryPoint) && files.isNotEmpty) {
          entryPoint = files.keys.first;
        }
        final bundle = QbcBundle.compileFromSources(
          entryPoint: entryPoint,
          files: files,
          metadata: {'appId': appId, 'version': version},
        );
        final qbcBytes = QbcCodec.encodeBundle(bundle, signingSeed: seed);
        final manifest = QudsCodePushReleaseManifest(
          appId: appId,
          channel: channel,
          releaseId: releaseId,
          version: version,
          minNativeVersion: minNative,
          rolloutPercent: rollout,
          bundleSha256: qudsSha256Hex(qbcBytes),
          bundleSizeBytes: qbcBytes.length,
          fileHashes: bundle.computeFileHashes(),
          createdAtIso: DateTime.now().toUtc().toIso8601String(),
        ).sign(seed);
        final (code, text) = await postJson('/api/codepush/releases', {
          'manifest': manifest.toJson(),
          'qbcBase64': base64Encode(qbcBytes),
        });
        stdout.writeln(text);
        if (code < 200 || code >= 300) exitCode = 1;

      case 'rollout':
        final (code, text) = await postJson('/api/codepush/rollout', {
          'appId': opt('--app') ?? cfg['app'] ?? '',
          'channel': opt('--channel') ?? cfg['channel'] ?? 'prod',
          'releaseId': opt('--release') ?? '',
          'rolloutPercent': int.tryParse(opt('--percent') ?? '100') ?? 100,
        });
        stdout.writeln(text);
        if (code < 200 || code >= 300) exitCode = 1;

      case 'rollback':
        final (code, text) = await postJson('/api/codepush/rollback', {
          'appId': opt('--app') ?? cfg['app'] ?? '',
          'channel': opt('--channel') ?? cfg['channel'] ?? 'prod',
          if (opt('--release') != null) 'releaseId': opt('--release'),
        });
        stdout.writeln(text);
        if (code < 200 || code >= 300) exitCode = 1;

      case 'status':
        final appId = opt('--app') ?? cfg['app'] ?? '';
        final req = await http.getUrl(
          Uri.parse(serverUrl)
              .resolve('/api/codepush/status/${Uri.encodeComponent(appId)}'),
        );
        final res = await req.close();
        stdout.writeln(await utf8.decoder.bind(res).join());
        if (res.statusCode < 200 || res.statusCode >= 300) exitCode = 1;

      default:
        stderr.writeln('Unknown `quds push` subcommand: $sub');
        exitCode = 64;
    }
  } finally {
    http.close(force: true);
  }
}

// ---------------------------------------------------------------------------
// Quds Edge Workers CLI (`quds worker serve|deploy|list|logs|delete`)
// ---------------------------------------------------------------------------

Future<void> _workerCommand(List<String> args) async {
  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    stdout.writeln('Quds Edge Workers CLI:');
    stdout.writeln(
        '  quds worker serve [--host 127.0.0.1] [--port 8791] [--token <secret>] [--pubkey <pub>]');
    stdout.writeln(
        '  quds worker deploy <name> <file.quds|file.qbc> [--tenant <id>] [--server <url>] [--token <secret>] [--max-steps 500000] [--timeout-ms 100] [--rps 200]');
    stdout.writeln('  quds worker list [--server <url>]');
    stdout.writeln('  quds worker logs <name> [--server <url>]');
    stdout.writeln(
        '  quds worker delete <name> [--server <url>] [--token <secret>]');
    return;
  }

  final sub = args.first;
  final rest = args.skip(1).toList();
  String? opt(String name, [String? alias]) {
    for (var i = 0; i < rest.length - 1; i++) {
      if (rest[i] == name || (alias != null && rest[i] == alias)) {
        return rest[i + 1];
      }
    }
    return null;
  }

  if (sub == 'serve') {
    final host = opt('--host') ?? '127.0.0.1';
    final port = int.tryParse(opt('--port', '-p') ?? '8791') ?? 8791;
    final token = opt('--token');
    final pubPath = opt('--pubkey');
    final pubKey = pubPath != null ? _loadKeyFileOrBase64(pubPath, 32) : null;
    final server = QudsEdgeWorkerServer(
      runtime: QudsEdgeWorkerRuntime(
        trustedDeployPublicKey: pubKey,
        requireSignedQbc: pubKey != null,
      ),
      adminToken: token,
    );
    final uri = await server.start(host: host, port: port);
    stdout.writeln('Quds Edge Workers Server listening at $uri');
    stdout.writeln('  Data plane:    $uri/w/<workerName>');
    stdout.writeln('  Control plane: $uri/api/workers');
    final done = Completer<void>();
    final subInt = ProcessSignal.sigint.watch().listen((_) {
      if (!done.isCompleted) done.complete();
    });
    await done.future;
    await subInt.cancel();
    await server.close();
    return;
  }

  final serverUrl = opt('--server') ?? 'http://127.0.0.1:8791';
  final token = opt('--token');
  final http = HttpClient();
  try {
    switch (sub) {
      case 'deploy':
        if (rest.length < 2) {
          stderr
              .writeln('Usage: quds worker deploy <name> <file.quds|file.qbc>');
          exitCode = 64;
          return;
        }
        final name = rest[0];
        final file = File(rest[1]);
        if (!file.existsSync()) {
          stderr.writeln('File not found: ${file.path}');
          exitCode = 1;
          return;
        }
        final isQbc = file.path.endsWith('.qbc');
        final quota = QudsWorkerQuota(
          maxSteps: int.tryParse(opt('--max-steps') ?? '500000') ?? 500000,
          timeoutMs: int.tryParse(opt('--timeout-ms') ?? '100') ?? 100,
          maxRequestsPerSecond: int.tryParse(opt('--rps') ?? '200') ?? 200,
        );
        final req = await http
            .postUrl(Uri.parse(serverUrl).resolve('/api/workers/deploy'));
        req.headers.contentType = ContentType.json;
        if (token != null && token.isNotEmpty) {
          req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        }
        req.write(jsonEncode({
          'name': name,
          if (opt('--tenant') != null) 'tenantId': opt('--tenant'),
          if (isQbc)
            'qbcBase64': base64Encode(file.readAsBytesSync())
          else
            'source': file.readAsStringSync(),
          'quota': quota.toJson(),
        }));
        final res = await req.close();
        stdout.writeln(await utf8.decoder.bind(res).join());
        if (res.statusCode < 200 || res.statusCode >= 300) exitCode = 1;

      case 'list':
        final req =
            await http.getUrl(Uri.parse(serverUrl).resolve('/api/workers'));
        final res = await req.close();
        stdout.writeln(await utf8.decoder.bind(res).join());

      case 'logs':
        if (rest.isEmpty) {
          stderr.writeln('Usage: quds worker logs <name>');
          exitCode = 64;
          return;
        }
        final req = await http.getUrl(
          Uri.parse(serverUrl)
              .resolve('/api/workers/${Uri.encodeComponent(rest.first)}/logs'),
        );
        final res = await req.close();
        stdout.writeln(await utf8.decoder.bind(res).join());
        if (res.statusCode < 200 || res.statusCode >= 300) exitCode = 1;

      case 'delete':
        if (rest.isEmpty) {
          stderr.writeln('Usage: quds worker delete <name>');
          exitCode = 64;
          return;
        }
        final req = await http.deleteUrl(
          Uri.parse(serverUrl)
              .resolve('/api/workers/${Uri.encodeComponent(rest.first)}'),
        );
        if (token != null && token.isNotEmpty) {
          req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        }
        final res = await req.close();
        stdout.writeln(await utf8.decoder.bind(res).join());
        if (res.statusCode < 200 || res.statusCode >= 300) exitCode = 1;

      default:
        stderr.writeln('Unknown `quds worker` subcommand: $sub');
        exitCode = 64;
    }
  } finally {
    http.close(force: true);
  }
}

// ============================================================================
// Quds Universal Plugin Platform CLI (`quds plugin init|pack|inspect`)
// ============================================================================

Future<void> _pluginCommand(List<String> args) async {
  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    stdout.writeln('Quds Universal Plugin Platform (.qpkg) commands:');
    stdout
        .writeln('  quds plugin init <name> [--dir <path>] [--author <name>]');
    stdout.writeln(
        '  quds plugin pack <dir> [-o <out.qpkg>] [--sign <keyfile>] [--no-bytecode]');
    stdout.writeln(
        '  quds plugin inspect <file.qpkg> [--pubkey <pubfile>] [--json]');
    return;
  }

  final sub = args.first;
  final tail = args.skip(1).toList();
  String? opt(String flag, [String? short]) {
    for (var i = 0; i < tail.length - 1; i++) {
      if (tail[i] == flag || (short != null && tail[i] == short)) {
        return tail[i + 1];
      }
    }
    return null;
  }

  final hasFlag = (String flag) => tail.contains(flag);
  final positional = <String>[];
  const valueFlags = {
    '--dir',
    '--author',
    '-o',
    '--out',
    '--sign',
    '-s',
    '--pubkey',
    '-p'
  };
  for (var i = 0; i < tail.length; i++) {
    if (valueFlags.contains(tail[i])) {
      i++;
    } else if (!tail[i].startsWith('-')) {
      positional.add(tail[i]);
    }
  }

  switch (sub) {
    case 'init':
      if (positional.isEmpty) {
        stderr.writeln('Usage: quds plugin init <name> [--dir <path>]');
        exitCode = 64;
        return;
      }
      final rawName = positional.first;
      final id = rawName
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final targetDir = Directory(opt('--dir') ?? id);
      targetDir.createSync(recursive: true);
      final assetsDir = Directory('${targetDir.path}/assets')
        ..createSync(recursive: true);

      final manifest = QudsPluginManifest(
        id: id.isEmpty ? 'quds_plugin' : id,
        name: rawName,
        version: '1.0.0',
        author: opt('--author') ?? 'Quds Developer',
        description: 'Universal .qpkg plugin for Quds host applications',
        entryPoint: 'main.quds',
        hooks: const ['onTransform'],
        requestedCapabilities: const ['quds:math'],
        priority: 10,
      );
      File('${targetDir.path}/plugin.json').writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(manifest.toJson())}\n',
      );
      File('${targetDir.path}/main.quds').writeAsStringSync('''
# Quds Universal Plugin — ${manifest.name}
onTransform(payload: Map) -> Map:
  value = payload["value"] ?? 0
  return map:
    "value": value
    "plugin": "${manifest.id}"
    "version": "${manifest.version}"
''');
      File('${assetsDir.path}/README.txt').writeAsStringSync(
        'Bundled asset for plugin ${manifest.id} v${manifest.version}\n',
      );
      stdout.writeln('Initialized Quds plugin at ${targetDir.path}/');
      stdout.writeln('  plugin.json');
      stdout.writeln('  main.quds');
      stdout.writeln('  assets/README.txt');

    case 'pack':
      if (positional.isEmpty) {
        stderr.writeln(
            'Usage: quds plugin pack <dir> [-o <out.qpkg>] [--sign <keyfile>]');
        exitCode = 64;
        return;
      }
      final dir = Directory(positional.first);
      if (!dir.existsSync()) {
        stderr.writeln('Plugin directory not found: ${dir.path}');
        exitCode = 1;
        return;
      }
      final manifestFile = File('${dir.path}/plugin.json');
      if (!manifestFile.existsSync()) {
        stderr.writeln('Missing plugin.json inside ${dir.path}');
        exitCode = 1;
        return;
      }
      final manifestJson = Map<String, Object?>.from(
        jsonDecode(manifestFile.readAsStringSync()) as Map,
      );
      final manifest = QudsPluginManifest.fromJson(manifestJson);

      final files = <String, String>{};
      final assets = <String, Uint8List>{};
      final dirPrefix =
          dir.path.replaceAll('\\', '/').replaceFirst(RegExp(r'/$'), '');
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File) continue;
        final full = entity.path.replaceAll('\\', '/');
        final rel = full.startsWith('$dirPrefix/')
            ? full.substring(dirPrefix.length + 1)
            : full;
        if (rel == 'plugin.json' || rel.endsWith('.qpkg')) continue;
        if (rel.startsWith('assets/')) {
          assets[rel.substring('assets/'.length)] = entity.readAsBytesSync();
        } else if (rel.endsWith('.quds')) {
          files[rel] = entity.readAsStringSync();
        }
      }

      Uint8List? signingSeed;
      final signPath = opt('--sign', '-s');
      if (signPath != null) {
        signingSeed = _loadKeyFileOrBase64(signPath, 32);
      }

      final pkg = QpkgPackage.build(
        manifest: manifest,
        files: files,
        assets: assets,
        includeBytecode: !hasFlag('--no-bytecode'),
      );
      final encoded = QpkgCodec.encode(pkg, signingSeed: signingSeed);
      final outPath =
          opt('--out', '-o') ?? '${manifest.id}-${manifest.version}.qpkg';
      File(outPath)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(encoded);
      final info = QpkgCodec.inspect(encoded);
      stdout.writeln('Packed .qpkg -> $outPath (${encoded.length} bytes)');
      stdout.writeln('  Plugin:   ${manifest.id} v${manifest.version}');
      stdout.writeln('  Hooks:    ${manifest.hooks.join(', ')}');
      stdout.writeln(
          '  Files:    ${info.sourceFileCount} source(s), ${info.assetCount} asset(s)');
      stdout.writeln(
          '  Bytecode: ${info.hasTier1Bytecode ? 'Tier-1 (${info.bytecodeFunctionCount} fns)' : 'Universal VM'}');
      stdout.writeln(
          '  Signed:   ${info.isSigned ? 'Ed25519 verified' : 'unsigned'}');
      stdout.writeln('  SHA-256:  ${info.payloadSha256Hex}');

    case 'inspect':
      if (positional.isEmpty) {
        stderr.writeln(
            'Usage: quds plugin inspect <file.qpkg> [--pubkey <pubfile>] [--json]');
        exitCode = 64;
        return;
      }
      final file = File(positional.first);
      if (!file.existsSync()) {
        stderr.writeln('File not found: ${file.path}');
        exitCode = 1;
        return;
      }
      final pubPath = opt('--pubkey', '-p');
      final trusted = pubPath != null
          ? <Uint8List>[_loadKeyFileOrBase64(pubPath, 32)]
          : null;
      try {
        final info = QpkgCodec.inspect(
          file.readAsBytesSync(),
          trustedPublicKeys: trusted,
        );
        if (hasFlag('--json')) {
          stdout.writeln(
              const JsonEncoder.withIndent('  ').convert(info.toJson()));
        } else {
          stdout.writeln(
              'Quds .qpkg Package: ${file.path} (${info.totalBytes} bytes)');
          stdout.writeln(
              '  ID / Name:    ${info.manifest.id} (${info.manifest.name}) v${info.manifest.version}');
          stdout.writeln('  Entry Point:  ${info.manifest.entryPoint}');
          stdout.writeln('  Hooks:        ${info.manifest.hooks.join(', ')}');
          stdout.writeln(
              '  Capabilities: ${info.manifest.requestedCapabilities.join(', ')}');
          stdout.writeln(
              '  Assets:       ${info.assetPaths.isEmpty ? '(none)' : info.assetPaths.join(', ')}');
          stdout.writeln(
              '  Tier-1 QBC:   ${info.hasTier1Bytecode} (${info.bytecodeFunctionCount} functions)');
          stdout.writeln('  SHA-256:      ${info.payloadSha256Hex}');
          stdout.writeln(
              '  Signed:       ${info.isSigned} (verified=${info.signatureVerified}, trusted=${info.trustedSigner})');
          if (info.signerPublicKeyHex != null) {
            stdout.writeln('  Signer Key:   ${info.signerPublicKeyHex}');
          }
        }
        if (trusted != null && !info.trustedSigner) {
          stderr.writeln('ERROR: Signer key does not match --pubkey.');
          exitCode = 1;
        }
      } on QpkgException catch (e) {
        stderr.writeln('INVALID .qpkg: $e');
        exitCode = 1;
      }

    default:
      stderr.writeln('Unknown `quds plugin` subcommand: $sub');
      exitCode = 64;
  }
}

Future<void> _appCommand(List<String> args) async {
  if (args.isEmpty || _hasHelpFlag(args)) {
    stdout.writeln('''
Quds Executable App Packages (.qapp — QAPP1 with Embedded OS Icons & Runtime Checks)

Usage:
  quds app pack <dir> [-o out.qapp] [--icon path.png] [--min-runtime 1.2.0]
                      [--profile ui|arcade|core] [--runtime-type ui|core]
                      [--bytecode-only] [--sign keyfile]
  quds app inspect <file.qapp> [--extract-icon out.png] [--pubkey pubfile] [--json]
  quds app run <file.qapp> [--pubkey pubfile] [--require-signature]
  quds app install <file.qapp> [--dir ~/.quds/apps] [--player-cmd "quds app run"]
  quds app register-os [--quds-bin quds]
''');
    return;
  }

  final sub = args.first;
  final rest = args.skip(1).toList();

  String? opt(String flag, [String? short]) {
    for (var i = 0; i < rest.length - 1; i++) {
      if (rest[i] == flag || (short != null && rest[i] == short)) {
        return rest[i + 1];
      }
    }
    return null;
  }

  bool hasFlag(String flag) => rest.contains(flag);

  final positional = <String>[];
  for (var i = 0; i < rest.length; i++) {
    final a = rest[i];
    if (const {
      '-o',
      '--out',
      '--icon',
      '--min-runtime',
      '--max-runtime',
      '--profile',
      '--runtime-type',
      '--sign',
      '-s',
      '--pubkey',
      '-p',
      '--extract-icon',
      '--dir',
      '--player-cmd',
      '--quds-bin',
      '--name',
      '--id',
      '--version',
    }.contains(a)) {
      i++;
      continue;
    }
    if (a.startsWith('-')) continue;
    positional.add(a);
  }

  switch (sub) {
    case 'pack':
      if (positional.isEmpty) {
        stderr.writeln(
          'Usage: quds app pack <dir> [-o <out.qapp>] [--icon <icon.png>] [--min-runtime 1.2.0]',
        );
        exitCode = 64;
        return;
      }
      final dir = Directory(positional.first);
      if (!dir.existsSync()) {
        stderr.writeln('App directory not found: ${dir.path}');
        exitCode = 1;
        return;
      }

      Map<String, Object?> manifestJson = <String, Object?>{};
      for (final candidate in const ['quds_app.json', 'quds_game.json']) {
        final f = File('${dir.path}/$candidate');
        if (f.existsSync()) {
          final parsed = jsonDecode(f.readAsStringSync());
          if (parsed is Map) {
            manifestJson = Map<String, Object?>.from(parsed);
          }
          break;
        }
      }

      final baseName =
          dir.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ??
              'quds_app';
      final files = <String, String>{};
      final assets = <String, Uint8List>{};
      final dirPrefix =
          dir.path.replaceAll('\\', '/').replaceFirst(RegExp(r'/$'), '');
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File) continue;
        final full = entity.path.replaceAll('\\', '/');
        final rel = full.startsWith('$dirPrefix/')
            ? full.substring(dirPrefix.length + 1)
            : full;
        if (rel.startsWith('.dart_tool/') ||
            rel.startsWith('build/') ||
            rel.endsWith('.qapp') ||
            rel.endsWith('.qpkg')) {
          continue;
        }
        if (rel.endsWith('.quds')) {
          files[rel] = entity.readAsStringSync();
        } else {
          assets[rel] = entity.readAsBytesSync();
        }
      }

      final entryPoint = '${manifestJson['entryPoint'] ?? 'main.quds'}';
      if (!files.containsKey(entryPoint)) {
        stderr
            .writeln('Entry point `$entryPoint` not found inside ${dir.path}');
        exitCode = 1;
        return;
      }

      QappPubBundleResult? pubBundle;
      final rawDeps = manifestJson['dependencies'];
      if (rawDeps is Map && rawDeps.isNotEmpty) {
        final rawOverrides = manifestJson['dependencyOverrides'];
        stdout.writeln(
          'Resolving ${rawDeps.length} pub dependency(ies) from quds_app.json...',
        );
        pubBundle = await bundleQappPubDependencies(
          Map<String, Object?>.from(rawDeps),
          dependencyOverrides: rawOverrides is Map
              ? Map<String, Object?>.from(rawOverrides)
              : null,
          projectDirPath: dir.path,
        );
        files.addAll(pubBundle.files);
      }

      Uint8List? iconPng;
      final iconOpt = opt('--icon');
      if (iconOpt != null) {
        final iconFile = File(iconOpt);
        if (!iconFile.existsSync()) {
          stderr.writeln('Icon file not found: $iconOpt');
          exitCode = 1;
          return;
        }
        iconPng = iconFile.readAsBytesSync();
      } else {
        for (final guess in const [
          'assets/icon.png',
          'icon.png',
          'assets/app_icon.png',
        ]) {
          if (assets.containsKey(guess)) {
            iconPng = assets[guess];
            break;
          }
        }
      }

      final compat = QudsRuntimeCompatibility(
        minRuntime: opt('--min-runtime') ??
            ((manifestJson['compatibility'] is Map
                        ? (manifestJson['compatibility'] as Map)['minRuntime']
                        : null)
                    ?.toString() ??
                QudsRuntimeInfo.currentPlayer.runtimeVersion),
        maxRuntime: opt('--max-runtime') ??
            (manifestJson['compatibility'] is Map
                ? (manifestJson['compatibility'] as Map)['maxRuntime']
                    ?.toString()
                : null),
        languageSpec: QudsRuntimeInfo.currentPlayer.languageSpec,
        bytecodeAbi: QudsRuntimeInfo.currentPlayer.bytecodeAbi,
      );

      final cliTags = opt('--tags');
      final rawManifestTags = manifestJson['tags'];
      final List<String> resolvedTags;
      if (cliTags != null && cliTags.trim().isNotEmpty) {
        resolvedTags = QudsAppManifest.parseTagsString(cliTags);
      } else if (rawManifestTags is List) {
        resolvedTags = QudsAppManifest.normalizeTags(
            [for (final t in rawManifestTags) '$t']);
      } else if (rawManifestTags is String) {
        resolvedTags = QudsAppManifest.parseTagsString(rawManifestTags);
      } else {
        resolvedTags = const [];
      }

      final manifest = QudsAppManifest(
        id: opt('--id') ?? '${manifestJson['id'] ?? baseName}',
        name: opt('--name') ?? '${manifestJson['name'] ?? baseName}',
        nameAr: '${manifestJson['nameAr'] ?? ''}',
        version: opt('--version') ?? '${manifestJson['version'] ?? '1.0.0'}',
        author: '${manifestJson['author'] ?? ''}',
        description: '${manifestJson['description'] ?? ''}',
        descriptionAr: '${manifestJson['descriptionAr'] ?? ''}',
        category: '${manifestJson['category'] ?? 'app'}',
        tags: resolvedTags,
        accentColor: '${manifestJson['accentColor'] ?? '#2DD4BF'}',
        entryPoint: entryPoint,
        hostType: QudsRuntimeType.fromId(
          opt('--runtime-type') ?? manifestJson['runtimeType'] as String?,
        ),
        profile: opt('--profile') ?? '${manifestJson['profile'] ?? 'ui'}',
        compatibility: compat,
        requiredCapabilities: {
          for (final c
              in (manifestJson['requiredCapabilities'] as List? ?? const []))
            '$c',
          if (pubBundle != null) ...pubBundle.autoRequiredCapabilities,
        }.toList()
          ..sort(),
        optionalCapabilities: [
          for (final c
              in (manifestJson['optionalCapabilities'] as List? ?? const []))
            '$c',
        ],
        compactControls: manifestJson['compactControls'] == true,
        iconPath: iconPng != null ? 'assets/icon.png' : null,
        mode: QudsAppMode.fromId(
          opt('--mode') ?? manifestJson['mode'] as String?,
        ),
        serviceEntry:
            opt('--service-entry') ?? (manifestJson['serviceEntry'] as String?),
        autoStart: manifestJson['autoStart'] == true,
        showInLauncher: manifestJson['showInLauncher'] != false,
        multiInstance: manifestJson['multiInstance'] != false,
        restartPolicy: QudsRestartPolicy.fromId(
          manifestJson['restartPolicy'] as String?,
        ),
        defaultEnv: {
          if (manifestJson['defaultEnv'] is Map)
            for (final e in (manifestJson['defaultEnv'] as Map).entries)
              '${e.key}': '${e.value ?? ''}',
        },
      );

      Uint8List? signingSeed;
      final signPath = opt('--sign', '-s');
      if (signPath != null) {
        signingSeed = _loadKeyFileOrBase64(signPath, 32);
      }

      final pkg = QappPackage.build(
        manifest: manifest,
        files: files,
        iconPng: iconPng,
        assets: assets,
        includeBytecode: !hasFlag('--no-bytecode'),
        includeSourceFallback: !hasFlag('--bytecode-only'),
      );
      final encoded = QappCodec.encode(pkg, signingSeed: signingSeed);
      final outPath =
          opt('--out', '-o') ?? '${manifest.id}-${manifest.version}.qapp';
      File(outPath)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(encoded);
      final info = QappCodec.inspect(encoded);
      stdout.writeln('Packed .qapp -> $outPath (${encoded.length} bytes)');
      stdout.writeln(
          '  App:          ${manifest.id} (${manifest.name}) v${manifest.version}');
      stdout.writeln(
          '  Runtime:      ${manifest.hostType.id} / ${manifest.profile} (minRuntime >= ${compat.minRuntime}, ABI v${compat.bytecodeAbi})');
      stdout.writeln(
          '  Embedded Icon: ${info.hasEmbeddedIcon ? '${info.iconBytesLength} bytes (PNG)' : 'none'}');
      stdout.writeln(
          '  Files/Assets: ${info.sourceFileCount} source(s), ${info.assetCount} asset(s)');
      if (pubBundle != null && pubBundle.bundledPackages.isNotEmpty) {
        stdout.writeln(
            '  Bundled pub:  ${pubBundle.bundledPackages.join(', ')} (${pubBundle.files.length} files)');
      }
      stdout.writeln(
          '  Signed:       ${info.isSigned ? 'Ed25519 verified' : 'unsigned'}');
      stdout.writeln('  SHA-256:      ${info.payloadSha256Hex}');

    case 'inspect':
      if (positional.isEmpty) {
        stderr.writeln(
          'Usage: quds app inspect <file.qapp> [--extract-icon <out.png>] [--pubkey <pubfile>] [--json]',
        );
        exitCode = 64;
        return;
      }
      final file = File(positional.first);
      if (!file.existsSync()) {
        stderr.writeln('File not found: ${file.path}');
        exitCode = 1;
        return;
      }
      final rawBytes = file.readAsBytesSync();
      final extractIconPath = opt('--extract-icon');
      if (extractIconPath != null) {
        final iconBytes = QappCodec.extractIcon(rawBytes);
        if (iconBytes == null || iconBytes.isEmpty) {
          stderr.writeln('No embedded PNG icon found inside ${file.path}');
          exitCode = 1;
          return;
        }
        File(extractIconPath)
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(iconBytes);
        stdout.writeln(
          'Extracted embedded PNG icon (${iconBytes.length} bytes) -> $extractIconPath',
        );
        return;
      }
      final pubPath = opt('--pubkey', '-p');
      final trusted = pubPath != null
          ? <Uint8List>[_loadKeyFileOrBase64(pubPath, 32)]
          : null;
      try {
        final info = QappCodec.inspect(rawBytes, trustedPublicKeys: trusted);
        final report = QappCodec.checkCompatibility(
          info.manifest,
          QudsRuntimeInfo.currentPlayer,
          hasSourceFallback: info.hasSourceFallback,
        );
        if (hasFlag('--json')) {
          stdout.writeln(
            const JsonEncoder.withIndent('  ').convert({
              ...info.toJson(),
              'compatibilityCheck': {
                'compatible': report.compatible,
                'needsRuntimeUpgrade': report.needsRuntimeUpgrade,
                'needsSourceRecompile': report.needsSourceRecompile,
                'message': report.userMessage(),
              },
            }),
          );
        } else {
          stdout.writeln(
              'Quds .qapp Application: ${file.path} (${info.totalBytes} bytes)');
          stdout.writeln(
              '  ID / Name:     ${info.manifest.id} (${info.manifest.name}) v${info.manifest.version}');
          stdout.writeln(
              '  Runtime:       ${info.manifest.hostType.id} / ${info.manifest.profile}');
          stdout.writeln(
              '  Platforms:     ${info.manifest.supportedPlatforms.join(', ')}');
          stdout.writeln(
              '  Compatibility: minRuntime >= ${info.manifest.compatibility.minRuntime}, ABI v${info.manifest.compatibility.bytecodeAbi} -> ${report.userMessage()}');
          stdout.writeln(
              '  Embedded Icon: ${info.hasEmbeddedIcon ? '${info.iconBytesLength} bytes (PNG)' : 'none'}');
          stdout.writeln(
              '  Tier-1 QBC:    ${info.hasTier1Bytecode} (${info.bytecodeFunctionCount} functions)');
          stdout.writeln('  SHA-256:       ${info.payloadSha256Hex}');
          stdout.writeln(
              '  Signed:        ${info.isSigned} (verified=${info.signatureVerified}, trusted=${info.trustedSigner})');
        }
      } on QappException catch (e) {
        stderr.writeln('INVALID .qapp: $e');
        exitCode = 1;
      }

    case 'run':
      if (positional.isEmpty) {
        stderr.writeln(
          'Usage: quds app run <file.qapp> [--pubkey <pubfile>] [--require-signature]',
        );
        exitCode = 64;
        return;
      }
      final file = File(positional.first);
      if (!file.existsSync()) {
        stderr.writeln('File not found: ${file.path}');
        exitCode = 1;
        return;
      }
      final pubPath = opt('--pubkey', '-p');
      final trusted = pubPath != null
          ? <Uint8List>[_loadKeyFileOrBase64(pubPath, 32)]
          : null;
      try {
        final decoded = QappCodec.decode(
          file.readAsBytesSync(),
          trustedPublicKeys: trusted,
          requireSignature: hasFlag('--require-signature'),
          enforceRuntime: QudsRuntimeInfo.currentPlayer
              .withPlatform(Platform.operatingSystem),
        );
        final ws = decoded.package.toWorkspace();
        final home = Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            Directory.systemTemp.path;
        final safeId = decoded.package.manifest.id
            .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        final workDir = Directory('$home/.quds/data/$safeId')
          ..createSync(recursive: true);
        final runner = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: workDir.path,
          maxSteps: 4000000,
          maxCallDepth: 128,
          maxCollectionLength: 100000,
        );
        for (final line in runner.bootPrintedLines) {
          stdout.writeln(line);
        }
        await runner.dispose();
      } on QappException catch (e) {
        stderr.writeln('Cannot launch .qapp: $e');
        exitCode = 1;
      } catch (e) {
        stderr.writeln('Isolated runtime error: $e');
        exitCode = 1;
      }

    case 'install':
      if (positional.isEmpty) {
        stderr.writeln(
          'Usage: quds app install <file.qapp> [--dir <apps_root>] [--player-cmd "quds app run"]',
        );
        exitCode = 64;
        return;
      }
      final file = File(positional.first);
      if (!file.existsSync()) {
        stderr.writeln('File not found: ${file.path}');
        exitCode = 1;
        return;
      }
      final rawBytes = file.readAsBytesSync();
      final decoded = QappCodec.decode(
        rawBytes,
        enforceRuntime: QudsRuntimeInfo.currentPlayer,
      );
      final manifest = decoded.package.manifest;
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          '.';
      final appsRoot = opt('--dir') ?? '$home/.quds/apps';
      final appDir = Directory('$appsRoot/${manifest.id}')
        ..createSync(recursive: true);
      final installedQapp = File('${appDir.path}/${manifest.id}.qapp')
        ..writeAsBytesSync(rawBytes);

      final iconPng = decoded.package.iconPng;
      final iconPngPath = '${appDir.path}/icon.png';
      if (iconPng != null && iconPng.isNotEmpty) {
        File(iconPngPath).writeAsBytesSync(iconPng);
        File('${appDir.path}/icon.ico')
            .writeAsBytesSync(encodePngAsWindowsIco(iconPng));
        File('${appDir.path}/icon.icns')
            .writeAsBytesSync(encodePngAsMacIcns(iconPng));
      }

      final playerCmd = opt('--player-cmd') ?? 'quds app run';
      if (Platform.isLinux) {
        final desktopContent = QappOsIntegration.buildLinuxDesktopEntry(
          manifest: manifest,
          qappPath: installedQapp.path,
          iconPngPath: iconPng != null ? iconPngPath : 'applications-games',
          playerCommand: playerCmd,
        );
        final appsDesktopDir = Directory('$home/.local/share/applications')
          ..createSync(recursive: true);
        final desktopFile =
            File('${appsDesktopDir.path}/quds-${manifest.id}.desktop')
              ..writeAsStringSync(desktopContent);
        stdout.writeln(
          'Installed ${manifest.name} (${manifest.id}) -> ${installedQapp.path}',
        );
        stdout.writeln('  Linux launcher: ${desktopFile.path}');
      } else if (Platform.isMacOS) {
        final bundleDir = Directory('${appDir.path}/${manifest.name}.app');
        Directory('${bundleDir.path}/Contents/MacOS')
            .createSync(recursive: true);
        Directory('${bundleDir.path}/Contents/Resources')
            .createSync(recursive: true);
        File('${bundleDir.path}/Contents/Info.plist').writeAsStringSync(
          QappOsIntegration.buildMacInfoPlist(manifest: manifest),
        );
        final launchFile = File('${bundleDir.path}/Contents/MacOS/launch')
          ..writeAsStringSync(
            QappOsIntegration.buildMacLaunchScript(
              qappPath: installedQapp.path,
              playerCommand: playerCmd,
            ),
          );
        await Process.run('chmod', ['+x', launchFile.path]);
        if (iconPng != null && iconPng.isNotEmpty) {
          File('${bundleDir.path}/Contents/Resources/AppIcon.icns')
              .writeAsBytesSync(encodePngAsMacIcns(iconPng));
        }
        stdout.writeln('Installed macOS launcher -> ${bundleDir.path}');
      } else if (Platform.isWindows) {
        final psPath = '${appDir.path}/create_shortcut.ps1';
        File(psPath).writeAsStringSync(
          QappOsIntegration.buildWindowsShortcutPowerShell(
            manifest: manifest,
            qappPath: installedQapp.path,
            icoPath: '${appDir.path}\\icon.ico',
          ),
        );
        stdout.writeln('Installed ${manifest.name} -> ${installedQapp.path}');
        stdout.writeln('  Windows shortcut script: $psPath');
      }

    case 'register-os':
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          '.';
      final qudsBin = opt('--quds-bin') ?? 'quds';
      if (Platform.isLinux) {
        final mimeDir = Directory('$home/.local/share/mime/packages')
          ..createSync(recursive: true);
        final mimeFile = File('${mimeDir.path}/quds-app.xml')
          ..writeAsStringSync(QappOsIntegration.buildLinuxMimeXml());
        final thumbDir = Directory('$home/.local/share/thumbnailers')
          ..createSync(recursive: true);
        final thumbFile = File('${thumbDir.path}/quds-qapp.thumbnailer')
          ..writeAsStringSync(
            QappOsIntegration.buildLinuxThumbnailer(qudsBin: qudsBin),
          );
        stdout.writeln('Registered Linux MIME & .qapp icon thumbnailer:');
        stdout.writeln('  MIME:        ${mimeFile.path}');
        stdout.writeln('  Thumbnailer: ${thumbFile.path}');
      } else {
        stdout.writeln(
          'OS registration descriptors generated for ${Platform.operatingSystem}.',
        );
      }

    default:
      stderr.writeln('Unknown `quds app` subcommand: $sub');
      exitCode = 64;
  }
}
