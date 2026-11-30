/// Zero-boilerplate project scaffolding (`quds create web|api`), 1-command
/// external `pub` package plugin generator (`quds web add <pkg>`), and
/// automatic plugin host runner generation for `quds serve`.
library;

import 'dart:io';

import 'framework_manifest.dart';
import 'web_config.dart';

/// Scaffolds a ready-to-run Quds Web (`full`) or REST API (`apiOnly`) project
/// inside [targetDir] and returns the list of created relative file paths.
///
/// By default ([overwrite] = `false`), refuses to overwrite an existing Quds Web
/// project (`quds_web.yaml`, `routes.quds`, or `app/index.qhtml`) to prevent
/// accidental data loss.
List<String> scaffoldQudsWebProject(
  String targetDir, {
  required QudsWebMode mode,
  String? appName,
  String host = '127.0.0.1',
  int port = 8080,
  bool overwrite = false,
}) {
  if (port < 1 || port > 65535) {
    throw ArgumentError('Port must be between 1 and 65535 (got $port).');
  }
  final cleanHost = host.trim().isEmpty ? '127.0.0.1' : host.trim();
  if (cleanHost.contains('\n') || cleanHost.contains('\r')) {
    throw ArgumentError('Invalid host value.');
  }

  final dir = Directory(targetDir);
  final sep = Platform.pathSeparator;
  if (!overwrite && dir.existsSync()) {
    for (final marker in const [
      'quds_web.yaml',
      'routes.quds',
      'app/index.qhtml',
    ]) {
      final f = File('${dir.path}$sep${marker.replaceAll('/', sep)}');
      if (f.existsSync()) {
        throw StateError(
          'Directory "$targetDir" already contains a Quds Web project ($marker). '
          'Pass --force (overwrite: true) to overwrite.',
        );
      }
    }
  }
  dir.createSync(recursive: true);

  final createdFiles = <String>[];
  void writeFile(String rel, String content) {
    final f = File('${dir.path}$sep${rel.replaceAll('/', sep)}');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(content);
    createdFiles.add(rel);
  }

  final inferredName = dir.uri.pathSegments.lastWhere(
    (s) => s.isNotEmpty,
    orElse: () => 'quds_web_app',
  );
  final rawName = (appName != null && appName.trim().isNotEmpty)
      ? appName.trim()
      : inferredName;
  final name = rawName.replaceAll(RegExp(r'[\r\n"]'), '_');

  writeFile('.gitignore', '''
.env.local
.quds_web/
.dart_tool/
pubspec.lock
''');

  writeFile('.env', '''
APP_NAME=$name
QUDS_HOST=$cleanHost
QUDS_PORT=$port
QUDS_MODE=${mode == QudsWebMode.apiOnly ? 'api' : 'web'}
QUDS_CACHE_VERSION=v1
QUDS_CORS=*
''');

  writeFile('.env.example', '''
APP_NAME=$name
QUDS_HOST=$cleanHost
QUDS_PORT=$port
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
# QUDS_REACTIVITY=true            # Inject lightweight /_quds/live.js (set false for pure SSR)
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
host: $cleanHost
port: $port
cache_version: v1
cors: "*"
reactivity: true   # Set false to disable /_quds/live.js and stay 100% pure SSR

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

@web.post("/patients/create_profile")
@web.requireFields(["name", "hr"])
@web.withHeader("X-Powered-By", "Quds-Web")
createProfile(req: Object, res: Object):
    res.status(201)
    return map:
        "ok": true
        "patient": req.input("name")
        "hr": req.input("hr")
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

  return createdFiles;
}

/// Parses a package specifier with an optional inline version constraint.
///
/// Supported forms:
/// - `crypto` -> `(name: 'crypto', version: null)`
/// - `crypto:^3.0.7` -> `(name: 'crypto', version: '^3.0.7')`
/// - `crypto@^3.0.7` -> `(name: 'crypto', version: '^3.0.7')`
/// - `crypto:>=3.0.0 <4.0.0` -> `(name: 'crypto', version: '>=3.0.0 <4.0.0')`
({String name, String? version}) parsePackageVersionSpec(String raw) {
  final trimmed = raw.trim();
  final colonIdx = trimmed.indexOf(':');
  final atIdx = trimmed.indexOf('@');
  var splitIdx = -1;
  if (colonIdx >= 0 && atIdx >= 0) {
    splitIdx = colonIdx < atIdx ? colonIdx : atIdx;
  } else if (colonIdx >= 0) {
    splitIdx = colonIdx;
  } else if (atIdx >= 0) {
    splitIdx = atIdx;
  }
  if (splitIdx < 0) {
    return (name: trimmed, version: null);
  }
  final name = trimmed.substring(0, splitIdx).trim();
  final version = trimmed.substring(splitIdx + 1).trim();
  return (name: name, version: version.isEmpty ? null : version);
}

String _formatYamlConstraint(String constraint) {
  final c = constraint.trim();
  if (c.isEmpty) return 'any';
  if ((c.startsWith("'") && c.endsWith("'")) ||
      (c.startsWith('"') && c.endsWith('"'))) {
    return c;
  }
  final needsQuotes = c.contains(' ') ||
      c.contains(':') ||
      c.contains('#') ||
      RegExp(r'^[><=\[\]{}*&!%@`]').hasMatch(c);
  if (needsQuotes) {
    return "'${c.replaceAll("'", "''")}'";
  }
  return c;
}

({int start, int end, String indent})? _findPubspecDependencyRange(
  List<String> lines,
  String depName,
) {
  var depsIdx = -1;
  for (var i = 0; i < lines.length; i++) {
    if (RegExp(r'^dependencies\s*:\s*(#.*)?$').hasMatch(lines[i])) {
      depsIdx = i;
      break;
    }
  }
  if (depsIdx < 0) return null;

  var sectionEnd = lines.length;
  for (var i = depsIdx + 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
    if (!line.startsWith(' ') && !line.startsWith('\t')) {
      sectionEnd = i;
      break;
    }
  }

  // Determine the indentation level of direct children of `dependencies:`.
  int? directIndent;
  for (var i = depsIdx + 1; i < sectionEnd; i++) {
    final line = lines[i];
    if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
    final indent = line.length - line.trimLeft().length;
    if (directIndent == null || indent < directIndent) {
      directIndent = indent;
    }
  }
  if (directIndent == null || directIndent == 0) return null;

  final depPattern = RegExp('^(\\s+)${RegExp.escape(depName)}\\s*:');
  for (var i = depsIdx + 1; i < sectionEnd; i++) {
    final line = lines[i];
    final m = depPattern.firstMatch(line);
    if (m == null) continue;
    final indentStr = m.group(1)!;
    if (indentStr.length != directIndent) continue;

    var end = i + 1;
    var lastChild = i;
    while (end < sectionEnd) {
      final next = lines[end];
      if (next.trim().isEmpty) {
        end++;
        continue;
      }
      final nextIndent = next.length - next.trimLeft().length;
      if (nextIndent > directIndent) {
        lastChild = end;
        end++;
      } else {
        break;
      }
    }
    return (start: i, end: lastChild + 1, indent: indentStr);
  }
  return null;
}

({String content, bool updated, bool added}) _upsertPubspecDependency(
  String content,
  String depName,
  String constraint, {
  required bool updateIfPresent,
}) {
  final eol = content.contains('\r\n') ? '\r\n' : '\n';
  final hadTrailingNewline = content.endsWith('\n');
  final normalized = content.replaceAll('\r\n', '\n');
  final lines = normalized.split('\n');
  if (hadTrailingNewline && lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }

  final formattedConstraint = _formatYamlConstraint(constraint);
  final existing = _findPubspecDependencyRange(lines, depName);
  if (existing != null) {
    if (!updateIfPresent) {
      return (content: content, updated: false, added: false);
    }
    lines.replaceRange(
      existing.start,
      existing.end,
      ['${existing.indent}$depName: $formattedConstraint'],
    );
    final out = lines.join(eol) + (hadTrailingNewline ? eol : '');
    return (content: out, updated: true, added: false);
  }

  var depsIdx = -1;
  for (var i = 0; i < lines.length; i++) {
    if (RegExp(r'^dependencies\s*:\s*(#.*)?$').hasMatch(lines[i])) {
      depsIdx = i;
      break;
    }
  }
  if (depsIdx >= 0) {
    lines.insert(depsIdx + 1, '  $depName: $formattedConstraint');
  } else {
    if (lines.isNotEmpty && lines.last.trim().isNotEmpty) {
      lines.add('');
    }
    lines.add('dependencies:');
    lines.add('  $depName: $formattedConstraint');
  }
  final out = lines.join(eol) + eol;
  return (content: out, updated: false, added: true);
}

({String content, bool removed}) _removePubspecDependency(
  String content,
  String depName,
) {
  final eol = content.contains('\r\n') ? '\r\n' : '\n';
  final hadTrailingNewline = content.endsWith('\n');
  final normalized = content.replaceAll('\r\n', '\n');
  final lines = normalized.split('\n');
  if (hadTrailingNewline && lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }

  final existing = _findPubspecDependencyRange(lines, depName);
  if (existing == null) {
    return (content: content, removed: false);
  }
  lines.removeRange(existing.start, existing.end);
  final out = lines.join(eol) + (hadTrailingNewline ? eol : '');
  return (content: out, removed: true);
}

/// Result of [addPubPluginToProject].
class QudsWebPluginAddResult {
  const QudsWebPluginAddResult({
    required this.pubspecPath,
    required this.pluginFilePath,
    required this.pubGetExitCode,
    this.pubGetOutput = '',
    this.packageName = '',
    this.versionConstraint = '',
    this.updatedExisting = false,
  });

  final String pubspecPath;
  final String pluginFilePath;
  final int pubGetExitCode;
  final String pubGetOutput;
  final String packageName;
  final String versionConstraint;
  final bool updatedExisting;
}

/// Result of [removePubPluginFromProject].
class QudsWebPluginRemoveResult {
  const QudsWebPluginRemoveResult({
    required this.packageName,
    required this.pubspecPath,
    required this.removedFromPubspec,
    required this.removedFiles,
    required this.pubGetExitCode,
    this.pubGetOutput = '',
  });

  final String packageName;
  final String pubspecPath;
  final bool removedFromPubspec;
  final List<String> removedFiles;
  final int pubGetExitCode;
  final String pubGetOutput;

  bool get changed => removedFromPubspec || removedFiles.isNotEmpty;
}

/// Adds an external `pub` package to [projectDir]'s `pubspec.yaml`, generates a
/// ready-to-use `plugins/<pkg>_plugin.dart` scaffold, and optionally runs
/// `dart pub get` (falling back to `--offline` if network is restricted).
///
/// [packageName] may include an inline version constraint such as
/// `crypto:^3.0.7` or `crypto@^3.0.7`. If the dependency already exists in
/// `pubspec.yaml` and a version constraint is explicitly supplied (either
/// inline or via [versionConstraint]), its constraint is updated in place.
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
  final parsedSpec = parsePackageVersionSpec(packageName);
  final rawKey = parsedSpec.name.toLowerCase();
  final safePkg = rawKey.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
  if (safePkg.isEmpty) {
    throw ArgumentError('Invalid package name "$packageName".');
  }

  final explicitFlagVersion =
      versionConstraint.trim().isNotEmpty && versionConstraint.trim() != 'any';
  final explicitVersion = explicitFlagVersion || parsedSpec.version != null;
  final requestedVersion = explicitFlagVersion
      ? versionConstraint.trim()
      : (parsedSpec.version ?? 'any');

  // Built-in zero-external-dep Auth starter (`qweb add auth`)
  if (safePkg == 'auth') {
    final authMiddleware = File('${dir.path}${sep}app${sep}_middleware.quds');
    authMiddleware.parent.createSync(recursive: true);
    if (!authMiddleware.existsSync()) {
      authMiddleware.writeAsStringSync(_defaultAuthMiddlewareTemplate());
    }
    final loginPage = File('${dir.path}${sep}app${sep}login.qhtml');
    if (!loginPage.existsSync()) {
      loginPage.writeAsStringSync(_defaultLoginPageTemplate());
    }
    final logoutRoute = File('${dir.path}${sep}app${sep}logout.quds');
    if (!logoutRoute.existsSync()) {
      logoutRoute.writeAsStringSync('''
use quds:web as web

onPost(req: Object, res: Object):
    web.logout()
    res.redirect("/login")

onGet(req: Object, res: Object):
    web.logout()
    res.redirect("/login")
''');
    }
    return QudsWebPluginAddResult(
      pubspecPath: '${dir.path}${sep}quds_web.yaml',
      pluginFilePath: authMiddleware.path,
      pubGetExitCode: 0,
      packageName: 'auth',
      versionConstraint: 'built-in',
    );
  }

  // Friendly aliases: `qweb add sqlite` -> `sqlite3`, `qweb add postgres` -> `postgres`
  final pubPkg = safePkg == 'sqlite' ? 'sqlite3' : safePkg;
  final effectiveConstraint = explicitVersion
      ? requestedVersion
      : (pubPkg == 'sqlite3'
          ? '^2.4.0'
          : (pubPkg == 'postgres' ? '^3.5.0' : 'any'));
  final formattedConstraint = _formatYamlConstraint(effectiveConstraint);

  var updatedExisting = false;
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
        : '  quds: ^0.1.0-alpha.11';
    pubspecFile.writeAsStringSync('''
name: $projName
description: Quds Web application with external pub plugins.
publish_to: none
environment:
  sdk: '>=3.3.0 <4.0.0'
dependencies:
$qudsDep
  $pubPkg: $formattedConstraint
''');
  } else {
    final content = pubspecFile.readAsStringSync();
    final edit = _upsertPubspecDependency(
      content,
      pubPkg,
      effectiveConstraint,
      updateIfPresent: explicitVersion,
    );
    updatedExisting = edit.updated;
    if (edit.added || edit.updated) {
      pubspecFile.writeAsStringSync(edit.content);
    }
  }

  final pluginDir = Directory('${dir.path}${sep}plugins')
    ..createSync(recursive: true);
  final pluginFile = File('${pluginDir.path}$sep${safePkg}_plugin.dart');
  if (!pluginFile.existsSync()) {
    pluginFile.writeAsStringSync(_defaultPluginTemplate(safePkg));
  }

  // For sqlite / postgres, also scaffold the pure-Quds fluent Query Builder
  // (`lib/db.quds`) and starter SQL migration (`migrations/001_init.sql`).
  if (safePkg == 'sqlite' || safePkg == 'sqlite3' || safePkg == 'postgres') {
    final qbFile = File('${dir.path}${sep}lib${sep}db.quds');
    qbFile.parent.createSync(recursive: true);
    if (!qbFile.existsSync()) {
      qbFile.writeAsStringSync(_defaultQudsQueryBuilderTemplate());
    }
    final migFile = File('${dir.path}${sep}migrations${sep}001_init.sql');
    migFile.parent.createSync(recursive: true);
    if (!migFile.existsSync()) {
      migFile.writeAsStringSync(_defaultMigrationSqlTemplate(
        isPostgres: safePkg == 'postgres',
      ));
    }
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
    packageName: pubPkg,
    versionConstraint: effectiveConstraint,
    updatedExisting: updatedExisting,
  );
}

/// Removes an external `pub` package (or built-in `auth` starter) from
/// [projectDir]: removes its dependency from `pubspec.yaml`, deletes the
/// generated `plugins/<pkg>_plugin.dart` (unless [removePluginFile] is false),
/// cleans up any stale `.quds_web/runner.dart`, and optionally runs
/// `dart pub get`.
Future<QudsWebPluginRemoveResult> removePubPluginFromProject(
  String projectDir,
  String packageName, {
  bool removePluginFile = true,
  bool runPubGet = true,
  String dartExecutable = 'dart',
}) async {
  final dir = Directory(projectDir).absolute;
  final sep = Platform.pathSeparator;
  final parsedSpec = parsePackageVersionSpec(packageName);
  final rawKey = parsedSpec.name.toLowerCase();
  final safePkg = rawKey.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
  if (safePkg.isEmpty) {
    throw ArgumentError('Invalid package name "$packageName".');
  }
  if (safePkg == 'quds') {
    throw ArgumentError(
      'Cannot remove core runtime package "quds" from a Quds Web project.',
    );
  }

  // Built-in Auth starter (`qweb remove auth`)
  if (safePkg == 'auth') {
    final removedFiles = <String>[];
    if (removePluginFile) {
      for (final rel in const [
        'app/_middleware.quds',
        'app/login.qhtml',
        'app/logout.quds',
      ]) {
        final f = File('${dir.path}$sep${rel.replaceAll('/', sep)}');
        if (f.existsSync()) {
          f.deleteSync();
          removedFiles.add(f.path);
        }
      }
    }
    return QudsWebPluginRemoveResult(
      packageName: 'auth',
      pubspecPath: '${dir.path}${sep}quds_web.yaml',
      removedFromPubspec: false,
      removedFiles: removedFiles,
      pubGetExitCode: 0,
    );
  }

  final pubPkg = safePkg == 'sqlite' ? 'sqlite3' : safePkg;
  final pubspecFile = File('${dir.path}${sep}pubspec.yaml');
  var removedFromPubspec = false;
  if (pubspecFile.existsSync()) {
    final content = pubspecFile.readAsStringSync();
    final edit = _removePubspecDependency(content, pubPkg);
    if (edit.removed) {
      pubspecFile.writeAsStringSync(edit.content);
      removedFromPubspec = true;
    }
  }

  final removedFiles = <String>[];
  if (removePluginFile) {
    final candidateNames = <String>{
      '${safePkg}_plugin.dart',
      if (safePkg == 'sqlite') 'sqlite3_plugin.dart',
      if (safePkg == 'sqlite3') 'sqlite_plugin.dart',
    };
    for (final name in candidateNames) {
      final pluginFile = File('${dir.path}${sep}plugins$sep$name');
      if (pluginFile.existsSync()) {
        pluginFile.deleteSync();
        removedFiles.add(pluginFile.path);
      }
    }
  }

  // Delete stale generated runner so the next `qweb serve` regenerates imports cleanly.
  if (removedFromPubspec || removedFiles.isNotEmpty) {
    final runnerFile = File('${dir.path}${sep}.quds_web${sep}runner.dart');
    if (runnerFile.existsSync()) {
      runnerFile.deleteSync();
    }
  }

  var code = 0;
  var output = '';
  if (runPubGet &&
      pubspecFile.existsSync() &&
      (removedFromPubspec || removedFiles.isNotEmpty)) {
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

  return QudsWebPluginRemoveResult(
    packageName: pubPkg,
    pubspecPath: pubspecFile.path,
    removedFromPubspec: removedFromPubspec,
    removedFiles: removedFiles,
    pubGetExitCode: code,
    pubGetOutput: output,
  );
}

String _defaultPluginTemplate(String pkg) {
  if (pkg == 'sqlite' || pkg == 'sqlite3') {
    return '''
/// Auto-generated Quds Web SQLite plugin (`host:db`) with parameterized queries
/// and automatic SQL migrations from `migrations/*.sql`.
///
/// Usage in any `.quds` / `.qhtml` file:
///   use host:db as rawDb
///   use lib.db as db   # fluent Query Builder!
library;

import 'dart:io';
import 'package:sqlite3/sqlite3.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

QudsWebPlugin createPlugin() {
  final dbPath = Platform.environment['DATABASE_PATH'] ?? 'data/app.db';
  Database? handle;

  Database ensureOpen() {
    if (handle != null) return handle!;
    final f = File(dbPath);
    f.parent.createSync(recursive: true);
    final db = sqlite3.open(f.path);
    db.execute('PRAGMA journal_mode = WAL;');
    db.execute('PRAGMA foreign_keys = ON;');
    db.execute(
      'CREATE TABLE IF NOT EXISTS _quds_migrations (name TEXT PRIMARY KEY, applied_at TEXT NOT NULL);',
    );
    handle = db;
    return db;
  }

  int runMigrations([String migrationsDir = 'migrations']) {
    final db = ensureOpen();
    final dir = Directory(migrationsDir);
    if (!dir.existsSync()) return 0;
    final applied = {
      for (final r in db.select('SELECT name FROM _quds_migrations'))
        '\${r['name']}',
    };
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.sql'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    var count = 0;
    for (final f in files) {
      final name = f.uri.pathSegments.last;
      if (applied.contains(name)) continue;
      db.execute(f.readAsStringSync());
      db.execute(
        'INSERT INTO _quds_migrations (name, applied_at) VALUES (?, ?)',
        [name, DateTime.now().toUtc().toIso8601String()],
      );
      count++;
    }
    return count;
  }

  List<Object?> normalizeParams(Object? raw) =>
      raw is List ? raw.cast<Object?>() : const <Object?>[];

  return QudsWebPlugin(
    name: 'sqlite',
    onStart: () => runMigrations(),
    onStop: () {
      handle?.dispose();
      handle = null;
    },
    modules: [
      QudsHostModule.builder('host:db',
              description: 'SQLite database with parameterized SQL & migrations.')
          .function('query', (pos, named, ctx) {
            final sql = pos.isNotEmpty ? '\${pos[0]}' : '';
            final params = normalizeParams(pos.length > 1 ? pos[1] : named['params']);
            final rs = ensureOpen().select(sql, params);
            return [
              for (final row in rs)
                {for (final col in rs.columnNames) col: row[col]},
            ];
          })
          .function('queryOne', (pos, named, ctx) {
            final sql = pos.isNotEmpty ? '\${pos[0]}' : '';
            final params = normalizeParams(pos.length > 1 ? pos[1] : named['params']);
            final rs = ensureOpen().select(sql, params);
            if (rs.isEmpty) return null;
            final row = rs.first;
            return {for (final col in rs.columnNames) col: row[col]};
          })
          .function('execute', (pos, named, ctx) {
            final sql = pos.isNotEmpty ? '\${pos[0]}' : '';
            final params = normalizeParams(pos.length > 1 ? pos[1] : named['params']);
            final db = ensureOpen();
            db.execute(sql, params);
            return {
              'changes': db.updatedRows,
              'lastInsertId': db.lastInsertRowId,
            };
          })
          .function('migrate', (pos, named, ctx) {
            final dir = pos.isNotEmpty ? '\${pos[0]}' : 'migrations';
            return runMigrations(dir);
          })
          .build(),
    ],
  );
}
''';
  }
  if (pkg == 'postgres') {
    return '''
/// Auto-generated Quds Web PostgreSQL plugin (`host:db`) with parameterized
/// queries and SQL migrations from `migrations/*.sql`.
///
/// Configure `DATABASE_URL=postgres://user:pass@localhost:5432/mydb` in `.env`.
library;

import 'dart:io';
import 'package:postgres/postgres.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

QudsWebPlugin createPlugin() {
  Connection? conn;

  Future<Connection> ensureOpen() async {
    if (conn != null && conn!.isOpen) return conn!;
    final rawUrl = Platform.environment['DATABASE_URL'] ??
        'postgres://postgres:postgres@127.0.0.1:5432/quds';
    final uri = Uri.parse(rawUrl);
    final userInfo = uri.userInfo.split(':');
    final endpoint = Endpoint(
      host: uri.host.isEmpty ? '127.0.0.1' : uri.host,
      port: uri.hasPort ? uri.port : 5432,
      database: uri.pathSegments.isNotEmpty ? uri.pathSegments.first : 'quds',
      username: userInfo.isNotEmpty && userInfo.first.isNotEmpty ? userInfo.first : 'postgres',
      password: userInfo.length > 1 ? userInfo[1] : '',
    );
    conn = await Connection.open(
      endpoint,
      settings: const ConnectionSettings(sslMode: SslMode.disable),
    );
    await conn!.execute(
      'CREATE TABLE IF NOT EXISTS _quds_migrations (name TEXT PRIMARY KEY, applied_at TEXT NOT NULL);',
    );
    return conn!;
  }

  /// Rewrites portable `?` placeholders into PostgreSQL `\$1, \$2, ...`.
  String rewritePlaceholders(String sql) {
    var idx = 0;
    return sql.replaceAllMapped(RegExp(r'\\?'), (_) => '\\\$\${++idx}');
  }

  Future<int> runMigrations([String migrationsDir = 'migrations']) async {
    final db = await ensureOpen();
    final dir = Directory(migrationsDir);
    if (!dir.existsSync()) return 0;
    final existing = await db.execute('SELECT name FROM _quds_migrations');
    final applied = {for (final r in existing) '\${r.first}'};
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.sql'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    var count = 0;
    for (final f in files) {
      final name = f.uri.pathSegments.last;
      if (applied.contains(name)) continue;
      await db.execute(f.readAsStringSync());
      await db.execute(
        Sql.indexed('INSERT INTO _quds_migrations (name, applied_at) VALUES (\\\$1, \\\$2)'),
        parameters: [name, DateTime.now().toUtc().toIso8601String()],
      );
      count++;
    }
    return count;
  }

  return QudsWebPlugin(
    name: 'postgres',
    onStart: () async {
      await runMigrations();
    },
    onStop: () async {
      await conn?.close();
      conn = null;
    },
    modules: [
      QudsHostModule.builder('host:db',
              description: 'PostgreSQL database with parameterized SQL & migrations.')
          .function('query', (pos, named, ctx) async {
            final sql = rewritePlaceholders(pos.isNotEmpty ? '\${pos[0]}' : '');
            final params = pos.length > 1 && pos[1] is List ? pos[1] as List : const [];
            final db = await ensureOpen();
            final res = await db.execute(Sql.indexed(sql), parameters: params);
            return [for (final row in res) row.toColumnMap()];
          })
          .function('queryOne', (pos, named, ctx) async {
            final sql = rewritePlaceholders(pos.isNotEmpty ? '\${pos[0]}' : '');
            final params = pos.length > 1 && pos[1] is List ? pos[1] as List : const [];
            final db = await ensureOpen();
            final res = await db.execute(Sql.indexed(sql), parameters: params);
            return res.isEmpty ? null : res.first.toColumnMap();
          })
          .function('execute', (pos, named, ctx) async {
            final sql = rewritePlaceholders(pos.isNotEmpty ? '\${pos[0]}' : '');
            final params = pos.length > 1 && pos[1] is List ? pos[1] as List : const [];
            final db = await ensureOpen();
            final res = await db.execute(Sql.indexed(sql), parameters: params);
            return {'changes': res.affectedRows};
          })
          .function('migrate', (pos, named, ctx) async {
            final dir = pos.isNotEmpty ? '\${pos[0]}' : 'migrations';
            return await runMigrations(dir);
          })
          .build(),
    ],
  );
}
''';
  }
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

String _defaultQudsQueryBuilderTemplate() => '''
# Fluent Pure-Quds SQL Query Builder powered by `host:db` (SQLite or PostgreSQL).
# Example:
#   use lib.db as db
#   admins = db.table("users").where("role", "=", "admin").orderBy("id", "desc").limit(20).get()
use host:db as rawDb

class QueryBuilder:
    var _table: String
    var _columns: String = "*"
    var _wheres: List<String> = []
    var _params: List<Object?> = []
    var _orderBy: String = ""
    var _limitVal: int = 0
    var _offsetVal: int = 0

    init(tableName: String):
        _table = tableName

    select(cols: String) -> QueryBuilder:
        _columns = cols
        return this

    where(column: String, op: String, value: Object?) -> QueryBuilder:
        _wheres.add("{column} {op} ?")
        _params.add(value)
        return this

    orderBy(column: String, direction: String = "asc") -> QueryBuilder:
        var dir = "ASC"
        if direction.toUpperCase() == "DESC":
            dir = "DESC"
        _orderBy = " ORDER BY {column} {dir}"
        return this

    limit(n: int) -> QueryBuilder:
        _limitVal = n
        return this

    offset(n: int) -> QueryBuilder:
        _offsetVal = n
        return this

    _whereSql() -> String:
        if _wheres.isEmpty:
            return ""
        return " WHERE " + _wheres.join(" AND ")

    get() -> Object?:
        var sql = "SELECT {_columns} FROM {_table}" + _whereSql() + _orderBy
        if _limitVal > 0:
            sql = sql + " LIMIT {_limitVal}"
        if _offsetVal > 0:
            sql = sql + " OFFSET {_offsetVal}"
        return rawDb.query(sql, _params)

    first() -> Object?:
        _limitVal = 1
        var sql = "SELECT {_columns} FROM {_table}" + _whereSql() + _orderBy + " LIMIT 1"
        return rawDb.queryOne(sql, _params)

    count() -> int:
        sql = "SELECT COUNT(*) AS cnt FROM {_table}" + _whereSql()
        row = rawDb.queryOne(sql, _params)
        if row == null:
            return 0
        return row["cnt"]

    insert(values: Map<String, Object?>) -> Object?:
        keys = values.keys.toList()
        var placeholders: List<String> = []
        var vals: List<Object?> = []
        for k in keys:
            placeholders.add("?")
            vals.add(values[k])
        cols = keys.join(", ")
        qs = placeholders.join(", ")
        return rawDb.execute("INSERT INTO {_table} ({cols}) VALUES ({qs})", vals)

    update(values: Map<String, Object?>) -> Object?:
        var sets: List<String> = []
        var vals: List<Object?> = []
        for k in values.keys:
            sets.add("{k} = ?")
            vals.add(values[k])
        for p in _params:
            vals.add(p)
        setSql = sets.join(", ")
        return rawDb.execute("UPDATE {_table} SET {setSql}" + _whereSql(), vals)

    delete() -> Object?:
        return rawDb.execute("DELETE FROM {_table}" + _whereSql(), _params)

table(name: String) -> QueryBuilder:
    return QueryBuilder(name)

migrate(dir: String = "migrations") -> Object?:
    return rawDb.migrate(dir)
''';

String _defaultMigrationSqlTemplate({required bool isPostgres}) => isPostgres
    ? '''
-- Initial Quds Web PostgreSQL Migration
CREATE TABLE IF NOT EXISTS users (
  id SERIAL PRIMARY KEY,
  email TEXT UNIQUE NOT NULL,
  name TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'user',
  password_hash TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
'''
    : '''
-- Initial Quds Web SQLite Migration
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  email TEXT UNIQUE NOT NULL,
  name TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'user',
  password_hash TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
''';

String _defaultAuthMiddlewareTemplate() => '''
# Folder-level Auth Middleware (`app/_middleware.quds`).
# Runs automatically before every page/route in this folder and subfolders.
use quds:web as web

onRequest(req: Object, res: Object):
    path = req.path()
    # Public routes that do not require authentication
    if path == "/login" || path == "/health" || path.startsWith("/css/") || path.startsWith("/_quds/"):
        return true
    user = web.user()
    if user != null:
        req.set("user", user)
        return true
    # Uncomment the line below to require login for all routes in this folder:
    # web.requireAuth(redirectTo: "/login")
    return true
''';

String _defaultLoginPageTemplate() => '''
---
use quds:web as web

var errorMsg = ""
if req.method() == "POST":
    email = req.input("email", "")
    password = req.input("password", "")
    if email != "" && password != "":
        user = map:
            "email": email
            "role": "admin"
        web.login(user)
        res.redirect("/")
    else:
        errorMsg = "يرجى إدخال البريد الإلكتروني وكلمة المرور"
---
<section style="max-width:420px;margin:40px auto">
  <h1>تسجيل الدخول</h1>
  {% if errorMsg != "" %}
    <p style="color:#f43f5e">{{ errorMsg }}</p>
  {% endif %}
  <form method="POST" action="/login">
    <label>البريد الإلكتروني</label>
    <input type="email" name="email" required style="width:100%;margin:8px 0;padding:10px"/>
    <label>كلمة المرور</label>
    <input type="password" name="password" required style="width:100%;margin:8px 0;padding:10px"/>
    <button type="submit" style="width:100%;padding:10px;margin-top:8px">دخول</button>
  </form>
</section>
''';

/// Resolves the active framework directory for [projectDir] by checking:
/// 1. `quds_web.yaml`'s `framework:` relative/absolute path,
/// 2. `QudsFrameworkRegistry` by installed framework name or CLI alias,
/// 3. local `<projectDir>/framework/` folder.
Directory? resolveFrameworkDirForProject(String projectDir) {
  final absRoot = Directory(projectDir).absolute.path;
  final sep = Platform.pathSeparator;
  final yamlFile = File('$absRoot${sep}quds_web.yaml');
  final ymlFile = File('$absRoot${sep}quds_web.yml');
  final cfgFile = yamlFile.existsSync()
      ? yamlFile
      : (ymlFile.existsSync() ? ymlFile : null);
  if (cfgFile != null) {
    final cfg = QudsWebConfig.resolve(yamlSource: cfgFile.readAsStringSync());
    final raw = cfg.frameworkPath;
    if (raw != null && raw.isNotEmpty) {
      final abs = Directory(
        raw.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(raw)
            ? raw
            : '$absRoot$sep$raw',
      );
      if (abs.existsSync()) return abs.absolute;
      final installed = QudsFrameworkRegistry().findByNameOrCli(raw);
      if (installed != null && Directory(installed.path).existsSync()) {
        return Directory(installed.path).absolute;
      }
      return null;
    }
  }
  final local = Directory('$absRoot${sep}framework');
  return local.existsSync() ? local.absolute : null;
}

/// Discovers `plugins/*_plugin.dart` files inside [projectDir] AND inside the
/// project's active framework (`<frameworkDir>/plugins/*_plugin.dart` or
/// `framework.yaml` `plugins:`).
///
/// Project plugins are returned as bare filenames (e.g. `crypto_plugin.dart`)
/// for backward compatibility; framework plugins are returned as `file://` URIs
/// (unless overridden by a project plugin of the same basename).
List<String> discoverPluginFiles(String projectDir, {String? frameworkDir}) {
  final absProject = Directory(projectDir).absolute.path;
  final sep = Platform.pathSeparator;
  final projectPluginsDir = Directory('$absProject${sep}plugins');

  final projectFiles = <String>[];
  final projectBaseNames = <String>{};
  if (projectPluginsDir.existsSync()) {
    for (final f in projectPluginsDir
        .listSync(followLinks: false)
        .whereType<File>()
        .where((f) => f.path.endsWith('_plugin.dart'))) {
      final base = f.uri.pathSegments.last;
      projectFiles.add(base);
      projectBaseNames.add(base);
    }
    projectFiles.sort();
  }

  final fwDir = frameworkDir != null
      ? Directory(frameworkDir).absolute
      : resolveFrameworkDirForProject(absProject);
  final fwUris = <String>[];
  if (fwDir != null && fwDir.existsSync()) {
    final manifest = QudsFrameworkManifest.tryLoadFromDir(fwDir.path);
    final candidates = <File>[];
    if (manifest != null && manifest.pluginPaths.isNotEmpty) {
      for (final rel in manifest.pluginPaths) {
        final f = File(
          '${fwDir.path}$sep${rel.replaceAll('/', sep)}',
        ).absolute;
        if (f.existsSync()) candidates.add(f);
      }
    } else {
      final fwPlugDir = Directory('${fwDir.path}${sep}plugins');
      if (fwPlugDir.existsSync()) {
        candidates.addAll(
          fwPlugDir
              .listSync(followLinks: false)
              .whereType<File>()
              .where((f) => f.path.endsWith('_plugin.dart')),
        );
      }
    }
    candidates.sort((a, b) => a.path.compareTo(b.path));
    for (final f in candidates) {
      final base = f.uri.pathSegments.last;
      if (projectBaseNames.contains(base)) continue;
      fwUris.add(f.absolute.uri.toString());
    }
  }

  return [...fwUris, ...projectFiles];
}

/// Syncs `dependencies:` declared in a framework's [manifest] into [projectDir]'s
/// `pubspec.yaml` (without overwriting existing user-pinned versions) and
/// optionally runs `dart pub get`.
Future<
    ({
      String pubspecPath,
      List<String> addedPackages,
      int pubGetExitCode,
      String pubGetOutput
    })> syncFrameworkDependenciesToProject(
  String projectDir,
  QudsFrameworkManifest manifest, {
  String? qudsSdkPath,
  bool runPubGet = true,
  String dartExecutable = 'dart',
}) async {
  final dir = Directory(projectDir).absolute;
  final sep = Platform.pathSeparator;
  final pubspecFile = File('${dir.path}${sep}pubspec.yaml');

  final fwPlugins = discoverPluginFiles(dir.path);
  if (manifest.pubDependencies.isEmpty && fwPlugins.isEmpty) {
    return (
      pubspecPath: pubspecFile.path,
      addedPackages: const <String>[],
      pubGetExitCode: 0,
      pubGetOutput: '',
    );
  }

  final added = <String>[];
  if (!pubspecFile.existsSync()) {
    final projName = dir.uri.pathSegments
        .lastWhere((s) => s.isNotEmpty, orElse: () => 'quds_web_app')
        .replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    final qudsDep = qudsSdkPath != null
        ? '  quds:\n    path: $qudsSdkPath'
        : '  quds: ^0.1.0-alpha.11';
    final depLines = StringBuffer();
    for (final e in manifest.pubDependencies.entries) {
      depLines.writeln('  ${e.key}: ${_formatYamlConstraint(e.value)}');
      added.add(e.key);
    }
    pubspecFile.writeAsStringSync('''
name: $projName
description: Quds Web application powered by ${manifest.name}.
publish_to: none
environment:
  sdk: '>=3.3.0 <4.0.0'
dependencies:
$qudsDep
$depLines''');
  } else {
    var content = pubspecFile.readAsStringSync();
    var changed = false;
    for (final e in manifest.pubDependencies.entries) {
      final edit = _upsertPubspecDependency(
        content,
        e.key,
        e.value,
        updateIfPresent: false,
      );
      if (edit.added) {
        content = edit.content;
        changed = true;
        added.add(e.key);
      }
    }
    if (changed) {
      pubspecFile.writeAsStringSync(content);
    }
  }

  var code = 0;
  var output = '';
  if (runPubGet &&
      (added.isNotEmpty ||
          !File('${dir.path}$sep.dart_tool${sep}package_config.json')
              .existsSync())) {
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

  return (
    pubspecPath: pubspecFile.path,
    addedPackages: List<String>.unmodifiable(added),
    pubGetExitCode: code,
    pubGetOutput: output,
  );
}

/// Appends or updates a declarative `native:` shared library entry in
/// `<projectDir>/quds_web.yaml`.
File addNativeLibraryToProjectConfig(
  String projectDir, {
  required String name,
  String? defaultPath,
  String? linuxPath,
  String? macosPath,
  String? windowsPath,
  required Map<String, String> functions,
}) {
  final dir = Directory(projectDir).absolute;
  final sep = Platform.pathSeparator;
  final cfgFile = File('${dir.path}${sep}quds_web.yaml');
  var existing = cfgFile.existsSync() ? cfgFile.readAsStringSync() : '';
  final buf = StringBuffer();
  if (existing.isNotEmpty) {
    buf.write(existing);
    if (!existing.endsWith('\n')) buf.writeln();
  }
  final hasNativeSection =
      RegExp(r'^native\s*:', multiLine: true).hasMatch(existing);
  if (!hasNativeSection) {
    if (existing.isNotEmpty) buf.writeln();
    buf.writeln('native:');
  }
  buf.writeln('  $name:');
  if (defaultPath != null &&
      linuxPath == null &&
      macosPath == null &&
      windowsPath == null) {
    buf.writeln('    library: "$defaultPath"');
  } else {
    buf.writeln('    library:');
    if (defaultPath != null) buf.writeln('      default: "$defaultPath"');
    if (linuxPath != null) buf.writeln('      linux: "$linuxPath"');
    if (macosPath != null) buf.writeln('      macos: "$macosPath"');
    if (windowsPath != null) buf.writeln('      windows: "$windowsPath"');
  }
  buf.writeln('    functions:');
  for (final e in functions.entries) {
    buf.writeln('      ${e.key}: "${e.value}"');
  }
  cfgFile.writeAsStringSync(buf.toString());
  return cfgFile;
}

String _pluginImportUri(String entry) {
  if (entry.startsWith('file:') ||
      entry.startsWith('/') ||
      entry.startsWith('package:')) {
    return entry;
  }
  return '../plugins/$entry';
}

/// Generates `.quds_web/craft_runner.dart` uniting all discovered project +
/// framework `plugins/*_plugin.dart` modules so `qweb craft` / framework CLI
/// commands (like `migrate`, `db:seed`) can invoke `host:db`, `host:crypto`,
/// or any external `pub.dev` plugin directly from `.quds` commands!
File generateAutoCraftRunner(
  String projectDir,
  List<String> pluginFiles, {
  String? frameworkDir,
}) {
  final dir = Directory(projectDir).absolute;
  final sep = Platform.pathSeparator;
  final hidden = Directory('${dir.path}$sep.quds_web')
    ..createSync(recursive: true);
  final runner = File('${hidden.path}${sep}craft_runner.dart');

  final imports = StringBuffer();
  final pluginList = StringBuffer();
  for (var i = 0; i < pluginFiles.length; i++) {
    final alias = 'p$i';
    imports.writeln("import '${_pluginImportUri(pluginFiles[i])}' as $alias;");
    pluginList.writeln('    $alias.createPlugin(),');
  }
  final fwLiteral = frameworkDir == null ? 'null' : "r'''$frameworkDir'''";

  runner.writeAsStringSync('''
// GENERATED AUTOMATICALLY BY `qweb craft` — DO NOT EDIT MANUALLY.
import 'dart:io';
import 'package:quds/web_server.dart';
$imports
Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('Usage: craft_runner <command> [args...]');
    exit(64);
  }
  final plugins = <QudsWebPlugin>[
$pluginList  ];
  for (final p in plugins) {
    if (p.onStart != null) await p.onStart!();
  }
  try {
    final cli = QudsFrameworkCli(
      Directory.current.path,
      frameworkDir: $fwLiteral,
    );
    final res = await cli.runCommandTokens(
      args,
      echoToStdout: true,
      plugins: plugins,
    );
    if (!res.succeeded && res.error != null) {
      stderr.writeln(res.error);
    }
    exitCode = res.exitCode;
  } finally {
    for (final p in plugins.reversed) {
      if (p.onStop != null) await p.onStop!();
    }
  }
}
''');
  return runner;
}

/// Generates `.quds_web/runner.dart` automatically uniting all discovered
/// project and framework `plugins/*_plugin.dart` modules so `quds serve`
/// boots them with zero manual `bin/server.dart` boilerplate!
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
    imports.writeln("import '${_pluginImportUri(pluginFiles[i])}' as $alias;");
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
  bool? reactivity;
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
    } else if (a == '--reactivity') {
      reactivity = true;
    } else if (a == '--no-reactivity') {
      reactivity = false;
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
      reactivity: reactivity,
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
