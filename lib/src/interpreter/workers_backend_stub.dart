/// Web-safe fallback backend for `quds:workers` when `dart:isolate` is unavailable.
library;

import 'dart:async';

import 'policy.dart';
import 'session.dart';
import 'typed_buffers.dart';

/// Handle to a running background worker task that can be cancelled.
class QudsWorkerTaskHandle {
  QudsWorkerTaskHandle(this.future, this._onCancel);

  final Future<Map<String, Object?>> future;
  final void Function() _onCancel;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel();
  }
}

/// Spawns a Quds worker task (cooperative fallback on Web).
QudsWorkerTaskHandle spawnQudsWorkerTask({
  required String source,
  required Map<String, Object?> inputs,
  int? maxSteps,
  Duration? timeout,
  int? maxHeapBytes,
}) {
  var cancelled = false;
  final future = () async {
    final sw = Stopwatch()..start();
    final session = QudsSession(
      policy: QudsExecutionPolicy.standard(
        maxSteps: maxSteps ?? 500000,
        timeout: timeout ?? const Duration(seconds: 10),
        maxHeapBytes: maxHeapBytes,
      ),
    );
    try {
      for (final e in inputs.entries) {
        session.setVariable(e.key, e.value);
      }
      if (cancelled) {
        return <String, Object?>{'ok': false, 'cancelled': true};
      }
      final res = await session.run(source, file: '<worker>');
      sw.stop();
      return <String, Object?>{
        'ok': res.succeeded,
        'value': res.value,
        'printed': res.printedLines,
        'steps': res.stepsExecuted,
        'elapsedMs': sw.elapsedMicroseconds / 1000.0,
        'isolated': false,
        if (res.error != null) 'error': '${res.error}',
      };
    } finally {
      session.dispose();
    }
  }();
  return QudsWorkerTaskHandle(future, () => cancelled = true);
}

/// Helper to materialize a returned value (identity on web fallback).
Object? decodeWorkerReturnValue(Object? raw) => raw;

/// Helper to pack inputs (identity on web fallback).
Map<String, Object?> packWorkerInputs(Map<String, Object?> inputs) => inputs;

/// Helper to unpack typed buffer results (identity on web fallback).
Object? unpackWorkerResultValue(Object? raw) {
  if (raw is QudsTypedBuffer) return raw;
  return raw;
}
