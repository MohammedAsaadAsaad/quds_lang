/// Pure-Dart HTTP request, response, cookie, session, client cache directive,
/// and virtual file source types for Quds Web Engine.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'multipart_parser.dart';
import 'shared_store.dart';

/// Represents an HTTP `Set-Cookie` directive.
class QudsWebCookie {
  const QudsWebCookie({
    required this.name,
    required this.value,
    this.path = '/',
    this.maxAge,
    this.httpOnly = true,
    this.secure = false,
    this.sameSite = 'Lax',
  });

  final String name;
  final String value;
  final String path;
  final int? maxAge;
  final bool httpOnly;
  final bool secure;
  final String? sameSite;

  String toSetCookieHeader() {
    final parts = <String>['$name=$value', 'Path=$path'];
    if (maxAge != null) parts.add('Max-Age=$maxAge');
    if (httpOnly) parts.add('HttpOnly');
    if (secure) parts.add('Secure');
    if (sameSite != null && sameSite!.isNotEmpty) {
      parts.add('SameSite=$sameSite');
    }
    return parts.join('; ');
  }
}

/// Client-side HTTP caching policy attached to a response.
class QudsCacheDirective {
  const QudsCacheDirective({
    this.maxAge = 0,
    this.staleWhileRevalidate,
    this.isPublic = true,
    this.immutable = false,
    this.noStore = false,
    this.version,
  });

  final int maxAge;
  final int? staleWhileRevalidate;
  final bool isPublic;
  final bool immutable;
  final bool noStore;
  final String? version;

  String toHeaderValue() {
    if (noStore) return 'no-store, no-cache, must-revalidate';
    final parts = <String>[
      isPublic ? 'public' : 'private',
      'max-age=$maxAge',
    ];
    if (staleWhileRevalidate != null && staleWhileRevalidate! > 0) {
      parts.add('stale-while-revalidate=$staleWhileRevalidate');
    }
    if (immutable) parts.add('immutable');
    return parts.join(', ');
  }
}

/// Immutable incoming HTTP request processed by [QudsWebEngine].
class QudsWebRequest {
  factory QudsWebRequest({
    required String method,
    required String path,
    Map<String, String> routeParams = const {},
    Map<String, String> queryParams = const {},
    Map<String, String> headers = const {},
    Map<String, String>? cookies,
    String rawBody = '',
    Uint8List? bodyBytes,
    Map<String, String>? formFields,
    List<QudsUploadedFile>? uploadedFiles,
    Object? jsonBody,
    String remoteAddress = '127.0.0.1',
    Map<String, Object?>? locals,
  }) {
    final normHeaders = Map<String, String>.unmodifiable({
      for (final e in headers.entries) e.key.toLowerCase(): e.value,
    });
    final ct = normHeaders['content-type'] ?? '';
    final bytes = bodyBytes ?? Uint8List.fromList(utf8.encode(rawBody));

    Map<String, String> resolvedFields;
    List<QudsUploadedFile> resolvedFiles;
    if (formFields != null || uploadedFiles != null) {
      resolvedFields = Map<String, String>.unmodifiable(formFields ?? const {});
      resolvedFiles =
          List<QudsUploadedFile>.unmodifiable(uploadedFiles ?? const []);
    } else if (ct.toLowerCase().contains('multipart/form-data')) {
      final mp = QudsMultipartParser.parse(contentType: ct, bodyBytes: bytes);
      resolvedFields = Map<String, String>.unmodifiable(mp.fields);
      resolvedFiles = List<QudsUploadedFile>.unmodifiable(mp.files);
    } else {
      resolvedFields =
          Map<String, String>.unmodifiable(_autoParseForm(ct, rawBody));
      resolvedFiles = const [];
    }

    return QudsWebRequest._(
      method: method.toUpperCase(),
      path: path,
      routeParams: Map.unmodifiable(routeParams),
      queryParams: Map.unmodifiable(queryParams),
      headers: normHeaders,
      cookies: Map.unmodifiable(
        cookies ?? parseCookieHeader(normHeaders['cookie']),
      ),
      rawBody: rawBody,
      bodyBytes: bytes,
      formFields: resolvedFields,
      uploadedFiles: resolvedFiles,
      jsonBody: jsonBody ?? _autoParseJson(ct, rawBody),
      remoteAddress: remoteAddress,
      locals: locals ?? <String, Object?>{},
    );
  }

  QudsWebRequest._({
    required this.method,
    required this.path,
    required this.routeParams,
    required this.queryParams,
    required this.headers,
    required this.cookies,
    required this.rawBody,
    required this.bodyBytes,
    required this.formFields,
    required this.uploadedFiles,
    required this.jsonBody,
    required this.remoteAddress,
    required this.locals,
  });

