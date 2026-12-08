/// Native multi-core Dart `Isolate` backend for `quds:workers` with
/// zero-copy `TransferableTypedData` support for [QudsTypedBuffer]s and
/// instant kill-on-cancel / auto-cancellation on session dispose.
library;

import 'dart:async';
import 'dart:isolate';

import 'policy.dart';
import 'session.dart';
import 'typed_buffers.dart';

/// Handle to a running native Dart `Isolate` worker task.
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

/// Packs [QudsTypedBuffer] inputs into zero-copy [TransferableTypedData] envelopes.
Map<String, Object?> packWorkerInputs(Map<String, Object?> inputs) {
  final packed = <String, Object?>{};
  for (final e in inputs.entries) {
    packed[e.key] = _packValue(e.value);
  }
  return packed;
}

Object? _packValue(Object? v) {
  if (v is QudsTypedBuffer) {
    return <String, Object?>{
      '__qwtb': v.kind.name,
      'len': v.length,
      'bytes': TransferableTypedData.fromList([v.asBytes]),
    };
  }
  if (v is List) {
    return [for (final item in v) _packValue(item)];
  }
  if (v is Map) {
    return {
      for (final e in v.entries) e.key: _packValue(e.value),
    };
  }
  return v;
}

Object? _unpackValue(Object? v) {
  if (v is Map && v.containsKey('__qwtb')) {
    final kindName = v['__qwtb'] as String;
    final len = (v['len'] as num).toInt();
    final ttd = v['bytes'] as TransferableTypedData;
    final buf = ttd.materialize();
    final kind = QudsTypedBufferKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => QudsTypedBufferKind.float64,
    );
    switch (kind) {
      case QudsTypedBufferKind.float32:
        return QudsTypedBuffer.fromTypedData(buf.asFloat32List(0, len));
      case QudsTypedBufferKind.float64:
        return QudsTypedBuffer.fromTypedData(buf.asFloat64List(0, len));
      case QudsTypedBufferKind.int32:
        return QudsTypedBuffer.fromTypedData(buf.asInt32List(0, len));
      case QudsTypedBufferKind.uint8:
        return QudsTypedBuffer.fromTypedData(buf.asUint8List(0, len));
    }
  }
  if (v is List) {
    return [for (final item in v) _unpackValue(item)];
  }
  if (v is Map) {
    return <Object?, Object?>{
      for (final e in v.entries) e.key: _unpackValue(e.value),
    };
  }
  return v;
}

/// Spawns a real background Dart `Isolate` executing [source] with packed inputs.
QudsWorkerTaskHandle spawnQudsWorkerTask({
  required String source,
  required Map<String, Object?> inputs,
  int? maxSteps,
  Duration? timeout,
  int? maxHeapBytes,
}) {
  final completer = Completer<Map<String, Object?>>();
  final receivePort = ReceivePort();
  Isolate? isolate;
  var killed = false;

  void cleanup() {
    receivePort.close();
  }

  receivePort.listen((msg) {
    if (!completer.isCompleted) {
      if (msg is Map) {
        final raw = msg.cast<String, Object?>();
        if (raw.containsKey('value')) {
          raw['value'] = _unpackValue(raw['value']);
        }
        completer.complete(raw);
      } else {
        completer.complete(
            {'ok': false, 'error': 'Unexpected worker message: $msg'});
      }
    }
    cleanup();
  });

  final payload = <String, Object?>{
    'reply': receivePort.sendPort,
    'source': source,
    'inputs': packWorkerInputs(inputs),
    'maxSteps': maxSteps ?? 500000,
    'timeoutMs': (timeout ?? const Duration(seconds: 10)).inMilliseconds,
    'maxHeapBytes': maxHeapBytes,
  };

  Isolate.spawn(_workerEntryPoint, payload).then((iso) {
    if (killed) {
      iso.kill(priority: Isolate.immediate);
      return;
    }
    isolate = iso;
  }).catchError((Object err) {
    if (!completer.isCompleted) {
      completer.complete({'ok': false, 'error': '$err', 'isolated': true});
    }
    cleanup();
  });

  return QudsWorkerTaskHandle(completer.future, () {
    killed = true;
    isolate?.kill(priority: Isolate.immediate);
    if (!completer.isCompleted) {
      completer.complete({'ok': false, 'cancelled': true, 'isolated': true});
    }
    cleanup();
  });
}

Future<void> _workerEntryPoint(Map<String, Object?> msg) async {
  final reply = msg['reply'] as SendPort;
  final source = msg['source'] as String;
  final rawInputs = (msg['inputs'] as Map).cast<String, Object?>();
  final maxSteps = msg['maxSteps'] as int?;
  final timeoutMs = (msg['timeoutMs'] as int?) ?? 10000;
  final maxHeapBytes = msg['maxHeapBytes'] as int?;

  final sw = Stopwatch()..start();
  final session = QudsSession(
    policy: QudsExecutionPolicy.standard(
      maxSteps: maxSteps,
      timeout: Duration(milliseconds: timeoutMs),
      maxHeapBytes: maxHeapBytes,
    ),
  );
  try {
    for (final e in rawInputs.entries) {
      session.setVariable(e.key, _unpackValue(e.value));
    }
    final res = await session.run(source, file: '<worker>');
    sw.stop();
    reply.send(<String, Object?>{
      'ok': res.succeeded,
      'value': _packValue(res.value),
      'printed': res.printedLines,
      'steps': res.stepsExecuted,
      'elapsedMs': sw.elapsedMicroseconds / 1000.0,
      'isolated': true,
      if (res.error != null) 'error': '${res.error}',
    });
  } catch (err) {
    sw.stop();
    reply.send(<String, Object?>{
      'ok': false,
      'error': '$err',
      'elapsedMs': sw.elapsedMicroseconds / 1000.0,
      'isolated': true,
    });
  } finally {
    session.dispose();
  }
}
