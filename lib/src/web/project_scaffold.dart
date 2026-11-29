/// Zero-boilerplate project scaffolding (`quds create web|api`), 1-command
/// external `pub` package plugin generator (`quds web add <pkg>`), and
/// automatic plugin host runner generation for `quds serve`.
library;

import 'dart:io';

import 'web_config.dart';

/// Scaffolds a ready-to-run Quds Web (`full`) or REST API (`apiOnly`) project.
void scaffoldQudsWebProject(
  String targetDir, {
  required QudsWebMode mode,
}) {
  final dir = Directory(targetDir);
  dir.createSync(recursive: true);

  final sep = Platform.pathSeparator;
  void writeFile(String rel, String content) {
    final f = File('${dir.path}$sep${rel.replaceAll('/', sep)}');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(content);
  }

  final name = dir.uri.pathSegments.lastWhere(
    (s) => s.isNotEmpty,
    orElse: () => 'quds_web_app',
  );

  writeFile('.gitignore', '''
.env.local
.quds_web/
.dart_tool/
pubspec.lock
''');

  writeFile('.env', '''
APP_NAME=$name
QUDS_HOST=127.0.0.1
QUDS_PORT=8080
QUDS_MODE=${mode == QudsWebMode.apiOnly ? 'api' : 'web'}
QUDS_CACHE_VERSION=v1
QUDS_CORS=*
''');

  writeFile('.env.example', '''
APP_NAME=$name
QUDS_HOST=127.0.0.1
QUDS_PORT=8080
QUDS_MODE=${mode == QudsWebMode.apiOnly ? 'api' : 'web'}
QUDS_CACHE_VERSION=v1
QUDS_CORS=*

# --- Multi-Core & Concurrency (safe defaults shown) ---
# QUDS_WORKERS=auto               # 1 = single core, N = N workers, auto = CPU cores
# QUDS_MAX_CONCURRENT_REQUESTS=256 # 0 = unlimited; excess requests receive 503
# QUDS_BACKLOG=128                # TCP socket listen backlog
# QUDS_IDLE_TIMEOUT_SEC=60        # Idle keep-alive timeout in seconds

# --- Memory & Cache Caps ---
# QUDS_MAX_MEMORY_MB=0            # Soft RSS ceiling in MB (0 = unlimited; e.g. 512)
# QUDS_MAX_CACHE_ENTRIES=500      # Max compiled bytecode/template entries in RAM
# QUDS_MAX_SESSIONS=10000         # Max in-memory HTTP sessions (LRU evicted)
# QUDS_SESSION_TTL_MIN=60         # Session expiration in minutes
# QUDS_MAX_RATE_LIMIT_IPS=4096    # Max distinct IPs tracked by rate limiter

# --- Per-Request VM Budgets & HTTP Limits ---
# QUDS_VM_MAX_STEPS=500000        # Max VM instructions per request
# QUDS_VM_MAX_COLLECTION=50000    # Max list/map elements per request
# QUDS_VM_MAX_STRING=2000000      # Max string length per request
# QUDS_VM_MAX_CALL_DEPTH=128      # Max recursion depth per request
# QUDS_MAX_BODY_MB=10             # Max request body size (413 above limit)
# QUDS_REQUEST_TIMEOUT_MS=30000   # Request timeout in ms (504 on expiry)
# QUDS_RATE_LIMIT=0               # Requests/min per IP (0 = unlimited; 429 above)
# QUDS_GZIP=true                  # Automatic Gzip compression
# QUDS_GZIP_MIN_BYTES=1024        # Min bytes before compressing
# QUDS_SECURITY_HEADERS=false     # Auto-enabled with QUDS_PROD=true
# QUDS_TRUST_PROXY=false          # Trust X-Forwarded-For / X-Real-IP
# QUDS_HEALTH_ENDPOINTS=true      # /_quds/health, /_quds/ready, /_quds/metrics
# QUDS_GRACEFUL_SHUTDOWN_MS=5000  # Drain timeout on stop/SIGTERM
# QUDS_TLS_CERT=                  # Optional PEM certificate chain path
# QUDS_TLS_KEY=                   # Optional PEM private key path
''');

  writeFile('quds_web.yaml', '''
# Quds Web configuration (overrides defaults; overridden by .env / CLI flags)
mode: ${mode == QudsWebMode.apiOnly ? 'api' : 'web'}
host: 127.0.0.1
port: 8080
cache_version: v1
cors: "*"

# Optional: declarative native FFI libraries (zero Dart code needed!)
# native:
#   math_native:
#     library:
#       linux: native/libmath_native.so
#       macos: native/libmath_native.dylib
#       windows: native/math_native.dll
#     functions:
#       score: "double(int32, int32)"
''');

  writeFile('app/health.quds', '''
onGet(req: Object, res: Object):
    res.cache(maxAge: 30, public: true)
    return map:
        "status": "ok"
        "app": req.env("APP_NAME", "$name")
        "cache_version": req.env("QUDS_CACHE_VERSION", "v1")
''');

  writeFile('routes.quds', '''
use quds:web as web

createProfile(req: Object, res: Object):
    body = req.require(["name", "hr"])
    res.status(201)
    return map:
        "ok": true
        "patient": body["name"]
        "hr": body["hr"]

router = web.router()
router.post("/patients/create_profile", createProfile)
''');

  if (mode == QudsWebMode.full) {
    writeFile('public/css/app.css', '''
:root { --bg:#0b1120; --card:#111c33; --fg:#f1f5f9; --accent:#38bdf8; }
body { margin:0; font-family:system-ui,sans-serif; background:var(--bg); color:var(--fg); padding:32px; }
.card { max-width:720px; margin:0 auto; background:var(--card); border-radius:16px; padding:24px; border:1px solid #1e293b; }
a { color:var(--accent); }
''');

    writeFile('app/_layout.qhtml', '''
---
appName = req.env("APP_NAME", "$name")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/app.css') }}"/>
</head>
<body>
  <main class="card">
    {% slot %}
  </main>
</body>
</html>
''');

    writeFile('app/index.qhtml', '''
---
appName = req.env("APP_NAME", "$name")
res.cache(maxAge: 60, public: true)
---
<h1>مرحباً بك في {{ appName }}</h1>
<p>خادم Quds Web يعمل بنجاح — عدّل هذا الملف داخل مجلد app/ وسيظهر التحديث في الطلب التالي فوراً.</p>
<p><a href="/health">فحص الحالة /health</a></p>
''');
  }
}

