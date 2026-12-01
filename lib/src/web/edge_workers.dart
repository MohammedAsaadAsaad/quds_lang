/// **Quds Edge Workers** — Multi-Tenant Serverless Functions Runtime on `qweb`.
///
/// Hosts hundreds or thousands of isolated tenant functions inside a single
/// lightweight binary with:
/// - Sub-millisecond cold start via [QudsSharedCompileCache] & `.qbc` bytecode
/// - Strict per-worker resource quotas (`maxSteps`, `timeoutMs`, `maxCallDepth`,
///   `maxCollectionLength`, token-bucket `maxRequestsPerSecond`, `maxKvEntries`)
/// - Per-tenant isolated KV store (`kv.get/set/delete/incr/keys` with TTL) and
///   environment secrets (`env`)
/// - Zero-downtime atomic hot-swap deployment (`.quds` source or Ed25519-signed `.qbc`)
/// - Live per-worker telemetry (`p99` latency in µs, error/quota/rate-limit counts,
///   ring-buffered stdout logs)
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import '../interpreter/exceptions.dart';
import '../interpreter/module_loader.dart';
import '../interpreter/policy.dart';
import '../interpreter/qbc_format.dart';
import '../interpreter/session.dart';
import '../interpreter/values.dart';

/// Resource & security quota enforced per Edge Worker invocation.
class QudsWorkerQuota {
  const QudsWorkerQuota({
    this.maxSteps = 500000,
    this.timeoutMs = 100,
    this.maxCallDepth = 64,
    this.maxCollectionLength = 10000,
    this.maxStringLength = 500000,
    this.maxRequestsPerSecond = 200,
    this.maxKvEntries = 1000,
    this.allowedLibraries = const {
      'quds:math',
      'quds:json',
      'quds:text',
      'quds:collection',
      'dart:math',
    },
  });

  final int maxSteps;
  final int timeoutMs;
  final int maxCallDepth;
  final int maxCollectionLength;
  final int maxStringLength;
  final int maxRequestsPerSecond;
  final int maxKvEntries;
  final Set<String> allowedLibraries;

  QudsExecutionPolicy toExecutionPolicy() => QudsExecutionPolicy(
        maxSteps: maxSteps,
        timeout: Duration(milliseconds: timeoutMs),
        maxCallDepth: maxCallDepth,
        maxCollectionLength: maxCollectionLength,
        maxStringLength: maxStringLength,
        allowImports: true,
        allowedLibraries: allowedLibraries,
      );

  Map<String, Object?> toJson() => {
        'maxSteps': maxSteps,
        'timeoutMs': timeoutMs,
        'maxCallDepth': maxCallDepth,
        'maxCollectionLength': maxCollectionLength,
        'maxStringLength': maxStringLength,
        'maxRequestsPerSecond': maxRequestsPerSecond,
        'maxKvEntries': maxKvEntries,
        'allowedLibraries': allowedLibraries.toList()..sort(),
      };

  static QudsWorkerQuota fromJson(Map<String, Object?> json) {
    final rawLibs = json['allowedLibraries'];
    final libs = rawLibs is List
        ? {for (final x in rawLibs) '$x'}
        : const {
            'quds:math',
            'quds:json',
            'quds:text',
            'quds:collection',
            'dart:math',
          };
    return QudsWorkerQuota(
      maxSteps: (json['maxSteps'] as num?)?.toInt() ?? 500000,
      timeoutMs: (json['timeoutMs'] as num?)?.toInt() ?? 100,
      maxCallDepth: (json['maxCallDepth'] as num?)?.toInt() ?? 64,
      maxCollectionLength:
          (json['maxCollectionLength'] as num?)?.toInt() ?? 10000,
      maxStringLength: (json['maxStringLength'] as num?)?.toInt() ?? 500000,
      maxRequestsPerSecond:
          (json['maxRequestsPerSecond'] as num?)?.toInt() ?? 200,
      maxKvEntries: (json['maxKvEntries'] as num?)?.toInt() ?? 1000,
      allowedLibraries: libs,
    );
  }
}

