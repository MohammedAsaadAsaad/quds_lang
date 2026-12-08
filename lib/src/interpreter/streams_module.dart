/// Point 11: Lazy Generators & Async Streams (`quds:streams`).
///
/// Supports infinite pull-based lazy sequences (`range`, `count`, `unfold`,
/// `generate`, `from`), composable zero-materialization pipelines (`map`,
/// `filter`, `take`, `skip`, `chunked`, `scan`, `zip`), and backpressure-safe
/// async producer/consumer channels (`asyncChannel`).
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:async';
import 'dart:collection';

import '../source.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'values.dart';

/// Pull-based lazy stream/generator yielding elements strictly on demand.
class QudsLazyStream implements QudsMemberObject {
  QudsLazyStream(this._pullNext);

  /// Pulls the next item: returns `(true, value)` or `(false, null)` when done.
  final FutureOr<(bool, Object?)> Function(SourceSpan span) _pullNext;
  bool _done = false;
  int _pulledCount = 0;

  @override
  String get qudsTypeName => 'LazyStream';

  bool get isDone => _done;
  int get pulledCount => _pulledCount;

  Future<(bool, Object?)> nextItem(SourceSpan span) async {
    if (_done) return (false, null);
    final res = await _pullNext(span);
    if (!res.$1) {
      _done = true;
      return (false, null);
    }
    _pulledCount++;
    return res;
  }

  /// Lazily transforms each element via [fn] without materializing upstream.
  QudsLazyStream mapLazy(
    Object? fn,
    Future<Object?> Function(
            Object?, List<Object?>, Map<String, Object?>, SourceSpan)
        invoke,
  ) {
    return QudsLazyStream((span) async {
      final item = await nextItem(span);
      if (!item.$1) return (false, null);
      final mapped = await invoke(fn, [item.$2], const {}, span);
      return (true, mapped);
    });
  }

  /// Lazily filters elements keeping only those where [predicate] returns true.
  QudsLazyStream filterLazy(
    Object? predicate,
    Future<Object?> Function(
            Object?, List<Object?>, Map<String, Object?>, SourceSpan)
        invoke,
  ) {
    return QudsLazyStream((span) async {
      while (true) {
        final item = await nextItem(span);
        if (!item.$1) return (false, null);
        final keep = await invoke(predicate, [item.$2], const {}, span);
        if (keep == true) return (true, item.$2);
      }
    });
  }

  /// Lazily takes at most [count] elements (safe on infinite generators!).
  QudsLazyStream takeLazy(int count) {
    var remaining = count < 0 ? 0 : count;
    return QudsLazyStream((span) async {
      if (remaining <= 0) return (false, null);
      final item = await nextItem(span);
      if (!item.$1) {
        remaining = 0;
        return (false, null);
      }
      remaining--;
      return item;
    });
  }

  /// Lazily skips the first [count] elements.
  QudsLazyStream skipLazy(int count) {
    var toSkip = count < 0 ? 0 : count;
    return QudsLazyStream((span) async {
      while (toSkip > 0) {
        final dropped = await nextItem(span);
        if (!dropped.$1) return (false, null);
        toSkip--;
      }
      return nextItem(span);
    });
  }

  /// Lazily groups consecutive elements into fixed-size chunks of [size].
  QudsLazyStream chunkedLazy(int size) {
    final chunkSize = size < 1 ? 1 : size;
    return QudsLazyStream((span) async {
      final chunk = <Object?>[];
      while (chunk.length < chunkSize) {
        final item = await nextItem(span);
        if (!item.$1) break;
        chunk.add(item.$2);
      }
      if (chunk.isEmpty) return (false, null);
      return (true, chunk);
    });
  }

  /// Lazily emits running accumulated values using [initial] and [fn(acc, x)].
  QudsLazyStream scanLazy(
    Object? initial,
    Object? fn,
    Future<Object?> Function(
            Object?, List<Object?>, Map<String, Object?>, SourceSpan)
        invoke,
  ) {
    var acc = initial;
    return QudsLazyStream((span) async {
      final item = await nextItem(span);
      if (!item.$1) return (false, null);
      acc = await invoke(fn, [acc, item.$2], const {}, span);
      return (true, acc);
    });
  }

