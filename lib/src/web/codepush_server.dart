/// `qweb` **Quds CodePush** OTA Distribution Server, Atomic Disk Storage, and
/// HTTP Range-Resumable Transport.
///
/// Supports:
/// - Publishing Ed25519-signed `.qbc` releases with automatic compact Delta
///   Patch generation against prior releases on the same channel
/// - Deterministic staged rollout promotion (`0% -> 100%`)
/// - Instant server-side rollback & **Auto-Halt Rollout** on boot failure spikes
/// - HTTP `Range` byte-resumable downloads for interrupted mobile networks
/// - Atomic `write-temp + rename` client disk persistence ([QudsFileCodePushStorage])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../codepush/codepush_protocol.dart';
import '../crypto/ed25519.dart';
import '../interpreter/qbc_format.dart';

/// Disk-backed [QudsCodePushStorage] using POSIX/Windows atomic temp-file
/// replacement (`write .tmp -> rename`) so power loss or app kill mid-switch
/// can never leave half-written slot or state files.
class QudsFileCodePushStorage implements QudsCodePushStorage {
  QudsFileCodePushStorage(String rootDir) : _root = Directory(rootDir) {
    _root.createSync(recursive: true);
    Directory('${_root.path}/staging').createSync(recursive: true);
  }

  final Directory _root;

  File get _stateFile => File('${_root.path}/state.json');

  File _slotFile(String slot) {
    if (slot != 'a' && slot != 'b') {
      throw ArgumentError.value(slot, 'slot', 'Must be "a" or "b"');
    }
    return File('${_root.path}/slot_$slot.qbc');
  }

  File _stagingFile(String releaseId) {
    final safe = releaseId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return File('${_root.path}/staging/$safe.part');
  }

  @override
  Future<String?> readStateJson() async {
    if (!_stateFile.existsSync()) return null;
    return _stateFile.readAsString();
  }

  @override
  Future<void> writeStateJsonAtomic(String jsonText) async {
    final tmp = File('${_stateFile.path}.tmp.${secureRandomHex(4)}');
    await tmp.writeAsString(jsonText, flush: true);
    await tmp.rename(_stateFile.path);
  }

  @override
  Future<Uint8List?> readSlotBytes(String slot) async {
    final f = _slotFile(slot);
    if (!f.existsSync()) return null;
    return f.readAsBytes();
  }

  @override
  Future<void> writeSlotBytesAtomic(String slot, Uint8List bytes) async {
    final target = _slotFile(slot);
    final tmp = File('${target.path}.tmp.${secureRandomHex(4)}');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
  }

  @override
  Future<Uint8List?> readStagingBytes(String releaseId) async {
    final f = _stagingFile(releaseId);
    if (!f.existsSync()) return null;
    return f.readAsBytes();
  }

  @override
  Future<void> writeStagingBytes(String releaseId, Uint8List bytes) async {
    final f = _stagingFile(releaseId);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<void> clearStaging(String releaseId) async {
    final f = _stagingFile(releaseId);
    if (f.existsSync()) {
      await f.delete();
    }
  }
}

/// HTTP [QudsCodePushTransport] talking to [QudsCodePushServer] with automatic
/// HTTP `Range` byte-resume support on interrupted downloads.
class QudsHttpCodePushTransport implements QudsCodePushTransport {
  QudsHttpCodePushTransport({
    required this.baseUri,
    HttpClient? httpClient,
  }) : _client = httpClient ?? HttpClient();

  final Uri baseUri;
  final HttpClient _client;

  void close() => _client.close(force: true);