/// Incoming HTTP-like request passed into a Quds Edge Worker's `handle(req)`.
class QudsWorkerRequest {
  const QudsWorkerRequest({
    required this.method,
    required this.path,
    this.query = const {},
    this.headers = const {},
    this.body = '',
    this.jsonBody,
  });

  final String method;
  final String path;
  final Map<String, String> query;
  final Map<String, String> headers;
  final String body;
  final Object? jsonBody;

  Map<Object?, Object?> toQudsMap() => <Object?, Object?>{
        'method': method,
        'path': path,
        'query': <Object?, Object?>{
          for (final e in query.entries) e.key: e.value,
        },
        'headers': <Object?, Object?>{
          for (final e in headers.entries) e.key: e.value,
        },
        'body': body,
        'json': jsonBody,
      };
}

/// Result returned from invoking an Edge Worker.
class QudsWorkerResponse {
  const QudsWorkerResponse({
    required this.statusCode,
    this.headers = const {},
    this.body = '',
    required this.durationMicros,
    required this.workerVersion,
    this.logs = const [],
    this.rateLimited = false,
    this.quotaExceeded = false,
    this.error,
  });

  final int statusCode;
  final Map<String, String> headers;
  final String body;
  final int durationMicros;
  final int workerVersion;
  final List<String> logs;
  final bool rateLimited;
  final bool quotaExceeded;
  final String? error;
}

/// Per-tenant isolated in-memory KV store with TTL & entry count cap.
class QudsWorkerKvNamespace {
  QudsWorkerKvNamespace({required this.tenantId, required this.maxEntries});

  final String tenantId;
  final int maxEntries;
  final Map<String, _KvRecord> _entries = {};

  void _evictExpired() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _entries.removeWhere(
        (_, rec) => rec.expiresAtMs != null && rec.expiresAtMs! <= now);
  }

  Object? get(String key) {
    final rec = _entries[key];
    if (rec == null) return null;
    if (rec.expiresAtMs != null &&
        rec.expiresAtMs! <= DateTime.now().millisecondsSinceEpoch) {
      _entries.remove(key);
      return null;
    }
    return rec.value;
  }

  void set(String key, Object? value, {int? ttlSeconds}) {
    _evictExpired();
    if (!_entries.containsKey(key) && _entries.length >= maxEntries) {
      throw StateError(
        'Tenant `$tenantId` KV quota exceeded ($maxEntries entries).',
      );
    }
    final exp = ttlSeconds != null && ttlSeconds > 0
        ? DateTime.now().millisecondsSinceEpoch + ttlSeconds * 1000
        : null;
    _entries[key] = _KvRecord(value, exp);
  }

  bool delete(String key) => _entries.remove(key) != null;

  int incr(String key, [int delta = 1]) {
    final cur = get(key);
    final next = (cur is int ? cur : (cur is num ? cur.toInt() : 0)) + delta;
    set(key, next);
    return next;
  }

  List<String> keys() {
    _evictExpired();
    return _entries.keys.toList()..sort();
  }

  QudsNamespace toQudsNamespace() => QudsNamespace('kv', {
        'get': QudsNativeFunction(
          'kv.get',
          (p, n, c) => get('${p[0]}'),
          isSync: true,
          usesContext: false,
        ),
        'set': QudsNativeFunction(
          'kv.set',
          (p, n, c) {
            final ttl = (n['ttlSec'] as num?)?.toInt() ??
                (p.length > 2 ? (p[2] as num?)?.toInt() : null);
            set('${p[0]}', p[1], ttlSeconds: ttl);
            return true;
          },
          isSync: true,
          usesContext: false,
        ),
        'delete': QudsNativeFunction(
          'kv.delete',
          (p, n, c) => delete('${p[0]}'),
          isSync: true,
          usesContext: false,
        ),
        'incr': QudsNativeFunction(
          'kv.incr',
          (p, n, c) =>
              incr('${p[0]}', p.length > 1 ? (p[1] as num).toInt() : 1),
          isSync: true,
          usesContext: false,
        ),
        'keys': QudsNativeFunction(
          'kv.keys',
          (p, n, c) => keys(),
          isSync: true,
          usesContext: false,
        ),
      });
}