  final String method;
  final String path;
  final Map<String, String> routeParams;
  final Map<String, String> queryParams;
  final Map<String, String> headers;
  final Map<String, String> cookies;
  final String rawBody;
  final Uint8List bodyBytes;
  final Map<String, String> formFields;
  final List<QudsUploadedFile> uploadedFiles;
  final Object? jsonBody;
  final String remoteAddress;

  /// Request-scoped mutable state shared across `_middleware.quds`, `_guard.quds`,
  /// route/page execution, and all nested `_layout.qhtml` wrappers.
  final Map<String, Object?> locals;

  String? header(String name) => headers[name.toLowerCase()];

  QudsUploadedFile? file(String fieldName) {
    for (final f in uploadedFiles) {
      if (f.fieldName == fieldName) return f;
    }
    return null;
  }

  List<QudsUploadedFile> filesForField(String fieldName) =>
      uploadedFiles.where((f) => f.fieldName == fieldName).toList();

  bool get isJson =>
      (header('content-type') ?? '').toLowerCase().contains('application/json');

  /// Whether this request originated from Quds Live partial reactivity (`q-get`/`q-post`/`q-boost`).
  bool get isPartial =>
      header('x-quds-partial') == '1' || header('x-quds-fragment') == '1';

  /// Whether the client explicitly asked for a layout-free HTML fragment (`X-Quds-Fragment: 1`).
  bool get isFragmentOnly => header('x-quds-fragment') == '1';

  /// Optional DOM selector requested by the client (`X-Quds-Target`).
  String? get partialTarget => header('x-quds-target');

  QudsWebRequest withRouteParams(Map<String, String> params) =>
      QudsWebRequest._(
        method: method,
        path: path,
        routeParams: Map.unmodifiable(params),
        queryParams: queryParams,
        headers: headers,
        cookies: cookies,
        rawBody: rawBody,
        bodyBytes: bodyBytes,
        formFields: formFields,
        uploadedFiles: uploadedFiles,
        jsonBody: jsonBody,
        remoteAddress: remoteAddress,
        locals: locals,
      );

  static Map<String, String> parseCookieHeader(String? header) {
    if (header == null || header.trim().isEmpty) return const {};
    final map = <String, String>{};
    for (final pair in header.split(';')) {
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final k = pair.substring(0, eq).trim();
      final v = pair.substring(eq + 1).trim();
      if (k.isNotEmpty) map[k] = v;
    }
    return map;
  }

  static Map<String, String> parseFormUrlEncoded(String raw) {
    if (raw.trim().isEmpty) return const {};
    final out = <String, String>{};
    for (final part in raw.split('&')) {
      if (part.isEmpty) continue;
      final eq = part.indexOf('=');
      if (eq < 0) {
        out[Uri.decodeQueryComponent(part)] = '';
      } else {
        final k = Uri.decodeQueryComponent(part.substring(0, eq));
        final v = Uri.decodeQueryComponent(part.substring(eq + 1));
        out[k] = v;
      }
    }
    return out;
  }

  static Map<String, String> _autoParseForm(String contentType, String body) {
    if (contentType
        .toLowerCase()
        .contains('application/x-www-form-urlencoded')) {
      return parseFormUrlEncoded(body);
    }
    return const {};
  }