  @override
  Future<QudsCodePushCheckResponse> checkUpdate({
    required String appId,
    required String channel,
    required String nativeVersion,
    required int hostApiVersion,
    required String deviceId,
    String? currentReleaseId,
    Set<String> blacklistedReleases = const {},
  }) async {
    final qp = <String, String>{
      'app': appId,
      'channel': channel,
      'nativeVersion': nativeVersion,
      'hostApiVersion': '$hostApiVersion',
      'deviceId': deviceId,
      if (currentReleaseId != null) 'currentRelease': currentReleaseId,
      if (blacklistedReleases.isNotEmpty)
        'blacklist': blacklistedReleases.join(','),
    };
    final uri = baseUri.resolve('/api/codepush/check').replace(
          queryParameters: qp,
        );
    final req = await _client.getUrl(uri);
    final res = await req.close();
    final body = await utf8.decoder.bind(res).join();
    if (res.statusCode != 200) {
      throw HttpException('CodePush check failed (${res.statusCode}): $body');
    }
    return QudsCodePushCheckResponse.fromJson(
      Map<String, Object?>.from(jsonDecode(body) as Map),
    );
  }

  @override
  Future<Uint8List> downloadReleaseBytes({
    required String appId,
    required String releaseId,
    int rangeStartByte = 0,
  }) async {
    final uri = baseUri.resolve(
      '/api/codepush/download/${Uri.encodeComponent(appId)}/${Uri.encodeComponent(releaseId)}',
    );
    final req = await _client.getUrl(uri);
    if (rangeStartByte > 0) {
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$rangeStartByte-');
    }
    final res = await req.close();
    if (res.statusCode != 200 && res.statusCode != 206) {
      final err = await utf8.decoder.bind(res).join();
      throw HttpException('CodePush download failed (${res.statusCode}): $err');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in res) {
      builder.add(chunk);
    }
    return builder.toBytes();
  }

  @override
  Future<QudsCodePushDeltaPatch?> downloadDeltaPatch({
    required String appId,
    required String fromReleaseId,
    required String toReleaseId,
  }) async {
    final uri = baseUri.resolve(
      '/api/codepush/delta/${Uri.encodeComponent(appId)}/${Uri.encodeComponent(fromReleaseId)}/${Uri.encodeComponent(toReleaseId)}',
    );
    final req = await _client.getUrl(uri);
    final res = await req.close();
    if (res.statusCode == 404) {
      await res.drain<void>();
      return null;
    }
    final body = await utf8.decoder.bind(res).join();
    if (res.statusCode != 200) return null;
    return QudsCodePushDeltaPatch.fromJson(
      Map<String, Object?>.from(jsonDecode(body) as Map),
    );
  }

  @override
  Future<void> reportBootOutcome({
    required String appId,
    required String channel,
    required String releaseId,
    required String deviceId,
    required bool succeeded,
    String? errorMessage,
  }) async {
    final uri = baseUri.resolve('/api/codepush/telemetry');
    final req = await _client.postUrl(uri);
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({
      'appId': appId,
      'channel': channel,
      'releaseId': releaseId,
      'deviceId': deviceId,
      'succeeded': succeeded,
      if (errorMessage != null) 'errorMessage': errorMessage,
    }));
    final res = await req.close();
    await res.drain<void>();
  }
}

class _StoredRelease {
  _StoredRelease({
    required this.manifest,
    this.bootSuccesses = 0,
    this.bootFailures = 0,
  });

  QudsCodePushReleaseManifest manifest;
  int bootSuccesses;
  int bootFailures;

  Map<String, Object?> toJson() => {
        'manifest': manifest.toJson(),
        'bootSuccesses': bootSuccesses,
        'bootFailures': bootFailures,
      };

  static _StoredRelease fromJson(Map<String, Object?> json) => _StoredRelease(
        manifest: QudsCodePushReleaseManifest.fromJson(
          Map<String, Object?>.from(json['manifest']! as Map),
        ),
        bootSuccesses: (json['bootSuccesses'] as num?)?.toInt() ?? 0,
        bootFailures: (json['bootFailures'] as num?)?.toInt() ?? 0,
      );
}

/// Self-hosted **Quds CodePush** OTA server embeddable inside `qweb` or run
/// standalone via `quds push serve`.
class QudsCodePushServer {
  QudsCodePushServer({
    required this.dataDir,
    this.adminToken,
    this.trustedPublishPublicKey,
  }) {
    Directory('$dataDir/blobs').createSync(recursive: true);
    _loadIndex();
  }