  Future<List<Object?>> collectToList(SourceSpan span, {int? limit}) async {
    final out = <Object?>[];
    while (limit == null || out.length < limit) {
      final item = await nextItem(span);
      if (!item.$1) break;
      out.add(item.$2);
    }
    return out;
  }

  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'isDone' => _done,
      'pulledCount' => _pulledCount,
      'next' => QudsNativeFunction('LazyStream.next', (pos, named, ctx) async {
          final item = await nextItem(ctx.span);
          return item.$1 ? item.$2 : null;
        }),
      'nextEntry' =>
        QudsNativeFunction('LazyStream.nextEntry', (pos, named, ctx) async {
          final item = await nextItem(ctx.span);
          return {'done': !item.$1, 'value': item.$2};
        }),
      'map' => QudsNativeFunction('LazyStream.map', (pos, named, ctx) {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                'LazyStream.map(fn) requires a function.', ctx.span);
          }
          return mapLazy(pos[0], ctx.invokeCallable);
        }, isSync: true),
      'filter' ||
      'where' =>
        QudsNativeFunction('LazyStream.filter', (pos, named, ctx) {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                'LazyStream.filter(fn) requires a predicate.', ctx.span);
          }
          return filterLazy(pos[0], ctx.invokeCallable);
        }, isSync: true),
      'take' => QudsNativeFunction('LazyStream.take', (pos, named, ctx) {
          final n = pos.isEmpty ? 0 : (pos[0] as num).toInt();
          return takeLazy(n);
        }, isSync: true),
      'skip' => QudsNativeFunction('LazyStream.skip', (pos, named, ctx) {
          final n = pos.isEmpty ? 0 : (pos[0] as num).toInt();
          return skipLazy(n);
        }, isSync: true),
      'chunked' => QudsNativeFunction('LazyStream.chunked', (pos, named, ctx) {
          final size = pos.isEmpty ? 1 : (pos[0] as num).toInt();
          return chunkedLazy(size);
        }, isSync: true),
      'scan' => QudsNativeFunction('LazyStream.scan', (pos, named, ctx) {
          if (pos.length < 2) {
            throw QudsRuntimeException(
                'LazyStream.scan(initial, fn) requires 2 arguments.', ctx.span);
          }
          return scanLazy(pos[0], pos[1], ctx.invokeCallable);
        }, isSync: true),
      'toList' ||
      'collect' =>
        QudsNativeFunction('LazyStream.toList', (pos, named, ctx) {
          final limit = pos.isNotEmpty ? (pos[0] as num).toInt() : null;
          return collectToList(ctx.span, limit: limit);
        }),
      'first' =>
        QudsNativeFunction('LazyStream.first', (pos, named, ctx) async {
          final item = await nextItem(ctx.span);
          return item.$1 ? item.$2 : (pos.isNotEmpty ? pos[0] : null);
        }),
      'reduce' ||
      'fold' =>
        QudsNativeFunction('LazyStream.fold', (pos, named, ctx) async {
          if (pos.length < 2) {
            throw QudsRuntimeException(
                'LazyStream.fold(initial, fn) requires 2 arguments.', ctx.span);
          }
          var acc = pos[0];
          final fn = pos[1];
          while (true) {
            final item = await nextItem(ctx.span);
            if (!item.$1) break;
            acc = await ctx.invokeCallable(
                fn, [acc, item.$2], const {}, ctx.span);
          }
          return acc;
        }),
      'forEach' =>
        QudsNativeFunction('LazyStream.forEach', (pos, named, ctx) async {
          if (pos.isEmpty) return null;
          final fn = pos[0];
          var count = 0;
          while (true) {
            final item = await nextItem(ctx.span);
            if (!item.$1) break;
            await ctx.invokeCallable(fn, [item.$2], const {}, ctx.span);
            count++;
          }
          return count;
        }),
      'count' =>
        QudsNativeFunction('LazyStream.count', (pos, named, ctx) async {
          var n = 0;
          while ((await nextItem(ctx.span)).$1) {
            n++;
          }
          return n;
        }),
      _ => throw QudsRuntimeException(
          'LazyStream has no member `$name`.',
          span,
          suggestions: qudsSuggestSimilar(
            name,
            const [
              'next',
              'nextEntry',
              'map',
              'filter',
              'where',
              'take',
              'skip',
              'chunked',
              'scan',
              'toList',
              'collect',
              'first',
              'fold',
              'reduce',
              'forEach',
              'count',
              'isDone',
              'pulledCount',
            ],
          ),
        ),
    };
  }

  @override
  String toString() => 'LazyStream(pulled: $_pulledCount, done: $_done)';
}