class _KvRecord {
  const _KvRecord(this.value, this.expiresAtMs);
  final Object? value;
  final int? expiresAtMs;
}

class _TokenBucket {
  _TokenBucket(this.capacityPerSecond)
      : _tokens = capacityPerSecond.toDouble(),
        _lastRefillUs = DateTime.now().microsecondsSinceEpoch;

  final int capacityPerSecond;
  double _tokens;
  int _lastRefillUs;

  bool tryConsume() {
    if (capacityPerSecond <= 0) return true;
    final now = DateTime.now().microsecondsSinceEpoch;
    final elapsedSec = (now - _lastRefillUs) / 1000000.0;
    if (elapsedSec > 0) {
      _tokens = (_tokens + elapsedSec * capacityPerSecond)
          .clamp(0.0, capacityPerSecond.toDouble());
      _lastRefillUs = now;
    }
    if (_tokens >= 1.0) {
      _tokens -= 1.0;
      return true;
    }
    return false;
  }
}

/// Live metrics & log ring buffer for one deployed Edge Worker.
class QudsWorkerTelemetry {
  int totalRequests = 0;
  int okRequests = 0;
  int errorRequests = 0;
  int rateLimitedRequests = 0;
  int quotaViolationRequests = 0;
  int lastColdStartMicros = 0;
  final List<int> _recentLatenciesUs = [];
  final List<String> _recentLogs = [];

  void recordLatency(int us) {
    _recentLatenciesUs.add(us);
    if (_recentLatenciesUs.length > 256) {
      _recentLatenciesUs.removeAt(0);
    }
  }

  void appendLog(String line) {
    _recentLogs.add(line);
    if (_recentLogs.length > 50) {
      _recentLogs.removeAt(0);
    }
  }

  List<String> get recentLogs => List.unmodifiable(_recentLogs);

  double get avgLatencyUs {
    if (_recentLatenciesUs.isEmpty) return 0.0;
    var sum = 0;
    for (final v in _recentLatenciesUs) {
      sum += v;
    }
    return sum / _recentLatenciesUs.length;
  }

  int get p99LatencyUs {
    if (_recentLatenciesUs.isEmpty) return 0;
    final sorted = List<int>.from(_recentLatenciesUs)..sort();
    final idx = ((sorted.length - 1) * 0.99).ceil().clamp(0, sorted.length - 1);
    return sorted[idx];
  }

  Map<String, Object?> toJson() => {
        'totalRequests': totalRequests,
        'okRequests': okRequests,
        'errorRequests': errorRequests,
        'rateLimitedRequests': rateLimitedRequests,
        'quotaViolationRequests': quotaViolationRequests,
        'lastColdStartMicros': lastColdStartMicros,
        'avgLatencyUs': double.parse(avgLatencyUs.toStringAsFixed(1)),
        'p99LatencyUs': p99LatencyUs,
      };
}

class _ActiveWorkerRevision {
  _ActiveWorkerRevision({
    required this.name,
    required this.tenantId,
    required this.version,
    required this.entrySource,
    required this.files,
    required this.entryPoint,
    required this.env,
    required this.quota,
    required this.deployedAtIso,
  });

  final String name;
  final String tenantId;
  final int version;
  final String entrySource;
  final Map<String, String> files;
  final String entryPoint;
  final Map<String, String> env;
  final QudsWorkerQuota quota;
  final String deployedAtIso;
}

class _WorkerEntry {
  _WorkerEntry({
    required this.revision,
    required this.kv,
    required this.rateLimiter,
  });

  _ActiveWorkerRevision revision;
  final QudsWorkerKvNamespace kv;
  _TokenBucket rateLimiter;
  final QudsWorkerTelemetry telemetry = QudsWorkerTelemetry();
}

