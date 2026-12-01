/// Pure-Dart shared key-value cache & Output Cache abstraction supporting
/// TTL expiration, tag-based bulk invalidation, and cross-worker persistence.
library;

import 'dart:convert';
import 'dart:typed_data';

/// Abstract shared key-value store backing cross-worker sessions, app cache,
/// and HTTP Output Caching.
abstract class QudsSharedStore {
  Object? get(String key);

  void set(
    String key,
    Object? value, {
    Duration? ttl,
    List<String> tags = const [],
  });

  bool delete(String key);

  /// Deletes all keys previously tagged with [tag]. Returns number removed.
  int invalidateTag(String tag);

  void clear();
}

class _MemEntry {
  _MemEntry({
    required this.value,
    this.expiresAt,
    required this.tags,
  });

  final Object? value;
  final DateTime? expiresAt;
  final Set<String> tags;

  bool get isExpired =>
      expiresAt != null && DateTime.now().toUtc().isAfter(expiresAt!);
}

/// Pure-Dart in-memory [QudsSharedStore] (default for single-process & tests).
class MemorySharedStore implements QudsSharedStore {
  final Map<String, _MemEntry> _data = {};

  @override
  Object? get(String key) {
    final entry = _data[key];
    if (entry == null) return null;
    if (entry.isExpired) {
      _data.remove(key);
      return null;
    }
    return entry.value;
  }

  @override
  void set(
    String key,
    Object? value, {
    Duration? ttl,
    List<String> tags = const [],
  }) {
    _data[key] = _MemEntry(
      value: value,
      expiresAt: ttl != null ? DateTime.now().toUtc().add(ttl) : null,
      tags: {for (final t in tags) t.trim()}..remove(''),
    );
  }

  @override
  bool delete(String key) => _data.remove(key) != null;

  @override
  int invalidateTag(String tag) {
    final norm = tag.trim();
    if (norm.isEmpty) return 0;
    final doomed = <String>[];
    _data.forEach((k, v) {
      if (v.tags.contains(norm) || v.isExpired) {
        doomed.add(k);
      }
    });
    for (final k in doomed) {
      _data.remove(k);
    }
    return doomed.length;
  }

  @override
  void clear() => _data.clear();
}

/// Output-cache policy declared by a route via `res.outputCache(...)`.
class QudsOutputCachePolicy {
  const QudsOutputCachePolicy({
    required this.ttlSeconds,
    this.tags = const [],
    this.varyByQuery = const [],
    this.varyByHeaders = const [],
  });

  final int ttlSeconds;
  final List<String> tags;
  final List<String> varyByQuery;
  final List<String> varyByHeaders;
}

/// Serialized HTTP response stored in [QudsSharedStore] for Output Caching.
class QudsCachedHttpOutput {
  const QudsCachedHttpOutput({
    required this.statusCode,
    required this.contentType,
    required this.headers,
    required this.bodyBytes,
    this.etag,
  });

  final int statusCode;
  final String contentType;
  final Map<String, String> headers;
  final Uint8List bodyBytes;
  final String? etag;

  Map<String, Object?> toJson() => {
        'statusCode': statusCode,
        'contentType': contentType,
        'headers': headers,
        'bodyBase64': base64Encode(bodyBytes),
        if (etag != null) 'etag': etag,
      };

  static QudsCachedHttpOutput? fromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final m = raw.cast<String, Object?>();
      final hdrs = <String, String>{};
      if (m['headers'] is Map) {
        (m['headers'] as Map).forEach((k, v) => hdrs['$k'] = '$v');
      }
      return QudsCachedHttpOutput(
        statusCode: (m['statusCode'] as num?)?.toInt() ?? 200,
        contentType: '${m['contentType'] ?? 'text/html; charset=utf-8'}',
        headers: hdrs,
        bodyBytes: base64Decode('${m['bodyBase64'] ?? ''}'),
        etag: m['etag']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }
}