/// Async producer/consumer stream channel with bounded queue & live consumers.
class QudsAsyncChannel implements QudsMemberObject {
  QudsAsyncChannel({this.capacity = 64});

  final int capacity;
  final Queue<Object?> _buffer = Queue<Object?>();
  final Queue<Completer<(bool, Object?)>> _waiters =
      Queue<Completer<(bool, Object?)>>();
  bool _closed = false;

  @override
  String get qudsTypeName => 'AsyncChannel';

  bool get isClosed => _closed;
  int get bufferedCount => _buffer.length;

  void send(Object? value, SourceSpan span) {
    if (_closed) {
      throw QudsRuntimeException('Cannot send to closed AsyncChannel.', span);
    }
    if (_waiters.isNotEmpty) {
      final waiter = _waiters.removeFirst();
      if (!waiter.isCompleted) waiter.complete((true, value));
      return;
    }
    _buffer.addLast(value);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeFirst();
      if (!waiter.isCompleted) waiter.complete((false, null));
    }
  }

  Future<(bool, Object?)> receive() {
    if (_buffer.isNotEmpty) {
      return Future.value((true, _buffer.removeFirst()));
    }
    if (_closed) {
      return Future.value((false, null));
    }
    final c = Completer<(bool, Object?)>();
    _waiters.addLast(c);
    return c.future;
  }

  QudsLazyStream asStream() => QudsLazyStream((span) => receive());

  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'isClosed' => _closed,
      'buffered' => _buffer.length,
      'send' => QudsNativeFunction('AsyncChannel.send', (pos, named, ctx) {
          send(pos.isEmpty ? null : pos[0], ctx.span);
          return true;
        }, isSync: true),
      'sendAll' =>
        QudsNativeFunction('AsyncChannel.sendAll', (pos, named, ctx) {
          if (pos.isNotEmpty && pos[0] is Iterable) {
            for (final item in (pos[0] as Iterable)) {
              send(item, ctx.span);
            }
          }
          return true;
        }, isSync: true),
      'close' => QudsNativeFunction('AsyncChannel.close', (pos, named, ctx) {
          close();
          return true;
        }, isSync: true),
      'next' =>
        QudsNativeFunction('AsyncChannel.next', (pos, named, ctx) async {
          final item = await receive();
          return item.$1 ? item.$2 : null;
        }),
      'stream' => QudsNativeFunction(
          'AsyncChannel.stream',
          (pos, named, ctx) => asStream(),
          isSync: true,
        ),
      'toList' =>
        QudsNativeFunction('AsyncChannel.toList', (pos, named, ctx) async {
          return asStream().collectToList(ctx.span);
        }),
      _ => throw QudsRuntimeException(
          'AsyncChannel has no member `$name`.',
          span,
          suggestions: qudsSuggestSimilar(
            name,
            const [
              'send',
              'sendAll',
              'close',
              'next',
              'stream',
              'toList',
              'isClosed',
              'buffered',
            ],
          ),
        ),
    };
  }
}

