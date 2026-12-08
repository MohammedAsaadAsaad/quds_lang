/// Point 9: Fine-Grained Reactive Signals (`signal`, `computed`, `effect`, `batch`)
/// and Structural UI Tree Differ (`QudsUiTreeDiff`) for minimal UI patches.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:async';

import '../source.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'values.dart';

/// Internal observer interface notified when an upstream signal changes.
abstract interface class _SignalObserver {
  void markDirty();
}

/// Active dependency tracking stack for automatic `signal.get()` registration.
class QudsSignalGraph {
  final List<Set<QudsSignal>> _trackingStack = [];
  int _batchDepth = 0;
  final Set<QudsEffect> _pendingEffects = {};

  /// Registers [signal] as a dependency of the currently evaluating computed/effect.
  void trackRead(QudsSignal signal) {
    if (_trackingStack.isNotEmpty) {
      _trackingStack.last.add(signal);
    }
  }

  /// Runs [fn] while collecting every [QudsSignal] read during its execution.
  FutureOr<(T, Set<QudsSignal>)> trackSyncOrAsync<T>(
    FutureOr<T> Function() fn,
  ) {
    final deps = <QudsSignal>{};
    _trackingStack.add(deps);
    try {
      final res = fn();
      if (res is Future<T>) {
        return res.whenComplete(() {
          if (_trackingStack.isNotEmpty &&
              identical(_trackingStack.last, deps)) {
            _trackingStack.removeLast();
          } else {
            _trackingStack.remove(deps);
          }
        }).then((v) => (v, deps));
      }
      _trackingStack.removeLast();
      return (res, deps);
    } catch (_) {
      _trackingStack.remove(deps);
      rethrow;
    }
  }

  void scheduleEffect(QudsEffect effect) {
    if (effect.disposed) return;
    if (_batchDepth > 0) {
      _pendingEffects.add(effect);
    } else {
      effect.runNow();
    }
  }

  /// Batches multiple signal writes so downstream effects run only once at the end.
  Future<Object?> batch(FutureOr<Object?> Function() fn) async {
    _batchDepth++;
    try {
      return await fn();
    } finally {
      _batchDepth--;
      if (_batchDepth == 0 && _pendingEffects.isNotEmpty) {
        final toRun = _pendingEffects.toList(growable: false);
        _pendingEffects.clear();
        for (final eff in toRun) {
          if (!eff.disposed) {
            await eff.runNow();
          }
        }
      }
    }
  }
}

/// Fine-grained reactive state atom.
class QudsSignal implements QudsMemberObject {
  QudsSignal(this._graph, this._value);

  final QudsSignalGraph _graph;
  Object? _value;
  int _version = 0;
  final Set<_SignalObserver> _observers = {};

  @override
  String get qudsTypeName => 'Signal';

  int get version => _version;
  int get subscriberCount => _observers.length;

  Object? get() {
    _graph.trackRead(this);
    return _value;
  }

  Object? peek() => _value;

  void addObserver(_SignalObserver obs) => _observers.add(obs);
  void removeObserver(_SignalObserver obs) => _observers.remove(obs);

  void set(Object? next) {
    if (qudsEquals(_value, next)) return;
    _value = next;
    _version++;
    final snapshot = _observers.toList(growable: false);
    for (final obs in snapshot) {
      obs.markDirty();
    }
  }

  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'value' => get(),
      'version' => _version,
      'subscribers' => _observers.length,
      'get' => QudsNativeFunction('Signal.get', (pos, named, ctx) => get(),
          isSync: true),
      'peek' => QudsNativeFunction('Signal.peek', (pos, named, ctx) => peek(),
          isSync: true),
      'set' => QudsNativeFunction('Signal.set', (pos, named, ctx) {
          set(pos.isEmpty ? null : pos[0]);
          return _value;
        }, isSync: true),
      'update' => QudsNativeFunction('Signal.update', (pos, named, ctx) async {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                'Signal.update(fn) requires a callback.', ctx.span);
          }
          final next =
              await ctx.invokeCallable(pos[0], [peek()], const {}, ctx.span);
          set(next);
          return _value;
        }),
      _ => throw QudsRuntimeException(
          'Signal has no member `$name`.',
          span,
          suggestions: qudsSuggestSimilar(
            name,
            const [
              'value',
              'get',
              'set',
              'peek',
              'update',
              'version',
              'subscribers'
            ],
          ),
        ),
    };
  }

  @override
  String toString() => 'Signal(${qudsFormatValue(_value)})';
}