/// Pure-Dart multi-tenant serverless runtime executing isolated Quds Edge
/// Workers with shared bytecode compilation cache, tenant KV isolation,
/// strict resource quotas, and zero-downtime atomic hot-swap.
class QudsEdgeWorkerRuntime {
  QudsEdgeWorkerRuntime({
    this.trustedDeployPublicKey,
    this.requireSignedQbc = false,
  });

  final Uint8List? trustedDeployPublicKey;
  final bool requireSignedQbc;

  final QudsSharedCompileCache _compileCache = QudsSharedCompileCache();
  final Map<String, _WorkerEntry> _workers = {};

  /// Deploys or atomically hot-swaps a worker from `.quds` source code.
  Map<String, Object?> deploySource({
    required String name,
    required String source,
    String? tenantId,
    Map<String, String> extraFiles = const {},
    Map<String, String> env = const {},
    QudsWorkerQuota quota = const QudsWorkerQuota(),
  }) {
    if (requireSignedQbc) {
      throw const QbcException(
        'QBC04',
        'Runtime requires signed .qbc deployments; raw source rejected.',
      );
    }
    final files = <String, String>{
      ...extraFiles,
      'worker.quds': source,
    };
    return _installRevision(
      name: name,
      tenantId: tenantId ?? name,
      entryPoint: 'worker.quds',
      files: files,
      env: env,
      quota: quota,
    );
  }

  /// Verifies and deploys (or hot-swaps) a worker from a `.qbc` binary bundle.
  Map<String, Object?> deployQbc({
    required String name,
    required Uint8List qbcBytes,
    String? tenantId,
    Map<String, String> env = const {},
    QudsWorkerQuota quota = const QudsWorkerQuota(),
  }) {
    final decoded = QbcCodec.decodeBundle(
      qbcBytes,
      trustedPublicKey: trustedDeployPublicKey,
      requireSignature: requireSignedQbc || trustedDeployPublicKey != null,
      verifyEmbeddedBytecode: true,
    );
    final bundle = decoded.bundle;
    return _installRevision(
      name: name,
      tenantId: tenantId ?? name,
      entryPoint: bundle.entryPoint,
      files: bundle.files,
      env: env,
      quota: quota,
    );
  }

  Map<String, Object?> _installRevision({
    required String name,
    required String tenantId,
    required String entryPoint,
    required Map<String, String> files,
    required Map<String, String> env,
    required QudsWorkerQuota quota,
  }) {
    final entrySource = files[entryPoint];
    if (entrySource == null) {
      throw ArgumentError(
          'Entry point `$entryPoint` missing from worker files.');
    }
    final existing = _workers[name];
    final nextVersion = (existing?.revision.version ?? 0) + 1;
    final rev = _ActiveWorkerRevision(
      name: name,
      tenantId: tenantId,
      version: nextVersion,
      entrySource: entrySource,
      files: Map.unmodifiable(files),
      entryPoint: entryPoint,
      env: Map.unmodifiable(env),
      quota: quota,
      deployedAtIso: DateTime.now().toUtc().toIso8601String(),
    );

    // Atomic pointer swap preserves tenant KV and lets in-flight requests finish cleanly.
    if (existing != null) {
      existing.revision = rev;
      existing.rateLimiter = _TokenBucket(quota.maxRequestsPerSecond);
    } else {
      _workers[name] = _WorkerEntry(
        revision: rev,
        kv: QudsWorkerKvNamespace(
          tenantId: tenantId,
          maxEntries: quota.maxKvEntries,
        ),
        rateLimiter: _TokenBucket(quota.maxRequestsPerSecond),
      );
    }
    return {
      'name': name,
      'tenantId': tenantId,
      'version': nextVersion,
      'deployedAtIso': rev.deployedAtIso,
      'quota': quota.toJson(),
    };
  }

  /// Removes a deployed worker and its KV namespace.
  bool deleteWorker(String name) => _workers.remove(name) != null;