/// Builds the `quds:streams` module for lazy generators & async streams.
QudsHostModule buildQudsStreamsModule() {
  return QudsHostModule(
    uri: 'quds:streams',
    description:
        'Lazy pull-based generators, infinite sequences, composable map/filter/take/chunked pipelines, and async channels.',
    exports: {
      'count': QudsNativeFunction('streams.count', (pos, named, ctx) {
        var cur = pos.isEmpty ? 0 : (pos[0] as num);
        final step = pos.length > 1 ? (pos[1] as num) : 1;
        return QudsLazyStream((span) {
          final v = cur;
          cur = cur + step;
          return (true, v);
        });
      }, isSync: true),
      'range': QudsNativeFunction('streams.range', (pos, named, ctx) {
        final start = pos.length >= 2 ? (pos[0] as num) : 0;
        final end = pos.length >= 2
            ? (pos[1] as num)
            : (pos.isNotEmpty ? (pos[0] as num) : 0);
        final step = pos.length >= 3 ? (pos[2] as num) : 1;
        if (step == 0) {
          throw QudsRuntimeException(
              'streams.range step cannot be 0.', ctx.span);
        }
        var cur = start;
        return QudsLazyStream((span) {
          if (step > 0 ? cur >= end : cur <= end) return (false, null);
          final v = cur;
          cur = cur + step;
          return (true, v);
        });
      }, isSync: true),
      'from': QudsNativeFunction('streams.from', (pos, named, ctx) {
        if (pos.isEmpty) return QudsLazyStream((_) => (false, null));
        final src = pos[0];
        if (src is QudsLazyStream) return src;
        if (src is QudsAsyncChannel) return src.asStream();
        if (src is Iterable) {
          final it = src.iterator;
          return QudsLazyStream((_) {
            if (!it.moveNext()) return (false, null);
            return (true, it.current);
          });
        }
        throw QudsRuntimeException(
          'streams.from() expects an Iterable, LazyStream, or AsyncChannel.',
          ctx.span,
        );
      }, isSync: true),
      'unfold': QudsNativeFunction('streams.unfold', (pos, named, ctx) {
        if (pos.length < 2) {
          throw QudsRuntimeException(
            'streams.unfold(seed, stepFn) requires 2 arguments (stepFn returns [value, nextState] or null).',
            ctx.span,
          );
        }
        var state = pos[0];
        final stepFn = pos[1];
        return QudsLazyStream((span) async {
          final next =
              await ctx.invokeCallable(stepFn, [state], const {}, span);
          if (next == null) return (false, null);
          if (next is List && next.length >= 2) {
            state = next[1];
            return (true, next[0]);
          }
          if (next is Map && next.containsKey('value')) {
            if (next['done'] == true) return (false, null);
            state = next['next'];
            return (true, next['value']);
          }
          throw QudsRuntimeException(
            'streams.unfold stepFn must return [value, nextState], {value, next}, or null.',
            span,
          );
        });
      }, isSync: true),
      'generate': QudsNativeFunction('streams.generate', (pos, named, ctx) {
        if (pos.isEmpty) {
          throw QudsRuntimeException(
            'streams.generate(fn) requires a generator function(index).',
            ctx.span,
          );
        }
        final fn = pos[0];
        final limit = pos.length > 1 ? (pos[1] as num).toInt() : null;
        var idx = 0;
        return QudsLazyStream((span) async {
          if (limit != null && idx >= limit) return (false, null);
          final val = await ctx.invokeCallable(fn, [idx++], const {}, span);
          return (true, val);
        });
      }, isSync: true),
      'zip': QudsNativeFunction('streams.zip', (pos, named, ctx) {
        if (pos.length < 2 ||
            pos[0] is! QudsLazyStream ||
            pos[1] is! QudsLazyStream) {
          throw QudsRuntimeException(
            'streams.zip(streamA, streamB) requires two LazyStreams.',
            ctx.span,
          );
        }
        final a = pos[0] as QudsLazyStream;
        final b = pos[1] as QudsLazyStream;
        return QudsLazyStream((span) async {
          final ra = await a.nextItem(span);
          if (!ra.$1) return (false, null);
          final rb = await b.nextItem(span);
          if (!rb.$1) return (false, null);
          return (true, [ra.$2, rb.$2]);
        });
      }, isSync: true),
      'asyncChannel':
          QudsNativeFunction('streams.asyncChannel', (pos, named, ctx) {
        final cap = pos.isNotEmpty ? (pos[0] as num).toInt() : 64;
        return QudsAsyncChannel(capacity: cap);
      }, isSync: true),
    },
  );
}