/// Lazy memoized derived signal whose dependencies are tracked automatically.
class QudsComputed implements _SignalObserver, QudsMemberObject {
  QudsComputed(this._graph, this._computeFn, this._invoke);

  final QudsSignalGraph _graph;
  final Object? _computeFn;
  final Future<Object?> Function(
    Object? callee,
    List<Object?> pos,
    Map<String, Object?> named,
    SourceSpan span,
  ) _invoke;

  bool _dirty = true;
  Object? _cached;
  int _computeCount = 0;
  Set<QudsSignal> _deps = {};
  final Set<_SignalObserver> _downstream = {};

  @override
  String get qudsTypeName => 'Computed';

  int get computeCount => _computeCount;
  bool get isDirty => _dirty;

  @override
  void markDirty() {
    if (_dirty) return;
    _dirty = true;
    for (final obs in _downstream.toList(growable: false)) {
      obs.markDirty();
    }
  }

  Future<Object?> get(SourceSpan span) async {
    // Also register our upstream signals if another computed/effect reads us!
    if (_dirty) {
      for (final d in _deps) {
        d.removeObserver(this);
      }
      final tracked = await _graph.trackSyncOrAsync<Object?>(
        () => _invoke(_computeFn, const [], const {}, span),
      );
      _cached = tracked.$1;
      _deps = tracked.$2;
      for (final d in _deps) {
        d.addObserver(this);
      }
      _dirty = false;
      _computeCount++;
    }
    for (final d in _deps) {
      _graph.trackRead(d);
    }
    return _cached;
  }

  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'computeCount' => _computeCount,
      'isDirty' => _dirty,
      'get' => QudsNativeFunction(
          'Computed.get',
          (pos, named, ctx) => get(ctx.span),
        ),
      'peek' => QudsNativeFunction(
          'Computed.peek',
          (pos, named, ctx) => _cached,
          isSync: true,
        ),
      _ => throw QudsRuntimeException(
          'Computed has no member `$name`.',
          span,
          suggestions: qudsSuggestSimilar(
            name,
            const ['get', 'peek', 'computeCount', 'isDirty'],
          ),
        ),
    };
  }

  @override
  String toString() => 'Computed(${qudsFormatValue(_cached)})';
}

/// Reactive side-effect automatically re-executed when tracked signals change.
class QudsEffect implements _SignalObserver, QudsMemberObject {
  QudsEffect(this._graph, this._fn, this._invoke, this._span);

  final QudsSignalGraph _graph;
  final Object? _fn;
  final Future<Object?> Function(
    Object? callee,
    List<Object?> pos,
    Map<String, Object?> named,
    SourceSpan span,
  ) _invoke;
  final SourceSpan _span;

  bool _disposed = false;
  int _runCount = 0;
  Set<QudsSignal> _deps = {};

  @override
  String get qudsTypeName => 'Effect';

  bool get disposed => _disposed;
  int get runCount => _runCount;

  @override
  void markDirty() {
    if (_disposed) return;
    _graph.scheduleEffect(this);
  }