  /// Lists summary metadata + live telemetry for all deployed workers.
  List<Map<String, Object?>> listWorkers() => [
        for (final entry in _workers.values)
          {
            'name': entry.revision.name,
            'tenantId': entry.revision.tenantId,
            'version': entry.revision.version,
            'deployedAtIso': entry.revision.deployedAtIso,
            'quota': entry.revision.quota.toJson(),
            'telemetry': entry.telemetry.toJson(),
          },
      ];

  /// Returns recent stdout/error logs for [name], or `null` if unknown.
  List<String>? workerLogs(String name) => _workers[name]?.telemetry.recentLogs;

  /// Returns telemetry for [name], or `null` if unknown.
  QudsWorkerTelemetry? telemetryFor(String name) => _workers[name]?.telemetry;

  /// Invokes worker [name] with [request] inside an isolated sandboxed session.
  Future<QudsWorkerResponse> invoke(
    String name,
    QudsWorkerRequest request,
  ) async {
    final entry = _workers[name];
    if (entry == null) {
      return const QudsWorkerResponse(
        statusCode: 404,
        body: '{"error":"Worker not found"}',
        durationMicros: 0,
        workerVersion: 0,
        error: 'Worker not found',
      );
    }

    // Snapshot immutable revision reference for lock-free zero-downtime hot-swap!
    final rev = entry.revision;
    final tel = entry.telemetry;
    tel.totalRequests++;

    if (!entry.rateLimiter.tryConsume()) {
      tel.rateLimitedRequests++;
      return QudsWorkerResponse(
        statusCode: 429,
        headers: const {'content-type': 'application/json'},
        body: '{"error":"Rate limit exceeded for worker `${rev.name}`"}',
        durationMicros: 0,
        workerVersion: rev.version,
        rateLimited: true,
        error: 'Rate limit exceeded',
      );
    }

    final sw = Stopwatch()..start();
    final session = QudsSession(
      policy: rev.quota.toExecutionPolicy(),
      sharedCompileCache: _compileCache,
    );
    try {
      session.setVariable('kv', entry.kv.toQudsNamespace(), mutable: false);
      session.setVariable(
        'env',
        <Object?, Object?>{for (final e in rev.env.entries) e.key: e.value},
        mutable: false,
      );
      session.setVariable('req', request.toQudsMap(), mutable: false);

      final cacheKey =
          '__worker__/${rev.name}/v${rev.version}/${rev.entryPoint}';
      final loadRes = await session.run(rev.entrySource, file: cacheKey);
      if (!loadRes.succeeded) {
        return _handleWorkerFailure(
            rev, tel, sw, loadRes.error, loadRes.printedLines);
      }

      // If worker defines `handle(req)`, call it; otherwise use top-level value!
      QudsRunResult execRes = loadRes;
      if (session.workspace.containsKey('handle')) {
        execRes = await session.run('handle(req)', file: '$cacheKey#call');
        if (!execRes.succeeded) {
          return _handleWorkerFailure(
            rev,
            tel,
            sw,
            execRes.error,
            [...loadRes.printedLines, ...execRes.printedLines],
          );
        }
      }

      sw.stop();
      final elapsedUs = sw.elapsedMicroseconds;
      tel.okRequests++;
      tel.recordLatency(elapsedUs);
      if (tel.totalRequests == 1) {
        tel.lastColdStartMicros = elapsedUs;
      }
      final logs = <String>[...loadRes.printedLines, ...execRes.printedLines];
      for (final l in logs) {
        tel.appendLog('[v${rev.version}] $l');
      }

      return _formatWorkerResult(execRes.value, rev.version, elapsedUs, logs);
    } finally {
      await session.dispose();
    }
  }