/// Result of [addPubPluginToProject].
class QudsWebPluginAddResult {
  const QudsWebPluginAddResult({
    required this.pubspecPath,
    required this.pluginFilePath,
    required this.pubGetExitCode,
    this.pubGetOutput = '',
  });

  final String pubspecPath;
  final String pluginFilePath;
  final int pubGetExitCode;
  final String pubGetOutput;
}

/// Adds an external `pub` package to [projectDir]'s `pubspec.yaml`, generates a
/// ready-to-use `plugins/<pkg>_plugin.dart` scaffold, and optionally runs
/// `dart pub get` (falling back to `--offline` if network is restricted).
Future<QudsWebPluginAddResult> addPubPluginToProject(
  String projectDir,
  String packageName, {
  String versionConstraint = 'any',
  String? qudsSdkPath,
  bool runPubGet = true,
  String dartExecutable = 'dart',
}) async {
  final dir = Directory(projectDir).absolute;
  dir.createSync(recursive: true);
  final sep = Platform.pathSeparator;
  final safePkg = packageName.trim().replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
  if (safePkg.isEmpty) {
    throw ArgumentError('Invalid package name "$packageName".');
  }

  final pubspecFile = File('${dir.path}${sep}pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    final projName = dir.uri.pathSegments
        .lastWhere(
          (s) => s.isNotEmpty,
          orElse: () => 'quds_web_app',
        )
        .replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    final qudsDep = qudsSdkPath != null
        ? '  quds:\n    path: $qudsSdkPath'
        : '  quds: ^0.1.0-alpha.3';
    pubspecFile.writeAsStringSync('''
name: $projName
description: Quds Web application with external pub plugins.
publish_to: none
environment:
  sdk: '>=3.3.0 <4.0.0'
dependencies:
$qudsDep
  $safePkg: $versionConstraint
''');
  } else {
    var content = pubspecFile.readAsStringSync();
    final hasDep =
        RegExp('^\\s+$safePkg\\s*:', multiLine: true).hasMatch(content);
    if (!hasDep) {
      if (RegExp(r'^dependencies\s*:', multiLine: true).hasMatch(content)) {
        content = content.replaceFirstMapped(
          RegExp(r'^dependencies\s*:\s*$', multiLine: true),
          (m) => '${m.group(0)}\n  $safePkg: $versionConstraint',
        );
      } else {
        content = '$content\ndependencies:\n  $safePkg: $versionConstraint\n';
      }
      pubspecFile.writeAsStringSync(content);
    }
  }

  final pluginDir = Directory('${dir.path}${sep}plugins')
    ..createSync(recursive: true);
  final pluginFile = File('${pluginDir.path}$sep${safePkg}_plugin.dart');
  if (!pluginFile.existsSync()) {
    pluginFile.writeAsStringSync(_defaultPluginTemplate(safePkg));
  }

  var code = 0;
  var output = '';
  if (runPubGet) {
    var proc = await Process.run(
      dartExecutable,
      ['pub', 'get'],
      workingDirectory: dir.path,
    );
    if (proc.exitCode != 0) {
      proc = await Process.run(
        dartExecutable,
        ['pub', 'get', '--offline'],
        workingDirectory: dir.path,
      );
    }
    code = proc.exitCode;
    output = '${proc.stdout}${proc.stderr}';
  }

  return QudsWebPluginAddResult(
    pubspecPath: pubspecFile.path,
    pluginFilePath: pluginFile.path,
    pubGetExitCode: code,
    pubGetOutput: output,
  );
}

