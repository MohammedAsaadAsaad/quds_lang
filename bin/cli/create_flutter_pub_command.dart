part of '../quds.dart';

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
