/// Built-in `quds:decorators` standard runtime decorator library (QUDS-116).
///
/// Pure Dart (zero `dart:io` imports). Provides ready-to-use function, method,
/// class, and field decorators:
/// - Function / Method: `memo`, `cache`, `retry`, `timed`, `throttle`, `once`,
///   `logCall`, `deprecatedCall`
/// - Class: `singleton`
/// - Field / Property: `clamp`, `range`, `nonEmpty`, `trimmed`, `observable`
library;

import 'dart:collection';

import 'exceptions.dart';
import 'host_bridge.dart';
import 'values.dart';

/// Builds the built-in `quds:decorators` [QudsHostModule].
QudsHostModule buildQudsDecoratorsModule() {
  final builder = QudsHostModule.builder(
    'quds:decorators',
    description:
        'Standard runtime decorators (QUDS-116) for functions, methods, classes, and fields: memo, cache, retry, timed, throttle, once, logCall, singleton, clamp, range, nonEmpty, trimmed, observable.',
  );

  // ---------------------------------------------------------------------------
  // Function / Method Decorators
  // ---------------------------------------------------------------------------

  QudsNativeFunction wrapMemo(QudsCallable target, int maxSize) {
    final cache = LinkedHashMap<String, Object?>();
    return QudsNativeFunction(
      target.name,
      (pos, named, ctx) async {
        final key = _cacheKey(pos, named);
        if (cache.containsKey(key)) {
          final hit = cache.remove(key);
          cache[key] = hit;
          return hit;
        }
        final res = await ctx.invokeCallable(target, pos, named, ctx.span);
        if (maxSize > 0) {
          if (cache.length >= maxSize) {
            cache.remove(cache.keys.first);
          }
          cache[key] = res;
        }
        return res;
      },
      isSync: false,
    );
  }

  builder.decorator(
    'memo',
    (pos, named, ctx) {
      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapMemo(pos[0] as QudsCallable, 256);
      }
      final maxSize = _readIntOpt(pos, named, 0, 'maxSize', 256);
      return QudsNativeFunction(
        'memo',
        (innerPos, _, innerCtx) {
          final target = _expectCallable(innerPos, 'memo', innerCtx);
          return wrapMemo(target, maxSize);
        },
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'memo([maxSize: 256])',
    documentation:
        'Memoizes function or method return values using an LRU cache keyed by arguments.',
    isSync: true,
  );

  builder.decorator(
    'cache',
    (pos, named, ctx) {
      final maxSize = _readIntOpt(pos, named, 0, 'maxSize', 128);
      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapMemo(pos[0] as QudsCallable, 128);
      }
      return QudsNativeFunction(
        'cache',
        (innerPos, _, innerCtx) {
          final target = _expectCallable(innerPos, 'cache', innerCtx);
          return wrapMemo(target, maxSize);
        },
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'cache(maxSize: 128)',
    documentation:
        'Caches function or method results up to `maxSize` distinct argument tuples.',
    isSync: true,
  );

  builder.decorator(
    'once',
    (pos, named, ctx) {
      QudsNativeFunction wrapOnce(QudsCallable target) {
        var computed = false;
        Object? cached;
        return QudsNativeFunction(
          target.name,
          (callPos, callNamed, callCtx) async {
            if (!computed) {
              cached = await callCtx.invokeCallable(
                  target, callPos, callNamed, callCtx.span);
              computed = true;
            }
            return cached;
          },
          isSync: false,
        );
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapOnce(pos[0] as QudsCallable);
      }
      return QudsNativeFunction(
        'once',
        (innerPos, _, innerCtx) =>
            wrapOnce(_expectCallable(innerPos, 'once', innerCtx)),
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'once',
    documentation:
        'Executes a function or method at most once and returns the cached result thereafter.',
    isSync: true,
  );

  builder.decorator(
    'retry',
    (pos, named, ctx) {
      final times = _readIntOpt(pos, named, 0, 'times', 3).clamp(1, 100);
      QudsNativeFunction wrapRetry(QudsCallable target) {
        return QudsNativeFunction(
          target.name,
          (callPos, callNamed, callCtx) async {
            Object? lastError;
            for (var attempt = 0; attempt < times; attempt++) {
              try {
                return await callCtx.invokeCallable(
                    target, callPos, callNamed, callCtx.span);
              } on QudsPolicyViolationException {
                rethrow;
              } catch (err) {
                lastError = err;
                if (attempt + 1 >= times) rethrow;
              }
            }
            throw lastError ?? StateError('retry exhausted');
          },
          isSync: false,
        );
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapRetry(pos[0] as QudsCallable);
      }
      return QudsNativeFunction(
        'retry',
        (innerPos, _, innerCtx) =>
            wrapRetry(_expectCallable(innerPos, 'retry', innerCtx)),
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'retry(times: 3)',
    documentation:
        'Automatically retries a failing function or method up to `times` attempts.',
    isSync: true,
  );

  builder.decorator(
    'timed',
    (pos, named, ctx) {
      QudsNativeFunction wrapTimed(QudsCallable target, String? caption) {
        final label =
            (caption != null && caption.isNotEmpty) ? caption : target.name;
        return QudsNativeFunction(
          target.name,
          (callPos, callNamed, callCtx) async {
            final sw = Stopwatch()..start();
            try {
              return await callCtx.invokeCallable(
                  target, callPos, callNamed, callCtx.span);
            } finally {
              sw.stop();
              final ms = (sw.elapsedMicroseconds / 1000.0).toStringAsFixed(2);
              callCtx.emitPrint('[$label] ${ms}ms');
            }
          },
          isSync: false,
        );
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapTimed(pos[0] as QudsCallable, null);
      }
      final caption = named['caption']?.toString() ??
          (pos.isNotEmpty ? pos[0]?.toString() : null);
      return QudsNativeFunction(
        'timed',
        (innerPos, _, innerCtx) =>
            wrapTimed(_expectCallable(innerPos, 'timed', innerCtx), caption),
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'timed([caption])',
    documentation:
        'Measures and prints execution time in milliseconds on every call.',
    isSync: true,
  );

  builder.decorator(
    'throttle',
    (pos, named, ctx) {
      final ms = _readIntOpt(pos, named, 0, 'ms', 100);
      QudsNativeFunction wrapThrottle(QudsCallable target) {
        int? lastRunMs;
        Object? lastResult;
        return QudsNativeFunction(
          target.name,
          (callPos, callNamed, callCtx) async {
            final now = DateTime.now().millisecondsSinceEpoch;
            if (lastRunMs != null && (now - lastRunMs!) < ms) {
              return lastResult;
            }
            lastRunMs = now;
            lastResult = await callCtx.invokeCallable(
                target, callPos, callNamed, callCtx.span);
            return lastResult;
          },
          isSync: false,
        );
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapThrottle(pos[0] as QudsCallable);
      }
      return QudsNativeFunction(
        'throttle',
        (innerPos, _, innerCtx) =>
            wrapThrottle(_expectCallable(innerPos, 'throttle', innerCtx)),
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'throttle(ms: 100)',
    documentation:
        'Ignores repeated calls occurring faster than `ms` milliseconds and returns the last result.',
    isSync: true,
  );

  builder.decorator(
    'logCall',
    (pos, named, ctx) {
      QudsNativeFunction wrapLog(QudsCallable target, String prefix) {
        final tag = prefix.isEmpty ? '' : '$prefix ';
        return QudsNativeFunction(
          target.name,
          (callPos, callNamed, callCtx) async {
            final argParts = <String>[
              for (final a in callPos) qudsFormatValue(a),
              for (final e in callNamed.entries)
                '${e.key}: ${qudsFormatValue(e.value)}',
            ];
            callCtx.emitPrint('$tag-> ${target.name}(${argParts.join(', ')})');
            final res = await callCtx.invokeCallable(
                target, callPos, callNamed, callCtx.span);
            callCtx
                .emitPrint('$tag<- ${target.name} => ${qudsFormatValue(res)}');
            return res;
          },
          isSync: false,
        );
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapLog(pos[0] as QudsCallable, '');
      }
      final prefix = named['prefix']?.toString() ??
          (pos.isNotEmpty ? pos[0]?.toString() ?? '' : '');
      return QudsNativeFunction(
        'logCall',
        (innerPos, _, innerCtx) =>
            wrapLog(_expectCallable(innerPos, 'logCall', innerCtx), prefix),
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'logCall([prefix])',
    documentation:
        'Logs function/method calls with their arguments and return value.',
    isSync: true,
  );

  builder.decorator(
    'deprecatedCall',
    (pos, named, ctx) {
      QudsNativeFunction wrapDep(QudsCallable target, String? note) {
        var warned = false;
        return QudsNativeFunction(
          target.name,
          (callPos, callNamed, callCtx) async {
            if (!warned) {
              warned = true;
              final suffix = (note != null && note.isNotEmpty) ? ': $note' : '';
              callCtx.emitPrint(
                  '[deprecated] `${target.name}` is deprecated$suffix');
            }
            return callCtx.invokeCallable(
                target, callPos, callNamed, callCtx.span);
          },
          isSync: false,
        );
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return wrapDep(pos[0] as QudsCallable, null);
      }
      final note = named['message']?.toString() ??
          (pos.isNotEmpty ? pos[0]?.toString() : null);
      return QudsNativeFunction(
        'deprecatedCall',
        (innerPos, _, innerCtx) => wrapDep(
            _expectCallable(innerPos, 'deprecatedCall', innerCtx), note),
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'deprecatedCall([message])',
    documentation:
        'Emits a one-time deprecation warning the first time a decorated function is called.',
    isSync: true,
  );

  // ---------------------------------------------------------------------------
  // Class Decorators (Phase 2)
  // ---------------------------------------------------------------------------

  builder.decorator(
    'singleton',
    (pos, named, ctx) {
      QudsNativeFunction wrapSingleton(Object? rawTarget, QudsCallContext c) {
        if (rawTarget is! QudsClass) {
          throw QudsRuntimeException(
            '`@singleton` can only decorate a class declaration.',
            c.span,
            code: 'R210',
          );
        }
        final klass = rawTarget;
        QudsInstance? cached;
        return QudsNativeFunction(
          klass.name,
          (callPos, callNamed, callCtx) async {
            if (cached != null) return cached;
            final created = await callCtx.invokeCallable(
                klass, callPos, callNamed, callCtx.span);
            if (created is QudsInstance) {
              cached = created;
              klass.singletonInstance = created;
            }
            return created;
          },
          isSync: false,
        );
      }

      if (pos.length == 1 && pos[0] is QudsClass) {
        return wrapSingleton(pos[0], ctx);
      }
      return QudsNativeFunction(
        'singleton',
        (innerPos, _, innerCtx) =>
            wrapSingleton(innerPos.isEmpty ? null : innerPos[0], innerCtx),
        isSync: true,
        isDecorator: true,
      );
    },
    signature: 'singleton',
    documentation:
        'Class decorator guaranteeing that only a single instance is constructed and reused.',
    isSync: true,
  );

  // ---------------------------------------------------------------------------
  // Field / Property Decorators (Phase 2)
  // ---------------------------------------------------------------------------

  builder.decorator(
    'clamp',
    (pos, named, ctx) {
      final minVal = _expectNum(
          named['min'] ?? (pos.isNotEmpty ? pos[0] : null), 'clamp.min', ctx);
      final maxVal = _expectNum(
          named['max'] ?? (pos.length > 1 ? pos[1] : null), 'clamp.max', ctx);
      final setter = QudsNativeFunction(
        'clamp_set',
        (setPos, _, setCtx) {
          final v = setPos.isEmpty ? null : setPos[0];
          if (v is! num) return v;
          if (v < minVal) {
            return (v is int && minVal is int) ? minVal : minVal.toDouble();
          }
          if (v > maxVal) {
            return (v is int && maxVal is int) ? maxVal : maxVal.toDouble();
          }
          return v;
        },
        isSync: true,
      );
      return QudsFieldHook(setter: setter);
    },
    signature: 'clamp(min, max)',
    documentation:
        'Field decorator that automatically clamps numeric assignments to `[min, max]`.',
    isSync: true,
  );

  builder.decorator(
    'range',
    (pos, named, ctx) {
      final minVal = _expectNum(
          named['min'] ?? (pos.isNotEmpty ? pos[0] : null), 'range.min', ctx);
      final maxVal = _expectNum(
          named['max'] ?? (pos.length > 1 ? pos[1] : null), 'range.max', ctx);
      final setter = QudsNativeFunction(
        'range_set',
        (setPos, _, setCtx) {
          final v = setPos.isEmpty ? null : setPos[0];
          if (v is! num) {
            throw ArgumentError(
                'Expected numeric value in [$minVal, $maxVal], got ${qudsTypeName(v)}.');
          }
          if (v < minVal || v > maxVal) {
            throw RangeError(
                'Value $v out of allowed range [$minVal, $maxVal].');
          }
          return v;
        },
        isSync: true,
      );
      return QudsFieldHook(setter: setter);
    },
    signature: 'range(min, max)',
    documentation:
        'Field decorator that throws `RangeError` if an assigned value falls outside `[min, max]`.',
    isSync: true,
  );

  Object? validateNonEmpty(Object? val) {
    if (val == null) {
      throw ArgumentError('Field decorated with @nonEmpty cannot be null.');
    }
    if (val is String && val.trim().isEmpty) {
      throw ArgumentError('Field decorated with @nonEmpty cannot be empty.');
    }
    if (val is Iterable && val.isEmpty) {
      throw ArgumentError('Field decorated with @nonEmpty cannot be empty.');
    }
    if (val is Map && val.isEmpty) {
      throw ArgumentError('Field decorated with @nonEmpty cannot be empty.');
    }
    return val;
  }

  builder.decorator(
    'nonEmpty',
    (pos, named, ctx) {
      if (pos.isEmpty && named.isEmpty) {
        return QudsFieldHook(
          setter: QudsNativeFunction(
            'nonEmpty_set',
            (setPos, _, __) =>
                validateNonEmpty(setPos.isEmpty ? null : setPos[0]),
            isSync: true,
          ),
        );
      }
      return validateNonEmpty(pos[0]);
    },
    signature: 'nonEmpty',
    documentation:
        'Field decorator that rejects null or empty strings, lists, and maps with `ArgumentError`.',
    isSync: true,
  );

  builder.decorator(
    'trimmed',
    (pos, named, ctx) {
      if (pos.isEmpty && named.isEmpty) {
        return QudsFieldHook(
          setter: QudsNativeFunction(
            'trimmed_set',
            (setPos, _, __) {
              final v = setPos.isEmpty ? null : setPos[0];
              return v is String ? v.trim() : v;
            },
            isSync: true,
          ),
        );
      }
      final v = pos[0];
      return v is String ? v.trim() : v;
    },
    signature: 'trimmed',
    documentation:
        'Field decorator that automatically trims leading and trailing whitespace from strings.',
    isSync: true,
  );

  builder.decorator(
    'observable',
    (pos, named, ctx) {
      final cb = named['onChange'] ?? (pos.isNotEmpty ? pos[0] : null);
      if (cb is! QudsCallable) {
        throw QudsRuntimeException(
          '`@observable(onChange)` expects a callback function `(oldVal, newVal) => ...`.',
          ctx.span,
          code: 'R210',
        );
      }
      return QudsFieldHook(onChange: cb);
    },
    signature: 'observable(onChange)',
    documentation:
        'Field decorator that invokes `onChange(oldVal, newVal)` whenever the field value changes.',
    isSync: true,
  );

  return builder.build();
}

QudsCallable _expectCallable(
  List<Object?> pos,
  String decoratorName,
  QudsCallContext ctx,
) {
  if (pos.isEmpty || pos[0] is! QudsCallable) {
    throw QudsRuntimeException(
      '`@$decoratorName` expects a callable target.',
      ctx.span,
      code: 'R210',
    );
  }
  return pos[0] as QudsCallable;
}

int _readIntOpt(
  List<Object?> pos,
  Map<String, Object?> named,
  int posIndex,
  String namedKey,
  int fallback,
) {
  final raw = named.containsKey(namedKey)
      ? named[namedKey]
      : (posIndex < pos.length ? pos[posIndex] : null);
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return fallback;
}

num _expectNum(Object? raw, String label, QudsCallContext ctx) {
  if (raw is num) return raw;
  throw QudsRuntimeException(
    '`$label` expects a number, got `${qudsTypeName(raw)}`.',
    ctx.span,
    code: 'R210',
  );
}

String _cacheKey(List<Object?> pos, Map<String, Object?> named) {
  final buf = StringBuffer();
  for (final p in pos) {
    buf
      ..write(p.runtimeType)
      ..write(':')
      ..write(qudsFormatValue(p))
      ..write('|');
  }
  if (named.isNotEmpty) {
    final keys = named.keys.toList()..sort();
    for (final k in keys) {
      final v = named[k];
      buf
        ..write(k)
        ..write('=')
        ..write(v.runtimeType)
        ..write(':')
        ..write(qudsFormatValue(v))
        ..write(';');
    }
  }
  return buf.toString();
}