  Future<void> runNow() async {
    if (_disposed) return;
    for (final d in _deps) {
      d.removeObserver(this);
    }
    final tracked = await _graph.trackSyncOrAsync<Object?>(
      () => _invoke(_fn, const [], const {}, _span),
    );
    _deps = tracked.$2;
    for (final d in _deps) {
      d.addObserver(this);
    }
    _runCount++;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final d in _deps) {
      d.removeObserver(this);
    }
    _deps.clear();
  }

  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'disposed' => _disposed,
      'runCount' => _runCount,
      'dispose' => QudsNativeFunction('Effect.dispose', (pos, named, ctx) {
          dispose();
          return true;
        }, isSync: true),
      _ => throw QudsRuntimeException(
          'Effect has no member `$name`.',
          span,
          suggestions: qudsSuggestSimilar(
            name,
            const ['dispose', 'disposed', 'runCount'],
          ),
        ),
    };
  }
}

/// Structural diffing & patching engine for declarative `quds:ui` node maps.
///
/// Computes minimal JSON-serializable patch ops (`replace`, `setProp`,
/// `removeProp`, `insertChild`, `removeChild`) instead of sending full trees.
abstract final class QudsUiTreeDiff {
  /// Computes a minimal list of patch operations transforming [oldNode] into [newNode].
  static List<Map<String, Object?>> diff(
    Object? oldNode,
    Object? newNode, {
    List<int> path = const [],
  }) {
    if (_deepEq(oldNode, newNode)) return const [];
    if (oldNode is! Map || newNode is! Map) {
      return [
        {'op': 'replace', 'path': path, 'node': newNode},
      ];
    }
    if (oldNode['type'] != newNode['type'] || oldNode['id'] != newNode['id']) {
      return [
        {'op': 'replace', 'path': path, 'node': newNode},
      ];
    }

    final ops = <Map<String, Object?>>[];
    final keys = <Object?>{...oldNode.keys, ...newNode.keys};
    for (final key in keys) {
      if (key == 'children') continue;
      if (!newNode.containsKey(key)) {
        ops.add({'op': 'removeProp', 'path': path, 'key': '$key'});
      } else if (!_deepEq(oldNode[key], newNode[key])) {
        ops.add({
          'op': 'setProp',
          'path': path,
          'key': '$key',
          'value': newNode[key],
        });
      }
    }

    final oldChildren = (oldNode['children'] as List?) ?? const [];
    final newChildren = (newNode['children'] as List?) ?? const [];
    final shared = oldChildren.length < newChildren.length
        ? oldChildren.length
        : newChildren.length;
    for (var i = 0; i < shared; i++) {
      ops.addAll(diff(oldChildren[i], newChildren[i], path: [...path, i]));
    }
    if (newChildren.length > oldChildren.length) {
      for (var i = oldChildren.length; i < newChildren.length; i++) {
        ops.add({
          'op': 'insertChild',
          'path': path,
          'index': i,
          'node': newChildren[i],
        });
      }
    } else if (oldChildren.length > newChildren.length) {
      for (var i = oldChildren.length - 1; i >= newChildren.length; i--) {
        ops.add({
          'op': 'removeChild',
          'path': path,
          'index': i,
        });
      }
    }
    return ops;
  }