  final String dataDir;

  /// Optional bearer token protecting admin endpoints (`releases`, `rollout`, `rollback`).
  final String? adminToken;

  /// Optional Ed25519 public key enforcing that only signed releases from this
  /// key may be published.
  final Uint8List? trustedPublishPublicKey;

  HttpServer? _server;

  // appId -> channel -> ordered list of releases (oldest -> newest)
  final Map<String, Map<String, List<_StoredRelease>>> _apps = {};

  Uri? get uri => _server == null
      ? null
      : Uri.parse('http://${_server!.address.host}:${_server!.port}');

  File get _indexFile => File('$dataDir/index.json');

  File _blobFile(String appId, String releaseId) {
    final safeApp = appId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final safeRel = releaseId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return File('$dataDir/blobs/${safeApp}__$safeRel.qbc');
  }

  void _loadIndex() {
    if (!_indexFile.existsSync()) return;
    try {
      final raw = jsonDecode(_indexFile.readAsStringSync());
      if (raw is! Map) return;
      for (final appEntry in raw.entries) {
        final channels = <String, List<_StoredRelease>>{};
        if (appEntry.value is Map) {
          for (final chEntry in (appEntry.value as Map).entries) {
            if (chEntry.value is List) {
              channels['${chEntry.key}'] = [
                for (final item in chEntry.value as List)
                  if (item is Map)
                    _StoredRelease.fromJson(Map<String, Object?>.from(item)),
              ];
            }
          }
        }
        _apps['${appEntry.key}'] = channels;
      }
    } catch (_) {}
  }

