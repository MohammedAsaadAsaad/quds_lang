/// Point 10: True Multi-Core Concurrency via `quds:workers`
/// (`workers.run`, `workers.mapParallel`, `workers.cancelAll`, `workers.activeCount`).
///
/// Uses real Dart `Isolate`s + zero-copy `TransferableTypedData` for
/// [QudsTypedBuffer]s on Native/Mobile/Desktop and cooperative fallback on Web.
/// Every spawned worker is registered with [QudsWorkerPool] and automatically
/// killed when the owning [QudsSession] is disposed.
library;

import 'dart:async';

import 'exceptions.dart';
import 'host_bridge.dart';
import 'values.dart';
import 'workers_backend_stub.dart'
    if (dart.library.isolate) 'workers_backend_vm.dart';

/// Tracks active worker isolates owned by a [QudsSession] so all background
/// tasks are cancelled cleanly on `session.dispose()`.
class QudsWorkerPool {
  final Set<QudsWorkerTaskHandle> _active = {};
  int _completedCount = 0;

  int get activeCount => _active.length;
  int get completedCount => _completedCount;

  Future<Map<String, Object?>> runTask({
    required String source,
    Map<String, Object?> inputs = const {},
    int? maxSteps,
    Duration? timeout,
    int? maxHeapBytes,
  }) {
    final handle = spawnQudsWorkerTask(
      source: source,
      inputs: inputs,
      maxSteps: maxSteps,
      timeout: timeout,
      maxHeapBytes: maxHeapBytes,
    );
    _active.add(handle);
    return handle.future.whenComplete(() {
      _active.remove(handle);
      _completedCount++;
    });
  }

  /// Immediately terminates all running workers in this pool.
  void cancelAll() {
    for (final h in _active.toList(growable: false)) {
      h.cancel();
    }
    _active.clear();
  }
}

/// Builds the `quds:workers` [QudsHostModule] bound to [pool].
QudsHostModule buildQudsWorkersModule(QudsWorkerPool pool) {
  return QudsHostModule(
    uri: 'quds:workers',
    description:
        'Multi-core Dart Isolate worker pool with TransferableTypedData for Typed Buffers and automatic cancellation on session dispose.',
    exports: {
      'run': QudsNativeFunction('workers.run', (pos, named, ctx) async {
        if (pos.isEmpty || pos[0] is! String) {
          throw QudsRuntimeException(
            'workers.run(source, inputs: {...}) requires a Quds source String.',
            ctx.span,
          );
        }
        final source = pos[0] as String;
        final inputs = <String, Object?>{};
        final rawInputs = (pos.length > 1 && pos[1] is Map)
            ? pos[1] as Map
            : (named['inputs'] is Map ? named['inputs'] as Map : null);
        if (rawInputs != null) {
          for (final e in rawInputs.entries) {
            inputs['${e.key}'] = e.value;
          }
        }
        final maxSteps = (named['maxSteps'] as num?)?.toInt();
        final timeoutMs = (named['timeoutMs'] as num?)?.toInt();
        final maxHeapBytes = (named['maxHeapBytes'] as num?)?.toInt();
        return pool.runTask(
          source: source,
          inputs: inputs,
          maxSteps: maxSteps,
          timeout: timeoutMs != null ? Duration(milliseconds: timeoutMs) : null,
          maxHeapBytes: maxHeapBytes,
        );
      }),
      'mapParallel': QudsNativeFunction(
        'workers.mapParallel',
        (pos, named, ctx) async {
          if (pos.length < 2 || pos[0] is! List || pos[1] is! String) {
            throw QudsRuntimeException(
              'workers.mapParallel(items, workerSource) requires a List and a Quds source String.',
              ctx.span,
            );
          }
          final items = pos[0] as List;
          final source = pos[1] as String;
          final extra = <String, Object?>{};
          if (named['inputs'] is Map) {
            for (final e in (named['inputs'] as Map).entries) {
              extra['${e.key}'] = e.value;
            }
          }
          final futures = <Future<Map<String, Object?>>>[
            for (var i = 0; i < items.length; i++)
              pool.runTask(
                source: source,
                inputs: {...extra, 'item': items[i], 'index': i},
              ),
          ];
          final results = await Future.wait(futures);
          return [
            for (final r in results)
              if (r['ok'] == true)
                r['value']
              else
                throw QudsRuntimeException(
                  'Worker failed: ${r['error']}',
                  ctx.span,
                ),
          ];
        },
      ),
      'activeCount': QudsNativeFunction(
        'workers.activeCount',
        (pos, named, ctx) => pool.activeCount,
        isSync: true,
      ),
      'completedCount': QudsNativeFunction(
        'workers.completedCount',
        (pos, named, ctx) => pool.completedCount,
        isSync: true,
      ),
      'cancelAll': QudsNativeFunction(
        'workers.cancelAll',
        (pos, named, ctx) {
          pool.cancelAll();
          return true;
        },
        isSync: true,
      ),
    },
  );
}
