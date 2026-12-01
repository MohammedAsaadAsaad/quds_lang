/// Pure-Dart structured JSON request logging, correlation IDs (`X-Request-Id`),
/// and `Server-Timing` phase instrumentation for Quds Web.
library;

import 'dart:convert';
import 'dart:math' as math;

/// Captures timing phases and structured JSON telemetry for one HTTP request.
class QudsRequestTrace {
  QudsRequestTrace({
    required this.requestId,
    required this.method,
    required this.path,
    required this.remoteAddress,
  }) : startedAt = DateTime.now().toUtc() {
    _totalWatch.start();
  }

  final String requestId;
  final String method;
  final String path;
  final String remoteAddress;
  final DateTime startedAt;
  final Stopwatch _totalWatch = Stopwatch();
  final Map<String, double> phaseDurationsMs = {};

  int statusCode = 200;
  String? locale;
  String? routePattern;
  bool cacheHit = false;

  void recordPhase(String name, double durationMs) {
    phaseDurationsMs[name] = durationMs;
  }

  double finish(int status) {
    statusCode = status;
    _totalWatch.stop();
    final total = _totalWatch.elapsedMicroseconds / 1000.0;
    phaseDurationsMs['total'] = total;
    return total;
  }

  /// Formats an RFC `Server-Timing` HTTP response header value.
  String toServerTimingHeader() {
    final parts = <String>[];
    phaseDurationsMs.forEach((name, ms) {
      final safeName = name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      parts.add('$safeName;dur=${ms.toStringAsFixed(2)}');
    });
    return parts.join(', ');
  }

  Map<String, Object?> toJson() => {
        'ts': startedAt.toIso8601String(),
        'requestId': requestId,
        'method': method,
        'path': path,
        'status': statusCode,
        'remoteAddress': remoteAddress,
        'durationMs': double.parse(
          (phaseDurationsMs['total'] ??
                  (_totalWatch.elapsedMicroseconds / 1000.0))
              .toStringAsFixed(3),
        ),
        'phasesMs': {
          for (final e in phaseDurationsMs.entries)
            e.key: double.parse(e.value.toStringAsFixed(3)),
        },
        if (locale != null) 'locale': locale,
        if (routePattern != null) 'route': routePattern,
        'cacheHit': cacheHit,
      };

  String toJsonLine() => jsonEncode(toJson());
}

/// Generates correlation IDs and emits structured JSON log records per request.
class QudsRequestTracer {
  QudsRequestTracer({this.onLog});

  final void Function(QudsRequestTrace trace)? onLog;
  final math.Random _rng = math.Random.secure();
  final List<Map<String, Object?>> _recentLogs = [];

  static const int _maxRecent = 200;

  String resolveOrGenerateId(String? incomingHeader) {
    if (incomingHeader != null) {
      final clean = incomingHeader.trim();
      if (clean.isNotEmpty &&
          clean.length <= 128 &&
          RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(clean)) {
        return clean;
      }
    }
    const hex = '0123456789abcdef';
    final buf = StringBuffer('req_');
    for (var i = 0; i < 16; i++) {
      buf.write(hex[_rng.nextInt(16)]);
    }
    return buf.toString();
  }

  void complete(QudsRequestTrace trace, int statusCode) {
    trace.finish(statusCode);
    _recentLogs.add(trace.toJson());
    if (_recentLogs.length > _maxRecent) {
      _recentLogs.removeAt(0);
    }
    onLog?.call(trace);
  }

  List<Map<String, Object?>> recentLogs({int limit = 50}) {
    if (_recentLogs.isEmpty) return const [];
    final start = _recentLogs.length > limit ? _recentLogs.length - limit : 0;
    return List<Map<String, Object?>>.unmodifiable(_recentLogs.sublist(start));
  }
}
