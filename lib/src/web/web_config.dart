/// Declarative configuration (`quds_web.yaml` + `.env` + CLI overrides)
/// for Quds Web Engine, including zero-Dart declarative native FFI library
/// specifications.
///
/// 100% pure Dart (zero `dart:io` or `dart:ffi` imports).
library;

import 'env_loader.dart';

/// Operating mode of [QudsWebEngine].
enum QudsWebMode {
  /// Full website + templates (`.qhtml`) + static files + API endpoints.
  full,

  /// Pure REST API mode: disables HTML template rendering, guarantees JSON
  /// responses and JSON error payloads (`400`/`404`/`405`/`500`).
  apiOnly,
}

/// Signature metadata for one C/Rust function exposed via declarative FFI.
///
/// Format: `"returnType(argType1, argType2, ...)"`
/// Supported types: `void`, `int32`, `int64`, `double`, `utf8`.
class QudsNativeFunctionSpec {
  const QudsNativeFunctionSpec({
    required this.name,
    required this.symbol,
    required this.returnType,
    required this.paramTypes,
  });

  final String name;
  final String symbol;
  final String returnType;
  final List<String> paramTypes;

  static QudsNativeFunctionSpec parse(String name, String rawSpec) {
    final trimmed = rawSpec.trim();
    // Optional explicit C symbol syntax: "c_sym: double(int32, int32)"
    var symbol = name;
    var sig = trimmed;
    final colonIdx = trimmed.indexOf(':');
    if (colonIdx > 0 && !trimmed.substring(0, colonIdx).contains('(')) {
      symbol = trimmed.substring(0, colonIdx).trim();
      sig = trimmed.substring(colonIdx + 1).trim();
    }

    final match = RegExp(r'^([A-Za-z0-9_]+)\s*\(([^)]*)\)$').firstMatch(sig);
    if (match == null) {
      throw FormatException(
        'Invalid native function signature for "$name": "$rawSpec". '
        'Expected format like "double(int32, int32)".',
      );
    }
    final ret = _normalizeType(match.group(1)!);
    final rawArgs = match.group(2)!.trim();
    final params = rawArgs.isEmpty
        ? const <String>[]
        : rawArgs
            .split(',')
            .map((a) => _normalizeType(a.trim()))
            .where((a) => a != 'void')
            .toList(growable: false);
    return QudsNativeFunctionSpec(
      name: name,
      symbol: symbol,
      returnType: ret,
      paramTypes: params,
    );
  }

  static String _normalizeType(String raw) {
    final t = raw.trim().toLowerCase();
    return switch (t) {
      'void' => 'void',
      'int' || 'int32' || 'i32' => 'int32',
      'int64' || 'i64' || 'long' => 'int64',
      'double' || 'f64' || 'float64' => 'double',
      'utf8' || 'string' || 'cstring' || 'char*' => 'utf8',
      _ => throw FormatException('Unsupported native FFI type "$raw".'),
    };
  }
}

/// Declarative specification for one native shared library under `native:`.
class QudsNativeLibrarySpec {
  const QudsNativeLibrarySpec({
    required this.name,
    this.defaultPath,
    this.linuxPath,
    this.macosPath,
    this.windowsPath,
    this.functions = const {},
  });

  final String name;
  final String? defaultPath;
  final String? linuxPath;
  final String? macosPath;
  final String? windowsPath;
  final Map<String, QudsNativeFunctionSpec> functions;

  String? pathForPlatform(String os) => switch (os) {
        'linux' => linuxPath ?? defaultPath,
        'macos' => macosPath ?? defaultPath,
        'windows' => windowsPath ?? defaultPath,
        _ => defaultPath ?? linuxPath ?? macosPath ?? windowsPath,
      };
}

/// Complete resolved configuration for a Quds Web project.
class QudsWebConfig {
  const QudsWebConfig({
    this.mode = QudsWebMode.full,
    this.host = '127.0.0.1',
    this.port = 8080,
    this.cacheVersion = 'v1',
    this.corsOrigin,
    this.production = false,
    this.sandbox = false,
    this.allowedEnv = const [],
    this.routesDir,
    this.publicDir = 'public',
    this.frameworkPath,
    this.nativeLibraries = const {},
  });

  final QudsWebMode mode;
  final String host;
  final int port;
  final String cacheVersion;
  final String? corsOrigin;
  final bool production;
  final bool sandbox;
  final List<String> allowedEnv;
  final String? routesDir;
  final String publicDir;
  final String? frameworkPath;
  final Map<String, QudsNativeLibrarySpec> nativeLibraries;