String _defaultPluginTemplate(String pkg) {
  if (pkg == 'crypto') {
    return '''
/// Auto-generated Quds Web plugin for `package:crypto`.
/// Imported from any `.quds` route via `use host:crypto as crypto`.
library;

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

QudsWebPlugin createPlugin() => QudsWebPlugin(
      name: 'crypto',
      modules: [
        QudsHostModule.builder('host:crypto',
                description: 'SHA-256 and HMAC-SHA256 helpers via package:crypto.')
            .function('sha256', (pos, named, ctx) {
              final text = pos.isNotEmpty ? '\${pos[0]}' : '';
              return sha256.convert(utf8.encode(text)).toString();
            })
            .function('hmacSha256', (pos, named, ctx) {
              final key = pos.isNotEmpty ? '\${pos[0]}' : '';
              final msg = pos.length > 1 ? '\${pos[1]}' : '';
              final hmac = Hmac(sha256, utf8.encode(key));
              return hmac.convert(utf8.encode(msg)).toString();
            })
            .build(),
      ],
    );
''';
  }
  return '''
/// Auto-generated Quds Web plugin for `package:$pkg`.
/// Imported from any `.quds` route via `use host:$pkg as $pkg`.
library;

import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

QudsWebPlugin createPlugin() => QudsWebPlugin(
      name: '$pkg',
      modules: [
        QudsHostModule.builder('host:$pkg',
                description: 'Host bridge for package:$pkg.')
            .function('info', (pos, named, ctx) => {'plugin': '$pkg', 'ready': true})
            .build(),
      ],
    );
''';
}

/// Discovers `plugins/*_plugin.dart` files inside [projectDir].
List<String> discoverPluginFiles(String projectDir) {
  final dir = Directory(
      '${Directory(projectDir).absolute.path}${Platform.pathSeparator}plugins');
  if (!dir.existsSync()) return const [];
  final files = dir
      .listSync(followLinks: false)
      .whereType<File>()
      .where((f) => f.path.endsWith('_plugin.dart'))
      .map((f) => f.uri.pathSegments.last)
      .toList()
    ..sort();
  return files;
}