  static Object? _autoParseJson(String contentType, String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    if (contentType.toLowerCase().contains('application/json') ||
        trimmed.startsWith('{') ||
        trimmed.startsWith('[')) {
      try {
        return jsonDecode(trimmed);
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}

/// Declarative file download / byte-range streaming directive attached to
/// [QudsWebResponse] via `res.download(...)` or `res.streamFile(...)`.
class QudsFileStreamSpec {
  const QudsFileStreamSpec({
    required this.filePath,
    this.downloadFilename,
    this.contentType,
    this.inline = true,
  });

  final String filePath;
  final String? downloadFilename;
  final String? contentType;
  final bool inline;
}

/// Mutable HTTP response assembled during request execution.
class QudsWebResponse {
  QudsWebResponse({
    this.statusCode = 200,
    String? contentType,
  }) : contentType = contentType ?? 'text/html; charset=utf-8';

  int statusCode;
  String contentType;
  final Map<String, String> headers = {};
  final List<QudsWebCookie> setCookies = [];
  final StringBuffer bodyBuffer = StringBuffer();
  Uint8List? binaryBody;

  String? etag;
  QudsCacheDirective? cacheDirective;
  QudsOutputCachePolicy? outputCachePolicy;
  QudsFileStreamSpec? fileStreamSpec;
  String? layoutPath;
  Map<String, Object?> layoutData = const {};
  bool hasExplicitBody = false;
  bool aborted = false;

  /// Optional per-response override for injecting `/_quds/live.js`
  /// (`null` inherits `config.reactivity`, `false` disables for this response).
  bool? reactivityOverride;

  /// Optional real-time upgrade directive (SSE stream or WebSocket channel).
  QudsWebRealtimeSpec? realtimeSpec;

  /// Optional explicit chunks for chunked Streaming SSR (`res.writeChunk(...)`).
  final List<String> streamedChunks = [];

  /// Whether this response should be flushed incrementally using HTTP chunked transfer.
  bool get isStreaming => streamedChunks.isNotEmpty;

  String get bodyText =>
      binaryBody != null ? utf8.decode(binaryBody!) : bodyBuffer.toString();

  Uint8List buildBodyBytes() =>
      binaryBody ?? Uint8List.fromList(utf8.encode(bodyBuffer.toString()));

  void setBodyText(String text, {String? contentType}) {
    binaryBody = null;
    bodyBuffer
      ..clear()
      ..write(text);
    if (contentType != null) this.contentType = contentType;
    hasExplicitBody = true;
  }

  void setBodyBytes(Uint8List bytes, {required String contentType}) {
    bodyBuffer.clear();
    binaryBody = bytes;
    this.contentType = contentType;
    hasExplicitBody = true;
  }
}

/// Real-time transport kind requested by a route (`res.sse(...)` or `res.websocket(...)`).
enum QudsWebRealtimeKind { sse, webSocket }

/// Declarative real-time upgrade specification attached to [QudsWebResponse].
class QudsWebRealtimeSpec {
  const QudsWebRealtimeSpec({
    required this.kind,
    required this.channel,
    this.initialEvent,
    this.initialData,
    this.heartbeatSeconds = 15,
  });

  final QudsWebRealtimeKind kind;
  final String channel;
  final String? initialEvent;
  final String? initialData;
  final int heartbeatSeconds;
}

/// Single event published through [QudsWebEventBus].
class QudsWebRealtimeEvent {
  const QudsWebRealtimeEvent({
    required this.channel,
    required this.event,
    required this.data,
    required this.id,
  });

  final String channel;
  final String event;
  final String data;
  final int id;

  /// Formats this event according to the Server-Sent Events (SSE) wire protocol.
  String toSseFrame() {
    final buf = StringBuffer('id: $id\n');
    if (event.isNotEmpty && event != 'message') {
      buf.writeln('event: $event');
    }
    for (final line in data.replaceAll('\r\n', '\n').split('\n')) {
      buf.writeln('data: $line');
    }
    buf.writeln();
    return buf.toString();
  }
}

/// Pure-Dart in-process pub/sub event bus powering SSE streams and WebSocket
/// rooms across Quds Web routes and plugins.
class QudsWebEventBus {
  final Map<String, List<StreamController<QudsWebRealtimeEvent>>> _channels =
      {};
  int _nextId = 1;

  /// Publishes [data] under [event] to every active subscriber on [channel].
  int publish(String channel, String event, Object? data) {
    final subs = _channels[channel];
    final payload =
        data is String ? data : (data == null ? '' : jsonEncode(data));
    final ev = QudsWebRealtimeEvent(
      channel: channel,
      event: event,
      data: payload,
      id: _nextId++,
    );
    if (subs == null || subs.isEmpty) return 0;
    var delivered = 0;
    for (final ctrl
        in List<StreamController<QudsWebRealtimeEvent>>.from(subs)) {
      if (!ctrl.isClosed) {
        ctrl.add(ev);
        delivered++;
      }
    }
    return delivered;
  }

  /// Subscribes to live events on [channel]. Cancel the subscription to clean up.
  Stream<QudsWebRealtimeEvent> subscribe(String channel) {
    late final StreamController<QudsWebRealtimeEvent> ctrl;
    ctrl = StreamController<QudsWebRealtimeEvent>(
      onCancel: () {
        final list = _channels[channel];
        list?.remove(ctrl);
        if (list != null && list.isEmpty) {
          _channels.remove(channel);
        }
      },
    );
    _channels.putIfAbsent(channel, () => []).add(ctrl);
    return ctrl.stream;
  }

  /// Number of active subscribers on [channel] (or across all channels when null).
  int subscriberCount([String? channel]) {
    if (channel != null) return _channels[channel]?.length ?? 0;
    var total = 0;
    for (final list in _channels.values) {
      total += list.length;
    }
    return total;
  }

  /// Closes all active channels cleanly during server shutdown.
  Future<void> closeAll() async {
    final all = <StreamController<QudsWebRealtimeEvent>>[];
    for (final list in _channels.values) {
      all.addAll(list);
    }
    _channels.clear();
    for (final ctrl in all) {
      if (!ctrl.isClosed) await ctrl.close();
    }
  }
}

/// Pure-Dart session store with TTL, flash messages, CSRF tokens, and optional
/// [QudsSharedStore] backing for cross-worker session sharing.
class QudsSessionStore {
  QudsSessionStore({
    Duration ttl = const Duration(minutes: 60),
    int maxSessions = 10000,
    QudsSharedStore? backingStore,
  })  : _ttl = ttl,
        _maxSessions = maxSessions,
        _backingStore = backingStore;

  Duration _ttl;
  int _maxSessions;
  QudsSharedStore? _backingStore;
  final Map<String, _SessionRecord> _sessions = {};
  final math.Random _rng = math.Random.secure();
  int _opsSincePurge = 0;

  Duration get ttl => _ttl;
  int get maxSessions => _maxSessions;
  int get length => _sessions.length;
  QudsSharedStore? get backingStore => _backingStore;

  /// Updates TTL, capacity limits, or shared backing store dynamically.
  void configure({
    Duration? ttl,
    int? maxSessions,
    QudsSharedStore? backingStore,
  }) {
    if (ttl != null) _ttl = ttl;
    if (maxSessions != null && maxSessions >= 0) _maxSessions = maxSessions;
    if (backingStore != null) _backingStore = backingStore;
    _enforceBounds();
  }

  QudsWebSessionData getOrCreate(String? existingId) {
    if (++_opsSincePurge >= 64) {
      _opsSincePurge = 0;
      _purgeExpired();
    }
    if (existingId != null && existingId.isNotEmpty) {
      if (_backingStore != null) {
        final raw = _backingStore!.get('__quds_sess:$existingId');
        if (raw is Map) {
          final loaded =
              _deserializeSession(existingId, raw.cast<String, Object?>());
          _sessions[existingId] = _SessionRecord(loaded);
          return loaded;
        }
      }
      if (_sessions.containsKey(existingId)) {
        final rec = _sessions.remove(existingId)!;
        if (DateTime.now().difference(rec.lastTouched) <= _ttl) {
          rec.lastTouched = DateTime.now();
          // Re-insert at tail to preserve LRU order.
          _sessions[existingId] = rec;
          return rec.data;
        }
      }
    }
    final id = _randomHex(32);
    final data = QudsWebSessionData(id: id, csrfToken: _randomHex(24));
    _sessions[id] = _SessionRecord(data);
    _enforceBounds();
    return data;
  }

  /// Writes [data] back to [backingStore] when cross-worker persistence is enabled.
  void persist(QudsWebSessionData data) {
    final store = _backingStore;
    if (store == null) return;
    store.set(
      '__quds_sess:${data.id}',
      {
        'id': data.id,
        'csrfToken': data.csrfToken,
        'values': data.values,
        'flash': data.flash,
      },
      ttl: _ttl,
      tags: const ['__quds_sessions'],
    );
  }

  void destroy(String id) {
    _sessions.remove(id);
    _backingStore?.delete('__quds_sess:$id');
  }

  static QudsWebSessionData _deserializeSession(
    String id,
    Map<String, Object?> raw,
  ) {
    final s = QudsWebSessionData(
      id: id,
      csrfToken: '${raw['csrfToken'] ?? ''}',
    )..isNew = false;
    final vals = raw['values'];
    if (vals is Map) {
      vals.forEach((k, v) => s.values['$k'] = v);
    }
    final fl = raw['flash'];
    if (fl is Map) {
      fl.forEach((k, v) => s.flash['$k'] = v);
    }
    return s;
  }

  /// Purges expired sessions and optionally trims active sessions under memory pressure.
  void trim({int? keepMax}) {
    _purgeExpired();
    final cap = keepMax ?? _maxSessions;
    if (cap <= 0) return;
    while (_sessions.length > cap) {
      _sessions.remove(_sessions.keys.first);
    }
  }

  void _enforceBounds() {
    if (_maxSessions <= 0 || _sessions.length <= _maxSessions) return;
    _purgeExpired();
    while (_sessions.length > _maxSessions) {
      _sessions.remove(_sessions.keys.first);
    }
  }

  void _purgeExpired() {
    final now = DateTime.now();
    _sessions.removeWhere((_, r) => now.difference(r.lastTouched) > _ttl);
  }

  String _randomHex(int length) {
    const hex = '0123456789abcdef';
    final buf = StringBuffer();
    for (var i = 0; i < length; i++) {
      buf.write(hex[_rng.nextInt(16)]);
    }
    return buf.toString();
  }
}

class _SessionRecord {
  _SessionRecord(this.data) : lastTouched = DateTime.now();
  final QudsWebSessionData data;
  DateTime lastTouched;
}

class QudsWebSessionData {
  QudsWebSessionData({
    required this.id,
    required this.csrfToken,
  });

  final String id;
  final String csrfToken;
  final Map<String, Object?> values = {};
  final Map<String, Object?> flash = {};
  bool isNew = true;
  bool dirty = false;
}

/// Snapshot metadata + content of a file served by [QudsWebFileSource].
class QudsWebFileEntry {
  const QudsWebFileEntry({
    required this.relativePath,
    required this.versionStamp,
    this.textContent,
    this.bytes,
  });

  final String relativePath;
  final String versionStamp;
  final String? textContent;
  final Uint8List? bytes;

  Uint8List get rawBytes =>
      bytes ?? Uint8List.fromList(utf8.encode(textContent ?? ''));

  String get text => textContent ?? utf8.decode(bytes ?? const []);
}

/// Abstract virtual filesystem backing [QudsWebEngine] (implemented in memory
/// for tests/Flutter and over `dart:io` `Directory` for `QudsHttpServer`).
abstract class QudsWebFileSource {
  bool exists(String relativePath);
  QudsWebFileEntry? readFile(String relativePath);
  List<String> listFiles({String prefix = ''});
}

/// In-memory [QudsWebFileSource] for unit tests, Flutter previews, and sandboxes.
class MemoryWebFileSource implements QudsWebFileSource {
  MemoryWebFileSource([Map<String, String> initialTextFiles = const {}]) {
    for (final e in initialTextFiles.entries) {
      writeText(e.key, e.value);
    }
  }

  final Map<String, QudsWebFileEntry> _files = {};
  int _rev = 0;

  static String _norm(String p) =>
      p.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');

  void writeText(String path, String content) {
    final norm = _norm(path);
    _rev++;
    _files[norm] = QudsWebFileEntry(
      relativePath: norm,
      versionStamp: 'mem:$_rev:${content.length}:${fnv1aHex(content)}',
      textContent: content,
    );
  }

  void writeBytes(String path, Uint8List bytes) {
    final norm = _norm(path);
    _rev++;
    _files[norm] = QudsWebFileEntry(
      relativePath: norm,
      versionStamp: 'mem:$_rev:${bytes.length}:${fnv1aBytesHex(bytes)}',
      bytes: bytes,
    );
  }

  void delete(String path) {
    _files.remove(_norm(path));
  }

  @override
  bool exists(String relativePath) => _files.containsKey(_norm(relativePath));

  @override
  QudsWebFileEntry? readFile(String relativePath) =>
      _files[_norm(relativePath)];

  @override
  List<String> listFiles({String prefix = ''}) {
    final normPrefix = _norm(prefix);
    final keys = _files.keys.where((k) {
      if (normPrefix.isEmpty) return true;
      return k == normPrefix || k.startsWith('$normPrefix/');
    }).toList()
      ..sort();
    return keys;
  }
}

/// Fast deterministic 64-bit-style hex hash (FNV-1a 32x2) for ETags, asset
/// versioning, and surgical cache stamps — zero external dependencies.
String fnv1aHex(String text) => fnv1aBytesHex(utf8.encode(text));

String fnv1aBytesHex(List<int> bytes) {
  var h1 = 0x811c9dc5;
  var h2 = 0x01000193;
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i] & 0xff;
    h1 ^= b;
    h1 = (h1 * 0x01000193) & 0xffffffff;
    h2 ^= (b + (i & 0xff)) & 0xff;
    h2 = (h2 * 0x85ebca6b) & 0xffffffff;
  }
  return '${h1.toRadixString(16).padLeft(8, '0')}'
      '${h2.toRadixString(16).padLeft(8, '0')}';
}

/// HTML entity escaper used by `{{ expr }}` and `web.escape(...)`.
String escapeHtml(Object? value) {
  final s = value?.toString() ?? '';
  if (s.isEmpty) return '';
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    switch (ch) {
      case '&':
        buf.write('&amp;');
      case '<':
        buf.write('&lt;');
      case '>':
        buf.write('&gt;');
      case '"':
        buf.write('&quot;');
      case "'":
        buf.write('&#39;');
      default:
        buf.write(ch);
    }
  }
  return buf.toString();
}
