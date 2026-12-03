/// **Quds Persistent Key-Value Storage Module (`quds:storage`)** — 100% Pure Dart.
///
/// Gives every `.qapp` or `.quds` application isolated, persistent key-value
/// storage inside its own Runtime working directory (`<workDir>/storage.json`),
/// with automatic in-memory fallback on Web or ephemeral sessions.
///
/// ```quds
/// use quds:storage as storage
///
/// langAr = storage.get("ar", true)
/// storage.set("ar", false)
/// storage.set("last_result", 42.5)
/// ```
library;

import 'dart:convert';

import 'host_bridge.dart';

/// Builds the built-in `quds:storage` host module.
///
/// When [loadJson] and [saveJson] are provided (for example by
/// `QappIsolatedRunner` backed by `<workDir>/storage.json`), every mutation is
/// persisted immediately and survives app restarts.
QudsHostModule buildQudsStorageModule({
  String? Function()? loadJson,
  void Function(String jsonText)? saveJson,
  Map<String, Object?>? initialData,
}) {
  final store = <String, Object?>{};
  if (initialData != null) {
    store.addAll(initialData);
  }
  if (loadJson != null) {
    try {
      final raw = loadJson();
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            store['${entry.key}'] = entry.value;
          }
        }
      }
    } catch (_) {}
  }

  Object? sanitize(Object? v) {
    if (v == null || v is bool || v is num || v is String) return v;
    if (v is List) return [for (final x in v) sanitize(x)];
    if (v is Map) {
      return {for (final e in v.entries) '${e.key}': sanitize(e.value)};
    }
    return '$v';
  }

  void flush() {
    if (saveJson == null) return;
    try {
      saveJson(const JsonEncoder.withIndent('  ').convert(store));
    } catch (_) {}
  }

  final b = QudsHostModuleBuilder('quds:storage');

  b.function(
    'get',
    (pos, named, _) {
      final key = '${named['key'] ?? (pos.isNotEmpty ? pos[0] : '')}';
      final fallback = named.containsKey('defaultValue')
          ? named['defaultValue']
          : (named.containsKey('fallback')
              ? named['fallback']
              : (pos.length > 1 ? pos[1] : null));
      if (!store.containsKey(key)) return fallback;
      return store[key];
    },
    documentation:
        'Reads a persisted value by key, returning optional default when absent.',
  );

  b.function(
    'set',
    (pos, named, _) {
      final key = '${named['key'] ?? (pos.isNotEmpty ? pos[0] : '')}';
      final val = named.containsKey('value')
          ? named['value']
          : (pos.length > 1 ? pos[1] : null);
      if (key.isEmpty) return false;
      store[key] = sanitize(val);
      flush();
      return true;
    },
    documentation:
        'Stores a JSON-compatible value under key and persists immediately.',
  );

  b.function(
    'has',
    (pos, named, _) {
      final key = '${named['key'] ?? (pos.isNotEmpty ? pos[0] : '')}';
      return store.containsKey(key);
    },
    documentation: 'Returns true if key exists in persistent storage.',
  );

  b.function(
    'remove',
    (pos, named, _) {
      final key = '${named['key'] ?? (pos.isNotEmpty ? pos[0] : '')}';
      final existed = store.containsKey(key);
      store.remove(key);
      if (existed) flush();
      return existed;
    },
    documentation: 'Removes a single key from persistent storage.',
  );

  b.function(
    'clear',
    (pos, named, _) {
      store.clear();
      flush();
      return true;
    },
    documentation: 'Clears all persisted keys for this application.',
  );

  b.function(
    'keys',
    (pos, named, _) => store.keys.toList()..sort(),
    documentation: 'Returns a sorted list of all persisted keys.',
  );

  b.function(
    'all',
    (pos, named, _) => Map<Object?, Object?>.from(store),
    documentation: 'Returns a copy of the entire persisted key-value map.',
  );

  return b.build();
}