  QudsWorkerResponse _handleWorkerFailure(
    _ActiveWorkerRevision rev,
    QudsWorkerTelemetry tel,
    Stopwatch sw,
    Object? err,
    List<String> logs,
  ) {
    sw.stop();
    final us = sw.elapsedMicroseconds;
    final isPolicy = err is QudsPolicyViolationException;
    if (isPolicy) {
      tel.quotaViolationRequests++;
    } else {
      tel.errorRequests++;
    }
    tel.recordLatency(us);
    tel.appendLog('[v${rev.version} ERROR] $err');
    final status = isPolicy
        ? (err.kind == QudsPolicyViolationKind.timeout ? 504 : 429)
        : 500;
    return QudsWorkerResponse(
      statusCode: status,
      headers: const {'content-type': 'application/json'},
      body: jsonEncode({
        'error': '$err',
        'quotaExceeded': isPolicy,
      }),
      durationMicros: us,
      workerVersion: rev.version,
      logs: logs,
      quotaExceeded: isPolicy,
      error: '$err',
    );
  }

  QudsWorkerResponse _formatWorkerResult(
    Object? val,
    int version,
    int elapsedUs,
    List<String> logs,
  ) {
    if (val is Map && (val.containsKey('body') || val.containsKey('status'))) {
      final status = (val['status'] as num?)?.toInt() ?? 200;
      final hdrs = <String, String>{};
      final rawHdrs = val['headers'];
      if (rawHdrs is Map) {
        for (final e in rawHdrs.entries) {
          hdrs['${e.key}'.toLowerCase()] = '${e.value}';
        }
      }
      final rawBody = val['body'];
      String bodyStr;
      if (rawBody is String) {
        bodyStr = rawBody;
        hdrs.putIfAbsent('content-type', () => 'text/plain; charset=utf-8');
      } else {
        bodyStr = jsonEncode(rawBody);
        hdrs.putIfAbsent('content-type', () => 'application/json');
      }
      return QudsWorkerResponse(
        statusCode: status,
        headers: hdrs,
        body: bodyStr,
        durationMicros: elapsedUs,
        workerVersion: version,
        logs: logs,
      );
    }
    if (val is String) {
      return QudsWorkerResponse(
        statusCode: 200,
        headers: const {'content-type': 'text/plain; charset=utf-8'},
        body: val,
        durationMicros: elapsedUs,
        workerVersion: version,
        logs: logs,
      );
    }
    return QudsWorkerResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: jsonEncode(val),
      durationMicros: elapsedUs,
      workerVersion: version,
      logs: logs,
    );
  }
}

/// HTTP server hosting **Quds Edge Workers** control plane (`/api/workers/...`)
/// and live data plane (`/w/:workerName/*`).
class QudsEdgeWorkerServer {
  QudsEdgeWorkerServer({
    QudsEdgeWorkerRuntime? runtime,
    this.adminToken,
  }) : runtime = runtime ?? QudsEdgeWorkerRuntime();

  final QudsEdgeWorkerRuntime runtime;
  final String? adminToken;
  HttpServer? _server;

  Uri? get uri => _server == null
      ? null
      : Uri.parse('http://${_server!.address.host}:${_server!.port}');

  Future<Uri> start({String host = '127.0.0.1', int port = 8791}) async {
    _server = await HttpServer.bind(host, port);
    _server!.listen(_handleHttp);
    return uri!;
  }

  Future<void> close({bool force = false}) async {
    await _server?.close(force: force);
    _server = null;
  }

  bool _isAuthorized(HttpRequest req) {
    if (adminToken == null || adminToken!.isEmpty) return true;
    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    const prefix = 'Bearer ';
    if (!auth.startsWith(prefix)) return false;
    return constantTimeStringEqual(auth.substring(prefix.length), adminToken!);
  }

