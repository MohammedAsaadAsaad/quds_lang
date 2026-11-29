/// Environment file (`.env` / `.env.local`) loader and HTTP path protection
/// rules for Quds Web Engine.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

/// Parses `.env` file contents into key-value pairs.
///
/// Supports:
/// - `KEY=value`
/// - `export KEY=value`
/// - Single-quoted `'literal'` and double-quoted `"escaped\nvalue"` strings
/// - Inline `# comments` for unquoted values
/// - `${OTHER_KEY}` interpolation referencing earlier keys or [baseEnv]
class QudsEnvLoader {
  const QudsEnvLoader._();

  static Map<String, String> parse(
    String source, {
    Map<String, String> baseEnv = const {},
  }) {
    final result = <String, String>{};
    final lines = source.replaceAll('\r\n', '\n').split('\n');

    for (final rawLine in lines) {
      var line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('export ') || line.startsWith('export\t')) {
        line = line.substring(6).trim();
      }
      final eq = line.indexOf('=');
      if (eq <= 0) continue;

      final key = line.substring(0, eq).trim();
      if (!_isValidEnvKey(key)) continue;

      final rawVal = line.substring(eq + 1).trim();
      String value;
      if (rawVal.length >= 2 &&
          rawVal.startsWith('"') &&
          rawVal.endsWith('"')) {
        value = _unescapeDoubleQuoted(rawVal.substring(1, rawVal.length - 1));
        value = _interpolate(value, baseEnv, result);
      } else if (rawVal.length >= 2 &&
          rawVal.startsWith("'") &&
          rawVal.endsWith("'")) {
        value = rawVal.substring(1, rawVal.length - 1);
      } else {
        value = _stripInlineComment(rawVal).trim();
        value = _interpolate(value, baseEnv, result);
      }
      result[key] = value;
    }
    return result;
  }

  static bool _isValidEnvKey(String key) {
    if (key.isEmpty) return false;
    final first = key.codeUnitAt(0);
    final validFirst = (first >= 65 && first <= 90) ||
        (first >= 97 && first <= 122) ||
        first == 95;
    if (!validFirst) return false;
    for (var i = 1; i < key.length; i++) {
      final c = key.codeUnitAt(i);
      final ok = (c >= 65 && c <= 90) ||
          (c >= 97 && c <= 122) ||
          (c >= 48 && c <= 57) ||
          c == 95;
      if (!ok) return false;
    }
    return true;
  }

  static String _stripInlineComment(String raw) {
    for (var i = 0; i < raw.length; i++) {
      if (raw[i] == '#' &&
          (i == 0 || raw[i - 1] == ' ' || raw[i - 1] == '\t')) {
        return raw.substring(0, i);
      }
    }
    return raw;
  }

  static String _unescapeDoubleQuoted(String raw) {
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (raw[i] == '\\' && i + 1 < raw.length) {
        final next = raw[++i];
        switch (next) {
          case 'n':
            buf.write('\n');
          case 'r':
            buf.write('\r');
          case 't':
            buf.write('\t');
          case '"':
            buf.write('"');
          case '\\':
            buf.write('\\');
          default:
            buf.write('\\$next');
        }
      } else {
        buf.write(raw[i]);
      }
    }
    return buf.toString();
  }

  static String _interpolate(
    String value,
    Map<String, String> baseEnv,
    Map<String, String> current,
  ) {
    return value.replaceAllMapped(RegExp(r'\$\{([A-Za-z_][A-Za-z0-9_]*)\}'),
        (m) {
      final k = m.group(1)!;
      return current[k] ?? baseEnv[k] ?? '';
    });
  }
}

/// Layered environment store: `.env` -> `.env.local` -> process env overrides.
class QudsEnvStore {
  QudsEnvStore({
    Map<String, String> dotEnv = const {},
    Map<String, String> dotEnvLocal = const {},
    Map<String, String> systemEnv = const {},
    Set<String>? allowedVars,
  })  : _values = {
          ...dotEnv,
          ...dotEnvLocal,
          ...systemEnv,
        },
        _allowedVars =
            allowedVars == null ? null : Set.unmodifiable(allowedVars);

  final Map<String, String> _values;
  final Set<String>? _allowedVars;

  /// Returns an unmodifiable snapshot of visible environment variables.
  Map<String, String> get visibleValues {
    if (_allowedVars == null) return Map.unmodifiable(_values);
    return Map.unmodifiable({
      for (final e in _values.entries)
        if (_allowedVars.contains(e.key)) e.key: e.value,
    });
  }

  /// Reads raw value without sandbox allowlist filtering (for server bootstrap).
  String? getInternal(String key) => _values[key];

  bool isAllowed(String key) =>
      _allowedVars == null || _allowedVars.contains(key);

  bool has(String key) => isAllowed(key) && _values.containsKey(key);

  String? get(String key, [String? defaultValue]) {
    if (!isAllowed(key)) return defaultValue;
    return _values[key] ?? defaultValue;
  }

  int getInt(String key, [int defaultValue = 0]) {
    final raw = get(key);
    if (raw == null) return defaultValue;
    return int.tryParse(raw.trim()) ?? defaultValue;
  }

  bool getBool(String key, [bool defaultValue = false]) {
    final raw = get(key)?.trim().toLowerCase();
    if (raw == null || raw.isEmpty) return defaultValue;
    if (raw == '1' || raw == 'true' || raw == 'yes' || raw == 'on') return true;
    if (raw == '0' || raw == 'false' || raw == 'no' || raw == 'off') {
      return false;
    }
    return defaultValue;
  }
}

/// Returns true if an incoming HTTP path attempts to access sensitive server
/// configuration, environment files, private templates, or parent directories.
bool isProtectedWebPath(String rawPath) {
  final normalized = rawPath.replaceAll('\\', '/');
  final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();

  for (var i = 0; i < segments.length; i++) {
    final seg = segments[i];
    final lower = seg.toLowerCase();
    if (seg == '..' || seg == '.') return true;
    if (seg.startsWith('.')) {
      return true; // blocks .env, .env.local, .git, .quds_web
    }
    if (seg.startsWith('_')) {
      return true; // blocks _layout.qhtml, _guard.quds, _partials
    }
    if (i == 0 &&
        const {
          'quds_web.yaml',
          'quds_web.yml',
          'pubspec.yaml',
          'pubspec.lock',
          'routes.quds',
          'plugins',
          'native',
          'lib',
          'bin',
          'cli',
          'framework',
        }.contains(lower)) {
      return true;
    }
  }
  return false;
}