  void _saveIndex() {
    final encoded = <String, Object?>{
      for (final appEntry in _apps.entries)
        appEntry.key: {
          for (final chEntry in appEntry.value.entries)
            chEntry.key: [for (final r in chEntry.value) r.toJson()],
        },
    };
    final tmp = File('${_indexFile.path}.tmp.${secureRandomHex(4)}');
    tmp.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(encoded),
        flush: true);
    tmp.renameSync(_indexFile.path);
  }

  /// Publishes a release programmatically or via HTTP API.
  QudsCodePushReleaseManifest publishRelease({
    required QudsCodePushReleaseManifest manifest,
    required Uint8List qbcBytes,
  }) {
    final actualSha = qudsSha256Hex(qbcBytes);
    if (manifest.bundleSha256.isNotEmpty &&
        !constantTimeStringEqual(actualSha, manifest.bundleSha256)) {
      throw const QbcException(
        'QBC03',
        'Published .qbc SHA-256 does not match manifest.bundleSha256.',
      );
    }
    if (trustedPublishPublicKey != null) {
      if (!manifest.verifySignature(trustedPublishPublicKey!)) {
        throw const QbcException(
          'QBC04',
          'Published manifest signature failed trustedPublishPublicKey check.',
        );
      }
    }
    final info = QbcCodec.inspect(
      qbcBytes,
      trustedPublicKey: trustedPublishPublicKey,
    );
    if (!info.validEnvelope) {
      throw QbcException(
        'QBC05',
        'Published .qbc failed verification: ${info.errors.join("; ")}',
      );
    }

    final blob = _blobFile(manifest.appId, manifest.releaseId);
    blob.parent.createSync(recursive: true);
    blob.writeAsBytesSync(qbcBytes, flush: true);

    final list = _apps
        .putIfAbsent(manifest.appId, () => {})
        .putIfAbsent(manifest.channel, () => []);
    list.removeWhere((r) => r.manifest.releaseId == manifest.releaseId);
    list.add(_StoredRelease(manifest: manifest));
    _saveIndex();
    return manifest;
  }

  /// Starts listening on [host]:[port] (`port: 0` picks an ephemeral port).
  Future<Uri> start({String host = '127.0.0.1', int port = 8790}) async {
    _server = await HttpServer.bind(host, port);
    _server!.listen(_handleRequest);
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

  Future<void> _sendJson(HttpResponse res, int status, Object payload) async {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(payload));
    await res.close();
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final path = req.uri.path;
    try {
      if (req.method == 'GET' && path == '/api/codepush/check') {
        await _handleCheck(req);
      } else if (req.method == 'POST' && path == '/api/codepush/releases') {
        await _handlePublish(req);
      } else if (req.method == 'GET' &&
          path.startsWith('/api/codepush/download/')) {
        await _handleDownload(req);
      } else if (req.method == 'GET' &&
          path.startsWith('/api/codepush/delta/')) {
        await _handleDelta(req);
      } else if (req.method == 'POST' && path == '/api/codepush/rollout') {
        await _handleRollout(req);
      } else if (req.method == 'POST' && path == '/api/codepush/rollback') {
        await _handleRollback(req);
      } else if (req.method == 'POST' && path == '/api/codepush/telemetry') {
        await _handleTelemetry(req);
      } else if (req.method == 'GET' &&
          path.startsWith('/api/codepush/status/')) {
        await _handleStatus(req);
      } else {
        await _sendJson(req.response, 404, {'error': 'Not found'});
      }
    } catch (e) {
      await _sendJson(req.response, 400, {'error': '$e'});
    }
  }

  Future<void> _handlePublish(HttpRequest req) async {
    if (!_isAuthorized(req)) {
      await _sendJson(req.response, 401, {'error': 'Unauthorized'});
      return;
    }
    final raw = await utf8.decoder.bind(req).join();
    final map = Map<String, Object?>.from(jsonDecode(raw) as Map);
    final manifest = QudsCodePushReleaseManifest.fromJson(
      Map<String, Object?>.from(map['manifest']! as Map),
    );
    final qbcBytes = base64Decode('${map['qbcBase64'] ?? ''}');
    final saved = publishRelease(manifest: manifest, qbcBytes: qbcBytes);
    await _sendJson(req.response, 201, {
      'published': true,
      'manifest': saved.toJson(),
    });
  }

  Future<void> _handleCheck(HttpRequest req) async {
    final q = req.uri.queryParameters;
    final appId = q['app'] ?? '';
    final channel = q['channel'] ?? 'prod';
    final nativeVersion = q['nativeVersion'] ?? '0.0.0';
    final hostApiVersion = int.tryParse(q['hostApiVersion'] ?? '1') ?? 1;
    final deviceId = q['deviceId'] ?? 'anon';
    final currentRelease = q['currentRelease'];
    final blacklist =
        (q['blacklist'] ?? '').split(',').where((s) => s.isNotEmpty).toSet();

    final releases = _apps[appId]?[channel];
    if (releases == null || releases.isEmpty) {
      await _sendJson(
        req.response,
        200,
        const QudsCodePushCheckResponse(
          updateAvailable: false,
          reason: 'No releases published for app/channel.',
        ).toJson(),
      );
      return;
    }

    // Walk newest -> oldest to find the latest healthy, compatible, eligible release!
    _StoredRelease? chosen;
    for (var i = releases.length - 1; i >= 0; i--) {
      final candidate = releases[i];
      final m = candidate.manifest;
      if (m.isRolledBack || m.isHalted) continue;
      if (blacklist.contains(m.releaseId)) continue;
      if (!QudsCodePushVersion.isCompatible(
          nativeVersion, m.minNativeVersion)) {
        continue;
      }
      if (m.hostApiVersion > hostApiVersion) continue;
      if (!QudsCodePushRollout.isEligible(
          deviceId, m.releaseId, m.rolloutPercent)) {
        continue;
      }
      chosen = candidate;
      break;
    }

    if (chosen == null) {
      await _sendJson(
        req.response,
        200,
        const QudsCodePushCheckResponse(
          updateAvailable: false,
          reason: 'No eligible release available.',
        ).toJson(),
      );
      return;
    }

    final m = chosen.manifest;
    if (m.releaseId == currentRelease) {
      await _sendJson(
        req.response,
        200,
        const QudsCodePushCheckResponse(
          updateAvailable: false,
          reason: 'Already on latest eligible release.',
        ).toJson(),
      );
      return;
    }

    String? deltaPath;
    if (currentRelease != null &&
        _blobFile(appId, currentRelease).existsSync() &&
        _blobFile(appId, m.releaseId).existsSync()) {
      final fromBytes = _blobFile(appId, currentRelease).readAsBytesSync();
      final toBytes = _blobFile(appId, m.releaseId).readAsBytesSync();
      if (QbcCodec.peekKind(fromBytes) == QbcPayloadKind.workspaceBundle &&
          QbcCodec.peekKind(toBytes) == QbcPayloadKind.workspaceBundle) {
        deltaPath = '/api/codepush/delta/$appId/$currentRelease/${m.releaseId}';
      }
    }

    await _sendJson(
      req.response,
      200,
      QudsCodePushCheckResponse(
        updateAvailable: true,
        manifest: m,
        downloadPath: '/api/codepush/download/$appId/${m.releaseId}',
        deltaPath: deltaPath,
      ).toJson(),
    );
  }

  Future<void> _handleDownload(HttpRequest req) async {
    final parts = req.uri.pathSegments;
    // ['api', 'codepush', 'download', appId, releaseId]
    if (parts.length < 5) {
      await _sendJson(req.response, 400, {'error': 'Invalid download path'});
      return;
    }
    final appId = parts[3];
    final releaseId = parts[4];
    final blob = _blobFile(appId, releaseId);
    if (!blob.existsSync()) {
      await _sendJson(req.response, 404, {'error': 'Release blob not found'});
      return;
    }
    final bytes = await blob.readAsBytes();
    final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
    req.response.headers.set('Accept-Ranges', 'bytes');
    req.response.headers.contentType = ContentType.binary;

    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final spec = rangeHeader.substring(6).split('-');
      final start = int.tryParse(spec[0]) ?? 0;
      final end = (spec.length > 1 && spec[1].isNotEmpty)
          ? (int.tryParse(spec[1]) ?? (bytes.length - 1))
          : (bytes.length - 1);
      if (start < 0 || start >= bytes.length || end < start) {
        req.response.statusCode = 416;
        await req.response.close();
        return;
      }
      final clampedEnd = end >= bytes.length ? bytes.length - 1 : end;
      final slice = Uint8List.sublistView(bytes, start, clampedEnd + 1);
      req.response.statusCode = 206;
      req.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$clampedEnd/${bytes.length}',
      );
      req.response.contentLength = slice.length;
      req.response.add(slice);
      await req.response.close();
      return;
    }

    req.response.statusCode = 200;
    req.response.contentLength = bytes.length;
    req.response.add(bytes);
    await req.response.close();
  }

  Future<void> _handleDelta(HttpRequest req) async {
    final parts = req.uri.pathSegments;
    // ['api', 'codepush', 'delta', appId, fromId, toId]
    if (parts.length < 6) {
      await _sendJson(req.response, 400, {'error': 'Invalid delta path'});
      return;
    }
    final appId = parts[3];
    final fromId = parts[4];
    final toId = parts[5];
    final fromFile = _blobFile(appId, fromId);
    final toFile = _blobFile(appId, toId);
    if (!fromFile.existsSync() || !toFile.existsSync()) {
      await _sendJson(req.response, 404, {'error': 'Delta source not found'});
      return;
    }
    final fromBundle = QbcCodec.decodeBundle(
      await fromFile.readAsBytes(),
      verifyEmbeddedBytecode: false,
    ).bundle;
    final toBundle = QbcCodec.decodeBundle(
      await toFile.readAsBytes(),
      verifyEmbeddedBytecode: false,
    ).bundle;
    final patch = QudsCodePushDeltaPatch.compute(
      fromReleaseId: fromId,
      toReleaseId: toId,
      base: fromBundle,
      target: toBundle,
    );
    await _sendJson(req.response, 200, patch.toJson());
  }

  Future<void> _handleRollout(HttpRequest req) async {
    if (!_isAuthorized(req)) {
      await _sendJson(req.response, 401, {'error': 'Unauthorized'});
      return;
    }
    final map = Map<String, Object?>.from(
      jsonDecode(await utf8.decoder.bind(req).join()) as Map,
    );
    final appId = '${map['appId'] ?? ''}';
    final channel = '${map['channel'] ?? 'prod'}';
    final releaseId = '${map['releaseId'] ?? ''}';
    final percent =
        ((map['rolloutPercent'] as num?)?.toInt() ?? 100).clamp(0, 100);
    final list = _apps[appId]?[channel];
    final found = list?.where((r) => r.manifest.releaseId == releaseId);
    if (found == null || found.isEmpty) {
      await _sendJson(req.response, 404, {'error': 'Release not found'});
      return;
    }
    found.first.manifest =
        found.first.manifest.copyWith(rolloutPercent: percent, isHalted: false);
    _saveIndex();
    await _sendJson(req.response, 200, {
      'updated': true,
      'manifest': found.first.manifest.toJson(),
    });
  }

  Future<void> _handleRollback(HttpRequest req) async {
    if (!_isAuthorized(req)) {
      await _sendJson(req.response, 401, {'error': 'Unauthorized'});
      return;
    }
    final map = Map<String, Object?>.from(
      jsonDecode(await utf8.decoder.bind(req).join()) as Map,
    );
    final appId = '${map['appId'] ?? ''}';
    final channel = '${map['channel'] ?? 'prod'}';
    final releaseId = map['releaseId'] as String?;
    final list = _apps[appId]?[channel];
    if (list == null || list.isEmpty) {
      await _sendJson(req.response, 404, {'error': 'No releases to rollback'});
      return;
    }
    _StoredRelease? target;
    if (releaseId != null && releaseId.isNotEmpty) {
      for (final r in list) {
        if (r.manifest.releaseId == releaseId) target = r;
      }
    } else {
      for (var i = list.length - 1; i >= 0; i--) {
        if (!list[i].manifest.isRolledBack) {
          target = list[i];
          break;
        }
      }
    }
    if (target == null) {
      await _sendJson(req.response, 404, {'error': 'Active release not found'});
      return;
    }
    target.manifest = target.manifest.copyWith(isRolledBack: true);
    _saveIndex();
    await _sendJson(req.response, 200, {
      'rolledBack': true,
      'releaseId': target.manifest.releaseId,
    });
  }

  Future<void> _handleTelemetry(HttpRequest req) async {
    final map = Map<String, Object?>.from(
      jsonDecode(await utf8.decoder.bind(req).join()) as Map,
    );
    final appId = '${map['appId'] ?? ''}';
    final channel = '${map['channel'] ?? 'prod'}';
    final releaseId = '${map['releaseId'] ?? ''}';
    final succeeded = map['succeeded'] == true;
    final list = _apps[appId]?[channel];
    var autoHalted = false;
    if (list != null) {
      for (final r in list) {
        if (r.manifest.releaseId == releaseId) {
          if (succeeded) {
            r.bootSuccesses++;
          } else {
            r.bootFailures++;
            if (r.manifest.autoHaltThreshold > 0 &&
                r.bootFailures >= r.manifest.autoHaltThreshold &&
                !r.manifest.isHalted) {
              r.manifest = r.manifest.copyWith(isHalted: true);
              autoHalted = true;
            }
          }
          _saveIndex();
          break;
        }
      }
    }
    await _sendJson(req.response, 200, {
      'recorded': true,
      'autoHalted': autoHalted,
    });
  }

  Future<void> _handleStatus(HttpRequest req) async {
    final parts = req.uri.pathSegments;
    final appId = parts.length >= 4 ? parts[3] : '';
    final channels = _apps[appId] ?? const {};
    await _sendJson(req.response, 200, {
      'appId': appId,
      'channels': {
        for (final entry in channels.entries)
          entry.key: [for (final r in entry.value) r.toJson()],
      },
    });
  }
}