  QudsWebConfig copyWith({
    QudsWebMode? mode,
    String? host,
    int? port,
    String? cacheVersion,
    String? corsOrigin,
    bool clearCors = false,
    bool? production,
    bool? sandbox,
    List<String>? allowedEnv,
    String? routesDir,
    String? publicDir,
    String? frameworkPath,
    Map<String, QudsNativeLibrarySpec>? nativeLibraries,
  }) =>
      QudsWebConfig(
        mode: mode ?? this.mode,
        host: host ?? this.host,
        port: port ?? this.port,
        cacheVersion: cacheVersion ?? this.cacheVersion,
        corsOrigin: clearCors ? null : (corsOrigin ?? this.corsOrigin),
        production: production ?? this.production,
        sandbox: sandbox ?? this.sandbox,
        allowedEnv: allowedEnv ?? this.allowedEnv,
        routesDir: routesDir ?? this.routesDir,
        publicDir: publicDir ?? this.publicDir,
        frameworkPath: frameworkPath ?? this.frameworkPath,
        nativeLibraries: nativeLibraries ?? this.nativeLibraries,
      );

  /// Parses `quds_web.yaml` (if present) and layers `.env` defaults on top.
  static QudsWebConfig resolve({
    String? yamlSource,
    QudsEnvStore? env,
    QudsWebMode? modeOverride,
    String? hostOverride,
    int? portOverride,
    String? cacheVersionOverride,
    String? corsOverride,
    bool? productionOverride,
    bool? sandboxOverride,
  }) {
    final yaml =
        yamlSource != null ? _parseSimpleYaml(yamlSource) : <String, Object?>{};

    QudsWebMode parseMode(Object? raw) {
      final s = raw?.toString().trim().toLowerCase();
      if (s == 'api' || s == 'apionly' || s == 'api_only' || s == 'rest') {
        return QudsWebMode.apiOnly;
      }
      return QudsWebMode.full;
    }

    bool parseBool(Object? raw, bool fallback) {
      if (raw is bool) return raw;
      final s = raw?.toString().trim().toLowerCase();
      if (s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'false' || s == '0' || s == 'no') return false;
      return fallback;
    }

    int parseInt(Object? raw, int fallback) {
      if (raw is int) return raw;
      return int.tryParse(raw?.toString().trim() ?? '') ?? fallback;
    }

    // Parse native: libraries section
    final nativeSpecs = <String, QudsNativeLibrarySpec>{};
    final rawNative = yaml['native'];
    if (rawNative is Map<String, Object?>) {
      for (final entry in rawNative.entries) {
        final name = entry.key;
        final body = entry.value;
        if (body is! Map<String, Object?>) continue;
        String? defPath;
        String? linuxPath;
        String? macosPath;
        String? winPath;
        final libVal = body['library'];
        if (libVal is String) {
          defPath = libVal;
        } else if (libVal is Map<String, Object?>) {
          defPath = libVal['default']?.toString();
          linuxPath = libVal['linux']?.toString();
          macosPath = libVal['macos']?.toString();
          winPath = libVal['windows']?.toString();
        }
        final funcs = <String, QudsNativeFunctionSpec>{};
        final rawFuncs = body['functions'];
        if (rawFuncs is Map<String, Object?>) {
          for (final fn in rawFuncs.entries) {
            if (fn.value != null) {
              funcs[fn.key] =
                  QudsNativeFunctionSpec.parse(fn.key, '${fn.value}');
            }
          }
        }
        nativeSpecs[name] = QudsNativeLibrarySpec(
          name: name,
          defaultPath: defPath,
          linuxPath: linuxPath,
          macosPath: macosPath,
          windowsPath: winPath,
          functions: Map.unmodifiable(funcs),
        );
      }
    }

    final allowedEnv = <String>[
      if (yaml['allowed_env'] is List)
        for (final item in (yaml['allowed_env'] as List)) '$item',
    ];
    final envAllowedRaw = env?.getInternal('QUDS_ALLOWED_ENV');
    if (envAllowedRaw != null && envAllowedRaw.trim().isNotEmpty) {
      for (final part in envAllowedRaw.split(',')) {
        final k = part.trim();
        if (k.isNotEmpty && !allowedEnv.contains(k)) allowedEnv.add(k);
      }
    }

    // Precedence: CLI override > .env / process env > quds_web.yaml > defaults
    final mode = modeOverride ??
        (env?.getInternal('QUDS_MODE') != null
            ? parseMode(env!.getInternal('QUDS_MODE'))
            : (yaml.containsKey('mode')
                ? parseMode(yaml['mode'])
                : QudsWebMode.full));

    final host = hostOverride ??
        env?.getInternal('QUDS_HOST') ??
        yaml['host']?.toString() ??
        '127.0.0.1';

    final port = portOverride ??
        (env?.getInternal('QUDS_PORT') != null
            ? parseInt(env!.getInternal('QUDS_PORT'), 8080)
            : parseInt(yaml['port'], 8080));

    final cacheVersion = cacheVersionOverride ??
        env?.getInternal('QUDS_CACHE_VERSION') ??
        yaml['cache_version']?.toString() ??
        'v1';

    final corsOrigin = corsOverride ??
        env?.getInternal('QUDS_CORS') ??
        yaml['cors']?.toString();

    final production = productionOverride ??
        (env?.getInternal('QUDS_PROD') != null
            ? parseBool(env!.getInternal('QUDS_PROD'), false)
            : parseBool(yaml['production'], false));

    final sandbox = sandboxOverride ??
        (env?.getInternal('QUDS_SANDBOX') != null
            ? parseBool(env!.getInternal('QUDS_SANDBOX'), false)
            : parseBool(yaml['sandbox'], false));

    final frameworkPath =
        env?.getInternal('QUDS_FRAMEWORK') ?? yaml['framework']?.toString();

    return QudsWebConfig(
      mode: mode,
      host: host,
      port: port,
      cacheVersion: cacheVersion,
      corsOrigin: (corsOrigin == null || corsOrigin.trim().isEmpty)
          ? null
          : corsOrigin.trim(),
      production: production,
      sandbox: sandbox,
      allowedEnv: List.unmodifiable(allowedEnv),
      routesDir: (yaml['app_dir'] ?? yaml['routes_dir'])?.toString(),
      publicDir: yaml['public_dir']?.toString() ?? 'public',
      frameworkPath: (frameworkPath == null || frameworkPath.trim().isEmpty)
          ? null
          : frameworkPath.trim(),
      nativeLibraries: Map.unmodifiable(nativeSpecs),
    );
  }
}