/// Generates `.quds_web/runner.dart` automatically uniting all discovered
/// `plugins/*_plugin.dart` modules so `quds serve` boots them with zero manual
/// `bin/server.dart` boilerplate!
File generateAutoPluginRunner(String projectDir, List<String> pluginFiles) {
  final dir = Directory(projectDir).absolute;
  final sep = Platform.pathSeparator;
  final hidden = Directory('${dir.path}$sep.quds_web')
    ..createSync(recursive: true);
  final runner = File('${hidden.path}${sep}runner.dart');

  final imports = StringBuffer();
  final pluginList = StringBuffer();
  for (var i = 0; i < pluginFiles.length; i++) {
    final alias = 'p$i';
    imports.writeln("import '../plugins/${pluginFiles[i]}' as $alias;");
    pluginList.writeln('    $alias.createPlugin(),');
  }

  runner.writeAsStringSync('''
// GENERATED AUTOMATICALLY BY `quds serve` — DO NOT EDIT MANUALLY.
import 'dart:async';
import 'dart:io';
import 'package:quds/web_server.dart';
$imports
Future<void> main(List<String> args) async {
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
  var registerControl = false;

  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--mode' && i + 1 < args.length) {
      mode = args[++i] == 'api' ? QudsWebMode.apiOnly : QudsWebMode.full;
    } else if (a == '--host' && i + 1 < args.length) {
      host = args[++i];
    } else if (a == '--port' && i + 1 < args.length) {
      port = int.tryParse(args[++i]);
    } else if (a == '--cache-version' && i + 1 < args.length) {
      cacheVersion = args[++i];
    } else if (a == '--cors' && i + 1 < args.length) {
      cors = args[++i];
    } else if (a == '--log-file' && i + 1 < args.length) {
      logFile = args[++i];
    } else if (a == '--worker') {
      registerControl = true;
    } else if (a == '--prod') {
      prod = true;
    } else if (a == '--sandbox') {
      sandbox = true;
    } else if (a == '--workers' && i + 1 < args.length) {
      final raw = args[++i].trim().toLowerCase();
      workers = raw == 'auto' ? 0 : int.tryParse(raw);
    } else if (a == '--gzip') {
      gzip = true;
    } else if (a == '--no-gzip') {
      gzip = false;
    } else if (a == '--security-headers') {
      securityHeaders = true;
    } else if (a == '--rate-limit' && i + 1 < args.length) {
      rateLimit = int.tryParse(args[++i]);
    } else if (a == '--max-body-mb' && i + 1 < args.length) {
      maxBodyMb = int.tryParse(args[++i]);
    } else if (a == '--timeout-ms' && i + 1 < args.length) {
      timeoutMs = int.tryParse(args[++i]);
    } else if (a == '--trust-proxy') {
      trustProxy = true;
    } else if (a == '--tls-cert' && i + 1 < args.length) {
      tlsCert = args[++i];
    } else if (a == '--tls-key' && i + 1 < args.length) {
      tlsKey = args[++i];
    } else if (a == '--max-concurrent' && i + 1 < args.length) {
      maxConcurrent = int.tryParse(args[++i]);
    } else if (a == '--max-memory-mb' && i + 1 < args.length) {
      maxMemoryMb = int.tryParse(args[++i]);
    }
  }

  try {
    final server = QudsHttpServer(
      rootDir: Directory.current.path,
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
      plugins: [
$pluginList      ],
      logRequests: true,
      logFile: logFile,
    );
    await server.start();

    final shutdownCompleter = Completer<void>();
    QudsServerControlChannel? control;
    if (registerControl) {
      control = QudsServerControlChannel(
        server: server,
        registry: QudsWebServerRegistry(),
        logFile: logFile,
        onShutdownRequested: () async {
          await server.close(force: false);
          if (!shutdownCompleter.isCompleted) shutdownCompleter.complete();
        },
      );
      await control.start();
    }

    final banner =
      'Quds Web Server running at \${server.uri} '
      '(pid: \$pid, workers: \${server.workerCount}, mode: \${server.engine.config.mode.name}, '
      'cache: \${server.engine.activeCacheVersion}, '
      'plugins: ${pluginFiles.length})';
    if (logFile != null) {
      File(logFile)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('\$banner\\n', mode: FileMode.append);
    } else {
      stdout.writeln(banner);
    }

    StreamSubscription<ProcessSignal>? sigIntSub;
    StreamSubscription<ProcessSignal>? sigTermSub;
    Future<void> triggerShutdown() async {
      await control?.close();
      await server.close(force: false);
      if (!shutdownCompleter.isCompleted) shutdownCompleter.complete();
    }
    try {
      sigIntSub = ProcessSignal.sigint.watch().listen(
        (_) => triggerShutdown(),
        onError: (_) {},
      );
    } catch (_) {}
    if (!Platform.isWindows) {
      try {
        sigTermSub = ProcessSignal.sigterm.watch().listen(
          (_) => triggerShutdown(),
          onError: (_) {},
        );
      } catch (_) {}
    }

    await shutdownCompleter.future;
    await sigIntSub?.cancel();
    await sigTermSub?.cancel();
    exit(0);
  } on Object catch (error, stack) {
    final msg = '[FATAL] Failed to start Quds Web server: \$error\\n\$stack\\n';
    if (logFile != null) {
      File(logFile)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(msg, mode: FileMode.append);
    } else {
      stderr.write(msg);
    }
    exit(1);
  }
}
''');

  return runner;
}
