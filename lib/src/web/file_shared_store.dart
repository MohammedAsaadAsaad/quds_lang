/// Filesystem-backed atomic [QudsSharedStore] enabling shared sessions,
/// application cache, and Output Caching across multiple worker isolates and
/// independent server processes.
library;

import 'dart:convert';
import 'dart:io';

import 'shared_store.dart';

/// Atomic file-backed [QudsSharedStore] storing JSON records with TTL and tags.
class FileSharedStore implements QudsSharedStore {
  FileSharedStore(this.storeFilePath);

  final String storeFilePath;

  File get _file => File(storeFilePath);

  Map<String, Map<String, Object?>> _readAll() {
    final f = _file;
    if (!f.existsSync()) return {};
    try {
      final raw = f.readAsStringSync().trim();
      if (raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, Map<String, Object?>>{};
      decoded.forEach((k, v) {
        if (v is Map) {
          out['$k'] = v.cast<String, Object?>();
        }
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  void _writeAll(Map<String, Map<String, Object?>> data) {
    final f = _file;
    if (!f.parent.existsSync()) {
      f.parent.createSync(recursive: true);
    }
    final tmp = File(
      '${f.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    tmp.writeAsStringSync(jsonEncode(data));
    tmp.renameSync(f.path);
  }

  static bool _isExpired(Map<String, Object?> entry) {
    final expMs = (entry['expiresAtMs'] as num?)?.toInt();
    if (expMs == null) return false;
    return DateTime.now().toUtc().millisecondsSinceEpoch > expMs;
  }

  @override
  Object? get(String key) {
    final all = _readAll();
    final entry = all[key];
    if (entry == null) return null;
    if (_isExpired(entry)) {
      all.remove(key);
      _writeAll(all);
      return null;
    }
    return entry['value'];
  }

  @override
  void set(
    String key,
    Object? value, {
    Duration? ttl,
    List<String> tags = const [],
  }) {
    final all = _readAll();
    all.removeWhere((_, v) => _isExpired(v));
    all[key] = {
      'value': value,
      if (ttl != null)
        'expiresAtMs': DateTime.now().toUtc().add(ttl).millisecondsSinceEpoch,
      'tags': [
        for (final t in tags)
          if (t.trim().isNotEmpty) t.trim(),
      ],
    };
    _writeAll(all);
  }

  @override
  bool delete(String key) {
    final all = _readAll();
    final removed = all.remove(key) != null;
    if (removed) _writeAll(all);
    return removed;
  }

  @override
  int invalidateTag(String tag) {
    final norm = tag.trim();
    if (norm.isEmpty) return 0;
    final all = _readAll();
    var removed = 0;
    final keys = all.keys.toList();
    for (final k in keys) {
      final entry = all[k]!;
      final tags =
          (entry['tags'] as List?)?.map((e) => '$e').toSet() ?? const {};
      if (tags.contains(norm) || _isExpired(entry)) {
        all.remove(k);
        removed++;
      }
    }
    if (removed > 0) _writeAll(all);
    return removed;
  }

  @override
  void clear() {
    _writeAll({});
  }
}
