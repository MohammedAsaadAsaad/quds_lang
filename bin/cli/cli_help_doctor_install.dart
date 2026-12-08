part of '../quds.dart';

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
  if (value.isEmpty) return value;
  final maps = <String, String>{};
  if (sourceMap != null) {
    final decoded = jsonDecode(sourceMap);
    if (decoded is Map) {
      final data = Map<String, Object?>.from(decoded);
      data['file'] = generatedName;
      maps[generatedName] = jsonEncode(data);
    }
  }
  final mapped = mapStackMulti(
    value,
    sourceMaps: maps,
    resolveMap: (dartPath) {
      final sibling = File('$dartPath.map');
      if (sibling.existsSync()) return sibling.readAsStringSync();
      return null;
    },
  );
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
    'test': 'quds test [file.quds|dir ...] [-n/--name <regex>] [-N/--plain-name <text>] [--fail-fast] [--[no-]enable-asserts] [--coverage[=lcov.info]] [--html[=coverage/index.html]] [--watch] [--doc] [-r/--reporter <compact|expanded>]\n'
        '    Run Quds test declarations (or ```quds doc-comment examples with --doc). Supports --watch and HTML line coverage.\n',
    'benchmark':
        'quds benchmark <input.quds> [--baseline <microseconds>] [--measure] [--warmup <count>] [--repeat <count>]\n'
            '    Check debug/release output; --measure separates Quds compilation, Dart AOT compilation and AOT process execution including startup.\n',
    'profile':
        'quds profile <input.quds> [--format=text|json|folded|html] [--flamegraph=<out.html>] [-o <file>] [--runs=N] [--top=N]\n'
            '    Profiles CPU call trees, hot .quds lines, and memory RSS/heap, emitting JSON, Speedscope folded stacks, or interactive HTML flamegraphs.\n',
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
    (
      'Build & Run',
      ['run', 'build', 'compile', 'test', 'benchmark', 'profile']
    ),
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
  var forceAot = false;
  var disableAot = false;
  for (final arg in arguments.skip(1)) {
    switch (arg) {
      case '--check':
        checkOnly = true;
      case '--no-editors':
        refreshEditors = false;
      case '--pre':
      case '--prerelease':
        includePrerelease = true;
      case '--aot':
        forceAot = true;
      case '--no-aot':
        disableAot = true;
      default:
        stderr.writeln(
          'Usage: quds update [--check] [--aot|--no-aot] [--no-editors] [--pre]',
        );
        exitCode = 64;
        return;
    }
  }
  final root = await _compilerRoot();
  final currentVersion = root != null
      ? _pubspecVersion(root)
      : const String.fromEnvironment('quds.version', defaultValue: '0.2.0');
  final effectiveVersion = currentVersion.isEmpty ? '0.0.0' : currentVersion;
  final installedAotFile = nativeCliInstallFile();
  final wantsAotUpdate = !disableAot &&
      (forceAot ||
          isRunningCompiledAotBinary() ||
          (installedAotFile != null && installedAotFile.existsSync()));

  if (wantsAotUpdate && !checkOnly) {
    final ui = CliUi.current;
    final info = await ui.spin(
      'Checking pub.dev for latest Quds release',
      () => checkForQudsUpdate(
        currentVersion: effectiveVersion,
        useCache: false,
        allowNetwork: true,
        includePrerelease: includePrerelease,
        timeout: const Duration(seconds: 15),
      ),
    );
    final targetVersion = info?.latestVersion ?? effectiveVersion;
    if (info != null && !info.hasUpdate && !forceAot) {
      ui.clearProgress();
      stdout.writeln(ui.formatStatusLine(
        '[ok] Native AOT Quds CLI is already up to date ($effectiveVersion).',
      ));
      return;
    }
    final aotRes = await ui.spin(
      'Downloading Native AOT CLI ($targetVersion)',
      () => updateNativeAotCliBinary(targetVersion: targetVersion),
    );
    ui.clearProgress();
    if (aotRes.success) {
      final verifiedTag = aotRes.verifiedChecksum ? ' (SHA-256 verified)' : '';
      stdout.writeln(ui.formatStatusLine(
        '[ok] Updated Native AOT CLI -> ${aotRes.installedPath}$verifiedTag.',
      ));
      return;
    }
    stderr.writeln(
      'Native AOT binary download unavailable (${aotRes.error}); falling back to pub/source update.',
    );
    if (root == null) {
      exitCode = 1;
      return;
    }
  }

  if (root == null) {
    stderr.writeln('The quds package root was not found.');
    exitCode = 1;
    return;
  }
  if (isHostedPubCachePackage(root) || checkOnly) {
    exitCode = await updateHostedQudsPackage(
      currentVersion: effectiveVersion,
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