  /// Applies [patches] produced by [diff] to a cloned copy of [root].
  static Object? apply(Object? root, List<Map<String, Object?>> patches) {
    var current = _deepClone(root);
    for (final p in patches) {
      final op = p['op'] as String;
      final path = ((p['path'] as List?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList();
      if (op == 'replace') {
        if (path.isEmpty) {
          current = _deepClone(p['node']);
        } else {
          final parent =
              _resolveNode(current, path.sublist(0, path.length - 1));
          if (parent is Map) {
            final children =
                (parent['children'] as List? ?? <Object?>[]).toList();
            children[path.last] = _deepClone(p['node']);
            parent['children'] = children;
          }
        }
      } else {
        final target = _resolveNode(current, path);
        if (target is! Map) continue;
        switch (op) {
          case 'setProp':
            target[p['key']] = _deepClone(p['value']);
          case 'removeProp':
            target.remove(p['key']);
          case 'insertChild':
            final children =
                (target['children'] as List? ?? <Object?>[]).toList();
            final idx = (p['index'] as num).toInt().clamp(0, children.length);
            children.insert(idx, _deepClone(p['node']));
            target['children'] = children;
          case 'removeChild':
            final children =
                (target['children'] as List? ?? <Object?>[]).toList();
            final idx = (p['index'] as num).toInt();
            if (idx >= 0 && idx < children.length) {
              children.removeAt(idx);
            }
            target['children'] = children;
        }
      }
    }
    return current;
  }

  static Object? _resolveNode(Object? root, List<int> path) {
    var cur = root;
    for (final idx in path) {
      if (cur is! Map) return null;
      final children = cur['children'];
      if (children is! List || idx < 0 || idx >= children.length) return null;
      cur = children[idx];
    }
    return cur;
  }

  static Object? _deepClone(Object? v) {
    if (v is Map) {
      return <Object?, Object?>{
        for (final e in v.entries) e.key: _deepClone(e.value),
      };
    }
    if (v is List) {
      return <Object?>[for (final e in v) _deepClone(e)];
    }
    return v;
  }

  static bool _deepEq(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final e in a.entries) {
        if (!b.containsKey(e.key) || !_deepEq(e.value, b[e.key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEq(a[i], b[i])) return false;
      }
      return true;
    }
    return qudsEquals(a, b);
  }
}

/// Builds the `quds:signals` module for fine-grained reactivity and UI diffing.
QudsHostModule buildQudsSignalsModule() {
  final graph = QudsSignalGraph();
  QudsSignal createSignal(List<Object?> pos) =>
      QudsSignal(graph, pos.isEmpty ? null : pos[0]);

  return QudsHostModule(
    uri: 'quds:signals',
    description:
        'Fine-grained reactive signals, lazy computed dependency graph, effects, batching, and minimal UI tree diff/patching.',
    exports: {
      'signal': QudsNativeFunction(
        'signals.signal',
        (pos, named, ctx) => createSignal(pos),
        isSync: true,
      ),
      'create': QudsNativeFunction(
        'signals.create',
        (pos, named, ctx) => createSignal(pos),
        isSync: true,
      ),
      'computed': QudsNativeFunction(
        'signals.computed',
        (pos, named, ctx) {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                'signals.computed(fn) requires a function.', ctx.span);
          }
          return QudsComputed(graph, pos[0], ctx.invokeCallable);
        },
        isSync: true,
      ),
      'effect': QudsNativeFunction(
        'signals.effect',
        (pos, named, ctx) async {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                'signals.effect(fn) requires a function.', ctx.span);
          }
          final eff = QudsEffect(graph, pos[0], ctx.invokeCallable, ctx.span);
          await eff.runNow();
          return eff;
        },
      ),
      'batch': QudsNativeFunction(
        'signals.batch',
        (pos, named, ctx) {
          if (pos.isEmpty) return null;
          return graph.batch(
              () => ctx.invokeCallable(pos[0], const [], const {}, ctx.span));
        },
      ),
      'diffTree': QudsNativeFunction(
        'signals.diffTree',
        (pos, named, ctx) {
          final oldTree = pos.isNotEmpty ? pos[0] : null;
          final newTree = pos.length > 1 ? pos[1] : null;
          return QudsUiTreeDiff.diff(oldTree, newTree);
        },
        isSync: true,
      ),
      'applyPatch': QudsNativeFunction(
        'signals.applyPatch',
        (pos, named, ctx) {
          final tree = pos.isNotEmpty ? pos[0] : null;
          final rawPatches = (pos.length > 1 && pos[1] is List)
              ? (pos[1] as List)
                  .whereType<Map>()
                  .map((m) => m.cast<String, Object?>())
                  .toList()
              : const <Map<String, Object?>>[];
          return QudsUiTreeDiff.apply(tree, rawPatches);
        },
        isSync: true,
      ),
    },
  );
}
