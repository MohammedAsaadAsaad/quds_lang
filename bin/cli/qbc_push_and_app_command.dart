part of '../quds.dart';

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