  Future<void> _sendJson(HttpResponse res, int code, Object payload) async {
    res.statusCode = code;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(payload));
    await res.close();
  }

  Future<void> _handleHttp(HttpRequest req) async {
    final path = req.uri.path;
    try {
      // Data plane: /w/<workerName>[/subpath]
      if (path.startsWith('/w/')) {
        final segs = req.uri.pathSegments;
        if (segs.length < 2) {
          await _sendJson(req.response, 404, {'error': 'Worker name missing'});
          return;
        }
        final workerName = segs[1];
        final subPath = segs.length > 2 ? '/${segs.skip(2).join("/")}' : '/';
        final bodyStr = await utf8.decoder.bind(req).join();
        Object? parsedJson;
        if (bodyStr.trim().startsWith('{') || bodyStr.trim().startsWith('[')) {
          try {
            parsedJson = jsonDecode(bodyStr);
          } catch (_) {}
        }
        final hdrs = <String, String>{};
        req.headers.forEach((k, v) => hdrs[k.toLowerCase()] = v.join(', '));
        final wRes = await runtime.invoke(
          workerName,
          QudsWorkerRequest(
            method: req.method,
            path: subPath,
            query: req.uri.queryParameters,
            headers: hdrs,
            body: bodyStr,
            jsonBody: parsedJson,
          ),
        );
        req.response.statusCode = wRes.statusCode;
        wRes.headers.forEach((k, v) => req.response.headers.set(k, v));
        req.response.headers
            .set('x-quds-worker-version', '${wRes.workerVersion}');
        req.response.headers
            .set('x-quds-worker-time-us', '${wRes.durationMicros}');
        req.response.write(wRes.body);
        await req.response.close();
        return;
      }

      // Control plane: /api/workers...
      if (path == '/api/workers/deploy' && req.method == 'POST') {
        if (!_isAuthorized(req)) {
          await _sendJson(req.response, 401, {'error': 'Unauthorized'});
          return;
        }
        final map = Map<String, Object?>.from(
          jsonDecode(await utf8.decoder.bind(req).join()) as Map,
        );
        final name = '${map['name'] ?? ''}';
        final tenantId = map['tenantId'] as String?;
        final envMap = map['env'] is Map
            ? {
                for (final e in (map['env']! as Map).entries)
                  '${e.key}': '${e.value}'
              }
            : const <String, String>{};
        final quota = map['quota'] is Map
            ? QudsWorkerQuota.fromJson(
                Map<String, Object?>.from(map['quota']! as Map))
            : const QudsWorkerQuota();
        Map<String, Object?> deployed;
        if (map['qbcBase64'] is String &&
            (map['qbcBase64']! as String).isNotEmpty) {
          deployed = runtime.deployQbc(
            name: name,
            qbcBytes: base64Decode(map['qbcBase64']! as String),
            tenantId: tenantId,
            env: envMap,
            quota: quota,
          );
        } else {
          deployed = runtime.deploySource(
            name: name,
            source: '${map['source'] ?? ''}',
            tenantId: tenantId,
            env: envMap,
            quota: quota,
          );
        }
        await _sendJson(req.response, 201, deployed);
        return;
      }

      if (path == '/api/workers' && req.method == 'GET') {
        await _sendJson(req.response, 200, {'workers': runtime.listWorkers()});
        return;
      }

      if (path.startsWith('/api/workers/') &&
          path.endsWith('/logs') &&
          req.method == 'GET') {
        final segs = req.uri.pathSegments;
        final name = segs.length >= 3 ? segs[2] : '';
        final logs = runtime.workerLogs(name);
        if (logs == null) {
          await _sendJson(req.response, 404, {'error': 'Worker not found'});
          return;
        }
        await _sendJson(req.response, 200, {
          'name': name,
          'logs': logs,
          'telemetry': runtime.telemetryFor(name)?.toJson(),
        });
        return;
      }

      if (path.startsWith('/api/workers/') && req.method == 'DELETE') {
        if (!_isAuthorized(req)) {
          await _sendJson(req.response, 401, {'error': 'Unauthorized'});
          return;
        }
        final segs = req.uri.pathSegments;
        final name = segs.length >= 3 ? segs[2] : '';
        final removed = runtime.deleteWorker(name);
        await _sendJson(
          req.response,
          removed ? 200 : 404,
          {'deleted': removed, 'name': name},
        );
        return;
      }

      await _sendJson(req.response, 404, {'error': 'Not found'});
    } catch (e) {
      await _sendJson(req.response, 400, {'error': '$e'});
    }
  }
}