/// Minimal pure-Dart indentation YAML parser for `quds_web.yaml` (supports
/// nested maps, string lists, inline comments, and quoted scalars).
Map<String, Object?> _parseSimpleYaml(String source) {
  final root = <String, Object?>{};
  final stack = <(int, Object)>[(-1, root)];
  final lines = source.replaceAll('\r\n', '\n').split('\n');

  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    final indent = raw.length - raw.trimLeft().length;
    while (stack.length > 1 && indent <= stack.last.$1) {
      stack.removeLast();
    }

    if (trimmed.startsWith('- ')) {
      final itemVal = _parseYamlScalar(_stripYamlComment(trimmed.substring(2)));
      final parent = stack.last.$2;
      if (parent is List<Object?>) {
        parent.add(itemVal);
      }
      continue;
    }

    final colon = trimmed.indexOf(':');
    if (colon <= 0) continue;

    final key = trimmed.substring(0, colon).trim();
    final rest = _stripYamlComment(trimmed.substring(colon + 1)).trim();
    final parent = stack.last.$2;
    if (parent is! Map<String, Object?>) continue;

    if (rest.isEmpty) {
      // Peek ahead to determine whether the nested block is a list or a map.
      var isList = false;
      for (var j = i + 1; j < lines.length; j++) {
        final nextTrim = lines[j].trim();
        if (nextTrim.isEmpty || nextTrim.startsWith('#')) continue;
        final nextIndent = lines[j].length - lines[j].trimLeft().length;
        if (nextIndent > indent && nextTrim.startsWith('- ')) {
          isList = true;
        }
        break;
      }
      if (isList) {
        final list = <Object?>[];
        parent[key] = list;
        stack.add((indent, list));
      } else {
        final map = <String, Object?>{};
        parent[key] = map;
        stack.add((indent, map));
      }
    } else if (rest.startsWith('[') && rest.endsWith(']')) {
      final inner = rest.substring(1, rest.length - 1).trim();
      parent[key] = inner.isEmpty
          ? <Object?>[]
          : inner.split(',').map((s) => _parseYamlScalar(s.trim())).toList();
    } else {
      parent[key] = _parseYamlScalar(rest);
    }
  }
  return root;
}

String _stripYamlComment(String raw) {
  var inSingle = false;
  var inDouble = false;
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (ch == "'" && !inDouble) {
      inSingle = !inSingle;
    } else if (ch == '"' && !inSingle) {
      inDouble = !inDouble;
    } else if (ch == '#' && !inSingle && !inDouble) {
      if (i == 0 || raw[i - 1] == ' ' || raw[i - 1] == '\t') {
        return raw.substring(0, i);
      }
    }
  }
  return raw;
}

Object _parseYamlScalar(String raw) {
  final s = raw.trim();
  if (s.length >= 2 &&
      ((s.startsWith('"') && s.endsWith('"')) ||
          (s.startsWith("'") && s.endsWith("'")))) {
    return s.substring(1, s.length - 1);
  }
  final lower = s.toLowerCase();
  if (lower == 'true') return true;
  if (lower == 'false') return false;
  final asInt = int.tryParse(s);
  if (asInt != null) return asInt;
  final asDouble = double.tryParse(s);
  if (asDouble != null) return asDouble;
  return s;
}
